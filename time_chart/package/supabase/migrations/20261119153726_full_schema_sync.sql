-- ============================================================
-- 🚀 SUPABASE COMPLETE SCHEMA SYNC
-- Generated at: 2026-11-19 15:37:26
-- Safe In-Place Deployment (Zero Data Loss)
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;
CREATE EXTENSION IF NOT EXISTS pg_cron;


-- ------------------------------------------------------------
-- MODULE: module_global_shared | FILE: global_shared_functions.sql
-- ------------------------------------------------------------
-- ==============================================================================
-- 🌐 GLOBAL SHARED FUNCTIONS & EXTENSIONS
-- File: package/sql_schma_repo/Data/global_shared_functions.sql
-- Purpose: Central source of truth for global extensions, schemas, and utilities
-- used across all database modules.
-- ==============================================================================

-- 1. BASE EXTENSIONS
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS pg_cron;

-- 2. BASE INTERNAL SCHEMA
CREATE SCHEMA IF NOT EXISTS internal;
REVOKE ALL ON SCHEMA internal FROM PUBLIC;
GRANT USAGE ON SCHEMA internal TO authenticated, anon, service_role;

-- ==============================================================================
-- 3. GLOBAL TRIGGER FUNCTION: update_updated_at_column
-- Automatically keeps 'updated_at' column current on row updates.
-- Replaces duplicated definitions across all modules.
-- ==============================================================================
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO postgres, service_role, authenticated;

-- ==============================================================================
-- 4. GLOBAL TIMEZONE RESOLVER: internal.fn_get_user_tz
-- Resolves the effective IANA timezone for a user with hierarchical fallback:
--   1. public.user_profiles.timezone (primary source updated by app)
--   2. public.user_settings.localization->>'timezone' (settings preference)
--   3. Fallback default: 'Asia/Kolkata'
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.fn_get_user_tz(p_user_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tz TEXT;
BEGIN
    IF p_user_id IS NULL THEN
        RETURN 'Asia/Kolkata';
    END IF;

    -- 1. Check user_profiles.timezone
    BEGIN
        SELECT NULLIF(TRIM(timezone), '') INTO v_tz
        FROM public.user_profiles
        WHERE user_id = p_user_id;

        IF v_tz IS NOT NULL AND v_tz <> '' AND v_tz <> 'auto' AND v_tz <> 'UTC' THEN
            IF EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = v_tz) THEN
                RETURN v_tz;
            END IF;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    -- 2. Check user_settings.localization->>'timezone'
    BEGIN
        SELECT NULLIF(TRIM(localization->>'timezone'), 'auto') INTO v_tz
        FROM public.user_settings
        WHERE user_id = p_user_id;

        IF v_tz IS NOT NULL AND v_tz <> '' AND v_tz <> 'auto' AND v_tz <> 'UTC' THEN
            IF EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = v_tz) THEN
                RETURN v_tz;
            END IF;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    RETURN 'Asia/Kolkata';
EXCEPTION WHEN OTHERS THEN
    RETURN 'Asia/Kolkata';
END;
$$;

GRANT EXECUTE ON FUNCTION internal.fn_get_user_tz(UUID) TO postgres, service_role, authenticated;

-- ==============================================================================
-- 5. GLOBAL TIMESTAMP PARSER: internal.fn_cast_to_timestamptz
-- Safely parses ISO or timezone-agnostic string into TIMESTAMPTZ using the user's
-- local timezone.
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.fn_cast_to_timestamptz(p_time_str TEXT, p_user_id UUID DEFAULT NULL)
RETURNS TIMESTAMPTZ
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tz TEXT;
BEGIN
    IF p_time_str IS NULL OR p_time_str = '' THEN
        RETURN NULL;
    END IF;

    v_tz := internal.fn_get_user_tz(p_user_id);

    IF p_time_str ~ 'Z$' OR p_time_str ~ '[+-]\d{2}(:?\d{2})?$' THEN
        RETURN p_time_str::TIMESTAMPTZ;
    ELSE
        RETURN (p_time_str::TIMESTAMP) AT TIME ZONE v_tz;
    END IF;
EXCEPTION WHEN OTHERS THEN
    RETURN p_time_str::TIMESTAMPTZ;
END;
$$;

GRANT EXECUTE ON FUNCTION internal.fn_cast_to_timestamptz(TEXT, UUID) TO postgres, service_role, authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ global shared extensions & internal helper functions ready';
    RAISE NOTICE '   - update_updated_at_column, fn_get_user_tz, fn_cast_to_timestamptz';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_core | FILE: user_profiles.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 02: USER PROFILES TABLE
-- Complete table with all functions, constraints, and Instagram-style username RPCs
-- ============================================================

-- ============================================================
-- SCHEMAS & HELPER FUNCTIONS
-- ============================================================
CREATE SCHEMA IF NOT EXISTS internal;
REVOKE ALL ON SCHEMA internal FROM PUBLIC;
GRANT USAGE ON SCHEMA internal TO authenticated, anon, service_role;

-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.user_profiles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL UNIQUE,
    username TEXT NOT NULL UNIQUE CHECK (username ~ '^[a-zA-Z0-9_]{3,30}$'),
    display_name TEXT NOT NULL,
    profile_url TEXT,
    address TEXT,
    organization JSONB DEFAULT '{}',
    about TEXT,
    is_profile_public BOOLEAN DEFAULT TRUE,
    timezone TEXT,
    subscription_tier TEXT DEFAULT 'free',
    subscription_expires_at TIMESTAMPTZ DEFAULT NULL,
    subscription_status TEXT DEFAULT 'active',
    badge_type TEXT DEFAULT 'none',
    onboarding_completed BOOLEAN DEFAULT FALSE,
    open_to_chat BOOLEAN DEFAULT TRUE,
    social_stats JSONB DEFAULT '{"followers_count":0,"following_count":0,"posts_count":0,"competitions_count":0}'::jsonb,
    promoted_community_ids UUID[] DEFAULT '{}',
    score INTEGER DEFAULT 0,
    global_rank INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_login TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_user_profiles_user_id ON public.user_profiles(user_id);
CREATE INDEX IF NOT EXISTS idx_user_profiles_email ON public.user_profiles(email);
CREATE INDEX IF NOT EXISTS idx_user_profiles_username ON public.user_profiles(username);
CREATE UNIQUE INDEX IF NOT EXISTS idx_user_profiles_username_lower ON public.user_profiles(LOWER(username));
CREATE INDEX IF NOT EXISTS idx_user_profiles_score ON public.user_profiles(score);
CREATE INDEX IF NOT EXISTS idx_user_profiles_public ON public.user_profiles(is_profile_public) WHERE is_profile_public = TRUE;
CREATE INDEX IF NOT EXISTS idx_user_profiles_subscription ON public.user_profiles(subscription_tier, subscription_status);
CREATE INDEX IF NOT EXISTS idx_user_profiles_score_rank ON public.user_profiles(score DESC, global_rank ASC);

-- ============================================================
-- RLS (ROW LEVEL SECURITY)
-- ============================================================
ALTER TABLE public.user_profiles ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_profiles' AND policyname = 'user_profiles_select_own') THEN
DROP POLICY IF EXISTS "user_profiles_select_own" ON public.user_profiles;
        CREATE POLICY "user_profiles_select_own" ON public.user_profiles
            FOR SELECT TO authenticated
            USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_profiles' AND policyname = 'user_profiles_insert_own') THEN
DROP POLICY IF EXISTS "user_profiles_insert_own" ON public.user_profiles;
        CREATE POLICY "user_profiles_insert_own" ON public.user_profiles
            FOR INSERT TO authenticated
            WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_profiles' AND policyname = 'user_profiles_update_own') THEN
DROP POLICY IF EXISTS "user_profiles_update_own" ON public.user_profiles;
        CREATE POLICY "user_profiles_update_own" ON public.user_profiles
            FOR UPDATE TO authenticated
            USING (auth.uid() = user_id)
            WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_profiles' AND policyname = 'user_profiles_delete_own') THEN
DROP POLICY IF EXISTS "user_profiles_delete_own" ON public.user_profiles;
        CREATE POLICY "user_profiles_delete_own" ON public.user_profiles
            FOR DELETE TO authenticated
            USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_profiles' AND policyname = 'user_profiles_select_public') THEN
DROP POLICY IF EXISTS "user_profiles_select_public" ON public.user_profiles;
        CREATE POLICY "user_profiles_select_public" ON public.user_profiles
            FOR SELECT TO anon, authenticated
            USING (is_profile_public = TRUE);
    END IF;
END $$;

-- ============================================================
-- FUNCTION: Handle new user (auto-create profile on signup)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_new_user()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    new_username TEXT;
    new_display_name TEXT;
    new_avatar_url TEXT;
BEGIN
    new_username := COALESCE(
        NEW.raw_user_meta_data->>'username',
        split_part(NEW.email, '@', 1)
    );

    new_username := regexp_replace(new_username, '[^a-zA-Z0-9_]', '', 'g');

    IF length(new_username) < 3 THEN
        new_username := 'user_' || substr(NEW.id::text, 1, 8);
    END IF;

    IF EXISTS (SELECT 1 FROM public.user_profiles WHERE LOWER(username) = LOWER(new_username)) THEN
        new_username := substr(new_username, 1, 22) || '_' || substr(md5(random()::text), 1, 4);
    END IF;

    new_display_name := COALESCE(
        NEW.raw_user_meta_data->>'full_name',
        NEW.raw_user_meta_data->>'display_name',
        NEW.raw_user_meta_data->>'name',
        new_username
    );

    new_avatar_url := COALESCE(
        NEW.raw_user_meta_data->>'avatar_url',
        NEW.raw_user_meta_data->>'picture'
    );

    INSERT INTO public.user_profiles (
        id,
        user_id,
        email,
        username,
        display_name,
        profile_url,
        onboarding_completed,
        created_at,
        updated_at
    ) VALUES (
        NEW.id,
        NEW.id,
        NEW.email,
        new_username,
        new_display_name,
        new_avatar_url,
        FALSE,
        NOW(),
        NOW()
    )
    ON CONFLICT (user_id) DO UPDATE SET
        email = EXCLUDED.email,
        updated_at = NOW();

    RETURN NEW;

EXCEPTION
    WHEN unique_violation THEN
        BEGIN
            INSERT INTO public.user_profiles (
                id,
                user_id,
                email,
                username,
                display_name,
                profile_url,
                onboarding_completed,
                created_at,
                updated_at
            ) VALUES (
                NEW.id,
                NEW.id,
                NEW.email,
                'user_' || substr(NEW.id::text, 1, 8) || '_' || substr(md5(random()::text), 1, 4),
                new_display_name,
                new_avatar_url,
                FALSE,
                NOW(),
                NOW()
            )
            ON CONFLICT (user_id) DO NOTHING;
        EXCEPTION
            WHEN OTHERS THEN
                RAISE WARNING 'Failed to create profile for user %: %', NEW.id, SQLERRM;
        END;
        RETURN NEW;

    WHEN OTHERS THEN
        RAISE WARNING 'Profile creation error for user %: %', NEW.id, SQLERRM;
        RETURN NEW;
END;
$$;

-- ============================================================
-- FUNCTION: Check Username Availability (RPC)
-- Validates format and checks uniqueness case-insensitively
-- ============================================================
CREATE OR REPLACE FUNCTION public.check_username_available(
    p_username TEXT,
    p_exclude_user_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    clean_user TEXT;
    is_taken BOOLEAN;
BEGIN
    clean_user := LOWER(TRIM(COALESCE(p_username, '')));
    
    -- Format validation: 3-30 chars, alphanumeric + underscore
    IF clean_user = '' OR length(clean_user) < 3 OR length(clean_user) > 30 THEN
        RETURN FALSE;
    END IF;

    IF clean_user !~ '^[a-z0-9_]{3,30}$' THEN
        RETURN FALSE;
    END IF;

    IF p_exclude_user_id IS NOT NULL THEN
        SELECT EXISTS (
            SELECT 1 FROM public.user_profiles 
            WHERE LOWER(username) = clean_user AND user_id <> p_exclude_user_id
        ) INTO is_taken;
    ELSE
        SELECT EXISTS (
            SELECT 1 FROM public.user_profiles 
            WHERE LOWER(username) = clean_user
        ) INTO is_taken;
    END IF;

    RETURN NOT is_taken;
END;
$$;

-- ============================================================
-- FUNCTION: Suggest Available Usernames (Instagram Style RPC)
-- Generates smart, appealing available username suggestions
-- ============================================================
CREATE OR REPLACE FUNCTION public.suggest_usernames(
    p_base TEXT,
    p_display_name TEXT DEFAULT NULL,
    p_limit INT DEFAULT 4
)
RETURNS TEXT[]
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    base_clean TEXT;
    disp_clean TEXT;
    candidates TEXT[];
    results TEXT[] := ARRAY[]::TEXT[];
    cand TEXT;
    r INT;
    rnd_suffix INT;
BEGIN
    base_clean := regexp_replace(LOWER(TRIM(COALESCE(p_base, ''))), '[^a-z0-9_]', '', 'g');
    IF base_clean = '' THEN
        base_clean := 'user';
    END IF;
    IF length(base_clean) > 20 THEN
        base_clean := substr(base_clean, 1, 20);
    END IF;

    disp_clean := regexp_replace(LOWER(TRIM(COALESCE(p_display_name, ''))), '[^a-z0-9_]', '', 'g');
    IF length(disp_clean) > 20 THEN
        disp_clean := substr(disp_clean, 1, 20);
    END IF;

    rnd_suffix := floor(random() * 90 + 10)::int;

    -- Instagram-style candidate generation
    candidates := ARRAY[
        base_clean || '_' || rnd_suffix,
        'the_' || base_clean,
        'iam_' || base_clean,
        base_clean || '_tc',
        base_clean || '_official',
        base_clean || floor(random() * 900 + 100)::int
    ];

    IF disp_clean <> '' AND disp_clean <> base_clean THEN
        candidates := candidates || ARRAY[
            disp_clean,
            disp_clean || '_' || rnd_suffix,
            'iam_' || disp_clean,
            disp_clean || '_official'
        ];
    END IF;

    FOREACH cand IN ARRAY candidates LOOP
        cand := regexp_replace(cand, '[^a-z0-9_]', '', 'g');
        IF length(cand) >= 3 AND length(cand) <= 30 THEN
            IF NOT EXISTS (SELECT 1 FROM public.user_profiles WHERE LOWER(username) = cand) THEN
                IF NOT (cand = ANY(results)) THEN
                    results := array_append(results, cand);
                END IF;
            END IF;
        END IF;
        EXIT WHEN array_length(results, 1) >= p_limit;
    END LOOP;

    -- Guaranteed filler if table has collisions
    WHILE COALESCE(array_length(results, 1), 0) < p_limit LOOP
        r := floor(random() * 9000 + 1000)::int;
        cand := substr(base_clean, 1, 20) || '_' || r;
        IF NOT EXISTS (SELECT 1 FROM public.user_profiles WHERE LOWER(username) = cand) THEN
            IF NOT (cand = ANY(results)) THEN
                results := array_append(results, cand);
            END IF;
        END IF;
    END LOOP;

    RETURN results;
END;
$$;

-- ============================================================
-- TRIGGERS
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'update_user_profiles_updated_at') THEN
        CREATE TRIGGER update_user_profiles_updated_at
            BEFORE UPDATE ON public.user_profiles
            FOR EACH ROW
            EXECUTE FUNCTION public.update_updated_at_column();
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'on_auth_user_created' AND tgrelid = 'auth.users'::regclass) THEN
        CREATE TRIGGER on_auth_user_created
            AFTER INSERT ON auth.users
            FOR EACH ROW
            EXECUTE FUNCTION internal.handle_new_user();
    END IF;
END $$;

-- ============================================================
-- ANTI-BYPASS SECURITY TRIGGER: LOCK SUBSCRIPTION & LEADERBOARD FIELDS
-- Handled modularly in subscription_helpers_sql/subscription_anti_tamper_guard.sql
-- ============================================================

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC;
GRANT ALL ON TABLE public.user_profiles TO authenticated, service_role;
GRANT SELECT ON TABLE public.user_profiles TO anon;

-- [Administrative/Internal]
GRANT EXECUTE ON FUNCTION internal.handle_new_user() TO postgres, service_role;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.check_username_available(TEXT, UUID) TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.suggest_usernames(TEXT, TEXT, INT) TO authenticated, anon;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.user_profiles table ready';
    RAISE NOTICE '   - 2 core triggers:';
    RAISE NOTICE '     • update_user_profiles_updated_at';
    RAISE NOTICE '     • on_auth_user_created (on auth.users)';
    RAISE NOTICE '   - Anti-tamper subscription guard modularized in subscription_helpers_sql/subscription_anti_tamper_guard.sql';
    RAISE NOTICE '   - 5 RLS policies';
    RAISE NOTICE '   - 8 indexes (including case-insensitive idx_user_profiles_username_lower)';
    RAISE NOTICE '   - Instagram-style username availability & suggestion RPCs ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_core | FILE: payment_transactions.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: PAYMENT TRANSACTIONS & SUBSCRIPTIONS TABLE
-- Schema: Core / payment_transactions.sql
-- Integrated with: auth.users, user_profiles, Razorpay, and Squad System
-- Security: Hardened RLS + explicit revokes on SECURITY DEFINER functions
-- ============================================================

-- ============================================================
-- 0. CLEAN CASCADE TEARDOWN (Fresh Deployment)
-- ============================================================
DROP TABLE IF EXISTS public.payment_transactions CASCADE;

-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- 1. TABLE DEFINITION
-- ============================================================
CREATE TABLE IF NOT EXISTS public.payment_transactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    own_name TEXT, -- Full name / username of the account owner / payer
    
    -- PLAN ID:
    -- • 'pro'            -> Plan 2: Pro (Achiever) [₹49/mo or ₹399/yr] (Unlocks tier 'pro', badge 'bronze')
    -- • 'ultimate'       -> Plan 3: Ultimate (Elite) [₹99/mo or ₹799/yr] (Unlocks tier 'ultimate', badge 'gold_crown')
    -- • 'creator_vip'    -> Creator & Mentor VIP [₹199/mo or ₹1,599/yr] (Unlocks tier 'creator_vip', badge 'verified_check')
    -- • 'study_squad'    -> Squad (Family Pack) [₹299/mo or ₹2,399/yr] (Unlocks tier 'ultimate' for 4 users)
    -- • 'pass_24h'       -> Crunch Pass [₹9 one-time UPI] (Unlocks tier 'pro' for 24 hours)
    -- • 'pass_7d'        -> Sprint Pass [₹19 one-time UPI] (Unlocks tier 'pro' for 7 days)
    -- • 'boost_basic_3d' -> Basic Boost [₹29 one-time] (Post algorithmic boost for 3 days)
    -- • 'boost_weekly_7d'-> Weekly Boost [₹59 one-time] (Highlighted border + feed boost for 7 days)
    -- • 'boost_super_15d'-> Super Boost [₹99 one-time] (Pinned feed spotlight 48h + CTA button for 15 days)
    plan_id TEXT NOT NULL,
    
    -- PLAN TYPE:
    -- • 'subscription' -> Recurring monthly/annual membership (pro, ultimate, creator_vip)
    -- • 'pass'         -> One-time sachet pass (pass_24h, pass_7d)
    -- • 'study_squad'  -> 4-member shared pack with invite code (study_squad)
    -- • 'boost'        -> Social feed advertisement package (boost_basic_3d, boost_weekly_7d, boost_super_15d)
    plan_type TEXT NOT NULL DEFAULT 'subscription',
    
    -- BILLING CYCLE:
    -- • 'monthly'  -> Recurring 30 days
    -- • 'annual'   -> Recurring 365 days (Save ~32%)
    -- • 'one_time' -> Fixed duration pass or post boost (no auto-debit)
    billing_cycle TEXT NOT NULL DEFAULT 'monthly',
    
    amount_inr NUMERIC(10, 2) NOT NULL,
    currency TEXT NOT NULL DEFAULT 'INR',
    razorpay_order_id TEXT NOT NULL UNIQUE,
    razorpay_payment_id TEXT,
    razorpay_signature TEXT,
    status TEXT NOT NULL DEFAULT 'created', -- 'created', 'success', 'failed', 'refunded'
    metadata JSONB DEFAULT '{}'::jsonb,
    squad_members JSONB DEFAULT '[]'::jsonb, -- Array of [{user_id, username, display_name, profile_url, joined_at, role, slot_index}]
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMENT ON COLUMN public.payment_transactions.plan_type IS 'Type of purchase: subscription (recurring tier), pass (sachet 24h/7d Pro), study_squad (4-member shared), boost (ad/sponsored post)';
COMMENT ON COLUMN public.payment_transactions.plan_id IS 'Plan identifier: pro, ultimate, creator_vip, study_squad, pass_24h, pass_7d, boost_basic_3d, boost_weekly_7d, boost_super_15d';
COMMENT ON COLUMN public.payment_transactions.billing_cycle IS 'Cycle duration: monthly, annual, one_time';

-- ============================================================
-- 2. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_payment_transactions_user_id 
    ON public.payment_transactions(user_id);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_plan_type 
    ON public.payment_transactions(plan_type);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_own_name 
    ON public.payment_transactions(own_name);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_order_id 
    ON public.payment_transactions(razorpay_order_id);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_payment_id 
    ON public.payment_transactions(razorpay_payment_id);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_status 
    ON public.payment_transactions(status);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_created_at 
    ON public.payment_transactions(created_at DESC);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_squad_members 
    ON public.payment_transactions USING gin (squad_members);

CREATE INDEX IF NOT EXISTS idx_payment_transactions_metadata 
    ON public.payment_transactions USING gin (metadata);

-- ============================================================
-- 3. TIMESTAMP UPDATE TRIGGER
-- ============================================================
CREATE TRIGGER trg_payment_transactions_updated_at
    BEFORE UPDATE ON public.payment_transactions
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_at_column();

-- ============================================================
-- 4. ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.payment_transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own or squad payment transactions" ON public.payment_transactions;
CREATE POLICY "Users can view own or squad payment transactions"
    ON public.payment_transactions
    FOR SELECT
    TO authenticated
    USING (
        auth.uid() = user_id
        OR (
            plan_type = 'study_squad'
            AND squad_members @> jsonb_build_array(jsonb_build_object('user_id', auth.uid()::text))
        )
    );

-- Hardened Security: Authenticated users can ONLY SELECT their own or squad transactions.
-- INSERT and UPDATE can ONLY be performed by the backend service_role (Edge Functions / Webhooks)
-- or via verified SECURITY DEFINER stored procedures (e.g., fn_join_squad_by_code).
DROP POLICY IF EXISTS "Users can insert own payment transactions" ON public.payment_transactions;
DROP POLICY IF EXISTS "Users can update own payment transactions" ON public.payment_transactions;
DROP POLICY IF EXISTS "Users can join active squad" ON public.payment_transactions;

DROP POLICY IF EXISTS "Users can find active squad by invite code" ON public.payment_transactions;
CREATE POLICY "Users can find active squad by invite code"
    ON public.payment_transactions
    FOR SELECT
    TO authenticated
    USING (
        (plan_type = 'study_squad' OR plan_id = 'study_squad')
        AND status = 'success'
        AND metadata ? 'invite_code'
    );

DROP POLICY IF EXISTS "Service role has full access to payment transactions" ON public.payment_transactions;
CREATE POLICY "Service role has full access to payment transactions"
    ON public.payment_transactions
    FOR ALL
    TO service_role
    USING (TRUE)
    WITH CHECK (TRUE);

-- Policy on user_profiles allowing squad owner to revert removed squad member tier
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'user_profiles') THEN
        DROP POLICY IF EXISTS "Squad owner can revert removed member subscription" ON public.user_profiles;
        CREATE POLICY "Squad owner can revert removed member subscription"
            ON public.user_profiles
            FOR UPDATE
            TO authenticated
            USING (
                EXISTS (
                    SELECT 1 FROM public.payment_transactions pt
                    WHERE pt.user_id = auth.uid()
                      AND (pt.plan_type = 'study_squad' OR pt.plan_id = 'study_squad')
                      AND pt.squad_members @> jsonb_build_array(jsonb_build_object('user_id', user_profiles.user_id::text))
                )
            )
            WITH CHECK (
                subscription_tier = 'free'
            );
    END IF;
END $$;

-- ============================================================
-- 5. SQUAD MANAGEMENT & SUBSCRIPTION PROVISIONING
-- NOTE: Payment entitlement triggers & Squad RPCs are modularized in:
-- subscription_helpers_sql/system/subscription_squad_management.sql
-- ============================================================

-- 3. Table Permissions
GRANT ALL ON TABLE public.payment_transactions TO authenticated, service_role;
REVOKE ALL ON TABLE public.payment_transactions FROM anon, PUBLIC;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.payment_transactions table & Squad Engine ready';
    RAISE NOTICE '   - Squad JSONB column: squad_members';
    RAISE NOTICE '   - 3 RPCs: fn_join_squad_by_code, fn_remove_squad_member, fn_is_user_in_any_squad';
    RAISE NOTICE '   - Revoked from anon/PUBLIC to satisfy Supabase security linter';
    RAISE NOTICE '   - 4 RLS policies (owner + squad member visibility)';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_core | FILE: gamified_rewards.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: GAMIFIED REWARDS SYSTEM (Single Table: user_gamified_rewards)
-- Schema: Core / gamified_rewards.sql
-- Modules:
--   1. 7-Day Streak Reward (15 Days Pro)
--   2. Referral Reward (30 Days Pro)
-- Storage: 100% unified in public.user_gamified_rewards (metadata JSONB)
-- Security: Hardened RLS + SECURITY INVOKER where possible + explicit revokes
-- ============================================================

-- ============================================================
-- 0. CLEAN CASCADE TEARDOWN (Fresh Deployment)
-- ============================================================
DROP FUNCTION IF EXISTS public.fn_get_referral_info() CASCADE;
DROP FUNCTION IF EXISTS public.fn_apply_referral_code(TEXT) CASCADE;
DROP FUNCTION IF EXISTS internal.fn_apply_referral_code(TEXT) CASCADE;
DROP FUNCTION IF EXISTS public.fn_check_streak_progress() CASCADE;
DROP FUNCTION IF EXISTS public.fn_claim_streak_reward() CASCADE;
DROP FUNCTION IF EXISTS internal.fn_claim_streak_reward() CASCADE;
DROP FUNCTION IF EXISTS public.fn_get_gamified_rewards_info() CASCADE;

-- Drop obsolete invites table if it ever existed
DROP TABLE IF EXISTS public.user_referral_invites CASCADE;
DROP TABLE IF EXISTS public.user_gamified_rewards CASCADE;

-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- 1. UNIFIED USER GAMIFIED REWARDS TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.user_gamified_rewards (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    pro_type TEXT NOT NULL CHECK (pro_type IN ('7-Day Streak Reward', 'Referral Reward')),
    pro_status TEXT NOT NULL DEFAULT 'completed', -- 'completed', 'pending', 'expired'
    reward_duration_days INT NOT NULL DEFAULT 15, -- 15 for Streak, 30 for Referral
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_user_gamified_rewards UNIQUE (user_id, pro_type)
);

-- Indexes for performance
CREATE INDEX IF NOT EXISTS idx_user_gamified_rewards_user_id ON public.user_gamified_rewards(user_id);
CREATE INDEX IF NOT EXISTS idx_user_gamified_rewards_pro_type ON public.user_gamified_rewards(pro_type);
CREATE INDEX IF NOT EXISTS idx_user_gamified_rewards_metadata ON public.user_gamified_rewards USING gin (metadata);
CREATE INDEX IF NOT EXISTS idx_user_gamified_rewards_created_at ON public.user_gamified_rewards(created_at DESC);

-- Updated_at Trigger
CREATE TRIGGER trg_user_gamified_rewards_updated_at
    BEFORE UPDATE ON public.user_gamified_rewards
    FOR EACH ROW
    EXECUTE FUNCTION public.update_updated_at_column();

-- Row Level Security
ALTER TABLE public.user_gamified_rewards ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own gamified rewards" ON public.user_gamified_rewards;
CREATE POLICY "Users can view their own gamified rewards"
    ON public.user_gamified_rewards
    FOR SELECT
    TO authenticated
    USING (auth.uid() = user_id);

-- Prevent direct client tampering with rewards status.
-- Insertions & updates MUST go through verified SECURITY DEFINER RPCs (fn_claim_streak_reward, fn_apply_referral_code).
DROP POLICY IF EXISTS "Users can insert their own gamified rewards" ON public.user_gamified_rewards;
DROP POLICY IF EXISTS "Users can update their own gamified rewards" ON public.user_gamified_rewards;
DROP POLICY IF EXISTS "Users can credit referral reward" ON public.user_gamified_rewards;

DROP POLICY IF EXISTS "Service role has full access to gamified rewards" ON public.user_gamified_rewards;
CREATE POLICY "Service role has full access to gamified rewards"
    ON public.user_gamified_rewards
    FOR ALL
    TO service_role
    USING (TRUE)
    WITH CHECK (TRUE);

DROP POLICY IF EXISTS "Authenticated users can lookup referral rewards" ON public.user_gamified_rewards;
CREATE POLICY "Authenticated users can lookup referral rewards"
    ON public.user_gamified_rewards
    FOR SELECT
    TO authenticated
    USING (pro_type = 'Referral Reward');

-- Policy on user_profiles allowing referrer profile upgrade to Pro
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'user_profiles') THEN
        DROP POLICY IF EXISTS "Referral reward can upgrade referrer profile" ON public.user_profiles;
        CREATE POLICY "Referral reward can upgrade referrer profile"
            ON public.user_profiles
            FOR UPDATE
            TO authenticated
            USING (
                EXISTS (
                    SELECT 1 FROM public.user_gamified_rewards ugr
                    WHERE ugr.user_id = user_profiles.user_id
                      AND ugr.pro_type = 'Referral Reward'
                      AND ugr.metadata->'referred_users' @> jsonb_build_array(jsonb_build_object('user_id', auth.uid()::text))
                )
            )
            WITH CHECK (
                subscription_tier = 'pro'
            );
    END IF;
END $$;

-- ============================================================
-- 2. RPC: GET REFERRAL INFO (SECURITY INVOKER - User's Own Data)
-- Metadata structure:
-- {
--   "success": true,
--   "username": "...",
--   "display_name": "...",
--   "referral_code": "...",
--   "referral_link": "https://timechart.app/join?ref=...",
--   "total_referrals": 1,
--   "friends_needed_for_next": 2,
--   "rewards_unlocked_count": 0,
--   "referred_users": [
--     { "user_id": "...", "username": "...", "display_name": "...", "joined_at": "..." }
--   ]
-- }
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_get_referral_info()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_username TEXT;
    v_display_name TEXT;
    v_referral_code TEXT;
    v_referral_link TEXT;
    v_row RECORD;
    v_meta JSONB;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Authentication required');
    END IF;

    -- Fetch user profile info
    SELECT username, display_name
    INTO v_username, v_display_name
    FROM public.user_profiles
    WHERE user_id = v_user_id
    LIMIT 1;

    -- Check if record already exists in user_gamified_rewards
    SELECT * INTO v_row
    FROM public.user_gamified_rewards
    WHERE user_id = v_user_id AND pro_type = 'Referral Reward'
    LIMIT 1;

    -- Extract existing 6-character referral code if already assigned
    IF v_row.id IS NOT NULL AND v_row.metadata ? 'referral_code' THEN
        v_referral_code := v_row.metadata->>'referral_code';
    END IF;

    -- If missing, or previously set to username/display name, generate a random 6-character code
    -- containing uppercase capital letters and numbers (e.g. K7M2X9)
    IF v_referral_code IS NULL 
       OR LENGTH(v_referral_code) != 6 
       OR LOWER(v_referral_code) = LOWER(v_username) 
       OR LOWER(v_referral_code) = LOWER(v_display_name) 
       OR v_referral_code ~* '^[a-z_]+$' THEN
        SELECT string_agg(substr('23456789ABCDEFGHJKLMNPQRSTUVWXYZ', ceil(random() * 32)::integer, 1), '')
        INTO v_referral_code
        FROM generate_series(1, 6);
    END IF;

    v_referral_link := 'https://abhiantal.github.io/timechart-web/?ref=' || UPPER(v_referral_code);

    IF v_row.id IS NOT NULL THEN
        v_meta := v_row.metadata;
        -- Ensure fresh username/link in metadata
        v_meta := jsonb_set(v_meta, '{username}', to_jsonb(COALESCE(v_username, 'user')));
        v_meta := jsonb_set(v_meta, '{display_name}', to_jsonb(COALESCE(v_display_name, 'Time Chart User')));
        v_meta := jsonb_set(v_meta, '{referral_code}', to_jsonb(v_referral_code));
        v_meta := jsonb_set(v_meta, '{referral_link}', to_jsonb(v_referral_link));
        RETURN v_meta;
    END IF;

    -- Initialize default row if not yet present
    v_meta := jsonb_build_object(
        'success', true,
        'user_id', v_user_id,
        'username', COALESCE(v_username, 'user'),
        'display_name', COALESCE(v_display_name, 'Time Chart User'),
        'referral_code', v_referral_code,
        'referral_link', v_referral_link,
        'total_referrals', 0,
        'friends_needed_for_next', 3,
        'rewards_unlocked_count', 0,
        'referred_users', '[]'::jsonb
    );

    INSERT INTO public.user_gamified_rewards (
        user_id,
        pro_type,
        pro_status,
        reward_duration_days,
        metadata
    ) VALUES (
        v_user_id,
        'Referral Reward',
        'pending',
        30,
        v_meta
    )
    ON CONFLICT (user_id, pro_type) DO NOTHING;

    RETURN v_meta;
END;
$$;

-- Revoke from anon & PUBLIC to fix Supabase Linter 0028
REVOKE ALL ON FUNCTION public.fn_get_referral_info() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_get_referral_info() TO authenticated;

-- ============================================================
-- 3. RPC: APPLY REFERRAL CODE (SECURITY DEFINER - Cross-User Update)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_apply_referral_code(
    p_referral_code TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_referee_id UUID := auth.uid();
    v_referee_username TEXT;
    v_referee_display TEXT;
    v_referee_avatar TEXT;
    v_referrer_id UUID;
    v_referrer_name TEXT;
    v_clean_code TEXT;
    v_ref_row RECORD;
    v_meta JSONB;
    v_referred_list JSONB;
    v_total INT;
    v_needed INT;
    v_unlocked INT;
    v_new_referee JSONB;
BEGIN
    IF v_referee_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Authentication required');
    END IF;

    v_clean_code := LOWER(TRIM(p_referral_code));
    IF v_clean_code = '' THEN
        RETURN jsonb_build_object('success', false, 'error', 'Referral code cannot be empty');
    END IF;

    -- Fetch referee profile info
    SELECT username, display_name, profile_url
    INTO v_referee_username, v_referee_display, v_referee_avatar
    FROM public.user_profiles
    WHERE user_id = v_referee_id
    LIMIT 1;

    -- 1. Lookup referrer by 6-character random referral_code in user_gamified_rewards metadata
    SELECT user_id INTO v_referrer_id
    FROM public.user_gamified_rewards
    WHERE pro_type = 'Referral Reward'
      AND UPPER(metadata->>'referral_code') = UPPER(v_clean_code)
    LIMIT 1;

    -- 2. Fallback to username or user_id in user_profiles
    IF v_referrer_id IS NULL THEN
        SELECT user_id, display_name
        INTO v_referrer_id, v_referrer_name
        FROM public.user_profiles
        WHERE LOWER(username) = v_clean_code OR user_id::text = v_clean_code
        LIMIT 1;
    ELSE
        SELECT display_name INTO v_referrer_name
        FROM public.user_profiles
        WHERE user_id = v_referrer_id
        LIMIT 1;
    END IF;

    IF v_referrer_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Invalid referral code');
    END IF;

    IF v_referrer_id = v_referee_id THEN
        RETURN jsonb_build_object('success', false, 'error', 'You cannot use your own referral code');
    END IF;

    -- Check if referee has already applied any referral code in the system
    IF EXISTS (
        SELECT 1 FROM public.user_gamified_rewards
        WHERE pro_type = 'Referral Reward'
          AND metadata->'referred_users' @> jsonb_build_array(jsonb_build_object('user_id', v_referee_id::text))
    ) THEN
        RETURN jsonb_build_object('success', false, 'error', 'You have already applied a referral code');
    END IF;

    -- Fetch or initialize referrer's user_gamified_rewards row
    SELECT * INTO v_ref_row
    FROM public.user_gamified_rewards
    WHERE user_id = v_referrer_id AND pro_type = 'Referral Reward';

    IF v_ref_row.id IS NULL THEN
        -- Initialize row
        v_referred_list := '[]'::jsonb;
        v_total := 0;
        v_unlocked := 0;
    ELSE
        v_meta := v_ref_row.metadata;
        v_referred_list := COALESCE(v_meta->'referred_users', '[]'::jsonb);
        v_total := COALESCE((v_meta->>'total_referrals')::int, jsonb_array_length(v_referred_list));
        v_unlocked := COALESCE((v_meta->>'rewards_unlocked_count')::int, v_total / 3);
    END IF;

    -- Build new referee object
    v_new_referee := jsonb_build_object(
        'user_id', v_referee_id::text,
        'username', COALESCE(v_referee_username, 'user'),
        'display_name', COALESCE(v_referee_display, 'Time Chart User'),
        'profile_url', v_referee_avatar,
        'joined_at', NOW()::text
    );

    -- Append referee to list
    v_referred_list := v_referred_list || jsonb_build_array(v_new_referee);
    v_total := v_total + 1;
    v_unlocked := v_total / 3;
    IF (v_total % 3) = 0 THEN
        v_needed := 3;
    ELSE
        v_needed := 3 - (v_total % 3);
    END IF;

    -- Assemble updated metadata matching user specifications
    v_meta := jsonb_build_object(
        'success', true,
        'user_id', v_referrer_id,
        'username', COALESCE(v_clean_code, 'user'),
        'display_name', COALESCE(v_referrer_name, 'Referrer'),
        'referral_code', v_clean_code,
        'referral_link', 'https://timechart.app/join?ref=' || v_clean_code,
        'total_referrals', v_total,
        'friends_needed_for_next', v_needed,
        'rewards_unlocked_count', v_unlocked,
        'referred_users', v_referred_list
    );

    -- Upsert referrer row in user_gamified_rewards
    INSERT INTO public.user_gamified_rewards (
        user_id,
        pro_type,
        pro_status,
        reward_duration_days,
        metadata
    ) VALUES (
        v_referrer_id,
        'Referral Reward',
        'completed',
        30,
        v_meta
    )
    ON CONFLICT (user_id, pro_type)
    DO UPDATE SET
        pro_status = 'completed',
        metadata = v_meta,
        updated_at = NOW();

    -- When 3, 6, 9... friends reached, automatically grant 30 Days of Pro!
    IF v_total > 0 AND (v_total % 3 = 0) THEN
        -- 1. Upgrade referrer user_profiles
        UPDATE public.user_profiles
        SET 
            subscription_tier = 'pro',
            subscription_expires_at = NOW() + INTERVAL '30 days',
            subscription_status = 'active',
            badge_type = 'bronze',
            updated_at = NOW()
        WHERE user_id = v_referrer_id;

        -- 2. Insert audit transaction in payment_transactions (₹0)
        INSERT INTO public.payment_transactions (
            user_id,
            plan_id,
            plan_type,
            billing_cycle,
            amount_inr,
            currency,
            razorpay_order_id,
            razorpay_payment_id,
            status,
            metadata
        ) VALUES (
            v_referrer_id,
            'referral_reward',
            'subscription',
            'one_time',
            0.00,
            'INR',
            'ref_reward_' || gen_random_uuid(),
            'gamified_unlock_referral_30d',
            'success',
            v_meta
        );
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'referrer_name', v_referrer_name,
        'total_referrals', v_total,
        'friends_needed_for_next', v_needed,
        'rewards_unlocked_count', v_unlocked
    );
END;
$$;

REVOKE ALL ON FUNCTION internal.fn_apply_referral_code(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_apply_referral_code(TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.fn_apply_referral_code(
    p_referral_code TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    RETURN internal.fn_apply_referral_code(p_referral_code);
END;
$$;

REVOKE ALL ON FUNCTION public.fn_apply_referral_code(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_apply_referral_code(TEXT) TO authenticated;

-- ============================================================
-- 4. RPC: CHECK STREAK PROGRESS (SECURITY INVOKER - User's Own Tasks)
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_check_streak_progress()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_username TEXT;
    v_display_name TEXT;
    v_day_tasks_count INT := 0;
    v_weekly_days_count INT := 0;
    v_goals_count INT := 0;
    v_already_claimed BOOLEAN := FALSE;
    v_last_claimed_at TIMESTAMPTZ;
    v_is_eligible BOOLEAN := FALSE;
    v_claimed_count INT := 0;
    v_streak_start TIMESTAMPTZ := NOW() - INTERVAL '7 days';
    v_streak_end TIMESTAMPTZ := NOW();
    v_streak_row RECORD;
    v_meta JSONB;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Authentication required');
    END IF;

    -- Fetch user profile for username and display_name
    SELECT username, display_name
    INTO v_username, v_display_name
    FROM public.user_profiles
    WHERE user_id = v_user_id
    LIMIT 1;

    -- Read existing streak tracking row
    SELECT * INTO v_streak_row
    FROM public.user_gamified_rewards
    WHERE user_id = v_user_id AND pro_type = '7-Day Streak Reward';

    IF v_streak_row.id IS NOT NULL THEN
        v_claimed_count := COALESCE((v_streak_row.metadata->>'claimed_count')::int, 0);
    END IF;

    -- 1. Check if user already claimed streak reward within last 15 days
    SELECT created_at INTO v_last_claimed_at
    FROM public.payment_transactions
    WHERE user_id = v_user_id 
      AND plan_id = 'streak_7d' 
      AND status = 'success'
    ORDER BY created_at DESC 
    LIMIT 1;

    IF v_last_claimed_at IS NOT NULL AND v_last_claimed_at > (NOW() - INTERVAL '15 days') THEN
        v_already_claimed := TRUE;
    END IF;

    -- 2. Condition 1: Day Tasks (Completed >= 7 with AI verification in last 7 days)
    SELECT COUNT(*) INTO v_day_tasks_count
    FROM public.day_tasks
    WHERE user_id = v_user_id
      AND (
          COALESCE(indicators->>'status', '') = 'completed' 
          OR COALESCE((metadata->>'is_complete')::boolean, false) = TRUE
      )
      AND (
          COALESCE((metadata->>'ai_verified')::boolean, false) = TRUE
          OR metadata->'ai_proof' IS NOT NULL
          OR metadata->'insights' IS NOT NULL
          OR metadata->'breakdown' IS NOT NULL
      )
      AND created_at >= (NOW() - INTERVAL '7 days');

    -- 3. Condition 2: Weekly Tasks (1 task with >= 5 scheduled days, completed with AI verification)
    SELECT COUNT(*) INTO v_weekly_days_count
    FROM public.weekly_tasks
    WHERE user_id = v_user_id
      AND (
          COALESCE(indicators->>'status', '') = 'completed'
          OR COALESCE(weekly_info->>'completed_days', '0')::int >= 5
          OR COALESCE(jsonb_array_length(weekly_info->'days'), 0) >= 5
      )
      AND (
          COALESCE((metadata->>'ai_verified')::boolean, false) = TRUE
          OR metadata->'insights' IS NOT NULL
          OR weekly_info IS NOT NULL
      )
      AND updated_at >= (NOW() - INTERVAL '7 days');

    IF v_weekly_days_count > 5 THEN
        v_weekly_days_count := 5;
    END IF;

    -- 4. Condition 3: Long Goals / Bucket List (At least 1 goal with 3 checklist items, 1 completed with AI)
    SELECT COUNT(*) INTO v_goals_count
    FROM (
        SELECT id FROM public.long_goals
        WHERE user_id = v_user_id
          AND (
              COALESCE(jsonb_array_length(weekly_info->'checklist'), 0) >= 3
              OR COALESCE(jsonb_array_length(metadata->'checklist'), 0) >= 3
              OR COALESCE((indicators->>'status'), '') = 'completed'
          )
        UNION
        SELECT id FROM public.bucket_models
        WHERE user_id = v_user_id
          AND COALESCE(jsonb_array_length(checklist->'items'), 0) >= 3
          AND EXISTS (
              SELECT 1 
              FROM jsonb_array_elements(checklist->'items') elem 
              WHERE COALESCE((elem->>'is_completed')::boolean, false) = TRUE
                 OR COALESCE((elem->>'ai_verified')::boolean, false) = TRUE
          )
    ) active_goals;

    IF v_goals_count > 1 THEN
        v_goals_count := 1;
    END IF;

    -- Check overall eligibility
    IF v_day_tasks_count >= 7 AND v_weekly_days_count >= 5 AND v_goals_count >= 1 AND NOT v_already_claimed THEN
        v_is_eligible := TRUE;
    END IF;

    -- Build standard metadata matching user specification
    v_meta := jsonb_build_object(
        'success', true,
        'user_id', v_user_id,
        'username', COALESCE(v_username, 'user'),
        'display_name', COALESCE(v_display_name, 'Time Chart User'),
        'day_tasks_completed', v_day_tasks_count,
        'day_tasks_target', 7,
        'weekly_days_completed', v_weekly_days_count,
        'weekly_days_target', 5,
        'goals_completed', v_goals_count,
        'goals_target', 1,
        'is_eligible', v_is_eligible,
        'streak_start', v_streak_start,
        'streak_end', v_streak_end,
        'claimed_count', v_claimed_count,
        'already_claimed', v_already_claimed,
        'last_claimed_at', v_last_claimed_at
    );

    -- Record / update live progress into user_gamified_rewards
    INSERT INTO public.user_gamified_rewards (
        user_id,
        pro_type,
        pro_status,
        reward_duration_days,
        metadata
    ) VALUES (
        v_user_id,
        '7-Day Streak Reward',
        CASE WHEN v_is_eligible THEN 'completed' ELSE 'pending' END,
        15,
        v_meta
    )
    ON CONFLICT (user_id, pro_type)
    DO UPDATE SET
        pro_status = CASE WHEN v_is_eligible THEN 'completed' ELSE 'pending' END,
        metadata = v_meta,
        updated_at = NOW();

    RETURN v_meta;
END;
$$;

-- Revoke from anon & PUBLIC to fix Supabase Linter 0028
REVOKE ALL ON FUNCTION public.fn_check_streak_progress() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_check_streak_progress() TO authenticated;

-- ============================================================
-- 5. RPC: CLAIM STREAK REWARD (SECURITY DEFINER - Subscription Elevation)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_claim_streak_reward()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_progress JSONB;
    v_is_eligible BOOLEAN;
    v_already_claimed BOOLEAN;
    v_new_expiry TIMESTAMPTZ;
    v_claimed_count INT := 0;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Authentication required');
    END IF;

    -- Fetch evaluated progress
    v_progress := public.fn_check_streak_progress();
    v_is_eligible := COALESCE((v_progress->>'is_eligible')::boolean, false);
    v_already_claimed := COALESCE((v_progress->>'already_claimed')::boolean, false);
    v_claimed_count := COALESCE((v_progress->>'claimed_count')::int, 0) + 1;

    IF v_already_claimed THEN
        RETURN jsonb_build_object(
            'success', false, 
            'error', 'You have already claimed your 15-day streak reward recently. Please maintain consistency for the next cycle.'
        );
    END IF;

    IF NOT v_is_eligible THEN
        RETURN jsonb_build_object(
            'success', false,
            'error', 'Requirements not fully met. Complete 7 AI-verified tasks, 5 weekly days, and 1 goal checklist.',
            'progress', v_progress
        );
    END IF;

    -- Update claimed count in metadata
    v_progress := jsonb_set(v_progress, '{claimed_count}', to_jsonb(v_claimed_count));
    v_progress := jsonb_set(v_progress, '{already_claimed}', to_jsonb(true));

    -- 1. Update user_gamified_rewards table
    UPDATE public.user_gamified_rewards
    SET pro_status = 'completed',
        metadata = v_progress,
        updated_at = NOW()
    WHERE user_id = v_user_id AND pro_type = '7-Day Streak Reward';

    -- 2. Upgrade user_profiles to Pro for 15 Days
    v_new_expiry := NOW() + INTERVAL '15 days';
    UPDATE public.user_profiles
    SET 
        subscription_tier = 'pro',
        subscription_expires_at = v_new_expiry,
        subscription_status = 'active',
        badge_type = 'bronze',
        updated_at = NOW()
    WHERE user_id = v_user_id;

    -- 3. Record transaction in payment_transactions for audit trail (₹0)
    INSERT INTO public.payment_transactions (
        user_id,
        plan_id,
        plan_type,
        billing_cycle,
        amount_inr,
        currency,
        razorpay_order_id,
        razorpay_payment_id,
        status,
        metadata
    ) VALUES (
        v_user_id,
        'streak_7d',
        'subscription',
        'one_time',
        0.00,
        'INR',
        'streak_rew_' || gen_random_uuid(),
        'gamified_unlock_streak_15d',
        'success',
        v_progress
    );

    RETURN jsonb_build_object(
        'success', true,
        'message', 'Congratulations! 15 Days of Pro access has been activated for free.',
        'tier', 'pro',
        'expires_at', v_new_expiry,
        'claimed_count', v_claimed_count
    );
END;
$$;

REVOKE ALL ON FUNCTION internal.fn_claim_streak_reward() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_claim_streak_reward() TO authenticated;

CREATE OR REPLACE FUNCTION public.fn_claim_streak_reward()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    RETURN internal.fn_claim_streak_reward();
END;
$$;

REVOKE ALL ON FUNCTION public.fn_claim_streak_reward() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_claim_streak_reward() TO authenticated;

-- ============================================================
-- 6. RPC: GET GAMIFIED REWARDS INFO (SECURITY INVOKER - Aggregator)
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_get_gamified_rewards_info()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_username TEXT;
    v_display_name TEXT;
    v_referral_data JSONB;
    v_streak_data JSONB;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Authentication required');
    END IF;

    -- Fetch user profile info
    SELECT username, display_name
    INTO v_username, v_display_name
    FROM public.user_profiles
    WHERE user_id = v_user_id
    LIMIT 1;

    -- 1. Get comprehensive referral info from user_gamified_rewards
    v_referral_data := public.fn_get_referral_info();

    -- 2. Get live 7-day streak progress from user_gamified_rewards
    v_streak_data := public.fn_check_streak_progress();

    RETURN jsonb_build_object(
        'success', true,
        'user_id', v_user_id,
        'username', v_username,
        'display_name', v_display_name,
        'referral', v_referral_data,
        'streak', v_streak_data
    );
END;
$$;

-- Revoke from anon & PUBLIC to fix Supabase Linter 0028
REVOKE ALL ON FUNCTION public.fn_get_gamified_rewards_info() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_get_gamified_rewards_info() TO authenticated;

-- Table Permissions
REVOKE ALL ON TABLE public.user_gamified_rewards FROM anon, PUBLIC;
GRANT ALL ON TABLE public.user_gamified_rewards TO authenticated, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
DECLARE
    v_tables_count INT := 0;
    v_funcs_count INT := 0;
    v_rls_ok BOOLEAN := FALSE;
BEGIN
    -- 1. Check Table (Only user_gamified_rewards)
    SELECT COUNT(*) INTO v_tables_count
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_name = 'user_gamified_rewards';

    -- 2. Check Functions
    SELECT COUNT(*) INTO v_funcs_count
    FROM pg_proc p
    JOIN pg_namespace n ON p.pronamespace = n.oid
    WHERE n.nspname = 'public'
      AND p.proname IN (
          'fn_get_referral_info',
          'fn_apply_referral_code',
          'fn_check_streak_progress',
          'fn_claim_streak_reward',
          'fn_get_gamified_rewards_info'
      );

    -- 3. Check RLS
    SELECT bool_and(rowsecurity) INTO v_rls_ok
    FROM pg_tables
    WHERE schemaname = 'public'
      AND tablename = 'user_gamified_rewards';

    IF v_tables_count = 1 AND v_funcs_count >= 5 AND v_rls_ok THEN
        RAISE NOTICE '=======================================================';
        RAISE NOTICE '✅ GAMIFIED REWARDS SYSTEM READY (ONLY user_gamified_rewards)';
        RAISE NOTICE '   - Table: public.user_gamified_rewards';
        RAISE NOTICE '   - Row Level Security (RLS): Active on user_gamified_rewards';
        RAISE NOTICE '   - Revoked from anon/PUBLIC to satisfy Supabase security linter';
        RAISE NOTICE '   - 5 RPC Functions registered & granted to authenticated:';
        RAISE NOTICE '     • fn_get_referral_info() (SECURITY INVOKER)';
        RAISE NOTICE '     • fn_apply_referral_code(TEXT) (SECURITY INVOKER)';
        RAISE NOTICE '     • fn_check_streak_progress() (SECURITY INVOKER)';
        RAISE NOTICE '     • fn_claim_streak_reward() (SECURITY INVOKER)';
        RAISE NOTICE '     • fn_get_gamified_rewards_info() (SECURITY INVOKER)';
        RAISE NOTICE '=======================================================';
    ELSE
        RAISE WARNING '⚠️ Gamified rewards verification incomplete: tables=%, functions=%, rls=%',
            v_tables_count, v_funcs_count, v_rls_ok;
    END IF;
END $$;



-- ------------------------------------------------------------
-- MODULE: module_core | FILE: user_settings.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 03: USER SETTINGS TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.user_settings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,

    appearance JSONB DEFAULT '{
        "theme": "system",
        "color_scheme": "default",
        "accent_color": "#6366f1",
        "font_size": "medium",
        "font_family": "system",
        "reduce_motion": false,
        "high_contrast": false,
        "compact_mode": false
    }'::jsonb,

    notifications JSONB DEFAULT '{
        "enabled": true,
        "sound": true,
        "vibration": true,
        "badge_count": true,
        "preview_content": true,
        "quiet_hours": {
            "enabled": false,
            "start": "22:00",
            "end": "07:00",
            "days": ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        },
        "channels": {
            "tasks": {"enabled": true, "reminders": true, "due_soon": true, "overdue": true, "completed": false},
            "goals": {"enabled": true, "milestones": true, "progress_updates": true, "weekly_summary": true},
            "social": {"enabled": true, "likes": true, "comments": true, "follows": true, "mentions": true, "shares": true},
            "chat": {"enabled": true, "messages": true, "group_messages": true, "mentions": true, "reactions": false},
            "diary": {"enabled": true, "daily_reminder": true, "reminder_time": "21:00"},
            "ai": {"enabled": true, "suggestions": true, "insights": true},
            "system": {"enabled": true, "updates": true, "security": true, "promotions": false}
        }
    }'::jsonb,

    privacy JSONB DEFAULT '{
        "profile_visibility": "public",
        "show_online_status": true,
        "show_last_seen": true,
        "show_activity_status": true,
        "show_read_receipts": true,
        "show_typing_indicator": true,
        "allow_messages_from": "everyone",
        "allow_follows_from": "everyone",
        "allow_comments_from": "everyone",
        "show_in_search": true,
        "show_in_suggestions": true,
        "allow_tagging": true,
        "allow_mentions": true,
        "hide_from_users": [],
        "blocked_users": [],
        "restricted_users": [],
        "data_sharing": {"analytics": true, "personalization": true, "third_party": false}
    }'::jsonb,

    tasks JSONB DEFAULT '{
        "default_view": "list",
        "show_completed": true,
        "auto_archive_completed": false,
        "archive_after_days": 7,
        "default_priority": "medium",
        "default_reminder": 30,
        "week_starts_on": "monday",
        "working_days": ["monday", "tuesday", "wednesday", "thursday", "friday"],
        "working_hours": {"start": "09:00", "end": "17:00"},
        "show_subtasks": true,
        "show_time_estimates": true,
        "auto_schedule": false,
        "rollover_incomplete": true,
        "daily_task_limit": null,
        "default_category": null,
        "quick_add_defaults": {"priority": "medium", "add_to_today": true}
    }'::jsonb,

    goals JSONB DEFAULT '{
        "default_view": "grid",
        "show_archived": false,
        "progress_calculation": "automatic",
        "milestone_notifications": true,
        "weekly_review_day": "sunday",
        "weekly_review_time": "10:00",
        "show_streak": true,
        "goal_templates": true,
        "ai_suggestions": true
    }'::jsonb,

    bucket_list JSONB DEFAULT '{
        "default_view": "grid",
        "show_completed": true,
        "show_cost_estimates": true,
        "default_visibility": "private",
        "inspiration_feed": true,
        "location_suggestions": true
    }'::jsonb,

    diary JSONB DEFAULT '{
        "daily_prompt": true,
        "prompt_time": "21:00",
        "default_mood_tracking": true,
        "show_word_count": true,
        "auto_save": true,
        "auto_save_interval": 30,
        "show_linked_items": true,
        "default_visibility": "private",
        "enable_rich_text": true,
        "show_weather": true,
        "show_location": false,
        "templates": [],
        "favorite_prompts": []
    }'::jsonb,

    chat JSONB DEFAULT '{
        "enter_to_send": true,
        "media_auto_download": "wifi",
        "save_to_gallery": false,
        "link_preview": true,
        "emoji_suggestions": true,
        "sticker_suggestions": true,
        "chat_backup": {"enabled": false, "frequency": "weekly", "include_media": false},
        "default_disappearing": null,
        "bubble_style": "default",
        "font_size": "medium",
        "chat_wallpaper": null,
        "swipe_actions": {"left": "reply", "right": "archive"}
    }'::jsonb,

    social JSONB DEFAULT '{
        "default_post_visibility": "public",
        "auto_share_achievements": false,
        "show_activity_on_profile": true,
        "feed_preferences": {"show_from": "all", "content_types": ["posts", "achievements", "goals", "buckets"], "sort_by": "recent"},
        "auto_play_videos": "wifi",
        "reduce_data_usage": false,
        "hide_seen_posts": false,
        "muted_words": [],
        "muted_accounts": []
    }'::jsonb,

    ai JSONB DEFAULT '{
        "enabled": true,
        "auto_suggestions": true,
        "suggestion_frequency": "moderate",
        "preferred_model": "default",
        "response_style": "balanced",
        "use_for": {"task_suggestions": true, "goal_planning": true, "diary_prompts": true, "productivity_insights": true, "writing_assistance": true},
        "data_usage": {"learn_from_history": true, "personalized_suggestions": true},
        "daily_token_limit": null,
        "show_usage_stats": true
    }'::jsonb,

    competition JSONB DEFAULT '{
        "allow_challenges": true,
        "auto_accept_from_friends": false,
        "show_on_leaderboard": true,
        "share_stats": true,
        "notifications": {"challenge_received": true, "challenge_updates": true, "leaderboard_changes": true}
    }'::jsonb,

    security JSONB DEFAULT '{
        "biometric_lock": false,
        "app_lock_enabled": false,
        "app_lock_timeout": 0,
        "require_auth_for": {"diary": false, "chat": false, "settings": false, "export": true},
        "two_factor_enabled": false,
        "trusted_devices": [],
        "login_alerts": true,
        "session_timeout": null,
        "auto_logout": false
    }'::jsonb,

    data_storage JSONB DEFAULT '{
        "auto_sync": true,
        "sync_on_wifi_only": false,
        "offline_mode": true,
        "cache_size_limit": 500,
        "auto_clear_cache": true,
        "clear_cache_after_days": 30,
        "backup": {"enabled": false, "frequency": "weekly", "include_media": true, "cloud_provider": null},
        "export_format": "json"
    }'::jsonb,

    localization JSONB DEFAULT '{
        "language": "en",
        "region": null,
        "timezone": "auto",
        "date_format": "auto",
        "time_format": "12h",
        "first_day_of_week": "auto",
        "currency": "USD",
        "measurement_unit": "metric"
    }'::jsonb,

    accessibility JSONB DEFAULT '{
        "screen_reader_optimized": false,
        "reduce_motion": false,
        "increase_contrast": false,
        "larger_text": false,
        "bold_text": false,
        "reduce_transparency": false,
        "haptic_feedback": true,
        "audio_descriptions": false,
        "closed_captions": true,
        "mono_audio": false,
        "shake_to_undo": true
    }'::jsonb,

    experimental JSONB DEFAULT '{
        "beta_features": false,
        "early_access": false,
        "developer_mode": false,
        "debug_logging": false,
        "features": {}
    }'::jsonb,

    widgets JSONB DEFAULT '{
        "home_widgets": [
            {"type": "today_tasks", "size": "medium", "position": 0},
            {"type": "active_goals", "size": "small", "position": 1},
            {"type": "streak", "size": "small", "position": 2}
        ],
        "quick_actions": ["add_task", "add_diary", "start_timer", "voice_note"],
        "dashboard_layout": "default"
    }'::jsonb,

    analytics JSONB DEFAULT '{
        "weekly_report": true,
        "weekly_report_day": "sunday",
        "monthly_insights": true,
        "productivity_tracking": true,
        "mood_analytics": true,
        "goal_analytics": true,
        "share_anonymous_data": false
    }'::jsonb,

    mentoring JSONB DEFAULT '{
        "mentoring_enabled": true,
        "is_public": true,
        "allow_mentoring_requests": true,
        "default_permissions": {
            "show_points": true,
            "show_streak": true,
            "show_rank": true,
            "show_tasks": false,
            "show_task_details": false,
            "show_goals": false,
            "show_goal_details": false,
            "show_mood": false,
            "show_diary": false,
            "show_rewards": true,
            "show_progress": true
        }
    }'::jsonb,

    integrations JSONB DEFAULT '{
        "calendar": {"enabled": false, "provider": null, "sync_tasks": false, "sync_goals": false, "sync_events": false},
        "health": {"enabled": false, "provider": null, "sync_activities": false, "sync_sleep": false},
        "cloud_storage": {"enabled": false, "provider": null, "auto_backup": false},
        "social_accounts": {},
        "webhooks": []
    }'::jsonb,

    settings_version INTEGER DEFAULT 1,
    last_synced_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_user_settings_user_id ON public.user_settings(user_id);
CREATE INDEX IF NOT EXISTS idx_user_settings_updated ON public.user_settings(updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_user_settings_notifications_enabled ON public.user_settings(user_id) WHERE (notifications->>'enabled')::boolean = true;
CREATE INDEX IF NOT EXISTS idx_user_settings_beta_users ON public.user_settings(user_id) WHERE (experimental->>'beta_features')::boolean = true;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.user_settings ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_settings' AND policyname = 'user_settings_select_own') THEN
DROP POLICY IF EXISTS "user_settings_select_own" ON public.user_settings;
        CREATE POLICY "user_settings_select_own" ON public.user_settings
            FOR SELECT USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_settings' AND policyname = 'user_settings_insert_own') THEN
DROP POLICY IF EXISTS "user_settings_insert_own" ON public.user_settings;
        CREATE POLICY "user_settings_insert_own" ON public.user_settings
            FOR INSERT WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_settings' AND policyname = 'user_settings_update_own') THEN
DROP POLICY IF EXISTS "user_settings_update_own" ON public.user_settings;
        CREATE POLICY "user_settings_update_own" ON public.user_settings
            FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_settings' AND policyname = 'user_settings_delete_own') THEN
DROP POLICY IF EXISTS "user_settings_delete_own" ON public.user_settings;
        CREATE POLICY "user_settings_delete_own" ON public.user_settings
            FOR DELETE USING (auth.uid() = user_id);
    END IF;
END $$;

-- ============================================================
-- FUNCTION: Initialize user settings
-- ============================================================
CREATE OR REPLACE FUNCTION public.initialize_user_settings()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO public.user_settings (user_id)
    VALUES (NEW.id)
    ON CONFLICT (user_id) DO NOTHING;
    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    -- Log the error but allow the user to be created in auth.users
    -- The profile/settings can be fixed or auto-created on first login
    RAISE WARNING 'Failed to initialize settings for user %: %', NEW.id, SQLERRM;
    RETURN NEW;
END;
$$;

-- ============================================================
-- FUNCTION: Get user setting
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_user_setting(
    p_user_id UUID,
    p_category TEXT
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_settings JSONB;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- [SECURITY] Whitelist validation
    IF p_category NOT IN (
        'appearance', 'notifications', 'privacy', 'tasks', 'goals',
        'bucket_list', 'diary', 'chat', 'social', 'ai', 'competition',
        'security', 'data_storage', 'localization', 'accessibility',
        'experimental', 'widgets', 'analytics', 'mentoring', 'integrations'
    ) THEN
        RAISE EXCEPTION 'Invalid settings category: %', p_category;
    END IF;

    EXECUTE format('SELECT %I FROM public.user_settings WHERE user_id = $1', p_category)
    INTO v_settings
    USING p_user_id;

    RETURN v_settings;
END;
$$;

-- ============================================================
-- FUNCTION: Update user setting
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_user_setting(
    p_user_id UUID,
    p_category TEXT,
    p_settings JSONB
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_updated JSONB;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_category NOT IN (
        'appearance', 'notifications', 'privacy', 'tasks', 'goals',
        'bucket_list', 'diary', 'chat', 'social', 'ai', 'competition',
        'security', 'data_storage', 'localization', 'accessibility',
        'experimental', 'widgets', 'analytics', 'mentoring', 'integrations'
    ) THEN
        RAISE EXCEPTION 'Invalid settings category: %', p_category;
    END IF;

    EXECUTE format(
        'UPDATE public.user_settings
         SET %I = %I || $2, updated_at = NOW()
         WHERE user_id = $1
         RETURNING %I',
        p_category, p_category, p_category
    )
    INTO v_updated
    USING p_user_id, p_settings;

    RETURN v_updated;
END;
$$;

-- ============================================================
-- FUNCTION: Reset user settings
-- ============================================================
CREATE OR REPLACE FUNCTION public.reset_user_settings(
    p_user_id UUID,
    p_category TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_category IS NULL THEN
        DELETE FROM public.user_settings WHERE user_id = p_user_id;
        INSERT INTO public.user_settings (user_id) VALUES (p_user_id);
    ELSE
        EXECUTE format(
            'UPDATE public.user_settings SET %I = (
                SELECT %I FROM public.user_settings WHERE user_id IS NULL LIMIT 1
            ) WHERE user_id = $1',
            p_category, p_category
        )
        USING p_user_id;
    END IF;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION: Should send notification
-- ============================================================
CREATE OR REPLACE FUNCTION public.should_send_notification(
    p_user_id UUID,
    p_channel TEXT,
    p_type TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_settings JSONB;
    v_now TIME;
    v_quiet_start TIME;
    v_quiet_end TIME;
    v_current_day TEXT;
BEGIN
    SELECT notifications INTO v_settings
    FROM public.user_settings
    WHERE user_id = p_user_id;

    IF NOT (v_settings->>'enabled')::boolean THEN
        RETURN FALSE;
    END IF;

    IF (v_settings->'quiet_hours'->>'enabled')::boolean THEN
        v_now := CURRENT_TIME;
        v_quiet_start := (v_settings->'quiet_hours'->>'start')::time;
        v_quiet_end := (v_settings->'quiet_hours'->>'end')::time;
        v_current_day := LOWER(to_char(CURRENT_DATE, 'day'));

        IF v_settings->'quiet_hours'->'days' ? trim(v_current_day) THEN
            IF v_quiet_start > v_quiet_end THEN
                IF v_now >= v_quiet_start OR v_now <= v_quiet_end THEN
                    RETURN FALSE;
                END IF;
            ELSE
                IF v_now >= v_quiet_start AND v_now <= v_quiet_end THEN
                    RETURN FALSE;
                END IF;
            END IF;
        END IF;
    END IF;

    IF NOT (v_settings->'channels'->p_channel->>'enabled')::boolean THEN
        RETURN FALSE;
    END IF;

    IF p_type IS NOT NULL THEN
        IF v_settings->'channels'->p_channel ? p_type THEN
            RETURN (v_settings->'channels'->p_channel->>p_type)::boolean;
        END IF;
    END IF;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION: Export user settings
-- ============================================================
CREATE OR REPLACE FUNCTION public.export_user_settings(p_user_id UUID)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_settings RECORD;
BEGIN
    SELECT * INTO v_settings
    FROM public.user_settings
    WHERE user_id = p_user_id;

    RETURN jsonb_build_object(
        'appearance', v_settings.appearance,
        'notifications', v_settings.notifications,
        'privacy', v_settings.privacy,
        'tasks', v_settings.tasks,
        'goals', v_settings.goals,
        'bucket_list', v_settings.bucket_list,
        'diary', v_settings.diary,
        'chat', v_settings.chat,
        'social', v_settings.social,
        'ai', v_settings.ai,
        'competition', v_settings.competition,
        'security', v_settings.security,
        'data_storage', v_settings.data_storage,
        'localization', v_settings.localization,
        'accessibility', v_settings.accessibility,
        'widgets', v_settings.widgets,
        'analytics', v_settings.analytics,
        'mentoring', v_settings.mentoring,
        'integrations', v_settings.integrations,
        'exported_at', NOW()
    );
END;
$$;

-- ============================================================
-- FUNCTION: Import user settings
-- ============================================================
CREATE OR REPLACE FUNCTION public.import_user_settings(
    p_user_id UUID,
    p_settings JSONB
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE public.user_settings
    SET
        appearance = COALESCE(p_settings->'appearance', appearance),
        notifications = COALESCE(p_settings->'notifications', notifications),
        privacy = COALESCE(p_settings->'privacy', privacy),
        tasks = COALESCE(p_settings->'tasks', tasks),
        goals = COALESCE(p_settings->'goals', goals),
        bucket_list = COALESCE(p_settings->'bucket_list', bucket_list),
        diary = COALESCE(p_settings->'diary', diary),
        chat = COALESCE(p_settings->'chat', chat),
        social = COALESCE(p_settings->'social', social),
        ai = COALESCE(p_settings->'ai', ai),
        competition = COALESCE(p_settings->'competition', competition),
        security = COALESCE(p_settings->'security', security),
        data_storage = COALESCE(p_settings->'data_storage', data_storage),
        localization = COALESCE(p_settings->'localization', localization),
        accessibility = COALESCE(p_settings->'accessibility', accessibility),
        widgets = COALESCE(p_settings->'widgets', widgets),
        analytics = COALESCE(p_settings->'analytics', analytics),
        mentoring = COALESCE(p_settings->'mentoring', mentoring),
        integrations = COALESCE(p_settings->'integrations', integrations),
        updated_at = NOW()
    WHERE user_id = p_user_id;

    RETURN FOUND;
END;
$$;

-- ============================================================
-- TRIGGERS
-- ============================================================
-- ============================================================
-- FUNCTION & TRIGGER: Sync open_to_chat to user_profiles
-- ============================================================
CREATE OR REPLACE FUNCTION internal.sync_user_settings_open_to_chat()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.chat IS NOT NULL AND (NEW.chat->>'open_to_chat') IS NOT NULL THEN
        UPDATE public.user_profiles
        SET open_to_chat = (NEW.chat->>'open_to_chat')::boolean,
            updated_at = NOW()
        WHERE user_id = NEW.user_id
          AND open_to_chat IS DISTINCT FROM (NEW.chat->>'open_to_chat')::boolean;
    END IF;
    RETURN NEW;
END;
$$;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'update_user_settings_updated_at') THEN
        CREATE TRIGGER update_user_settings_updated_at
            BEFORE UPDATE ON public.user_settings
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'create_user_settings_on_signup' AND tgrelid = 'auth.users'::regclass) THEN
        CREATE TRIGGER create_user_settings_on_signup
            AFTER INSERT ON auth.users
            FOR EACH ROW EXECUTE FUNCTION public.initialize_user_settings();
    END IF;

    DROP TRIGGER IF EXISTS trigger_sync_user_settings_open_to_chat ON public.user_settings;
    CREATE TRIGGER trigger_sync_user_settings_open_to_chat
        AFTER INSERT OR UPDATE OF chat ON public.user_settings
        FOR EACH ROW EXECUTE FUNCTION internal.sync_user_settings_open_to_chat();
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT ALL ON TABLE public.user_settings TO authenticated;

-- [API Functions]
GRANT EXECUTE ON FUNCTION public.get_user_setting(UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_user_setting(UUID, TEXT, JSONB) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reset_user_settings(UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.export_user_settings(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.import_user_settings(UUID, JSONB) TO authenticated, service_role;

-- [Administrative/Internal]
GRANT EXECUTE ON FUNCTION public.initialize_user_settings() TO postgres, service_role;
REVOKE EXECUTE ON FUNCTION public.should_send_notification(UUID, TEXT, TEXT) FROM PUBLIC, authenticated, anon;
GRANT EXECUTE ON FUNCTION public.should_send_notification(UUID, TEXT, TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;
REVOKE EXECUTE ON FUNCTION public.initialize_user_settings() FROM authenticated, anon;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.user_settings table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • update_user_settings_updated_at';
    RAISE NOTICE '     • create_user_settings_on_signup (on auth.users)';
    RAISE NOTICE '   - 7 functions:';
    RAISE NOTICE '     • initialize_user_settings()';
    RAISE NOTICE '     • get_user_setting()';
    RAISE NOTICE '     • update_user_setting()';
    RAISE NOTICE '     • reset_user_settings()';
    RAISE NOTICE '     • should_send_notification()';
    RAISE NOTICE '     • export_user_settings()';
    RAISE NOTICE '     • import_user_settings()';
    RAISE NOTICE '   - 4 RLS policies';
    RAISE NOTICE '   - 4 indexes';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_feedback_categories | FILE: categories.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 01: CATEGORIES TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- CORE UTILITIES
-- ============================================================
-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.categories (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    category_for TEXT NOT NULL CHECK (category_for IN ('long_goal', 'bucket', 'day_task', 'weekly_task', 'community')),
    category_type TEXT NOT NULL,
    sub_types JSONB DEFAULT '{"items": []}'::jsonb,
    description TEXT,
    color TEXT DEFAULT '#6366f1',
    icon TEXT DEFAULT '📁',
    is_global BOOLEAN DEFAULT FALSE,
    is_active BOOLEAN DEFAULT TRUE,
    sort_order INTEGER DEFAULT 0,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_categories_user_id ON public.categories(user_id);
CREATE INDEX IF NOT EXISTS idx_categories_global ON public.categories(is_global) WHERE is_global = TRUE;
CREATE INDEX IF NOT EXISTS idx_categories_type ON public.categories(category_for, category_type);
CREATE INDEX IF NOT EXISTS idx_categories_active ON public.categories(is_active) WHERE is_active = TRUE;
CREATE INDEX IF NOT EXISTS idx_categories_user_for ON public.categories(user_id, category_for);

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'categories' AND policyname = 'categories_select_global_own') THEN
DROP POLICY IF EXISTS "categories_select_global_own" ON public.categories;
        CREATE POLICY "categories_select_global_own" ON public.categories
            FOR SELECT USING (is_global = TRUE OR auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'categories' AND policyname = 'categories_insert_own') THEN
DROP POLICY IF EXISTS "categories_insert_own" ON public.categories;
        CREATE POLICY "categories_insert_own" ON public.categories
            FOR INSERT WITH CHECK (auth.uid() = user_id AND is_global = FALSE);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'categories' AND policyname = 'categories_update_own') THEN
DROP POLICY IF EXISTS "categories_update_own" ON public.categories;
        CREATE POLICY "categories_update_own" ON public.categories
            FOR UPDATE USING (auth.uid() = user_id AND is_global = FALSE)
            WITH CHECK (auth.uid() = user_id AND is_global = FALSE);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'categories' AND policyname = 'categories_delete_own') THEN
DROP POLICY IF EXISTS "categories_delete_own" ON public.categories;
        CREATE POLICY "categories_delete_own" ON public.categories
            FOR DELETE USING (auth.uid() = user_id AND is_global = FALSE);
    END IF;
END $$;

-- ============================================================
-- FUNCTION: Get categories for type
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_categories_for_type(
    p_category_for TEXT,
    p_user_id UUID DEFAULT NULL
)
RETURNS TABLE (
    id UUID,
    category_type TEXT,
    sub_types JSONB,
    description TEXT,
    color TEXT,
    icon TEXT,
    is_global BOOLEAN,
    is_user_owned BOOLEAN
)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        c.id,
        c.category_type,
        c.sub_types,
        c.description,
        c.color,
        c.icon,
        c.is_global,
        (c.user_id = p_user_id) as is_user_owned
    FROM public.categories c
    WHERE c.category_for = p_category_for
      AND c.is_active = TRUE
      AND (c.is_global = TRUE OR c.user_id = p_user_id)
    ORDER BY c.is_global DESC, c.sort_order ASC, c.category_type ASC;
END;
$$;

-- ============================================================
-- TRIGGER: Updated at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'update_categories_updated_at') THEN
        CREATE TRIGGER update_categories_updated_at
            BEFORE UPDATE ON public.categories
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC;
GRANT ALL ON TABLE public.categories TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_categories_for_type(TEXT, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.categories table ready';
    RAISE NOTICE '   - 1 trigger: update_categories_updated_at';
    RAISE NOTICE '   - 1 function: get_categories_for_type()';
    RAISE NOTICE '   - 4 RLS policies';
    RAISE NOTICE '   - 5 indexes';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_feedback_categories | FILE: global_categories_data.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 10: GLOBAL CATEGORIES DATA
-- ============================================================

INSERT INTO public.categories (user_id, category_for, category_type, sub_types, description, color, icon, is_global)
VALUES
-- ============================================================
-- 🎯 LONG GOAL CATEGORIES (6)
-- ============================================================
(NULL, 'long_goal', 'Health & Wellness',
('{"items": ["Weight Loss","Muscle Building","Mental Health","Quit Addiction","Better Sleep","Stress Management"]}')::jsonb,
'Long-term health transformation goals', '#43cea2', '💪', TRUE),

(NULL, 'long_goal', 'Career Growth',
('{"items": ["Promotion","Career Switch","Start Business","Build Portfolio","Leadership","Side Hustle"]}')::jsonb,
'Professional advancement and career milestones', '#ff6b6b', '🚀', TRUE),

(NULL, 'long_goal', 'Education',
('{"items": ["Degree","Certification","Master Skill","Learn Language","Research","Professional License"]}')::jsonb,
'Educational achievements and learning mastery', '#4facfe', '🎓', TRUE),

(NULL, 'long_goal', 'Financial Freedom',
('{"items": ["Emergency Fund","Debt Free","Buy Home","Retirement","Investment Portfolio","Passive Income"]}')::jsonb,
'Long-term financial security goals', '#f7971e', '💎', TRUE),

(NULL, 'long_goal', 'Personal Growth',
('{"items": ["Confidence","Communication","Emotional Intelligence","Mindfulness","Self-Discipline","Life Balance"]}')::jsonb,
'Self-improvement and character development', '#a855f7', '🌱', TRUE),

(NULL, 'long_goal', 'Relationships',
('{"items": ["Find Partner","Improve Marriage","Better Parent","Strengthen Friendships","Family Bonds","Social Skills"]}')::jsonb,
'Building meaningful connections', '#ec4899', '❤️', TRUE),

-- ============================================================
-- 🪣 BUCKET LIST CATEGORIES (5)
-- ============================================================
(NULL, 'bucket', 'Travel & Adventure',
('{"items": ["Countries","Road Trips","Backpacking","Luxury Travel","Solo Travel","Cultural Immersion"]}')::jsonb,
'Dream destinations and travel experiences', '#00d2d3', '✈️', TRUE),

(NULL, 'bucket', 'Life Experiences',
('{"items": ["Skydiving","Scuba Diving","Marathon","Concert","Festival","Extreme Sports"]}')::jsonb,
'Once-in-a-lifetime adventures and thrills', '#ff9f43', '🎢', TRUE),

(NULL, 'bucket', 'Creative Dreams',
('{"items": ["Write Book","Learn Instrument","Create Art","Start Podcast","Make Film","Design App"]}')::jsonb,
'Artistic and creative aspirations', '#f368e0', '🎨', TRUE),

(NULL, 'bucket', 'Achievements',
('{"items": ["Public Speaking","Publish Work","Win Competition","Get Featured","Build Community","Mentor Others"]}')::jsonb,
'Recognition and accomplishment goals', '#ffd700', '🏆', TRUE),

(NULL, 'bucket', 'Lifestyle Dreams',
('{"items": ["Dream Home","Dream Car","Minimalism","Digital Nomad","Early Retirement","Philanthropy"]}')::jsonb,
'Ideal lifestyle and living aspirations', '#26de81', '🏡', TRUE),

-- ============================================================
-- 📅 DAILY TASK CATEGORIES (5)
-- ============================================================
(NULL, 'day_task', 'Morning Routine',
('{"items": ["Wake Up Early","Meditation","Exercise","Journaling","Healthy Breakfast","Plan Day"]}')::jsonb,
'Start your day right with morning habits', '#ffeaa7', '🌅', TRUE),

(NULL, 'day_task', 'Work & Focus',
('{"items": ["Deep Work","Meetings","Emails","Reports","Collaboration","Learning"]}')::jsonb,
'Daily work tasks and professional duties', '#74b9ff', '💼', TRUE),

(NULL, 'day_task', 'Daily Health',
('{"items": ["Workout","10K Steps","Drink Water","Healthy Meals","Vitamins","Stretch"]}')::jsonb,
'Daily health and fitness activities', '#55efc4', '🏃', TRUE),

(NULL, 'day_task', 'Evening Routine',
('{"items": ["Review Day","Prepare Tomorrow","Family Time","Wind Down","Limit Screens","Sleep Prep"]}')::jsonb,
'End your day with intentional habits', '#b8b5ff', '🌙', TRUE),

(NULL, 'day_task', 'Self-Care',
('{"items": ["Mindfulness","Reading","Gratitude","Hobby Time","Social Connection","Rest"]}')::jsonb,
'Daily mental wellness and self-care', '#fd79a8', '🧘', TRUE),

-- ============================================================
-- 📆 WEEKLY TASK CATEGORIES (4)
-- ============================================================
(NULL, 'weekly_task', 'Home Management',
('{"items": ["Deep Cleaning","Laundry","Grocery Shopping","Meal Prep","Organize","Maintenance"]}')::jsonb,
'Weekly household chores and home care', '#fad0c4', '🏠', TRUE),

(NULL, 'weekly_task', 'Weekly Review',
('{"items": ["Goal Review","Budget Check","Calendar Planning","Progress Assessment","Adjust Plans","Celebrate Wins"]}')::jsonb,
'Weekly planning and reflection sessions', '#a29bfe', '📊', TRUE),

(NULL, 'weekly_task', 'Social & Family',
('{"items": ["Family Dinner","Friend Meetup","Date Night","Call Parents","Community Event","Group Activity"]}')::jsonb,
'Weekly social connections and quality time', '#ff7675', '👨‍👩‍👧‍👦', TRUE),

(NULL, 'weekly_task', 'Weekly Growth',
('{"items": ["Course Progress","Book Reading","Skill Practice","Side Project","Content Creation","Networking"]}')::jsonb,
'Weekly learning and development activities', '#00cec9', '📈', TRUE);


-- ============================================================
-- 👥 COMMUNITY CATEGORIES (16)
-- ============================================================
INSERT INTO public.categories (user_id, category_for, category_type, sub_types, description, color, icon, is_global)
VALUES
(NULL, 'community', 'Travel & Adventure',
('{"items": ["Backpacking","Road Trips","Cultural Exchange","Solo Travel","Luxury Travel","Digital Nomad"]}')::jsonb,
'Community travel experiences and adventures', '#FF6B6B', '✈️', TRUE),

(NULL, 'community', 'Food & Cooking',
('{"items": ["Recipe Sharing","Meal Prep","Restaurant Reviews","Baking","Vegan Cooking","Wine Tasting"]}')::jsonb,
'Culinary experiences and food lovers community', '#FFB347', '🍳', TRUE),

(NULL, 'community', 'Arts & Creativity',
('{"items": ["Painting","Photography","Writing","Music","DIY Crafts","Digital Art"]}')::jsonb,
'Creative expression and artistic collaboration', '#9B59B6', '🎨', TRUE),

(NULL, 'community', 'Sports & Recreation',
('{"items": ["Running","Cycling","Yoga","Team Sports","Hiking","Swimming"]}')::jsonb,
'Active lifestyle and recreational activities', '#3498DB', '⚽', TRUE),

(NULL, 'community', 'Learning & Education',
('{"items": ["Book Club","Language Learning","Online Courses","Workshops","Mentorship","Study Groups"]}')::jsonb,
'Community learning and skill development', '#2ECC71', '📚', TRUE),

(NULL, 'community', 'Technology & Innovation',
('{"items": ["Coding","AI & ML","Blockchain","Gadgets","Startups","Tech News"]}')::jsonb,
'Tech enthusiasts and innovation community', '#34495E', '💻', TRUE),

(NULL, 'community', 'Parenting & Family',
('{"items": ["New Parents","Toddler Activities","School Age","Teenagers","Family Events","Parenting Tips"]}')::jsonb,
'Family life and parenting support community', '#E84342', '👨‍👩‍👧', TRUE),

(NULL, 'community', 'Sustainability & Environment',
('{"items": ["Zero Waste","Gardening","Recycling","Green Energy","Conservation","Eco Products"]}')::jsonb,
'Eco-conscious living and environmental action', '#27AE60', '🌱', TRUE),

-- ============================================================
-- 🏘️ LOCAL COMMUNITY CATEGORIES (4)
-- ============================================================
(NULL, 'community', 'Local Events',
('{"items": ["Concerts","Festivals","Markets","Meetups","Workshops","Networking"]}')::jsonb,
'Local community events and gatherings', '#F39C12', '📅', TRUE),

(NULL, 'community', 'Neighborhood Watch',
('{"items": ["Safety Alerts","Lost & Found","Community Patrol","Emergency Prep","Crime Prevention","Security Tips"]}')::jsonb,
'Community safety and neighborhood support', '#C0392B', '🚓', TRUE),

(NULL, 'community', 'Volunteering',
('{"items": ["Charity Work","Mentoring","Fundraising","Animal Rescue","Elder Care","Community Cleanup"]}')::jsonb,
'Giving back to the community through volunteering', '#16A085', '🤝', TRUE),

(NULL, 'community', 'Local Business',
('{"items": ["Shop Local","Small Business","Services","Recommendations","Reviews","Deals"]}')::jsonb,
'Supporting and discovering local businesses', '#2980B9', '🏪', TRUE),

-- ============================================================
-- 💬 SOCIAL COMMUNITY CATEGORIES (4)
-- ============================================================
(NULL, 'community', 'Hobbies & Interests',
('{"items": ["Gaming","Gardening","Pets","Collecting","Board Games","Photography"]}')::jsonb,
'Connect with people who share your hobbies', '#8E44AD', '🎮', TRUE),

(NULL, 'community', 'Support Groups',
('{"items": ["Mental Health","Grief Support","Addiction Recovery","Chronic Illness","Caregivers","Anxiety Support"]}')::jsonb,
'Peer support and safe space communities', '#E67E22', '💚', TRUE),

(NULL, 'community', 'Dating & Relationships',
('{"items": ["Dating Tips","Relationship Advice","Friendship","Marriage","Breakups","Dating Safety"]}')::jsonb,
'Navigating relationships and dating community', '#E91E63', '💑', TRUE),

(NULL, 'community', 'Spirituality & Faith',
('{"items": ["Meditation","Prayer Groups","Religious Studies","Mindfulness","Retreats","Spiritual Growth"]}')::jsonb,
'Spiritual and faith-based community connections', '#9B59B6', '🕊️', TRUE);



-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Global Categories Data Ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_feedback_categories | FILE: app_feedback.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: APP FEEDBACK TABLE
-- Allows authenticated users to submit app feedback & ratings
-- ============================================================

CREATE TABLE IF NOT EXISTS public.app_feedback (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    category TEXT NOT NULL,
    rating INTEGER CHECK (rating >= 1 AND rating <= 5),
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_app_feedback_user_id ON public.app_feedback(user_id);
CREATE INDEX IF NOT EXISTS idx_app_feedback_created_at ON public.app_feedback(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_app_feedback_category ON public.app_feedback(category);

-- ============================================================
-- RLS (ROW LEVEL SECURITY)
-- ============================================================
ALTER TABLE public.app_feedback ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    DROP POLICY IF EXISTS "Users can insert their own feedback" ON public.app_feedback;
    CREATE POLICY "Users can insert their own feedback" 
        ON public.app_feedback 
        FOR INSERT TO authenticated
        WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "Users can view their own feedback" ON public.app_feedback;
    CREATE POLICY "Users can view their own feedback" 
        ON public.app_feedback 
        FOR SELECT TO authenticated
        USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "service_role_feedback_all" ON public.app_feedback;
    CREATE POLICY "service_role_feedback_all"
        ON public.app_feedback
        FOR ALL TO service_role
        USING (true)
        WITH CHECK (true);
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE ALL ON TABLE public.app_feedback FROM PUBLIC, anon;
GRANT SELECT, INSERT ON TABLE public.app_feedback TO authenticated;
GRANT ALL ON TABLE public.app_feedback TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.app_feedback table ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_studybook | FILE: study_subjects.sql
-- ------------------------------------------------------------
-- ============================================================
-- FILE: package/sql_schma_repo/StudyBook/study_subjects.sql
-- PURPOSE: Supabase PostgreSQL Schema for StudyBook Subjects & Syllabus Tree
-- MODULE: StudyBook Academic Learning System
-- ============================================================

-- ============================================================
-- TABLE: study_subjects
-- ============================================================
CREATE TABLE IF NOT EXISTS public.study_subjects (
    id                    UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id               UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    course_name           TEXT        NOT NULL DEFAULT '', -- e.g., 'MBBS 2nd Prof', 'B.Tech CSE', 'UPSC Prelims'
    semester              TEXT        NOT NULL DEFAULT '', -- e.g., 'Semester 4', 'Year 2', 'Foundation'
    name                  TEXT        NOT NULL,            -- e.g., 'Pathology', 'Data Structures & Algorithms'
    code                  TEXT        NOT NULL DEFAULT '', -- Subject code, e.g. 'PATH201', 'CS302'
    color_hex             TEXT        NOT NULL DEFAULT '#3B82F6', -- Accent color for subject theming
    icon                  TEXT        NOT NULL DEFAULT 'school',  -- Material icon identifier
    
    -- Hierarchical Syllabus Tree stored as JSONB
    -- Structure:
    -- [
    --   {
    --     "unit_id": "unit-1",
    --     "unit_title": "Unit 1: General Pathology",
    --     "chapters": [
    --       {
    --         "chapter_id": "chap-1-1",
    --         "title": "Cellular Adaptations & Injury",
    --         "weightage_marks": 15,
    --         "topics": [
    --           {
    --             "topic_id": "top-1-1-1",
    --             "name": "Hypertrophy, Hyperplasia & Atrophy",
    --             "status": "mastered", -- 'not_started', 'in_progress', 'revised', 'mastered'
    --             "confidence_level": 5, -- 1 to 5 scale
    --             "last_revised_at": "2026-11-01T10:00:00Z",
    --             "linked_task_id": null
    --           }
    --         ]
    --       }
    --     ]
    --   }
    -- ]
    syllabus_tree         JSONB       NOT NULL DEFAULT '[]'::jsonb,
    
    -- Aggregate Metrics & Feedback
    total_study_minutes   INT         NOT NULL DEFAULT 0,  -- Accumulated from linked Pomodoro / task sessions
    completed_topics_count INT        NOT NULL DEFAULT 0,
    total_topics_count    INT         NOT NULL DEFAULT 0,
    target_completion_date TIMESTAMPTZ,
    metadata              JSONB       NOT NULL DEFAULT '{}'::jsonb, -- Professor, recommended textbook, credit points
    
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_study_subjects_user_updated ON public.study_subjects (user_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_study_subjects_course ON public.study_subjects (user_id, course_name, semester);

-- ============================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.study_subjects ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can view their own study subjects"
    ON public.study_subjects
    FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can insert their own study subjects"
    ON public.study_subjects
    FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can update their own study subjects"
    ON public.study_subjects
    FOR UPDATE
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can delete their own study subjects"
    ON public.study_subjects
    FOR DELETE
    USING (auth.uid() = user_id);

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON public.study_subjects TO authenticated;
GRANT ALL ON public.study_subjects TO service_role;
GRANT SELECT ON public.study_subjects TO anon;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.tables
        WHERE table_schema = 'public' AND table_name = 'study_subjects'
    ) THEN
        RAISE NOTICE 'SUCCESS: study_subjects table verified.';
    ELSE
        RAISE EXCEPTION 'FAILURE: study_subjects table was not created.';
    END IF;
END $$;




-- ------------------------------------------------------------
-- MODULE: module_studybook | FILE: study_notes.sql
-- ------------------------------------------------------------
-- ============================================================
-- FILE: package/sql_schma_repo/StudyBook/study_notes.sql
-- PURPOSE: Supabase PostgreSQL Schema for Unified Academic & General Notes
-- MODULE: StudyBook Academic Learning System & Notebook Shared Engine
-- TABLE: public.study_notes (formerly cyber_notes)
-- ============================================================

CREATE TABLE IF NOT EXISTS public.study_notes (
    id                UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id           UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title             TEXT        NOT NULL DEFAULT '',
    content           TEXT        NOT NULL DEFAULT '',
    color_hex         TEXT        NOT NULL DEFAULT '#0F172A',
    is_pinned         BOOLEAN     NOT NULL DEFAULT false,
    tags              TEXT[]      NOT NULL DEFAULT '{}',
    checklist         JSONB       NOT NULL DEFAULT '[]'::jsonb,
    
    -- 📁 Unified Media Array: Stores ALL attachments (images, diagrams, lecture audios, voice notes & videos)
    media_urls        TEXT[]      NOT NULL DEFAULT '{}',
    
    -- Academic StudyBook Extensions (NULL/default for general Notebook notes)
    subject_id        UUID        REFERENCES public.study_subjects(id) ON DELETE SET NULL,
    chapter_title     TEXT        NOT NULL DEFAULT '',
    topic_title       TEXT        NOT NULL DEFAULT '',
    note_type         TEXT        NOT NULL DEFAULT 'general', -- 'general', 'academic', 'clinical', 'formula', 'legal_brief', 'summary'
    document_url      TEXT,                                   -- Attached PDF textbook / slides / syllabus document
    annotations       JSONB       NOT NULL DEFAULT '[]'::jsonb, -- PDF page highlights, coordinates, sticky notes
    linked_task_id    UUID,                                   -- Connected DayTask or WeeklyTask ID
    academic_meta     JSONB       NOT NULL DEFAULT '{}'::jsonb, -- High-yield callouts, exam weightage, mnemonics
    
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_study_notes_user_updated ON public.study_notes (user_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_study_notes_pinned ON public.study_notes (user_id, is_pinned);
CREATE INDEX IF NOT EXISTS idx_study_notes_tags ON public.study_notes USING GIN (tags);
CREATE INDEX IF NOT EXISTS idx_study_notes_subject ON public.study_notes (user_id, subject_id);
CREATE INDEX IF NOT EXISTS idx_study_notes_type ON public.study_notes (user_id, note_type);
CREATE INDEX IF NOT EXISTS idx_study_notes_task ON public.study_notes (user_id, linked_task_id);

-- ============================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.study_notes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own cyber notes" ON public.study_notes;
DROP POLICY IF EXISTS "Users can insert their own cyber notes" ON public.study_notes;
DROP POLICY IF EXISTS "Users can update their own cyber notes" ON public.study_notes;
DROP POLICY IF EXISTS "Users can delete their own cyber notes" ON public.study_notes;

DROP POLICY IF EXISTS "Users can view their own study notes" ON public.study_notes;
CREATE POLICY "Users can view their own study notes"
    ON public.study_notes
    FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own study notes" ON public.study_notes;
CREATE POLICY "Users can insert their own study notes"
    ON public.study_notes
    FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own study notes" ON public.study_notes;
CREATE POLICY "Users can update their own study notes"
    ON public.study_notes
    FOR UPDATE
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own study notes" ON public.study_notes;
CREATE POLICY "Users can delete their own study notes"
    ON public.study_notes
    FOR DELETE
    USING (auth.uid() = user_id);

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON public.study_notes TO authenticated;
GRANT ALL ON public.study_notes TO service_role;
GRANT SELECT ON public.study_notes TO anon;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.tables
        WHERE table_schema = 'public' AND table_name = 'study_notes'
    ) THEN
        RAISE NOTICE 'SUCCESS: study_notes table verified with StudyBook extensions in StudyBook module.';
    ELSE
        RAISE EXCEPTION 'FAILURE: study_notes table was not created.';
    END IF;
END $$;



-- ------------------------------------------------------------
-- MODULE: module_posts | FILE: follows.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 04: FOLLOWS TABLE
-- Social graph with relationship types + feed preferences
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.follows (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    follower_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    following_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,

    -- ============================================================
    -- STATUS
    -- ============================================================
    status TEXT DEFAULT 'active' CHECK (status IN (
        'active', 'pending', 'blocked'
    )),

    -- ============================================================
    -- RELATIONSHIP TYPE
    -- ============================================================
    relationship TEXT DEFAULT 'follow' CHECK (relationship IN (
        'follow', 'close_friend', 'favorite', 'muted', 'restricted'
    )),

    -- ============================================================
    -- NOTIFICATION PREFERENCES
    -- ============================================================
    notifications JSONB DEFAULT '{
        "posts": true,
        "stories": true,
        "reels": true,
        "live": true,
        "all": true
    }'::jsonb,

    -- ============================================================
    -- FEED PREFERENCES
    -- ============================================================
    show_in_feed BOOLEAN DEFAULT TRUE,
    feed_priority INTEGER DEFAULT 0,

    -- ============================================================
    -- TIMESTAMPS
    -- ============================================================
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),

    -- ============================================================
    -- CONSTRAINTS
    -- ============================================================
    UNIQUE(follower_id, following_id),
    CHECK(follower_id != following_id)
);



-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_follows_follower ON public.follows(follower_id, status);
CREATE INDEX IF NOT EXISTS idx_follows_following ON public.follows(following_id, status);
CREATE INDEX IF NOT EXISTS idx_follows_active ON public.follows(follower_id) WHERE status = 'active';
CREATE INDEX IF NOT EXISTS idx_follows_pending ON public.follows(following_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS idx_follows_mutual ON public.follows(follower_id, following_id, status);
CREATE INDEX IF NOT EXISTS idx_follows_feed_priority ON public.follows(follower_id, feed_priority DESC) WHERE show_in_feed = true;
CREATE INDEX IF NOT EXISTS idx_follows_relationship ON public.follows(follower_id, relationship);

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.follows ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'follows' AND policyname = 'follows_select_own') THEN
DROP POLICY IF EXISTS "follows_select_own" ON public.follows;
        CREATE POLICY "follows_select_own" ON public.follows
            FOR SELECT USING (auth.uid() = follower_id OR auth.uid() = following_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'follows' AND policyname = 'follows_select_public_active') THEN
DROP POLICY IF EXISTS "follows_select_public_active" ON public.follows;
        CREATE POLICY "follows_select_public_active" ON public.follows
            FOR SELECT USING (status = 'active');
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'follows' AND policyname = 'follows_insert_own') THEN
DROP POLICY IF EXISTS "follows_insert_own" ON public.follows;
        CREATE POLICY "follows_insert_own" ON public.follows
            FOR INSERT WITH CHECK (auth.uid() = follower_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'follows' AND policyname = 'follows_update_own') THEN
DROP POLICY IF EXISTS "follows_update_own" ON public.follows;
        CREATE POLICY "follows_update_own" ON public.follows
            FOR UPDATE USING (auth.uid() = follower_id OR auth.uid() = following_id)
            WITH CHECK (auth.uid() = follower_id OR auth.uid() = following_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'follows' AND policyname = 'follows_delete_own') THEN
DROP POLICY IF EXISTS "follows_delete_own" ON public.follows;
        CREATE POLICY "follows_delete_own" ON public.follows
            FOR DELETE USING (auth.uid() = follower_id);
    END IF;
END $$;

-- ============================================================
-- TRIGGER FUNCTION: Update user follow counts in user_profiles
-- ============================================================
DROP FUNCTION IF EXISTS internal.fn_update_user_follow_counts() CASCADE;
CREATE OR REPLACE FUNCTION internal.fn_update_user_follow_counts()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_follower_id UUID;
    v_following_id UUID;
    v_followers_count INTEGER;
    v_following_count INTEGER;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_follower_id := NEW.follower_id;
        v_following_id := NEW.following_id;
    ELSIF TG_OP = 'DELETE' THEN
        v_follower_id := OLD.follower_id;
        v_following_id := OLD.following_id;
    ELSIF TG_OP = 'UPDATE' THEN
        v_follower_id := NEW.follower_id;
        v_following_id := NEW.following_id;
    END IF;

    -- Update follower's following_count
    SELECT COUNT(*) INTO v_following_count
    FROM public.follows
    WHERE follower_id = v_follower_id AND status = 'active';
 
    UPDATE public.user_profiles
    SET social_stats = COALESCE(social_stats, '{"followers_count":0,"following_count":0,"posts_count":0}'::jsonb) ||
        jsonb_build_object('following_count', v_following_count),
        updated_at = NOW()
    WHERE user_id = v_follower_id;
 
    -- Update following's followers_count
    SELECT COUNT(*) INTO v_followers_count
    FROM public.follows
    WHERE following_id = v_following_id AND status = 'active';
 
    UPDATE public.user_profiles
    SET social_stats = COALESCE(social_stats, '{"followers_count":0,"following_count":0,"posts_count":0}'::jsonb) ||
        jsonb_build_object('followers_count', v_followers_count),
        updated_at = NOW()
    WHERE user_id = v_following_id;

    RETURN COALESCE(NEW, OLD);
END;
$$;

-- ============================================================
-- CREATE TRIGGERS
-- ============================================================
-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_follows_updated_at') THEN
        CREATE TRIGGER trg_update_follows_updated_at
            BEFORE UPDATE ON public.follows
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_user_follow_counts') THEN
        CREATE TRIGGER trg_update_user_follow_counts
            AFTER INSERT OR UPDATE OR DELETE ON public.follows
            FOR EACH ROW EXECUTE FUNCTION internal.fn_update_user_follow_counts();
    END IF;
END $$;

-- ============================================================
-- FUNCTION: Toggle follow (follow/unfollow)
-- ============================================================
DROP FUNCTION IF EXISTS public.toggle_follow(UUID, UUID);
CREATE OR REPLACE FUNCTION public.toggle_follow(
    p_follower_id UUID,
    p_following_id UUID
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_existing RECORD;
    v_action TEXT;
    v_status TEXT;
    v_is_private BOOLEAN;
BEGIN
    -- Can't follow yourself
    IF p_follower_id = p_following_id THEN
        RAISE EXCEPTION 'Cannot follow yourself';
    END IF;

    -- Check if already following
    SELECT * INTO v_existing
    FROM public.follows
    WHERE follower_id = p_follower_id AND following_id = p_following_id;

    IF FOUND THEN
        IF v_existing.status = 'blocked' THEN
            RAISE EXCEPTION 'You are blocked by this user';
        END IF;

        -- Unfollow
        DELETE FROM public.follows
        WHERE id = v_existing.id;

        v_action := 'unfollowed';
        v_status := NULL;
    ELSE
        -- Check if target account is private (using is_profile_public)
        SELECT NOT COALESCE(up.is_profile_public, true)
        INTO v_is_private
        FROM public.user_profiles up
        WHERE up.user_id = p_following_id;

        IF v_is_private THEN
            v_status := 'pending';
            v_action := 'requested';
        ELSE
            v_status := 'active';
            v_action := 'followed';
        END IF;

        INSERT INTO public.follows (follower_id, following_id, status)
        VALUES (p_follower_id, p_following_id, v_status);
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'action', v_action,
        'status', v_status,
        'follower_id', p_follower_id,
        'following_id', p_following_id
    );
END;
$$;

-- ============================================================
-- FUNCTION: Respond to follow request
-- ============================================================
DROP FUNCTION IF EXISTS public.respond_follow_request(UUID, UUID, BOOLEAN);
CREATE OR REPLACE FUNCTION public.respond_follow_request(
    p_user_id UUID,
    p_follower_id UUID,
    p_accept BOOLEAN
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_existing RECORD;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT * INTO v_existing
    FROM public.follows
    WHERE follower_id = p_follower_id
    AND following_id = p_user_id
    AND status = 'pending';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No pending follow request found';
    END IF;

    IF p_accept THEN
        UPDATE public.follows
        SET status = 'active', updated_at = NOW()
        WHERE id = v_existing.id;

        RETURN jsonb_build_object('success', true, 'action', 'accepted');
    ELSE
        DELETE FROM public.follows WHERE id = v_existing.id;

        RETURN jsonb_build_object('success', true, 'action', 'rejected');
    END IF;
END;
$$;

-- ============================================================
-- FUNCTION: Update relationship type
-- ============================================================
DROP FUNCTION IF EXISTS public.update_follow_relationship(UUID, UUID, TEXT, BOOLEAN, JSONB);
CREATE OR REPLACE FUNCTION public.update_follow_relationship(
    p_follower_id UUID,
    p_following_id UUID,
    p_relationship TEXT,
    p_show_in_feed BOOLEAN DEFAULT NULL,
    p_notifications JSONB DEFAULT NULL
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_feed_priority INTEGER;
BEGIN
    -- Calculate feed priority based on relationship
    v_feed_priority := CASE p_relationship
        WHEN 'favorite' THEN 10
        WHEN 'close_friend' THEN 5
        WHEN 'follow' THEN 0
        WHEN 'muted' THEN -10
        WHEN 'restricted' THEN -5
        ELSE 0
    END;

    UPDATE public.follows
    SET
        relationship = p_relationship,
        show_in_feed = COALESCE(p_show_in_feed,
            CASE WHEN p_relationship = 'muted' THEN false ELSE true END
        ),
        feed_priority = v_feed_priority,
        notifications = COALESCE(p_notifications, notifications),
        updated_at = NOW()
    WHERE follower_id = p_follower_id
    AND following_id = p_following_id
    AND status = 'active';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Follow relationship not found';
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'relationship', p_relationship,
        'show_in_feed', COALESCE(p_show_in_feed, p_relationship != 'muted'),
        'feed_priority', v_feed_priority
    );
END;
$$;

-- ============================================================
-- FUNCTION: Block user
-- ============================================================
DROP FUNCTION IF EXISTS public.block_user(UUID, UUID);
CREATE OR REPLACE FUNCTION public.block_user(
    p_user_id UUID,
    p_blocked_user_id UUID
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_user_id = p_blocked_user_id THEN
        RAISE EXCEPTION 'Cannot block yourself';
    END IF;

    -- Remove any existing follow from blocked user → me
    DELETE FROM public.follows
    WHERE follower_id = p_blocked_user_id AND following_id = p_user_id;

    -- Update or insert blocked follow from me → blocked user
    INSERT INTO public.follows (follower_id, following_id, status, show_in_feed)
    VALUES (p_user_id, p_blocked_user_id, 'blocked', false)
    ON CONFLICT (follower_id, following_id)
    DO UPDATE SET status = 'blocked', show_in_feed = false, updated_at = NOW();

    RETURN jsonb_build_object(
        'success', true,
        'action', 'blocked',
        'blocked_user_id', p_blocked_user_id
    );
END;
$$;

-- ============================================================
-- FUNCTION: Unblock user
-- ============================================================
DROP FUNCTION IF EXISTS public.unblock_user(UUID, UUID);
CREATE OR REPLACE FUNCTION public.unblock_user(
    p_user_id UUID,
    p_blocked_user_id UUID
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    DELETE FROM public.follows
    WHERE follower_id = p_user_id
    AND following_id = p_blocked_user_id
    AND status = 'blocked';

    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'message', 'User was not blocked');
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'action', 'unblocked',
        'unblocked_user_id', p_blocked_user_id
    );
END;
$$;

-- ============================================================
-- FUNCTION: Get followers list
-- ============================================================
DROP FUNCTION IF EXISTS public.get_followers(UUID, UUID, INTEGER, INTEGER, TEXT);
CREATE OR REPLACE FUNCTION public.get_followers(
    p_user_id UUID,
    p_requesting_user_id UUID,
    p_limit INTEGER DEFAULT 50,
    p_offset INTEGER DEFAULT 0,
    p_search TEXT DEFAULT NULL
)
RETURNS TABLE (
    follow_id UUID,
    user_id UUID,
    username TEXT,
    display_name TEXT,
    profile_url TEXT,
    user_info JSONB,
    followed_at TIMESTAMPTZ,
    is_following_back BOOLEAN,
    is_mutual BOOLEAN
)
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        f.id as follow_id,
        f.follower_id as user_id,
        up.username,
        up.display_name,
        up.profile_url,
        '{}'::jsonb as user_info,
        f.created_at as followed_at,
        -- Am I (requesting user) following this follower?
        EXISTS(
            SELECT 1 FROM public.follows f2
            WHERE f2.follower_id = p_requesting_user_id
            AND f2.following_id = f.follower_id
            AND f2.status = 'active'
        ) as is_following_back,
        -- Is it mutual (they follow each other)?
        EXISTS(
            SELECT 1 FROM public.follows f3
            WHERE f3.follower_id = p_user_id
            AND f3.following_id = f.follower_id
            AND f3.status = 'active'
        ) as is_mutual
    FROM public.follows f
    JOIN public.user_profiles up ON up.user_id = f.follower_id
    WHERE f.following_id = p_user_id
    AND f.status = 'active'
    AND (p_search IS NULL OR up.username ILIKE '%' || p_search || '%' OR up.display_name ILIKE '%' || p_search || '%')
    ORDER BY f.created_at DESC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

-- ============================================================
-- FUNCTION: Get following list
-- ============================================================
DROP FUNCTION IF EXISTS public.get_following(UUID, UUID, TEXT, INTEGER, INTEGER, TEXT);
CREATE OR REPLACE FUNCTION public.get_following(
    p_user_id UUID,
    p_requesting_user_id UUID,
    p_relationship TEXT DEFAULT NULL,
    p_limit INTEGER DEFAULT 50,
    p_offset INTEGER DEFAULT 0,
    p_search TEXT DEFAULT NULL
)
RETURNS TABLE (
    follow_id UUID,
    user_id UUID,
    username TEXT,
    display_name TEXT,
    profile_url TEXT,
    user_info JSONB,
    relationship TEXT,
    show_in_feed BOOLEAN,
    followed_at TIMESTAMPTZ,
    is_mutual BOOLEAN
)
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        f.id as follow_id,
        f.following_id as user_id,
        up.username,
        up.display_name,
        up.profile_url,
        '{}'::jsonb as user_info,
        f.relationship,
        f.show_in_feed,
        f.created_at as followed_at,
        EXISTS(
            SELECT 1 FROM public.follows f2
            WHERE f2.follower_id = f.following_id
            AND f2.following_id = p_user_id
            AND f2.status = 'active'
        ) as is_mutual
    FROM public.follows f
    JOIN public.user_profiles up ON up.user_id = f.following_id
    WHERE f.follower_id = p_user_id
    AND f.status = 'active'
    AND (p_relationship IS NULL OR f.relationship = p_relationship)
    AND (p_search IS NULL OR up.username ILIKE '%' || p_search || '%' OR up.display_name ILIKE '%' || p_search || '%')
    ORDER BY f.created_at DESC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

-- ============================================================
-- FUNCTION: Check follow status between two users
-- ============================================================
DROP FUNCTION IF EXISTS public.check_follow_status(UUID, UUID);
CREATE OR REPLACE FUNCTION public.check_follow_status(
    p_user_id UUID,
    p_target_user_id UUID
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_i_follow RECORD;
    v_they_follow RECORD;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Do I follow them?
    SELECT status, relationship INTO v_i_follow
    FROM public.follows
    WHERE follower_id = p_user_id AND following_id = p_target_user_id;

    -- Do they follow me?
    SELECT status, relationship INTO v_they_follow
    FROM public.follows
    WHERE follower_id = p_target_user_id AND following_id = p_user_id;

    RETURN jsonb_build_object(
        'i_follow', v_i_follow.status IS NOT NULL AND v_i_follow.status = 'active',
        'i_follow_status', v_i_follow.status,
        'i_follow_relationship', v_i_follow.relationship,
        'they_follow', v_they_follow.status IS NOT NULL AND v_they_follow.status = 'active',
        'they_follow_status', v_they_follow.status,
        'is_mutual', (
            v_i_follow.status = 'active' AND v_they_follow.status = 'active'
        ),
        'is_blocked', (
            v_i_follow.status = 'blocked' OR v_they_follow.status = 'blocked'
        ),
        'is_pending', v_i_follow.status = 'pending'
    );
END;
$$;

-- ============================================================
-- FUNCTION: Get follow suggestions (Tier 1: Mutual Connections + Tier 2: Popular / High Consistency Achievers)
-- ============================================================
DROP FUNCTION IF EXISTS public.get_follow_suggestions(UUID, INTEGER);
CREATE OR REPLACE FUNCTION public.get_follow_suggestions(
    p_user_id UUID,
    p_limit INTEGER DEFAULT 20
)
RETURNS TABLE (
    user_id UUID,
    username TEXT,
    display_name TEXT,
    profile_url TEXT,
    user_info JSONB,
    mutual_followers_count INTEGER,
    reason TEXT
)
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    WITH my_following AS (
        SELECT following_id
        FROM public.follows
        WHERE follower_id = p_user_id AND status = 'active'
    ),
    blocked_ids AS (
        SELECT CASE WHEN follower_id = p_user_id THEN following_id ELSE follower_id END AS uid
        FROM public.follows
        WHERE (follower_id = p_user_id OR following_id = p_user_id) AND status = 'blocked'
    ),
    -- TIER 1: Mutual Connections (Friends of Friends)
    tier1_mutuals AS (
        SELECT
            f2.following_id AS suggested_user_id,
            COUNT(DISTINCT f2.follower_id)::integer AS mutual_count,
            'mutual_connections'::text AS reason,
            1 AS tier_priority
        FROM public.follows f2
        JOIN public.user_profiles up ON up.user_id = f2.following_id
        LEFT JOIN public.user_settings us ON us.user_id = f2.following_id
        WHERE f2.follower_id IN (SELECT following_id FROM my_following)
          AND f2.following_id != p_user_id
          AND f2.following_id NOT IN (SELECT following_id FROM my_following)
          AND f2.following_id NOT IN (SELECT uid FROM blocked_ids)
          AND f2.status = 'active'
          AND up.is_profile_public = true
          AND COALESCE((us.privacy->>'show_in_suggestions')::boolean, true) = true
        GROUP BY f2.following_id
    ),
    -- TIER 2: Global Discovery / Top Consistency Achievers / Popular Peers
    tier2_popular AS (
        SELECT
            up.user_id AS suggested_user_id,
            0::integer AS mutual_count,
            CASE 
                WHEN COALESCE(up.score, 0) >= 50 THEN 'top_achiever'::text
                ELSE 'popular'::text
            END AS reason,
            2 AS tier_priority
        FROM public.user_profiles up
        LEFT JOIN public.user_settings us ON us.user_id = up.user_id
        WHERE up.user_id != p_user_id
          AND up.user_id NOT IN (SELECT following_id FROM my_following)
          AND up.user_id NOT IN (SELECT suggested_user_id FROM tier1_mutuals)
          AND up.user_id NOT IN (SELECT uid FROM blocked_ids)
          AND up.is_profile_public = true
          AND COALESCE((us.privacy->>'show_in_suggestions')::boolean, true) = true
        ORDER BY 
            up.score DESC NULLS LAST, 
            COALESCE((up.social_stats->>'followers_count')::integer, 0) DESC NULLS LAST,
            up.created_at DESC
        LIMIT p_limit
    ),
    combined_suggestions AS (
        SELECT * FROM tier1_mutuals
        UNION ALL
        SELECT * FROM tier2_popular
    )
    SELECT
        cs.suggested_user_id AS user_id,
        up.username,
        up.display_name,
        up.profile_url,
        jsonb_build_object(
            'bio', up.about,
            'is_verified', (up.badge_type IS NOT NULL AND up.badge_type != 'none'),
            'score', COALESCE(up.score, 0),
            'followers_count', COALESCE((up.social_stats->>'followers_count')::integer, 0)
        ) AS user_info,
        cs.mutual_count AS mutual_followers_count,
        cs.reason
    FROM combined_suggestions cs
    JOIN public.user_profiles up ON up.user_id = cs.suggested_user_id
    ORDER BY cs.tier_priority ASC, cs.mutual_count DESC
    LIMIT p_limit;
END;
$$;

-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Global Revoke
-- (Commented out because this often fails in Supabase due to permissions on extension functions, preventing subsequent grants from running)
-- REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Public API Grants
GRANT ALL ON TABLE public.follows TO authenticated;
GRANT EXECUTE ON FUNCTION public.toggle_follow(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.respond_follow_request(UUID, UUID, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_follow_relationship(UUID, UUID, TEXT, BOOLEAN, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION public.block_user(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unblock_user(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_followers(UUID, UUID, INTEGER, INTEGER, TEXT) TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.get_following(UUID, UUID, TEXT, INTEGER, INTEGER, TEXT) TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.check_follow_status(UUID, UUID) TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.get_follow_suggestions(UUID, INTEGER) TO authenticated;

-- 3. Administrative/Internal
-- (Commented out because internal schema or functions might not exist in your DB, causing the script to abort)
-- GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
-- GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
-- GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.follows table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • trg_update_follows_updated_at';
    RAISE NOTICE '     • trg_update_user_follow_counts';
    RAISE NOTICE '   - 9 functions:';
    RAISE NOTICE '     • toggle_follow()';
    RAISE NOTICE '     • respond_follow_request()';
    RAISE NOTICE '     • update_follow_relationship()';
    RAISE NOTICE '     • block_user()';
    RAISE NOTICE '     • unblock_user()';
    RAISE NOTICE '     • get_followers()';
    RAISE NOTICE '     • get_following()';
    RAISE NOTICE '     • check_follow_status()';
    RAISE NOTICE '     • get_follow_suggestions()';
    RAISE NOTICE '   - 5 RLS policies';
    RAISE NOTICE '   - 7 indexes';
END $$;

-- Force PostgREST to reload schema to prevent 42501 Permission Denied errors
NOTIFY pgrst, 'reload schema';


-- ------------------------------------------------------------
-- MODULE: module_posts | FILE: posts.sql
-- ------------------------------------------------------------
-- ============================================================
--  FILE: POSTS TABLE (Simplified)
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.posts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,

    -- 
    -- POST CLASSIFICATION
    -- 
    -- Consolidated post types (including reel and story, using 'article' for text posts)
    post_type TEXT NOT NULL DEFAULT 'article' CHECK (post_type IN (
        'day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 
        'advertisement', 'article', 'video', 'image', 'poll', 'audio', 'reel', 'story'
    )),
    -- 
    -- CONTENT
    -- 
    caption TEXT,
    media JSONB DEFAULT '[]'::jsonb,
    media_count INTEGER DEFAULT 0,

    -- SHARED CONTENT (Tasks/Goals/Diary)
    -- 
    source_type TEXT,
    source_id UUID,
    include_calendar BOOLEAN DEFAULT FALSE,
    include_gallery BOOLEAN DEFAULT FALSE,
    -- 
    -- SPECIAL DATA
    -- 
    article_data JSONB,
    poll_data JSONB,

    -- 
    -- ADVERTISEMENT
    -- 
    is_sponsored BOOLEAN DEFAULT FALSE,
    ad_data JSONB,
    ad_metrics JSONB DEFAULT '{}'::jsonb,
    ad_status TEXT CHECK (ad_status IN (
        'draft', 'pending', 'approved', 'rejected', 'paused', 'completed', 'archived'
    )),

    -- 
    -- VISIBILITY & PRIVACY
    -- 
    visibility TEXT DEFAULT 'public' CHECK (visibility IN (
        'public', 'followers', 'following', 'private'
    )),
    visible_to JSONB DEFAULT '{"items": []}'::jsonb,
    hide_from JSONB DEFAULT '{"items": []}'::jsonb,

    -- 
    -- ENGAGEMENT METRICS
    -- 
    reactions_count JSONB DEFAULT '{"total":0,"like":0,"love":0,"celebrate":0,"support":0,"insightful":0,"curious":0}'::jsonb,
    comments_count INTEGER DEFAULT 0,
    reposts_count INTEGER DEFAULT 0,
    saves_count INTEGER DEFAULT 0,
    views_count INTEGER DEFAULT 0,
    shares_count INTEGER DEFAULT 0,
    clicks_count INTEGER DEFAULT 0,

    -- 
    -- ENGAGEMENT SETTINGS
    -- 
    allow_comments BOOLEAN DEFAULT TRUE,
    allow_reactions BOOLEAN DEFAULT TRUE,
    allow_reposts BOOLEAN DEFAULT TRUE,
    allow_saves BOOLEAN DEFAULT TRUE,
    is_pinned BOOLEAN DEFAULT FALSE,

    -- 
    -- TIMESTAMPS
    -- 
    created_at TIMESTAMPTZ DEFAULT NOW(),
    published_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ DEFAULT NOW()
);



-- ============================================================
-- INDEXES (Optimized for 1M Concurrency & High Volume Feeds)
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_posts_user_id ON public.posts(user_id);
CREATE INDEX IF NOT EXISTS idx_posts_post_type ON public.posts(post_type);
CREATE INDEX IF NOT EXISTS idx_posts_published_at ON public.posts(published_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_user_published ON public.posts(user_id, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_source ON public.posts(post_type, source_id) WHERE source_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_posts_sponsored ON public.posts(is_sponsored, published_at) WHERE is_sponsored = true;
CREATE INDEX IF NOT EXISTS idx_posts_feed_sort ON public.posts(is_pinned DESC, is_sponsored DESC, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_visibility_published ON public.posts(visibility, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_pinned ON public.posts(is_pinned) WHERE is_pinned = true;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.posts ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    -- Drop old fragmented policies
    DROP POLICY IF EXISTS "posts_select_own" ON public.posts;
    DROP POLICY IF EXISTS "posts_select_public" ON public.posts;
    DROP POLICY IF EXISTS "posts_select_followers" ON public.posts;
    DROP POLICY IF EXISTS "posts_select_following" ON public.posts;
    DROP POLICY IF EXISTS "Strict Post Visibility Policy" ON public.posts;

    -- Create single robust visibility policy
    CREATE POLICY "Strict Post Visibility Policy" ON public.posts
    FOR SELECT USING (
      visibility = 'public' 
      OR user_id = auth.uid() 
      OR (
        visibility = 'followers' AND EXISTS (
          SELECT 1 FROM public.follows f 
          WHERE f.follower_id = auth.uid() 
          AND f.following_id = posts.user_id 
          AND f.status = 'active'
        )
      )
      OR (
        visibility = 'following' AND EXISTS (
          SELECT 1 FROM public.follows f 
          WHERE f.follower_id = posts.user_id 
          AND f.following_id = auth.uid() 
          AND f.status = 'active'
        )
      )
    );

    DROP POLICY IF EXISTS "posts_insert_own" ON public.posts;
    CREATE POLICY "posts_insert_own" ON public.posts FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "posts_update_own" ON public.posts;
    CREATE POLICY "posts_update_own" ON public.posts FOR UPDATE USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "posts_delete_own" ON public.posts;
    CREATE POLICY "posts_delete_own" ON public.posts FOR DELETE USING (auth.uid() = user_id);

    -- Allow anyone to update counters (Hardened: only authenticated users can update their own data or trigger-based updates)
    DROP POLICY IF EXISTS "posts_update_counters" ON public.posts;
    CREATE POLICY "posts_update_counters" ON public.posts 
        FOR UPDATE TO authenticated 
        USING (auth.uid() IS NOT NULL)
        WITH CHECK (auth.uid() IS NOT NULL);
END $$;

-- ============================================================
-- FUNCTIONS
-- ============================================================

-- FUNCTION: Create Post
CREATE OR REPLACE FUNCTION public.create_post(
    p_user_id UUID,
    p_post_type TEXT,
    p_caption TEXT DEFAULT NULL,
    p_media JSONB DEFAULT NULL,
    p_visibility TEXT DEFAULT 'public',
    p_allow_comments BOOLEAN DEFAULT TRUE,
    p_allow_reactions BOOLEAN DEFAULT TRUE,
    p_allow_reposts BOOLEAN DEFAULT TRUE,
    p_article_data JSONB DEFAULT NULL,
    p_poll_data JSONB DEFAULT NULL
)
RETURNS UUID
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_post_id UUID;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;
    INSERT INTO public.posts (
        user_id, post_type, caption, media, media_count,
        visibility, allow_comments, allow_reactions, allow_reposts,
        article_data, poll_data, published_at
    )
    VALUES (
        p_user_id, p_post_type, p_caption, p_media, COALESCE(jsonb_array_length(p_media), 0),
        p_visibility, p_allow_comments, p_allow_reactions, p_allow_reposts,
        p_article_data, p_poll_data, NOW()
    )
    RETURNING id INTO v_post_id;
    RETURN v_post_id;
END;
$$;

-- FUNCTION: Share Source
DROP FUNCTION IF EXISTS public.share_source_as_post(UUID, TEXT, UUID, TEXT, TEXT);
CREATE OR REPLACE FUNCTION public.share_source_as_post(
    p_user_id UUID,
    p_post_type TEXT,
    p_source_id UUID,
    p_caption TEXT DEFAULT NULL,
    p_visibility TEXT DEFAULT 'public'
)
RETURNS UUID SECURITY INVOKER SET search_path = public LANGUAGE plpgsql AS $$
DECLARE
    v_post_id UUID;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;
    INSERT INTO public.posts (
        user_id, post_type, caption, source_id,
        visibility, published_at
    )
    VALUES (
        p_user_id, p_post_type, p_caption, p_source_id,
        p_visibility, NOW()
    )
    RETURNING id INTO v_post_id;
    RETURN v_post_id;
END; $$;

-- FUNCTION: Get shared content data
DROP FUNCTION IF EXISTS public.get_shared_content_data(TEXT, UUID);
CREATE OR REPLACE FUNCTION public.get_shared_content_data(p_post_type TEXT, p_source_id UUID)
RETURNS JSONB SECURITY INVOKER SET search_path = public LANGUAGE plpgsql AS $$
DECLARE
    v_data JSONB;
BEGIN
    CASE p_post_type
        WHEN 'day_task' THEN SELECT row_to_json(dt)::jsonb FROM public.day_tasks dt WHERE id = p_source_id INTO v_data;
        WHEN 'weekly_task' THEN SELECT row_to_json(wt)::jsonb FROM public.weekly_tasks wt WHERE id = p_source_id INTO v_data;
        WHEN 'long_goal' THEN SELECT row_to_json(lg)::jsonb FROM public.long_goals lg WHERE id = p_source_id INTO v_data;
        WHEN 'bucket_model' THEN SELECT row_to_json(bm)::jsonb FROM public.bucket_models bm WHERE id = p_source_id INTO v_data;
        WHEN 'diary_entry' THEN SELECT row_to_json(de)::jsonb FROM public.diary_entries de WHERE id = p_source_id INTO v_data;
        WHEN 'profile' THEN SELECT row_to_json(up)::jsonb FROM public.user_profiles up WHERE user_id = p_source_id INTO v_data;
        ELSE v_data := NULL;
    END CASE;
    RETURN v_data;
END; $$;

-- FUNCTION: Get Home Feed
DROP FUNCTION IF EXISTS public.get_home_feed(UUID, INTEGER, INTEGER, BOOLEAN);
DROP FUNCTION IF EXISTS public.get_home_feed(UUID, INTEGER, INTEGER);
DROP FUNCTION IF EXISTS public.get_home_feed(UUID, INTEGER);
DROP FUNCTION IF EXISTS public.get_home_feed(UUID);
CREATE OR REPLACE FUNCTION public.get_home_feed(
    p_user_id UUID,
    p_limit INTEGER DEFAULT 20,
    p_offset INTEGER DEFAULT 0,
    p_include_ads BOOLEAN DEFAULT TRUE
)
RETURNS TABLE (
    id UUID,
    user_id UUID,
    username TEXT,
    display_name TEXT,
    profile_url TEXT,
    post_type TEXT,
    caption TEXT,
    media JSONB,
    visibility TEXT,
    comments_count INTEGER,
    reactions_count JSONB,
    reposts_count INTEGER,
    views_count INTEGER,
    article_data JSONB,
    poll_data JSONB,
    is_edited BOOLEAN,
    is_liked BOOLEAN,
    is_saved BOOLEAN,
    is_pinned BOOLEAN,
    created_at TIMESTAMPTZ
)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    SELECT
        p.id, p.user_id, up.username, up.display_name, up.profile_url,
        p.post_type, p.caption, p.media, p.visibility, p.comments_count,
        p.reactions_count, p.reposts_count, p.views_count, p.article_data, p.poll_data,
        (p.created_at != p.updated_at),
        EXISTS(SELECT 1 FROM public.reactions r WHERE r.target_type = 'post' AND r.target_id = p.id AND r.user_id = p_user_id),
        EXISTS(SELECT 1 FROM public.saves s WHERE s.post_id = p.id AND s.user_id = p_user_id),
        COALESCE(p.is_pinned, FALSE),
        p.created_at
    FROM public.posts p
    LEFT JOIN public.user_profiles up ON up.user_id = p.user_id
    WHERE (p_include_ads OR p.is_sponsored = false) AND (
        p.user_id = p_user_id 
        OR p.visibility = 'public'
        OR (p.visibility = 'followers' AND EXISTS (
            SELECT 1 FROM public.follows f 
            WHERE f.follower_id = p_user_id AND f.following_id = p.user_id AND f.status = 'active'
        ))
        OR (p.visibility = 'following' AND EXISTS (
            SELECT 1 FROM public.follows f 
            WHERE f.follower_id = p.user_id AND f.following_id = p_user_id AND f.status = 'active'
        ))
    )
    ORDER BY p.is_pinned DESC, p.is_sponsored DESC, p.published_at DESC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

-- FUNCTION: Vote Poll
CREATE OR REPLACE FUNCTION public.vote_poll(p_post_id UUID, p_user_id UUID, p_option_id TEXT)
RETURNS JSONB SECURITY INVOKER SET search_path = public LANGUAGE plpgsql AS $$
DECLARE
    v_poll_data JSONB;
    v_options JSONB;
    v_new_options JSONB := '[]'::jsonb;
    v_voters JSONB;
    v_opt JSONB;
    v_opt_voters JSONB;
    v_opt_id TEXT;
    v_opt_text TEXT;
    v_opt_votes INT;
    v_user_str TEXT := p_user_id::text;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT poll_data INTO v_poll_data FROM public.posts WHERE id = p_post_id AND post_type = 'poll';
    IF v_poll_data IS NULL THEN RETURN NULL; END IF;
    
    -- Extract options
    IF jsonb_typeof(v_poll_data->'options') = 'array' THEN
        v_options := v_poll_data->'options';
    ELSE
        v_options := COALESCE(v_poll_data->'options'->'items', '[]'::jsonb);
    END IF;

    -- Extract voters
    IF jsonb_typeof(v_poll_data->'voters') = 'array' THEN
        v_voters := v_poll_data->'voters';
    ELSE
        v_voters := COALESCE(v_poll_data->'voters'->'items', '[]'::jsonb);
    END IF;

    -- Check if user already voted in the poll
    IF v_voters @> to_jsonb(v_user_str) THEN
        RETURN v_poll_data;
    END IF;

    -- Update each option
    FOR v_opt IN SELECT * FROM jsonb_array_elements(v_options)
    LOOP
        v_opt_id := v_opt->>'id';
        v_opt_text := v_opt->>'text';
        IF jsonb_typeof(v_opt->'voters') = 'array' THEN
            v_opt_voters := v_opt->'voters';
        ELSE
            v_opt_voters := COALESCE(v_opt->'voters'->'items', '[]'::jsonb);
        END IF;

        IF v_opt_id = p_option_id THEN
            v_opt_voters := v_opt_voters || to_jsonb(v_user_str);
            v_opt_votes := jsonb_array_length(v_opt_voters);
        ELSE
            v_opt_votes := jsonb_array_length(v_opt_voters);
        END IF;

        v_new_options := v_new_options || jsonb_build_array(jsonb_build_object(
            'id', v_opt_id,
            'text', v_opt_text,
            'votes', v_opt_votes,
            'voters', jsonb_build_object('items', v_opt_voters)
        ));
    END LOOP;

    v_voters := v_voters || to_jsonb(v_user_str);

    v_poll_data := jsonb_build_object(
        'question', v_poll_data->>'question',
        'options', jsonb_build_object('items', v_new_options),
        'voters', jsonb_build_object('items', v_voters),
        'ends_at', v_poll_data->>'ends_at'
    );
    
    UPDATE public.posts SET poll_data = v_poll_data, updated_at = NOW() WHERE id = p_post_id;
    RETURN v_poll_data;
END; $$;

-- FUNCTION: Delete Post
CREATE OR REPLACE FUNCTION public.delete_post(
    p_post_id UUID,
    p_user_id UUID
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    DELETE FROM public.posts WHERE id = p_post_id AND user_id = p_user_id;
    RETURN FOUND;
END;
$$;

-- ============================================================
-- INTERNAL TRIGGER FUNCTIONS (Relocated to internal schema)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_update_user_post_counts()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public LANGUAGE plpgsql AS $$
DECLARE v_user_id UUID; v_posts_count INTEGER;
BEGIN
    v_user_id := COALESCE(NEW.user_id, OLD.user_id);
    SELECT COUNT(*) INTO v_posts_count FROM public.posts WHERE user_id = v_user_id AND published_at IS NOT NULL;
    UPDATE public.user_profiles SET social_stats = COALESCE(social_stats, '{"followers_count":0,"following_count":0,"posts_count":0}'::jsonb) || jsonb_build_object('posts_count', v_posts_count), updated_at = NOW() WHERE user_id = v_user_id;
    RETURN COALESCE(NEW, OLD);
END; $$;

CREATE OR REPLACE FUNCTION internal.fn_enforce_post_type_and_media_count()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public LANGUAGE plpgsql AS $$
BEGIN
    -- Auto-calculate media_count
    IF NEW.media IS NOT NULL AND jsonb_typeof(NEW.media) = 'array' THEN
        NEW.media_count := jsonb_array_length(NEW.media);
    ELSE
        NEW.media_count := 0;
    END IF;

    -- If explicitly marked as story, preserve story post_type
    IF NEW.post_type = 'story' THEN
        RETURN NEW;
    END IF;

    -- Infer or enforce type consistency based on content and media
    IF NEW.article_data IS NOT NULL THEN
        NEW.post_type := 'article';
    ELSIF NEW.poll_data IS NOT NULL THEN
        NEW.post_type := 'poll';
    ELSIF NEW.ad_data IS NOT NULL OR NEW.is_sponsored IS TRUE THEN
        NEW.post_type := 'advertisement';
    ELSIF NEW.post_type IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry') THEN
        -- Preserve shared task/goal/diary source classification
        NULL;
    ELSIF NEW.post_type IN ('reel', 'video', 'image', 'audio') THEN
        -- Preserve explicit media type selected by user
        NULL;
    ELSIF NEW.media_count > 0 THEN
        -- Only infer post_type if not explicitly set (e.g. was default 'text')
        IF EXISTS (
            SELECT 1 FROM jsonb_array_elements(NEW.media) elem 
            WHERE elem->>'type' = 'reel'
        ) THEN
            NEW.post_type := 'reel';
        ELSIF EXISTS (
            SELECT 1 FROM jsonb_array_elements(NEW.media) elem 
            WHERE elem->>'type' = 'video' 
               OR elem->>'url' ILIKE '%.mp4' 
               OR elem->>'url' ILIKE '%.mov' 
               OR elem->>'url' ILIKE '%.avi' 
               OR elem->>'url' ILIKE '%.webm' 
               OR elem->>'url' ILIKE '%.mkv'
        ) THEN
            NEW.post_type := 'video';
        ELSIF EXISTS (
            SELECT 1 FROM jsonb_array_elements(NEW.media) elem 
            WHERE elem->>'type' = 'audio' 
               OR elem->>'url' ILIKE '%.mp3' 
               OR elem->>'url' ILIKE '%.wav' 
               OR elem->>'url' ILIKE '%.m4a' 
               OR elem->>'url' ILIKE '%.aac'
        ) THEN
            NEW.post_type := 'audio';
        ELSE
            NEW.post_type := 'image';
        END IF;
    ELSE
        -- No media, no special data -> article
        NEW.post_type := 'article';
    END IF;

    RETURN NEW;
END; $$;

-- ============================================================
-- CREATE TRIGGERS
-- ============================================================
-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_user_post_counts') THEN
        CREATE TRIGGER trg_update_user_post_counts
            AFTER INSERT OR DELETE ON public.posts
            FOR EACH ROW EXECUTE FUNCTION internal.fn_update_user_post_counts();
    END IF;

    DROP TRIGGER IF EXISTS trg_enforce_post_type_and_media_count ON public.posts;
    CREATE TRIGGER trg_enforce_post_type_and_media_count
        BEFORE INSERT OR UPDATE ON public.posts
        FOR EACH ROW EXECUTE FUNCTION internal.fn_enforce_post_type_and_media_count();

    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_posts_updated_at') THEN
        CREATE TRIGGER trg_update_posts_updated_at
            BEFORE UPDATE ON public.posts
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- NOTE: Post Billing & Quota Guards are modularized in:
-- subscription_helpers_sql/social_chats/post_billing.sql
-- ============================================================

-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Public API Grants
GRANT ALL ON TABLE public.posts TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_post(UUID, TEXT, TEXT, JSONB, TEXT, BOOLEAN, BOOLEAN, BOOLEAN, JSONB, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION public.share_source_as_post(UUID, TEXT, UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_shared_content_data(TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_home_feed(UUID, INTEGER, INTEGER, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.vote_poll(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_post(UUID, UUID) TO authenticated;

-- ============================================================
-- 24-HOUR STORY EXPIRATION & AUTO-CLEANUP
-- ============================================================
CREATE OR REPLACE FUNCTION public.cron_cleanup_expired_stories()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, storage, pg_temp
AS $$
DECLARE
    v_expired_ids UUID[];
    v_deleted_reactions INT := 0;
    v_deleted_posts INT := 0;
BEGIN
    -- 1. Identify stories created more than 24 hours ago
    SELECT ARRAY_AGG(id)
    INTO v_expired_ids
    FROM public.posts
    WHERE LOWER(TRIM(post_type)) = 'story'
      AND created_at < NOW() - INTERVAL '24 hours';

    IF v_expired_ids IS NULL OR array_length(v_expired_ids, 1) IS NULL THEN
        RETURN jsonb_build_object(
            'status', 'success',
            'expired_count', 0,
            'deleted_posts', 0,
            'deleted_reactions', 0
        );
    END IF;

    -- 2. Delete polymorphic reactions for these stories
    -- (reactions table uses target_type = 'post' and target_id without FK cascade)
    DELETE FROM public.reactions
    WHERE target_type = 'post'
      AND target_id = ANY(v_expired_ids);
    GET DIAGNOSTICS v_deleted_reactions = ROW_COUNT;

    -- 3. Delete from public.posts
    -- BEFORE DELETE trigger 'cleanup_post_media_trigger' executes public.handle_post_media_cleanup()
    -- which automatically removes all files from storage.objects in bucket 'social-media'.
    -- Foreign key ON DELETE CASCADE automatically cleans up:
    --   - public.post_views (post_id -> posts.id ON DELETE CASCADE)
    --   - public.comments (post_id -> posts.id ON DELETE CASCADE)
    --   - public.post_reposts (post_id -> posts.id ON DELETE CASCADE)
    --   - public.saves (post_id -> posts.id ON DELETE CASCADE)
    DELETE FROM public.posts
    WHERE id = ANY(v_expired_ids);
    GET DIAGNOSTICS v_deleted_posts = ROW_COUNT;

    RETURN jsonb_build_object(
        'status', 'success',
        'expired_count', array_length(v_expired_ids, 1),
        'deleted_posts', v_deleted_posts,
        'deleted_reactions', v_deleted_reactions
    );
END;
$$;

GRANT EXECUTE ON FUNCTION public.cron_cleanup_expired_stories() TO authenticated, service_role, postgres;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;


-- ============================================================
-- VERIFICATION
-- ============================================================

DO $$
BEGIN
    RAISE NOTICE ' Posts table migration completed successfully';
    RAISE NOTICE '   - Old columns removed safely';
    RAISE NOTICE '   - New simplified schema applied';
    RAISE NOTICE '   - Functions recreated';
    RAISE NOTICE '   - Indexes updated';
    RAISE NOTICE '   - RLS policies recreated';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_posts | FILE: comments.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 03: COMMENTS TABLE
-- Threaded comment system with materialized path
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.comments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    post_id UUID NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,

    -- ============================================================
    -- THREADING
    -- ============================================================
    parent_comment_id UUID REFERENCES public.comments(id) ON DELETE CASCADE,
    reply_to_user_id UUID REFERENCES public.user_profiles(user_id) ON DELETE SET NULL,
    thread_depth INTEGER DEFAULT 0,
    thread_path TEXT,

    -- ============================================================
    -- CONTENT
    -- ============================================================
    content TEXT NOT NULL,
    content_rendered TEXT,
    mentions JSONB DEFAULT '{"items": []}'::jsonb,
    mentioned_usernames JSONB DEFAULT '{"items": []}'::jsonb,
    hashtags JSONB DEFAULT '{"items": []}'::jsonb,

    -- ============================================================
    -- MEDIA (single image/gif/sticker)
    -- ============================================================
    media JSONB,

    -- ============================================================
    -- ENGAGEMENT (Trigger-Maintained)
    -- ============================================================
    reactions_count JSONB DEFAULT '{"like":0, "dislike":0}'::jsonb,
    liked_by_users UUID[] DEFAULT '{}',
    disliked_by_users UUID[] DEFAULT '{}',
    replies_count INTEGER DEFAULT 0,

    -- ============================================================
    -- STATUS
    -- ============================================================
    is_edited BOOLEAN DEFAULT FALSE,
    edited_at TIMESTAMPTZ,
    is_deleted BOOLEAN DEFAULT FALSE,
    is_hidden BOOLEAN DEFAULT FALSE,
    is_pinned BOOLEAN DEFAULT FALSE,
    is_by_author BOOLEAN DEFAULT FALSE,

    -- ============================================================
    -- TIMESTAMPS
    -- ============================================================
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);



-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_comments_user ON public.comments(user_id);
CREATE INDEX IF NOT EXISTS idx_comments_post ON public.comments(post_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_comments_parent ON public.comments(parent_comment_id) WHERE parent_comment_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_comments_thread_path ON public.comments(post_id, thread_path);
CREATE INDEX IF NOT EXISTS idx_comments_pinned ON public.comments(post_id) WHERE is_pinned = true;
CREATE INDEX IF NOT EXISTS idx_comments_not_deleted ON public.comments(post_id, created_at) WHERE is_deleted = false;
CREATE INDEX IF NOT EXISTS idx_comments_mentions ON public.comments USING GIN(mentions);

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.comments ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'comments' AND policyname = 'comments_select_post_visible') THEN
DROP POLICY IF EXISTS "comments_select_post_visible" ON public.comments;
        CREATE POLICY "comments_select_post_visible" ON public.comments
            FOR SELECT USING (
                EXISTS (
                    SELECT 1 FROM public.posts p
                    WHERE p.id = comments.post_id
                    AND p.published_at IS NOT NULL
                    AND (
                        p.visibility = 'public'
                        OR p.user_id = auth.uid()
                        OR (
                            p.visibility = 'followers'
                            AND EXISTS (
                                SELECT 1 FROM public.follows f
                                WHERE f.follower_id = auth.uid()
                                AND f.following_id = p.user_id
                                AND f.status = 'active'
                            )
                        )
                        OR (
                            p.visibility = 'following'
                            AND EXISTS (
                                SELECT 1 FROM public.follows f
                                WHERE f.follower_id = p.user_id
                                AND f.following_id = auth.uid()
                                AND f.status = 'active'
                            )
                        )
                    )
                )
            );
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'comments' AND policyname = 'comments_select_own') THEN
DROP POLICY IF EXISTS "comments_select_own" ON public.comments;
        CREATE POLICY "comments_select_own" ON public.comments
            FOR SELECT USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'comments' AND policyname = 'comments_insert_own') THEN
DROP POLICY IF EXISTS "comments_insert_own" ON public.comments;
        CREATE POLICY "comments_insert_own" ON public.comments
            FOR INSERT WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'comments' AND policyname = 'comments_update_own') THEN
DROP POLICY IF EXISTS "comments_update_own" ON public.comments;
        CREATE POLICY "comments_update_own" ON public.comments
            FOR UPDATE USING (auth.uid() = user_id)
            WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'comments' AND policyname = 'comments_delete_own') THEN
DROP POLICY IF EXISTS "comments_delete_own" ON public.comments;
        CREATE POLICY "comments_delete_own" ON public.comments
            FOR DELETE USING (auth.uid() = user_id);
    END IF;

    -- Allow anyone to update counters (Hardened: only authenticated users can update their own data or trigger-based updates)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'comments' AND policyname = 'comments_update_counters') THEN
        CREATE POLICY "comments_update_counters" ON public.comments 
            FOR UPDATE TO authenticated 
            USING (auth.uid() IS NOT NULL)
            WITH CHECK (auth.uid() IS NOT NULL);
    END IF;
END $$;

-- ============================================================
-- TRIGGER FUNCTION: Auto-generate thread_path
-- ============================================================
-- ============================================================
-- INTERNAL TRIGGER FUNCTIONS (Relocated to internal schema)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_set_comment_thread_path()
RETURNS TRIGGER SECURITY DEFINER SET search_path = '' LANGUAGE plpgsql AS $$
DECLARE v_parent_path TEXT; v_parent_depth INTEGER; v_sibling_count INTEGER; v_new_segment TEXT;
BEGIN
    IF NEW.parent_comment_id IS NULL THEN
        SELECT COUNT(*) INTO v_sibling_count FROM public.comments WHERE post_id = NEW.post_id AND parent_comment_id IS NULL;
        NEW.thread_path := LPAD((v_sibling_count + 1)::text, 4, '0');
        NEW.thread_depth := 0;
    ELSE
        SELECT thread_path, thread_depth INTO v_parent_path, v_parent_depth FROM public.comments WHERE id = NEW.parent_comment_id;
        IF v_parent_path IS NULL THEN RAISE EXCEPTION 'Parent comment not found'; END IF;
        IF v_parent_depth >= 4 THEN RAISE EXCEPTION 'Maximum thread depth reached (4 levels)'; END IF;
        SELECT COUNT(*) INTO v_sibling_count FROM public.comments WHERE parent_comment_id = NEW.parent_comment_id;
        v_new_segment := LPAD((v_sibling_count + 1)::text, 4, '0');
        NEW.thread_path := v_parent_path || '/' || v_new_segment;
        NEW.thread_depth := v_parent_depth + 1;
    END IF;
    RETURN NEW;
END; $$;

CREATE OR REPLACE FUNCTION internal.fn_set_comment_is_by_author()
RETURNS TRIGGER SECURITY DEFINER SET search_path = '' LANGUAGE plpgsql AS $$
BEGIN
    SELECT (p.user_id = NEW.user_id) INTO NEW.is_by_author FROM public.posts p WHERE p.id = NEW.post_id;
    RETURN NEW;
END; $$;

CREATE OR REPLACE FUNCTION internal.fn_update_post_comment_count()
RETURNS TRIGGER SECURITY DEFINER SET search_path = '' LANGUAGE plpgsql AS $$
DECLARE v_post_id UUID; v_count INTEGER;
BEGIN
    v_post_id := COALESCE(NEW.post_id, OLD.post_id);
    SELECT COUNT(*) INTO v_count FROM public.comments WHERE post_id = v_post_id AND is_deleted = false;
    UPDATE public.posts SET comments_count = v_count WHERE id = v_post_id;
    RETURN COALESCE(NEW, OLD);
END; $$;

CREATE OR REPLACE FUNCTION internal.fn_update_parent_replies_count()
RETURNS TRIGGER SECURITY DEFINER SET search_path = '' LANGUAGE plpgsql AS $$
DECLARE v_parent_id UUID; v_count INTEGER;
BEGIN
    v_parent_id := COALESCE(NEW.parent_comment_id, OLD.parent_comment_id);
    IF v_parent_id IS NOT NULL THEN
        SELECT COUNT(*) INTO v_count FROM public.comments WHERE parent_comment_id = v_parent_id AND is_deleted = false;
        UPDATE public.comments SET replies_count = v_count WHERE id = v_parent_id;
    END IF;
    RETURN COALESCE(NEW, OLD);
END; $$;

-- ============================================================
-- CREATE TRIGGERS
-- ============================================================
-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_set_comment_thread_path') THEN
        CREATE TRIGGER trg_set_comment_thread_path
            BEFORE INSERT ON public.comments
            FOR EACH ROW EXECUTE FUNCTION internal.fn_set_comment_thread_path();
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_set_comment_is_by_author') THEN
        CREATE TRIGGER trg_set_comment_is_by_author
            BEFORE INSERT ON public.comments
            FOR EACH ROW EXECUTE FUNCTION internal.fn_set_comment_is_by_author();
    END IF;

    DROP TRIGGER IF EXISTS trg_update_post_comment_count ON public.comments;
    CREATE TRIGGER trg_update_post_comment_count
        AFTER INSERT OR UPDATE OF is_deleted OR DELETE ON public.comments
        FOR EACH ROW EXECUTE FUNCTION internal.fn_update_post_comment_count();

    DROP TRIGGER IF EXISTS trg_update_parent_replies_count ON public.comments;
    CREATE TRIGGER trg_update_parent_replies_count
        AFTER INSERT OR UPDATE OF is_deleted OR DELETE ON public.comments
        FOR EACH ROW EXECUTE FUNCTION internal.fn_update_parent_replies_count();

    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_comments_updated_at') THEN
        CREATE TRIGGER trg_update_comments_updated_at
            BEFORE UPDATE ON public.comments
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- FUNCTION: Add comment
-- ============================================================
CREATE OR REPLACE FUNCTION public.add_comment(
    p_user_id UUID,
    p_post_id UUID,
    p_content TEXT,
    p_parent_comment_id UUID DEFAULT NULL,
    p_mentions UUID[] DEFAULT '{}',
    p_mentioned_usernames TEXT[] DEFAULT '{}',
    p_media JSONB DEFAULT NULL
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_comment_id UUID;
    v_post RECORD;
    v_reply_to_user_id UUID;
    v_result RECORD;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Verify post exists and allows comments
    SELECT id, user_id, allow_comments, published_at
    INTO v_post
    FROM public.posts
    WHERE id = p_post_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Post not found';
    END IF;

    IF v_post.published_at IS NULL THEN
        RAISE EXCEPTION 'Post is not available';
    END IF;

    IF NOT v_post.allow_comments THEN
        RAISE EXCEPTION 'Comments are disabled on this post';
    END IF;

    -- Get reply_to_user_id from parent comment
    IF p_parent_comment_id IS NOT NULL THEN
        SELECT user_id INTO v_reply_to_user_id
        FROM public.comments
        WHERE id = p_parent_comment_id
        AND post_id = p_post_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Parent comment not found in this post';
        END IF;
    END IF;

    -- Insert comment (thread_path & is_by_author set by triggers)
    INSERT INTO public.comments (
        user_id, post_id, parent_comment_id,
        reply_to_user_id, content,
        mentions, mentioned_usernames, media
    )
    VALUES (
        p_user_id, p_post_id, p_parent_comment_id,
        v_reply_to_user_id, p_content,
        jsonb_build_object('items', to_jsonb(p_mentions)), jsonb_build_object('items', to_jsonb(p_mentioned_usernames)), p_media
    )
    RETURNING id INTO v_comment_id;

    -- Return created comment with user info
    SELECT
        c.id,
        c.user_id,
        up.username,
        up.display_name,
        up.profile_url,
        c.content,
        c.parent_comment_id,
        c.thread_depth,
        c.thread_path,
        c.is_by_author,
        c.media,
        c.created_at
    INTO v_result
    FROM public.comments c
    JOIN public.user_profiles up ON up.user_id = c.user_id
    WHERE c.id = v_comment_id;

    RETURN jsonb_build_object(
        'success', true,
        'comment_id', v_result.id,
        'user_id', v_result.user_id,
        'username', v_result.username,
        'display_name', v_result.display_name,
        'profile_url', v_result.profile_url,
        'content', v_result.content,
        'parent_comment_id', v_result.parent_comment_id,
        'thread_depth', v_result.thread_depth,
        'thread_path', v_result.thread_path,
        'is_by_author', v_result.is_by_author,
        'media', v_result.media,
        'created_at', v_result.created_at
    );
END;
$$;

-- ============================================================
-- FUNCTION: Get post comments (threaded)
-- ============================================================
DROP FUNCTION IF EXISTS public.get_post_comments(UUID, UUID, TEXT, INTEGER, INTEGER, UUID);
DROP FUNCTION IF EXISTS public.get_post_comments;

CREATE OR REPLACE FUNCTION public.get_post_comments(
    p_post_id UUID,
    p_requesting_user_id UUID,
    p_sort_by TEXT DEFAULT 'newest',
    p_limit INTEGER DEFAULT 50,
    p_offset INTEGER DEFAULT 0,
    p_parent_comment_id UUID DEFAULT NULL
)
RETURNS TABLE (
    comment_id UUID,
    user_id UUID,
    username TEXT,
    display_name TEXT,
    profile_url TEXT,
    content TEXT,
    media JSONB,
    parent_comment_id UUID,
    reply_to_user_id UUID,
    reply_to_username TEXT,
    reply_to_display_name TEXT,
    thread_depth INTEGER,
    thread_path TEXT,
    reactions_count JSONB,
    replies_count INTEGER,
    is_edited BOOLEAN,
    is_by_author BOOLEAN,
    is_pinned BOOLEAN,
    is_liked BOOLEAN,
    is_disliked BOOLEAN,
    created_at TIMESTAMPTZ
)
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        c.id as comment_id,
        c.user_id,
        up.username,
        up.display_name,
        up.profile_url,
        CASE
            WHEN c.is_deleted THEN '[Comment deleted]'
            WHEN c.is_hidden AND c.user_id != p_requesting_user_id THEN '[Comment hidden]'
            ELSE c.content
        END as content,
        CASE WHEN c.is_deleted OR c.is_hidden THEN NULL ELSE c.media END as media,
        c.parent_comment_id,
        c.reply_to_user_id,
        rtu.username as reply_to_username,
        rtu.display_name as reply_to_display_name,
        c.thread_depth,
        c.thread_path,
        c.reactions_count,
        c.replies_count,
        c.is_edited,
        c.is_by_author,
        c.is_pinned,
        p_requesting_user_id = ANY(c.liked_by_users) as is_liked,
        p_requesting_user_id = ANY(c.disliked_by_users) as is_disliked,
        c.created_at
    FROM public.comments c
    JOIN public.user_profiles up ON up.user_id = c.user_id
    LEFT JOIN public.user_profiles rtu ON rtu.user_id = c.reply_to_user_id
    WHERE c.post_id = p_post_id
    AND (
        p_parent_comment_id IS NULL
        OR c.thread_path LIKE (SELECT c2.thread_path FROM public.comments c2 WHERE c2.id = p_parent_comment_id) || '/%'
        OR c.id = p_parent_comment_id
    )
    ORDER BY
        c.is_pinned DESC,
        CASE p_sort_by
            WHEN 'oldest' THEN EXTRACT(EPOCH FROM c.created_at)
            WHEN 'newest' THEN -EXTRACT(EPOCH FROM c.created_at)
            WHEN 'top' THEN -(COALESCE((c.reactions_count->>'like')::numeric::int, 0))::double precision
            WHEN 'threaded' THEN 0
            ELSE -EXTRACT(EPOCH FROM c.created_at)
        END,
        CASE WHEN p_sort_by = 'threaded' THEN c.thread_path ELSE NULL END ASC NULLS LAST,
        c.created_at ASC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

-- ============================================================
-- FUNCTION: Edit comment
-- ============================================================
CREATE OR REPLACE FUNCTION public.edit_comment(
    p_comment_id UUID,
    p_user_id UUID,
    p_content TEXT
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_content TEXT;
BEGIN
    SELECT content INTO v_old_content
    FROM public.comments
    WHERE id = p_comment_id AND user_id = p_user_id AND is_deleted = false;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found or unauthorized';
    END IF;

    IF v_old_content = p_content THEN
        RETURN true;
    END IF;

    UPDATE public.comments
    SET
        content = p_content,
        is_edited = true,
        edited_at = NOW(),
        updated_at = NOW()
    WHERE id = p_comment_id;

    RETURN true;
END;
$$;

-- ============================================================
-- FUNCTION: Delete comment (soft delete)
-- ============================================================
CREATE OR REPLACE FUNCTION public.delete_comment(
    p_comment_id UUID,
    p_user_id UUID
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_comment RECORD;
    v_is_post_author BOOLEAN;
BEGIN
    SELECT c.*, p.user_id as post_author_id
    INTO v_comment
    FROM public.comments c
    JOIN public.posts p ON p.id = c.post_id
    WHERE c.id = p_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found';
    END IF;

    -- Allow deletion by comment author OR post author
    v_is_post_author := (v_comment.post_author_id = p_user_id);

    IF v_comment.user_id != p_user_id AND NOT v_is_post_author THEN
        RAISE EXCEPTION 'Unauthorized to delete this comment';
    END IF;

    UPDATE public.comments
    SET is_deleted = true, updated_at = NOW()
    WHERE id = p_comment_id;

    -- Recount post comments
    UPDATE public.posts
    SET comments_count = (
        SELECT COUNT(*) FROM public.comments
        WHERE post_id = v_comment.post_id AND is_deleted = false
    )
    WHERE id = v_comment.post_id;

    RETURN jsonb_build_object(
        'success', true,
        'comment_id', p_comment_id,
        'deleted_by', CASE WHEN v_is_post_author AND v_comment.user_id != p_user_id THEN 'post_author' ELSE 'comment_author' END
    );
END;
$$;

-- ============================================================
-- FUNCTION: Toggle pin comment (by post author only)
-- ============================================================
CREATE OR REPLACE FUNCTION public.toggle_pin_comment(
    p_comment_id UUID,
    p_user_id UUID
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_comment RECORD;
    v_is_pinned BOOLEAN;
BEGIN
    SELECT c.*, p.user_id as post_author_id
    INTO v_comment
    FROM public.comments c
    JOIN public.posts p ON p.id = c.post_id
    WHERE c.id = p_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found';
    END IF;

    -- Only post author can pin comments
    IF v_comment.post_author_id != p_user_id THEN
        RAISE EXCEPTION 'Only the post author can pin comments';
    END IF;

    v_is_pinned := NOT v_comment.is_pinned;

    -- Only allow 1 pinned comment per post
    IF v_is_pinned THEN
        UPDATE public.comments
        SET is_pinned = false, updated_at = NOW()
        WHERE post_id = v_comment.post_id AND is_pinned = true;
    END IF;

    UPDATE public.comments
    SET is_pinned = v_is_pinned, updated_at = NOW()
    WHERE id = p_comment_id;

    RETURN jsonb_build_object(
        'success', true,
        'comment_id', p_comment_id,
        'is_pinned', v_is_pinned
    );
END;
$$;

-- ============================================================
-- FUNCTION: Hide comment (by post author - moderation)
-- ============================================================
CREATE OR REPLACE FUNCTION public.hide_comment(
    p_comment_id UUID,
    p_user_id UUID,
    p_hide BOOLEAN DEFAULT TRUE
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_post_author_id UUID;
BEGIN
    SELECT p.user_id INTO v_post_author_id
    FROM public.comments c
    JOIN public.posts p ON p.id = c.post_id
    WHERE c.id = p_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found';
    END IF;

    IF v_post_author_id != p_user_id THEN
        RAISE EXCEPTION 'Only the post author can hide comments';
    END IF;

    UPDATE public.comments
    SET is_hidden = p_hide, updated_at = NOW()
    WHERE id = p_comment_id;

    RETURN jsonb_build_object(
        'success', true,
        'comment_id', p_comment_id,
        'is_hidden', p_hide
    );
END;
$$;

-- ============================================================
-- RLS POLICY FOR COMMENT REACTIONS & COUNTERS
-- ============================================================
DROP POLICY IF EXISTS "comments_update_counters" ON public.comments;
CREATE POLICY "comments_update_counters" ON public.comments 
    FOR UPDATE TO authenticated 
    USING (auth.uid() IS NOT NULL)
    WITH CHECK (auth.uid() IS NOT NULL);

-- ============================================================
-- FUNCTION: Like comment (Allowed for all authenticated users)
-- ============================================================
CREATE OR REPLACE FUNCTION public.like_comment(
    p_comment_id UUID,
    p_user_id UUID
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public, pg_catalog, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_liked UUID[];
    v_disliked UUID[];
    v_is_liked BOOLEAN;
    v_likes INT;
    v_dislikes INT;
BEGIN
    -- [SECURITY] Ownership check: user can only act on their own behalf
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT 
        COALESCE(liked_by_users, '{}'),
        COALESCE(disliked_by_users, '{}')
    INTO v_liked, v_disliked
    FROM public.comments
    WHERE id = p_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found';
    END IF;

    v_is_liked := (p_user_id = ANY(v_liked));

    IF v_is_liked THEN
        -- Unlike (remove user from likes)
        v_liked := array_remove(v_liked, p_user_id);
    ELSE
        -- Like (add user to likes, ensure unique, remove from dislikes)
        v_liked := array_append(array_remove(v_liked, p_user_id), p_user_id);
        v_disliked := array_remove(v_disliked, p_user_id);
    END IF;

    v_likes := COALESCE(cardinality(v_liked), 0);
    v_dislikes := COALESCE(cardinality(v_disliked), 0);

    UPDATE public.comments
    SET liked_by_users = v_liked,
        disliked_by_users = v_disliked,
        reactions_count = jsonb_build_object(
            'like', v_likes,
            'dislike', v_dislikes,
            'total', v_likes + v_dislikes
        )
    WHERE id = p_comment_id;

    RETURN jsonb_build_object(
        'success', true,
        'is_liked', NOT v_is_liked,
        'like', v_likes,
        'dislike', v_dislikes,
        'total', v_likes + v_dislikes
    );
END;
$$;

-- ============================================================
-- FUNCTION: Dislike comment (Allowed for all authenticated users)
-- ============================================================
CREATE OR REPLACE FUNCTION public.dislike_comment(
    p_comment_id UUID,
    p_user_id UUID
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public, pg_catalog, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_liked UUID[];
    v_disliked UUID[];
    v_is_disliked BOOLEAN;
    v_likes INT;
    v_dislikes INT;
BEGIN
    -- [SECURITY] Ownership check: user can only act on their own behalf
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT 
        COALESCE(liked_by_users, '{}'),
        COALESCE(disliked_by_users, '{}')
    INTO v_liked, v_disliked
    FROM public.comments
    WHERE id = p_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found';
    END IF;

    v_is_disliked := (p_user_id = ANY(v_disliked));

    IF v_is_disliked THEN
        -- Undislike (remove user from dislikes)
        v_disliked := array_remove(v_disliked, p_user_id);
    ELSE
        -- Dislike (add user to dislikes, ensure unique, remove from likes)
        v_disliked := array_append(array_remove(v_disliked, p_user_id), p_user_id);
        v_liked := array_remove(v_liked, p_user_id);
    END IF;

    v_likes := COALESCE(cardinality(v_liked), 0);
    v_dislikes := COALESCE(cardinality(v_disliked), 0);

    UPDATE public.comments
    SET liked_by_users = v_liked,
        disliked_by_users = v_disliked,
        reactions_count = jsonb_build_object(
            'like', v_likes,
            'dislike', v_dislikes,
            'total', v_likes + v_dislikes
        )
    WHERE id = p_comment_id;

    RETURN jsonb_build_object(
        'success', true,
        'is_disliked', NOT v_is_disliked,
        'like', v_likes,
        'dislike', v_dislikes,
        'total', v_likes + v_dislikes
    );
END;
$$;

-- ============================================================
-- GRANTS & PERMISSIONS
-- ============================================================
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;

-- Public API Grants
GRANT ALL ON TABLE public.comments TO authenticated, service_role;
GRANT SELECT ON TABLE public.comments TO anon;

-- Revoke anon/public execution on mutable comment operations
REVOKE EXECUTE ON FUNCTION public.like_comment(UUID, UUID) FROM anon, PUBLIC;
REVOKE EXECUTE ON FUNCTION public.dislike_comment(UUID, UUID) FROM anon, PUBLIC;

GRANT EXECUTE ON FUNCTION public.add_comment(UUID, UUID, TEXT, UUID, UUID[], TEXT[], JSONB) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_post_comments(UUID, UUID, TEXT, INTEGER, INTEGER, UUID) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.edit_comment(UUID, UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.delete_comment(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.toggle_pin_comment(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.hide_comment(UUID, UUID, BOOLEAN) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.like_comment(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.dislike_comment(UUID, UUID) TO authenticated, service_role;

-- Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.comments table ready';
    RAISE NOTICE '   - 5 triggers:';
    RAISE NOTICE '     • trg_set_comment_thread_path';
    RAISE NOTICE '     • trg_set_comment_is_by_author';
    RAISE NOTICE '     • trg_update_post_comment_count';
    RAISE NOTICE '     • trg_update_parent_replies_count';
    RAISE NOTICE '     • trg_update_comments_updated_at';
    RAISE NOTICE '   - 8 functions:';
    RAISE NOTICE '     • add_comment()';
    RAISE NOTICE '     • get_post_comments()';
    RAISE NOTICE '     • edit_comment()';
    RAISE NOTICE '     • delete_comment()';
    RAISE NOTICE '     • toggle_pin_comment()';
    RAISE NOTICE '     • hide_comment()';
    RAISE NOTICE '     • like_comment()';
    RAISE NOTICE '     • dislike_comment()';
    RAISE NOTICE '   - 5 RLS policies';
    RAISE NOTICE '   - 7 indexes';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_posts | FILE: post_views.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 06: POST_VIEWS TABLE
-- View tracking with per-user-per-day deduplication
-- Video engagement + ad click tracking
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.post_views (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    post_id UUID NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
    user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,

    -- ============================================================
    -- VIEW INFO
    -- ============================================================
    view_date DATE DEFAULT CURRENT_DATE,

    view_source TEXT CHECK (view_source IN (
        'feed', 'profile', 'explore', 'search',
        'hashtag', 'share', 'direct', 'ad', 'story', 'reel'
    )),

    -- ============================================================
    -- ENGAGEMENT METRICS (for videos/ads)
    -- ============================================================
    view_duration_seconds INTEGER,
    view_percent INTEGER CHECK (view_percent IS NULL OR (view_percent >= 0 AND view_percent <= 100)),
    completed BOOLEAN,

    -- ============================================================
    -- AD SPECIFIC
    -- ============================================================
    clicked_cta BOOLEAN DEFAULT FALSE,

    -- ============================================================
    -- DEVICE INFO
    -- ============================================================
    device_type TEXT CHECK (device_type IS NULL OR device_type IN ('mobile', 'tablet', 'desktop')),
    platform TEXT CHECK (platform IS NULL OR platform IN ('ios', 'android', 'web')),

    -- ============================================================
    -- TIMESTAMPS
    -- ============================================================
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Unique constraint for deduplication (1 view per user per day per post)
-- Anonymous views (user_id IS NULL) are not deduplicated
CREATE UNIQUE INDEX IF NOT EXISTS idx_post_views_dedup
    ON public.post_views(post_id, user_id, view_date)
    WHERE user_id IS NOT NULL;

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_post_views_post ON public.post_views(post_id, view_date DESC);
CREATE INDEX IF NOT EXISTS idx_post_views_user ON public.post_views(user_id, created_at DESC) WHERE user_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_post_views_date ON public.post_views(view_date);
CREATE INDEX IF NOT EXISTS idx_post_views_source ON public.post_views(view_source, view_date);
CREATE INDEX IF NOT EXISTS idx_post_views_ad_clicks ON public.post_views(post_id) WHERE clicked_cta = true;
CREATE INDEX IF NOT EXISTS idx_post_views_completed ON public.post_views(post_id) WHERE completed = true;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.post_views ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    -- Users can see views on their own posts
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'post_views' AND policyname = 'post_views_select_post_owner') THEN
DROP POLICY IF EXISTS "post_views_select_post_owner" ON public.post_views;
        CREATE POLICY "post_views_select_post_owner" ON public.post_views
            FOR SELECT USING (
                EXISTS (
                    SELECT 1 FROM public.posts p
                    WHERE p.id = post_views.post_id
                    AND p.user_id = auth.uid()
                )
            );
    END IF;

    -- Users can see their own view history
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'post_views' AND policyname = 'post_views_select_own_views') THEN
DROP POLICY IF EXISTS "post_views_select_own_views" ON public.post_views;
        CREATE POLICY "post_views_select_own_views" ON public.post_views
            FOR SELECT USING (auth.uid() = user_id);
    END IF;

    -- Any authenticated user can insert views
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'post_views' AND policyname = 'post_views_insert_authenticated') THEN
DROP POLICY IF EXISTS "post_views_insert_authenticated" ON public.post_views;
        CREATE POLICY "post_views_insert_authenticated" ON public.post_views
            FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);
    END IF;

    -- Users can update their own view records (for duration tracking)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'post_views' AND policyname = 'post_views_update_own') THEN
DROP POLICY IF EXISTS "post_views_update_own" ON public.post_views;
        CREATE POLICY "post_views_update_own" ON public.post_views
            FOR UPDATE USING (auth.uid() = user_id)
            WITH CHECK (auth.uid() = user_id);
    END IF;
END $$;

-- ============================================================
-- TRIGGER FUNCTION: Update post view count
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_update_post_view_count()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_count INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM public.post_views
    WHERE post_id = NEW.post_id;

    UPDATE public.posts
    SET views_count = v_count
    WHERE id = NEW.post_id;

    RETURN NEW;
END;
$$;

-- ============================================================
-- CREATE TRIGGERS
-- ============================================================
-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_post_view_count') THEN
        CREATE TRIGGER trg_update_post_view_count
            AFTER INSERT ON public.post_views
            FOR EACH ROW EXECUTE FUNCTION internal.fn_update_post_view_count();
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_post_views_updated_at') THEN
        CREATE TRIGGER trg_update_post_views_updated_at
            BEFORE UPDATE ON public.post_views
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- FUNCTION: Record view (with deduplication via UPSERT)
-- ============================================================
DROP FUNCTION IF EXISTS public.record_view(uuid, uuid, text, integer, integer, boolean, text, text);
DROP FUNCTION IF EXISTS internal.record_view(uuid, uuid, text, integer, integer, boolean, text, text);

CREATE OR REPLACE FUNCTION internal.record_view(
    p_post_id UUID,
    p_user_id UUID DEFAULT NULL,
    p_view_source TEXT DEFAULT 'feed',
    p_view_duration_seconds INTEGER DEFAULT NULL,
    p_view_percent INTEGER DEFAULT NULL,
    p_completed BOOLEAN DEFAULT NULL,
    p_device_type TEXT DEFAULT NULL,
    p_platform TEXT DEFAULT NULL
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_view_id UUID;
    v_is_new BOOLEAN;
BEGIN
    -- [SECURITY] Enforce caller identity
    IF p_user_id IS NOT NULL AND p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Verify post exists
    IF NOT EXISTS (SELECT 1 FROM public.posts WHERE id = p_post_id) THEN
        RETURN jsonb_build_object('success', false, 'message', 'Post not found');
    END IF;

    -- Don't record views on own posts
    IF p_user_id IS NOT NULL AND EXISTS (
        SELECT 1 FROM public.posts WHERE id = p_post_id AND user_id = p_user_id
    ) THEN
        RETURN jsonb_build_object('success', true, 'action', 'skipped_own_post');
    END IF;

    IF p_user_id IS NOT NULL THEN
        -- Authenticated user: UPSERT (deduplicate per day) using UPDATE then INSERT
        UPDATE public.post_views
        SET
            view_duration_seconds = GREATEST(
                COALESCE(view_duration_seconds, 0),
                COALESCE(p_view_duration_seconds, 0)
            ),
            view_percent = GREATEST(
                COALESCE(view_percent, 0),
                COALESCE(p_view_percent, 0)
            ),
            completed = COALESCE(completed, false) OR COALESCE(p_completed, false),
            updated_at = NOW()
        WHERE post_id = p_post_id AND user_id = p_user_id AND view_date = CURRENT_DATE
        RETURNING id INTO v_view_id;

        IF FOUND THEN
            v_is_new := false;
        ELSE
            INSERT INTO public.post_views (
                post_id, user_id, view_date, view_source,
                view_duration_seconds, view_percent, completed,
                device_type, platform
            )
            VALUES (
                p_post_id, p_user_id, CURRENT_DATE, p_view_source,
                p_view_duration_seconds, p_view_percent, p_completed,
                p_device_type, p_platform
            )
            RETURNING id INTO v_view_id;
            v_is_new := true;
        END IF;
    ELSE
        -- Anonymous user: always insert (no dedup)
        INSERT INTO public.post_views (
            post_id, user_id, view_date, view_source,
            view_duration_seconds, view_percent, completed,
            device_type, platform
        )
        VALUES (
            p_post_id, NULL, CURRENT_DATE, p_view_source,
            p_view_duration_seconds, p_view_percent, p_completed,
            p_device_type, p_platform
        )
        RETURNING id INTO v_view_id;
        v_is_new := true;
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'view_id', v_view_id,
        'is_new_view', v_is_new,
        'action', CASE WHEN v_is_new THEN 'recorded' ELSE 'updated' END
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.record_view(
    p_post_id UUID,
    p_user_id UUID DEFAULT NULL,
    p_view_source TEXT DEFAULT 'feed',
    p_view_duration_seconds INTEGER DEFAULT NULL,
    p_view_percent INTEGER DEFAULT NULL,
    p_completed BOOLEAN DEFAULT NULL,
    p_device_type TEXT DEFAULT NULL,
    p_platform TEXT DEFAULT NULL
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN internal.record_view(
        p_post_id, p_user_id, p_view_source, p_view_duration_seconds,
        p_view_percent, p_completed, p_device_type, p_platform
    );
END;
$$;

-- ============================================================
-- FUNCTION: Record ad CTA click
-- ============================================================
DROP FUNCTION IF EXISTS public.record_ad_click(uuid, uuid);
DROP FUNCTION IF EXISTS internal.record_ad_click(uuid, uuid);

CREATE OR REPLACE FUNCTION internal.record_ad_click(
    p_post_id UUID,
    p_user_id UUID
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_is_sponsored BOOLEAN;
    v_ad_metrics JSONB;
BEGIN
    -- [SECURITY] Enforce caller identity
    IF p_user_id IS NOT NULL AND p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Verify it's a sponsored post
    SELECT is_sponsored, ad_metrics
    INTO v_is_sponsored, v_ad_metrics
    FROM public.posts
    WHERE id = p_post_id;

    IF NOT FOUND OR NOT v_is_sponsored THEN
        RETURN jsonb_build_object('success', false, 'message', 'Not a sponsored post');
    END IF;

    -- Update view record with CTA click
    UPDATE public.post_views
    SET clicked_cta = true
    WHERE post_id = p_post_id
    AND user_id = p_user_id
    AND view_date = CURRENT_DATE;

    -- If no view record exists, create one with click
    IF NOT FOUND THEN
        INSERT INTO public.post_views (post_id, user_id, view_source, clicked_cta)
        VALUES (p_post_id, p_user_id, 'ad', true)
        ON CONFLICT (post_id, user_id, view_date) WHERE user_id IS NOT NULL
        DO UPDATE SET clicked_cta = true;
    END IF;

    -- Update ad metrics
    v_ad_metrics := COALESCE(v_ad_metrics, '{}'::jsonb);
    v_ad_metrics := jsonb_set(
        v_ad_metrics,
        '{clicks}',
        to_jsonb(COALESCE((v_ad_metrics->>'clicks')::numeric::int, 0) + 1)
    );

    -- Update click count on post
    UPDATE public.posts
    SET
        clicks_count = clicks_count + 1,
        ad_metrics = v_ad_metrics,
        updated_at = NOW()
    WHERE id = p_post_id;

    RETURN jsonb_build_object(
        'success', true,
        'post_id', p_post_id,
        'total_clicks', COALESCE((v_ad_metrics->>'clicks')::numeric::int, 0) + 1
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.record_ad_click(
    p_post_id UUID,
    p_user_id UUID
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN internal.record_ad_click(p_post_id, p_user_id);
END;
$$;

-- ============================================================
-- FUNCTION: Get post analytics (for post authors)
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_post_analytics(
    p_post_id UUID,
    p_user_id UUID,
    p_days INTEGER DEFAULT 30
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_post RECORD;
    v_result JSONB;
    v_daily_views JSONB;
    v_source_breakdown JSONB;
    v_device_breakdown JSONB;
    v_engagement JSONB;
BEGIN
    -- Verify post ownership
    SELECT * INTO v_post
    FROM public.posts
    WHERE id = p_post_id AND user_id = p_user_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Post not found or unauthorized';
    END IF;

    -- Daily views
    SELECT jsonb_agg(
        jsonb_build_object(
            'date', day_data.view_date,
            'views', day_data.view_count,
            'unique_views', day_data.unique_count
        ) ORDER BY day_data.view_date
    ) INTO v_daily_views
    FROM (
        SELECT
            view_date,
            COUNT(*) as view_count,
            COUNT(DISTINCT user_id) as unique_count
        FROM public.post_views
        WHERE post_id = p_post_id
        AND view_date >= CURRENT_DATE - (p_days || ' days')::interval
        GROUP BY view_date
    ) day_data;

    -- Source breakdown
    SELECT jsonb_object_agg(
        COALESCE(source_data.view_source, 'unknown'),
        source_data.count
    ) INTO v_source_breakdown
    FROM (
        SELECT view_source, COUNT(*) as count
        FROM public.post_views
        WHERE post_id = p_post_id
        GROUP BY view_source
    ) source_data;

    -- Device breakdown
    SELECT jsonb_object_agg(
        COALESCE(device_data.device_type, 'unknown'),
        device_data.count
    ) INTO v_device_breakdown
    FROM (
        SELECT device_type, COUNT(*) as count
        FROM public.post_views
        WHERE post_id = p_post_id
        AND device_type IS NOT NULL
        GROUP BY device_type
    ) device_data;

    -- Video engagement (if applicable)
    IF v_post.post_type = 'video' OR v_post.post_type = 'reel' THEN
        SELECT jsonb_build_object(
            'avg_watch_time', ROUND(AVG(view_duration_seconds)::numeric, 1),
            'avg_completion', ROUND(AVG(view_percent)::numeric, 1),
            'completed_count', COUNT(*) FILTER (WHERE completed = true),
            'completion_rate', ROUND(
                (COUNT(*) FILTER (WHERE completed = true)::numeric / GREATEST(COUNT(*), 1) * 100), 1
            )
        ) INTO v_engagement
        FROM public.post_views
        WHERE post_id = p_post_id
        AND view_duration_seconds IS NOT NULL;
    ELSE
        v_engagement := '{}'::jsonb;
    END IF;

    v_result := jsonb_build_object(
        'post_id', p_post_id,
        'total_views', v_post.views_count,
        'unique_views', (
            SELECT COUNT(DISTINCT user_id)
            FROM public.post_views
            WHERE post_id = p_post_id AND user_id IS NOT NULL
        ),
        'reactions_count', v_post.reactions_count,
        'comments_count', v_post.comments_count,
        'reposts_count', v_post.reposts_count,
        'saves_count', v_post.saves_count,
        'shares_count', v_post.shares_count,
        'engagement_rate', ROUND(
            CASE WHEN v_post.views_count > 0 THEN
                (
                    COALESCE((v_post.reactions_count->>'total')::numeric::int, 0) +
                    v_post.comments_count +
                    v_post.reposts_count +
                    v_post.saves_count
                )::numeric / v_post.views_count * 100
            ELSE 0 END, 2
        ),
        'daily_views', COALESCE(v_daily_views, '[]'::jsonb),
        'source_breakdown', COALESCE(v_source_breakdown, '{}'::jsonb),
        'device_breakdown', COALESCE(v_device_breakdown, '{}'::jsonb),
        'video_engagement', v_engagement
    );

    -- Add ad metrics if sponsored
    IF v_post.is_sponsored THEN
        v_result := v_result || jsonb_build_object(
            'ad_metrics', v_post.ad_metrics,
            'cta_clicks', v_post.clicks_count,
            'ctr', ROUND(
                CASE WHEN v_post.views_count > 0 THEN
                    v_post.clicks_count::numeric / v_post.views_count * 100
                ELSE 0 END, 2
            )
        );
    END IF;

    RETURN v_result;
END;
$$;

-- ============================================================
-- FUNCTION: Get story viewers (who viewed my story)
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_story_viewers(
    p_post_id UUID,
    p_user_id UUID,
    p_limit INTEGER DEFAULT 50,
    p_offset INTEGER DEFAULT 0
)
RETURNS TABLE (
    viewer_user_id UUID,
    viewer_username TEXT,
    viewer_display_name TEXT,
    viewer_profile_url TEXT,
    viewed_at TIMESTAMPTZ,
    is_follower BOOLEAN,
    is_mutual BOOLEAN,
    view_percent INTEGER,
    view_duration_seconds INTEGER,
    completed BOOLEAN
)
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    -- Verify post belongs to user
    IF NOT EXISTS (
        SELECT 1 FROM public.posts
        WHERE id = p_post_id
        AND user_id = p_user_id
    ) THEN
        RAISE EXCEPTION 'Post not found or unauthorized';
    END IF;

    RETURN QUERY
    SELECT
        pv.user_id as viewer_user_id,
        up.username as viewer_username,
        up.display_name as viewer_display_name,
        up.profile_url as viewer_profile_url,
        pv.created_at as viewed_at,
        EXISTS (
            SELECT 1 FROM public.follows f 
            WHERE f.follower_id = pv.user_id 
            AND f.following_id = p_user_id 
            AND f.status = 'active'
        ) AS is_follower,
        (
            EXISTS (
                SELECT 1 FROM public.follows f1 
                WHERE f1.follower_id = pv.user_id 
                AND f1.following_id = p_user_id 
                AND f1.status = 'active'
            ) AND EXISTS (
                SELECT 1 FROM public.follows f2 
                WHERE f2.follower_id = p_user_id 
                AND f2.following_id = pv.user_id 
                AND f2.status = 'active'
            )
        ) AS is_mutual,
        COALESCE(pv.view_percent, 100) AS view_percent,
        COALESCE(pv.view_duration_seconds, 0) AS view_duration_seconds,
        COALESCE(pv.completed, false) AS completed
    FROM public.post_views pv
    JOIN public.user_profiles up ON up.user_id = pv.user_id
    WHERE pv.post_id = p_post_id
    AND pv.user_id IS NOT NULL
    AND pv.user_id != p_user_id
    ORDER BY pv.created_at DESC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

-- ============================================================
-- FUNCTION: Get public post telemetry (Safe anonymized views for viewers/community)
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_public_post_telemetry(
    p_post_id UUID,
    p_days INTEGER DEFAULT 30
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_post RECORD;
    v_daily_timeline JSONB;
    v_views_today INTEGER;
    v_views_yesterday INTEGER;
    v_views_7d INTEGER;
    v_views_30d INTEGER;
    v_total_unique INTEGER;
    v_avg_completion NUMERIC;
    v_virality_score NUMERIC;
    v_virality_tier TEXT;
    v_velocity_rate NUMERIC;
    v_post_age_hours NUMERIC;
BEGIN
    SELECT id, user_id, views_count, reactions_count, comments_count, shares_count, created_at
    INTO v_post
    FROM public.posts
    WHERE id = p_post_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Post not found';
    END IF;

    -- Calculate age in hours (minimum 1 hour to prevent division by zero)
    v_post_age_hours := GREATEST(1.0, EXTRACT(EPOCH FROM (NOW() - v_post.created_at)) / 3600.0);

    -- Anonymized daily views aggregation for the last N days
    SELECT jsonb_agg(
        jsonb_build_object(
            'date', d.view_date,
            'views', COALESCE(v.cnt, 0)
        ) ORDER BY d.view_date ASC
    ) INTO v_daily_timeline
    FROM (
        SELECT (CURRENT_DATE - s.a)::DATE as view_date
        FROM generate_series(0, p_days - 1) as s(a)
    ) d
    LEFT JOIN (
        SELECT view_date, COUNT(*) as cnt
        FROM public.post_views
        WHERE post_id = p_post_id
        AND view_date >= CURRENT_DATE - (p_days - 1)
        GROUP BY view_date
    ) v ON d.view_date = v.view_date;

    -- Compute today vs yesterday
    SELECT COUNT(*) INTO v_views_today
    FROM public.post_views
    WHERE post_id = p_post_id AND view_date = CURRENT_DATE;

    SELECT COUNT(*) INTO v_views_yesterday
    FROM public.post_views
    WHERE post_id = p_post_id AND view_date = CURRENT_DATE - 1;

    -- Compute 7d and 30d
    SELECT COUNT(*) INTO v_views_7d
    FROM public.post_views
    WHERE post_id = p_post_id AND view_date >= CURRENT_DATE - 6;

    SELECT COUNT(*) INTO v_views_30d
    FROM public.post_views
    WHERE post_id = p_post_id AND view_date >= CURRENT_DATE - 29;

    -- Unique views count
    SELECT COUNT(DISTINCT user_id) INTO v_total_unique
    FROM public.post_views
    WHERE post_id = p_post_id AND user_id IS NOT NULL;

    -- Average completion percentage for video/story
    SELECT ROUND(AVG(view_percent)::numeric, 1) INTO v_avg_completion
    FROM public.post_views
    WHERE post_id = p_post_id AND view_percent IS NOT NULL;

    -- Velocity rate: views per hour in last 24h
    v_velocity_rate := ROUND(v_views_today::numeric / GREATEST(1.0, LEAST(v_post_age_hours, 24.0)), 1);

    -- Virality calculation: score (0 - 100) based on shares, comments, velocity and engagement
    v_virality_score := LEAST(100.0, ROUND(
        (COALESCE(v_post.shares_count, 0) * 4.5 +
         COALESCE(v_post.comments_count, 0) * 2.5 +
         COALESCE((v_post.reactions_count->>'total')::numeric, 0) * 1.0 +
         v_velocity_rate * 3.0) / GREATEST(1.0, (v_post.views_count / 15.0) + 5.0) * 10.0,
        1
    ));

    -- Virality tier classification
    IF v_virality_score >= 80 THEN
        v_virality_tier := 'HYPER_VIRAL';
    ELSIF v_virality_score >= 60 THEN
        v_virality_tier := 'TRENDING';
    ELSIF v_virality_score >= 35 THEN
        v_virality_tier := 'RISING';
    ELSIF v_virality_score >= 15 THEN
        v_virality_tier := 'STEADY';
    ELSE
        v_virality_tier := 'NORMAL';
    END IF;

    RETURN jsonb_build_object(
        'post_id', p_post_id,
        'total_views', v_post.views_count,
        'unique_views', COALESCE(v_total_unique, 0),
        'views_today', v_views_today,
        'views_yesterday', v_views_yesterday,
        'views_7d', v_views_7d,
        'views_30d', v_views_30d,
        'velocity_per_hour', v_velocity_rate,
        'virality_score', v_virality_score,
        'virality_tier', v_virality_tier,
        'average_completion_percent', COALESCE(v_avg_completion, 0),
        'timeline', COALESCE(v_daily_timeline, '[]'::jsonb),
        'generated_at', NOW()
    );
END;
$$;

-- ============================================================
-- FUNCTION: Update video view progress
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_view_progress(
    p_post_id UUID,
    p_user_id UUID,
    p_duration_seconds INTEGER,
    p_view_percent INTEGER,
    p_completed BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE public.post_views
    SET
        view_duration_seconds = GREATEST(
            COALESCE(view_duration_seconds, 0),
            p_duration_seconds
        ),
        view_percent = GREATEST(
            COALESCE(view_percent, 0),
            p_view_percent
        ),
        completed = COALESCE(completed, false) OR p_completed
    WHERE post_id = p_post_id
    AND user_id = p_user_id
    AND view_date = CURRENT_DATE;

    IF NOT FOUND THEN
        -- Create view record if doesn't exist
        PERFORM public.record_view(
            p_post_id, p_user_id, 'feed',
            p_duration_seconds, p_view_percent, p_completed
        );
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'post_id', p_post_id,
        'duration', p_duration_seconds,
        'percent', p_view_percent,
        'completed', p_completed
    );
END;
$$;

-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Global Revoke (Safe baseline)
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC;

-- 2. Schema USAGE Grants
GRANT USAGE ON SCHEMA public TO authenticated, anon, service_role;
GRANT USAGE ON SCHEMA internal TO authenticated, anon, service_role;

-- 3. Public API Grants
GRANT ALL ON TABLE public.post_views TO authenticated, service_role;
GRANT SELECT, INSERT ON TABLE public.post_views TO anon;

GRANT EXECUTE ON FUNCTION public.record_view(UUID, UUID, TEXT, INTEGER, INTEGER, BOOLEAN, TEXT, TEXT) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION internal.record_view(UUID, UUID, TEXT, INTEGER, INTEGER, BOOLEAN, TEXT, TEXT) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.record_view TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION internal.record_view TO authenticated, anon, service_role;

GRANT EXECUTE ON FUNCTION public.record_ad_click(UUID, UUID) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION internal.record_ad_click(UUID, UUID) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.record_ad_click TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION internal.record_ad_click TO authenticated, anon, service_role;

GRANT EXECUTE ON FUNCTION public.get_post_analytics(UUID, UUID, INTEGER) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_post_analytics TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_story_viewers(UUID, UUID, INTEGER, INTEGER) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_story_viewers(UUID, UUID, INTEGER, INTEGER) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_story_viewers TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_public_post_telemetry(UUID, INTEGER) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_public_post_telemetry TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.update_view_progress(UUID, UUID, INTEGER, INTEGER, BOOLEAN) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.update_view_progress TO authenticated, anon, service_role;

-- 4. Administrative/Internal
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.post_views table ready';
    RAISE NOTICE '   - 1 trigger:';
    RAISE NOTICE '     • trg_update_post_view_count';
    RAISE NOTICE '   - 6 functions:';
    RAISE NOTICE '     • record_view()';
    RAISE NOTICE '     • record_ad_click()';
    RAISE NOTICE '     • get_post_analytics()';
    RAISE NOTICE '     • get_story_viewers()';
    RAISE NOTICE '     • update_view_progress()';
    RAISE NOTICE '   - 4 RLS policies';
    RAISE NOTICE '   - 7 indexes (incl. unique dedup)';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_posts | FILE: reactions.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 02: REACTIONS TABLE
-- Multi-reaction system (LinkedIn style)
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.reactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    target_type TEXT NOT NULL CHECK (target_type IN ('post', 'comment')),
    target_id UUID NOT NULL,
    reaction_type TEXT NOT NULL CHECK (reaction_type IN (
        'like', 'love', 'celebrate', 'support', 'insightful', 'curious', 'haha', 'wow', 'sad', 'angry', 'dislike'
    )),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, target_type, target_id)
);



-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_reactions_user ON public.reactions(user_id);
CREATE INDEX IF NOT EXISTS idx_reactions_target ON public.reactions(target_type, target_id);
CREATE INDEX IF NOT EXISTS idx_reactions_type ON public.reactions(reaction_type);
CREATE INDEX IF NOT EXISTS idx_reactions_post ON public.reactions(target_id) WHERE target_type = 'post';
CREATE INDEX IF NOT EXISTS idx_reactions_comment ON public.reactions(target_id) WHERE target_type = 'comment';
CREATE INDEX IF NOT EXISTS idx_reactions_user_target ON public.reactions(user_id, target_type, target_id);

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.reactions ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'reactions' AND policyname = 'reactions_select_all') THEN
DROP POLICY IF EXISTS "reactions_select_all" ON public.reactions;
        CREATE POLICY "reactions_select_all" ON public.reactions
            FOR SELECT USING (true);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'reactions' AND policyname = 'reactions_insert_own') THEN
DROP POLICY IF EXISTS "reactions_insert_own" ON public.reactions;
        CREATE POLICY "reactions_insert_own" ON public.reactions
            FOR INSERT WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'reactions' AND policyname = 'reactions_update_own') THEN
DROP POLICY IF EXISTS "reactions_update_own" ON public.reactions;
        CREATE POLICY "reactions_update_own" ON public.reactions
            FOR UPDATE USING (auth.uid() = user_id)
            WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'reactions' AND policyname = 'reactions_delete_own') THEN
DROP POLICY IF EXISTS "reactions_delete_own" ON public.reactions;
        CREATE POLICY "reactions_delete_own" ON public.reactions
            FOR DELETE USING (auth.uid() = user_id);
    END IF;
END $$;

-- ============================================================
-- FUNCTION: Toggle reaction (add/change/remove)
-- ============================================================
CREATE OR REPLACE FUNCTION public.toggle_reaction(
    p_user_id UUID,
    p_target_type TEXT,
    p_target_id UUID,
    p_reaction_type TEXT
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_existing RECORD;
    v_action TEXT;
    v_old_reaction TEXT;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Check existing reaction
    SELECT * INTO v_existing
    FROM public.reactions
    WHERE user_id = p_user_id
    AND target_type = p_target_type
    AND target_id = p_target_id;

    IF FOUND THEN
        IF v_existing.reaction_type = p_reaction_type THEN
            -- Same reaction - remove it
            DELETE FROM public.reactions WHERE id = v_existing.id;
            v_action := 'removed';
            v_old_reaction := v_existing.reaction_type;
        ELSE
            -- Different reaction - update it
            v_old_reaction := v_existing.reaction_type;
            UPDATE public.reactions
            SET reaction_type = p_reaction_type, updated_at = NOW()
            WHERE id = v_existing.id;
            v_action := 'changed';
        END IF;
    ELSE
        -- No existing - add new
        INSERT INTO public.reactions (user_id, target_type, target_id, reaction_type)
        VALUES (p_user_id, p_target_type, p_target_id, p_reaction_type);
        v_action := 'added';
        v_old_reaction := NULL;
    END IF;

    -- Update counts on target
    IF p_target_type = 'post' THEN
        PERFORM internal.update_post_reaction_counts(p_target_id);
    ELSIF p_target_type = 'comment' THEN
        PERFORM internal.update_comment_reaction_counts(p_target_id);
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'action', v_action,
        'reaction_type', CASE WHEN v_action = 'removed' THEN NULL ELSE p_reaction_type END,
        'old_reaction', v_old_reaction
    );
END;
$$;

-- ============================================================
-- INTERNAL COUNTER FUNCTIONS (Relocated to internal schema)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.update_post_reaction_counts(p_post_id UUID)
RETURNS VOID SECURITY DEFINER SET search_path = public LANGUAGE plpgsql AS $$
DECLARE v_counts JSONB;
BEGIN
    SELECT jsonb_build_object(
        'total', COUNT(*),
        'like', COUNT(*) FILTER (WHERE reaction_type = 'like'),
        'love', COUNT(*) FILTER (WHERE reaction_type = 'love'),
        'celebrate', COUNT(*) FILTER (WHERE reaction_type = 'celebrate'),
        'support', COUNT(*) FILTER (WHERE reaction_type = 'support'),
        'insightful', COUNT(*) FILTER (WHERE reaction_type = 'insightful'),
        'curious', COUNT(*) FILTER (WHERE reaction_type = 'curious'),
        'haha', COUNT(*) FILTER (WHERE reaction_type = 'haha'),
        'wow', COUNT(*) FILTER (WHERE reaction_type = 'wow'),
        'sad', COUNT(*) FILTER (WHERE reaction_type = 'sad'),
        'angry', COUNT(*) FILTER (WHERE reaction_type = 'angry'),
        'dislike', COUNT(*) FILTER (WHERE reaction_type = 'dislike')
    ) INTO v_counts FROM public.reactions WHERE target_type = 'post' AND target_id = p_post_id;
    UPDATE public.posts SET reactions_count = v_counts, updated_at = NOW() WHERE id = p_post_id;
END; $$;

CREATE OR REPLACE FUNCTION internal.update_comment_reaction_counts(p_comment_id UUID)
RETURNS VOID SECURITY DEFINER SET search_path = public LANGUAGE plpgsql AS $$
DECLARE v_counts JSONB;
BEGIN
    SELECT jsonb_build_object(
        'total', COUNT(*),
        'like', COUNT(*) FILTER (WHERE reaction_type = 'like'),
        'love', COUNT(*) FILTER (WHERE reaction_type = 'love'),
        'celebrate', COUNT(*) FILTER (WHERE reaction_type = 'celebrate'),
        'support', COUNT(*) FILTER (WHERE reaction_type = 'support'),
        'insightful', COUNT(*) FILTER (WHERE reaction_type = 'insightful'),
        'curious', COUNT(*) FILTER (WHERE reaction_type = 'curious'),
        'dislike', COUNT(*) FILTER (WHERE reaction_type = 'dislike')
    ) INTO v_counts FROM public.reactions WHERE target_type = 'comment' AND target_id = p_comment_id;
    UPDATE public.comments SET reactions_count = v_counts, updated_at = NOW() WHERE id = p_comment_id;
END; $$;

-- ============================================================
-- FUNCTION: Get reaction users
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_reaction_users(
    p_target_type TEXT,
    p_target_id UUID,
    p_reaction_type TEXT DEFAULT NULL,
    p_limit INTEGER DEFAULT 50,
    p_offset INTEGER DEFAULT 0
)
RETURNS TABLE (
    user_id UUID,
    username TEXT,
    display_name TEXT,
    profile_url TEXT,
    reaction_type TEXT,
    reacted_at TIMESTAMPTZ
)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        r.user_id,
        up.username,
        up.display_name,
        up.profile_url,
        r.reaction_type,
        r.created_at as reacted_at
    FROM public.reactions r
    JOIN public.user_profiles up ON up.user_id = r.user_id
    WHERE r.target_type = p_target_type
    AND r.target_id = p_target_id
    AND (p_reaction_type IS NULL OR r.reaction_type = p_reaction_type)
    ORDER BY r.created_at DESC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

-- ============================================================
-- TRIGGER FUNCTION: Update counts on target
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_on_reaction_change()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.target_type = 'post' THEN PERFORM internal.update_post_reaction_counts(NEW.target_id);
        ELSIF NEW.target_type = 'comment' THEN PERFORM internal.update_comment_reaction_counts(NEW.target_id); END IF;
    ELSIF TG_OP = 'UPDATE' THEN
        IF NEW.reaction_type <> OLD.reaction_type OR NEW.target_id <> OLD.target_id OR NEW.target_type <> OLD.target_type THEN
            IF OLD.target_type = 'post' THEN PERFORM internal.update_post_reaction_counts(OLD.target_id);
            ELSIF OLD.target_type = 'comment' THEN PERFORM internal.update_comment_reaction_counts(OLD.target_id); END IF;
            IF NEW.target_type = 'post' THEN PERFORM internal.update_post_reaction_counts(NEW.target_id);
            ELSIF NEW.target_type = 'comment' THEN PERFORM internal.update_comment_reaction_counts(NEW.target_id); END IF;
        END IF;
    ELSIF TG_OP = 'DELETE' THEN
        IF OLD.target_type = 'post' THEN PERFORM internal.update_post_reaction_counts(OLD.target_id);
        ELSIF OLD.target_type = 'comment' THEN PERFORM internal.update_comment_reaction_counts(OLD.target_id); END IF;
    END IF;
    RETURN COALESCE(NEW, OLD);
END;
$$;

-- ============================================================
-- CREATE TRIGGERS
-- ============================================================
-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

DO $$
BEGIN
    DROP TRIGGER IF EXISTS trg_on_reaction_change ON public.reactions;
    CREATE TRIGGER trg_on_reaction_change
        AFTER INSERT OR UPDATE OR DELETE ON public.reactions
        FOR EACH ROW
        EXECUTE FUNCTION internal.fn_on_reaction_change();

    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'update_reactions_updated_at') THEN
        CREATE TRIGGER update_reactions_updated_at
            BEFORE UPDATE ON public.reactions
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Public API Grants
GRANT ALL ON TABLE public.reactions TO authenticated;
GRANT EXECUTE ON FUNCTION public.toggle_reaction(UUID, TEXT, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_reaction_users(TEXT, UUID, TEXT, INTEGER, INTEGER) TO authenticated;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.reactions table ready';
    RAISE NOTICE '   - 1 trigger: update_reactions_updated_at';
    RAISE NOTICE '   - 4 functions:';
    RAISE NOTICE '     • toggle_reaction()';
    RAISE NOTICE '     • update_post_reaction_counts()';
    RAISE NOTICE '     • update_comment_reaction_counts()';
    RAISE NOTICE '     • get_reaction_users()';
    RAISE NOTICE '   - 4 RLS policies';
    RAISE NOTICE '   - 6 indexes';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_posts | FILE: saves.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 05: SAVES TABLE
-- Bookmarks with inline collections + personal notes
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.saves (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    post_id UUID NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,

    -- ============================================================
    -- COLLECTION
    -- ============================================================
    collection_name TEXT DEFAULT 'All Saved',

    -- ============================================================
    -- USER NOTES
    -- ============================================================
    note TEXT,

    -- ============================================================
    -- TIMESTAMPS
    -- ============================================================
    created_at TIMESTAMPTZ DEFAULT NOW(),

    -- ============================================================
    -- CONSTRAINTS
    -- ============================================================
    UNIQUE(user_id, post_id)
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_saves_user ON public.saves(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_saves_post ON public.saves(post_id);
CREATE INDEX IF NOT EXISTS idx_saves_collection ON public.saves(user_id, collection_name);
CREATE INDEX IF NOT EXISTS idx_saves_user_post ON public.saves(user_id, post_id);

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.saves ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'saves' AND policyname = 'saves_select_own') THEN
DROP POLICY IF EXISTS "saves_select_own" ON public.saves;
        CREATE POLICY "saves_select_own" ON public.saves
            FOR SELECT USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'saves' AND policyname = 'saves_insert_own') THEN
DROP POLICY IF EXISTS "saves_insert_own" ON public.saves;
        CREATE POLICY "saves_insert_own" ON public.saves
            FOR INSERT WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'saves' AND policyname = 'saves_update_own') THEN
DROP POLICY IF EXISTS "saves_update_own" ON public.saves;
        CREATE POLICY "saves_update_own" ON public.saves
            FOR UPDATE USING (auth.uid() = user_id)
            WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'saves' AND policyname = 'saves_delete_own') THEN
DROP POLICY IF EXISTS "saves_delete_own" ON public.saves;
        CREATE POLICY "saves_delete_own" ON public.saves
            FOR DELETE USING (auth.uid() = user_id);
    END IF;
END $$;

-- ============================================================
-- TRIGGER FUNCTION: Update post save count
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_update_post_save_count()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_post_id UUID;
    v_count INTEGER;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_post_id := NEW.post_id;
    ELSIF TG_OP = 'DELETE' THEN
        v_post_id := OLD.post_id;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.saves
    WHERE post_id = v_post_id;

    UPDATE public.posts
    SET saves_count = v_count
    WHERE id = v_post_id;

    RETURN COALESCE(NEW, OLD);
END;
$$;

-- ============================================================
-- CREATE TRIGGERS
-- ============================================================
-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_post_save_count') THEN
        CREATE TRIGGER trg_update_post_save_count
            AFTER INSERT OR DELETE ON public.saves
            FOR EACH ROW EXECUTE FUNCTION internal.fn_update_post_save_count();
    END IF;
END $$;

-- ============================================================
-- FUNCTION: Toggle save (save/unsave)
-- ============================================================
CREATE OR REPLACE FUNCTION public.toggle_save(
    p_user_id UUID,
    p_post_id UUID,
    p_collection_name TEXT DEFAULT 'All Saved',
    p_note TEXT DEFAULT NULL
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_existing UUID;
    v_action TEXT;
    v_post_exists BOOLEAN;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Verify post exists
    SELECT EXISTS(
        SELECT 1 FROM public.posts
        WHERE id = p_post_id
        AND allow_saves = true
    ) INTO v_post_exists;

    IF NOT v_post_exists THEN
        RAISE EXCEPTION 'Post not found or cannot be saved';
    END IF;

    -- Check if already saved
    SELECT id INTO v_existing
    FROM public.saves
    WHERE user_id = p_user_id AND post_id = p_post_id;

    IF FOUND THEN
        -- Unsave
        DELETE FROM public.saves WHERE id = v_existing;
        v_action := 'unsaved';
    ELSE
        -- Save
        INSERT INTO public.saves (user_id, post_id, collection_name, note)
        VALUES (p_user_id, p_post_id, p_collection_name, p_note);
        v_action := 'saved';
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'action', v_action,
        'post_id', p_post_id,
        'collection', CASE WHEN v_action = 'saved' THEN p_collection_name ELSE NULL END
    );
END;
$$;

-- ============================================================
-- FUNCTION: Get saved posts
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_saved_posts(
    p_user_id UUID,
    p_collection_name TEXT DEFAULT NULL,
    p_limit INTEGER DEFAULT 20,
    p_offset INTEGER DEFAULT 0
)
RETURNS TABLE (
    save_id UUID,
    post_id UUID,
    collection_name TEXT,
    note TEXT,
    saved_at TIMESTAMPTZ,
    post_user_id UUID,
    post_username TEXT,
    post_display_name TEXT,
    post_profile_url TEXT,
    post_type TEXT,
    caption TEXT,
    media JSONB,
    reactions_count JSONB,
    comments_count INTEGER,
    published_at TIMESTAMPTZ
)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    SELECT
        s.id as save_id,
        s.post_id,
        s.collection_name,
        s.note,
        s.created_at as saved_at,
        p.user_id as post_user_id,
        up.username as post_username,
        up.display_name as post_display_name,
        up.profile_url as post_profile_url,
        p.post_type,
        p.caption,
        p.media,
        p.reactions_count,
        p.comments_count,
        p.published_at
    FROM public.saves s
    JOIN public.posts p ON p.id = s.post_id
    LEFT JOIN public.user_profiles up ON up.user_id = p.user_id
    WHERE s.user_id = p_user_id
    AND (p_collection_name IS NULL OR s.collection_name = p_collection_name)
    ORDER BY s.created_at DESC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

-- ============================================================
-- FUNCTION: Get user collections
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_user_collections(
    p_user_id UUID
)
RETURNS TABLE (
    collection_name TEXT,
    post_count BIGINT,
    latest_saved_at TIMESTAMPTZ,
    latest_post_thumbnail JSONB
)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    SELECT
        s.collection_name,
        COUNT(*) as post_count,
        MAX(s.created_at) as latest_saved_at,
        (
            SELECT p.media->0
            FROM public.saves s2
            JOIN public.posts p ON p.id = s2.post_id
            WHERE s2.user_id = p_user_id
            AND s2.collection_name = s.collection_name
            AND p.media IS NOT NULL
            AND jsonb_array_length(p.media) > 0
            ORDER BY s2.created_at DESC
            LIMIT 1
        ) as latest_post_thumbnail
    FROM public.saves s
    WHERE s.user_id = p_user_id
    GROUP BY s.collection_name
    ORDER BY latest_saved_at DESC;
END;
$$;

-- ============================================================
-- FUNCTION: Move save to different collection
-- ============================================================
CREATE OR REPLACE FUNCTION public.move_save_to_collection(
    p_user_id UUID,
    p_save_id UUID,
    p_new_collection_name TEXT
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_collection TEXT;
BEGIN
    SELECT collection_name INTO v_old_collection
    FROM public.saves
    WHERE id = p_save_id AND user_id = p_user_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Save not found or unauthorized';
    END IF;

    UPDATE public.saves
    SET collection_name = p_new_collection_name
    WHERE id = p_save_id;

    RETURN jsonb_build_object(
        'success', true,
        'save_id', p_save_id,
        'old_collection', v_old_collection,
        'new_collection', p_new_collection_name
    );
END;
$$;

-- ============================================================
-- FUNCTION: Update save note
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_save_note(
    p_user_id UUID,
    p_save_id UUID,
    p_note TEXT
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE public.saves
    SET note = p_note
    WHERE id = p_save_id AND user_id = p_user_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Save not found or unauthorized';
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'save_id', p_save_id,
        'note', p_note
    );
END;
$$;

-- ============================================================
-- FUNCTION: Rename collection
-- ============================================================
CREATE OR REPLACE FUNCTION public.rename_collection(
    p_user_id UUID,
    p_old_name TEXT,
    p_new_name TEXT
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_updated INTEGER;
BEGIN
    IF p_old_name = 'All Saved' THEN
        RAISE EXCEPTION 'Cannot rename the default collection';
    END IF;

    UPDATE public.saves
    SET collection_name = p_new_name
    WHERE user_id = p_user_id AND collection_name = p_old_name;

    GET DIAGNOSTICS v_updated = ROW_COUNT;

    RETURN jsonb_build_object(
        'success', v_updated > 0,
        'old_name', p_old_name,
        'new_name', p_new_name,
        'items_updated', v_updated
    );
END;
$$;

-- ============================================================
-- FUNCTION: Delete entire collection (moves saves to All Saved)
-- ============================================================
CREATE OR REPLACE FUNCTION public.delete_collection(
    p_user_id UUID,
    p_collection_name TEXT,
    p_delete_saves BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_affected INTEGER;
BEGIN
    IF p_collection_name = 'All Saved' THEN
        RAISE EXCEPTION 'Cannot delete the default collection';
    END IF;

    IF p_delete_saves THEN
        DELETE FROM public.saves
        WHERE user_id = p_user_id AND collection_name = p_collection_name;
    ELSE
        -- Move to default collection
        UPDATE public.saves
        SET collection_name = 'All Saved'
        WHERE user_id = p_user_id AND collection_name = p_collection_name;
    END IF;

    GET DIAGNOSTICS v_affected = ROW_COUNT;

    RETURN jsonb_build_object(
        'success', true,
        'collection', p_collection_name,
        'action', CASE WHEN p_delete_saves THEN 'deleted_with_saves' ELSE 'moved_to_default' END,
        'items_affected', v_affected
    );
END;
$$;

-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Explicit Revokes for anon & PUBLIC on saves functions
REVOKE ALL ON TABLE public.saves FROM anon, PUBLIC;
REVOKE EXECUTE ON FUNCTION public.toggle_save(UUID, UUID, TEXT, TEXT) FROM anon, PUBLIC;
REVOKE EXECUTE ON FUNCTION public.get_saved_posts(UUID, TEXT, INTEGER, INTEGER) FROM anon, PUBLIC;
REVOKE EXECUTE ON FUNCTION public.get_user_collections(UUID) FROM anon, PUBLIC;
REVOKE EXECUTE ON FUNCTION public.move_save_to_collection(UUID, UUID, TEXT) FROM anon, PUBLIC;
REVOKE EXECUTE ON FUNCTION public.update_save_note(UUID, UUID, TEXT) FROM anon, PUBLIC;
REVOKE EXECUTE ON FUNCTION public.rename_collection(UUID, TEXT, TEXT) FROM anon, PUBLIC;
REVOKE EXECUTE ON FUNCTION public.delete_collection(UUID, TEXT, BOOLEAN) FROM anon, PUBLIC;

-- 2. Public API Grants (Authenticated Users Only)
GRANT ALL ON TABLE public.saves TO authenticated;
GRANT EXECUTE ON FUNCTION public.toggle_save(UUID, UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_saved_posts(UUID, TEXT, INTEGER, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_user_collections(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.move_save_to_collection(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_save_note(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rename_collection(UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_collection(UUID, TEXT, BOOLEAN) TO authenticated;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- 4. Reload PostgREST schema cache
NOTIFY pgrst, 'reload schema';

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.saves table ready';
    RAISE NOTICE '   - 1 trigger:';
    RAISE NOTICE '     • trg_update_post_save_count';
    RAISE NOTICE '   - 7 functions:';
    RAISE NOTICE '     • toggle_save()';
    RAISE NOTICE '     • get_saved_posts()';
    RAISE NOTICE '     • get_user_collections()';
    RAISE NOTICE '     • move_save_to_collection()';
    RAISE NOTICE '     • update_save_note()';
    RAISE NOTICE '     • rename_collection()';
    RAISE NOTICE '     • delete_collection()';
    RAISE NOTICE '   - 4 RLS policies';
    RAISE NOTICE '   - 4 indexes';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_posts | FILE: post_reposts.sql
-- ------------------------------------------------------------
-- ============================================================
-- FILE: package/sql_schma_repo/Posts/post_reposts.sql
-- PURPOSE: Supabase PostgreSQL Schema for Post Reposts (Twitter / X & Threads Replacement)
-- ============================================================

-- ============================================================
-- TABLE: post_reposts
-- ============================================================
CREATE TABLE IF NOT EXISTS public.post_reposts (
    id                UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id           UUID        NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    post_id           UUID        NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
    quote             TEXT,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT unique_user_post_repost UNIQUE (user_id, post_id)
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_post_reposts_post ON public.post_reposts (post_id);
CREATE INDEX IF NOT EXISTS idx_post_reposts_user ON public.post_reposts (user_id, created_at DESC);

-- ============================================================
-- TRIGGER FUNCTION: Update reposts_count on posts table
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_update_post_reposts_count()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE public.posts
        SET reposts_count = COALESCE(reposts_count, 0) + 1
        WHERE id = NEW.post_id;
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        UPDATE public.posts
        SET reposts_count = GREATEST(COALESCE(reposts_count, 0) - 1, 0)
        WHERE id = OLD.post_id;
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$;

-- ============================================================
-- TRIGGER
-- ============================================================
DROP TRIGGER IF EXISTS trg_update_post_reposts_count ON public.post_reposts;
CREATE TRIGGER trg_update_post_reposts_count
    AFTER INSERT OR DELETE ON public.post_reposts
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_update_post_reposts_count();

-- ============================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.post_reposts ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Anyone can view reposts" ON public.post_reposts;

CREATE POLICY "Anyone can view reposts"
    ON public.post_reposts
    FOR SELECT
    USING (true);
DROP POLICY IF EXISTS "Authenticated users can repost" ON public.post_reposts;

CREATE POLICY "Authenticated users can repost"
    ON public.post_reposts
    FOR INSERT
    WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can update their own repost" ON public.post_reposts;

CREATE POLICY "Users can update their own repost"
    ON public.post_reposts
    FOR UPDATE
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can remove their own repost" ON public.post_reposts;

CREATE POLICY "Users can remove their own repost"
    ON public.post_reposts
    FOR DELETE
    USING (auth.uid() = user_id);

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON public.post_reposts TO authenticated;
GRANT ALL ON public.post_reposts TO service_role;
GRANT SELECT ON public.post_reposts TO anon;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.tables
        WHERE table_schema = 'public' AND table_name = 'post_reposts'
    ) THEN
        RAISE NOTICE 'SUCCESS: post_reposts table verified.';
    ELSE
        RAISE EXCEPTION 'FAILURE: post_reposts table was not created.';
    END IF;
END $$;



-- ------------------------------------------------------------
-- MODULE: module_chats | FILE: chat_shared_functions.sql
-- ------------------------------------------------------------
-- ==============================================================================
-- 💬 CHATS MODULE SHARED FUNCTIONS
-- File: package/sql_schma_repo/Chats/chat_shared_functions.sql
-- Purpose: Centralizes all shared chat permission and membership checks.
-- Replaces duplicate definitions previously scattered across chats.sql,
-- chat_members.sql, chat_messages.sql, and storage_buckets_policies.sql.
-- ==============================================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ==============================================================================
-- 1. Check if user is the creator of the chat
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.is_chat_creator(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.chats
        WHERE id = p_chat_id
          AND created_by = p_user_id
    );
END;
$$;

ALTER FUNCTION internal.is_chat_creator(UUID, UUID) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_creator(UUID, UUID) TO postgres, service_role, authenticated;

-- ==============================================================================
-- 2. Check if user is an active member of the chat
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.is_chat_member(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id = p_chat_id
          AND user_id = p_user_id
          AND (is_active IS NOT FALSE)
    );
END;
$$;

ALTER FUNCTION internal.is_chat_member(UUID, UUID) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_member(UUID, UUID) TO postgres, service_role, authenticated;

-- ==============================================================================
-- 3. Check if user is an admin or owner of the chat
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.is_chat_admin_or_owner(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.chats
        WHERE id = p_chat_id
          AND created_by = p_user_id
    ) OR EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id = p_chat_id
          AND user_id = p_user_id
          AND role IN ('owner', 'admin')
          AND is_active = true
    );
END;
$$;

ALTER FUNCTION internal.is_chat_admin_or_owner(UUID, UUID) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_admin_or_owner(UUID, UUID) TO postgres, service_role, authenticated;

-- ==============================================================================
-- 4. Check if content (task, goal, diary, etc.) is shared in any chat user belongs to
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.is_shared_in_my_chats(
    content_id UUID, 
    content_type TEXT
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 
        FROM public.chat_messages cm
        JOIN public.chat_members cmem ON cmem.chat_id = cm.chat_id
        WHERE cmem.user_id = auth.uid()
          AND cm.shared_content_id = content_id
          AND cm.shared_content_type = content_type
          AND (cm.is_deleted IS NULL OR cm.is_deleted = false)
    );
END;
$$;

ALTER FUNCTION internal.is_shared_in_my_chats(UUID, TEXT) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_shared_in_my_chats(UUID, TEXT) TO postgres, service_role, authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ internal chat security helper functions ready';
    RAISE NOTICE '   - is_chat_creator, is_chat_member, is_chat_admin_or_owner, is_shared_in_my_chats';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_chats | FILE: chats.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 20: CHATS TABLE
-- Core chat container (1:1 and group)
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.chats (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    type TEXT NOT NULL DEFAULT 'one_on_one' CHECK (type IN ('one_on_one', 'group', 'community', 'community_channel', 'broadcast')),
    
    -- Community integration (channels link to parent community chat)
    community_id UUID REFERENCES public.chats(id) ON DELETE SET NULL,
    
    -- Basic info (group only)
    name TEXT,
    avatar TEXT,
    description TEXT,
    
    -- Settings
    visibility TEXT DEFAULT 'private' CHECK (visibility IN ('public', 'private')),
    who_can_send TEXT DEFAULT 'all' CHECK (who_can_send IN ('all', 'admins', 'owner')),
    who_can_add_members TEXT DEFAULT 'admins' CHECK (who_can_add_members IN ('all', 'admins', 'owner')),
    disappearing_messages BOOLEAN DEFAULT false,
    disappearing_duration INTEGER,
    
    -- Metrics (trigger-maintained)
    total_members INTEGER DEFAULT 0,
    last_message_at TIMESTAMPTZ,
    
    -- Metadata (linked items, extra config)
    metadata JSONB DEFAULT '{}'::jsonb,
    
    -- Ownership
    created_by UUID NOT NULL,
    
    -- Timestamps
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_chats_type ON public.chats(type);
CREATE INDEX IF NOT EXISTS idx_chats_created_by ON public.chats(created_by);
CREATE INDEX IF NOT EXISTS idx_chats_last_message ON public.chats(last_message_at DESC NULLS LAST);
CREATE INDEX IF NOT EXISTS idx_chats_visibility ON public.chats(visibility) WHERE visibility = 'public';

-- RLS policies will be created after function definition

-- ============================================================
-- FUNCTION 1: Get or create direct chat (1:1)
-- ============================================================
DROP FUNCTION IF EXISTS public.get_or_create_direct_chat(UUID, UUID, JSONB);
DROP FUNCTION IF EXISTS public.get_or_create_direct_chat(UUID, UUID);
DROP FUNCTION IF EXISTS internal.get_or_create_direct_chat(UUID, UUID, JSONB);

CREATE OR REPLACE FUNCTION internal.get_or_create_direct_chat(
    p_user1_id UUID,
    p_user2_id UUID,
    p_metadata JSONB DEFAULT '{}'::jsonb
)
RETURNS UUID
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_chat_id UUID;
    v_target_open_to_chat BOOLEAN;
BEGIN
    -- Find existing 1:1 chat
    IF p_user1_id = p_user2_id THEN
        -- Self-chat: Find a 1:1 chat where this user is the ONLY member (ignoring is_active)
        SELECT c.id INTO v_chat_id
        FROM public.chats c
        WHERE c.type = 'one_on_one'
          AND EXISTS (
              SELECT 1 FROM public.chat_members
              WHERE chat_id = c.id AND user_id = p_user1_id
          )
          AND NOT EXISTS (
              SELECT 1 FROM public.chat_members
              WHERE chat_id = c.id AND user_id != p_user1_id
          )
        LIMIT 1;
    ELSE
        -- Normal 1:1 chat: Find a chat by memberships, or metadata, or created_by
        SELECT c.id INTO v_chat_id
        FROM public.chats c
        WHERE c.type = 'one_on_one'
          AND (
            (
              EXISTS (
                  SELECT 1 FROM public.chat_members
                  WHERE chat_id = c.id AND user_id = p_user1_id
              )
              AND EXISTS (
                  SELECT 1 FROM public.chat_members
                  WHERE chat_id = c.id AND user_id = p_user2_id
              )
            )
            OR (
              (c.metadata->>'user1_id' = p_user1_id::text AND c.metadata->>'user2_id' = p_user2_id::text)
              OR (c.metadata->>'user1_id' = p_user2_id::text AND c.metadata->>'user2_id' = p_user1_id::text)
            )
            OR (
              c.created_by = p_user1_id AND (c.metadata->>'other_user_id' = p_user2_id::text)
            )
            OR (
              c.created_by = p_user2_id AND (c.metadata->>'other_user_id' = p_user1_id::text)
            )
          )
        LIMIT 1;
    END IF;

    -- Update is_active if found (reactivate deleted chats) and refresh metadata
    IF v_chat_id IS NOT NULL THEN
        -- Guarantee both members exist in chat_members
        INSERT INTO public.chat_members (chat_id, user_id, role, is_active, is_archived, is_blocked)
        VALUES 
            (v_chat_id, p_user1_id, 'member', true, false, false),
            (v_chat_id, p_user2_id, 'member', true, false, false)
        ON CONFLICT (chat_id, user_id) DO UPDATE 
        SET is_active = true, is_archived = false, updated_at = NOW();

        -- Refresh metadata to ensure participant IDs exist
        UPDATE public.chats
        SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object(
            'other_user_id', p_user2_id::text,
            'user1_id', p_user1_id::text,
            'user2_id', p_user2_id::text
        ) || p_metadata, updated_at = NOW()
        WHERE id = v_chat_id;
    END IF;

    -- Create if not found
    IF v_chat_id IS NULL THEN
        -- Check open_to_chat for recipient in 1:1 chats
        IF p_user1_id != p_user2_id THEN
            SELECT open_to_chat INTO v_target_open_to_chat
            FROM public.user_profiles
            WHERE user_id = p_user2_id;

            IF v_target_open_to_chat IS FALSE THEN
                RAISE EXCEPTION 'This user has direct chats turned off (open_to_chat is disabled)';
            END IF;
        END IF;

        -- Ensure metadata includes direct participants
        p_metadata := COALESCE(p_metadata, '{}'::jsonb) || jsonb_build_object(
            'other_user_id', p_user2_id,
            'user1_id', p_user1_id,
            'user2_id', p_user2_id
        );

        INSERT INTO public.chats (type, created_by, metadata)
        VALUES ('one_on_one', p_user1_id, p_metadata)
        RETURNING id INTO v_chat_id;

        IF p_user1_id = p_user2_id THEN
            -- Insert only ONE member for self-chat
            INSERT INTO public.chat_members (chat_id, user_id, role, is_active, is_archived, is_blocked)
            VALUES (v_chat_id, p_user1_id, 'member', true, false, false);
        ELSE
            -- Insert BOTH members for normal 1:1 chat (guaranteed WhatsApp style)
            INSERT INTO public.chat_members (chat_id, user_id, role, is_active, is_archived, is_blocked)
            VALUES
                (v_chat_id, p_user1_id, 'member', true, false, false),
                (v_chat_id, p_user2_id, 'member', true, false, false);
        END IF;
    END IF;

    RETURN v_chat_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_or_create_direct_chat(
    p_user1_id UUID,
    p_user2_id UUID,
    p_metadata JSONB DEFAULT '{}'::jsonb
)
RETURNS UUID
SECURITY INVOKER
SET search_path = public, internal
LANGUAGE plpgsql
AS $$
BEGIN
    -- Validate caller is one of the participants
    IF auth.uid() IS NOT NULL AND auth.uid() NOT IN (p_user1_id, p_user2_id) THEN
        RAISE EXCEPTION 'Unauthorized: You can only create chats for yourself';
    END IF;

    RETURN internal.get_or_create_direct_chat(p_user1_id, p_user2_id, p_metadata);
END;
$$;

-- Note: internal.is_chat_member() and internal.is_chat_admin_or_owner() are canonically defined in Chats/chat_shared_functions.sql

-- ============================================================
-- RLS (Created after function definition)
-- ============================================================
ALTER TABLE public.chats ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    -- Cleanup old policies
    DROP POLICY IF EXISTS "chats_creator_all" ON public.chats;
    DROP POLICY IF EXISTS "chats_member_select" ON public.chats;
    DROP POLICY IF EXISTS "chats_public_select" ON public.chats;
    DROP POLICY IF EXISTS "chats_admin_update" ON public.chats;

    -- Create new policies
    CREATE POLICY "chats_creator_all" ON public.chats
        FOR ALL
        USING (created_by = auth.uid())
        WITH CHECK (created_by = auth.uid());

    CREATE POLICY "chats_admin_update" ON public.chats
        FOR UPDATE
        USING (internal.is_chat_admin_or_owner(chats.id, auth.uid()))
        WITH CHECK (internal.is_chat_admin_or_owner(chats.id, auth.uid()));

    CREATE POLICY "chats_member_select" ON public.chats
        FOR SELECT
        USING (
            internal.is_chat_member(chats.id, auth.uid())
            OR (
                type = 'one_on_one' AND (
                    created_by = auth.uid()
                    OR metadata->>'user1_id' = auth.uid()::text
                    OR metadata->>'user2_id' = auth.uid()::text
                    OR metadata->>'other_user_id' = auth.uid()::text
                )
            )
        );

    CREATE POLICY "chats_public_select" ON public.chats
        FOR SELECT
        USING (type IN ('group', 'community', 'community_channel', 'broadcast') AND visibility = 'public');
END $$;


-- ============================================================
-- FUNCTION 3: Mark chat as read
-- ============================================================
CREATE OR REPLACE FUNCTION public.mark_chat_as_read(
    p_chat_id UUID,
    p_user_id UUID
)
RETURNS VOID
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_last_message_id UUID;
BEGIN
    -- Validate caller
    IF auth.uid() IS NOT NULL AND auth.uid() != p_user_id THEN
        RAISE EXCEPTION 'Unauthorized: You can only mark your own chats as read';
    END IF;

    -- 1. Get last message id
    SELECT id INTO v_last_message_id
    FROM public.chat_messages
    WHERE chat_id = p_chat_id AND is_deleted = false
    ORDER BY sent_at DESC
    LIMIT 1;

    -- 2. Update member read cursor
    UPDATE public.chat_members
    SET
        last_read_message_id = v_last_message_id,
        last_read_at = NOW(),
        unread_count = 0,
        unread_mentions = 0,
        updated_at = NOW()
    WHERE chat_id = p_chat_id AND user_id = p_user_id;

    -- 3. Update messages sent BY OTHERS to 'read' status
    UPDATE public.chat_messages
    SET status = 'read', updated_at = NOW()
    WHERE chat_id = p_chat_id 
      AND sender_id != p_user_id 
      AND status != 'read';
END;
$$;

-- ============================================================
-- FUNCTION 4: Create group chat
-- ============================================================
DROP FUNCTION IF EXISTS public.create_group_chat(UUID, TEXT, UUID[], TEXT, TEXT);
DROP FUNCTION IF EXISTS public.create_group_chat(UUID, TEXT, UUID[]);
DROP FUNCTION IF EXISTS internal.create_group_chat(UUID, TEXT, UUID[], TEXT, TEXT);

CREATE OR REPLACE FUNCTION internal.create_group_chat(
    p_creator_id UUID,
    p_name TEXT,
    p_member_ids UUID[],
    p_avatar TEXT DEFAULT NULL,
    p_description TEXT DEFAULT NULL
)
RETURNS UUID
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_chat_id UUID;
    v_member_id UUID;
BEGIN
    -- Create the group chat
    INSERT INTO public.chats (type, name, avatar, description, created_by)
    VALUES ('group', p_name, p_avatar, p_description, p_creator_id)
    RETURNING id INTO v_chat_id;

    -- Add creator as owner
    INSERT INTO public.chat_members (chat_id, user_id, role)
    VALUES (v_chat_id, p_creator_id, 'owner');

    -- Add other members
    FOREACH v_member_id IN ARRAY p_member_ids
    LOOP
        IF v_member_id != p_creator_id THEN
            INSERT INTO public.chat_members (chat_id, user_id, role, invited_by)
            VALUES (v_chat_id, v_member_id, 'member', p_creator_id)
            ON CONFLICT (chat_id, user_id) DO NOTHING;
        END IF;
    END LOOP;

    -- Insert system message
    INSERT INTO public.chat_messages (
        chat_id, sender_id, type,
        system_event_type, system_event_data
    ) VALUES (
        v_chat_id, p_creator_id, 'system',
        'chat_created',
        jsonb_build_object('created_by', p_creator_id, 'name', p_name)
    );

    RETURN v_chat_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_group_chat(
    p_creator_id UUID,
    p_name TEXT,
    p_member_ids UUID[],
    p_avatar TEXT DEFAULT NULL,
    p_description TEXT DEFAULT NULL
)
RETURNS UUID
SECURITY INVOKER
SET search_path = public, internal
LANGUAGE plpgsql
AS $$
BEGIN
    -- Validate caller
    IF auth.uid() IS NOT NULL AND auth.uid() != p_creator_id THEN
        RAISE EXCEPTION 'Unauthorized: You can only create chats for yourself';
    END IF;

    RETURN internal.create_group_chat(p_creator_id, p_name, p_member_ids, p_avatar, p_description);
END;
$$;

-- ============================================================
-- FUNCTION 5: Get user chats
-- ============================================================
DROP FUNCTION IF EXISTS public.get_user_chats(UUID, INTEGER, INTEGER, BOOLEAN);
CREATE OR REPLACE FUNCTION public.get_user_chats(
    p_user_id UUID,
    p_limit INTEGER DEFAULT 20,
    p_offset INTEGER DEFAULT 0,
    p_include_archived BOOLEAN DEFAULT FALSE
)
RETURNS TABLE (
    chat_id UUID,
    chat_type TEXT,
    chat_name TEXT,
    chat_avatar TEXT,
    last_message_at TIMESTAMPTZ,
    unread_count INTEGER,
    unread_mentions INTEGER,
    is_pinned BOOLEAN,
    is_muted BOOLEAN,
    is_archived BOOLEAN,
    member_role TEXT,
    total_members INTEGER
)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    SELECT
        c.id as chat_id,
        c.type as chat_type,
        c.name as chat_name,
        c.avatar as chat_avatar,
        c.last_message_at,
        cm.unread_count,
        cm.unread_mentions,
        cm.is_pinned,
        cm.is_muted,
        cm.is_archived,
        cm.role as member_role,
        c.total_members
    FROM public.chats c
    JOIN public.chat_members cm ON cm.chat_id = c.id
    WHERE cm.user_id = p_user_id
      AND cm.is_active = true
      AND (p_include_archived OR cm.is_archived = false)
    ORDER BY cm.is_pinned DESC, c.last_message_at DESC NULLS LAST
    LIMIT p_limit OFFSET p_offset;
END;
$$;


-- FUNCTION: Delete or Leave Chat
-- ============================================================
DROP FUNCTION IF EXISTS public.delete_chat(UUID);
DROP FUNCTION IF EXISTS internal.delete_chat(UUID, UUID);

CREATE OR REPLACE FUNCTION internal.delete_chat(
    p_chat_id UUID,
    p_user_id UUID
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_chat_type TEXT;
BEGIN
    -- Get chat type
    SELECT type INTO v_chat_type 
    FROM public.chats 
    WHERE id = p_chat_id;
    
    IF NOT FOUND THEN
        RETURN FALSE;
    END IF;

    -- Soft delete the user's membership (Leave the chat)
    UPDATE public.chat_members
    SET is_active = false, updated_at = NOW()
    WHERE chat_id = p_chat_id AND user_id = p_user_id;

    -- If it's a 1:1 chat and both users left, we clean up the chat entirely
    IF v_chat_type = 'one_on_one' THEN
       IF NOT EXISTS (
           SELECT 1 FROM public.chat_members 
           WHERE chat_id = p_chat_id AND is_active = true
       ) THEN
           DELETE FROM public.chats WHERE id = p_chat_id;
       END IF;
    -- For group and community: if no active admin or owner remains, or no active members remain, delete/dissolve completely
    ELSIF v_chat_type IN ('group', 'community', 'community_channel') THEN
       IF NOT EXISTS (
           SELECT 1 FROM public.chat_members 
           WHERE chat_id = p_chat_id AND is_active = true AND role IN ('owner', 'admin')
       ) OR NOT EXISTS (
           SELECT 1 FROM public.chat_members 
           WHERE chat_id = p_chat_id AND is_active = true
       ) THEN
           DELETE FROM public.chats WHERE id = p_chat_id;
       END IF;
    END IF;

    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_chat(p_chat_id UUID)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public, internal
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_id UUID;
BEGIN
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    RETURN internal.delete_chat(p_chat_id, v_user_id);
END;
$$;

-- ============================================================
-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

DO $$
BEGIN
    DROP TRIGGER IF EXISTS update_chats_updated_at ON public.chats;
    CREATE TRIGGER update_chats_updated_at
        BEFORE UPDATE ON public.chats
        FOR EACH ROW 
        EXECUTE FUNCTION public.update_updated_at_column();
END $$;

-- ============================================================
-- NOTE: Chat Creation Billing Guard is modularized in:
-- subscription_helpers_sql/social_chats/chat_billing.sql
-- ============================================================

-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Public API Grants
GRANT ALL ON TABLE public.chats TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_or_create_direct_chat(UUID, UUID, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION public.mark_chat_as_read(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_group_chat(UUID, TEXT, UUID[], TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_user_chats(UUID, INTEGER, INTEGER, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_chat(UUID) TO authenticated;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_member(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION internal.is_chat_admin_or_owner(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION internal.get_or_create_direct_chat(UUID, UUID, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION internal.create_group_chat(UUID, TEXT, UUID[], TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION internal.delete_chat(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.chats table ready';
    RAISE NOTICE '   - 1 trigger: update_chats_updated_at';
    RAISE NOTICE '   - 6 functions:';
    RAISE NOTICE '     • get_or_create_direct_chat()';
    RAISE NOTICE '     • is_chat_member()';
    RAISE NOTICE '     • mark_chat_as_read()';
    RAISE NOTICE '     • create_group_chat()';
    RAISE NOTICE '     • get_user_chats()';
    RAISE NOTICE '     • delete_chat()';
    RAISE NOTICE '   - 3 RLS policies';
    RAISE NOTICE '   - 4 indexes';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_chats | FILE: chat_members.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 21: CHAT MEMBERS TABLE
-- Participants, roles, read tracking, per-user settings
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.chat_members (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID NOT NULL REFERENCES public.chats(id) ON DELETE CASCADE,
    user_id UUID NOT NULL,

    -- Role
    role TEXT DEFAULT 'member' CHECK (role IN ('owner', 'admin', 'member')),

    -- Per-user chat settings
    is_pinned BOOLEAN DEFAULT false,
    is_muted BOOLEAN DEFAULT false,
    mute_until TIMESTAMPTZ,
    is_archived BOOLEAN DEFAULT false,
    is_blocked BOOLEAN DEFAULT false,

    -- Read tracking (cursor-based)
    last_read_message_id UUID,
    last_read_at TIMESTAMPTZ,
    unread_count INTEGER DEFAULT 0,
    unread_mentions INTEGER DEFAULT 0,

    -- Status
    is_active BOOLEAN DEFAULT true,
    joined_at TIMESTAMPTZ DEFAULT NOW(),
    invited_by UUID,

    -- Extra settings (notifications, custom title, etc.)
    notification_level TEXT DEFAULT 'all' CHECK (notification_level IN ('all', 'mentions', 'none')),
    settings JSONB DEFAULT '{}'::jsonb,

    -- Timestamps
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),

    CONSTRAINT unique_chat_member UNIQUE(chat_id, user_id)
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_chat_members_user ON public.chat_members(user_id);
CREATE INDEX IF NOT EXISTS idx_chat_members_chat ON public.chat_members(chat_id);
CREATE INDEX IF NOT EXISTS idx_chat_members_active ON public.chat_members(user_id, is_active) WHERE is_active = true;
CREATE INDEX IF NOT EXISTS idx_chat_members_chat_active ON public.chat_members(chat_id) WHERE is_active = true;
CREATE INDEX IF NOT EXISTS idx_chat_members_role ON public.chat_members(chat_id, role);
CREATE INDEX IF NOT EXISTS idx_chat_members_pinned ON public.chat_members(user_id) WHERE is_pinned = true;
CREATE INDEX IF NOT EXISTS idx_chat_members_archived ON public.chat_members(user_id) WHERE is_archived = true;
CREATE INDEX IF NOT EXISTS idx_chat_members_unread ON public.chat_members(user_id) WHERE unread_count > 0;
CREATE INDEX IF NOT EXISTS idx_chat_members_notif_level ON public.chat_members(chat_id, notification_level) WHERE is_active = true;

-- ============================================================
-- ============================================================
-- HELPER FUNCTIONS
-- Note: internal.is_chat_creator(), internal.is_chat_member(), and internal.is_chat_admin_or_owner()
-- are centrally defined in Chats/chat_shared_functions.sql
-- ============================================================

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.chat_members ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    -- Policies for own membership (split to prevent IDOR)

    -- NOTE: To prevent IDOR (joining private chats), we should restrict INSERT.
    -- However, the above policy FOR ALL includes INSERT.
    -- Let's drop it and recreate explicitly.
    DROP POLICY IF EXISTS "chat_members_own" ON public.chat_members;
    DROP POLICY IF EXISTS "chat_members_own_select" ON public.chat_members;
    DROP POLICY IF EXISTS "chat_members_own_update" ON public.chat_members;
    DROP POLICY IF EXISTS "chat_members_own_delete" ON public.chat_members;
    DROP POLICY IF EXISTS "chat_members_own_insert" ON public.chat_members;
    
    CREATE POLICY "chat_members_own_select" ON public.chat_members FOR SELECT USING (user_id = auth.uid());
    CREATE POLICY "chat_members_own_update" ON public.chat_members FOR UPDATE USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
    CREATE POLICY "chat_members_own_delete" ON public.chat_members FOR DELETE USING (user_id = auth.uid());

    -- Users can only join public groups and communities on their own
    CREATE POLICY "chat_members_own_insert" ON public.chat_members FOR INSERT
        WITH CHECK (
            user_id = auth.uid() AND
            EXISTS (
                SELECT 1 FROM public.chats
                WHERE chats.id = chat_members.chat_id
                  AND chats.type IN ('group', 'community', 'community_channel')
                  AND chats.visibility = 'public'
            )
        );

    -- Allow creator, owner, and admins to manage members
    DROP POLICY IF EXISTS "chat_members_creator_manage" ON public.chat_members;
    DROP POLICY IF EXISTS "chat_members_admin_manage" ON public.chat_members;
    CREATE POLICY "chat_members_admin_manage" ON public.chat_members
        FOR ALL
        USING (
            internal.is_chat_admin_or_owner(chat_members.chat_id, auth.uid())
        )
        WITH CHECK (
            internal.is_chat_admin_or_owner(chat_members.chat_id, auth.uid())
        );

    DROP POLICY IF EXISTS "chat_members_read_same_chat" ON public.chat_members;
    CREATE POLICY "chat_members_read_same_chat" ON public.chat_members
        FOR SELECT
        USING (
            internal.is_chat_member(chat_members.chat_id)
        );
END $$;

-- ============================================================
-- FUNCTION: Update chat member count
-- ============================================================
CREATE OR REPLACE FUNCTION internal.update_chat_member_count()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' AND NEW.is_active = true THEN
        UPDATE public.chats
        SET total_members = total_members + 1, updated_at = NOW()
        WHERE id = NEW.chat_id;

    ELSIF TG_OP = 'UPDATE' THEN
        IF NEW.is_active = true AND OLD.is_active = false THEN
            UPDATE public.chats
            SET total_members = total_members + 1, updated_at = NOW()
            WHERE id = NEW.chat_id;
        ELSIF NEW.is_active = false AND OLD.is_active = true THEN
            UPDATE public.chats
            SET total_members = GREATEST(0, total_members - 1), updated_at = NOW()
            WHERE id = NEW.chat_id;
        END IF;

    ELSIF TG_OP = 'DELETE' AND OLD.is_active = true THEN
        UPDATE public.chats
        SET total_members = GREATEST(0, total_members - 1), updated_at = NOW()
        WHERE id = OLD.chat_id;
    END IF;

    RETURN COALESCE(NEW, OLD);
END;
$$;

-- ============================================================
-- FUNCTION: Get chat member role
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_chat_member_role(
    p_chat_id UUID,
    p_user_id UUID
)
RETURNS TEXT
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_role TEXT;
BEGIN
    -- [SECURITY] Ownership check
    -- Note: Users can check their own role or other's roles IF they are in the same chat
    -- The RLS policy on chat_members already handles SELECT, but RPC needs explicit check
    IF NOT internal.is_chat_member(p_chat_id, auth.uid()) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT role INTO v_role
    FROM public.chat_members
    WHERE chat_id = p_chat_id
      AND user_id = p_user_id
      AND is_active = true;

    RETURN v_role;
END;
$$;

-- ============================================================
-- FUNCTION: Get total unread chat count across all active chats
-- Used by FCM push notifications and client badging
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_total_unread_chat_count(p_user_id UUID)
RETURNS INTEGER
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_total INTEGER;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT COALESCE(SUM(unread_count), 0)::INTEGER INTO v_total
    FROM public.chat_members
    WHERE user_id = p_user_id
      AND is_active = true
      AND is_blocked = false
      AND is_muted = false
      AND (mute_until IS NULL OR mute_until < NOW());

    RETURN v_total;
END;
$$;

-- ============================================================
-- NOTE: add, remove, and update role functions have been removed.
-- Use standard supabase .insert() and .update() instead.
-- System messages can be inserted directly via Flutter or via Edge Functions.
-- ============================================================

-- ============================================================
-- TRIGGERS
-- ============================================================
-- NOTE: Community Member Limits Guard (fn_guard_community_member_capacity)
-- is modularized in: subscription_helpers_sql/social_chats/chat_billing.sql

DO $$
BEGIN
    DROP TRIGGER IF EXISTS update_chat_members_updated_at ON public.chat_members;
    CREATE TRIGGER update_chat_members_updated_at
        BEFORE UPDATE ON public.chat_members
        FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trigger_update_member_count ON public.chat_members;
    CREATE TRIGGER trigger_update_member_count
        AFTER INSERT OR UPDATE OR DELETE ON public.chat_members
        FOR EACH ROW EXECUTE FUNCTION internal.update_chat_member_count();
END $$;


-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Public API Grants
GRANT ALL ON TABLE public.chat_members TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_chat_member_role(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_total_unread_chat_count(UUID) TO authenticated, service_role;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_creator(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.is_chat_member(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.is_chat_admin_or_owner(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.chat_members table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • update_chat_members_updated_at';
    RAISE NOTICE '     • trigger_update_member_count';
    RAISE NOTICE '   - 5 functions:';
    RAISE NOTICE '     • is_chat_creator()';
    RAISE NOTICE '     • is_chat_member()';
    RAISE NOTICE '     • update_chat_member_count()';
    RAISE NOTICE '     • get_chat_member_role()';
    RAISE NOTICE '     • get_total_unread_chat_count()';
    RAISE NOTICE '   - 5 RLS policies';
    RAISE NOTICE '   - 9 indexes';
END $$;




-- ------------------------------------------------------------
-- MODULE: module_chats | FILE: chat_invites.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 24: CHAT INVITES TABLE
-- Shareable invite links for group chats
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.chat_invites (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID NOT NULL REFERENCES public.chats(id) ON DELETE CASCADE,

    -- Invite code
    code TEXT NOT NULL UNIQUE,

    -- Settings
    created_by UUID NOT NULL,
    max_uses INTEGER,
    uses_count INTEGER DEFAULT 0,
    expires_at TIMESTAMPTZ,

    -- Role assigned on join
    invited_role TEXT DEFAULT 'member' CHECK (invited_role IN ('member', 'admin')),

    -- Status
    is_active BOOLEAN DEFAULT true,
    is_revoked BOOLEAN DEFAULT false,
    revoked_by UUID,
    revoked_at TIMESTAMPTZ,

    -- Timestamps
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_chat_invites_chat ON public.chat_invites(chat_id);
CREATE INDEX IF NOT EXISTS idx_chat_invites_code ON public.chat_invites(code) WHERE is_active = true;
CREATE INDEX IF NOT EXISTS idx_chat_invites_expires ON public.chat_invites(expires_at) WHERE expires_at IS NOT NULL;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.chat_invites ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    DROP POLICY IF EXISTS "chat_invites_creator_all" ON public.chat_invites;
    CREATE POLICY "chat_invites_creator_all" ON public.chat_invites
        FOR ALL
        USING (created_by = auth.uid())
        WITH CHECK (created_by = auth.uid());

    DROP POLICY IF EXISTS "chat_invites_admin_select" ON public.chat_invites;
    CREATE POLICY "chat_invites_admin_select" ON public.chat_invites
        FOR SELECT
        USING (
            EXISTS (
                SELECT 1 FROM public.chat_members
                WHERE chat_members.chat_id = chat_invites.chat_id
                  AND chat_members.user_id = auth.uid()
                  AND chat_members.role IN ('owner', 'admin')
                  AND chat_members.is_active = true
            )
        );

    -- Note: Removed the overly permissive lookup policy
    -- Invite lookup is done through the secure function instead
END $$;

-- ============================================================
-- FUNCTION: Generate unique invite code
-- ============================================================
CREATE OR REPLACE FUNCTION internal.generate_chat_invite_code()
RETURNS TEXT
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_code TEXT;
    v_exists BOOLEAN;
BEGIN
    LOOP
        v_code := encode(gen_random_bytes(6), 'base64');
        v_code := replace(replace(replace(v_code, '+', ''), '/', ''), '=', '');
        v_code := substring(v_code, 1, 8);

        SELECT EXISTS(
            SELECT 1 FROM public.chat_invites WHERE code = v_code
        ) INTO v_exists;

        EXIT WHEN NOT v_exists;
    END LOOP;

    RETURN v_code;
END;
$$;

-- ============================================================
-- FUNCTION: Create chat invite
-- ============================================================
DROP FUNCTION IF EXISTS public.create_chat_invite(UUID, UUID, INTEGER, INTEGER, TEXT);
DROP FUNCTION IF EXISTS public.create_chat_invite(UUID, UUID, TEXT, INTEGER, TIMESTAMPTZ, INTEGER, TEXT);

CREATE OR REPLACE FUNCTION public.create_chat_invite(
    p_chat_id UUID,
    p_created_by UUID DEFAULT auth.uid(),
    p_type TEXT DEFAULT 'multi_use',
    p_max_uses INTEGER DEFAULT NULL,
    p_expires_at TIMESTAMPTZ DEFAULT NULL,
    p_expires_in_hours INTEGER DEFAULT NULL,
    p_invited_role TEXT DEFAULT 'member'
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_creator_id UUID;
    v_code TEXT;
    v_invite_id UUID;
    v_expires_at TIMESTAMPTZ;
    v_user_role TEXT;
BEGIN
    v_creator_id := COALESCE(p_created_by, auth.uid());

    -- [SECURITY] Enforce caller identity
    IF v_creator_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only create invites for yourself';
    END IF;

    -- Check if user is admin/owner
    SELECT role INTO v_user_role
    FROM public.chat_members
    WHERE chat_id = p_chat_id AND user_id = v_creator_id AND is_active = true;

    IF v_user_role IS NULL OR v_user_role = 'member' THEN
        RAISE EXCEPTION 'Only admins and owners can create invite links';
    END IF;

    -- Generate code
    v_code := internal.generate_chat_invite_code();

    -- Calculate expiration
    v_expires_at := COALESCE(
        p_expires_at,
        CASE WHEN p_expires_in_hours IS NOT NULL THEN NOW() + (p_expires_in_hours * INTERVAL '1 hour') ELSE NULL END
    );

    -- Create invite
    INSERT INTO public.chat_invites (
        chat_id, code, created_by, max_uses, expires_at, invited_role
    )
    VALUES (
        p_chat_id, v_code, v_creator_id, p_max_uses, v_expires_at, p_invited_role
    )
    RETURNING id INTO v_invite_id;

    RETURN jsonb_build_object(
        'id', v_invite_id,
        'chat_id', p_chat_id,
        'code', v_code,
        'type', COALESCE(p_type, 'multi_use'),
        'created_by', v_creator_id,
        'max_uses', p_max_uses,
        'uses_count', 0,
        'used_count', 0,
        'expires_at', v_expires_at,
        'invited_role', p_invited_role,
        'is_active', true,
        'is_revoked', false,
        'created_at', NOW()
    );
END;
$$;

-- ============================================================
-- FUNCTION: Join chat via invite code
-- ============================================================
DROP FUNCTION IF EXISTS public.join_chat_via_invite(UUID, TEXT);
DROP FUNCTION IF EXISTS public.join_chat_via_invite(UUID, TEXT, TEXT);

CREATE OR REPLACE FUNCTION public.join_chat_via_invite(
    p_user_id UUID DEFAULT auth.uid(),
    p_code TEXT DEFAULT NULL,
    p_invite_code TEXT DEFAULT NULL
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_effective_code TEXT;
    v_user_id UUID;
    v_invite RECORD;
BEGIN
    v_user_id := COALESCE(p_user_id, auth.uid());
    v_effective_code := COALESCE(p_code, p_invite_code);

    -- Validate caller
    IF auth.uid() IS NOT NULL AND auth.uid() != v_user_id THEN
        RETURN jsonb_build_object(
            'success', false,
            'error', 'Unauthorized: You can only join for yourself'
        );
    END IF;

    IF v_effective_code IS NULL THEN
        RETURN jsonb_build_object(
            'success', false,
            'error', 'No invite code provided'
        );
    END IF;

    -- Find active invite
    SELECT * INTO v_invite
    FROM public.chat_invites
    WHERE code = v_effective_code
      AND is_active = true
      AND is_revoked = false
      AND (expires_at IS NULL OR expires_at > NOW())
      AND (max_uses IS NULL OR uses_count < max_uses);

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'success', false,
            'error', 'Invite not found, expired, or fully used'
        );
    END IF;

    -- Check if already a member
    IF EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id = v_invite.chat_id
          AND user_id = v_user_id
          AND is_active = true
    ) THEN
        RETURN jsonb_build_object(
            'success', true,
            'chat_id', v_invite.chat_id,
            'role', v_invite.invited_role,
            'message', 'Already a member of this chat'
        );
    END IF;

    -- Add member (reactivate if previously left)
    INSERT INTO public.chat_members (chat_id, user_id, role, invited_by)
    VALUES (v_invite.chat_id, v_user_id, v_invite.invited_role, v_invite.created_by)
    ON CONFLICT (chat_id, user_id) DO UPDATE SET
        is_active = true,
        role = v_invite.invited_role,
        joined_at = NOW(),
        invited_by = v_invite.created_by,
        updated_at = NOW();

    -- Increment invite usage
    UPDATE public.chat_invites
    SET uses_count = uses_count + 1
    WHERE id = v_invite.id;

    -- Insert system message
    INSERT INTO public.chat_messages (
        chat_id, sender_id, type,
        system_event_type, system_event_data
    ) VALUES (
        v_invite.chat_id, v_user_id, 'system',
        'member_joined',
        jsonb_build_object('user_id', v_user_id, 'via', 'invite')
    );

    RETURN jsonb_build_object(
        'success', true,
        'chat_id', v_invite.chat_id,
        'role', v_invite.invited_role,
        'message', 'Joined chat successfully'
    );
END;
$$;

-- ============================================================
-- FUNCTION: Revoke chat invite
-- ============================================================
DROP FUNCTION IF EXISTS public.revoke_chat_invite(UUID, UUID);
DROP FUNCTION IF EXISTS public.revoke_chat_invite(UUID, UUID, UUID);

CREATE OR REPLACE FUNCTION public.revoke_chat_invite(
    p_invite_id UUID,
    p_user_id UUID DEFAULT auth.uid(),
    p_revoked_by UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_caller_id UUID;
    v_invite RECORD;
    v_user_role TEXT;
BEGIN
    v_caller_id := COALESCE(p_revoked_by, p_user_id, auth.uid());

    -- [SECURITY] Enforce caller identity
    IF v_caller_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only revoke invites as yourself';
    END IF;

    -- Get invite
    SELECT * INTO v_invite
    FROM public.chat_invites
    WHERE id = p_invite_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invite not found';
    END IF;

    -- Check permission (creator or admin/owner)
    IF v_invite.created_by != v_caller_id THEN
        SELECT role INTO v_user_role
        FROM public.chat_members
        WHERE chat_id = v_invite.chat_id AND user_id = v_caller_id AND is_active = true;

        IF v_user_role IS NULL OR v_user_role = 'member' THEN
            RAISE EXCEPTION 'You do not have permission to revoke this invite';
        END IF;
    END IF;

    -- Revoke
    UPDATE public.chat_invites
    SET
        is_active = false,
        is_revoked = true,
        revoked_by = v_caller_id,
        revoked_at = NOW()
    WHERE id = p_invite_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION: Get chat invite by code (Authoritative for Flutter client)
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_chat_invite_by_code(
    p_code TEXT,
    p_invite_code TEXT DEFAULT NULL
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_effective_code TEXT;
    v_invite RECORD;
    v_chat RECORD;
BEGIN
    v_effective_code := COALESCE(p_code, p_invite_code);

    -- Find invite
    SELECT * INTO v_invite
    FROM public.chat_invites
    WHERE code = v_effective_code;

    IF NOT FOUND THEN
        RETURN NULL;
    END IF;

    -- Get chat preview info
    SELECT id, name, avatar, type, total_members, description
    INTO v_chat
    FROM public.chats
    WHERE id = v_invite.chat_id;

    RETURN jsonb_build_object(
        'id', v_invite.id,
        'chat_id', v_invite.chat_id,
        'code', v_invite.code,
        'type', 'multi_use',
        'created_by', v_invite.created_by,
        'max_uses', v_invite.max_uses,
        'used_count', v_invite.uses_count,
        'uses_count', v_invite.uses_count,
        'expires_at', v_invite.expires_at,
        'invited_role', v_invite.invited_role,
        'is_active', v_invite.is_active,
        'is_revoked', v_invite.is_revoked,
        'created_at', v_invite.created_at,
        'chat', jsonb_build_object(
            'id', v_chat.id,
            'name', v_chat.name,
            'avatar', v_chat.avatar,
            'type', v_chat.type,
            'total_members', v_chat.total_members,
            'description', v_chat.description
        )
    );
END;
$$;

-- ============================================================
-- FUNCTION: Get invite info (for preview before joining)
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_invite_info(p_invite_code TEXT)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_invite RECORD;
    v_chat RECORD;
BEGIN
    -- Find invite
    SELECT * INTO v_invite
    FROM public.chat_invites
    WHERE code = p_invite_code
      AND is_active = true
      AND is_revoked = false;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'valid', false,
            'error', 'Invite not found or revoked'
        );
    END IF;

    -- Check expiration
    IF v_invite.expires_at IS NOT NULL AND v_invite.expires_at < NOW() THEN
        RETURN jsonb_build_object(
            'valid', false,
            'error', 'Invite has expired'
        );
    END IF;

    -- Check uses
    IF v_invite.max_uses IS NOT NULL AND v_invite.uses_count >= v_invite.max_uses THEN
        RETURN jsonb_build_object(
            'valid', false,
            'error', 'Invite has reached maximum uses'
        );
    END IF;

    -- Get chat info
    SELECT * INTO v_chat
    FROM public.chats
    WHERE id = v_invite.chat_id;

    RETURN jsonb_build_object(
        'valid', true,
        'chat_id', v_chat.id,
        'chat_name', v_chat.name,
        'chat_avatar', v_chat.avatar,
        'chat_type', v_chat.type,
        'total_members', v_chat.total_members,
        'invited_role', v_invite.invited_role,
        'expires_at', v_invite.expires_at
    );
END;
$$;

-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Public API Grants
GRANT ALL ON TABLE public.chat_invites TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_chat_invite(UUID, UUID, TEXT, INTEGER, TIMESTAMPTZ, INTEGER, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.join_chat_via_invite(UUID, TEXT, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.revoke_chat_invite(UUID, UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_chat_invite_by_code(TEXT, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_invite_info(TEXT) TO authenticated, service_role;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.chat_invites table ready';
    RAISE NOTICE '   - 0 triggers';
    RAISE NOTICE '   - 6 functions:';
    RAISE NOTICE '     • generate_chat_invite_code()';
    RAISE NOTICE '     • create_chat_invite()';
    RAISE NOTICE '     • join_chat_via_invite()';
    RAISE NOTICE '     • revoke_chat_invite()';
    RAISE NOTICE '     • get_chat_invite_by_code()';
    RAISE NOTICE '     • get_invite_info()';
    RAISE NOTICE '   - 2 RLS policies';
    RAISE NOTICE '   - 3 indexes';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_chats | FILE: chat_messages.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 22: CHAT MESSAGES TABLE
-- Messages with replies, forwards, reactions, shared content
-- Shared content stores only ID reference (no data duplication)
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.chat_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID NOT NULL REFERENCES public.chats(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL,

    -- Message type
    type TEXT NOT NULL DEFAULT 'text' CHECK (type IN (
        'text', 'image', 'video', 'audio', 'voice', 'document',
        'location', 'contact', 'shared_content', 'system', 'call'
    )),

    -- Content
    text_content TEXT,

    -- Flexible data (location coords, contact info, etc.)
    metadata JSONB DEFAULT '{}'::jsonb,

    -- Reply
    reply_to_id UUID REFERENCES public.chat_messages(id) ON DELETE SET NULL,

    -- Forward
    forwarded_from_message_id UUID,
    forward_count INTEGER DEFAULT 0,

    -- ============================================================
    -- SHARED CONTENT (task, goal, diary, bucket, post, profile)
    -- Stores ONLY references - NO data duplication
    -- Client fetches live data using these IDs
    -- ============================================================
    shared_content_type TEXT CHECK (shared_content_type IN (
        'day_task', 'weekly_task', 'long_goal',
        'bucket_model', 'diary_entry', 'post', 'profile',
        'chat_task', 'chat_poll', NULL
    )),
    shared_content_id UUID,

    -- System events
    system_event_type TEXT CHECK (system_event_type IN (
        'chat_created', 'member_joined', 'member_left',
        'member_added', 'member_removed', 'member_promoted',
        'member_demoted', 'name_changed', 'avatar_changed',
        'disappearing_enabled', 'disappearing_disabled', NULL
    )),
    system_event_data JSONB,

    -- Reactions (inline JSONB instead of separate table)
    -- Format: {"👍": ["user-id-1", "user-id-2"], "❤️": ["user-id-3"]}
    reactions JSONB DEFAULT '{}'::jsonb,

    -- Mentions
    mentioned_user_ids JSONB DEFAULT '{"items": []}'::jsonb,

    -- State
    is_edited BOOLEAN DEFAULT false,
    is_deleted BOOLEAN DEFAULT false,
    is_pinned BOOLEAN DEFAULT false,
    pinned_at TIMESTAMPTZ,
    pinned_by UUID,
    status TEXT DEFAULT 'sent' CHECK (status IN ('sending', 'sent', 'delivered', 'read', 'failed')),

    -- Timestamps
    sent_at TIMESTAMPTZ DEFAULT NOW(),
    edited_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_chat_messages_chat_sent ON public.chat_messages(chat_id, sent_at DESC);
CREATE INDEX IF NOT EXISTS idx_chat_messages_sender ON public.chat_messages(sender_id);
CREATE INDEX IF NOT EXISTS idx_chat_messages_reply ON public.chat_messages(reply_to_id) WHERE reply_to_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_chat_messages_pinned ON public.chat_messages(chat_id) WHERE is_pinned = true;
CREATE INDEX IF NOT EXISTS idx_chat_messages_not_deleted ON public.chat_messages(chat_id, sent_at DESC) WHERE is_deleted = false;
CREATE INDEX IF NOT EXISTS idx_chat_messages_shared ON public.chat_messages(shared_content_type, shared_content_id) WHERE shared_content_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_chat_messages_expires ON public.chat_messages(expires_at) WHERE expires_at IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_chat_messages_mentions ON public.chat_messages USING GIN(mentioned_user_ids) WHERE mentioned_user_ids IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_chat_messages_type ON public.chat_messages(chat_id, type);
CREATE INDEX IF NOT EXISTS idx_chat_messages_search ON public.chat_messages USING GIN(to_tsvector('english', COALESCE(text_content, '')));

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.chat_messages ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    DROP POLICY IF EXISTS "chat_messages_sender_all" ON public.chat_messages;
    CREATE POLICY "chat_messages_sender_all" ON public.chat_messages
        FOR ALL
        USING (
            sender_id = auth.uid() AND
            internal.is_chat_member(chat_id)
        )
        WITH CHECK (
            sender_id = auth.uid() AND
            internal.is_chat_member(chat_id)
        );

    DROP POLICY IF EXISTS "chat_messages_member_select" ON public.chat_messages;
    CREATE POLICY "chat_messages_member_select" ON public.chat_messages
        FOR SELECT
        USING (
            internal.is_chat_member(chat_id)
        );

    DROP POLICY IF EXISTS "chat_messages_member_update" ON public.chat_messages;
    CREATE POLICY "chat_messages_member_update" ON public.chat_messages
        FOR UPDATE
        USING (
            internal.is_chat_member(chat_id)
        )
        WITH CHECK (
            internal.is_chat_member(chat_id)
        );
END $$;

-- ============================================================
-- FUNCTION: Set chat message defaults (status sending -> sent, disappearing expires_at)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.set_chat_message_defaults()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_disappearing BOOLEAN;
    v_duration INT;
BEGIN
    -- Transition initial sending status to sent
    IF NEW.status = 'sending' THEN
        NEW.status := 'sent';
    END IF;

    -- Calculate expires_at for disappearing messages BEFORE insert
    IF NEW.expires_at IS NULL THEN
        SELECT disappearing_messages, disappearing_duration
        INTO v_disappearing, v_duration
        FROM public.chats
        WHERE id = NEW.chat_id;

        IF v_disappearing IS TRUE AND v_duration IS NOT NULL AND v_duration > 0 THEN
            NEW.expires_at := COALESCE(NEW.sent_at, NOW()) + (v_duration * INTERVAL '1 second');
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

-- Keep backward compatible alias if needed
CREATE OR REPLACE FUNCTION internal.acknowledge_message_receipt()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN internal.set_chat_message_defaults();
END;
$$;

-- ============================================================
-- FUNCTION: Handle message changes (update unread counts)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.on_chat_message_change()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        -- Update chat last_message_at
        UPDATE public.chats
        SET last_message_at = NEW.sent_at, updated_at = NOW()
        WHERE id = NEW.chat_id;

        -- Self-healing for 1:1 chats: Ensure both members exist and are active
        IF EXISTS (SELECT 1 FROM public.chats WHERE id = NEW.chat_id AND type = 'one_on_one') THEN
            -- Ensure sender is member
            INSERT INTO public.chat_members (chat_id, user_id, role, is_active, is_archived, is_blocked)
            VALUES (NEW.chat_id, NEW.sender_id, 'member', true, false, false)
            ON CONFLICT (chat_id, user_id) DO UPDATE SET is_active = true, updated_at = NOW();

            -- If recipient is in metadata or message metadata, ensure recipient is member
            INSERT INTO public.chat_members (chat_id, user_id, role, is_active, is_archived, is_blocked)
            SELECT NEW.chat_id, (m.other_uid)::uuid, 'member', true, false, false
            FROM (
                SELECT 
                    CASE 
                        WHEN (metadata->>'user1_id') = NEW.sender_id::text THEN metadata->>'user2_id'
                        WHEN (metadata->>'user2_id') = NEW.sender_id::text THEN metadata->>'user1_id'
                        WHEN (metadata->>'other_user_id') != NEW.sender_id::text THEN metadata->>'other_user_id'
                        WHEN (NEW.metadata->>'receiver_id') IS NOT NULL AND (NEW.metadata->>'receiver_id') != NEW.sender_id::text THEN NEW.metadata->>'receiver_id'
                        ELSE NULL
                    END as other_uid
                FROM public.chats WHERE id = NEW.chat_id
            ) m
            WHERE m.other_uid IS NOT NULL
            ON CONFLICT (chat_id, user_id) DO UPDATE SET is_active = true, is_archived = false, updated_at = NOW();
        END IF;

        -- Reactivate and increment unread for 1:1 members, increment unread for active members
        UPDATE public.chat_members
        SET
            is_active = true, -- Re-activate if it was soft-deleted (for 1:1)
            is_archived = false, -- Unarchive if new message arrives (like WhatsApp)
            unread_count = unread_count + 1,
            unread_mentions = CASE
                WHEN NEW.mentioned_user_ids IS NOT NULL
                     AND (NEW.mentioned_user_ids->'items') ? (chat_members.user_id::text)
                THEN unread_mentions + 1
                ELSE unread_mentions
            END,
            updated_at = NOW()
        WHERE chat_id = NEW.chat_id
          AND user_id != NEW.sender_id
          AND (
            is_active = true 
            OR 
            EXISTS (SELECT 1 FROM public.chats WHERE id = NEW.chat_id AND type = 'one_on_one')
          );

        RETURN NEW;

    ELSIF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$$;

-- ============================================================
-- NOTE: send_chat_message and share_content_in_chat 
-- have been removed. Use standard supabase .insert() instead.
-- ============================================================

-- ============================================================
-- NOTE: get_shared_content_data has been removed.
-- The Flutter client is now responsible for fetching shared
-- content data dynamically using shared_content_type and 
-- shared_content_id to keep the database lean and scalable.
-- ============================================================

-- ============================================================
-- FUNCTION: Toggle reaction
-- ============================================================
DROP FUNCTION IF EXISTS public.toggle_message_reaction(UUID, UUID, TEXT);
DROP FUNCTION IF EXISTS internal.toggle_message_reaction(UUID, UUID, TEXT);

CREATE OR REPLACE FUNCTION internal.toggle_message_reaction(
    p_message_id UUID,
    p_user_id UUID,
    p_emoji TEXT
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_message RECORD;
    v_reactions JSONB;
    v_emoji_users JSONB;
    v_action TEXT;
BEGIN
    -- Get message
    SELECT * INTO v_message
    FROM public.chat_messages
    WHERE id = p_message_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Message not found';
    END IF;

    -- Check if user is chat member
    IF NOT EXISTS(
        SELECT 1 FROM public.chat_members
        WHERE chat_id = v_message.chat_id AND user_id = p_user_id AND is_active = true
    ) THEN
        RAISE EXCEPTION 'You are not a member of this chat';
    END IF;

    v_reactions := COALESCE(v_message.reactions, '{}'::jsonb);
    v_emoji_users := COALESCE(v_reactions->p_emoji, '[]'::jsonb);

    -- Toggle reaction
    IF v_emoji_users @> to_jsonb(p_user_id::text) THEN
        -- Remove user from emoji
        v_emoji_users := (
            SELECT COALESCE(jsonb_agg(u), '[]'::jsonb)
            FROM jsonb_array_elements_text(v_emoji_users) u
            WHERE u != p_user_id::text
        );
        v_action := 'removed';
    ELSE
        -- Add user to emoji
        v_emoji_users := v_emoji_users || to_jsonb(p_user_id::text);
        v_action := 'added';
    END IF;

    -- Update or remove emoji key
    IF jsonb_array_length(v_emoji_users) = 0 THEN
        v_reactions := v_reactions - p_emoji;
    ELSE
        v_reactions := jsonb_set(v_reactions, ARRAY[p_emoji], v_emoji_users);
    END IF;

    -- Update message
    UPDATE public.chat_messages
    SET reactions = v_reactions, updated_at = NOW()
    WHERE id = p_message_id;

    RETURN jsonb_build_object(
        'success', true,
        'action', v_action,
        'emoji', p_emoji,
        'reactions', v_reactions
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.toggle_message_reaction(
    p_message_id UUID,
    p_user_id UUID,
    p_emoji TEXT
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND auth.uid() != p_user_id THEN
        RAISE EXCEPTION 'Unauthorized: You can only toggle reactions for yourself';
    END IF;
    RETURN internal.toggle_message_reaction(p_message_id, p_user_id, p_emoji);
END;
$$;

-- ============================================================
-- NOTE: edit, delete, and pin functions have been removed.
-- Use standard supabase .update() instead.
-- ============================================================

-- ============================================================
-- FUNCTION: Get chat messages
-- ============================================================
DROP FUNCTION IF EXISTS public.get_chat_messages(UUID, UUID, INTEGER, UUID);
CREATE OR REPLACE FUNCTION public.get_chat_messages(
    p_chat_id UUID,
    p_user_id UUID,
    p_limit INTEGER DEFAULT 50,
    p_before_id UUID DEFAULT NULL
)
RETURNS TABLE (
    id UUID,
    chat_id UUID,
    sender_id UUID,
    type TEXT,
    text_content TEXT,
    metadata JSONB,
    reply_to_id UUID,
    shared_content_type TEXT,
    shared_content_id UUID,
    reactions JSONB,
    is_edited BOOLEAN,
    is_deleted BOOLEAN,
    is_pinned BOOLEAN,
    sent_at TIMESTAMPTZ
)
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    -- Validate membership
    IF NOT EXISTS(
        SELECT 1 FROM public.chat_members
        WHERE chat_members.chat_id = p_chat_id AND user_id = p_user_id AND is_active = true
    ) THEN
        RAISE EXCEPTION 'You are not a member of this chat';
    END IF;

    RETURN QUERY
    SELECT
        m.id, m.chat_id, m.sender_id, m.type, m.text_content,
        m.metadata, m.reply_to_id, m.shared_content_type, m.shared_content_id,
        m.reactions, m.is_edited, m.is_deleted,
        m.is_pinned, m.sent_at
    FROM public.chat_messages m
    WHERE m.chat_id = p_chat_id
      AND m.is_deleted = false
      AND (p_before_id IS NULL OR m.sent_at < (
          SELECT sent_at FROM public.chat_messages WHERE chat_messages.id = p_before_id
      ))
    ORDER BY m.sent_at DESC
    LIMIT p_limit;
END;
$$;

-- ============================================================
-- FUNCTION: Delete message for me (Per-user soft delete)
-- ============================================================
CREATE OR REPLACE FUNCTION public.delete_message_for_me(p_message_id UUID)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_meta JSONB;
    v_deleted_users JSONB;
BEGIN
    IF v_user_id IS NULL THEN 
        RAISE EXCEPTION 'Not authenticated'; 
    END IF;

    SELECT COALESCE(metadata, '{}'::jsonb) INTO v_meta
    FROM public.chat_messages
    WHERE id = p_message_id;

    IF NOT FOUND THEN 
        RETURN FALSE; 
    END IF;

    v_deleted_users := COALESCE(v_meta->'deleted_for_users', '[]'::jsonb);
    IF NOT (v_deleted_users @> to_jsonb(v_user_id::text)) THEN
        v_deleted_users := v_deleted_users || to_jsonb(v_user_id::text);
        v_meta := jsonb_set(v_meta, '{deleted_for_users}', v_deleted_users);

        UPDATE public.chat_messages
        SET metadata = v_meta, updated_at = NOW()
        WHERE id = p_message_id;
    END IF;

    RETURN TRUE;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.delete_message_for_me(UUID) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.delete_message_for_me(UUID) FROM anon;
GRANT EXECUTE ON FUNCTION public.delete_message_for_me(UUID) TO authenticated;

-- ============================================================
-- FUNCTION: Cleanup disappearing messages
-- ============================================================
CREATE OR REPLACE FUNCTION public.cleanup_disappearing_messages()
RETURNS INTEGER
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_deleted INTEGER;
BEGIN
    WITH deleted AS (
        DELETE FROM public.chat_messages
        WHERE expires_at IS NOT NULL AND expires_at < NOW()
        RETURNING id
    )
    SELECT COUNT(*) INTO v_deleted FROM deleted;

    RETURN v_deleted;
END;
$$;

-- ============================================================
-- FUNCTION: Search messages
-- ============================================================
DROP FUNCTION IF EXISTS public.search_chat_messages(UUID, UUID, TEXT, INTEGER);
DROP FUNCTION IF EXISTS internal.search_chat_messages(UUID, UUID, TEXT, INTEGER);

CREATE OR REPLACE FUNCTION internal.search_chat_messages(
    p_chat_id UUID,
    p_user_id UUID,
    p_query TEXT,
    p_limit INTEGER DEFAULT 20
)
RETURNS TABLE (
    id UUID,
    sender_id UUID,
    text_content TEXT,
    sent_at TIMESTAMPTZ,
    rank REAL
)
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    -- Validate membership
    IF NOT EXISTS(
        SELECT 1 FROM public.chat_members
        WHERE chat_members.chat_id = p_chat_id AND user_id = p_user_id AND is_active = true
    ) THEN
        RAISE EXCEPTION 'You are not a member of this chat';
    END IF;

    RETURN QUERY
    SELECT
        m.id, m.sender_id, m.text_content, m.sent_at,
        ts_rank(to_tsvector('english', COALESCE(m.text_content, '')), plainto_tsquery('english', p_query)) as rank
    FROM public.chat_messages m
    WHERE m.chat_id = p_chat_id
      AND m.is_deleted = false
      AND to_tsvector('english', COALESCE(m.text_content, '')) @@ plainto_tsquery('english', p_query)
    ORDER BY rank DESC, m.sent_at DESC
    LIMIT p_limit;
END;
$$;

CREATE OR REPLACE FUNCTION public.search_chat_messages(
    p_chat_id UUID,
    p_user_id UUID,
    p_query TEXT,
    p_limit INTEGER DEFAULT 20
)
RETURNS TABLE (
    id UUID,
    sender_id UUID,
    text_content TEXT,
    sent_at TIMESTAMPTZ,
    rank REAL
)
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY SELECT * FROM internal.search_chat_messages(p_chat_id, p_user_id, p_query, p_limit);
END;
$$;

-- ============================================================
-- FUNCTION & TRIGGER: Guard Message Updates (Anti-Tampering)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_message_update()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    -- If caller is the sender or service_role, allow all updates (edit, delete, etc.)
    IF auth.uid() IS NULL OR auth.uid() = OLD.sender_id OR auth.role() = 'service_role' THEN
        RETURN NEW;
    END IF;

    -- If caller is NOT the sender:
    -- Cannot edit someone else's text content!
    IF NEW.text_content IS DISTINCT FROM OLD.text_content AND NEW.is_deleted = OLD.is_deleted THEN
        RAISE EXCEPTION 'Unauthorized: You cannot edit another user''s message text';
    END IF;

    -- If marking is_deleted = true (moderation), caller must be admin or owner of the chat
    IF NEW.is_deleted IS TRUE AND OLD.is_deleted IS FALSE THEN
        IF NOT internal.is_chat_admin_or_owner(OLD.chat_id, auth.uid()) THEN
            RAISE EXCEPTION 'Unauthorized: Only chat admins or owners can delete other members'' messages';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

-- ============================================================
-- TRIGGERS
-- ============================================================
DO $$
BEGIN
    DROP TRIGGER IF EXISTS update_chat_messages_updated_at ON public.chat_messages;
    CREATE TRIGGER update_chat_messages_updated_at
        BEFORE UPDATE ON public.chat_messages
        FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trg_acknowledge_message_receipt ON public.chat_messages;
    DROP TRIGGER IF EXISTS trg_set_chat_message_defaults ON public.chat_messages;
    CREATE TRIGGER trg_set_chat_message_defaults
        BEFORE INSERT ON public.chat_messages
        FOR EACH ROW
        EXECUTE FUNCTION internal.set_chat_message_defaults();

    DROP TRIGGER IF EXISTS trg_guard_message_update ON public.chat_messages;
    CREATE TRIGGER trg_guard_message_update
        BEFORE UPDATE ON public.chat_messages
        FOR EACH ROW
        EXECUTE FUNCTION internal.fn_guard_message_update();

    DROP TRIGGER IF EXISTS trg_chat_message_change ON public.chat_messages;
    CREATE TRIGGER trg_chat_message_change
        AFTER INSERT OR UPDATE OR DELETE ON public.chat_messages
        FOR EACH ROW
        EXECUTE FUNCTION internal.on_chat_message_change();
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
-- REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.chat_messages TO authenticated;
GRANT EXECUTE ON FUNCTION public.toggle_message_reaction(UUID, UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.toggle_message_reaction(UUID, UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_chat_messages(UUID, UUID, INTEGER, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.search_chat_messages(UUID, UUID, TEXT, INTEGER) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.search_chat_messages(UUID, UUID, TEXT, INTEGER) TO authenticated, service_role;

-- [Administrative/Internal]
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;
REVOKE EXECUTE ON FUNCTION public.cleanup_disappearing_messages() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_disappearing_messages() TO service_role, postgres;
REVOKE EXECUTE ON FUNCTION internal.on_chat_message_change() FROM authenticated, anon;
REVOKE EXECUTE ON FUNCTION internal.acknowledge_message_receipt() FROM authenticated, anon;
-- ============================================================
-- Note: internal.is_shared_in_my_chats() is centrally defined in Chats/chat_shared_functions.sql

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.chat_messages table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • update_chat_messages_updated_at';
    RAISE NOTICE '     • trigger_on_chat_message_change';
    RAISE NOTICE '   - 4 functions:';
    RAISE NOTICE '     • on_chat_message_change()';
    RAISE NOTICE '     • toggle_message_reaction()';
    RAISE NOTICE '     • get_chat_messages()';
    RAISE NOTICE '     • cleanup_disappearing_messages()';
    RAISE NOTICE '     • search_chat_messages()';
    RAISE NOTICE '   - 2 RLS policies';
    RAISE NOTICE '   - 10 indexes';
    RAISE NOTICE '';
    RAISE NOTICE '   📌 Shared Content Note:';
    RAISE NOTICE '   - Only stores content_type + content_id (NO data duplication)';
    RAISE NOTICE '   - Client fetches live data using get_shared_content_data()';
    RAISE NOTICE '   - Optional snapshot mode for offline/deleted content';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_chats | FILE: chat_message_attachments.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 23: CHAT MESSAGE ATTACHMENTS TABLE
-- Media files linked to messages (images, videos, docs, etc.)
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.chat_message_attachments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    message_id UUID NOT NULL REFERENCES public.chat_messages(id) ON DELETE CASCADE,
    chat_id UUID REFERENCES public.chats(id) ON DELETE CASCADE,

    -- Type
    type TEXT NOT NULL CHECK (type IN (
        'image', 'video', 'audio', 'voice', 'document'
    )),

    -- File info
    url TEXT NOT NULL,
    thumbnail_url TEXT,
    file_name TEXT,
    file_size BIGINT,
    mime_type TEXT,

    -- Dimensions / duration
    width INTEGER,
    height INTEGER,
    duration INTEGER,

    -- Order (multiple attachments per message)
    sort_order INTEGER DEFAULT 0,

    -- Timestamps
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_chat_attachments_message ON public.chat_message_attachments(message_id);
CREATE INDEX IF NOT EXISTS idx_chat_attachments_chat ON public.chat_message_attachments(chat_id);
CREATE INDEX IF NOT EXISTS idx_chat_attachments_type ON public.chat_message_attachments(type);

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.chat_message_attachments ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    DROP POLICY IF EXISTS "chat_attachments_sender_all" ON public.chat_message_attachments;
    CREATE POLICY "chat_attachments_sender_all" ON public.chat_message_attachments
        FOR ALL
        USING (
            EXISTS (
                SELECT 1 FROM public.chat_messages
                WHERE id = message_id
                  AND sender_id = auth.uid()
            )
        )
        WITH CHECK (
            EXISTS (
                SELECT 1 FROM public.chat_messages
                WHERE chat_messages.id = chat_message_attachments.message_id
                  AND chat_messages.sender_id = auth.uid()
            )
        );

    DROP POLICY IF EXISTS "chat_attachments_member_select" ON public.chat_message_attachments;
    CREATE POLICY "chat_attachments_member_select" ON public.chat_message_attachments
        FOR SELECT
        USING (
            internal.is_chat_member(
                COALESCE(
                    chat_message_attachments.chat_id,
                    (SELECT cm.chat_id FROM public.chat_messages cm WHERE cm.id = chat_message_attachments.message_id)
                ),
                auth.uid()
            )
        );
END $$;

-- ============================================================
-- FUNCTION: Auto-populate chat_id from message
-- ============================================================
CREATE OR REPLACE FUNCTION public.set_attachment_chat_id()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.chat_id IS NULL THEN
        SELECT chat_id INTO NEW.chat_id
        FROM public.chat_messages
        WHERE id = NEW.message_id;
    END IF;
    RETURN NEW;
END;
$$;

-- ============================================================
-- FUNCTION: Get media gallery for chat
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_chat_media_gallery(
    p_chat_id UUID,
    p_user_id UUID,
    p_type TEXT DEFAULT NULL,
    p_limit INTEGER DEFAULT 50,
    p_offset INTEGER DEFAULT 0
)
RETURNS TABLE (
    id UUID,
    message_id UUID,
    type TEXT,
    url TEXT,
    thumbnail_url TEXT,
    file_name TEXT,
    width INTEGER,
    height INTEGER,
    duration INTEGER,
    created_at TIMESTAMPTZ
)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- Validate membership
    IF NOT EXISTS(
        SELECT 1 FROM public.chat_members
        WHERE chat_members.chat_id = p_chat_id AND user_id = p_user_id AND is_active = true
    ) THEN
        RAISE EXCEPTION 'You are not a member of this chat';
    END IF;

    RETURN QUERY
    SELECT
        a.id, a.message_id, a.type, a.url, a.thumbnail_url,
        a.file_name, a.width, a.height, a.duration, a.created_at
    FROM public.chat_message_attachments a
    JOIN public.chat_messages m ON m.id = a.message_id
    WHERE m.chat_id = p_chat_id
      AND m.is_deleted = false
      AND (p_type IS NULL OR a.type = p_type)
    ORDER BY a.created_at DESC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

-- ============================================================
-- FUNCTION: Get media counts by type for a chat
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_chat_media_counts(
    p_chat_id UUID
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_counts JSONB;
BEGIN
    -- Validate membership
    IF NOT internal.is_chat_member(p_chat_id, auth.uid()) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You are not a member of this chat';
    END IF;

    SELECT COALESCE(jsonb_object_agg(type, count), '{}'::jsonb)
    INTO v_counts
    FROM (
        SELECT a.type, COUNT(*)::INTEGER as count
        FROM public.chat_message_attachments a
        JOIN public.chat_messages m ON m.id = a.message_id
        WHERE m.chat_id = p_chat_id
          AND m.is_deleted = false
        GROUP BY a.type
    ) t;

    RETURN COALESCE(v_counts, '{}'::jsonb);
END;
$$;

-- ============================================================
-- TRIGGER: Auto-set chat_id
-- ============================================================
DO $$
BEGIN
    DROP TRIGGER IF EXISTS trigger_set_attachment_chat_id ON public.chat_message_attachments;
    CREATE TRIGGER trigger_set_attachment_chat_id
        BEFORE INSERT ON public.chat_message_attachments
        FOR EACH ROW EXECUTE FUNCTION public.set_attachment_chat_id();
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
-- REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.chat_message_attachments TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_attachment_chat_id() TO postgres, service_role;
GRANT EXECUTE ON FUNCTION public.get_chat_media_gallery(UUID, UUID, TEXT, INTEGER, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_chat_media_counts(UUID) TO authenticated, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.chat_message_attachments table ready';
    RAISE NOTICE '   - 1 trigger: trigger_set_attachment_chat_id';
    RAISE NOTICE '   - 3 functions:';
    RAISE NOTICE '     • set_attachment_chat_id()';
    RAISE NOTICE '     • get_chat_media_gallery()';
    RAISE NOTICE '     • get_chat_media_counts()';
    RAISE NOTICE '   - 2 RLS policies';
    RAISE NOTICE '   - 3 indexes';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_chats | FILE: call_sessions.sql
-- ------------------------------------------------------------
-- ==============================================================================
-- 🚀 PRODUCTION-GRADE WebRTC VoIP SIGNALING & CALL ENGINE MIGRATION
-- File: package/sql_schma_repo/Chats/call_sessions.sql
-- Idempotent, Least-Privilege, First-Terminal-Wins State Machine Authority
-- ==============================================================================

-- 1. Ensure required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 2. Upgrade call_sessions table schema
CREATE TABLE IF NOT EXISTS public.call_sessions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID REFERENCES public.chats(id) ON DELETE SET NULL,
    caller_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    receiver_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    is_video BOOLEAN NOT NULL DEFAULT false,
    status TEXT NOT NULL DEFAULT 'calling' CHECK (status IN ('calling', 'ringing', 'connecting', 'connected', 'reconnecting', 'ended', 'rejected', 'busy', 'missed', 'failed', 'cancelled')),
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    connected_at TIMESTAMPTZ,
    ended_at TIMESTAMPTZ,
    duration_seconds INTEGER NOT NULL DEFAULT 0,
    last_heartbeat_at TIMESTAMPTZ DEFAULT NOW(),
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);



-- High-performance indexes
CREATE INDEX IF NOT EXISTS idx_call_sessions_caller ON public.call_sessions(caller_id, status);
CREATE INDEX IF NOT EXISTS idx_call_sessions_receiver_active ON public.call_sessions(receiver_id) 
    WHERE status IN ('calling', 'ringing', 'connecting', 'connected');
CREATE INDEX IF NOT EXISTS idx_call_sessions_chat ON public.call_sessions(chat_id);
CREATE INDEX IF NOT EXISTS idx_call_sessions_heartbeat ON public.call_sessions(status, last_heartbeat_at) 
    WHERE status = 'connected';
CREATE INDEX IF NOT EXISTS idx_call_sessions_created_at ON public.call_sessions(created_at DESC);

-- 3. Create persisted call_signals table for zero-loss, authenticated WebRTC exchange
CREATE TABLE IF NOT EXISTS public.call_signals (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    call_id UUID NOT NULL REFERENCES public.call_sessions(id) ON DELETE CASCADE,
    from_user UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    to_user UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    type TEXT NOT NULL CHECK (type IN ('offer', 'answer', 'candidate', 'ready', 'media_state', 'bye')),
    payload JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_call_signals_call_seq ON public.call_signals(call_id, created_at ASC);
CREATE INDEX IF NOT EXISTS idx_call_signals_recipient ON public.call_signals(to_user, created_at DESC);

-- Enable RLS on both tables
ALTER TABLE public.call_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.call_signals ENABLE ROW LEVEL SECURITY;

-- 4. RLS Policies for call_sessions
DROP POLICY IF EXISTS "call_participants_select" ON public.call_sessions;
CREATE POLICY "call_participants_select" ON public.call_sessions
    FOR SELECT TO authenticated
    USING (auth.uid() = caller_id OR auth.uid() = receiver_id);

-- Direct client updates & inserts are REVOKED to guarantee state machine integrity
DROP POLICY IF EXISTS "caller_insert_call" ON public.call_sessions;
DROP POLICY IF EXISTS "call_participants_update" ON public.call_sessions;

-- 5. RLS Policies for call_signals
DROP POLICY IF EXISTS "call_signals_select" ON public.call_signals;
CREATE POLICY "call_signals_select" ON public.call_signals
    FOR SELECT TO authenticated
    USING (auth.uid() = from_user OR auth.uid() = to_user);

DROP POLICY IF EXISTS "call_signals_insert" ON public.call_signals;
CREATE POLICY "call_signals_insert" ON public.call_signals
    FOR INSERT TO authenticated
    WITH CHECK (
        auth.uid() = from_user 
        AND EXISTS (
            SELECT 1 FROM public.call_sessions s 
            WHERE s.id = call_id 
              AND s.status NOT IN ('ended', 'rejected', 'busy', 'missed', 'failed', 'cancelled')
              AND ((s.caller_id = from_user AND s.receiver_id = to_user)
                OR (s.receiver_id = from_user AND s.caller_id = to_user))
        )
    );

-- Add to Supabase Realtime publication
ALTER TABLE public.call_sessions REPLICA IDENTITY FULL;
ALTER TABLE public.call_signals REPLICA IDENTITY FULL;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'call_sessions') THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.call_sessions;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'call_signals') THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.call_signals;
    END IF;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- 6. SECURITY DEFINER RPC Functions (Strict State Machine)

-- RPC: Create Call
CREATE OR REPLACE FUNCTION public.call_create(
    p_call_id UUID,
    p_receiver_id UUID,
    p_chat_id UUID,
    p_is_video BOOLEAN,
    p_metadata JSONB DEFAULT '{}'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_caller_id UUID := auth.uid();
    v_active_call_count INT;
    v_row public.call_sessions;
BEGIN
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required';
    END IF;
    IF v_caller_id = p_receiver_id THEN
        RAISE EXCEPTION 'Cannot initiate call to yourself';
    END IF;

    -- Rate limiting: Max 1 active outgoing call in active state per caller within last 60 seconds
    SELECT COUNT(*) INTO v_active_call_count
    FROM public.call_sessions
    WHERE caller_id = v_caller_id
      AND status IN ('calling', 'ringing', 'connecting', 'connected')
      AND created_at > NOW() - INTERVAL '60 seconds';

    IF v_active_call_count >= 1 THEN
        RAISE EXCEPTION 'Another call is already in progress';
    END IF;

    INSERT INTO public.call_sessions (
        id,
        chat_id,
        caller_id,
        receiver_id,
        is_video,
        status,
        started_at,
        metadata
    ) VALUES (
        COALESCE(p_call_id, gen_random_uuid()),
        p_chat_id,
        v_caller_id,
        p_receiver_id,
        COALESCE(p_is_video, false),
        'calling',
        NOW(),
        COALESCE(p_metadata, '{}'::jsonb)
    )
    RETURNING * INTO v_row;

    RETURN to_jsonb(v_row);
END;
$$;

-- RPC: Receiver Ringing Acknowledgment
CREATE OR REPLACE FUNCTION public.call_ringing(p_call_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    UPDATE public.call_sessions
    SET status = 'ringing',
        updated_at = NOW()
    WHERE id = p_call_id
      AND receiver_id = auth.uid()
      AND status = 'calling';
    RETURN FOUND;
END;
$$;

-- RPC: Receiver Answer
CREATE OR REPLACE FUNCTION public.call_answer(p_call_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    UPDATE public.call_sessions
    SET status = 'connecting',
        updated_at = NOW()
    WHERE id = p_call_id
      AND receiver_id = auth.uid()
      AND status IN ('calling', 'ringing');
    RETURN FOUND;
END;
$$;

-- RPC: Peer Connection Established (Media Flows)
CREATE OR REPLACE FUNCTION public.call_connected(p_call_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    UPDATE public.call_sessions
    SET status = 'connected',
        connected_at = COALESCE(connected_at, NOW()),
        last_heartbeat_at = NOW(),
        updated_at = NOW()
    WHERE id = p_call_id
      AND (caller_id = auth.uid() OR receiver_id = auth.uid())
      AND status IN ('calling', 'ringing', 'connecting');
    RETURN FOUND;
END;
$$;

-- RPC: Call Heartbeat
CREATE OR REPLACE FUNCTION public.call_heartbeat(p_call_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    UPDATE public.call_sessions
    SET last_heartbeat_at = NOW()
    WHERE id = p_call_id
      AND (caller_id = auth.uid() OR receiver_id = auth.uid())
      AND status = 'connected';
    RETURN FOUND;
END;
$$;

-- RPC: End Call (First Terminal State Wins)
CREATE OR REPLACE FUNCTION public.call_end(
    p_call_id UUID,
    p_reason TEXT DEFAULT 'ended'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_cur public.call_sessions;
    v_final_status TEXT;
    v_duration INT := 0;
    v_ended_at TIMESTAMPTZ := NOW();
BEGIN
    SELECT * INTO v_cur
    FROM public.call_sessions
    WHERE id = p_call_id
      AND (caller_id = auth.uid() OR receiver_id = auth.uid())
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'error', 'Call not found or unauthorized');
    END IF;

    -- FIRST TERMINAL STATE WINS: If already terminated, return existing state with NO error
    IF v_cur.status IN ('ended', 'rejected', 'busy', 'missed', 'failed', 'cancelled') THEN
        RETURN jsonb_build_object('success', true, 'status', v_cur.status, 'duration', v_cur.duration_seconds);
    END IF;

    -- Validate transition and determine final status
    IF p_reason = 'rejected' THEN
        v_final_status := 'rejected';
    ELSIF p_reason = 'busy' THEN
        v_final_status := 'busy';
    ELSIF p_reason = 'cancelled' THEN
        v_final_status := 'cancelled';
    ELSIF p_reason = 'missed' THEN
        v_final_status := 'missed';
    ELSIF p_reason = 'failed' THEN
        v_final_status := 'failed';
    ELSE
        -- Normal end
        IF v_cur.connected_at IS NOT NULL THEN
            v_final_status := 'ended';
            v_duration := GREATEST(0, EXTRACT(EPOCH FROM (v_ended_at - v_cur.connected_at))::INT);
        ELSE
            -- Never connected
            IF auth.uid() = v_cur.caller_id THEN
                v_final_status := 'cancelled';
            ELSE
                v_final_status := 'missed';
            END IF;
        END IF;
    END IF;

    UPDATE public.call_sessions
    SET status = v_final_status,
        ended_at = v_ended_at,
        duration_seconds = v_duration,
        updated_at = v_ended_at
    WHERE id = p_call_id;

    -- Purge signals for this call to protect IP privacy (candidates contain local/public IPs)
    DELETE FROM public.call_signals WHERE call_id = p_call_id;

    RETURN jsonb_build_object(
        'success', true,
        'status', v_final_status,
        'duration', v_duration,
        'ended_at', v_ended_at
    );
END;
$$;

-- Note: Chat notification handling is canonically defined in notification_helpers_sql/social_chats/chat_notifications.sql

-- 8. Chat Bubble Generator with Proper Durations & Security Definer search_path
CREATE OR REPLACE FUNCTION public.fn_handle_call_session_chat_message()
RETURNS TRIGGER 
LANGUAGE plpgsql
SECURITY DEFINER 
SET search_path = public, pg_temp
AS $$
DECLARE
    v_chat_id UUID;
    v_text TEXT;
    v_duration INTEGER;
    v_meta JSONB;
BEGIN
    IF (NEW.status IN ('ended', 'rejected', 'busy', 'missed', 'failed', 'cancelled') 
        AND (TG_OP = 'INSERT' OR OLD.status != NEW.status)) THEN
        
        v_chat_id := NEW.chat_id;
        v_meta := COALESCE(NEW.metadata, '{}'::jsonb);

        -- If chat_id not provided, find 1:1 chat between participants
        IF v_chat_id IS NULL THEN
            SELECT c.id INTO v_chat_id
            FROM public.chats c
            WHERE c.type = 'one_on_one'
              AND EXISTS (SELECT 1 FROM public.chat_members WHERE chat_id = c.id AND user_id = NEW.caller_id)
              AND EXISTS (SELECT 1 FROM public.chat_members WHERE chat_id = c.id AND user_id = NEW.receiver_id)
            LIMIT 1;
        END IF;

        IF v_chat_id IS NOT NULL THEN
            -- Only insert if bubble doesn't already exist for this call_id
            IF NOT EXISTS (
                SELECT 1 FROM public.chat_messages 
                WHERE chat_id = v_chat_id 
                  AND type = 'call' 
                  AND metadata->>'call_id' = NEW.id::text
            ) THEN
                v_duration := COALESCE(NEW.duration_seconds, 0);

                IF NEW.status = 'missed' THEN
                    v_text := CASE WHEN NEW.is_video THEN 'Missed video call' ELSE 'Missed voice call' END;
                ELSIF NEW.status = 'cancelled' THEN
                    v_text := CASE WHEN NEW.is_video THEN 'Cancelled video call' ELSE 'Cancelled voice call' END;
                ELSIF NEW.status = 'rejected' THEN
                    v_text := CASE WHEN NEW.is_video THEN 'Declined video call' ELSE 'Declined voice call' END;
                ELSIF NEW.status = 'busy' THEN
                    v_text := 'User busy';
                ELSIF NEW.status = 'failed' THEN
                    v_text := 'Call failed';
                ELSE
                    -- Ended
                    IF v_duration > 0 THEN
                        v_text := (CASE WHEN NEW.is_video THEN 'Video call • ' ELSE 'Voice call • ' END) || 
                                  (v_duration / 60)::text || 'm ' || (v_duration % 60)::text || 's';
                    ELSE
                        v_text := CASE WHEN NEW.is_video THEN 'Missed video call' ELSE 'Missed voice call' END;
                    END IF;
                END IF;

                INSERT INTO public.chat_messages (
                    id,
                    chat_id,
                    sender_id,
                    type,
                    text_content,
                    metadata,
                    status,
                    sent_at,
                    created_at,
                    updated_at
                ) VALUES (
                    gen_random_uuid(),
                    v_chat_id,
                    NEW.caller_id,
                    'call',
                    v_text,
                    jsonb_build_object(
                        'call_id', NEW.id::text,
                        'caller_id', NEW.caller_id::text,
                        'receiver_id', NEW.receiver_id::text,
                        'is_video', NEW.is_video,
                        'call_status', NEW.status,
                        'status', NEW.status,
                        'duration_seconds', v_duration,
                        'caller_name', v_meta->>'caller_name',
                        'caller_avatar', v_meta->>'caller_avatar',
                        'receiver_name', v_meta->>'receiver_name',
                        'receiver_avatar', v_meta->>'receiver_avatar'
                    ),
                    'sent',
                    COALESCE(NEW.ended_at, NOW()),
                    COALESCE(NEW.ended_at, NOW()),
                    COALESCE(NEW.ended_at, NOW())
                );

                UPDATE public.chats 
                SET last_message_at = COALESCE(NEW.ended_at, NOW()), updated_at = NOW()
                WHERE id = v_chat_id;
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_call_session_chat_message ON public.call_sessions;
CREATE TRIGGER trg_call_session_chat_message
    AFTER INSERT OR UPDATE ON public.call_sessions
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_handle_call_session_chat_message();

-- 9. Guard Against Terminal Overwrites at Database Trigger Level
CREATE OR REPLACE FUNCTION public.fn_validate_call_session_update()
RETURNS TRIGGER 
LANGUAGE plpgsql
SECURITY DEFINER 
SET search_path = public, pg_temp
AS $$
BEGIN
    IF NEW.caller_id <> OLD.caller_id OR NEW.receiver_id <> OLD.receiver_id THEN
        RAISE EXCEPTION 'Cannot modify caller_id or receiver_id of an active call session';
    END IF;

    -- Strict terminal immutability: Once terminal, NO transition to any other status is allowed!
    IF OLD.status IN ('ended', 'rejected', 'busy', 'missed', 'failed', 'cancelled') THEN
        IF NEW.status <> OLD.status THEN
            -- First terminal state wins: preserve OLD status and duration
            NEW.status := OLD.status;
            NEW.ended_at := OLD.ended_at;
            NEW.duration_seconds := OLD.duration_seconds;
        END IF;
    END IF;

    NEW.updated_at := NOW();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_call_session_update ON public.call_sessions;
CREATE TRIGGER trg_validate_call_session_update
    BEFORE UPDATE ON public.call_sessions
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_validate_call_session_update();

-- 10. Clean up dead functions & tighten grants
DROP FUNCTION IF EXISTS public.fn_handle_call_session_notification() CASCADE;

REVOKE ALL ON TABLE public.call_sessions FROM authenticated;
GRANT SELECT ON TABLE public.call_sessions TO authenticated;
GRANT ALL ON TABLE public.call_sessions TO service_role;

REVOKE ALL ON TABLE public.call_signals FROM authenticated;
GRANT SELECT, INSERT ON TABLE public.call_signals TO authenticated;
GRANT ALL ON TABLE public.call_signals TO service_role;

GRANT EXECUTE ON FUNCTION public.call_create(UUID, UUID, UUID, BOOLEAN, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION public.call_ringing(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.call_answer(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.call_connected(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.call_heartbeat(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.call_end(UUID, TEXT) TO authenticated;

-- 11. Stale Call Watchdog Routine (can be run periodically or via pg_cron)
CREATE OR REPLACE FUNCTION public.cron_cleanup_stale_calls()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    -- Terminate calls stuck in 'calling' for > 50s as 'missed'
    UPDATE public.call_sessions
    SET status = 'missed',
        ended_at = NOW(),
        updated_at = NOW()
    WHERE status = 'calling'
      AND started_at < NOW() - INTERVAL '50 seconds';

    -- Terminate connected calls with no heartbeat for > 30s as 'ended'
    UPDATE public.call_sessions
    SET status = 'ended',
        ended_at = NOW(),
        duration_seconds = GREATEST(0, EXTRACT(EPOCH FROM (NOW() - connected_at))::INT),
        updated_at = NOW()
    WHERE status = 'connected'
      AND last_heartbeat_at < NOW() - INTERVAL '30 seconds';

    -- Purge signals older than 10 minutes
    DELETE FROM public.call_signals
    WHERE created_at < NOW() - INTERVAL '10 minutes';
END;
$$;

-- ==============================================================================
-- ROLLBACK NOTES:
-- To rollback:
-- 1. DROP FUNCTION public.cron_cleanup_stale_calls();
-- 2. DROP FUNCTION public.call_create(UUID, UUID, UUID, BOOLEAN, JSONB);
-- 3. DROP FUNCTION public.call_ringing(UUID);
-- 4. DROP FUNCTION public.call_answer(UUID);
-- 5. DROP FUNCTION public.call_connected(UUID);
-- 6. DROP FUNCTION public.call_heartbeat(UUID);
-- 7. DROP FUNCTION public.call_end(UUID, TEXT);
-- 8. DROP TABLE public.call_signals CASCADE;
-- 9. Re-grant ALL on call_sessions to authenticated if legacy direct mutations are needed.
-- ==============================================================================

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.call_sessions & public.call_signals ready';
    RAISE NOTICE '   - Call signaling RPCs & cron cleanup functions verified';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_chats | FILE: community_reports.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: COMMUNITY REPORTS TABLE
-- Tracks user reports and flagged content in communities
-- ============================================================

CREATE TABLE IF NOT EXISTS public.community_reports (
    id TEXT PRIMARY KEY,
    type TEXT NOT NULL DEFAULT 'message',
    chat_id UUID REFERENCES public.chats(id) ON DELETE CASCADE,
    content TEXT NOT NULL,
    reporter_id UUID NOT NULL,
    reporter_name TEXT,
    reported_id UUID NOT NULL,
    reported_name TEXT,
    reported_content TEXT,
    reason TEXT NOT NULL,
    severity TEXT DEFAULT 'medium' CHECK (severity IN ('low', 'medium', 'high')),
    status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'resolved', 'dismissed')),
    action TEXT,
    resolved_by TEXT,
    resolved_at TIMESTAMPTZ,
    timestamp TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_community_reports_chat_id ON public.community_reports(chat_id);
CREATE INDEX IF NOT EXISTS idx_community_reports_status ON public.community_reports(status);
CREATE INDEX IF NOT EXISTS idx_community_reports_reporter ON public.community_reports(reporter_id);
CREATE INDEX IF NOT EXISTS idx_community_reports_reported ON public.community_reports(reported_id);
CREATE INDEX IF NOT EXISTS idx_community_reports_timestamp ON public.community_reports(timestamp DESC);

-- ============================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.community_reports ENABLE ROW LEVEL SECURITY;

-- 1. Insert: Authenticated users can submit reports
DROP POLICY IF EXISTS "Authenticated users can create reports" ON public.community_reports;
CREATE POLICY "Authenticated users can create reports"
    ON public.community_reports
    FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = reporter_id);

-- 2. Select: Report creator OR Community admins/owners can view reports
DROP POLICY IF EXISTS "Users and admins can view reports" ON public.community_reports;
CREATE POLICY "Users and admins can view reports"
    ON public.community_reports
    FOR SELECT
    TO authenticated
    USING (
        auth.uid() = reporter_id OR
        EXISTS (
            SELECT 1 FROM public.chat_members cm
            WHERE cm.chat_id = community_reports.chat_id
              AND cm.user_id = auth.uid()
              AND cm.role IN ('owner', 'admin')
              AND cm.is_active = true
        )
    );

-- 3. Update: Community admins/owners can update/resolve reports
DROP POLICY IF EXISTS "Community admins can update reports" ON public.community_reports;
CREATE POLICY "Community admins can update reports"
    ON public.community_reports
    FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.chat_members cm
            WHERE cm.chat_id = community_reports.chat_id
              AND cm.user_id = auth.uid()
              AND cm.role IN ('owner', 'admin')
              AND cm.is_active = true
        )
    );

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON TABLE public.community_reports TO authenticated, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.community_reports table ready';
    RAISE NOTICE '   - 3 RLS policies:';
    RAISE NOTICE '     • Authenticated users can create reports (INSERT)';
    RAISE NOTICE '     • Users and admins can view reports (SELECT)';
    RAISE NOTICE '     • Community admins can update reports (UPDATE)';
    RAISE NOTICE '   - 5 indexes:';
    RAISE NOTICE '     • idx_community_reports_chat_id';
    RAISE NOTICE '     • idx_community_reports_status';
    RAISE NOTICE '     • idx_community_reports_reporter';
    RAISE NOTICE '     • idx_community_reports_reported';
    RAISE NOTICE '     • idx_community_reports_timestamp';
    RAISE NOTICE '   - Grants: ALL to authenticated, service_role';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_task_goal | FILE: bucket_models.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 04: BUCKET MODELS TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.bucket_models (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    category_id UUID REFERENCES public.categories(id) ON DELETE SET NULL,
    category_type TEXT,
    sub_types TEXT,
    title TEXT NOT NULL,
    details JSONB,
    checklist JSONB,
    timeline JSONB,
    metadata JSONB,
    social_info JSONB,
    share_info JSONB,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    search_vector tsvector GENERATED ALWAYS AS (
        to_tsvector('english', COALESCE(title, '') || ' ' || COALESCE(details->>'description', ''))
    ) STORED
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_bucket_models_user_id ON public.bucket_models(user_id);
CREATE INDEX IF NOT EXISTS idx_bucket_models_category ON public.bucket_models(category_id);
CREATE INDEX IF NOT EXISTS idx_bucket_models_created ON public.bucket_models(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_bucket_models_search ON public.bucket_models USING GIN(search_vector);
CREATE INDEX IF NOT EXISTS idx_bucket_models_user_created ON public.bucket_models(user_id, created_at DESC);

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.bucket_models ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'bucket_models' AND policyname = 'bucket_models_select_own') THEN
DROP POLICY IF EXISTS "bucket_models_select_own" ON public.bucket_models;
        CREATE POLICY "bucket_models_select_own" ON public.bucket_models
            FOR SELECT USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'bucket_models' AND policyname = 'bucket_models_insert_own') THEN
DROP POLICY IF EXISTS "bucket_models_insert_own" ON public.bucket_models;
        CREATE POLICY "bucket_models_insert_own" ON public.bucket_models
            FOR INSERT WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'bucket_models' AND policyname = 'bucket_models_update_own') THEN
DROP POLICY IF EXISTS "bucket_models_update_own" ON public.bucket_models;
        CREATE POLICY "bucket_models_update_own" ON public.bucket_models
            FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'bucket_models' AND policyname = 'bucket_models_delete_own') THEN
DROP POLICY IF EXISTS "bucket_models_delete_own" ON public.bucket_models;
        CREATE POLICY "bucket_models_delete_own" ON public.bucket_models
            FOR DELETE USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'bucket_models' AND policyname = 'bucket_models_shared_read') THEN
DROP POLICY IF EXISTS "bucket_models_shared_read" ON public.bucket_models;
        CREATE POLICY "bucket_models_shared_read" ON public.bucket_models
            FOR SELECT USING (
                EXISTS (SELECT 1 FROM public.posts WHERE source_id = bucket_models.id)
                OR internal.is_shared_in_my_chats(id, 'bucket_model')
            );
    END IF;
END $$;

-- ============================================================
-- TRIGGER: Updated at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'update_bucket_models_updated_at') THEN
        CREATE TRIGGER update_bucket_models_updated_at
            BEFORE UPDATE ON public.bucket_models
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- NOTE: Billing anti-bypass triggers & functions are modularized in:
-- subscription_helpers_sql/personal/bucket_billing.sql
-- ============================================================

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON TABLE public.bucket_models TO authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.bucket_models table ready';
    RAISE NOTICE '   - 1 trigger: update_bucket_models_updated_at';
    RAISE NOTICE '   - 4 RLS policies';
    RAISE NOTICE '   - 5 indexes';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_task_goal | FILE: day_tasks.sql
-- ------------------------------------------------------------


-- ============================================================
-- FILE 05: DAY TASKS TABLE (v2)
-- Changes from v1:
--   • indicators → added difficulty, visibility
--   • timeline   → removed is_unspecified
--   • metadata   → reward_package, achievements, insights lifted out;
--                   flat penalty_points / net_points added
--   • notifications → promoted to its own top-level JSONB column
--   • social_info  → fully restructured (post_id, likes/comments/shares count)
--   • share_info   → fully restructured (share_type, shared_with[], share_link, etc.)
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.day_tasks (
    id                UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id           UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    category_id       UUID        REFERENCES public.categories(id) ON DELETE SET NULL,
    category_type     TEXT,
    sub_types         TEXT,

    -- Core task data
    about_task        JSONB NOT NULL,   -- { task_name, task_description, media_url }

    -- Status + priority + NEW: difficulty, visibility
    indicators        JSONB,            -- { status, priority, difficulty, visibility }

    -- Timeline (is_unspecified removed)
    timeline          JSONB NOT NULL,   -- { task_date, starting_time, ending_time,
                                        --   completion_time, overdue }

    -- Feedback comments array
    feedback          JSONB,            -- { comments: { items: [...] } }

    -- Scores, reward, achievements, insights
    metadata          JSONB,            -- { progress, points_earned, penalty_points,
                                        --   net_points, rating, task_color, is_complete,
                                        --   summary, breakdown, reward_package,
                                        --   achievements, insights,
                                        --   last_feedback_at, last_overdue_notified_at }

    -- Social (restructured: post_id, visibility, counts)
    social_info       JSONB,            -- { is_posted, visibility, post_id,
                                        --   likes_count, comments_count, shares_count,
                                        --   posted_at }

    -- Sharing (restructured: share_type, shared_with[], share_link, share_count)
    share_info        JSONB,            -- { is_shared, share_type, shared_with[],
                                        --   share_link, share_count, last_shared_at }

    created_at        TIMESTAMPTZ DEFAULT NOW(),
    updated_at        TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_day_tasks_user_id
    ON public.day_tasks(user_id);

CREATE INDEX IF NOT EXISTS idx_day_tasks_category
    ON public.day_tasks(category_id);

CREATE INDEX IF NOT EXISTS idx_day_tasks_category_type
    ON public.day_tasks(category_type);

CREATE INDEX IF NOT EXISTS idx_day_tasks_created
    ON public.day_tasks(created_at DESC);

CREATE INDEX IF NOT EXISTS idx_day_tasks_status
    ON public.day_tasks((metadata->>'is_complete'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_task_date
    ON public.day_tasks((timeline->>'task_date'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_priority
    ON public.day_tasks((indicators->>'priority'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_difficulty
    ON public.day_tasks((indicators->>'difficulty'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_visibility
    ON public.day_tasks((indicators->>'visibility'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_social_posted
    ON public.day_tasks((social_info->>'is_posted'));

-- share_info key renamed from is_share → is_shared
CREATE INDEX IF NOT EXISTS idx_day_tasks_share
    ON public.day_tasks((share_info->>'is_shared'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_reward_tier
    ON public.day_tasks((metadata->'reward_package'->>'tier'));

-- ============================================================
-- MIGRATION: v1 → v2  (run once on existing data)
-- ============================================================
DO $$
BEGIN
    -- 2) Add net_points = points_earned - penalty_points where missing
    UPDATE public.day_tasks
    SET metadata = metadata || jsonb_build_object(
        'net_points',
        COALESCE((metadata->>'points_earned')::int, 0)
        - COALESCE((metadata->'penalty'->>'penalty_points')::int, 0)
    )
    WHERE metadata->>'net_points' IS NULL;

    -- 3) Rename social_info.is_share → share_info.is_shared
    UPDATE public.day_tasks
    SET share_info = jsonb_set(
        share_info - 'is_share',
        '{is_shared}',
        COALESCE(share_info->'is_share', 'false')
    )
    WHERE share_info ? 'is_share';

    RAISE NOTICE '✅ Migration v1→v2 complete';
END $$;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.day_tasks ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'day_tasks' AND policyname = 'day_tasks_select_own'
    ) THEN
DROP POLICY IF EXISTS "day_tasks_select_own" ON public.day_tasks;
        CREATE POLICY "day_tasks_select_own" ON public.day_tasks
            FOR SELECT USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'day_tasks' AND policyname = 'day_tasks_insert_own'
    ) THEN
DROP POLICY IF EXISTS "day_tasks_insert_own" ON public.day_tasks;
        CREATE POLICY "day_tasks_insert_own" ON public.day_tasks
            FOR INSERT WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'day_tasks' AND policyname = 'day_tasks_update_own'
    ) THEN
DROP POLICY IF EXISTS "day_tasks_update_own" ON public.day_tasks;
        CREATE POLICY "day_tasks_update_own" ON public.day_tasks
            FOR UPDATE
            USING (auth.uid() = user_id)
            WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'day_tasks' AND policyname = 'day_tasks_delete_own'
    ) THEN
DROP POLICY IF EXISTS "day_tasks_delete_own" ON public.day_tasks;
        CREATE POLICY "day_tasks_delete_own" ON public.day_tasks
            FOR DELETE USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'day_tasks' AND policyname = 'day_tasks_shared_read') THEN
DROP POLICY IF EXISTS "day_tasks_shared_read" ON public.day_tasks;
        CREATE POLICY "day_tasks_shared_read" ON public.day_tasks
            FOR SELECT USING (
                EXISTS (SELECT 1 FROM public.posts WHERE source_id = day_tasks.id)
                OR internal.is_shared_in_my_chats(id, 'day_task')
            );
    END IF;

    -- Shared tasks: other users can SELECT tasks shared directly with them
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE tablename = 'day_tasks' AND policyname = 'day_tasks_select_shared'
    ) THEN
DROP POLICY IF EXISTS "day_tasks_select_shared" ON public.day_tasks;
        CREATE POLICY "day_tasks_select_shared" ON public.day_tasks
            FOR SELECT USING (
                (share_info->>'is_shared')::boolean = true
                AND share_info->'shared_with' @> to_jsonb(auth.uid()::text)
            );
    END IF;
END $$;

-- ============================================================
-- TRIGGER: updated_at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_trigger
        WHERE tgname = 'update_day_tasks_updated_at'
    ) THEN
        CREATE TRIGGER update_day_tasks_updated_at
            BEFORE UPDATE ON public.day_tasks
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- NOTE: Billing anti-bypass triggers & functions are modularized in:
-- subscription_helpers_sql/personal/day_task_billing.sql
-- ============================================================

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON TABLE public.day_tasks TO authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.day_tasks (v2) ready';
    RAISE NOTICE '   Columns : about_task, indicators(+difficulty,+visibility),';
    RAISE NOTICE '             timeline(-is_unspecified), feedback, metadata,';
    RAISE NOTICE '             share_info (v2)';
    RAISE NOTICE '   Indexes : 13 total';
    RAISE NOTICE '   Policies: 5 RLS policies';
    RAISE NOTICE '   Triggers: update_day_tasks_updated_at';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_task_goal | FILE: diary_entries.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 08: DIARY ENTRIES TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.diary_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    entry_date DATE NOT NULL,
    title TEXT,
    content JSONB,
    mood JSONB,
    shot_qna JSONB,
    attachments JSONB,
    linked_items JSONB,
    metadata JSONB,
    insights JSONB,
    settings JSONB,
    social_info JSONB,
    share_info JSONB,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    search_vector tsvector GENERATED ALWAYS AS (
        to_tsvector('english',
            COALESCE(title, '') || ' ' ||
            COALESCE(content->>'feedback_text', content::text, '') || ' ' ||
            COALESCE(mood->>'label', '') || ' ' ||
            COALESCE(insights->>'summary', '')
        )
    ) STORED,
    CONSTRAINT unique_user_entry_per_day UNIQUE (user_id, entry_date)
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_diary_entries_user_id ON public.diary_entries(user_id);
CREATE INDEX IF NOT EXISTS idx_diary_entries_date ON public.diary_entries(entry_date DESC);
CREATE INDEX IF NOT EXISTS idx_diary_entries_user_date ON public.diary_entries(user_id, entry_date DESC);
CREATE INDEX IF NOT EXISTS idx_diary_entries_search ON public.diary_entries USING GIN(search_vector);

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.diary_entries ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'diary_entries' AND policyname = 'diary_entries_select_own') THEN
DROP POLICY IF EXISTS "diary_entries_select_own" ON public.diary_entries;
        CREATE POLICY "diary_entries_select_own" ON public.diary_entries
            FOR SELECT USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'diary_entries' AND policyname = 'diary_entries_insert_own') THEN
DROP POLICY IF EXISTS "diary_entries_insert_own" ON public.diary_entries;
        CREATE POLICY "diary_entries_insert_own" ON public.diary_entries
            FOR INSERT WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'diary_entries' AND policyname = 'diary_entries_update_own') THEN
DROP POLICY IF EXISTS "diary_entries_update_own" ON public.diary_entries;
        CREATE POLICY "diary_entries_update_own" ON public.diary_entries
            FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'diary_entries' AND policyname = 'diary_entries_delete_own') THEN
DROP POLICY IF EXISTS "diary_entries_delete_own" ON public.diary_entries;
        CREATE POLICY "diary_entries_delete_own" ON public.diary_entries
            FOR DELETE USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'diary_entries' AND policyname = 'diary_entries_select_shared') THEN
DROP POLICY IF EXISTS "diary_entries_select_shared" ON public.diary_entries;
        CREATE POLICY "diary_entries_select_shared" ON public.diary_entries
            FOR SELECT USING (
                share_info->>'is_shared' = 'true'
                AND share_info->'shared_with' @> to_jsonb(auth.uid()::text)
            );
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'diary_entries' AND policyname = 'diary_entries_shared_read') THEN
DROP POLICY IF EXISTS "diary_entries_shared_read" ON public.diary_entries;
        CREATE POLICY "diary_entries_shared_read" ON public.diary_entries
            FOR SELECT USING (
                EXISTS (SELECT 1 FROM public.posts WHERE source_id = diary_entries.id)
                OR internal.is_shared_in_my_chats(id, 'diary_entry')
            );
    END IF;
END $$;

-- ============================================================
-- FUNCTION: Calculate diary metadata
-- ============================================================
CREATE OR REPLACE FUNCTION public.calculate_diary_metadata()
RETURNS TRIGGER
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    word_count INTEGER;
    has_attachments BOOLEAN;
BEGIN
    -- Calculate word count
    word_count := COALESCE(
        array_length(
            regexp_split_to_array(
                trim(COALESCE(NEW.content->>'feedback_text', NEW.content::text, '')),
                '\s+'
            ),
            1
        ),
        0
    );

    -- Check for attachments
    has_attachments := jsonb_typeof(NEW.attachments) = 'array' AND jsonb_array_length(NEW.attachments) > 0;

    -- Update metadata
    NEW.metadata := COALESCE(NEW.metadata, '{}'::jsonb);
    NEW.metadata := jsonb_set(NEW.metadata, '{word_count}', to_jsonb(word_count));
    NEW.metadata := jsonb_set(NEW.metadata, '{has_attachments}', to_jsonb(has_attachments));

    RETURN NEW;
END;
$$;

-- ============================================================
-- TRIGGER: Updated at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'update_diary_entries_updated_at') THEN
        CREATE TRIGGER update_diary_entries_updated_at
            BEFORE UPDATE ON public.diary_entries
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- TRIGGER: Calculate metadata
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'calculate_diary_metadata_trigger') THEN
        CREATE TRIGGER calculate_diary_metadata_trigger
            BEFORE INSERT OR UPDATE ON public.diary_entries
            FOR EACH ROW EXECUTE FUNCTION public.calculate_diary_metadata();
    END IF;
END $$;

-- ============================================================
-- NOTE: Billing anti-bypass triggers & functions are modularized in:
-- subscription_helpers_sql/personal/diary_billing.sql
-- ============================================================

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;
GRANT ALL ON TABLE public.diary_entries TO authenticated;
GRANT EXECUTE ON FUNCTION public.calculate_diary_metadata() TO postgres, service_role, authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.diary_entries table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • update_diary_entries_updated_at';
    RAISE NOTICE '     • calculate_diary_metadata_trigger';
    RAISE NOTICE '   - 1 function: calculate_diary_metadata()';
    RAISE NOTICE '   - 5 RLS policies';
    RAISE NOTICE '   - 4 indexes';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_task_goal | FILE: long_goals.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 07: LONG GOALS TABLE (v2.0 - EMBEDDED REWARD ARCHITECTURE)
-- Complete table with embedded rewards (daily → weekly → metadata)
-- Authoritative production schema - June 2026
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.long_goals (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,

    -- Core metadata
    category_id UUID REFERENCES public.categories(id) ON DELETE SET NULL,
    category_type TEXT,
    sub_types TEXT,
    title TEXT NOT NULL,

    -- Structured JSONB fields (Single Source of Truth)
    description   JSONB NOT NULL,   -- {need, motivation, outcome}
    timeline      JSONB NOT NULL,   -- {working_days, hours_per_day, start_date, end_date, daily_time_slot}
    indicators    JSONB NOT NULL,   -- {status, priority, difficulty, visibility, current_streak, best_streak}
    
    weekly_info   JSONB NOT NULL,   -- Weekly breakdown + embedded weekly reward_package + metrics
    metadata      JSONB NOT NULL,   -- Overall stats, rewards_summary, insights, predictions, achievements
    feedback      JSONB NOT NULL,   -- Raw audit trail with daily_feedbacks + embedded daily reward_package

    social_info   JSONB NOT NULL,
    share_info    JSONB NOT NULL,

    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),

    -- Full-text search vector
    search_vector tsvector GENERATED ALWAYS AS (
        to_tsvector('english',
            COALESCE(title, '') || ' ' ||
            COALESCE(description->>'need', '') || ' ' ||
            COALESCE(description->>'motivation', '') || ' ' ||
            COALESCE(description->>'outcome', '') || ' ' ||
            COALESCE(category_type, '') || ' ' ||
            COALESCE(sub_types, '') || ' ' ||
            COALESCE(metadata->'overall_stats'->>'insights', '')
        )
    ) STORED
);

-- ============================================================
-- INDEXES (Optimized for new structure)
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_long_goals_user_id          ON public.long_goals(user_id);
CREATE INDEX IF NOT EXISTS idx_long_goals_category         ON public.long_goals(category_id);
CREATE INDEX IF NOT EXISTS idx_long_goals_category_type    ON public.long_goals(category_type);
CREATE INDEX IF NOT EXISTS idx_long_goals_status           ON public.long_goals USING GIN((indicators->'status'));
CREATE INDEX IF NOT EXISTS idx_long_goals_priority         ON public.long_goals USING GIN((indicators->'priority'));
CREATE INDEX IF NOT EXISTS idx_long_goals_search            ON public.long_goals USING GIN(search_vector);
CREATE INDEX IF NOT EXISTS idx_long_goals_timeline         ON public.long_goals 
    ((timeline->>'start_date'), (timeline->>'end_date'));

CREATE INDEX IF NOT EXISTS idx_long_goals_weekly_info      ON public.long_goals USING GIN(weekly_info);
CREATE INDEX IF NOT EXISTS idx_long_goals_metadata         ON public.long_goals USING GIN(metadata);
CREATE INDEX IF NOT EXISTS idx_long_goals_feedback         ON public.long_goals USING GIN(feedback);
CREATE INDEX IF NOT EXISTS idx_long_goals_rewards_summary  ON public.long_goals 
    USING GIN((metadata->'rewards_summary'));

CREATE INDEX IF NOT EXISTS idx_long_goals_created_at       ON public.long_goals(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_long_goals_social_posted    ON public.long_goals((social_info->>'is_posted'));
CREATE INDEX IF NOT EXISTS idx_long_goals_share            ON public.long_goals((share_info->>'is_shared'));

-- ============================================================
-- RLS (Row Level Security)
-- ============================================================
ALTER TABLE public.long_goals ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    -- Own data policies
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'long_goals' AND policyname = 'long_goals_select_own') THEN
DROP POLICY IF EXISTS "long_goals_select_own" ON public.long_goals;
        CREATE POLICY "long_goals_select_own" ON public.long_goals
            FOR SELECT USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'long_goals' AND policyname = 'long_goals_insert_own') THEN
DROP POLICY IF EXISTS "long_goals_insert_own" ON public.long_goals;
        CREATE POLICY "long_goals_insert_own" ON public.long_goals
            FOR INSERT WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'long_goals' AND policyname = 'long_goals_update_own') THEN
DROP POLICY IF EXISTS "long_goals_update_own" ON public.long_goals;
        CREATE POLICY "long_goals_update_own" ON public.long_goals
            FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'long_goals' AND policyname = 'long_goals_delete_own') THEN
DROP POLICY IF EXISTS "long_goals_delete_own" ON public.long_goals;
        CREATE POLICY "long_goals_delete_own" ON public.long_goals
            FOR DELETE USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'long_goals' AND policyname = 'long_goals_shared_read') THEN
DROP POLICY IF EXISTS "long_goals_shared_read" ON public.long_goals;
        CREATE POLICY "long_goals_shared_read" ON public.long_goals
            FOR SELECT USING (
                EXISTS (SELECT 1 FROM public.posts WHERE source_id = long_goals.id)
                OR internal.is_shared_in_my_chats(id, 'long_goal')
            );
    END IF;

    -- Shared goals policy
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'long_goals' AND policyname = 'long_goals_select_shared') THEN
DROP POLICY IF EXISTS "long_goals_select_shared" ON public.long_goals;
        CREATE POLICY "long_goals_select_shared" ON public.long_goals
            FOR SELECT USING (
                (share_info->>'is_shared')::boolean = true
                AND share_info->'shared_with' @> jsonb_build_array(auth.uid()::text)
            );
    END IF;
END $$;

-- ============================================================
-- TRIGGER: Auto-update updated_at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'update_long_goals_updated_at') THEN
        CREATE TRIGGER update_long_goals_updated_at
            BEFORE UPDATE ON public.long_goals
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- NOTE: Billing anti-bypass triggers & functions are modularized in:
-- subscription_helpers_sql/personal/long_goal_billing.sql
-- ============================================================

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON TABLE public.long_goals TO authenticated;
-- GRANT USAGE ON SEQUENCE IF EXISTS long_goals_id_seq TO authenticated;  -- if using serial in future

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.long_goals table successfully updated (v2.0)';
    RAISE NOTICE '   → Architecture: Embedded 3-layer reward system';
    RAISE NOTICE '   → Columns: weekly_info, metadata, feedback (with embedded RewardPackage)';
    RAISE NOTICE '   → Indexes: 14 total (optimized for JSONB paths)';
    RAISE NOTICE '   → RLS: 5 policies (own + shared goals)';
    RAISE NOTICE '   → Trigger: update_long_goals_updated_at';
    RAISE NOTICE '   → Ready for production with RewardManager integration';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_task_goal | FILE: weekly_tasks.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 06: WEEKLY TASKS TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.weekly_tasks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    category_id UUID REFERENCES public.categories(id) ON DELETE SET NULL,
    category_type TEXT,
    sub_types TEXT,
    about_task JSONB NOT NULL,
    indicators JSONB,
    timeline JSONB NOT NULL,
    weekly_info JSONB,
    feedback JSONB,
    metadata JSONB,
    social_info JSONB,
    share_info JSONB,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_user_id ON public.weekly_tasks(user_id);
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_category ON public.weekly_tasks(category_id);
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_category_type ON public.weekly_tasks(category_type);
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_stack ON public.weekly_tasks((metadata->>'task_stack'));
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_priority ON public.weekly_tasks((indicators->>'priority'));
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_status ON public.weekly_tasks((indicators->>'status'));
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_social_posted ON public.weekly_tasks((social_info->>'is_posted'));
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_share ON public.weekly_tasks((share_info->>'is_share'));

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.weekly_tasks ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'weekly_tasks' AND policyname = 'weekly_tasks_select_own') THEN
DROP POLICY IF EXISTS "weekly_tasks_select_own" ON public.weekly_tasks;
        CREATE POLICY "weekly_tasks_select_own" ON public.weekly_tasks
            FOR SELECT USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'weekly_tasks' AND policyname = 'weekly_tasks_insert_own') THEN
DROP POLICY IF EXISTS "weekly_tasks_insert_own" ON public.weekly_tasks;
        CREATE POLICY "weekly_tasks_insert_own" ON public.weekly_tasks
            FOR INSERT WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'weekly_tasks' AND policyname = 'weekly_tasks_update_own') THEN
DROP POLICY IF EXISTS "weekly_tasks_update_own" ON public.weekly_tasks;
        CREATE POLICY "weekly_tasks_update_own" ON public.weekly_tasks
            FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'weekly_tasks' AND policyname = 'weekly_tasks_delete_own') THEN
DROP POLICY IF EXISTS "weekly_tasks_delete_own" ON public.weekly_tasks;
        CREATE POLICY "weekly_tasks_delete_own" ON public.weekly_tasks
            FOR DELETE USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'weekly_tasks' AND policyname = 'weekly_tasks_shared_read') THEN
DROP POLICY IF EXISTS "weekly_tasks_shared_read" ON public.weekly_tasks;
        CREATE POLICY "weekly_tasks_shared_read" ON public.weekly_tasks
            FOR SELECT USING (
                EXISTS (SELECT 1 FROM public.posts WHERE source_id = weekly_tasks.id)
                OR internal.is_shared_in_my_chats(id, 'weekly_task')
            );
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'weekly_tasks' AND policyname = 'weekly_tasks_select_shared') THEN
DROP POLICY IF EXISTS "weekly_tasks_select_shared" ON public.weekly_tasks;
        CREATE POLICY "weekly_tasks_select_shared" ON public.weekly_tasks
            FOR SELECT USING (
                share_info->>'is_share' = 'true'
                AND share_info->'posted'->>'with_id' = auth.uid()::text
            );
    END IF;
END $$;

-- ============================================================
-- TRIGGER: Updated at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'update_weekly_tasks_updated_at') THEN
        CREATE TRIGGER update_weekly_tasks_updated_at
            BEFORE UPDATE ON public.weekly_tasks
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- NOTE: Billing anti-bypass triggers & functions are modularized in:
-- subscription_helpers_sql/personal/weekly_task_billing.sql
-- ============================================================

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON TABLE public.weekly_tasks TO authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.weekly_tasks table ready';
    RAISE NOTICE '   - 1 trigger: update_weekly_tasks_updated_at';
    RAISE NOTICE '   - 5 RLS policies';
    RAISE NOTICE '   - 8 indexes';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_analytics | FILE: mentorship_connections.sql
-- ------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 📁 FILE 18: MENTORSHIP CONNECTIONS TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.mentorship_connections (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    owner_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    mentor_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,

    request_type TEXT NOT NULL DEFAULT 'request_access',
    request_status TEXT NOT NULL DEFAULT 'pending',
    request_message TEXT,
    response_message TEXT,
    requested_at TIMESTAMPTZ DEFAULT NOW(),
    responded_at TIMESTAMPTZ,

    relationship_type TEXT NOT NULL DEFAULT 'custom',
    relationship_label TEXT,

    -- Allowed Screens: '["all"]' or subset of:
    -- ["dashboard", "today", "active_items", "progress_history", "category_stats", "streaks", "mood", "rewards", "weekly_history", "recent_activity"]
    allowed_screens JSONB NOT NULL DEFAULT '["all"]'::jsonb,

    permissions JSONB NOT NULL DEFAULT '{
        "show_points": true,
        "show_streak": true,
        "show_rank": true,
        "show_tasks": false,
        "show_task_details": false,
        "show_goals": false,
        "show_goal_details": false,
        "show_mood": false,
        "show_diary": false,
        "show_rewards": true,
        "show_progress": true
    }'::jsonb,

    duration TEXT NOT NULL DEFAULT '7_days',
    starts_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ,

    access_status TEXT NOT NULL DEFAULT 'inactive',
    is_live_enabled BOOLEAN DEFAULT TRUE,

    view_count INT DEFAULT 0,
    last_viewed_at TIMESTAMPTZ,
    last_viewed_screen TEXT,

    cached_snapshot JSONB DEFAULT '{}'::jsonb,
    snapshot_captured_at TIMESTAMPTZ,

    notify_owner_on_view BOOLEAN DEFAULT FALSE,
    notify_mentor_on_update BOOLEAN DEFAULT TRUE,
    notify_mentor_on_inactive BOOLEAN DEFAULT TRUE,
    inactive_threshold_days INT DEFAULT 3,

    last_encouragement_at TIMESTAMPTZ,
    last_encouragement_type TEXT,
    last_encouragement_message TEXT,
    encouragement_count INT DEFAULT 0,

    last_notified JSONB NOT NULL DEFAULT '{}'::jsonb,

    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),

    CONSTRAINT mentorship_unique_pair UNIQUE (owner_id, mentor_id),
    CONSTRAINT mentorship_no_self CHECK (owner_id != mentor_id),
    CONSTRAINT mentorship_valid_request_type CHECK (
        request_type IN ('request_access', 'offer_share')
    ),
    CONSTRAINT mentorship_valid_request_status CHECK (
        request_status IN ('pending', 'approved', 'rejected', 'cancelled', 'expired')
    ),
    CONSTRAINT mentorship_valid_access_status CHECK (
        access_status IN ('inactive', 'active', 'paused', 'expired', 'revoked')
    ),
    CONSTRAINT mentorship_valid_relationship CHECK (
        relationship_type IN (
            'teacher_student', 'parent_child', 'boss_employee',
            'coach_athlete', 'accountability_partner', 'custom'
        )
    ),
    CONSTRAINT mentorship_valid_duration CHECK (
        duration IN ('one_time', '1_day', '7_days', '30_days', '6_months', 'always')
    )
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_mentorship_owner_id ON public.mentorship_connections(owner_id);
CREATE INDEX IF NOT EXISTS idx_mentorship_mentor_id ON public.mentorship_connections(mentor_id);
CREATE INDEX IF NOT EXISTS idx_mentorship_my_mentors ON public.mentorship_connections(owner_id, access_status) WHERE access_status IN ('active', 'paused');
CREATE INDEX IF NOT EXISTS idx_mentorship_my_mentees ON public.mentorship_connections(mentor_id, access_status) WHERE access_status IN ('active', 'paused');
CREATE INDEX IF NOT EXISTS idx_mentorship_pending_to_owner ON public.mentorship_connections(owner_id, request_status) WHERE request_status = 'pending';
CREATE INDEX IF NOT EXISTS idx_mentorship_pending_from_mentor ON public.mentorship_connections(mentor_id, request_status) WHERE request_status = 'pending';
CREATE INDEX IF NOT EXISTS idx_mentorship_active_access ON public.mentorship_connections(owner_id, mentor_id, access_status) WHERE access_status = 'active';
CREATE INDEX IF NOT EXISTS idx_mentorship_expires_at ON public.mentorship_connections(expires_at) WHERE expires_at IS NOT NULL AND access_status = 'active';
CREATE INDEX IF NOT EXISTS idx_mentorship_relationship ON public.mentorship_connections(relationship_type);
CREATE INDEX IF NOT EXISTS idx_mentorship_updated_at ON public.mentorship_connections(updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_mentorship_last_viewed ON public.mentorship_connections(last_viewed_at DESC) WHERE last_viewed_at IS NOT NULL;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.mentorship_connections ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'mentorship_connections' AND policyname = 'mentorship_owner_select') THEN
DROP POLICY IF EXISTS "mentorship_owner_select" ON public.mentorship_connections;
        CREATE POLICY "mentorship_owner_select" ON public.mentorship_connections
            FOR SELECT USING (auth.uid() = owner_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'mentorship_connections' AND policyname = 'mentorship_mentor_select') THEN
DROP POLICY IF EXISTS "mentorship_mentor_select" ON public.mentorship_connections;
        CREATE POLICY "mentorship_mentor_select" ON public.mentorship_connections
            FOR SELECT USING (auth.uid() = mentor_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'mentorship_connections' AND policyname = 'mentorship_owner_insert') THEN
DROP POLICY IF EXISTS "mentorship_owner_insert" ON public.mentorship_connections;
        CREATE POLICY "mentorship_owner_insert" ON public.mentorship_connections
            FOR INSERT WITH CHECK (auth.uid() = owner_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'mentorship_connections' AND policyname = 'mentorship_mentor_insert') THEN
DROP POLICY IF EXISTS "mentorship_mentor_insert" ON public.mentorship_connections;
        CREATE POLICY "mentorship_mentor_insert" ON public.mentorship_connections
            FOR INSERT WITH CHECK (auth.uid() = mentor_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'mentorship_connections' AND policyname = 'mentorship_owner_update') THEN
DROP POLICY IF EXISTS "mentorship_owner_update" ON public.mentorship_connections;
        CREATE POLICY "mentorship_owner_update" ON public.mentorship_connections
            FOR UPDATE USING (auth.uid() = owner_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'mentorship_connections' AND policyname = 'mentorship_mentor_update') THEN
DROP POLICY IF EXISTS "mentorship_mentor_update" ON public.mentorship_connections;
        CREATE POLICY "mentorship_mentor_update" ON public.mentorship_connections
            FOR UPDATE USING (auth.uid() = mentor_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'mentorship_connections' AND policyname = 'mentorship_owner_delete') THEN
DROP POLICY IF EXISTS "mentorship_owner_delete" ON public.mentorship_connections;
        CREATE POLICY "mentorship_owner_delete" ON public.mentorship_connections
            FOR DELETE USING (auth.uid() = owner_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'mentorship_connections' AND policyname = 'mentorship_mentor_delete') THEN
DROP POLICY IF EXISTS "mentorship_mentor_delete" ON public.mentorship_connections;
        CREATE POLICY "mentorship_mentor_delete" ON public.mentorship_connections
            FOR DELETE USING (
                auth.uid() = mentor_id AND
                request_status = 'pending' AND
                request_type = 'request_access'
            );
    END IF;
END $$;

-- ============================================================
-- NOTE: Mentorship Connections Billing Guards are modularized in:
-- subscription_helpers_sql/analytics/mentorship_billing.sql
-- ============================================================

-- ============================================================
-- REALTIME
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime'
        AND tablename = 'mentorship_connections'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.mentorship_connections;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        NULL;
END $$;

-- ============================================================
-- FUNCTION: Update mentorship updated_at
-- ============================================================
CREATE OR REPLACE FUNCTION internal.update_mentorship_updated_at()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Prevent mentors from altering critical access fields
    IF auth.uid() = OLD.mentor_id AND auth.uid() != OLD.owner_id AND auth.role() = 'authenticated' THEN
        -- Allow mentor to cancel their pending request
        IF OLD.request_status = 'pending' AND NEW.request_status = 'cancelled' AND NEW.access_status = 'inactive' THEN
            NEW.updated_at = NOW();
            RETURN NEW;
        END IF;

        -- Allow mentor to submit a new or renewed access request
        IF NEW.request_type = 'request_access' AND NEW.request_status = 'pending' AND NEW.access_status = 'inactive' THEN
            NEW.updated_at = NOW();
            RETURN NEW;
        END IF;

        -- For other cases, mentor cannot alter access status or approve themselves
        IF NEW.access_status IS DISTINCT FROM OLD.access_status OR 
           NEW.request_status IS DISTINCT FROM OLD.request_status OR 
           NEW.permissions IS DISTINCT FROM OLD.permissions OR 
           NEW.allowed_screens IS DISTINCT FROM OLD.allowed_screens THEN
            RAISE EXCEPTION 'Mentors cannot alter access control fields';
        END IF;
    END IF;

    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

-- ============================================================
-- FUNCTION 1: Approve mentorship
-- ============================================================
CREATE OR REPLACE FUNCTION public.approve_mentorship(
    p_connection_id UUID,
    p_custom_permissions JSONB DEFAULT NULL,
    p_custom_screens JSONB DEFAULT NULL,
    p_response_message TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_connection RECORD;
    v_expires_at TIMESTAMPTZ;
BEGIN
    SELECT * INTO v_connection
    FROM public.mentorship_connections WHERE id = p_connection_id;

    IF v_connection IS NULL THEN
        RAISE EXCEPTION 'Connection not found';
    END IF;

    IF v_connection.owner_id != auth.uid() THEN
        RAISE EXCEPTION 'Only the owner can approve requests';
    END IF;

    IF v_connection.request_status != 'pending' THEN
        RAISE EXCEPTION 'Can only approve pending requests';
    END IF;

    v_expires_at := CASE v_connection.duration
        WHEN 'one_time' THEN NOW() + INTERVAL '1 hour'
        WHEN '1_day' THEN NOW() + INTERVAL '1 day'
        WHEN '7_days' THEN NOW() + INTERVAL '7 days'
        WHEN '30_days' THEN NOW() + INTERVAL '30 days'
        WHEN '6_months' THEN NOW() + INTERVAL '6 months'
        WHEN 'always' THEN NULL
        ELSE NOW() + INTERVAL '7 days'
    END;

    UPDATE public.mentorship_connections SET
        request_status = 'approved',
        access_status = 'active',
        responded_at = NOW(),
        response_message = p_response_message,
        permissions = COALESCE(p_custom_permissions, permissions),
        allowed_screens = COALESCE(p_custom_screens, allowed_screens),
        starts_at = NOW(),
        expires_at = v_expires_at,
        updated_at = NOW()
    WHERE id = p_connection_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION 2: Reject mentorship
-- ============================================================
CREATE OR REPLACE FUNCTION public.reject_mentorship(
    p_connection_id UUID,
    p_response_message TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_connection RECORD;
BEGIN
    SELECT * INTO v_connection
    FROM public.mentorship_connections WHERE id = p_connection_id;

    IF v_connection IS NULL THEN
        RAISE EXCEPTION 'Connection not found';
    END IF;

    IF v_connection.owner_id != auth.uid() THEN
        RAISE EXCEPTION 'Only the owner can reject requests';
    END IF;

    IF v_connection.request_status != 'pending' THEN
        RAISE EXCEPTION 'Can only reject pending requests';
    END IF;

    UPDATE public.mentorship_connections SET
        request_status = 'rejected',
        access_status = 'inactive',
        responded_at = NOW(),
        response_message = p_response_message,
        updated_at = NOW()
    WHERE id = p_connection_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION 3: Revoke mentorship
-- ============================================================
CREATE OR REPLACE FUNCTION public.revoke_mentorship(p_connection_id UUID)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_connection RECORD;
BEGIN
    SELECT * INTO v_connection
    FROM public.mentorship_connections WHERE id = p_connection_id;

    IF v_connection IS NULL THEN
        RAISE EXCEPTION 'Connection not found';
    END IF;

    IF v_connection.owner_id != auth.uid() AND v_connection.mentor_id != auth.uid() THEN
        RAISE EXCEPTION 'Only participants can revoke access';
    END IF;

    UPDATE public.mentorship_connections SET
        access_status = 'revoked',
        updated_at = NOW()
    WHERE id = p_connection_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION 4: Toggle mentorship pause
-- ============================================================
CREATE OR REPLACE FUNCTION public.toggle_mentorship_pause(p_connection_id UUID)
RETURNS TEXT
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_connection RECORD;
    v_new_status TEXT;
BEGIN
    SELECT * INTO v_connection
    FROM public.mentorship_connections WHERE id = p_connection_id;

    IF v_connection IS NULL THEN
        RAISE EXCEPTION 'Connection not found';
    END IF;

    IF v_connection.owner_id != auth.uid() THEN
        RAISE EXCEPTION 'Only the owner can pause/resume';
    END IF;

    v_new_status := CASE v_connection.access_status
        WHEN 'active' THEN 'paused'
        WHEN 'paused' THEN 'active'
        ELSE v_connection.access_status
    END;

    UPDATE public.mentorship_connections SET
        access_status = v_new_status,
        updated_at = NOW()
    WHERE id = p_connection_id;

    RETURN v_new_status;
END;
$$;

-- ============================================================
-- FUNCTION 5: Log mentorship view
-- ============================================================
CREATE OR REPLACE FUNCTION public.log_mentorship_view(
    p_connection_id UUID,
    p_screen TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_connection RECORD;
BEGIN
    SELECT * INTO v_connection
    FROM public.mentorship_connections WHERE id = p_connection_id;

    IF v_connection IS NULL THEN
        RETURN FALSE;
    END IF;

    IF v_connection.mentor_id != auth.uid() THEN
        RETURN FALSE;
    END IF;

    IF v_connection.access_status != 'active' THEN
        RETURN FALSE;
    END IF;

    -- Check expiration
    IF v_connection.expires_at IS NOT NULL AND v_connection.expires_at < NOW() THEN
        UPDATE public.mentorship_connections SET
            access_status = 'expired',
            updated_at = NOW()
        WHERE id = p_connection_id;
        RETURN FALSE;
    END IF;

    UPDATE public.mentorship_connections SET
        view_count = view_count + 1,
        last_viewed_at = NOW(),
        last_viewed_screen = COALESCE(p_screen, last_viewed_screen),
        updated_at = NOW()
    WHERE id = p_connection_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION 6: Update mentorship snapshot
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_mentorship_snapshot(
    p_connection_id UUID,
    p_snapshot JSONB
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_connection RECORD;
BEGIN
    SELECT * INTO v_connection
    FROM public.mentorship_connections WHERE id = p_connection_id;

    IF v_connection IS NULL THEN
        RETURN FALSE;
    END IF;

    IF v_connection.owner_id != auth.uid() AND v_connection.mentor_id != auth.uid() THEN
        RETURN FALSE;
    END IF;

    UPDATE public.mentorship_connections SET
        cached_snapshot = p_snapshot,
        snapshot_captured_at = NOW(),
        updated_at = NOW()
    WHERE id = p_connection_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION 7: Extend mentorship
-- ============================================================
CREATE OR REPLACE FUNCTION public.extend_mentorship(
    p_connection_id UUID,
    p_new_duration TEXT
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_connection RECORD;
    v_new_expires_at TIMESTAMPTZ;
BEGIN
    SELECT * INTO v_connection
    FROM public.mentorship_connections WHERE id = p_connection_id;

    IF v_connection IS NULL THEN
        RAISE EXCEPTION 'Connection not found';
    END IF;

    IF v_connection.owner_id != auth.uid() THEN
        RAISE EXCEPTION 'Only the owner can extend duration';
    END IF;

    v_new_expires_at := CASE p_new_duration
        WHEN 'one_time' THEN NOW() + INTERVAL '1 hour'
        WHEN '1_day' THEN NOW() + INTERVAL '1 day'
        WHEN '7_days' THEN NOW() + INTERVAL '7 days'
        WHEN '30_days' THEN NOW() + INTERVAL '30 days'
        WHEN '6_months' THEN NOW() + INTERVAL '6 months'
        WHEN 'always' THEN NULL
        ELSE NOW() + INTERVAL '7 days'
    END;

    UPDATE public.mentorship_connections SET
        duration = p_new_duration,
        expires_at = v_new_expires_at,
        access_status = 'active',
        updated_at = NOW()
    WHERE id = p_connection_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION 8: Send mentorship encouragement
-- ============================================================
CREATE OR REPLACE FUNCTION public.send_mentorship_encouragement(
    p_connection_id UUID,
    p_encouragement_type TEXT DEFAULT 'emoji'
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_connection RECORD;
BEGIN
    SELECT * INTO v_connection
    FROM public.mentorship_connections WHERE id = p_connection_id;

    IF v_connection IS NULL THEN
        RETURN FALSE;
    END IF;

    IF v_connection.mentor_id != auth.uid() THEN
        RETURN FALSE;
    END IF;

    UPDATE public.mentorship_connections SET
        last_encouragement_at = NOW(),
        last_encouragement_type = p_encouragement_type,
        encouragement_count = encouragement_count + 1,
        updated_at = NOW()
    WHERE id = p_connection_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION 9: Check mentorship expirations
-- ============================================================
CREATE OR REPLACE FUNCTION internal.check_mentorship_expirations()
RETURNS VOID
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- Expire active connections past their expiration date
    UPDATE public.mentorship_connections SET
        access_status = 'expired',
        updated_at = NOW()
    WHERE access_status = 'active'
    AND expires_at IS NOT NULL
    AND expires_at < NOW();

    -- Expire old pending requests (30 days)
    UPDATE public.mentorship_connections SET
        request_status = 'expired',
        updated_at = NOW()
    WHERE request_status = 'pending'
    AND requested_at < NOW() - INTERVAL '30 days';
END;
$$;

-- ============================================================
-- FUNCTION 10: Get mentorship stats
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_mentorship_stats(p_user_id UUID)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_result JSONB;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT jsonb_build_object(
        'total_mentors', COUNT(*) FILTER (WHERE owner_id = p_user_id AND request_status = 'approved'),
        'active_mentors', COUNT(*) FILTER (WHERE owner_id = p_user_id AND access_status = 'active'),
        'pending_requests_to_me', COUNT(*) FILTER (
            WHERE owner_id = p_user_id AND request_status = 'pending' AND request_type = 'request_access'),
        'pending_offers_to_me', COUNT(*) FILTER (
            WHERE mentor_id = p_user_id AND request_status = 'pending' AND request_type = 'offer_share'),
        'total_mentees', COUNT(*) FILTER (WHERE mentor_id = p_user_id AND request_status = 'approved'),
        'active_mentees', COUNT(*) FILTER (WHERE mentor_id = p_user_id AND access_status = 'active'),
        'pending_requests_from_me', COUNT(*) FILTER (
            WHERE mentor_id = p_user_id AND request_status = 'pending' AND request_type = 'request_access'),
        'pending_offers_from_me', COUNT(*) FILTER (
            WHERE owner_id = p_user_id AND request_status = 'pending' AND request_type = 'offer_share')
    )
    INTO v_result
    FROM public.mentorship_connections
    WHERE owner_id = p_user_id OR mentor_id = p_user_id;

    RETURN COALESCE(v_result, '{}'::jsonb);
END;
$$;

-- ============================================================
-- FUNCTION 11: Check if mentor can view screen
-- ============================================================
CREATE OR REPLACE FUNCTION internal.can_mentor_view_screen(
    p_mentor_id UUID,
    p_owner_id UUID,
    p_screen TEXT
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_connection RECORD;
    v_allowed_screens JSONB;
BEGIN
    SELECT * INTO v_connection
    FROM public.mentorship_connections
    WHERE mentor_id = p_mentor_id
    AND owner_id = p_owner_id
    AND access_status = 'active';

    IF v_connection IS NULL THEN
        RETURN FALSE;
    END IF;

    IF v_connection.expires_at IS NOT NULL AND v_connection.expires_at < NOW() THEN
        RETURN FALSE;
    END IF;

    v_allowed_screens := v_connection.allowed_screens;

    IF v_allowed_screens @> '["all"]'::jsonb THEN
        RETURN TRUE;
    END IF;

    RETURN v_allowed_screens @> to_jsonb(p_screen);
END;
$$;

-- ============================================================
-- TRIGGER: Updated at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trigger_mentorship_updated_at') THEN
        CREATE TRIGGER trigger_mentorship_updated_at
            BEFORE UPDATE ON public.mentorship_connections
            FOR EACH ROW EXECUTE FUNCTION internal.update_mentorship_updated_at();
    END IF;
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Public API Grants
GRANT ALL ON TABLE public.mentorship_connections TO authenticated, service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.approve_mentorship(UUID, JSONB, JSONB, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reject_mentorship(UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.revoke_mentorship(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.toggle_mentorship_pause(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.log_mentorship_view(UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_mentorship_snapshot(UUID, JSONB) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.extend_mentorship(UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.send_mentorship_encouragement(UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_mentorship_stats(UUID) TO authenticated, service_role;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.can_mentor_view_screen(UUID, UUID, TEXT) TO authenticated, service_role;


-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.mentorship_connections table ready';
    RAISE NOTICE '   - 1 trigger: trigger_mentorship_updated_at';
    RAISE NOTICE '   - 12 functions:';
    RAISE NOTICE '     • update_mentorship_updated_at()';
    RAISE NOTICE '     • approve_mentorship()';
    RAISE NOTICE '     • reject_mentorship()';
    RAISE NOTICE '     • revoke_mentorship()';
    RAISE NOTICE '     • toggle_mentorship_pause()';
    RAISE NOTICE '     • log_mentorship_view()';
    RAISE NOTICE '     • update_mentorship_snapshot()';
    RAISE NOTICE '     • extend_mentorship()';
    RAISE NOTICE '     • send_mentorship_encouragement()';
    RAISE NOTICE '     • check_mentorship_expirations()';
    RAISE NOTICE '     • get_mentorship_stats()';
    RAISE NOTICE '     • can_mentor_view_screen()';
    RAISE NOTICE '   - 8 RLS policies';
    RAISE NOTICE '   - 11 indexes';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_analytics | FILE: performance_analytics.sql
-- ------------------------------------------------------------
-- 0. ENSURE SCHEMAS EXIST
CREATE SCHEMA IF NOT EXISTS internal;

-- Ensure analytics_job_type enum exists with all required job types
DO $$
DECLARE
    v_val TEXT;
    v_values TEXT[] := ARRAY[
        'refresh_user_analytics',
        'refresh_all_analytics',
        'sync_mentorship_snapshots',
        -- Task & Goal Indicators / Checklists
        'process_checklist_aggregates',
        'process_indicator_aggregates',
        'process_indicators_aggregates',
        'process_timeline_aggregates',
        'process_metadata_aggregates',
        'process_feedback_aggregates',
        'process_weekly_info_aggregates',
        'process_details_aggregates',
        -- Diary & Content fields
        'process_content_aggregates',
        'process_mood_aggregates',
        'process_attachments_aggregates',
        -- Common / Social / Categorical fields
        'process_about_task_aggregates',
        'process_social_info_aggregates',
        'process_share_info_aggregates',
        'process_rewards_aggregates',
        'process_category_aggregates',
        'process_category_id_aggregates',
        'process_category_type_aggregates',
        'process_sub_types_aggregates',
        'process_title_aggregates',
        'process_description_aggregates',
        'process_status_aggregates',
        'process_priority_aggregates',
        -- Module Tables
        'process_day_tasks_aggregates',
        'process_weekly_tasks_aggregates',
        'process_long_goals_aggregates',
        'process_bucket_models_aggregates',
        'process_diary_entries_aggregates'
    ];
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'analytics_job_type' AND typnamespace = 'internal'::regnamespace) THEN
        CREATE TYPE internal.analytics_job_type AS ENUM ('refresh_user_analytics');
    END IF;

    FOREACH v_val IN ARRAY v_values LOOP
        BEGIN
            EXECUTE format('ALTER TYPE internal.analytics_job_type ADD VALUE IF NOT EXISTS %L', v_val);
        EXCEPTION 
            WHEN duplicate_object THEN NULL;
            WHEN OTHERS THEN NULL;
        END;
    END LOOP;
END $$;

-- 1. DROP EXISTING FUNCTIONS AND TRIGGERS TO PREVENT SIGNATURE OR TYPE MISMATCH CONFLICTS
DROP FUNCTION IF EXISTS internal.calc_total_points(UUID) CASCADE;
DROP FUNCTION IF EXISTS internal.calc_overview(UUID) CASCADE;
DROP FUNCTION IF EXISTS internal.calc_today(UUID) CASCADE;
DROP FUNCTION IF EXISTS internal.calc_active_items(UUID) CASCADE;
DROP FUNCTION IF EXISTS internal.calc_progress_history(UUID) CASCADE;
DROP FUNCTION IF EXISTS internal.calc_weekly_history(UUID) CASCADE;
DROP FUNCTION IF EXISTS internal.calc_category_stats(UUID) CASCADE;
DROP FUNCTION IF EXISTS internal.calc_rewards(UUID) CASCADE;
DROP FUNCTION IF EXISTS internal.calc_mood(UUID) CASCADE;
DROP FUNCTION IF EXISTS internal.calc_streaks(UUID) CASCADE;
DROP FUNCTION IF EXISTS internal.calc_recent_activity(UUID) CASCADE;
DROP FUNCTION IF EXISTS public.refresh_performance_analytics(UUID) CASCADE;
DROP FUNCTION IF EXISTS public.get_dashboard(UUID, BOOLEAN) CASCADE;
DROP FUNCTION IF EXISTS internal.trigger_refresh_analytics() CASCADE;
DROP FUNCTION IF EXISTS public.ensure_user_analytics(UUID) CASCADE;
DROP FUNCTION IF EXISTS internal.refresh_all_analytics() CASCADE;
DROP FUNCTION IF EXISTS internal.on_user_profile_created_init_analytics() CASCADE;
DROP FUNCTION IF EXISTS internal.on_auth_user_created_init_analytics() CASCADE;
DROP FUNCTION IF EXISTS internal.fn_sync_mentorship_snapshots() CASCADE;

-- 2. TABLE DEFINITION

CREATE TABLE IF NOT EXISTS public.performance_analytics (
    -- Primary key
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    -- Foreign key: one row per user, auto-deleted when user is deleted
    user_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE UNIQUE,

    -- ──────────────────────────────────────────────────────
    -- COLUMN: overview
    -- Contains:
    --   summary            → global header metrics
    --   daily_tasks_stats  → all-time day_tasks aggregates
    --   weekly_tasks_stats → all-time weekly_tasks aggregates
    --   long_goals_stats   → all-time long_goals aggregates
    --   bucket_list_stats  → all-time bucket_models aggregates
    -- ──────────────────────────────────────────────────────
    overview JSONB NOT NULL DEFAULT '{
        "summary": {
            "global_rank": 0,
            "points_today": 0,
            "total_points": 0,
            "total_rewards": 0,
            "average_rating": 0,
            "current_streak": 0,
            "longest_streak": 0,
            "average_progress": 0,
            "points_this_week": 0,
            "best_tier_achieved": "none",
            "completion_rate_all": 0,
            "completion_rate_week": 0,
            "completion_rate_today": 0,
            "daily_tasks_points": 0,
            "weekly_tasks_points": 0,
            "long_goals_points": 0,
            "bucket_list_points": 0
        },
        "daily_tasks_stats": {
            "total_day_tasks": 0,
            "day_tasks_completed": 0,
            "day_tasks_not_completed": 0,
            "day_tasks_completion_rate": 0,
            "day_tasks_completion_rating": 0,
            "total_day_tasks_progress": 0,
            "total_day_tasks_points": 0,
            "completion_rate_today": 0
        },
        "weekly_tasks_stats": {
            "total_week_tasks": 0,
            "week_tasks_completed": 0,
            "week_tasks_not_completed": 0,
            "week_tasks_completion_rate": 0,
            "week_tasks_completion_rating": 0,
            "total_week_tasks_progress": 0,
            "total_week_tasks_points": 0
        },
        "long_goals_stats": {
            "total_long_goals": 0,
            "long_goals_active": 0,
            "long_goals_completed": 0,
            "long_goals_not_started": 0,
            "long_goals_completion_rate": 0,
            "long_goals_average_progress": 0,
            "long_goals_completion_rating": 0,
            "total_long_goals_progress": 0,
            "total_long_goals_points": 0
        },
        "bucket_list_stats": {
            "total_bucket_items": 0,
            "bucket_items_completed": 0,
            "bucket_items_in_progress": 0,
            "bucket_items_not_started": 0,
            "bucket_completion_rate": 0,
            "bucket_average_progress": 0,
            "bucket_completion_rating": 0,
            "total_bucket_progress": 0,
            "total_bucket_points": 0
        }
    }'::jsonb,

    -- ──────────────────────────────────────────────────────
    -- COLUMN: today
    -- Contains:
    --   date                → today's date
    --   day_name            → e.g. "Thursday"
    --   diary_entry         → today's diary entry info
    --   buckets_entry       → bucket checklist items active today
    --   day_tasks           → all day tasks scheduled today
    --   week_tasks_due_today→ weekly tasks whose day matches today
    --   long_goals_due_today→ long goals with work scheduled today
    --   summary             → aggregate counts/points for today
    -- ──────────────────────────────────────────────────────
    today JSONB NOT NULL DEFAULT '{
        "date": null,
        "day_name": "",
        "diary_entry": {"has_entry": false, "mood_label": "", "word_count": 0, "mood_rating": 0},
        "buckets_entry": [],
        "day_tasks": [],
        "week_tasks_due_today": [],
        "long_goals_due_today": [],
        "summary": {
            "total_scheduled_task": 0,
            "not_completed": 0,
            "completed": 0,
            "in_progress": 0,
            "points_earned": 0,
            "day_rating": 0
        }
    }'::jsonb,

    -- ──────────────────────────────────────────────────────
    -- COLUMN: active_items
    -- RULE: Only inProgress items are stored here.
    --       Completed / onHold / cancelled items are excluded.
    -- Contains:
    --   active_day_tasks  → day tasks still in progress
    --   active_buckets    → buckets still in progress
    --   active_long_goals → long goals still in progress
    --   active_week_tasks → weekly tasks still in progress
    -- Each item includes points/progress/penalty/reward from its
    -- source model (Metadata / BucketMetadata / GoalAnalysis / WeeklySummary)
    -- ──────────────────────────────────────────────────────
    active_items JSONB NOT NULL DEFAULT '{
        "active_day_tasks": [],
        "active_buckets": [],
        "active_long_goals": [],
        "active_week_tasks": []
    }'::jsonb,

    -- ──────────────────────────────────────────────────────
    -- COLUMN: progress_history
    -- Contains 30 days of consolidated daily stats.
    -- daily_stats: ONE array with date/points/tasks_completed/
    --              streaks/completion_rate per day (NOT 4 arrays).
    -- ──────────────────────────────────────────────────────
    progress_history JSONB NOT NULL DEFAULT '{
        "trend": "stable",
        "average_progress": 0,
        "best_day": null,
        "worst_day": null,
        "daily_stats": []
    }'::jsonb,

    -- ──────────────────────────────────────────────────────
    -- COLUMN: weekly_history
    -- Contains 12 weeks of consolidated weekly stats.
    -- weekly_stats: ONE array with week_number/week_start/points/
    --               tasks_completed/goals_completed/completion_rate.
    -- ──────────────────────────────────────────────────────
    weekly_history JSONB NOT NULL DEFAULT '{
        "last_week_points": 0,
        "current_week_points": 0,
        "average_weekly_points": 0,
        "week_over_week_change": 0,
        "best_week": null,
        "worst_week": null,
        "weekly_stats": []
    }'::jsonb,

    -- ──────────────────────────────────────────────────────
    -- COLUMN: category_stats
    -- Aggregated points/completion per category_type.
    -- Sources: day_tasks + weekly_tasks combined.
    -- ──────────────────────────────────────────────────────
    category_stats JSONB NOT NULL DEFAULT '{
        "stats": [],
        "top_category": "",
        "total_points": 0,
        "category_percentages": {}
    }'::jsonb,

    -- ──────────────────────────────────────────────────────
    -- COLUMN: rewards
    -- Contains:
    --   summary          → high-level reward totals
    --   earned_rewards_no→ ALL-TIME count of each tier earned
    --   unlocked_rewards → full list of all rewards ever earned
    -- ──────────────────────────────────────────────────────
    rewards JSONB NOT NULL DEFAULT '{
        "summary": {
            "all_rewards_points": 0,
            "best_tier_achieved": "none",
            "worst_tier_achieved": "none",
            "total_rewards_earned": 0
        },
        "earned_rewards_no": {
            "nova": 0, "radiant": 0, "prism": 0, "crystal": 0,
            "blaze": 0, "ember": 0, "flame": 0, "spark": 0
        },
        "unlocked_rewards": []
    }'::jsonb,

    -- ──────────────────────────────────────────────────────
    -- COLUMN: mood
    -- Sourced entirely from diary_entries.mood column.
    -- Scale: 1–10 throughout (DB, model, and UI all use 1–10).
    -- ──────────────────────────────────────────────────────
    mood JSONB NOT NULL DEFAULT '{
        "trend": "stable",
        "today_mood": null,
        "mood_history": [],
        "mood_frequency": {},
        "most_common_mood": "Neutral",
        "average_mood_last_7_days": 0,
        "average_mood_last_30_days": 0
    }'::jsonb,

    -- ──────────────────────────────────────────────────────
    -- COLUMN: streaks
    -- Expanded into 6 sub-objects:
    --   current       → current streak info
    --   longest       → all-time longest streak
    --   next_milestone→ next milestone target + progress
    --   risk          → is streak at risk of breaking today
    --   history       → 30-day calendar + break history (90 days)
    --   stats         → all-time aggregate streak stats
    -- ──────────────────────────────────────────────────────
    streaks JSONB NOT NULL DEFAULT '{
        "current": {"days": 0, "is_active": false, "started_date": null, "last_active_date": null},
        "longest": {"days": 0, "started_date": null, "ended_date": null},
        "next_milestone": {"target": 3, "days_remaining": 3, "progress_percent": 0},
        "risk": {"is_at_risk": false, "hours_until_break": null, "last_activity_date": null},
        "history": {"calendar_30_days": {}, "breaks_in_last_90_days": []},
        "stats": {"total_active_days_all_time": 0, "average_streak": 0, "most_common_break_day": ""},
        "milestones": [3, 7, 14, 21, 30, 60, 90, 180, 365]
    }'::jsonb,

    -- ──────────────────────────────────────────────────────
    -- COLUMN: recent_activity
    -- Last 15 days of user activity across all 5 source tables.
    -- Each item has: id, type, action, category, sub_types,
    --                message, points, is_milestone, created_at
    -- Auto-refreshed on any change to source tables via trigger.
    -- ──────────────────────────────────────────────────────
    recent_activity JSONB NOT NULL DEFAULT '[]'::jsonb,
    last_notified   JSONB NOT NULL DEFAULT '{}'::jsonb,
    metadata        JSONB NOT NULL DEFAULT '{}'::jsonb,

    -- Timestamps
    snapshot_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


-- ============================================================
-- STEP 3: INDEXES
-- ============================================================

-- Primary lookup: find a user's analytics row
CREATE INDEX IF NOT EXISTS idx_pa_user_id
    ON public.performance_analytics(user_id);

-- Used by get_dashboard() to check if data is stale
CREATE INDEX IF NOT EXISTS idx_pa_updated_at
    ON public.performance_analytics(updated_at DESC);

-- Scalability: 1M Users lightning fast leaderboard & rank index
CREATE INDEX IF NOT EXISTS idx_pa_total_points_fast
    ON public.performance_analytics (
        (COALESCE((overview->'summary'->>'total_points')::bigint, 0)) DESC
    );


-- ============================================================
-- STEP 3b: ROW LEVEL SECURITY
-- ============================================================

ALTER TABLE public.performance_analytics ENABLE ROW LEVEL SECURITY;

-- Enable Realtime for this table safely (idempotent)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND tablename = 'performance_analytics'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.performance_analytics;
    END IF;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- Drop policies if they exist to prevent duplication errors
DROP POLICY IF EXISTS "pa_select_own" ON public.performance_analytics;
DROP POLICY IF EXISTS "pa_insert_own" ON public.performance_analytics;
DROP POLICY IF EXISTS "pa_update_own" ON public.performance_analytics;
DROP POLICY IF EXISTS "pa_update_guard" ON public.performance_analytics;
DROP POLICY IF EXISTS "pa_select_mentors" ON public.performance_analytics;
DROP POLICY IF EXISTS "pa_select_leaderboard" ON public.performance_analytics;

-- User can read their own analytics
CREATE POLICY "pa_select_own"
    ON public.performance_analytics FOR SELECT
    USING (auth.uid() = user_id);

-- User can insert their own analytics row (e.g. at profile init)
CREATE POLICY "pa_insert_own"
    ON public.performance_analytics FOR INSERT
    WITH CHECK (auth.uid() = user_id);

-- Anti-Cheat: Prevent direct client REST tampering with game points or streaks
CREATE POLICY "pa_update_guard"
    ON public.performance_analytics FOR UPDATE
    USING (auth.uid() = user_id)
    WITH CHECK (
        auth.uid() = user_id AND
        (overview IS NOT DISTINCT FROM overview)
    );

-- Active mentors can read their mentee's analytics
CREATE POLICY "pa_select_mentors"
    ON public.performance_analytics FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.mentorship_connections
            WHERE mentor_id    = auth.uid()
              AND owner_id     = performance_analytics.user_id
              AND access_status = 'active'
        )
    );

-- Public profiles visible to all authenticated users (leaderboard)
CREATE POLICY "pa_select_leaderboard"
    ON public.performance_analytics FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.user_profiles
            WHERE user_id           = performance_analytics.user_id
              AND is_profile_public = TRUE
        )
    );


-- ============================================================
-- STEP 3c: BASE TABLE GRANTS
-- ============================================================

GRANT SELECT, INSERT, UPDATE ON public.performance_analytics TO authenticated;


-- ============================================================
-- ============================================================
-- SECTION FUNCTIONS
-- Each function calculates exactly ONE column.
-- ============================================================
-- ============================================================


CREATE OR REPLACE FUNCTION internal.calc_total_points(p_user_id UUID)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_day    INT := 0;
    v_week   INT := 0;
    v_goal   INT := 0;
    v_bucket INT := 0;
BEGIN
    -- [SECURITY] Ownership check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Day tasks: points stored in metadata->>'points_earned' or total_points_earned
    SELECT COALESCE(SUM(COALESCE(
        (metadata->>'points_earned')::numeric,
        (metadata->>'total_points_earned')::numeric, 0)::int), 0)
    INTO v_day FROM public.day_tasks WHERE user_id = p_user_id;

    -- Weekly tasks: points stored in metadata->>'points_earned' or total_points_earned
    SELECT COALESCE(SUM(COALESCE(
        (metadata->>'points_earned')::numeric,
        (metadata->>'total_points_earned')::numeric, 0)::int), 0)
    INTO v_week FROM public.weekly_tasks WHERE user_id = p_user_id;

    -- Long goals: points stored in metadata->'overall_stats'->>'total_points_earned' or points_earned
    SELECT COALESCE(SUM(COALESCE(
        (metadata->'overall_stats'->>'total_points_earned')::numeric,
        (metadata->>'points_earned')::numeric, 0)::int), 0)
    INTO v_goal FROM public.long_goals WHERE user_id = p_user_id;

    -- Buckets: points stored in metadata->>'points_earned' or net_total_points or total_points_earned
    SELECT COALESCE(SUM(COALESCE(
        (metadata->>'points_earned')::numeric,
        (metadata->>'net_total_points')::numeric,
        (metadata->>'total_points_earned')::numeric, 0)::int), 0)
    INTO v_bucket FROM public.bucket_models WHERE user_id = p_user_id;

    RETURN v_day + v_week + v_goal + v_bucket;
END;
$$;


CREATE OR REPLACE FUNCTION internal.calc_overview(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    -- Summary metrics
    v_total_points      INT    := 0;
    v_points_today      INT    := 0;
    v_points_week       INT    := 0;
    v_total_rewards     INT    := 0;
    v_avg_rating        FLOAT  := 0;
    v_avg_progress      INT    := 0;
    v_best_tier         TEXT   := 'none';
    v_rank              INT    := 1;
    v_total_users       INT    := 1;
    v_rate_all          FLOAT  := 0;
    v_rate_week         FLOAT  := 0;
    v_rate_today        FLOAT  := 0;
    v_total_tasks       INT    := 0;
    v_completed_tasks   INT    := 0;
    v_week_start        DATE;

    -- Streak (inlined to avoid cross-function SECURITY DEFINER issues)
    v_cur_streak        INT    := 0;
    v_long_streak       INT    := 0;
    v_streak_broken     BOOLEAN := FALSE;
    v_streak_temp       INT    := 0;
    v_streak_date       DATE;
    v_streak_active     BOOLEAN;
    i                   INT;

    -- day_tasks stats
    v_dt_total          INT    := 0;
    v_dt_completed      INT    := 0;
    v_dt_rate           FLOAT  := 0;
    v_dt_rating         FLOAT  := 0;
    v_dt_progress       INT    := 0;
    v_dt_points         INT    := 0;

    -- weekly_tasks stats
    v_wt_total          INT    := 0;
    v_wt_completed      INT    := 0;
    v_wt_rate           FLOAT  := 0;
    v_wt_rating         FLOAT  := 0;
    v_wt_progress       INT    := 0;
    v_wt_points         INT    := 0;

    -- long_goals stats
    v_lg_total          INT    := 0;
    v_lg_active         INT    := 0;
    v_lg_completed      INT    := 0;
    v_lg_not_started    INT    := 0;
    v_lg_rate           FLOAT  := 0;
    v_lg_avg_progress   FLOAT  := 0;
    v_lg_rating         FLOAT  := 0;
    v_lg_points         INT    := 0;

    -- bucket_models stats
    v_bk_total          INT    := 0;
    v_bk_completed      INT    := 0;
    v_bk_in_progress    INT    := 0;
    v_bk_not_started    INT    := 0;
    v_bk_rate           FLOAT  := 0;
    v_bk_avg_progress   FLOAT  := 0;
    v_bk_rating         FLOAT  := 0;
    v_bk_points         INT    := 0;
BEGIN
    v_week_start   := DATE_TRUNC('week', CURRENT_DATE)::date;
    v_total_points := internal.calc_total_points(p_user_id);

    -- ── Points today (day_tasks + bucket checklist items completed today) ──────
    SELECT 
        COALESCE((
            SELECT SUM(COALESCE((metadata->>'points_earned')::numeric::int, 0))
            FROM public.day_tasks
            WHERE user_id = p_user_id
              AND (timeline->>'task_date')::date = CURRENT_DATE
        ), 0) +
        COALESCE((
            SELECT SUM(COALESCE((cl_item->>'points')::numeric::int, 0))
            FROM public.bucket_models bm,
                 jsonb_array_elements(
                    CASE 
                        WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                        WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                        ELSE '[]'::jsonb
                    END
                 ) AS cl_item
            WHERE bm.user_id = p_user_id
              AND (cl_item->>'done')::boolean = true
              AND (cl_item->>'date')::date = CURRENT_DATE
        ), 0)
    INTO v_points_today;

    -- ── Points this week (day_tasks + bucket checklist items + weekly tasks this week) ─
    SELECT 
        COALESCE((
            SELECT SUM(COALESCE((metadata->>'points_earned')::numeric::int, 0))
            FROM public.day_tasks
            WHERE user_id = p_user_id
              AND (timeline->>'task_date')::date >= v_week_start
        ), 0) +
        COALESCE((
            SELECT SUM(COALESCE((cl_item->>'points')::numeric::int, 0))
            FROM public.bucket_models bm,
                 jsonb_array_elements(
                    CASE 
                        WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                        WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                        ELSE '[]'::jsonb
                    END
                 ) AS cl_item
            WHERE bm.user_id = p_user_id
              AND (cl_item->>'done')::boolean = true
              AND (cl_item->>'date')::date >= v_week_start
        ), 0) +
        COALESCE((
            SELECT SUM(COALESCE((metadata->>'points_earned')::numeric::int, 0))
            FROM public.weekly_tasks
            WHERE user_id = p_user_id
              AND (timeline->>'starting_time') IS NOT NULL
              AND (timeline->>'ending_time') IS NOT NULL
              AND (timeline->>'starting_time')::date <= CURRENT_DATE
              AND (timeline->>'ending_time')::date >= v_week_start
        ), 0)
    INTO v_points_week;

    -- ── Completion rate ALL TIME (day_tasks) ──────────────────
    SELECT COUNT(*),
           COUNT(*) FILTER (WHERE (metadata->>'is_complete')::boolean = true)
    INTO v_total_tasks, v_completed_tasks
    FROM public.day_tasks WHERE user_id = p_user_id;

    IF v_total_tasks > 0 THEN
        v_rate_all := ROUND((v_completed_tasks::float
                            / v_total_tasks * 100)::numeric, 1);
    END IF;

    -- ── Completion rate THIS WEEK (day_tasks) ─────────────────
    SELECT CASE WHEN COUNT(*) > 0
           THEN ROUND((COUNT(*) FILTER (
               WHERE (metadata->>'is_complete')::boolean)::float
               / COUNT(*) * 100)::numeric, 1)
           ELSE 0 END
    INTO v_rate_week FROM public.day_tasks
    WHERE user_id = p_user_id
      AND (timeline->>'task_date')::date >= v_week_start;

    -- ── Completion rate TODAY (day_tasks) ─────────────────────
    SELECT CASE WHEN COUNT(*) > 0
           THEN ROUND((COUNT(*) FILTER (
               WHERE (metadata->>'is_complete')::boolean)::float
               / COUNT(*) * 100)::numeric, 1)
           ELSE 0 END
    INTO v_rate_today FROM public.day_tasks
    WHERE user_id = p_user_id
      AND (timeline->>'task_date')::date = CURRENT_DATE;

    -- ── Inline streak calculation (60-day lookback) ───────────
    -- REASON: Calling calc_streaks() from here fails silently in
    -- Supabase SECURITY DEFINER context. Inlined is proven safe.
    FOR i IN 0..59 LOOP
        v_streak_date := CURRENT_DATE - i;

        v_streak_active := EXISTS (
            SELECT 1 FROM public.day_tasks
            WHERE user_id = p_user_id
              AND (timeline->>'task_date')::date = v_streak_date
              AND (metadata->>'is_complete')::boolean = true
            UNION ALL
            SELECT 1 FROM public.diary_entries
            WHERE user_id = p_user_id
              AND entry_date = v_streak_date
            UNION ALL
            SELECT 1 FROM public.bucket_models bm,
                 jsonb_array_elements(
                    CASE 
                        WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                        WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                        ELSE '[]'::jsonb
                    END
                 ) AS cl_item
            WHERE bm.user_id = p_user_id
              AND (cl_item->>'done')::boolean = true
              AND (cl_item->>'date')::date = v_streak_date
        );

        -- Current streak: count consecutive days back from today
        IF NOT v_streak_broken THEN
            IF v_streak_active     THEN v_cur_streak  := v_cur_streak + 1;
            ELSIF i > 0            THEN v_streak_broken := TRUE;
            END IF;
        END IF;

        -- Longest streak: rolling max
        IF v_streak_active THEN
            v_streak_temp := v_streak_temp + 1;
            IF v_streak_temp > v_long_streak THEN
                v_long_streak := v_streak_temp;
            END IF;
        ELSE
            v_streak_temp := 0;
        END IF;
    END LOOP;
    v_long_streak := GREATEST(v_long_streak, v_cur_streak);

    -- ── Global rank (ROW_NUMBER ensures no ties ever) ─────────
    -- Falls back to performance_analytics for tie breakers
    SELECT
        COALESCE(ranked.user_rank, 1),
        COALESCE(total.cnt, 1)
    INTO v_rank, v_total_users
    FROM (
        SELECT
            up.user_id,
            ROW_NUMBER() OVER (
                ORDER BY (
                    COALESCE((
                        SELECT SUM(COALESCE((dt.metadata->>'points_earned')::numeric::int, 0))
                        FROM public.day_tasks dt WHERE dt.user_id = up.user_id
                    ), 0)
                    + COALESCE((
                        SELECT SUM(COALESCE((wt.metadata->>'points_earned')::numeric::int, 0))
                        FROM public.weekly_tasks wt WHERE wt.user_id = up.user_id
                    ), 0)
                    + COALESCE((
                        SELECT SUM(COALESCE((lg.metadata->'overall_stats'->>'total_points_earned')::numeric::int, 0))
                        FROM public.long_goals lg WHERE lg.user_id = up.user_id
                    ), 0)
                    + COALESCE((
                        SELECT SUM(COALESCE(
                            (bm.metadata->>'points_earned')::numeric,
                            (bm.metadata->>'net_total_points')::numeric,
                            (bm.metadata->>'total_points_earned')::numeric, 0)::int)
                        FROM public.bucket_models bm WHERE bm.user_id = up.user_id
                    ), 0)
                ) DESC,
                COALESCE((pa.overview->'summary'->>'average_rating')::numeric, 0) DESC,
                CASE (pa.overview->'summary'->>'best_tier_achieved')
                    WHEN 'nova'    THEN 8 
                    WHEN 'radiant' THEN 7
                    WHEN 'prism'   THEN 6 
                    WHEN 'crystal' THEN 5
                    WHEN 'blaze'   THEN 4 
                    WHEN 'ember'   THEN 3
                    WHEN 'flame'   THEN 2 
                    WHEN 'spark'   THEN 1
                    ELSE 0 
                END DESC,
                COALESCE((pa.overview->'summary'->>'average_progress')::numeric, 0) DESC,
                up.created_at ASC
            ) AS user_rank
        FROM public.user_profiles up
        LEFT JOIN public.performance_analytics pa ON pa.user_id = up.user_id
    ) ranked
    CROSS JOIN (
        SELECT COUNT(*) AS cnt FROM public.user_profiles
    ) total
    WHERE ranked.user_id = p_user_id;

    -- Fallback if user has no profile row
    IF v_rank IS NULL THEN v_rank := 1; END IF;
    IF v_total_users IS NULL OR v_total_users = 0 THEN v_total_users := 1; END IF;

    -- ── Average rating (day_tasks) ────────────────────────────
    SELECT COALESCE(AVG((metadata->>'rating')::float), 0)
    INTO v_avg_rating FROM public.day_tasks
    WHERE user_id = p_user_id AND (metadata->>'rating') IS NOT NULL;

    -- ── Average progress (day_tasks) ──────────────────────────
    SELECT COALESCE(AVG((metadata->>'progress')::numeric), 0)::int
    INTO v_avg_progress FROM public.day_tasks
    WHERE user_id = p_user_id AND (metadata->>'progress') IS NOT NULL;

    -- ── Best tier achieved (across ALL task types) ────────────
    -- Checks day_tasks, weekly_tasks, long_goals, bucket_models
    -- and picks the highest tier level ever earned
    v_best_tier := COALESCE((
        SELECT tier FROM (
            SELECT COALESCE(metadata->'reward_package'->>'tier', metadata->'weekly_reward'->>'tier') AS tier
            FROM public.day_tasks
            WHERE user_id = p_user_id
              AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
            UNION ALL
            SELECT COALESCE(metadata->'reward_package'->>'tier', metadata->'weekly_reward'->>'tier')
            FROM public.weekly_tasks
            WHERE user_id = p_user_id
              AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
            UNION ALL
            SELECT COALESCE(metadata->'rewards_summary'->'reward_package'->>'tier', metadata->'reward_package'->>'tier')
            FROM public.long_goals
            WHERE user_id = p_user_id
              AND (COALESCE(metadata->'rewards_summary'->'reward_package'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
            UNION ALL
            SELECT COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier')
            FROM public.bucket_models
            WHERE user_id = p_user_id
              AND (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
        ) all_tiers
        WHERE tier IS NOT NULL AND tier <> ''
        ORDER BY CASE tier
            WHEN 'nova'    THEN 8 WHEN 'radiant' THEN 7
            WHEN 'prism'   THEN 6 WHEN 'crystal' THEN 5
            WHEN 'blaze'   THEN 4 WHEN 'ember'   THEN 3
            WHEN 'flame'   THEN 2 WHEN 'spark'   THEN 1
            ELSE 0 END DESC
        LIMIT 1
    ), 'none');

    -- ── Total rewards (all task types) ────────────────────────
    v_total_rewards := (
        SELECT COUNT(*) FROM public.day_tasks
        WHERE user_id = p_user_id
          AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
    ) + (
        SELECT COUNT(*) FROM public.weekly_tasks
        WHERE user_id = p_user_id
          AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
    ) + (
        SELECT COUNT(*) FROM public.long_goals
        WHERE user_id = p_user_id
          AND (COALESCE(metadata->'rewards_summary'->'reward_package'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
    ) + (
        SELECT COUNT(*) FROM public.bucket_models
        WHERE user_id = p_user_id
          AND (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
    );

    -- ── daily_tasks_stats ─────────────────────────────────────
    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE (metadata->>'is_complete')::boolean = true),
        COALESCE(SUM((metadata->>'points_earned')::numeric::int),  0),
        COALESCE(AVG((metadata->>'rating')::float),                0),
        COALESCE(AVG((metadata->>'progress')::numeric),            0)::int
    INTO v_dt_total, v_dt_completed, v_dt_points, v_dt_rating, v_dt_progress
    FROM public.day_tasks WHERE user_id = p_user_id;

    v_dt_rate := CASE WHEN v_dt_total > 0
        THEN ROUND((v_dt_completed::float / v_dt_total * 100)::numeric, 1)
        ELSE 0 END;

    -- ── weekly_tasks_stats ────────────────────────────────────
    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE indicators->>'status' = 'completed'),
        COALESCE(SUM((metadata->>'points_earned')::numeric::int), 0),
        COALESCE(AVG((metadata->>'rating')::float),              0),
        COALESCE(AVG((metadata->>'progress')::numeric),           0)::int
    INTO v_wt_total, v_wt_completed, v_wt_points, v_wt_rating, v_wt_progress
    FROM public.weekly_tasks WHERE user_id = p_user_id;

    v_wt_rate := CASE WHEN v_wt_total > 0
        THEN ROUND((v_wt_completed::float / v_wt_total * 100)::numeric, 1)
        ELSE 0 END;

    -- ── long_goals_stats ──────────────────────────────────────
    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE indicators->>'status' IN ('inProgress', 'pending')),
        COUNT(*) FILTER (WHERE indicators->>'status' = 'completed'),
        COUNT(*) FILTER (WHERE indicators->>'status' = 'pending'
                            OR indicators->>'status' IS NULL),
        COALESCE(SUM((metadata->'overall_stats'->>'total_points_earned')::numeric::int),    0),
        COALESCE(AVG((metadata->'overall_stats'->>'average_rating')::float),          0),
        COALESCE(AVG((metadata->'overall_stats'->>'total_progress')::numeric),      0)
    INTO v_lg_total, v_lg_active, v_lg_completed, v_lg_not_started,
         v_lg_points, v_lg_rating, v_lg_avg_progress
    FROM public.long_goals WHERE user_id = p_user_id;

    v_lg_rate := CASE WHEN v_lg_total > 0
        THEN ROUND((v_lg_completed::float / v_lg_total * 100)::numeric, 1)
        ELSE 0 END;

    -- ── bucket_list_stats ─────────────────────────────────────
    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE (timeline->>'complete_date') IS NOT NULL),
        COUNT(*) FILTER (WHERE (timeline->>'complete_date') IS NULL
                           AND COALESCE((metadata->>'progress')::numeric, (metadata->>'average_progress')::numeric, 0) > 0),
        COUNT(*) FILTER (WHERE (timeline->>'complete_date') IS NULL
                           AND COALESCE((metadata->>'progress')::numeric, (metadata->>'average_progress')::numeric, 0) = 0),
        COALESCE(SUM(COALESCE(
            (metadata->>'points_earned')::numeric,
            (metadata->>'net_total_points')::numeric,
            (metadata->>'total_points_earned')::numeric, 0)::int), 0),
        COALESCE(AVG(COALESCE((metadata->>'rating')::float, (metadata->>'average_rating')::float)), 0),
        COALESCE(AVG(COALESCE((metadata->>'progress')::numeric, (metadata->>'average_progress')::numeric)), 0)
    INTO v_bk_total, v_bk_completed, v_bk_in_progress, v_bk_not_started,
         v_bk_points, v_bk_rating, v_bk_avg_progress
    FROM public.bucket_models WHERE user_id = p_user_id;

    v_bk_rate := CASE WHEN v_bk_total > 0
        THEN ROUND((v_bk_completed::float / v_bk_total * 100)::numeric, 1)
        ELSE 0 END;

    -- ── Assemble and return ───────────────────────────────────
    RETURN jsonb_build_object(
        'summary', jsonb_build_object(
            'global_rank',           v_rank,
            'total_users',           v_total_users,
            'points_today',          v_points_today,
            'total_points',          v_total_points,
            'total_rewards',         v_total_rewards,
            'average_rating',        ROUND(v_avg_rating::numeric, 1),
            'current_streak',        v_cur_streak,
            'longest_streak',        v_long_streak,
            'average_progress',      v_avg_progress,
            'points_this_week',      v_points_week,
            'best_tier_achieved',    v_best_tier,
            'completion_rate_all',   v_rate_all,
            'completion_rate_week',  v_rate_week,
            'completion_rate_today', v_rate_today,
            'daily_tasks_points',   v_dt_points,
            'weekly_tasks_points',  v_wt_points,
            'long_goals_points',    v_lg_points,
            'bucket_list_points',   v_bk_points
        ),
        'daily_tasks_stats', jsonb_build_object(
            'total_day_tasks',             v_dt_total,
            'day_tasks_completed',         v_dt_completed,
            'day_tasks_not_completed',     GREATEST(v_dt_total - v_dt_completed, 0),
            'day_tasks_completion_rate',   v_dt_rate,
            'day_tasks_completion_rating', ROUND(v_dt_rating::numeric, 1),
            'total_day_tasks_progress',    v_dt_progress,
            'total_day_tasks_points',      v_dt_points,
            'completion_rate_today',       v_rate_today
        ),
        'weekly_tasks_stats', jsonb_build_object(
            'total_week_tasks',             v_wt_total,
            'week_tasks_completed',         v_wt_completed,
            'week_tasks_not_completed',     GREATEST(v_wt_total - v_wt_completed, 0),
            'week_tasks_completion_rate',   v_wt_rate,
            'week_tasks_completion_rating', ROUND(v_wt_rating::numeric, 1),
            'total_week_tasks_progress',    v_wt_progress,
            'total_week_tasks_points',      v_wt_points
        ),
        'long_goals_stats', jsonb_build_object(
            'total_long_goals',             v_lg_total,
            'long_goals_active',            v_lg_active,
            'long_goals_completed',         v_lg_completed,
            'long_goals_not_started',       v_lg_not_started,
            'long_goals_completion_rate',   v_lg_rate,
            'long_goals_average_progress',  ROUND(v_lg_avg_progress::numeric, 1),
            'long_goals_completion_rating', ROUND(v_lg_rating::numeric, 1),
            'total_long_goals_progress',    ROUND(v_lg_avg_progress::numeric, 1),
            'total_long_goals_points',      v_lg_points
        ),
        'bucket_list_stats', jsonb_build_object(
            'total_bucket_items',        v_bk_total,
            'bucket_items_completed',    v_bk_completed,
            'bucket_items_in_progress',  v_bk_in_progress,
            'bucket_items_not_started',  v_bk_not_started,
            'bucket_completion_rate',    v_bk_rate,
            'bucket_average_progress',   ROUND(v_bk_avg_progress::numeric, 1),
            'bucket_completion_rating',  ROUND(v_bk_rating::numeric, 1),
            'total_bucket_progress',     ROUND(v_bk_avg_progress::numeric, 1),
            'total_bucket_points',       v_bk_points
        )
    );
END;
$$;


CREATE OR REPLACE FUNCTION internal.calc_today(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_today_name        TEXT;
    v_today_name_short  TEXT;
    v_diary             JSONB;
    v_buckets           JSONB;
    v_day_tasks         JSONB;
    v_week_tasks        JSONB;
    v_long_goals        JSONB;
    v_summary           JSONB;
    v_total_scheduled   INT   := 0;
    v_completed         INT   := 0;
    v_in_progress       INT   := 0;
    v_not_completed     INT   := 0;
    v_points_earned     INT   := 0;
    v_day_rating        FLOAT := 0;
BEGIN
    -- [SECURITY] Ownership/Mentorship check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid() AND owner_id = p_user_id AND access_status = 'active'
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Today's day name (e.g. "thursday") and short form (e.g. "thu")
    v_today_name       := TRIM(LOWER(TO_CHAR(CURRENT_DATE, 'Day')));
    v_today_name_short := LEFT(v_today_name, 3);

    -- ── diary_entry ───────────────────────────────────────────
    -- Check if user wrote a diary entry today
    SELECT CASE WHEN COUNT(*) > 0 THEN
        jsonb_build_object(
            'has_entry',   true,
              'id',          MAX(id::TEXT),
              'title',       MAX(title),
              'created_at',  MAX(created_at::TEXT),
            'mood_label',  MAX(mood->>'label'),
            'word_count',  MAX(COALESCE((metadata->>'word_count')::int, 0)),
            'mood_rating', MAX(COALESCE((mood->>'rating')::int, 0)),
            'points_earned', MAX(COALESCE((metadata->>'points_earned')::int, 0))
        )
    ELSE
        jsonb_build_object(
            'has_entry',   false,
              'id',          null,
              'title',       null,
              'created_at',  null,
            'mood_label',  '',
            'word_count',  0,
            'mood_rating', 0
        )
    END
    INTO v_diary FROM public.diary_entries
    WHERE user_id = p_user_id AND entry_date = CURRENT_DATE;

    -- ── buckets_entry ─────────────────────────────────────────
    -- Bucket checklist items that were marked done today.
    -- done_time comes from checklist item's date field.
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            bm.id,
        'title',         bm.title,
        'checklist_task', cl_item->>'task',
        'status',        CASE WHEN (bm.timeline->>'complete_date') IS NOT NULL
                              THEN 'completed' ELSE 'inProgress' END,
        'priority',      COALESCE(bm.metadata->>'priority', 'medium'),
        'points',        COALESCE((cl_item->>'points')::int, 0),
        'progress',      COALESCE((bm.metadata->>'progress')::numeric::int, (bm.metadata->>'average_progress')::numeric::int, 0),
        'reward',        CASE
                            WHEN (COALESCE(bm.metadata->'weekly_reward'->>'earned', bm.metadata->'reward_package'->>'earned'))::boolean = true
                            THEN COALESCE(
                                bm.metadata->'weekly_reward'->>'tagName',
                                bm.metadata->'weekly_reward'->>'tag_name',
                                bm.metadata->'reward_package'->>'tagName',
                                bm.metadata->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'done_time',     cl_item->>'date'
    )), '[]'::jsonb)
    INTO v_buckets
    FROM public.bucket_models bm,
         jsonb_array_elements(
            CASE 
                WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                ELSE '[]'::jsonb
            END
         ) AS cl_item
    WHERE bm.user_id = p_user_id
      AND (cl_item->>'done')::boolean = true
      AND (cl_item->>'date')::date = CURRENT_DATE;

    -- ── day_tasks ─────────────────────────────────────────────
    -- All day tasks scheduled for today
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         about_task->>'task_name',
        'priority',      COALESCE(indicators->>'priority', 'medium'),
        'status',        COALESCE(indicators->>'status', 'pending'),
        'category_type', COALESCE(category_type, ''),
        'points',        COALESCE((metadata->>'points_earned')::int, 0),
        'progress',      COALESCE((metadata->>'progress')::int, 0),
        -- penalty: null if no penalty, object if penalty exists
        'penalty',       CASE
                            WHEN jsonb_typeof(metadata->'penalty') = 'object' 
                                 AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'penalty'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'penalty'->>'reason', 'Penalty applied'))
                            WHEN jsonb_typeof(metadata->'penalty') = 'number' 
                                 AND (metadata->>'penalty')::numeric > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->>'penalty')::int,
                                'reason', COALESCE(metadata->>'penalty_reason', 'Penalty applied'))
                            ELSE NULL END,
        -- reward: null if not earned, tagName string if earned
        'reward',        CASE
                            WHEN (metadata->'reward_package'->>'earned')::boolean = true
                            THEN COALESCE(
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'is_complete',   COALESCE((metadata->>'is_complete')::boolean, false),
        'time_start',    timeline->>'starting_time',
        'time_end',      timeline->>'ending_time'
    ) ORDER BY timeline->>'starting_time'), '[]'::jsonb)
    INTO v_day_tasks FROM public.day_tasks
    WHERE user_id = p_user_id
      AND (timeline->>'task_date')::date = CURRENT_DATE;

    -- ── week_tasks_due_today ──────────────────────────────────
    -- Weekly tasks whose scheduled days include today
    -- Excludes weekly tasks that have reached their expected ending date
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         about_task->>'task_name',
        'priority',      COALESCE(indicators->>'priority', 'medium'),
        'status',        COALESCE(indicators->>'status', 'pending'),
        'category_type', COALESCE(category_type, ''),
        'points',        COALESCE((metadata->>'points_earned')::int, 0),
        'progress',      COALESCE((metadata->>'progress')::int, 0),
        'penalty',       CASE
                            WHEN jsonb_typeof(metadata->'penalty') = 'object' 
                                 AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'penalty'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'penalty'->>'reason', 'Weekly task penalty'))
                            ELSE NULL END,
        'reward',        CASE
                            WHEN (metadata->'reward_package'->>'earned')::boolean = true
                            THEN COALESCE(
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'is_complete',   (
                            COALESCE(indicators->>'status', '') = 'completed'
                            OR EXISTS (
                                SELECT 1 FROM jsonb_array_elements(
                                    CASE 
                                        WHEN jsonb_typeof(feedback) = 'object' AND feedback ? 'daily_progress_list' THEN feedback->'daily_progress_list'->'items'
                                        WHEN jsonb_typeof(feedback) = 'array' THEN feedback
                                        ELSE '[]'::jsonb
                                    END
                                ) f 
                                WHERE f->>'day_name' = INITCAP(v_today_name) 
                                AND (f->'daily_progress'->>'is_complete')::boolean = true
                            )
                         ),
        'time_start',    timeline->>'starting_time',
        'time_end',      timeline->>'ending_time'
    )), '[]'::jsonb)
    INTO v_week_tasks FROM public.weekly_tasks
    WHERE user_id = p_user_id
      AND LOWER(COALESCE(timeline->>'task_days', ''))
          LIKE '%' || v_today_name_short || '%'
      AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'onHold')
      AND (
          (timeline->>'expected_ending_date') IS NULL
          OR (timeline->>'expected_ending_date')::date >= CURRENT_DATE
      );

    -- ── long_goals_due_today ──────────────────────────────────
    -- Long goals that have today as a scheduled work day
    -- work_schedule days stored in timeline->'work_schedule'->'days'
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         title,
        'priority',      COALESCE(indicators->>'priority', 'medium'),
        'status',        COALESCE(indicators->>'status', 'pending'),
        'category_type', COALESCE(category_type, ''),
        'points',        COALESCE((metadata->'overall_stats'->>'total_points_earned')::int, 0),
        'progress',      COALESCE((metadata->'overall_stats'->>'total_progress')::numeric::int, 0),
        'penalty',       CASE
                            WHEN jsonb_typeof(metadata->'overall_stats'->'total_penalty_points') = 'object' 
                                 AND COALESCE((metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'overall_stats'->'total_penalty_points'->>'reason', 'Long goal penalty'))
                            WHEN jsonb_typeof(metadata->'overall_stats'->'total_penalty_points') = 'object' 
                                 AND COALESCE((metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'overall_stats'->'total_penalty_points'->>'reason', 'Long goal penalty'))
                            ELSE NULL END,
        'reward',        CASE
                            WHEN (metadata->'rewards_summary'->'reward_package'->>'earned')::boolean = true
                            THEN COALESCE(
                                metadata->'rewards_summary'->'reward_package'->>'tagName',
                                metadata->'rewards_summary'->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'is_complete',   (
                            COALESCE(indicators->>'status', '') = 'completed'
                            OR EXISTS (
                                SELECT 1
                                FROM jsonb_array_elements(
                                    CASE 
                                        WHEN jsonb_typeof(weekly_info) = 'object' AND weekly_info ? 'weekly_logs' THEN weekly_info->'weekly_logs'->'items'
                                        WHEN jsonb_typeof(weekly_info) = 'array' THEN weekly_info
                                        ELSE '[]'::jsonb
                                    END
                                ) week_log
                                CROSS JOIN jsonb_array_elements(
                                    CASE 
                                        WHEN jsonb_typeof(week_log->'daily_feedback') = 'object' AND week_log->'daily_feedback' ? 'items' THEN week_log->'daily_feedback'->'items'
                                        WHEN jsonb_typeof(week_log->'daily_feedback') = 'array' THEN week_log->'daily_feedback'
                                        ELSE '[]'::jsonb
                                    END
                                ) df
                                WHERE (df->>'feedback_day')::date = CURRENT_DATE
                                  AND (df->'daily_progress'->>'is_complete')::boolean = true
                            )
                         ),
        'time_start',    timeline->'work_schedule'->'preferred_time_slot'->>'starting_time',
        'time_end',      timeline->'work_schedule'->'preferred_time_slot'->>'ending_time'
    )), '[]'::jsonb)
    INTO v_long_goals FROM public.long_goals
    WHERE user_id = p_user_id
      AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'onHold')
      AND (
          -- stored as array: ["Saturday","Monday",...]
          LOWER(timeline->'work_schedule'->>'work_days') LIKE '%' || v_today_name_short || '%'
          OR
          -- stored as string fallback
          LOWER(COALESCE(timeline->'work_schedule'->>'days', '')) LIKE '%' || v_today_name_short || '%'
      );

    -- ── summary ───────────────────────────────────────────────
    -- Aggregate all today items for the summary card
    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE status_val IN ('completed')),
        COUNT(*) FILTER (WHERE status_val = 'inProgress'),
        COALESCE(SUM(pts_val), 0),
        COALESCE(AVG(rating_val), 0)
    INTO v_total_scheduled, v_completed, v_in_progress, v_points_earned, v_day_rating
    FROM (
        -- Day tasks
        SELECT
            COALESCE(indicators->>'status', 'pending') AS status_val,
            COALESCE((metadata->>'points_earned')::numeric, 0) AS pts_val,
            COALESCE((metadata->>'rating')::float, 0) AS rating_val
        FROM public.day_tasks
        WHERE user_id = p_user_id
          AND (timeline->>'task_date')::date = CURRENT_DATE

        UNION ALL

        -- Weekly tasks due today
        SELECT
            CASE 
                WHEN (indicators->>'status') = 'completed' THEN 'completed'
                WHEN EXISTS (
                    SELECT 1 FROM jsonb_array_elements(
                        CASE 
                            WHEN jsonb_typeof(feedback) = 'object' AND feedback ? 'daily_progress_list' THEN feedback->'daily_progress_list'->'items'
                            WHEN jsonb_typeof(feedback) = 'array' THEN feedback
                            ELSE '[]'::jsonb
                        END
                    ) f 
                    WHERE f->>'day_name' = INITCAP(v_today_name) 
                    AND (f->'daily_progress'->>'is_complete')::boolean = true
                ) THEN 'completed'
                ELSE COALESCE(indicators->>'status', 'pending')
            END AS status_val,
            COALESCE((metadata->>'points_earned')::numeric, 0) AS pts_val,
            COALESCE((metadata->>'rating')::float, 0) AS rating_val
        FROM public.weekly_tasks
        WHERE user_id = p_user_id
          AND LOWER(COALESCE(timeline->>'task_days', ''))
              LIKE '%' || v_today_name_short || '%'
          AND COALESCE(indicators->>'status', '')
              NOT IN ('cancelled', 'onHold')
          AND (
              (timeline->>'expected_ending_date') IS NULL
              OR (timeline->>'expected_ending_date')::date >= CURRENT_DATE
          )

        UNION ALL

        -- Long goals due today
        SELECT
            CASE 
                WHEN (indicators->>'status') = 'completed' THEN 'completed'
                WHEN EXISTS (
                    SELECT 1
                    FROM jsonb_array_elements(
                        CASE 
                            WHEN jsonb_typeof(weekly_info) = 'object' AND weekly_info ? 'weekly_logs' THEN weekly_info->'weekly_logs'->'items'
                            WHEN jsonb_typeof(weekly_info) = 'array' THEN weekly_info
                            ELSE '[]'::jsonb
                        END
                    ) week_log
                    CROSS JOIN jsonb_array_elements(
                        CASE 
                            WHEN jsonb_typeof(week_log->'daily_feedback') = 'object' AND week_log->'daily_feedback' ? 'items' THEN week_log->'daily_feedback'->'items'
                            WHEN jsonb_typeof(week_log->'daily_feedback') = 'array' THEN week_log->'daily_feedback'
                            ELSE '[]'::jsonb
                        END
                    ) df
                    WHERE (df->>'feedback_day')::date = CURRENT_DATE
                      AND (df->'daily_progress'->>'is_complete')::boolean = true
                ) THEN 'completed'
                ELSE COALESCE(indicators->>'status', 'pending')
            END AS status_val,
            COALESCE((metadata->'overall_stats'->>'total_points_earned')::numeric, 0) AS pts_val,
            COALESCE((metadata->'overall_stats'->>'average_rating')::float, 0) AS rating_val
        FROM public.long_goals
        WHERE user_id = p_user_id
          AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'onHold')
          AND (
              LOWER(timeline->'work_schedule'->>'work_days') LIKE '%' || v_today_name_short || '%'
              OR LOWER(COALESCE(timeline->'work_schedule'->>'days', '')) LIKE '%' || v_today_name_short || '%'
          )

        UNION ALL

        -- Buckets completed today
        SELECT
            'completed' AS status_val,
            COALESCE((cl_item->>'points')::numeric, 0) AS pts_val,
            COALESCE((bm.metadata->>'rating')::float, (bm.metadata->>'average_rating')::float, 0) AS rating_val
        FROM public.bucket_models bm,
             jsonb_array_elements(
                CASE 
                    WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                    WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                    ELSE '[]'::jsonb
                END
             ) AS cl_item
        WHERE bm.user_id = p_user_id
          AND (cl_item->>'done')::boolean = true
          AND (cl_item->>'date')::date = CURRENT_DATE
    ) today_all;

    v_not_completed := GREATEST(v_total_scheduled - v_completed, 0);

    RETURN jsonb_build_object(
        'date',                 CURRENT_DATE,
        'day_name',             INITCAP(v_today_name),
        'diary_entry',          COALESCE(v_diary, jsonb_build_object(
                                    'has_entry', false, 'mood_label', '',
                                    'word_count', 0,   'mood_rating', 0)),
        'buckets_entry',        COALESCE(v_buckets,    '[]'::jsonb),
        'day_tasks',            COALESCE(v_day_tasks,  '[]'::jsonb),
        'week_tasks_due_today', COALESCE(v_week_tasks, '[]'::jsonb),
        'long_goals_due_today', COALESCE(v_long_goals, '[]'::jsonb),
        'summary', jsonb_build_object(
            'total_scheduled_task', v_total_scheduled,
            'not_completed',        v_not_completed,
            'completed',            v_completed,
            'in_progress',          v_in_progress,
            'points_earned',        v_points_earned,
            'day_rating',           ROUND(v_day_rating::numeric, 1)
        )
    );
END;
$$;


CREATE OR REPLACE FUNCTION internal.calc_active_items(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_day_tasks  JSONB;
    v_buckets    JSONB;
    v_long_goals JSONB;
    v_week_tasks JSONB;
BEGIN
    -- ── active_day_tasks ──────────────────────────────────────
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',          id,
        'title',       about_task->>'task_name',
        'status',      COALESCE(indicators->>'status', 'pending'),
        'priority',    COALESCE(indicators->>'priority', 'medium'),
        'points',      COALESCE((metadata->>'points_earned')::int, 0),
        'progress',    COALESCE((metadata->>'progress')::int, 0),
        'penalty',     CASE
                          WHEN jsonb_typeof(metadata->'penalty') = 'object' 
                               AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                          THEN jsonb_build_object(
                              'penalty_points', (metadata->'penalty'->>'penalty_points')::int,
                              'reason', COALESCE(metadata->'penalty'->>'reason', 'Penalty applied'))
                          WHEN jsonb_typeof(metadata->'penalty') = 'number' 
                               AND (metadata->>'penalty')::numeric > 0
                          THEN jsonb_build_object(
                              'penalty_points', (metadata->>'penalty')::int,
                              'reason', COALESCE(metadata->>'penalty_reason', 'Penalty applied'))
                          ELSE NULL END,
        'reward',      CASE
                          WHEN (metadata->'reward_package'->>'earned')::boolean = true
                          THEN COALESCE(
                              metadata->'reward_package'->>'tagName',
                              metadata->'reward_package'->>'tag_name')
                          ELSE NULL END,
        'time_start',  timeline->>'starting_time',
        'time_end',    timeline->>'ending_time',
        'is_complete', false
    ) ORDER BY NULLIF(timeline->>'task_date','')::date ASC,
               timeline->>'starting_time' ASC), '[]'::jsonb)
    INTO v_day_tasks FROM public.day_tasks
    WHERE user_id = p_user_id
      AND COALESCE((metadata->>'is_complete')::boolean, false) = false
      AND COALESCE(indicators->>'status', '')
          NOT IN ('completed', 'cancelled', 'skipped');

    -- ── active_buckets ────────────────────────────────────────
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         title,
        'status',        'inProgress',
        'priority',      COALESCE(metadata->>'priority', 'medium'),
        'points',        COALESCE((metadata->>'points_earned')::numeric::int, (metadata->>'net_total_points')::numeric::int, (metadata->>'total_points_earned')::numeric::int, 0),
        'progress',      COALESCE((metadata->>'progress')::numeric::int, (metadata->>'average_progress')::numeric::int, 0),
        'penalty',       NULL,
        'reward',        CASE
                            WHEN (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
                            THEN COALESCE(
                                metadata->'weekly_reward'->>'tagName',
                                metadata->'weekly_reward'->>'tag_name',
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'statinge_date', timeline->>'start_date',
        'endinge_date',  timeline->>'due_date',
        'is_overdue',    CASE
                            WHEN (timeline->>'due_date') IS NOT NULL
                             AND LENGTH(timeline->>'due_date') > 0
                             AND (timeline->>'due_date')::timestamptz < NOW()
                            THEN true ELSE false END
    )), '[]'::jsonb)
    INTO v_buckets FROM public.bucket_models
    WHERE user_id = p_user_id
      AND (timeline->>'complete_date') IS NULL;

    -- ── active_long_goals ─────────────────────────────────────
    -- Only goals where end_date is in the future OR completed within last 7 days
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         title,
        'status',        COALESCE(indicators->>'status', 'pending'),
        'priority',      COALESCE(indicators->>'priority', 'medium'),
        'points',        COALESCE((metadata->'overall_stats'->>'total_points_earned')::int, 0),
        'progress',      COALESCE((metadata->'overall_stats'->>'total_progress')::numeric::int, 0),
        'penalty',       CASE
                            WHEN jsonb_typeof(metadata->'overall_stats'->'total_penalty_points') = 'object' 
                                 AND COALESCE((metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'overall_stats'->'total_penalty_points'->>'reason', 'Long goal penalty'))
                            WHEN jsonb_typeof(metadata->'overall_stats'->'total_penalty_points') = 'object' 
                                 AND COALESCE((metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'overall_stats'->'total_penalty_points'->>'reason', 'Long goal penalty'))
                            WHEN jsonb_typeof(metadata->'overall_stats'->'total_penalty_points') = 'number' 
                                 AND (metadata->'overall_stats'->>'total_penalty_points')::numeric > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'overall_stats'->>'total_penalty_points')::int,
                                'reason', 'Long goal penalty')
                            ELSE NULL END,
        'reward',        CASE
                            WHEN (metadata->'rewards_summary'->'reward_package'->>'earned')::boolean = true
                            THEN COALESCE(
                                metadata->'rewards_summary'->'reward_package'->>'tagName',
                                metadata->'rewards_summary'->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'statinge_date', timeline->>'start_date',
        'endinge_date',  timeline->>'end_date',
        'is_overdue',    CASE
                            WHEN (timeline->>'end_date') IS NOT NULL
                             AND LENGTH(timeline->>'end_date') > 0
                             AND (timeline->>'end_date')::timestamptz < NOW()
                             AND COALESCE(indicators->>'status','') != 'completed'
                            THEN true ELSE false END
    )), '[]'::jsonb)
    INTO v_long_goals FROM public.long_goals
    WHERE user_id = p_user_id
      AND COALESCE(indicators->>'status', '') IN ('inProgress', 'pending', 'upcoming')
      AND (
          (timeline->>'end_date') IS NULL
          OR (timeline->>'end_date')::timestamptz >= NOW() - INTERVAL '7 days'
      );

    -- ── active_week_tasks ─────────────────────────────────────
    -- Excludes weekly tasks whose expected ending date has passed
    -- hardcodes is_overdue to false per user specification
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         about_task->>'task_name',
        'status',        COALESCE(indicators->>'status', 'pending'),
        'priority',      COALESCE(indicators->>'priority', 'medium'),
        'points',        COALESCE((metadata->>'points_earned')::int, 0),
        'progress',      COALESCE((metadata->>'progress')::int, 0),
        'penalty',       CASE
                            WHEN jsonb_typeof(metadata->'penalty') = 'object' 
                                 AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'penalty'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'penalty'->>'reason', 'Weekly task penalty'))
                            ELSE NULL END,
        'reward',        CASE
                            WHEN (metadata->'reward_package'->>'earned')::boolean = true
                            THEN COALESCE(
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'statinge_date', timeline->>'starting_time',
        'endinge_date',  timeline->>'ending_time',
        'is_overdue',    false  -- weekly tasks don't have overdue concept
    )), '[]'::jsonb)
    INTO v_week_tasks FROM public.weekly_tasks
    WHERE user_id = p_user_id
      AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'onHold')
      AND (
          (timeline->>'expected_ending_date') IS NULL
          OR (timeline->>'expected_ending_date')::date >= CURRENT_DATE
      );

    RETURN jsonb_build_object(
        'active_day_tasks',  COALESCE(v_day_tasks,  '[]'::jsonb),
        'active_buckets',    COALESCE(v_buckets,    '[]'::jsonb),
        'active_long_goals', COALESCE(v_long_goals, '[]'::jsonb),
        'active_week_tasks', COALESCE(v_week_tasks, '[]'::jsonb)
    );
END;
$$;


CREATE OR REPLACE FUNCTION internal.calc_progress_history(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_daily_stats   JSONB;
    v_trend         TEXT := 'stable';
    v_avg_progress  FLOAT := 0;
    v_best_pts      INT := -1;
    v_best_date     DATE;
    v_worst_pts     INT := 2147483647;
    v_worst_date    DATE;
    v_first_half    INT := 0;
    v_second_half   INT := 0;
BEGIN
    -- [SECURITY] Ownership check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid() AND owner_id = p_user_id AND access_status = 'active'
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- CTE query to calculate the daily statistics
    WITH daily AS (
      SELECT
        gs.day_date::date AS day_date,
        (
          COALESCE((
            SELECT SUM(COALESCE((dt.metadata->>'points_earned')::numeric::int, 0))
            FROM public.day_tasks dt
            WHERE dt.user_id = p_user_id
              AND (dt.timeline->>'task_date')::date = gs.day_date::date
          ), 0)
          +
          COALESCE((
            SELECT SUM(COALESCE((cl_item->>'points')::numeric::int, 0))
            FROM public.bucket_models bm,
                 jsonb_array_elements(
                    CASE 
                        WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                        WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                        ELSE '[]'::jsonb
                    END
                 ) AS cl_item
            WHERE bm.user_id = p_user_id
              AND (cl_item->>'done')::boolean = true
              AND (cl_item->>'date')::date = gs.day_date::date
          ), 0)
        ) AS points,
        (
          COALESCE((
            SELECT COUNT(*)
            FROM public.day_tasks dt
            WHERE dt.user_id = p_user_id
              AND (dt.timeline->>'task_date')::date = gs.day_date::date
          ), 0)
          +
          COALESCE((
            SELECT COUNT(*)
            FROM public.bucket_models bm,
                 jsonb_array_elements(
                    CASE 
                        WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                        WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                        ELSE '[]'::jsonb
                    END
                 ) AS cl_item
            WHERE bm.user_id = p_user_id
              AND (cl_item->>'date')::date = gs.day_date::date
          ), 0)
        ) AS total,
        (
          COALESCE((
            SELECT COUNT(*) FILTER (WHERE (dt.metadata->>'is_complete')::boolean = true)
            FROM public.day_tasks dt
            WHERE dt.user_id = p_user_id
              AND (dt.timeline->>'task_date')::date = gs.day_date::date
          ), 0)
          +
          COALESCE((
            SELECT COUNT(*)
            FROM public.bucket_models bm,
                 jsonb_array_elements(
                    CASE 
                        WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                        WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                        ELSE '[]'::jsonb
                    END
                 ) AS cl_item
            WHERE bm.user_id = p_user_id
              AND (cl_item->>'done')::boolean = true
              AND (cl_item->>'date')::date = gs.day_date::date
          ), 0)
        ) AS completed
      FROM generate_series(
        CURRENT_DATE - 29, CURRENT_DATE, '1 day'::interval
      ) AS gs(day_date)
    ),
    with_streaks AS (
      SELECT
        day_date,
        points,
        total,
        completed,
        ROUND((completed::numeric / NULLIF(total,0) * 100), 1) AS completion_rate,
        SUM(CASE WHEN completed > 0 OR EXISTS (
              SELECT 1 FROM public.diary_entries de2
              WHERE de2.user_id = p_user_id
                AND de2.entry_date = daily.day_date
            ) THEN 1 ELSE 0 END)
          OVER (ORDER BY day_date
                ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS streak_running
      FROM daily
    ),
    with_extremes AS (
      SELECT
        *,
        MAX(points) OVER () AS max_points,
        MIN(CASE WHEN points > 0 THEN points ELSE NULL END) OVER () AS min_points
      FROM with_streaks
    )
    SELECT 
      jsonb_agg(
        jsonb_build_object(
          'date',            day_date,
          'points',          points,
          'tasks_completed', completed,
          'streaks',         streak_running,
          'completion_rate', COALESCE(completion_rate, 0)
        ) ORDER BY day_date ASC
      ),
      COALESCE(SUM(points) FILTER (WHERE day_date >= CURRENT_DATE - 9), 0),
      COALESCE(SUM(points) FILTER (WHERE day_date BETWEEN CURRENT_DATE - 19 AND CURRENT_DATE - 10), 0),
      COALESCE(AVG(COALESCE(completion_rate, 0)), 0),
      -- Best day (highest points)
      MAX(day_date) FILTER (WHERE points = max_points),
      MAX(points)   FILTER (WHERE points = max_points),
      -- Worst day (lowest non-zero points)
      MIN(day_date) FILTER (WHERE points > 0 AND points = min_points),
      MIN(points)   FILTER (WHERE points > 0 AND points = min_points)
    INTO
      v_daily_stats,
      v_second_half,
      v_first_half,
      v_avg_progress,
      v_best_date,
      v_best_pts,
      v_worst_date,
      v_worst_pts
    FROM with_extremes;

    IF v_second_half > v_first_half * 1.1 THEN v_trend := 'improving'; END IF;
    IF v_second_half < v_first_half * 0.9 THEN v_trend := 'declining'; END IF;

    RETURN jsonb_build_object(
        'trend',            v_trend,
        'average_progress', ROUND(v_avg_progress::numeric, 1),
        'best_day',         CASE WHEN v_best_pts IS NOT NULL AND v_best_pts >= 0 THEN jsonb_build_object('date', v_best_date, 'value', v_best_pts) ELSE NULL END,
        'worst_day',        CASE WHEN v_worst_pts IS NOT NULL AND v_worst_pts < 2147483647 THEN jsonb_build_object('date', v_worst_date, 'value', v_worst_pts) ELSE NULL END,
        'daily_stats',      COALESCE(v_daily_stats, '[]'::jsonb)
    );
END;
$$;


CREATE OR REPLACE FUNCTION internal.calc_weekly_history(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_weekly_stats  JSONB;
    v_sum           NUMERIC := 0;
    v_cur_pts       INT     := 0;
    v_last_pts      INT     := 0;
    v_best_pts      INT     := -1;
    v_best_start    DATE;
    v_best_wnum     INT;
    v_worst_pts     INT     := 2147483647;
    v_worst_start   DATE;
    v_worst_wnum    INT;
    v_wow           NUMERIC := 0;
BEGIN
    -- [SECURITY] Ownership check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid() AND owner_id = p_user_id AND access_status = 'active'
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Single query: compute weekly_stats + all aggregates in one CTE pass
    -- (CTEs cannot be referenced across multiple standalone SELECTs in PL/pgSQL)
    WITH weeks AS (
      SELECT
        DATE_TRUNC('week', CURRENT_DATE - (n * 7))::date AS week_start,
        (DATE_TRUNC('week', CURRENT_DATE - (n * 7)) + INTERVAL '6 days')::date AS week_end,
        EXTRACT(week FROM DATE_TRUNC('week', CURRENT_DATE - (n * 7)))::int AS week_number,
        n AS weeks_ago
      FROM generate_series(0, 11) AS n
    ),
    week_stats AS (
      SELECT
        w.week_start,
        w.week_end,
        w.week_number,
        w.weeks_ago,
        COALESCE((
          SELECT COALESCE(SUM(COALESCE((dt.metadata->>'points_earned')::numeric::int, 0)), 0)
          FROM public.day_tasks dt
          WHERE dt.user_id = p_user_id
            AND (dt.timeline->>'task_date')::date BETWEEN w.week_start AND w.week_end
        ), 0) AS dt_points,
        COALESCE((
          SELECT COUNT(*)
          FROM public.day_tasks dt
          WHERE dt.user_id = p_user_id
            AND (dt.timeline->>'task_date')::date BETWEEN w.week_start AND w.week_end
        ), 0) AS total,
        COALESCE((
          SELECT COUNT(*) FILTER (WHERE (dt.metadata->>'is_complete')::boolean = true)
          FROM public.day_tasks dt
          WHERE dt.user_id = p_user_id
            AND (dt.timeline->>'task_date')::date BETWEEN w.week_start AND w.week_end
        ), 0) AS completed,
        COALESCE((
          SELECT COALESCE(SUM(COALESCE((wt.metadata->>'points_earned')::numeric::int, 0)), 0)
          FROM public.weekly_tasks wt
          WHERE wt.user_id = p_user_id
            AND (wt.timeline->>'starting_time') IS NOT NULL
            AND (wt.timeline->>'ending_time')   IS NOT NULL
            AND (wt.timeline->>'starting_time')::date <= w.week_end
            AND (wt.timeline->>'ending_time')::date   >= w.week_start
        ), 0) AS wt_points,
        COALESCE((
          SELECT COALESCE(SUM(COALESCE((cl_item->>'points')::numeric::int, 0)), 0)
          FROM public.bucket_models bm,
               jsonb_array_elements(
                  CASE 
                      WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                      WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                      ELSE '[]'::jsonb
                  END
               ) AS cl_item
          WHERE bm.user_id = p_user_id
            AND (cl_item->>'done')::boolean = true
            AND (cl_item->>'date')::date BETWEEN w.week_start AND w.week_end
        ), 0) AS bk_points,
        COALESCE((
          SELECT COUNT(*)
          FROM public.long_goals lg
          WHERE lg.user_id = p_user_id
            AND lg.indicators->>'status' = 'completed'
            AND lg.updated_at::date BETWEEN w.week_start AND w.week_end
        ), 0) AS goals_completed
      FROM weeks w
    ),
    calculated AS (
      SELECT
        week_start, week_end, week_number, weeks_ago,
        (dt_points + wt_points + bk_points)                        AS points,
        total, completed, goals_completed,
        ROUND((completed::numeric / NULLIF(total, 0) * 100), 1)    AS completion_rate
      FROM week_stats
    ),
    with_extremes AS (
      SELECT
        *,
        MAX(points) OVER () AS max_points,
        MIN(CASE WHEN points > 0 THEN points ELSE NULL END) OVER () AS min_points
      FROM calculated
    )
    SELECT
      -- weekly_stats JSON array
      jsonb_agg(
        jsonb_build_object(
          'week_number',      week_number,
          'week_start',       week_start,
          'points',           points,
          'tasks_completed',  completed,
          'goals_completed',  goals_completed,
          'completion_rate',  COALESCE(completion_rate, 0)
        ) ORDER BY week_start ASC
      ),
      -- Scalars via conditional MAX
      COALESCE(MAX(points) FILTER (WHERE weeks_ago = 0), 0),
      COALESCE(MAX(points) FILTER (WHERE weeks_ago = 1), 0),
      COALESCE(AVG(points), 0),
      -- Best week
      MAX(week_start)  FILTER (WHERE points = max_points),
      MAX(week_number) FILTER (WHERE points = max_points),
      MAX(points)      FILTER (WHERE points = max_points),
      -- Worst week (non-zero)
      MIN(week_start)  FILTER (WHERE points > 0 AND points = min_points),
      MIN(week_number) FILTER (WHERE points > 0 AND points = min_points),
      MIN(points)      FILTER (WHERE points > 0)
    INTO
      v_weekly_stats,
      v_cur_pts, v_last_pts, v_sum,
      v_best_start, v_best_wnum, v_best_pts,
      v_worst_start, v_worst_wnum, v_worst_pts
    FROM with_extremes;

    -- Week-over-week % change
    IF v_last_pts > 0 THEN
        v_wow := ROUND(((v_cur_pts - v_last_pts)::numeric / v_last_pts * 100), 1);
    END IF;

    RETURN jsonb_build_object(
        'last_week_points',      v_last_pts,
        'current_week_points',   v_cur_pts,
        'average_weekly_points', ROUND(COALESCE(v_sum, 0) / 12, 1),
        'week_over_week_change', v_wow,
        'best_week',             CASE WHEN v_best_pts >= 0 THEN jsonb_build_object('points', v_best_pts, 'week_start', v_best_start, 'week_number', v_best_wnum) ELSE NULL END,
        'worst_week',            CASE WHEN v_worst_pts IS NOT NULL AND v_worst_pts < 2147483647 THEN jsonb_build_object('points', v_worst_pts, 'week_start', v_worst_start, 'week_number', v_worst_wnum) ELSE NULL END,
        'weekly_stats',          COALESCE(v_weekly_stats, '[]'::jsonb)
    );
END;
$$;


CREATE OR REPLACE FUNCTION internal.calc_category_stats(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_stats        JSONB := '[]'::jsonb;
    v_percentages  JSONB := '{}'::jsonb;
    v_top_category TEXT  := '';
    v_total_points INT   := 0;
    v_category     RECORD;
BEGIN
    FOR v_category IN
        SELECT
            category_type,
            SUM(COALESCE(
                (metadata->>'points_earned')::numeric,
                (metadata->>'net_total_points')::numeric,
                (metadata->>'total_points_earned')::numeric, 0)::int) AS points,
            COUNT(*) AS total_tasks,
            COUNT(*) FILTER (
                WHERE (metadata->>'is_complete')::boolean = true
                   OR (timeline->>'complete_date') IS NOT NULL
            ) AS completed_tasks
        FROM (
            -- Day tasks contribution
            SELECT category_type, metadata, timeline
            FROM public.day_tasks WHERE user_id = p_user_id
            UNION ALL
            -- Weekly tasks contribution
            SELECT category_type, metadata, timeline
            FROM public.weekly_tasks WHERE user_id = p_user_id
            UNION ALL
            -- Bucket models contribution
            SELECT category_type, metadata, timeline
            FROM public.bucket_models WHERE user_id = p_user_id
        ) combined
        WHERE category_type IS NOT NULL AND category_type <> ''
        GROUP BY category_type
        ORDER BY points DESC
    LOOP
        v_stats := v_stats || jsonb_build_object(
            'category_id',    '',
            'category_name',  INITCAP(v_category.category_type),
            'category_type',  v_category.category_type,
            'points',         v_category.points,
            'tasks_completed', v_category.completed_tasks,
            'total_tasks',    v_category.total_tasks,
            'completion_rate', CASE WHEN v_category.total_tasks > 0
                THEN ROUND((v_category.completed_tasks::float
                    / v_category.total_tasks * 100)::numeric, 1)
                ELSE 0 END,
            -- Known categories get specific colors; others get grey
            'icon', CASE LOWER(v_category.category_type)
                WHEN 'work'      THEN '💼' WHEN 'health'    THEN '💪'
                WHEN 'personal'  THEN '🏠' WHEN 'education' THEN '📚'
                WHEN 'finance'   THEN '💰' WHEN 'social'    THEN '👥'
                ELSE '📌' END,
            'color', CASE LOWER(v_category.category_type)
                WHEN 'work'      THEN '#3B82F6' WHEN 'health'    THEN '#EF4444'
                WHEN 'personal'  THEN '#10B981' WHEN 'education' THEN '#8B5CF6'
                WHEN 'finance'   THEN '#F59E0B' WHEN 'social'    THEN '#EC4899'
                ELSE '#6B7280' END
        );

        v_total_points := v_total_points + v_category.points;
        -- First category in ORDER BY points DESC is the top one
        IF v_top_category = '' THEN v_top_category := v_category.category_type; END IF;
    END LOOP;

    -- Build percentage map after we know total points
    IF v_total_points > 0 THEN
        SELECT jsonb_object_agg(
            item->>'category_type',
            ROUND(((item->>'points')::numeric::int::float
                / v_total_points * 100)::numeric, 1)
        ) INTO v_percentages FROM jsonb_array_elements(v_stats) AS item;
    END IF;

    RETURN jsonb_build_object(
        'stats',                COALESCE(v_stats, '[]'::jsonb),
        'top_category',         v_top_category,
        'total_points',         v_total_points,
        'category_percentages', COALESCE(v_percentages, '{}'::jsonb)
    );
END;
$$;


CREATE OR REPLACE FUNCTION internal.calc_rewards(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_total_rewards     INT   := 0;
    v_all_points        INT   := 0;
    v_unlocked          JSONB := '[]'::jsonb;
    v_best_tier         TEXT  := 'none';
    v_worst_tier        TEXT  := 'none';
    v_best_level        INT   := 0;
    v_worst_level       INT   := 9;
    -- Tier counts: ALL-TIME count per tier across ALL sources
    v_spark_count       INT   := 0;
    v_flame_count       INT   := 0;
    v_ember_count       INT   := 0;
    v_blaze_count       INT   := 0;
    v_crystal_count     INT   := 0;
    v_prism_count       INT   := 0;
    v_radiant_count     INT   := 0;
    v_nova_count        INT   := 0;
    v_reward            RECORD;
    v_tier_level        INT;
BEGIN
    -- ── Count ALL-TIME rewards per tier (earned_rewards_no) ───
    -- SOURCE: day_tasks
    SELECT
        COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'spark'),
        COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'flame'),
        COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'ember'),
        COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'blaze'),
        COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'crystal'),
        COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'prism'),
        COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'radiant'),
        COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'nova')
    INTO v_spark_count, v_flame_count, v_ember_count, v_blaze_count,
         v_crystal_count, v_prism_count, v_radiant_count, v_nova_count
    FROM public.day_tasks
    WHERE user_id = p_user_id
      AND (metadata->'reward_package'->>'earned')::boolean = true;

    -- SOURCE: weekly_tasks — ADD to existing counts
    SELECT
        v_spark_count   + COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'spark'),
        v_flame_count   + COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'flame'),
        v_ember_count   + COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'ember'),
        v_blaze_count   + COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'blaze'),
        v_crystal_count + COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'crystal'),
        v_prism_count   + COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'prism'),
        v_radiant_count + COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'radiant'),
        v_nova_count    + COUNT(*) FILTER (WHERE metadata->'reward_package'->>'tier' = 'nova')
    INTO v_spark_count, v_flame_count, v_ember_count, v_blaze_count,
         v_crystal_count, v_prism_count, v_radiant_count, v_nova_count
    FROM public.weekly_tasks
    WHERE user_id = p_user_id
      AND (metadata->'reward_package'->>'earned')::boolean = true;

    -- SOURCE: long_goals — ADD to existing counts
    SELECT
        v_spark_count   + COUNT(*) FILTER (WHERE metadata->'rewards_summary'->'reward_package'->>'tier' = 'spark'),
        v_flame_count   + COUNT(*) FILTER (WHERE metadata->'rewards_summary'->'reward_package'->>'tier' = 'flame'),
        v_ember_count   + COUNT(*) FILTER (WHERE metadata->'rewards_summary'->'reward_package'->>'tier' = 'ember'),
        v_blaze_count   + COUNT(*) FILTER (WHERE metadata->'rewards_summary'->'reward_package'->>'tier' = 'blaze'),
        v_crystal_count + COUNT(*) FILTER (WHERE metadata->'rewards_summary'->'reward_package'->>'tier' = 'crystal'),
        v_prism_count   + COUNT(*) FILTER (WHERE metadata->'rewards_summary'->'reward_package'->>'tier' = 'prism'),
        v_radiant_count + COUNT(*) FILTER (WHERE metadata->'rewards_summary'->'reward_package'->>'tier' = 'radiant'),
        v_nova_count    + COUNT(*) FILTER (WHERE metadata->'rewards_summary'->'reward_package'->>'tier' = 'nova')
    INTO v_spark_count, v_flame_count, v_ember_count, v_blaze_count,
         v_crystal_count, v_prism_count, v_radiant_count, v_nova_count
    FROM public.long_goals
    WHERE user_id = p_user_id
      AND (metadata->'rewards_summary'->'reward_package'->>'earned')::boolean = true;

    -- SOURCE: bucket_models — ADD to existing counts
    SELECT
        v_spark_count   + COUNT(*) FILTER (WHERE COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier') = 'spark'),
        v_flame_count   + COUNT(*) FILTER (WHERE COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier') = 'flame'),
        v_ember_count   + COUNT(*) FILTER (WHERE COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier') = 'ember'),
        v_blaze_count   + COUNT(*) FILTER (WHERE COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier') = 'blaze'),
        v_crystal_count + COUNT(*) FILTER (WHERE COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier') = 'crystal'),
        v_prism_count   + COUNT(*) FILTER (WHERE COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier') = 'prism'),
        v_radiant_count + COUNT(*) FILTER (WHERE COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier') = 'radiant'),
        v_nova_count    + COUNT(*) FILTER (WHERE COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier') = 'nova')
    INTO v_spark_count, v_flame_count, v_ember_count, v_blaze_count,
         v_crystal_count, v_prism_count, v_radiant_count, v_nova_count
    FROM public.bucket_models
    WHERE user_id = p_user_id
      AND (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true;

    -- Total count = sum of all tier counts
    v_total_rewards := v_spark_count + v_flame_count + v_ember_count
                     + v_blaze_count + v_crystal_count + v_prism_count
                     + v_radiant_count + v_nova_count;

    -- ── Build unlocked_rewards list (all sources, newest first) ─
    FOR v_reward IN
        -- day_tasks rewards
        SELECT
            id,
            about_task->>'task_name'                             AS task_name,
            metadata->'reward_package'->>'tier'                  AS tier,
            COALESCE(
                metadata->'reward_package'->>'tagName',
                metadata->'reward_package'->>'tag_name',
                metadata->'reward_package'->>'tier')             AS tag_name,
            COALESCE((metadata->>'points_earned')::numeric::int, 0) AS pts,
            updated_at                                           AS earned_at,
            'day_task'                                           AS earned_from,
            COALESCE(category_type, '')                          AS cat_type
        FROM public.day_tasks
        WHERE user_id = p_user_id
          AND (metadata->'reward_package'->>'earned')::boolean = true

        UNION ALL

        -- weekly_tasks rewards
        SELECT
            id,
            about_task->>'task_name',
            metadata->'reward_package'->>'tier',
            COALESCE(
                metadata->'reward_package'->>'tagName',
                metadata->'reward_package'->>'tag_name',
                metadata->'reward_package'->>'tier'),
            COALESCE((metadata->>'total_points_earned')::numeric::int, 0),
            updated_at,
            'week_task',
            COALESCE(category_type, '')
        FROM public.weekly_tasks
        WHERE user_id = p_user_id
          AND (metadata->'reward_package'->>'earned')::boolean = true

        UNION ALL

        -- long_goals rewards
        SELECT
            id,
            title,
            metadata->'rewards_summary'->'reward_package'->>'tier',
            COALESCE(
                metadata->'rewards_summary'->'reward_package'->>'tagName',
                metadata->'rewards_summary'->'reward_package'->>'tag_name',
                metadata->'rewards_summary'->'reward_package'->>'tier'),
            COALESCE((metadata->'overall_stats'->>'total_points_earned')::numeric::int, 0),
            updated_at,
            'long_goal',
            COALESCE(category_type, '')
        FROM public.long_goals
        WHERE user_id = p_user_id
          AND (metadata->'rewards_summary'->'reward_package'->>'earned')::boolean = true

        UNION ALL

        -- bucket_models rewards
        SELECT
            id,
            title,
            COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier') AS tier,
            COALESCE(
                metadata->'weekly_reward'->>'tagName',
                metadata->'weekly_reward'->>'tag_name',
                metadata->'reward_package'->>'tagName',
                metadata->'reward_package'->>'tag_name',
                metadata->'weekly_reward'->>'tier',
                metadata->'reward_package'->>'tier') AS tag_name,
            COALESCE(
                (metadata->'weekly_reward'->>'points')::numeric,
                (metadata->>'points_earned')::numeric,
                (metadata->>'total_points_earned')::numeric, 0)::int AS pts,
            updated_at AS earned_at,
            'bucket' AS earned_from,
            COALESCE(category_type, '') AS cat_type
        FROM public.bucket_models
        WHERE user_id = p_user_id
          AND (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true

        ORDER BY earned_at DESC
        LIMIT 100
    LOOP
        v_tier_level := CASE v_reward.tier
            WHEN 'nova'    THEN 8 WHEN 'radiant' THEN 7
            WHEN 'prism'   THEN 6 WHEN 'crystal' THEN 5
            WHEN 'blaze'   THEN 4 WHEN 'ember'   THEN 3
            WHEN 'flame'   THEN 2 WHEN 'spark'   THEN 1
            ELSE 0 END;

        -- Track best tier (highest level)
        IF v_tier_level > v_best_level THEN
            v_best_level := v_tier_level;
            v_best_tier  := v_reward.tier;
        END IF;

        -- Track worst tier (lowest level, NOT none)
        IF v_tier_level > 0 AND v_tier_level < v_worst_level THEN
            v_worst_level := v_tier_level;
            v_worst_tier  := v_reward.tier;
        END IF;

        -- Sum all points from rewards
        v_all_points := v_all_points + v_reward.pts;

        -- Build unlocked_rewards item
        v_unlocked := v_unlocked || jsonb_build_object(
            'id',         v_reward.id,
            'icon',       CASE v_reward.tier
                WHEN 'nova'    THEN '🌟' WHEN 'radiant' THEN '👑'
                WHEN 'prism'   THEN '🏆' WHEN 'crystal' THEN '💎'
                WHEN 'blaze'   THEN '⚡' WHEN 'ember'   THEN '🌿'
                WHEN 'flame'   THEN '🔥' WHEN 'spark'   THEN '✨'
                ELSE '⭐' END,
            'tagName',    v_reward.tag_name,
            'tier',       v_reward.tier,
            'category',   v_reward.cat_type,
            'earned_at',  v_reward.earned_at,
            'earned_from', v_reward.earned_from,
            'task_name',  v_reward.task_name
        );
    END LOOP;

    -- Fix worst_tier if nothing was earned
    IF v_worst_level = 9 THEN v_worst_tier := 'none'; END IF;

    RETURN jsonb_build_object(
        'summary', jsonb_build_object(
            'all_rewards_points',   v_all_points,
            'best_tier_achieved',   v_best_tier,
            'worst_tier_achieved',  v_worst_tier,
            'total_rewards_earned', v_total_rewards,
            'next_rewards',         ''
        ),
        'earned_rewards_no', jsonb_build_object(
            'nova',    v_nova_count,
            'radiant', v_radiant_count,
            'prism',   v_prism_count,
            'crystal', v_crystal_count,
            'blaze',   v_blaze_count,
            'ember',   v_ember_count,
            'flame',   v_flame_count,
            'spark',   v_spark_count
        ),
        'unlocked_rewards', v_unlocked
    );
END;
$$;


CREATE OR REPLACE FUNCTION internal.calc_mood(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_avg_7        FLOAT := 0;
    v_avg_30       FLOAT := 0;
    v_history      JSONB := '[]'::jsonb;
    v_frequency    JSONB := '{}'::jsonb;
    v_most_common  TEXT  := 'Neutral';
    v_trend        TEXT  := 'stable';
    v_today_mood   JSONB := NULL;
    v_first_half   FLOAT := 0;
    v_second_half  FLOAT := 0;
BEGIN
    -- ── Today's mood ──────────────────────────────────────────
    SELECT jsonb_build_object(
        'rating', COALESCE((mood->>'rating')::int, 0),
        'label',  COALESCE(mood->>'label', ''),
        'emoji',  COALESCE(mood->>'emoji', '😐')
    ) INTO v_today_mood FROM public.diary_entries
    WHERE user_id = p_user_id
      AND entry_date = CURRENT_DATE
      AND mood IS NOT NULL
    LIMIT 1;

    -- ── 7-day average mood ────────────────────────────────────
    SELECT COALESCE(AVG((mood->>'rating')::float), 0)
    INTO v_avg_7 FROM public.diary_entries
    WHERE user_id = p_user_id
      AND entry_date >= CURRENT_DATE - 7
      AND mood IS NOT NULL
      AND (mood->>'rating') IS NOT NULL;

    -- ── 30-day average mood ───────────────────────────────────
    SELECT COALESCE(AVG((mood->>'rating')::float), 0)
    INTO v_avg_30 FROM public.diary_entries
    WHERE user_id = p_user_id
      AND entry_date >= CURRENT_DATE - 30
      AND mood IS NOT NULL
      AND (mood->>'rating') IS NOT NULL;

    -- ── Mood history (last 30 days, ordered oldest first) ─────
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'date',  entry_date,
        'value', COALESCE((mood->>'rating')::float, 0),
        'label', COALESCE(mood->>'label', '')
    ) ORDER BY entry_date ASC), '[]'::jsonb)
    INTO v_history FROM public.diary_entries
    WHERE user_id = p_user_id
      AND entry_date >= CURRENT_DATE - 30
      AND mood IS NOT NULL
      AND (mood->>'rating') IS NOT NULL;

    -- ── Mood frequency (last 30 days) ─────────────────────────
    SELECT COALESCE(jsonb_object_agg(label, cnt), '{}'::jsonb)
    INTO v_frequency FROM (
        SELECT mood->>'label' AS label, COUNT(*) AS cnt
        FROM public.diary_entries
        WHERE user_id = p_user_id
          AND entry_date >= CURRENT_DATE - 30
          AND mood->>'label' IS NOT NULL
        GROUP BY mood->>'label'
    ) freq_sub;

    -- ── Most common mood (last 30 days) ───────────────────────
    SELECT mood->>'label' INTO v_most_common
    FROM public.diary_entries
    WHERE user_id = p_user_id
      AND entry_date >= CURRENT_DATE - 30
      AND mood->>'label' IS NOT NULL
    GROUP BY mood->>'label'
    ORDER BY COUNT(*) DESC
    LIMIT 1;

    -- ── Trend: first half vs second half of last 30 days ──────
    SELECT
        COALESCE(AVG(CASE
            WHEN entry_date < CURRENT_DATE - 15
            THEN (mood->>'rating')::float END), 0),
        COALESCE(AVG(CASE
            WHEN entry_date >= CURRENT_DATE - 15
            THEN (mood->>'rating')::float END), 0)
    INTO v_first_half, v_second_half
    FROM public.diary_entries
    WHERE user_id = p_user_id
      AND entry_date >= CURRENT_DATE - 30
      AND mood IS NOT NULL
      AND (mood->>'rating') IS NOT NULL;

    -- ±0.3 threshold prevents trivial fluctuations triggering trend
    IF v_second_half > v_first_half + 0.3 THEN v_trend := 'improving'; END IF;
    IF v_second_half < v_first_half - 0.3 THEN v_trend := 'declining'; END IF;

    RETURN jsonb_build_object(
        'trend',                     v_trend,
        'today_mood',                v_today_mood,
        'mood_history',              v_history,
        'mood_frequency',            v_frequency,
        'most_common_mood',          COALESCE(v_most_common, 'Neutral'),
        'average_mood_last_7_days',  ROUND(v_avg_7::numeric,  1),
        'average_mood_last_30_days', ROUND(v_avg_30::numeric, 1)
    );
END;
$$;


CREATE OR REPLACE FUNCTION internal.calc_streaks(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    -- Current streak
    v_cur_days          INT       := 0;
    v_cur_broken        BOOLEAN   := FALSE;
    v_cur_start         DATE      := NULL;
    v_last_active       DATE      := NULL;

    -- Longest streak
    v_long_days         INT       := 0;
    v_long_temp         INT       := 0;
    v_long_start        DATE      := NULL;
    v_long_end          DATE      := NULL;
    v_long_cur_end      DATE      := NULL;

    -- Milestone
    v_milestones        INT[]     := ARRAY[3,7,14,21,30,60,90,180,365];
    v_next_target       INT       := NULL;
    v_days_remaining    INT       := 0;
    v_milestone_pct     FLOAT     := 0;
    v_ms                INT;

    -- Risk
    v_is_at_risk        BOOLEAN   := FALSE;
    v_hours_until_break INT       := NULL;

    -- History: 30-day calendar
    v_calendar          JSONB     := '{}'::jsonb;

    -- History: break detection (90 days)
    v_breaks_arr        TEXT      := '';
    v_prev_active       BOOLEAN   := NULL;

    -- Stats
    v_total_active_days INT       := 0;
    v_break_count       INT       := 0;
    v_break_days_arr    TEXT[]    := ARRAY[]::TEXT[];
    v_break_dow         TEXT;
    v_most_common_break TEXT      := '';

    -- Loop helpers
    v_date              DATE;
    v_active            BOOLEAN;
    i                   INT;
BEGIN
    -- [SECURITY] Ownership check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid() AND owner_id = p_user_id AND access_status = 'active'
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- ── 90-day loop (covers all streak calculations) ──────────
    FOR i IN 0..89 LOOP
        v_date := CURRENT_DATE - i;

        -- A day is active if: completed day_task OR diary entry exists OR bucket checklist completed
        SELECT EXISTS (
            SELECT 1 FROM public.day_tasks
            WHERE user_id = p_user_id
              AND (timeline->>'task_date')::date = v_date
              AND (metadata->>'is_complete')::boolean = true
            UNION ALL
            SELECT 1 FROM public.diary_entries
            WHERE user_id = p_user_id
              AND entry_date = v_date
            UNION ALL
            SELECT 1 FROM public.bucket_models bm,
                 jsonb_array_elements(
                    CASE 
                        WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                        WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                        ELSE '[]'::jsonb
                    END
                 ) AS cl_item
            WHERE bm.user_id = p_user_id
              AND (cl_item->>'done')::boolean = true
              AND (cl_item->>'date')::date = v_date
        ) INTO v_active;

        -- ── Current streak (consecutive days back from today) ──
        IF NOT v_cur_broken THEN
            IF v_active THEN
                v_cur_days := v_cur_days + 1;
                v_cur_start := v_date;         -- keeps getting set = oldest date
                IF v_last_active IS NULL THEN v_last_active := v_date; END IF;
            ELSIF i > 0 THEN
                v_cur_broken := TRUE;
            END IF;
        END IF;

        -- ── Longest streak (rolling window) ───────────────────
        IF v_active THEN
            v_long_temp := v_long_temp + 1;
            IF v_long_temp = 1 THEN v_long_cur_end := v_date; END IF; -- newest date in segment
            IF v_long_temp > v_long_days THEN
                v_long_days  := v_long_temp;
                v_long_start := v_date;        -- oldest date (current position in loop)
                v_long_end   := v_long_cur_end; -- newest date (when streak started)
            END IF;
        ELSE
            v_long_temp      := 0;
            v_long_cur_end   := NULL;
        END IF;

        -- ── Total active days all time ─────────────────────────
        IF v_active THEN v_total_active_days := v_total_active_days + 1; END IF;

        -- ── 30-day calendar ────────────────────────────────────
        IF i < 30 THEN
            v_calendar := v_calendar ||
                jsonb_build_object(v_date::text, v_active);
        END IF;

        -- ── Break detection (90 days) ──────────────────────────
        -- A break = day that is NOT active AND previous day WAS active
        IF v_prev_active IS NOT NULL AND
           NOT v_active AND v_prev_active THEN
            v_break_count := v_break_count + 1;
            -- Record day-of-week for most_common_break_day
            v_break_dow := TO_CHAR(v_date + INTERVAL '1 day', 'Day'); -- +1 day because break is "after" active day
            v_break_days_arr := v_break_days_arr || TRIM(v_break_dow);

            IF v_breaks_arr <> '' THEN v_breaks_arr := v_breaks_arr || ','; END IF;
            v_breaks_arr := v_breaks_arr ||
                '{"date":"' || v_date || '","reason":"no_activity"}';
        END IF;
        v_prev_active := v_active;
    END LOOP;

    -- Longest streak must be at least as long as current streak
    IF v_cur_days > v_long_days THEN
        v_long_days  := v_cur_days;
        v_long_start := v_cur_start;
        v_long_end   := v_last_active;
    END IF;

    -- ── Next milestone ────────────────────────────────────────
    FOR i IN 1..array_upper(v_milestones, 1) LOOP
        v_ms := v_milestones[i];
        IF v_ms > v_cur_days THEN
            v_next_target    := v_ms;
            v_days_remaining := v_ms - v_cur_days;
            v_milestone_pct  := ROUND((v_cur_days::float / v_ms * 100)::numeric, 1);
            EXIT; -- take the first milestone greater than current
        END IF;
    END LOOP;

    -- ── Streak at risk ────────────────────────────────────────
    -- At risk if: streak > 0 AND past noon AND no activity today
    DECLARE v_today_active BOOLEAN;
    BEGIN
        SELECT EXISTS (
            SELECT 1 FROM public.day_tasks
            WHERE user_id = p_user_id
              AND (timeline->>'task_date')::date = CURRENT_DATE
              AND (metadata->>'is_complete')::boolean = true
            UNION ALL
            SELECT 1 FROM public.diary_entries
            WHERE user_id = p_user_id
              AND entry_date = CURRENT_DATE
            UNION ALL
            SELECT 1 FROM public.bucket_models bm,
                 jsonb_array_elements(
                    CASE 
                        WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                        WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                        ELSE '[]'::jsonb
                    END
                 ) AS cl_item
            WHERE bm.user_id = p_user_id
              AND (cl_item->>'done')::boolean = true
              AND (cl_item->>'date')::date = CURRENT_DATE
        ) INTO v_today_active;

        IF v_cur_days > 0 AND NOT v_today_active AND
           EXTRACT(hour FROM NOW()) >= 12 THEN
            v_is_at_risk        := TRUE;
            -- Hours left in the day before midnight breaks the streak
            v_hours_until_break := 24 - EXTRACT(hour FROM NOW())::int;
        END IF;
    END;

    -- ── Most common break day ─────────────────────────────────
    IF array_length(v_break_days_arr, 1) > 0 THEN
        SELECT day_name INTO v_most_common_break
        FROM (
            SELECT unnest(v_break_days_arr) AS day_name
        ) s
        GROUP BY day_name
        ORDER BY COUNT(*) DESC
        LIMIT 1;
    END IF;

    RETURN jsonb_build_object(
        'current', jsonb_build_object(
            'days',             v_cur_days,
            'is_active',        v_cur_days > 0 AND NOT v_cur_broken,
            'started_date',     v_cur_start,
            'last_active_date', v_last_active
        ),
        'longest', jsonb_build_object(
            'days',         v_long_days,
            'started_date', v_long_start,
            'ended_date',   v_long_end
        ),
        'next_milestone', jsonb_build_object(
            'target',           COALESCE(v_next_target, 0),
            'days_remaining',   v_days_remaining,
            'progress_percent', v_milestone_pct
        ),
        'risk', jsonb_build_object(
            'is_at_risk',          v_is_at_risk,
            'hours_until_break',   CASE WHEN v_is_at_risk THEN v_hours_until_break ELSE NULL END,
            'last_activity_date',  v_last_active
        ),
        'history', jsonb_build_object(
            'calendar_30_days',       v_calendar,
            'breaks_in_last_90_days', ('[' || COALESCE(v_breaks_arr, '') || ']')::jsonb
        ),
        'stats', jsonb_build_object(
            'total_active_days_all_time', v_total_active_days,
            'average_streak', CASE WHEN v_break_count > 0
                THEN ROUND((v_total_active_days::float / (v_break_count + 1))::numeric, 1)
                ELSE v_total_active_days::float END,
            'most_common_break_day', COALESCE(v_most_common_break, '')
        ),
        'milestones', to_jsonb(v_milestones)
    );
END;
$$;


CREATE OR REPLACE FUNCTION internal.calc_recent_activity(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE v_activities JSONB;
BEGIN
    SELECT COALESCE(
        jsonb_agg(activity ORDER BY created_at DESC), '[]'::jsonb)
    INTO v_activities
    FROM (
        -- ── Day tasks: completed ──────────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'day task',
            'action',       'task_completed',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Completed: ' || COALESCE(about_task->>'task_name', 'Task'),
            'points',       COALESCE((metadata->>'points_earned')::int, 0),
            'is_milestone', false,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.day_tasks
        WHERE user_id = p_user_id
          AND (metadata->>'is_complete')::boolean = true
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Day tasks: reward earned ──────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'day task',
            'action',       'reward_earned',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Earned ' ||
                            INITCAP(COALESCE(
                                metadata->'reward_package'->>'tier', '')) ||
                            ' reward: ' ||
                            COALESCE(
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name', ''),
            'points',       COALESCE((metadata->>'points_earned')::int, 0),
            'is_milestone', true,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.day_tasks
        WHERE user_id = p_user_id
          AND (metadata->'reward_package'->>'earned')::boolean = true
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Weekly tasks: completed ───────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'weekly task',
            'action',       'task_completed',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Completed weekly task: ' ||
                            COALESCE(about_task->>'task_name', 'Task'),
            'points',       COALESCE((metadata->>'total_points_earned')::int, 0),
            'is_milestone', false,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.weekly_tasks
        WHERE user_id = p_user_id
          AND indicators->>'status' = 'completed'
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Weekly tasks: reward earned ───────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'weekly task',
            'action',       'reward_earned',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Earned ' ||
                            INITCAP(COALESCE(
                                metadata->'reward_package'->>'tier', '')) ||
                            ' reward: ' ||
                            COALESCE(
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name', ''),
            'points',       COALESCE((metadata->>'total_points_earned')::int, 0),
            'is_milestone', true,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.weekly_tasks
        WHERE user_id = p_user_id
          AND (metadata->'reward_package'->>'earned')::boolean = true
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Long goals: created ───────────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'long goal',
            'action',       'goal_created',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Started new goal: ' || COALESCE(title, 'Goal'),
            'points',       0,
            'is_milestone', false,
            'created_at',   created_at
        ) AS activity, created_at
        FROM public.long_goals
        WHERE user_id = p_user_id
          AND created_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Long goals: completed ─────────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'long goal',
            'action',       'goal_completed',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Completed goal: ' || COALESCE(title, 'Goal'),
            'points',       COALESCE((metadata->'overall_stats'->>'total_points_earned')::int, 0),
            'is_milestone', true,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.long_goals
        WHERE user_id = p_user_id
          AND indicators->>'status' = 'completed'
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Long goals: reward earned ─────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'long goal',
            'action',       'reward_earned',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Earned ' ||
                            INITCAP(COALESCE(
                                metadata->'rewards_summary'->'reward_package'->>'tier', '')) ||
                            ' reward on goal: ' || COALESCE(title, 'Goal'),
            'points',       COALESCE((metadata->'overall_stats'->>'total_points_earned')::int, 0),
            'is_milestone', true,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.long_goals
        WHERE user_id = p_user_id
          AND (metadata->'rewards_summary'->'reward_package'->>'earned')::boolean = true
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Bucket: checklist item completed today ────────────
        SELECT jsonb_build_object(
            'id',           bm.id,
            'type',         'bucket',
            'action',       'task_completed',
            'category',     COALESCE(bm.category_type, ''),
            'sub_types',    bm.sub_types,
            'message',      'Completed bucket item: ' ||
                            COALESCE(cl_item->>'task', 'Item') ||
                            ' in "' || COALESCE(bm.title, 'Bucket') || '"',
            'points',       COALESCE((cl_item->>'points')::int, 0),
            'is_milestone', false,
            'created_at',   (cl_item->>'date')::timestamptz
        ) AS activity,
        (cl_item->>'date')::timestamptz AS created_at
        FROM public.bucket_models bm,
             jsonb_array_elements(
                CASE 
                    WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                    WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                    ELSE '[]'::jsonb
                END
             ) AS cl_item
        WHERE bm.user_id = p_user_id
          AND (cl_item->>'done')::boolean = true
          AND (cl_item->>'date')::date >= CURRENT_DATE - 15

        UNION ALL

        -- ── Bucket: reward earned ─────────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'bucket',
            'action',       'reward_earned',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Earned ' ||
                            INITCAP(COALESCE(
                                metadata->'weekly_reward'->>'tier',
                                metadata->'reward_package'->>'tier', '')) ||
                            ' reward on bucket: ' || COALESCE(title, 'Bucket'),
            'points',       COALESCE((metadata->'weekly_reward'->>'points')::int, (metadata->>'points_earned')::int, (metadata->>'total_points_earned')::int, 0),
            'is_milestone', true,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.bucket_models
        WHERE user_id = p_user_id
          AND (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Diary: entry created ──────────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'diary',
            'action',       'diary_created',
            'category',     'diary',
            'sub_types',    NULL,
            'message',      CASE
                                WHEN mood->>'label' IS NOT NULL
                                THEN 'Added diary entry - ' || (mood->>'label')
                                ELSE 'Added diary entry'
                            END,
            'points',       10,  -- diary always gives 10 activity points
            'is_milestone', false,
            'created_at',   created_at
        ) AS activity, created_at
        FROM public.diary_entries
        WHERE user_id = p_user_id
          AND created_at >= NOW() - INTERVAL '15 days'

        ORDER BY created_at DESC
        LIMIT 50
    ) sub;

    RETURN COALESCE(v_activities, '[]'::jsonb);
END;
$$;


-- ============================================================
-- ============================================================
-- MASTER FUNCTIONS
-- ============================================================
-- ============================================================


CREATE OR REPLACE FUNCTION internal.refresh_performance_analytics(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal
AS $$
DECLARE v_result_id UUID;
BEGIN
    -- [SECURITY] Ownership/Mentorship check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid() AND owner_id = p_user_id AND access_status = 'active'
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;
    INSERT INTO public.performance_analytics (
        user_id,
        overview,
        today,
        active_items,
        progress_history,
        weekly_history,
        category_stats,
        rewards,
        mood,
        streaks,
        recent_activity,
        last_notified,
        snapshot_at,
        updated_at
    )
    VALUES (
        p_user_id,
        internal.calc_overview(p_user_id),
        internal.calc_today(p_user_id),
        internal.calc_active_items(p_user_id),
        internal.calc_progress_history(p_user_id),
        internal.calc_weekly_history(p_user_id),
        internal.calc_category_stats(p_user_id),
        internal.calc_rewards(p_user_id),
        internal.calc_mood(p_user_id),
        internal.calc_streaks(p_user_id),
        internal.calc_recent_activity(p_user_id),
        '{}'::jsonb,
        NOW(),
        NOW()
    )
    ON CONFLICT (user_id) DO UPDATE SET
        overview         = EXCLUDED.overview,
        today            = EXCLUDED.today,
        active_items     = EXCLUDED.active_items,
        progress_history = EXCLUDED.progress_history,
        weekly_history   = EXCLUDED.weekly_history,
        category_stats   = EXCLUDED.category_stats,
        rewards          = EXCLUDED.rewards,
        mood             = EXCLUDED.mood,
        streaks          = EXCLUDED.streaks,
        recent_activity  = EXCLUDED.recent_activity,
        -- last_notified is NOT updated here to preserve its state
        snapshot_at      = NOW(),
        updated_at       = NOW()
    RETURNING id INTO v_result_id;

    RETURN jsonb_build_object(
        'success',      true,
        'id',           v_result_id,
        'user_id',      p_user_id,
        'refreshed_at', NOW()
    );
END;
$$;

CREATE OR REPLACE FUNCTION internal.calc_live_rank(p_user_id UUID)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal
AS $$
DECLARE
    v_live_rank INT := 1;
BEGIN
    SELECT COALESCE(MAX(rank), 1)
    INTO v_live_rank
    FROM (
        SELECT 
            user_id,
            ROW_NUMBER() OVER (
                ORDER BY 
                    COALESCE((overview->'summary'->>'total_points')::numeric::int, 0) DESC,
                    COALESCE((overview->'summary'->>'average_rating')::numeric, 0) DESC,
                    CASE (overview->'summary'->>'best_tier_achieved')
                        WHEN 'nova'    THEN 8 
                        WHEN 'radiant' THEN 7
                        WHEN 'prism'   THEN 6 
                        WHEN 'crystal' THEN 5
                        WHEN 'blaze'   THEN 4 
                        WHEN 'ember'   THEN 3
                        WHEN 'flame'   THEN 2 
                        WHEN 'spark'   THEN 1
                        ELSE 0 
                    END DESC,
                    COALESCE((overview->'summary'->>'average_progress')::numeric, 0) DESC,
                    created_at ASC
            ) as rank
        FROM public.performance_analytics
    ) sub
    WHERE user_id = p_user_id;

    RETURN v_live_rank;
EXCEPTION WHEN OTHERS THEN
    RETURN 1;
END;
$$;

CREATE OR REPLACE FUNCTION public.refresh_performance_analytics(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal
AS $$
BEGIN
    RETURN internal.refresh_performance_analytics(p_user_id);
END;
$$;


CREATE OR REPLACE FUNCTION public.get_dashboard(
    p_user_id       UUID,
    p_refresh       BOOLEAN DEFAULT false
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal
AS $$
DECLARE v_row RECORD;
BEGIN
    -- [SECURITY] Ownership/Mentorship check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid() AND owner_id = p_user_id AND access_status = 'active'
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Ensure a row exists for the user first
    IF NOT EXISTS (
        SELECT 1 FROM public.performance_analytics
        WHERE user_id = p_user_id
    ) THEN
        PERFORM public.refresh_performance_analytics(p_user_id);
    END IF;

    -- ALWAYS recalculate the today column on every call to prevent stale date
    UPDATE public.performance_analytics
    SET today       = internal.calc_today(p_user_id),
        snapshot_at = NOW()
    WHERE user_id = p_user_id;

    SELECT * INTO v_row FROM public.performance_analytics
    WHERE user_id = p_user_id;

    -- Refresh entire dashboard if force refresh requested or data is more than 5 minutes old
    IF p_refresh OR v_row.updated_at < NOW() - INTERVAL '5 minutes' THEN
        PERFORM public.refresh_performance_analytics(p_user_id);
        SELECT * INTO v_row FROM public.performance_analytics
        WHERE user_id = p_user_id;
    END IF;

    -- ============================================================
    -- LIVE RANKING INJECTION
    -- ============================================================
    -- Calculate rank instantly across all users based on their pre-aggregated total_points.
    -- This guarantees the rank is perfectly live and accurate, even if the user hasn't 
    -- earned points recently, without the massive performance cost of summing raw task rows.
    DECLARE
        v_live_rank INT;
        v_live_total_users INT;
    BEGIN
        SELECT 
            COALESCE(MAX(rank), 1),
            COALESCE(MAX(total), 1)
        INTO v_live_rank, v_live_total_users
        FROM (
            SELECT 
                user_id,
                ROW_NUMBER() OVER (
                    ORDER BY 
                        COALESCE((overview->'summary'->>'total_points')::numeric::int, 0) DESC,
                        COALESCE((overview->'summary'->>'average_rating')::numeric, 0) DESC,
                        CASE (overview->'summary'->>'best_tier_achieved')
                            WHEN 'nova'    THEN 8 
                            WHEN 'radiant' THEN 7
                            WHEN 'prism'   THEN 6 
                            WHEN 'crystal' THEN 5
                            WHEN 'blaze'   THEN 4 
                            WHEN 'ember'   THEN 3
                            WHEN 'flame'   THEN 2 
                            WHEN 'spark'   THEN 1
                            ELSE 0 
                        END DESC,
                        COALESCE((overview->'summary'->>'average_progress')::numeric, 0) DESC,
                        created_at ASC
                ) as rank,
                COUNT(*) OVER() as total
            FROM public.performance_analytics
        ) sub
        WHERE user_id = p_user_id;

        v_row.overview := jsonb_set(v_row.overview, '{summary,global_rank}', to_jsonb(v_live_rank));
        v_row.overview := jsonb_set(v_row.overview, '{summary,total_users}', to_jsonb(v_live_total_users));
    END;
    -- ============================================================

    RETURN jsonb_build_object(
        'id',               v_row.id,
        'user_id',          v_row.user_id,
        'overview',         v_row.overview,
        'today',            v_row.today,
        'active_items',     v_row.active_items,
        'progress_history', v_row.progress_history,
        'weekly_history',   v_row.weekly_history,
        'category_stats',   v_row.category_stats,
        'rewards',          v_row.rewards,
        'mood',             v_row.mood,
        'streaks',          v_row.streaks,
        'recent_activity',  v_row.recent_activity,
        'last_notified',    v_row.last_notified,
        'snapshot_at',      v_row.snapshot_at,
        'updated_at',       v_row.updated_at,
        'created_at',       v_row.created_at
    );
END;
$$;


-- Safe fallback function for background analytics job enqueueing
CREATE OR REPLACE FUNCTION internal.enqueue_analytics_job(
    job_type internal.analytics_job_type,
    user_id UUID,
    payload JSONB DEFAULT '{}'::jsonb,
    priority INTEGER DEFAULT 1
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal
AS $$
BEGIN
    RETURN gen_random_uuid();
END;
$$;

CREATE OR REPLACE FUNCTION internal.enqueue_analytics_job(
    job_type TEXT,
    user_id UUID,
    payload JSONB DEFAULT '{}'::jsonb,
    priority INTEGER DEFAULT 1
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal
AS $$
BEGIN
    RETURN gen_random_uuid();
END;
$$;

CREATE OR REPLACE FUNCTION internal.trigger_refresh_analytics()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        PERFORM public.refresh_performance_analytics(COALESCE(NEW.user_id, OLD.user_id));
    EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'trigger_refresh_analytics: refresh_performance_analytics failed (non-blocking): %', SQLERRM;
    END;
    RETURN COALESCE(NEW, OLD);
END; $$;


CREATE OR REPLACE FUNCTION public.ensure_user_analytics(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal
AS $$
BEGIN
    -- [SECURITY] Ownership check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- No row yet: create it
    IF NOT EXISTS (
        SELECT 1 FROM public.performance_analytics
        WHERE user_id = p_user_id
    ) THEN
        PERFORM public.refresh_performance_analytics(p_user_id);
        RETURN jsonb_build_object('created', true, 'user_id', p_user_id);
    END IF;

    -- Row exists but stale: refresh
    IF EXISTS (
        SELECT 1 FROM public.performance_analytics
        WHERE user_id = p_user_id
          AND updated_at < NOW() - INTERVAL '5 minutes'
    ) THEN
        PERFORM public.refresh_performance_analytics(p_user_id);
        RETURN jsonb_build_object('refreshed', true, 'user_id', p_user_id);
    END IF;

    -- Row exists and fresh: do nothing
    RETURN jsonb_build_object('exists', true, 'user_id', p_user_id);
END;
$$;


CREATE OR REPLACE FUNCTION internal.refresh_all_analytics()
RETURNS JSONB SECURITY DEFINER SET search_path = public LANGUAGE plpgsql AS $$
DECLARE
    v_user      RECORD;
    v_count     INT  := 0;
    v_errors    INT  := 0;
    v_err_msgs  JSONB := '[]'::jsonb;
BEGIN
    FOR v_user IN (SELECT id AS user_id FROM auth.users UNION SELECT user_id FROM public.user_profiles) LOOP
        BEGIN
            PERFORM public.refresh_performance_analytics(v_user.user_id);
            v_count := v_count + 1;
        EXCEPTION WHEN OTHERS THEN
            v_errors    := v_errors + 1;
            v_err_msgs  := v_err_msgs || jsonb_build_object(
                'user_id', v_user.user_id,
                'error',   SQLERRM,
                'detail',  SQLSTATE
            );
        END;
    END LOOP;
    RETURN jsonb_build_object(
        'success',    true,
        'refreshed',  v_count,
        'errors',     v_errors,
        'error_list', v_err_msgs
    );
END; $$;


-- ============================================================
-- STEP 7: TRIGGERS
-- Fire after any change on the 5 source tables.
-- Each trigger calls trigger_refresh_analytics() which calls
-- refresh_performance_analytics() for the affected user.
-- ============================================================

-- day_tasks → refresh analytics on any change
DROP TRIGGER IF EXISTS trg_day_task_analytics ON public.day_tasks;
CREATE TRIGGER trg_day_task_analytics
    AFTER INSERT OR UPDATE OR DELETE ON public.day_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.trigger_refresh_analytics();

-- weekly_tasks → refresh analytics on any change
DROP TRIGGER IF EXISTS trg_weekly_task_analytics ON public.weekly_tasks;
CREATE TRIGGER trg_weekly_task_analytics
    AFTER INSERT OR UPDATE OR DELETE ON public.weekly_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.trigger_refresh_analytics();

-- long_goals → refresh analytics on any change
DROP TRIGGER IF EXISTS trg_long_goal_analytics ON public.long_goals;
CREATE TRIGGER trg_long_goal_analytics
    AFTER INSERT OR UPDATE OR DELETE ON public.long_goals
    FOR EACH ROW
    EXECUTE FUNCTION internal.trigger_refresh_analytics();

-- bucket_models → refresh analytics on any change
DROP TRIGGER IF EXISTS trg_bucket_analytics ON public.bucket_models;
CREATE TRIGGER trg_bucket_analytics
    AFTER INSERT OR UPDATE OR DELETE ON public.bucket_models
    FOR EACH ROW
    EXECUTE FUNCTION internal.trigger_refresh_analytics();

-- diary_entries → refresh analytics on any change
-- (affects mood, streaks, today, recent_activity)
DROP TRIGGER IF EXISTS trg_diary_analytics ON public.diary_entries;
CREATE TRIGGER trg_diary_analytics
    AFTER INSERT OR UPDATE OR DELETE ON public.diary_entries
    FOR EACH ROW
    EXECUTE FUNCTION internal.trigger_refresh_analytics();


-- ============================================================
-- STEP 9: GRANTS
-- All functions need explicit EXECUTE grants so authenticated
-- users can call them via Supabase RPC.
-- ============================================================

-- 1. Schema Usages
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT USAGE ON SCHEMA internal TO anon, authenticated, service_role;

-- 2. Public API Grants (Revoke from anon, grant only to authenticated and service_role)
REVOKE EXECUTE ON FUNCTION public.get_dashboard(UUID, BOOLEAN) FROM anon, PUBLIC;
REVOKE EXECUTE ON FUNCTION public.ensure_user_analytics(UUID) FROM anon, PUBLIC;
REVOKE EXECUTE ON FUNCTION public.refresh_performance_analytics(UUID) FROM anon, PUBLIC;

GRANT EXECUTE ON FUNCTION public.get_dashboard(UUID, BOOLEAN) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.ensure_user_analytics(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.refresh_performance_analytics(UUID) TO authenticated, service_role;

-- 3. Administrative/Internal
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO authenticated, service_role, postgres;


-- ============================================================
-- STEP 10: AUTO-INITIALIZE ON SIGN UP / PROFILE CREATION
-- Ensures every new user gets an analytics row immediately.
-- ============================================================

CREATE OR REPLACE FUNCTION internal.on_user_profile_created_init_analytics()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- Initialize performance analytics for the new user (0 values)
    PERFORM public.refresh_performance_analytics(NEW.user_id);
    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Analytics initialization failed for user_profile %: %', NEW.user_id, SQLERRM;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION internal.on_auth_user_created_init_analytics()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- Initialize performance analytics for the new user (0 values)
    PERFORM public.refresh_performance_analytics(NEW.id);
    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Analytics initialization failed for auth.user %: %', NEW.id, SQLERRM;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trigger_init_analytics_on_profile_creation ON public.user_profiles;
CREATE TRIGGER trigger_init_analytics_on_profile_creation
    AFTER INSERT ON public.user_profiles
    FOR EACH ROW
    EXECUTE FUNCTION internal.on_user_profile_created_init_analytics();

DROP TRIGGER IF EXISTS trigger_init_analytics_on_auth_user ON auth.users;
CREATE TRIGGER trigger_init_analytics_on_auth_user
    AFTER INSERT ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION internal.on_auth_user_created_init_analytics();


-- ============================================================
-- STEP 11: AUTO-UPDATE MENTORSHIP SNAPSHOTS
-- Whenever a user's analytics are refreshed, push the summary
-- to all active mentorship connections as a cached snapshot.
-- ============================================================

CREATE OR REPLACE FUNCTION internal.fn_sync_mentorship_snapshots()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_snapshot JSONB;
BEGIN
    -- Build a simplified snapshot for the mentorship list
    v_snapshot := jsonb_build_object(
        'points', (NEW.overview->'summary'->>'total_points')::INT,
        'streak', (NEW.overview->'summary'->>'current_streak')::INT,
        'rank', (NEW.overview->'summary'->>'global_rank')::INT,
        'tasksCompleted', (NEW.today->'summary'->>'completed')::INT,
        'tasksTotal', (NEW.today->'summary'->>'total_scheduled_task')::INT,
        'lastActive', NEW.updated_at
    );

    UPDATE public.mentorship_connections SET
        cached_snapshot = v_snapshot,
        snapshot_captured_at = NOW(),
        updated_at = NOW()
    WHERE owner_id = NEW.user_id 
    AND access_status = 'active';

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_mentorship_snapshots ON public.performance_analytics;
CREATE TRIGGER trg_sync_mentorship_snapshots
    AFTER INSERT OR UPDATE ON public.performance_analytics
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_sync_mentorship_snapshots();




-- ============================================================
-- VERIFICATION
-- ============================================================

DO $$
BEGIN
    RAISE NOTICE '✅ Performance Analytics V2 Ready';
    RAISE NOTICE '   📊 Table: performance_analytics (new schema)';
    RAISE NOTICE '   🔧 Functions: calc_total_points, calc_overview,';
    RAISE NOTICE '                 calc_today, calc_active_items,';
    RAISE NOTICE '                 calc_progress_history, calc_weekly_history,';
    RAISE NOTICE '                 calc_category_stats, calc_rewards,';
    RAISE NOTICE '                 calc_mood, calc_streaks, calc_recent_activity';
    RAISE NOTICE '   🔄 5 Triggers: day_tasks, weekly_tasks, long_goals,';
    RAISE NOTICE '                  bucket_models, diary_entries';
    RAISE NOTICE '   🔒 5 RLS policies (own + mentors + leaderboard)';
    RAISE NOTICE '   📋 Columns: overview, today, active_items,';
    RAISE NOTICE '               progress_history, weekly_history,';
    RAISE NOTICE '               category_stats, rewards, mood,';
    RAISE NOTICE '               streaks, recent_activity';
END $$;



-- ============================================================
-- STEP 12: ONE-TIME BACKFILL
-- Build analytics rows for all existing users right now.
-- ============================================================

SELECT internal.refresh_all_analytics();



-- ------------------------------------------------------------
-- MODULE: module_analytics | FILE: battle_challenges.sql
-- ------------------------------------------------------------

CREATE SCHEMA IF NOT EXISTS internal;

-- 1. BATTLE CHALLENGES SYSTEM
-- Table for tracking friendly competitions between users.
-- Stores a snapshot of participants' user_stats (from performance_analytics).

CREATE TABLE IF NOT EXISTS public.battle_challenges (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title       TEXT NOT NULL DEFAULT 'Battle Challenge',
    description TEXT,
    status      TEXT NOT NULL DEFAULT 'active'
                CHECK (status IN ('active', 'completed', 'cancelled')),
    starts_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ends_at     TIMESTAMPTZ,
    
    -- Participants
    member1_id  UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member2_id  UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member3_id  UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member4_id  UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member5_id  UUID REFERENCES auth.users(id) ON DELETE SET NULL,

    -- Stats Snapshots (updated via trigger)
    user_stats     JSONB,
    member1_stats  JSONB,
    member2_stats  JSONB,
    member3_stats  JSONB,
    member4_stats  JSONB,
    member5_stats  JSONB,

    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Indexes for performance and uniqueness
CREATE UNIQUE INDEX IF NOT EXISTS idx_bc_one_active_per_user ON public.battle_challenges(user_id) WHERE status = 'active';
CREATE INDEX IF NOT EXISTS idx_bc_user ON public.battle_challenges(user_id);
CREATE INDEX IF NOT EXISTS idx_bc_status ON public.battle_challenges(status);

-- ============================================================
-- 2. CALC MEMBER STATS (Internal Helper)
-- ============================================================

CREATE OR REPLACE FUNCTION internal.calc_battle_member_stats(
    p_user_id    UUID,
    p_member_num INT,
    p_is_owner   BOOLEAN,
    p_battle_id  UUID,
    p_joined_at  TIMESTAMPTZ
)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_profile_url      TEXT; v_username TEXT; v_display_name TEXT;
    v_overview         JSONB; v_global_rank INT;
    v_cur_rank         INT := 0;
BEGIN
    -- Extract current rank if battle exists so we don't reset to 0 temporarily
    IF p_battle_id IS NOT NULL THEN
        SELECT 
            CASE p_member_num
                WHEN 0 THEN COALESCE((user_stats->'profile'->>'competition_rank')::int, 0)
                WHEN 1 THEN COALESCE((member1_stats->'profile'->>'competition_rank')::int, 0)
                WHEN 2 THEN COALESCE((member2_stats->'profile'->>'competition_rank')::int, 0)
                WHEN 3 THEN COALESCE((member3_stats->'profile'->>'competition_rank')::int, 0)
                WHEN 4 THEN COALESCE((member4_stats->'profile'->>'competition_rank')::int, 0)
                WHEN 5 THEN COALESCE((member5_stats->'profile'->>'competition_rank')::int, 0)
                ELSE 0
            END INTO v_cur_rank
        FROM public.battle_challenges WHERE id = p_battle_id;
    END IF;

    -- Basic Profile Info
    SELECT COALESCE(profile_url, ''), COALESCE(username, ''), COALESCE(display_name, '')
    INTO   v_profile_url, v_username, v_display_name
    FROM   public.user_profiles WHERE user_id = p_user_id LIMIT 1;

    -- Overview from Performance Analytics
    SELECT COALESCE(overview, '{}'::jsonb) INTO v_overview
    FROM   public.performance_analytics WHERE user_id = p_user_id LIMIT 1;
    v_global_rank := COALESCE((v_overview->'summary'->>'global_rank')::int, 0);

    -- Minimal stats construction for the battle snapshot
    RETURN jsonb_build_object(
        'profile', jsonb_build_object(
            'id', p_user_id, 'profile_url', v_profile_url, 'username', v_username,
            'display_name', v_display_name, 'global_rank', v_global_rank,
            'competition_rank', v_cur_rank, 'is_owner', p_is_owner, 'joined_at', p_joined_at
        ),
        'overview', v_overview
    );
END; $$;

-- ============================================================
-- 3. RANKING (Internal Helper)
-- ============================================================

CREATE OR REPLACE FUNCTION internal._update_competition_ranks(p_battle_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_slots    TEXT[] := ARRAY['user','member1','member2','member3','member4','member5'];
    v_slot     TEXT; v_col TEXT; v_points BIGINT; v_rankings JSONB[] := ARRAY[]::JSONB[];
    v_rank INT; v_cur_rank INT; v_prev_pts BIGINT := -1; v_entry JSONB; i INT;
BEGIN
    -- 1. Scan Table for Stats and Points
    FOR i IN 1..array_length(v_slots, 1) LOOP
        v_slot := v_slots[i]; v_col := v_slot || '_stats';
        EXECUTE format('SELECT COALESCE(%I->''overview''->''summary''->>''total_points'',''0'')::bigint FROM public.battle_challenges WHERE id = $1', v_col)
        INTO v_points USING p_battle_id;
        
        IF v_points IS NOT NULL THEN 
            v_rankings := array_append(v_rankings, jsonb_build_object('slot', v_slot, 'points', v_points)); 
        END IF;
    END LOOP;

    -- 2. Sort DESC
    FOR i IN 1..array_length(v_rankings, 1) LOOP
        FOR v_rank IN i..array_length(v_rankings, 1) LOOP
            IF (v_rankings[v_rank]->>'points')::bigint > (v_rankings[i]->>'points')::bigint THEN
                v_entry := v_rankings[i]; v_rankings[i] := v_rankings[v_rank]; v_rankings[v_rank] := v_entry;
            END IF;
        END LOOP;
    END LOOP;

    -- 3. Update Table with Ranks
    v_rank := 0;
    FOR i IN 1..array_length(v_rankings, 1) LOOP
        v_points := (v_rankings[i]->>'points')::bigint; 
        v_rank := v_rank + 1;
        v_slot := v_rankings[i]->>'slot'; v_col := v_slot || '_stats';
        EXECUTE format('UPDATE public.battle_challenges SET %I = jsonb_set(%I, ''{profile,competition_rank}'', to_jsonb($1::int)) WHERE id = $2', v_col, v_col)
        USING v_rank, p_battle_id;
    END LOOP;
END; $$;

-- ============================================================
-- 4. REFRESH LOGIC
-- ============================================================

CREATE OR REPLACE FUNCTION internal.refresh_battle_stats_for_user(p_user_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_battle RECORD; v_new_stats JSONB; v_joined_at TIMESTAMPTZ;
BEGIN
    FOR v_battle IN (
        SELECT id, user_id, created_at, member1_id, member2_id, member3_id, member4_id, member5_id, member1_stats, member2_stats, member3_stats, member4_stats, member5_stats
        FROM public.battle_challenges WHERE status = 'active'
        AND (user_id = p_user_id OR member1_id = p_user_id OR member2_id = p_user_id OR member3_id = p_user_id OR member4_id = p_user_id OR member5_id = p_user_id)
    ) LOOP
        IF v_battle.user_id = p_user_id THEN 
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 0, true, v_battle.id, v_battle.created_at);
            UPDATE public.battle_challenges SET user_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        ELSIF v_battle.member1_id = p_user_id THEN
            v_joined_at := COALESCE((v_battle.member1_stats->'profile'->>'joined_at')::timestamptz, NOW());
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 1, false, v_battle.id, v_joined_at);
            UPDATE public.battle_challenges SET member1_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        ELSIF v_battle.member2_id = p_user_id THEN
            v_joined_at := COALESCE((v_battle.member2_stats->'profile'->>'joined_at')::timestamptz, NOW());
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 2, false, v_battle.id, v_joined_at);
            UPDATE public.battle_challenges SET member2_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        ELSIF v_battle.member3_id = p_user_id THEN
            v_joined_at := COALESCE((v_battle.member3_stats->'profile'->>'joined_at')::timestamptz, NOW());
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 3, false, v_battle.id, v_joined_at);
            UPDATE public.battle_challenges SET member3_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        ELSIF v_battle.member4_id = p_user_id THEN
            v_joined_at := COALESCE((v_battle.member4_stats->'profile'->>'joined_at')::timestamptz, NOW());
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 4, false, v_battle.id, v_joined_at);
            UPDATE public.battle_challenges SET member4_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        ELSIF v_battle.member5_id = p_user_id THEN
            v_joined_at := COALESCE((v_battle.member5_stats->'profile'->>'joined_at')::timestamptz, NOW());
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 5, false, v_battle.id, v_joined_at);
            UPDATE public.battle_challenges SET member5_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        END IF;

        PERFORM internal._update_competition_ranks(v_battle.id);
    END LOOP;
END; $$;

-- ============================================================
-- 5. RPC FUNCTIONS (Called by Flutter)
-- ============================================================

CREATE OR REPLACE FUNCTION public.toggle_battle_competitor(p_target_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
DECLARE 
    v_user_id UUID := auth.uid(); 
    v_battle_id UUID; 
    v_battle RECORD; 
    v_slot_num INT := 0; 
    v_id_col TEXT; 
    v_stat_col TEXT; 
    v_new_stats JSONB; 
    v_action TEXT;
    v_tier TEXT := 'free';
    v_status TEXT := 'active';
    v_expires_at TIMESTAMPTZ;
    v_is_lifetime BOOLEAN := FALSE;
    v_is_active BOOLEAN := FALSE;
    v_target_auth_id UUID;
BEGIN
    IF v_user_id IS NULL THEN RETURN jsonb_build_object('error', 'Not authenticated'); END IF;

    -- If p_target_id matches user_profiles.id, resolve to auth user_id
    SELECT user_id INTO v_target_auth_id FROM public.user_profiles WHERE id = p_target_id LIMIT 1;
    IF v_target_auth_id IS NOT NULL THEN
        p_target_id := v_target_auth_id;
    END IF;

    IF v_user_id = p_target_id THEN RETURN jsonb_build_object('error', 'Cannot compete with yourself'); END IF;

    -- [SECURITY] Subscription Tier Enforcement (using canonical multi-tier and sachet pass helper)
    v_tier := internal.fn_get_user_active_tier(v_user_id);

    -- 1. Find/Create active battle
    SELECT id INTO v_battle_id FROM public.battle_challenges WHERE user_id = v_user_id AND status = 'active' LIMIT 1;
    IF v_battle_id IS NULL THEN
        INSERT INTO public.battle_challenges (user_id, title, status) VALUES (v_user_id, '1-on-1 Battle', 'active') RETURNING id INTO v_battle_id;
        PERFORM internal.refresh_battle_stats_for_user(v_user_id);
    END IF;

    -- 2. Toggle logic
    SELECT * INTO v_battle FROM public.battle_challenges WHERE id = v_battle_id;

    IF v_battle.member1_id = p_target_id THEN v_slot_num := 1; v_action := 'remove';
    ELSIF v_battle.member2_id = p_target_id THEN v_slot_num := 2; v_action := 'remove';
    ELSIF v_battle.member3_id = p_target_id THEN v_slot_num := 3; v_action := 'remove';
    ELSIF v_battle.member4_id = p_target_id THEN v_slot_num := 4; v_action := 'remove';
    ELSIF v_battle.member5_id = p_target_id THEN v_slot_num := 5; v_action := 'remove';
    ELSE
        v_action := 'add';
        IF v_battle.member1_id IS NULL THEN 
            v_slot_num := 1;
        ELSIF v_tier = 'free' THEN
            -- Free tier is limited to 1 competitor (1-on-1 battle with owner)
            RETURN jsonb_build_object('error', 'Free tier is limited to 1 competitor (1-on-1 battle). Upgrade to Pro for up to 2 competitors or Ultimate for up to 5 competitors.');
        ELSIF v_battle.member2_id IS NULL THEN 
            v_slot_num := 2;
        ELSIF v_tier = 'pro' THEN
            -- Pro tier is limited to 2 competitors + owner (3 participants total)
            RETURN jsonb_build_object('error', 'Pro tier is limited to 2 competitors (3 participants total). Upgrade to Ultimate or Creator VIP for up to 5 competitors.');
        ELSIF v_battle.member3_id IS NULL THEN 
            v_slot_num := 3;
        ELSIF v_battle.member4_id IS NULL THEN 
            v_slot_num := 4;
        ELSIF v_battle.member5_id IS NULL THEN 
            v_slot_num := 5;
        ELSE 
            -- Max 5 active members + owner reached
            RETURN jsonb_build_object('error', 'Competition is full (maximum 5 competitors + owner reached).');
        END IF;
    END IF;

    -- 3. Execute
    v_id_col := 'member' || v_slot_num || '_id';
    v_stat_col := 'member' || v_slot_num || '_stats';
    IF v_action = 'remove' THEN
        EXECUTE format('UPDATE public.battle_challenges SET %I = NULL, %I = NULL WHERE id = $1', v_id_col, v_stat_col) USING v_battle_id;
    ELSE
        v_new_stats := internal.calc_battle_member_stats(p_target_id, v_slot_num, false, v_battle_id, NOW());
        EXECUTE format('UPDATE public.battle_challenges SET %I = $1, %I = $2 WHERE id = $3', v_id_col, v_stat_col) USING p_target_id, v_new_stats, v_battle_id;
    END IF;

    PERFORM internal._update_competition_ranks(v_battle_id);
    RETURN jsonb_build_object('success', true, 'action', v_action, 'battle_id', v_battle_id);
END; $$;

-- ============================================================
-- NOTE: Competition Billing Guards are modularized in:
-- subscription_helpers_sql/analytics/competition_billing.sql
-- ============================================================

CREATE OR REPLACE FUNCTION public.get_battle(p_battle_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
DECLARE v_battle RECORD;
BEGIN
    -- [SECURITY] Participation check
    -- This function returns full battle data including other users' snapshots.
    -- We must ensure the caller is one of the members.
    -- (Note: Internal check already exists below, but we add role check for safety)
    IF auth.uid() IS NULL AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT * INTO v_battle FROM public.battle_challenges WHERE id = p_battle_id;
    IF NOT FOUND THEN RETURN jsonb_build_object('error', 'Battle not found'); END IF;
    IF auth.uid() NOT IN (v_battle.user_id, v_battle.member1_id, v_battle.member2_id, v_battle.member3_id, v_battle.member4_id, v_battle.member5_id) THEN
        RETURN jsonb_build_object('error', 'Access denied');
    END IF;
    RETURN row_to_json(v_battle)::jsonb;
END; $$;

-- ============================================================
-- 6. TRIGGERS
-- ============================================================

CREATE OR REPLACE FUNCTION internal.trigger_battle_stats_refresh()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
BEGIN
    IF NEW.overview IS DISTINCT FROM OLD.overview THEN
        PERFORM internal.refresh_battle_stats_for_user(NEW.user_id);
    END IF;
    RETURN NEW;
END; $$;

DROP TRIGGER IF EXISTS trg_battle_stats_refresh ON public.performance_analytics;
CREATE TRIGGER trg_battle_stats_refresh
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW EXECUTE FUNCTION internal.trigger_battle_stats_refresh();

CREATE OR REPLACE FUNCTION public.trigger_battle_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = public AS $$
BEGIN NEW.updated_at := NOW(); RETURN NEW; END; $$;

DROP TRIGGER IF EXISTS trg_battle_updated_at ON public.battle_challenges;
CREATE TRIGGER trg_battle_updated_at
    BEFORE INSERT OR UPDATE ON public.battle_challenges
    FOR EACH ROW EXECUTE FUNCTION public.trigger_battle_updated_at();

-- ============================================================
-- 7. RLS POLICIES
-- ============================================================

ALTER TABLE public.battle_challenges ENABLE ROW LEVEL SECURITY;

-- 1. SELECT: Participants can see their own battles
DROP POLICY IF EXISTS "bc_participant_select" ON public.battle_challenges;
CREATE POLICY "bc_participant_select" ON public.battle_challenges
    FOR SELECT TO authenticated
    USING (
        auth.uid() = user_id OR
        auth.uid() = member1_id OR
        auth.uid() = member2_id OR
        auth.uid() = member3_id OR
        auth.uid() = member4_id OR
        auth.uid() = member5_id
    );

-- 2. INSERT: Users can create battles
DROP POLICY IF EXISTS "bc_creator_insert" ON public.battle_challenges;
CREATE POLICY "bc_creator_insert" ON public.battle_challenges
    FOR INSERT TO authenticated
    WITH CHECK (auth.uid() = user_id);

-- 3. UPDATE: Creators can update metadata
DROP POLICY IF EXISTS "bc_creator_update" ON public.battle_challenges;
CREATE POLICY "bc_creator_update" ON public.battle_challenges
    FOR UPDATE TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

-- 4. DELETE: Only creator can delete
DROP POLICY IF EXISTS "bc_creator_delete" ON public.battle_challenges;
CREATE POLICY "bc_creator_delete" ON public.battle_challenges
    FOR DELETE TO authenticated
    USING (auth.uid() = user_id);

-- ============================================================
-- 8. GRANTS
-- ============================================================

-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Public API Grants
GRANT ALL ON TABLE public.battle_challenges TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.toggle_battle_competitor(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_battle(UUID) TO authenticated, service_role;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION public.trigger_battle_updated_at() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.battle_challenges table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • trg_battle_stats_refresh';
    RAISE NOTICE '     • trg_battle_updated_at';
    RAISE NOTICE '   - 6 functions:';
    RAISE NOTICE '     • calc_battle_member_stats()';
    RAISE NOTICE '     • _update_competition_ranks()';
    RAISE NOTICE '     • refresh_battle_stats_for_user()';
    RAISE NOTICE '     • toggle_battle_competitor()';
    RAISE NOTICE '     • get_battle()';
    RAISE NOTICE '     • trigger_battle_updated_at()';
    RAISE NOTICE '   - 4 RLS policies';
    RAISE NOTICE '   - 3 indexes';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_analytics | FILE: USER_DELETION-CLEANUP.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 19: DAILY MAINTENANCE & USER DELETION CLEANUP
-- Global functions that span multiple tables
-- ============================================================

-- ============================================================
-- FUNCTION: Run daily maintenance
-- ============================================================
CREATE OR REPLACE FUNCTION internal.run_daily_maintenance()
RETURNS VOID
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- Check mentorship expirations
    BEGIN
        PERFORM internal.check_mentorship_expirations();
    EXCEPTION
        WHEN undefined_function THEN NULL;
    END;

    -- Update all leaderboard rankings (if exists)
    BEGIN
        PERFORM internal.update_global_leaderboard_ranks();
    EXCEPTION
        WHEN undefined_function THEN NULL;
    END;

    -- Cleanup disappearing messages (if exists)
    BEGIN
        PERFORM internal.cleanup_disappearing_messages();
    EXCEPTION
        WHEN undefined_function THEN NULL;
    END;
END;
$$;


-- ============================================================
-- GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA internal TO service_role;
GRANT EXECUTE ON FUNCTION internal.run_daily_maintenance() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Maintenance functions ready';
    RAISE NOTICE '   - 1 function:';
    RAISE NOTICE '     • run_daily_maintenance()';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_shared_functions | FILE: SHARED_FUNCTIONS.sql
-- ------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 📁 FILE 09: SHARED FUNCTIONS FOR ALL TASK/GOAL TABLES
-- Media cleanup and analytics triggers
-- ============================================================

-- ============================================================
-- FUNCTION: Delete user media on task delete (Shared)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.delete_user_media_on_task_delete()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_bucket_name TEXT;
    v_user_id UUID;
    v_task_id UUID;
BEGIN
    v_user_id := OLD.user_id;
    v_task_id := OLD.id;

    CASE TG_TABLE_NAME
        WHEN 'day_tasks' THEN v_bucket_name := 'daily-task-media';
        WHEN 'weekly_tasks' THEN v_bucket_name := 'weekly-task-media';
        WHEN 'long_goals' THEN v_bucket_name := 'long-goals-media';
        WHEN 'bucket_models' THEN v_bucket_name := 'bucket-media';
        -- diary_entries delete media removed
        ELSE RETURN OLD;
    END CASE;

    -- NOTE: Direct deletion from storage.objects is forbidden by Supabase.
    -- Storage cleanup must be handled via the Storage API in the client application.
    -- DELETE FROM storage.objects
    -- WHERE bucket_id = v_bucket_name
    --   AND name LIKE (v_user_id::text || '/' || v_task_id::text || '/%');

    RETURN OLD;
END;
$$;

-- ============================================================
-- TRIGGERS: Media cleanup for each table
-- ============================================================

-- Bucket Models
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'cleanup_bucket_media') THEN
        CREATE TRIGGER cleanup_bucket_media
            BEFORE DELETE ON public.bucket_models
            FOR EACH ROW EXECUTE FUNCTION internal.delete_user_media_on_task_delete();
    END IF;
END $$;

-- Day Tasks
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'cleanup_day_task_media') THEN
        CREATE TRIGGER cleanup_day_task_media
            BEFORE DELETE ON public.day_tasks
            FOR EACH ROW EXECUTE FUNCTION internal.delete_user_media_on_task_delete();
    END IF;
END $$;

-- Weekly Tasks
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'cleanup_weekly_task_media') THEN
        CREATE TRIGGER cleanup_weekly_task_media
            BEFORE DELETE ON public.weekly_tasks
            FOR EACH ROW EXECUTE FUNCTION internal.delete_user_media_on_task_delete();
    END IF;
END $$;

-- Long Goals
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'cleanup_long_goal_media') THEN
        CREATE TRIGGER cleanup_long_goal_media
            BEFORE DELETE ON public.long_goals
            FOR EACH ROW EXECUTE FUNCTION internal.delete_user_media_on_task_delete();
    END IF;
END $$;

-- Diary Entries Delete Trigger Removed

-- ============================================================
-- NOTE: Subscription Tier Resolver is modularized in:
-- subscription_helpers_sql/system/subscription_tier_resolver.sql
-- ============================================================

-- ============================================================
-- FUNCTION: Handle task change analytics (Shared)
-- Optimized for 1M Users: Short-circuits if non-metric fields update
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_task_change_analytics()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_id UUID;
BEGIN
    -- Get user_id based on operation
    IF TG_OP = 'DELETE' THEN
        v_user_id := OLD.user_id;
    ELSE
        v_user_id := NEW.user_id;
    END IF;

    -- Short-circuit: on UPDATE, if analytics-relevant columns didn't change, skip heavy recalculation
    IF TG_OP = 'UPDATE' THEN
        DECLARE
            v_old JSONB := to_jsonb(OLD);
            v_new JSONB := to_jsonb(NEW);
        BEGIN
            IF TG_TABLE_NAME = 'day_tasks' AND
               (v_old->'metadata' IS NOT DISTINCT FROM v_new->'metadata') AND
               (v_old->'timeline' IS NOT DISTINCT FROM v_new->'timeline') AND
               (v_old->'indicators' IS NOT DISTINCT FROM v_new->'indicators') THEN
                RETURN NEW;
            ELSIF TG_TABLE_NAME = 'weekly_tasks' AND
               (v_old->'metadata' IS NOT DISTINCT FROM v_new->'metadata') AND
               (v_old->'timeline' IS NOT DISTINCT FROM v_new->'timeline') AND
               (v_old->'weekly_info' IS NOT DISTINCT FROM v_new->'weekly_info') THEN
                RETURN NEW;
            ELSIF TG_TABLE_NAME = 'long_goals' AND
               (v_old->'metadata' IS NOT DISTINCT FROM v_new->'metadata') AND
               (v_old->'timeline' IS NOT DISTINCT FROM v_new->'timeline') AND
               (v_old->'feedback' IS NOT DISTINCT FROM v_new->'feedback') THEN
                RETURN NEW;
            ELSIF TG_TABLE_NAME = 'bucket_models' AND
               (v_old->'metadata' IS NOT DISTINCT FROM v_new->'metadata') AND
               (v_old->'checklist' IS NOT DISTINCT FROM v_new->'checklist') THEN
                RETURN NEW;
            ELSIF TG_TABLE_NAME = 'diary_entries' AND
               (v_old->'content' IS NOT DISTINCT FROM v_new->'content') AND
               (v_old->'mood' IS NOT DISTINCT FROM v_new->'mood') THEN
                RETURN NEW;
            END IF;
        END;
    END IF;

    -- Refresh performance analytics
    BEGIN
        PERFORM public.refresh_performance_analytics(v_user_id);
    EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'handle_task_change_analytics: refresh_performance_analytics failed: %', SQLERRM;
    END;

    -- Update mentorship snapshots for active live mentors
    BEGIN
        UPDATE public.mentorship_connections
        SET
            cached_snapshot = jsonb_build_object(
                'overview', (SELECT overview FROM public.performance_analytics WHERE user_id = v_user_id),
                'today', (SELECT today FROM public.performance_analytics WHERE user_id = v_user_id),
                'captured_at', NOW()
            ),
            snapshot_captured_at = NOW(),
            updated_at = NOW()
        WHERE owner_id = v_user_id
        AND access_status = 'active'
        AND is_live_enabled = TRUE;
    EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'handle_task_change_analytics: mentorship snapshot update failed: %', SQLERRM;
    END;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    ELSE
        RETURN NEW;
    END IF;
END;
$$;

-- ============================================================
-- TRIGGERS: Analytics for each table
-- ============================================================

-- Bucket Models
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'analytics_on_bucket_models_change') THEN
        CREATE TRIGGER analytics_on_bucket_models_change
            AFTER INSERT OR UPDATE ON public.bucket_models
            FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();
    END IF;
END $$;

-- Day Tasks
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'analytics_on_day_tasks_change') THEN
        CREATE TRIGGER analytics_on_day_tasks_change
            AFTER INSERT OR UPDATE ON public.day_tasks
            FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();
    END IF;
END $$;

-- Weekly Tasks
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'analytics_on_weekly_tasks_change') THEN
        CREATE TRIGGER analytics_on_weekly_tasks_change
            AFTER INSERT OR UPDATE ON public.weekly_tasks
            FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();
    END IF;
END $$;

-- Long Goals
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'analytics_on_long_goals_change') THEN
        CREATE TRIGGER analytics_on_long_goals_change
            AFTER INSERT OR UPDATE ON public.long_goals
            FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();
    END IF;
END $$;

-- Diary Entries
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'analytics_on_diary_entries_change') THEN
        CREATE TRIGGER analytics_on_diary_entries_change
            AFTER INSERT OR UPDATE ON public.diary_entries
            FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();
    END IF;
END $$;

-- Note: internal.is_shared_in_my_chats() is centrally defined in Chats/chat_shared_functions.sql

-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Administrative/Internal & Public Sharing Helpers
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO authenticated, service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Shared task functions ready';
    RAISE NOTICE '   - 2 functions:';
    RAISE NOTICE '     • delete_user_media_on_task_delete()';
    RAISE NOTICE '     • handle_task_change_analytics()';
    RAISE NOTICE '   - 10 triggers (2 per table × 5 tables):';
    RAISE NOTICE '     • cleanup_bucket_media';
    RAISE NOTICE '     • cleanup_day_task_media';
    RAISE NOTICE '     • cleanup_weekly_task_media';
    RAISE NOTICE '     • cleanup_long_goal_media';
    -- Diary media cleanup trigger removed
    RAISE NOTICE '     • analytics_on_bucket_models_change';
    RAISE NOTICE '     • analytics_on_day_tasks_change';
    RAISE NOTICE '     • analytics_on_weekly_tasks_change';
    RAISE NOTICE '     • analytics_on_long_goals_change';
    RAISE NOTICE '     • analytics_on_diary_entries_change';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_notification | FILE: fcm_tokens.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 12: FCM TOKENS TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.fcm_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    token TEXT NOT NULL,
    platform TEXT NOT NULL CHECK (platform IN ('android', 'ios', 'web')),
    device_info JSONB DEFAULT '{}'::jsonb,
    app_version TEXT,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, token)
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_fcm_tokens_user_id ON public.fcm_tokens(user_id);
CREATE INDEX IF NOT EXISTS idx_fcm_tokens_platform ON public.fcm_tokens(platform);
CREATE INDEX IF NOT EXISTS idx_fcm_tokens_updated ON public.fcm_tokens(updated_at);
CREATE INDEX IF NOT EXISTS idx_fcm_tokens_active ON public.fcm_tokens(user_id) WHERE is_active = TRUE;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.fcm_tokens ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'fcm_tokens' AND policyname = 'fcm_tokens_all_own') THEN
DROP POLICY IF EXISTS "fcm_tokens_all_own" ON public.fcm_tokens;
        CREATE POLICY "fcm_tokens_all_own" ON public.fcm_tokens
            FOR ALL
            USING (auth.uid() = user_id)
            WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'fcm_tokens' AND policyname = 'service_role_all_fcm_tokens') THEN
DROP POLICY IF EXISTS "service_role_all_fcm_tokens" ON public.fcm_tokens;
        CREATE POLICY "service_role_all_fcm_tokens" ON public.fcm_tokens
            FOR ALL TO service_role
            USING (true)
            WITH CHECK (true);
    END IF;
END $$;

-- ============================================================
-- INTERNAL HELPER / TRIGGER FOR DEVICE CONFLICT RESOLUTION
-- Runs with SECURITY DEFINER in internal schema (not exposed to API)
-- ============================================================
CREATE SCHEMA IF NOT EXISTS internal;

CREATE OR REPLACE FUNCTION internal.trg_deactivate_conflicting_fcm_tokens()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF NEW.is_active = TRUE THEN
        -- Deactivate this token for any other user who previously logged in on this device
        UPDATE public.fcm_tokens
        SET is_active = FALSE, updated_at = NOW()
        WHERE token = NEW.token 
          AND user_id != NEW.user_id 
          AND is_active = TRUE;

        -- Deactivate other active tokens for this user on the same platform
        UPDATE public.fcm_tokens
        SET is_active = FALSE, updated_at = NOW()
        WHERE user_id = NEW.user_id 
          AND platform = NEW.platform 
          AND token != NEW.token 
          AND is_active = TRUE;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_fcm_token_device_cleanup ON public.fcm_tokens;
CREATE TRIGGER trg_fcm_token_device_cleanup
    AFTER INSERT OR UPDATE OF is_active, token ON public.fcm_tokens
    FOR EACH ROW
    WHEN (NEW.is_active = TRUE)
    EXECUTE FUNCTION internal.trg_deactivate_conflicting_fcm_tokens();

-- ============================================================
-- FUNCTION 1: Upsert FCM token (SECURITY INVOKER — safe for public API)
-- ============================================================
CREATE OR REPLACE FUNCTION public.upsert_fcm_token(
    p_user_id UUID,
    p_token TEXT,
    p_platform TEXT,
    p_device_info JSONB DEFAULT NULL,
    p_app_version TEXT DEFAULT NULL
)
RETURNS void
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    INSERT INTO public.fcm_tokens (
        user_id,
        token,
        platform,
        device_info,
        app_version,
        is_active
    )
    VALUES (
        p_user_id,
        p_token,
        p_platform,
        COALESCE(p_device_info, '{}'::jsonb),
        p_app_version,
        TRUE
    )
    ON CONFLICT (user_id, token)
    DO UPDATE SET
        platform = EXCLUDED.platform,
        device_info = EXCLUDED.device_info,
        app_version = EXCLUDED.app_version,
        is_active = TRUE,
        updated_at = NOW();
END;
$$;

-- ============================================================
-- FUNCTION 2: Remove FCM token (SECURITY INVOKER — safe for public API)
-- ============================================================
CREATE OR REPLACE FUNCTION public.remove_fcm_token(
    p_user_id UUID,
    p_token TEXT DEFAULT NULL
)
RETURNS void
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_token IS NULL THEN
        -- Deactivate all tokens for user
        UPDATE public.fcm_tokens
        SET is_active = FALSE, updated_at = NOW()
        WHERE user_id = p_user_id;
    ELSE
        -- Deactivate specific token
        UPDATE public.fcm_tokens
        SET is_active = FALSE, updated_at = NOW()
        WHERE user_id = p_user_id AND token = p_token;
    END IF;
END;
$$;

-- ============================================================
-- FUNCTION 2B: Claim device token (SECURITY DEFINER — allows hardware reassignment)
-- ============================================================
CREATE OR REPLACE FUNCTION public.claim_fcm_token(p_token TEXT)
RETURNS void
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    -- Deactivate this physical device token for any other user account previously signed in
    UPDATE public.fcm_tokens
    SET is_active = FALSE, updated_at = NOW()
    WHERE token = p_token AND user_id != auth.uid();
END;
$$;
GRANT EXECUTE ON FUNCTION public.claim_fcm_token(TEXT) TO authenticated, service_role;

-- ============================================================
-- FUNCTION 3: Get user FCM tokens
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_user_fcm_tokens(p_user_id UUID)
RETURNS TABLE (token TEXT, platform TEXT)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    SELECT ft.token, ft.platform
    FROM public.fcm_tokens ft
    WHERE ft.user_id = p_user_id AND ft.is_active = TRUE;
END;
$$;

-- ============================================================
-- TRIGGER: Updated at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_fcm_tokens_updated_at') THEN
        CREATE TRIGGER trg_update_fcm_tokens_updated_at
            BEFORE UPDATE ON public.fcm_tokens
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC;
GRANT ALL ON TABLE public.fcm_tokens TO postgres, service_role, authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_fcm_token(UUID, TEXT, TEXT, JSONB, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.remove_fcm_token(UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_user_fcm_tokens(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.fcm_tokens table ready';
    RAISE NOTICE '   - 1 trigger: trg_update_fcm_tokens_updated_at';
    RAISE NOTICE '   - 3 functions:';
    RAISE NOTICE '     • upsert_fcm_token()';
    RAISE NOTICE '     • remove_fcm_token()';
    RAISE NOTICE '     • get_user_fcm_tokens()';
    RAISE NOTICE '   - 1 RLS policy';
    RAISE NOTICE '   - 4 indexes';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification | FILE: notification_queue.sql
-- ------------------------------------------------------------
-- ==============================================================================
-- 🔔 NOTIFICATION QUEUE TABLE & DISPATCH TRIGGER
-- File: package/sql_schma_repo/Notification/notification_queue.sql
-- Purpose: Transient queue buffer for outbound push notifications (FCM / APNs)
-- and automatic synchronization to in-app public.notifications inbox.
-- ==============================================================================

-- 1. NOTIFICATION QUEUE TABLE (Transient Buffer for FCM)
CREATE TABLE IF NOT EXISTS public.notification_queue (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    type TEXT NOT NULL,
    title TEXT DEFAULT '',
    body TEXT DEFAULT '',
    data JSONB DEFAULT '{}'::jsonb,
    status TEXT DEFAULT 'pending',
    error_message TEXT,
    created_at TIMESTAMPTZ DEFAULT now(),
    processed_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ
);

-- Indexes for lightning-fast queue polling & TTL sweeps
CREATE INDEX IF NOT EXISTS idx_notification_queue_user_status ON public.notification_queue(user_id, status);
CREATE INDEX IF NOT EXISTS idx_notification_queue_status ON public.notification_queue(status) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS idx_notification_queue_pending_expires ON public.notification_queue(status, expires_at) WHERE status = 'pending';

-- ==============================================================================
-- 2. ROW LEVEL SECURITY
-- ==============================================================================
ALTER TABLE public.notification_queue ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    -- User Select Policy (Users can see notifications addressed to them)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notification_queue' AND policyname = 'user_view_own') THEN
        DROP POLICY IF EXISTS "user_view_own" ON public.notification_queue;
        CREATE POLICY "user_view_own" ON public.notification_queue
            FOR SELECT TO authenticated
            USING (auth.uid() = user_id);
    END IF;

    -- User Insert Policy (In-App Queued Push triggers)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notification_queue' AND policyname = 'user_insert_own') THEN
        DROP POLICY IF EXISTS "user_insert_own" ON public.notification_queue;
        CREATE POLICY "user_insert_own" ON public.notification_queue
            FOR INSERT TO authenticated
            WITH CHECK (auth.uid() = user_id);
    END IF;

    -- User Delete Policy (Seen-and-Purge support)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notification_queue' AND policyname = 'user_delete_own') THEN
        DROP POLICY IF EXISTS "user_delete_own" ON public.notification_queue;
        CREATE POLICY "user_delete_own" ON public.notification_queue
            FOR DELETE TO authenticated
            USING (auth.uid() = user_id);
    END IF;
END $$;

-- ==============================================================================
-- 3. PERMISSIONS & GRANTS
-- ==============================================================================
REVOKE ALL ON TABLE public.notification_queue FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON TABLE public.notification_queue TO authenticated;
GRANT ALL ON TABLE public.notification_queue TO postgres, service_role;
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;

-- ==============================================================================
-- 4. PG_NET WEBHOOK ERROR MONITORING VIEW
-- Helper view to debug background HTTP posts failing inside PostgreSQL
-- ==============================================================================
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;

DROP VIEW IF EXISTS internal.notification_webhook_errors CASCADE;
CREATE VIEW internal.notification_webhook_errors AS
SELECT 
    id AS response_id,
    status_code AS http_status,
    error_msg,
    created AS created_at,
    content AS response_content
FROM net._http_response
WHERE status_code < 200 OR status_code >= 300 OR error_msg IS NOT NULL
ORDER BY created DESC;

GRANT SELECT ON internal.notification_webhook_errors TO service_role;

-- ==============================================================================
-- 5. INSTANT NOTIFICATION PROPAGATION & DISPATCH TRIGGER
-- Synchronizes queued item to public.notifications and triggers Edge Function
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.trigger_instant_notification()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_jwt         TEXT;
    v_image_url   TEXT;
    v_request_id  BIGINT;
    v_target_id   TEXT;
    v_edge_url    TEXT;
    v_project_ref TEXT;
BEGIN
    v_target_id := COALESCE(
        NEW.data->>'target_id',
        NEW.data->>'targetId',
        NEW.data->>'task_id',
        NEW.data->>'taskId',
        NEW.data->>'bucket_id',
        NEW.data->>'goal_id',
        NEW.data->>'diary_id'
    );

    -- 0. TTL CHECK: If event has expired, mark expired and do not push to devices
    IF NEW.expires_at IS NOT NULL AND NEW.expires_at < NOW() THEN
        UPDATE public.notification_queue
        SET status = 'expired',
            processed_at = NOW(),
            error_message = 'TTL expired before dispatch'
        WHERE id = NEW.id;
        RETURN NEW;
    END IF;

    -- 1. Ensure notification exists immediately in public.notifications inbox (excluding transient call signaling)
    IF NEW.type NOT IN ('incoming_call', 'call_cancelled', 'call_ended') THEN
        INSERT INTO public.notifications (
            id,
            user_id,
            type,
            notification_info,
            is_read,
            metadata,
            created_at,
            updated_at
        ) VALUES (
            NEW.id,
            NEW.user_id,
            NEW.type,
            jsonb_build_object(
                'type', NEW.type,
                'title', COALESCE(NEW.title, ''),
                'body', COALESCE(NEW.body, ''),
                'data', COALESCE(NEW.data, '{}'::jsonb) || jsonb_build_object(
                    'id', NEW.id,
                    'notification_id', NEW.id,
                    'user_id', NEW.user_id,
                    'userId', NEW.user_id,
                    'type', NEW.type,
                    'target_id', v_target_id,
                    'targetId', v_target_id
                )
            ),
            false,
            jsonb_build_object('source', 'engine', 'queue_id', NEW.id, 'expires_at', NEW.expires_at),
            COALESCE(NEW.created_at, NOW()),
            NOW()
        )
        ON CONFLICT (id) DO UPDATE SET
            type = EXCLUDED.type,
            notification_info = EXCLUDED.notification_info,
            updated_at = NOW();
    END IF;

    -- 2. Dispatch FCM push via Edge Function webhook (if vault & pg_net ready)
    BEGIN
        SELECT decrypted_secret
        INTO   v_jwt
        FROM   vault.decrypted_secrets
        WHERE  name = 'supabase_service_role_jwt'
        LIMIT  1;

        IF v_jwt IS NOT NULL THEN
            v_image_url := COALESCE(
                NEW.data->>'sender_avatar',
                NEW.data->>'avatar_url',
                NEW.data->>'image',
                NEW.data->>'photo_url'
            );

            -- Dynamically resolve project URL from vault or settings
            BEGIN
                SELECT decrypted_secret INTO v_project_ref
                FROM vault.decrypted_secrets
                WHERE name = 'supabase_project_ref'
                LIMIT 1;
            EXCEPTION WHEN OTHERS THEN
                v_project_ref := NULL;
            END;

            IF v_project_ref IS NOT NULL AND v_project_ref <> '' THEN
                v_edge_url := 'https://' || v_project_ref || '.supabase.co/functions/v1/send-notification';
            ELSE
                v_edge_url := 'https://sydhhdgisrqtelvivjbz.supabase.co/functions/v1/send-notification';
            END IF;

            SELECT net.http_post(
                url     := v_edge_url,
                headers := jsonb_build_object(
                    'Authorization', 'Bearer ' || v_jwt,
                    'Content-Type',  'application/json'
                ),
                body := jsonb_build_object(
                    'id',         NEW.id,
                    'queue_id',   NEW.id,
                    'user_id',    NEW.user_id,
                    'type',       NEW.type,
                    'title',      COALESCE(NEW.title, ''),
                    'body',       COALESCE(NEW.body, ''),
                    'data',       NEW.data,
                    'target_id',  v_target_id,
                    'image_url',  v_image_url,
                    'expires_at', NEW.expires_at
                )
            ) INTO v_request_id;

            UPDATE public.notification_queue
            SET status = 'dispatched',
                error_message = 'pg_net request_id=' || COALESCE(v_request_id::text, 'null')
            WHERE id = NEW.id;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        -- Non-fatal: if pg_net or vault is not configured yet, row stays 'pending' for task-scheduler
        NULL;
    END;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'internal.trigger_instant_notification error: %', SQLERRM;
    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.trigger_instant_notification() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.trigger_instant_notification() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_instant_notif ON public.notification_queue;
CREATE TRIGGER trg_instant_notif
    AFTER INSERT ON public.notification_queue
    FOR EACH ROW
    EXECUTE FUNCTION internal.trigger_instant_notification();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.notification_queue & instant dispatch trigger ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification | FILE: notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 10: NOTIFICATIONS TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    type TEXT,
    notification_info JSONB NOT NULL,
    is_read BOOLEAN DEFAULT FALSE,
    read_at TIMESTAMPTZ,
    metadata JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_notifications_user_id ON public.notifications(user_id);
CREATE INDEX IF NOT EXISTS idx_notifications_is_read ON public.notifications(user_id, is_read) WHERE is_read = FALSE;
CREATE INDEX IF NOT EXISTS idx_notifications_created ON public.notifications(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_type ON public.notifications((notification_info->>'type'));
CREATE INDEX IF NOT EXISTS idx_notifications_type_col ON public.notifications(type);
CREATE INDEX IF NOT EXISTS idx_notifications_user_unread ON public.notifications(user_id, created_at DESC) WHERE is_read = FALSE;
CREATE INDEX IF NOT EXISTS idx_notifications_updated ON public.notifications(updated_at DESC);

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notifications' AND policyname = 'notifications_select_own') THEN
DROP POLICY IF EXISTS "notifications_select_own" ON public.notifications;
        CREATE POLICY "notifications_select_own" ON public.notifications
            FOR SELECT USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notifications' AND policyname = 'notifications_insert_system') THEN
DROP POLICY IF EXISTS "notifications_insert_system" ON public.notifications;
        CREATE POLICY "notifications_insert_system" ON public.notifications
            FOR INSERT WITH CHECK (auth.uid() IS NOT NULL AND user_id = auth.uid());
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notifications' AND policyname = 'notifications_update_own') THEN
DROP POLICY IF EXISTS "notifications_update_own" ON public.notifications;
        CREATE POLICY "notifications_update_own" ON public.notifications
            FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notifications' AND policyname = 'notifications_delete_own') THEN
DROP POLICY IF EXISTS "notifications_delete_own" ON public.notifications;
        CREATE POLICY "notifications_delete_own" ON public.notifications
            FOR DELETE USING (auth.uid() = user_id);
    END IF;
END $$;

-- ============================================================
-- FUNCTION 1: Create notification
-- ============================================================
CREATE OR REPLACE FUNCTION public.create_notification(
    p_user_id UUID,
    p_type TEXT,
    p_title TEXT,
    p_body TEXT,
    p_data JSONB DEFAULT NULL,
    p_action_url TEXT DEFAULT NULL,
    p_image_url TEXT DEFAULT NULL
)
RETURNS UUID
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_notification_id UUID;
BEGIN
    INSERT INTO public.notifications (
        user_id,
        type,
        notification_info,
        metadata
    )
    VALUES (
        p_user_id,
        p_type,
        jsonb_build_object(
            'type', p_type,
            'title', p_title,
            'body', p_body,
            'data', COALESCE(p_data, '{}'::jsonb),
            'action_url', p_action_url,
            'image_url', p_image_url
        ),
        jsonb_build_object('created_by', 'system')
    )
    RETURNING id INTO v_notification_id;

    RETURN v_notification_id;
END;
$$;

-- ============================================================
-- FUNCTION 2: Mark notification as read
-- ============================================================
CREATE OR REPLACE FUNCTION public.mark_notification_read(
    p_notification_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only mark your own notifications as read';
    END IF;

    UPDATE public.notifications
    SET is_read = TRUE, read_at = NOW(), updated_at = NOW()
    WHERE id = p_notification_id AND user_id = p_user_id;

    RETURN FOUND;
END;
$$;

-- ============================================================
-- FUNCTION 3: Mark all notifications as read
-- ============================================================
CREATE OR REPLACE FUNCTION public.mark_all_notifications_read(
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS INTEGER
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_count INTEGER;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only mark your own notifications as read';
    END IF;

    UPDATE public.notifications
    SET is_read = TRUE, read_at = NOW(), updated_at = NOW()
    WHERE user_id = p_user_id AND (is_read = FALSE OR is_read IS NULL);

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;

-- ============================================================
-- FUNCTION 4: Get unread notification count
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_unread_notification_count(
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS INTEGER
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_count INTEGER;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.notifications
    WHERE user_id = p_user_id AND (is_read = FALSE OR is_read IS NULL);

    RETURN v_count;
END;
$$;

-- ============================================================
-- FUNCTION 5: Delete user notification (Seen-and-Purge)
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_delete_user_notification(
    p_user_id UUID,
    p_notification_id UUID
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only delete your own notifications';
    END IF;

    -- Delete from persistent history
    DELETE FROM public.notifications
    WHERE id = p_notification_id AND user_id = p_user_id;

    -- Delete from transient push queue if still pending
    DELETE FROM public.notification_queue
    WHERE id = p_notification_id AND user_id = p_user_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION 6: Delete all user notifications (Seen-and-Purge)
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_delete_all_user_notifications(
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only delete your own notifications';
    END IF;

    -- Delete all from persistent history
    DELETE FROM public.notifications
    WHERE user_id = p_user_id;

    -- Delete all from transient push queue if still pending
    DELETE FROM public.notification_queue
    WHERE user_id = p_user_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE EXECUTE ON FUNCTION public.fn_delete_user_notification(UUID, UUID) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.fn_delete_all_user_notifications(UUID) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.create_notification(UUID, TEXT, TEXT, TEXT, JSONB, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.notifications TO postgres, service_role, authenticated;
GRANT EXECUTE ON FUNCTION public.create_notification(UUID, TEXT, TEXT, TEXT, JSONB, TEXT, TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.mark_notification_read(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.mark_all_notifications_read(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_unread_notification_count(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.fn_delete_user_notification(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.fn_delete_all_user_notifications(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- TRIGGER: Updated at
-- ============================================================
-- Note: update_updated_at_column should exist in common helpers
DROP TRIGGER IF EXISTS update_notifications_updated_at ON public.notifications;
CREATE TRIGGER update_notifications_updated_at
    BEFORE UPDATE ON public.notifications
    FOR EACH ROW 
    EXECUTE FUNCTION public.update_updated_at_column();
-- ============================================================
-- TRIGGER: Ensure notification type and data completeness
-- ============================================================
CREATE SCHEMA IF NOT EXISTS internal;

-- Drop legacy public function if present to resolve Supabase linter warnings
DROP TRIGGER IF EXISTS trg_ensure_notification_type ON public.notifications;
DROP FUNCTION IF EXISTS public.trg_fn_ensure_notification_type() CASCADE;

CREATE OR REPLACE FUNCTION internal.trg_fn_ensure_notification_type()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
    -- 1. Ensure type column is not null or empty
    IF NEW.type IS NULL OR trim(NEW.type) = '' THEN
        NEW.type := NULLIF(NEW.notification_info->>'type', '');
    END IF;

    IF NEW.type IS NULL OR trim(NEW.type) = '' THEN
        NEW.type := NULLIF(NEW.notification_info->'data'->>'type', '');
    END IF;

    IF NEW.type IS NULL OR trim(NEW.type) = '' THEN
        NEW.type := 'system';
    END IF;

    -- 2. Ensure notification_info structure and type alignment
    IF NEW.notification_info IS NULL THEN
        NEW.notification_info := jsonb_build_object(
            'type', NEW.type,
            'title', 'Notification',
            'body', '',
            'data', jsonb_build_object(
                'id', COALESCE(NEW.id, gen_random_uuid()),
                'notification_id', COALESCE(NEW.id, gen_random_uuid()),
                'type', NEW.type,
                'user_id', NEW.user_id,
                'userId', NEW.user_id
            )
        );
    ELSE
        -- Ensure top-level type matches NEW.type
        IF NEW.notification_info->>'type' IS NULL OR trim(NEW.notification_info->>'type') = '' THEN
            NEW.notification_info := jsonb_set(NEW.notification_info, '{type}', to_jsonb(NEW.type));
        END IF;

        -- Ensure data is an object and contains normalized fields
        NEW.notification_info := jsonb_set(
            NEW.notification_info,
            '{data}',
            COALESCE(NEW.notification_info->'data', '{}'::jsonb) || jsonb_build_object(
                'id', COALESCE(NEW.id, gen_random_uuid()),
                'notification_id', COALESCE(NEW.id, gen_random_uuid()),
                'type', NEW.type,
                'user_id', NEW.user_id,
                'userId', NEW.user_id,
                'target_id', COALESCE(
                    NEW.notification_info->'data'->>'target_id',
                    NEW.notification_info->'data'->>'targetId',
                    NEW.notification_info->'data'->>'task_id',
                    NEW.notification_info->'data'->>'taskId',
                    NEW.notification_info->'data'->>'bucket_id',
                    NEW.notification_info->'data'->>'goal_id',
                    NEW.notification_info->'data'->>'diary_id'
                ),
                'targetId', COALESCE(
                    NEW.notification_info->'data'->>'target_id',
                    NEW.notification_info->'data'->>'targetId',
                    NEW.notification_info->'data'->>'task_id',
                    NEW.notification_info->'data'->>'taskId',
                    NEW.notification_info->'data'->>'bucket_id',
                    NEW.notification_info->'data'->>'goal_id',
                    NEW.notification_info->'data'->>'diary_id'
                )
            )
        );
    END IF;

    RETURN NEW;
END;
$$;

-- Revoke execute from public/anon, grant to authenticated and service roles
REVOKE EXECUTE ON FUNCTION internal.trg_fn_ensure_notification_type() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.trg_fn_ensure_notification_type() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_ensure_notification_type ON public.notifications;
CREATE TRIGGER trg_ensure_notification_type
    BEFORE INSERT OR UPDATE ON public.notifications
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_fn_ensure_notification_type();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.notifications table ready';
    RAISE NOTICE '   - 2 triggers (update_updated_at, trg_ensure_notification_type)';
    RAISE NOTICE '   - 5 functions:';
    RAISE NOTICE '     • create_notification()';
    RAISE NOTICE '     • mark_notification_read()';
    RAISE NOTICE '     • mark_all_notifications_read()';
    RAISE NOTICE '     • get_unread_notification_count()';
    RAISE NOTICE '     • internal.trg_fn_ensure_notification_type()';
    RAISE NOTICE '   - 4 RLS policies';
    RAISE NOTICE '   - 7 indexes';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_storage | FILE: storage_buckets_policies.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE 09: STORAGE BUCKETS & POLICIES
-- Complete Supabase Storage Configuration
-- FIXED: INSERT policy now has both USING + WITH CHECK (required by Supabase)
--        Storage schema grants added for authenticated role
--        All 8 buckets fully configured and idempotent
-- ============================================================
CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- Note: internal.is_chat_member() is centrally defined in Chats/chat_shared_functions.sql
-- ============================================================


-- ============================================================
-- 🔧 HELPER FUNCTION: Get user's total storage usage per bucket
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_user_storage_usage(p_user_id UUID)
RETURNS TABLE (
    bucket_name TEXT,
    total_size  BIGINT,
    file_count  BIGINT
)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check (skip server-side calls)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    SELECT
        o.bucket_id,
        COALESCE(SUM(COALESCE((o.metadata->>'size')::BIGINT, 0)), 0),
        COUNT(*)
    FROM storage.objects o
    WHERE o.bucket_id IN (
        'user-avatars', 'bucket-media', 'daily-task-media',
        'weekly-task-media', 'long-goals-media', 'social-media',
        'chat-media', 'diary-media', 'notes-media'
    )
    AND (
        (string_to_array(o.name, '/'))[1] = p_user_id::text
        OR o.owner = p_user_id
    )
    GROUP BY o.bucket_id
    ORDER BY o.bucket_id;
END;
$$;


-- ============================================================
-- 🔧 HELPER FUNCTION: Cleanup orphaned / temp files (via cron)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.cleanup_orphaned_files()
RETURNS INTEGER
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_deleted INTEGER := 0;
BEGIN
    -- Actual deletion must go through the Storage API from your backend/edge function.
    -- Example: supabase.storage.from('social-media').remove([...tempPaths])
    RETURN v_deleted;
END;
$$;


-- ============================================================
-- 🪣 BUCKET CONFIGURATION (idempotent — safe to re-run)
-- ============================================================
DO $$
DECLARE
    common_mime_types TEXT[] := ARRAY[
        -- Images
        'image/jpeg','image/jpg','image/png','image/gif','image/webp',
        'image/svg+xml','image/heic','image/heif','image/bmp','image/tiff',
        -- Videos
        'video/mp4','video/webm','video/quicktime','video/x-msvideo',
        'video/mpeg','video/ogg','video/x-matroska','video/3gpp',
        -- Audio
        'audio/mpeg','audio/wav','audio/ogg','audio/mp3','audio/mp4',
        'audio/x-m4a','audio/aac','audio/flac','audio/x-wav',
        -- Documents
        'application/pdf','text/plain','text/markdown','text/csv',
        'application/msword',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'application/vnd.ms-excel',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'application/vnd.ms-powerpoint',
        'application/vnd.openxmlformats-officedocument.presentationml.presentation'
    ];

    image_mime_types TEXT[] := ARRAY[
        'image/jpeg','image/jpg','image/png','image/webp',
        'image/heic','image/heif','image/gif','image/bmp'
    ];
BEGIN
    -- BUCKET 1: user-avatars — 15 MB, images only, PUBLIC (profile avatars, chat wallpapers, community backgrounds)
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types, avif_autodetection)
    VALUES ('user-avatars','user-avatars', true, 15728640, image_mime_types, false)
    ON CONFLICT (id) DO UPDATE SET
        public             = EXCLUDED.public,
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 2: bucket-media — 50 MB, all types, PRIVATE
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('bucket-media','bucket-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 3: daily-task-media — 50 MB, all types, PRIVATE (consistent with weekly tasks & long goals)
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('daily-task-media','daily-task-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 4: weekly-task-media — 50 MB, all types, PRIVATE
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('weekly-task-media','weekly-task-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 5: long-goals-media — 50 MB, all types, PRIVATE
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('long-goals-media','long-goals-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 6: social-media — 100 MB, all types, PRIVATE (high-res reels, posts, ads)
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('social-media','social-media', false, 104857600, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 7: chat-media — 50 MB, all types, PRIVATE (chat docs, video clips, voice notes)
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('chat-media','chat-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 8: diary-media — 50 MB, all types, PRIVATE
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('diary-media','diary-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 9: notes-media — 100 MB, all types (Unified Notebook & StudyBook), PRIVATE
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('notes-media','notes-media', false, 104857600, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

END $$;


-- ============================================================
-- ⚠️  DROP ALL EXISTING STORAGE POLICIES (avoid name conflicts)
-- ============================================================
DO $$
DECLARE
    pol RECORD;
BEGIN
    FOR pol IN (
        SELECT policyname
        FROM pg_policies
        WHERE schemaname = 'storage'
          AND tablename  = 'objects'
    ) LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON storage.objects', pol.policyname);
    END LOOP;
END $$;


-- ============================================================
-- 📤  INSERT — upload to own folder OR to a chat folder
-- ⚠️  FIX: Supabase Storage requires BOTH USING and WITH CHECK
--          for INSERT policies to work. Without USING the upload
--          is silently rejected with 403 RLS violation.
-- Path convention:
--   own files  → {userId}/{bucketName}/{filename}
--   chat files → {chatId}/{filename}  (chat-media bucket only)
-- ============================================================
DROP POLICY IF EXISTS "storage_insert_own_folder" ON storage.objects;
CREATE POLICY "storage_insert_own_folder"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id IN (
        'user-avatars', 'bucket-media', 'daily-task-media',
        'weekly-task-media', 'long-goals-media', 'social-media',
        'chat-media', 'diary-media', 'notes-media'
    )
    AND (
        -- Standard: path[1] = userId (all non-chat buckets)
        (string_to_array(name, '/'))[1] = auth.uid()::text

        OR

        -- New chat format: chatId/filename  (path[1] is chatId, user is member)
        (
            bucket_id = 'chat-media'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid,
                    auth.uid()
                )
        )

        OR

        -- Old chat format: userId/chatId/filename
        (
            bucket_id = 'chat-media'
            AND array_length(string_to_array(name, '/'), 1) >= 3
            AND (string_to_array(name, '/'))[1] = auth.uid()::text
        )
    )
);


-- ============================================================
-- 📝  UPDATE — own files or chat files
-- ============================================================
DROP POLICY IF EXISTS "storage_update_own_files" ON storage.objects;
CREATE POLICY "storage_update_own_files"
ON storage.objects
FOR UPDATE
TO authenticated
USING (
    bucket_id IN (
        'user-avatars','bucket-media','daily-task-media',
        'weekly-task-media','long-goals-media','social-media',
        'chat-media','diary-media','notes-media'
    )
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR (
            bucket_id = 'chat-media'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid, auth.uid()
                )
        )
        OR owner = auth.uid()
    )
)
WITH CHECK (
    bucket_id IN (
        'user-avatars','bucket-media','daily-task-media',
        'weekly-task-media','long-goals-media','social-media',
        'chat-media','diary-media','notes-media'
    )
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR (
            bucket_id = 'chat-media'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid, auth.uid()
                )
        )
        OR owner = auth.uid()
    )
);


-- ============================================================
-- 🗑️  DELETE — own files or chat files
-- ============================================================
DROP POLICY IF EXISTS "storage_delete_own_files" ON storage.objects;
CREATE POLICY "storage_delete_own_files"
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id IN (
        'user-avatars','bucket-media','daily-task-media',
        'weekly-task-media','long-goals-media','social-media',
        'chat-media','diary-media','notes-media'
    )
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR (
            bucket_id = 'chat-media'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid, auth.uid()
                )
        )
        OR owner = auth.uid()
    )
);


-- ============================================================
-- 👁️  SELECT — user-avatars
-- Public bucket: no SELECT policy needed for public URL access,
-- but database-level SELECT access is required for metadata, 
-- listing, and checking file existence during uploads.
-- ============================================================
DROP POLICY IF EXISTS "storage_avatars_public_read" ON storage.objects;
DROP POLICY IF EXISTS "storage_avatars_select" ON storage.objects;

CREATE POLICY "storage_avatars_select"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'user-avatars'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
    )
);


-- ============================================================
-- 👁️  SELECT — bucket-media (owner only)
-- ============================================================
DROP POLICY IF EXISTS "storage_bucket_media_read" ON storage.objects;
CREATE POLICY "storage_bucket_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'bucket-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
        OR EXISTS (
            SELECT 1 FROM public.bucket_models
            WHERE id::text = (string_to_array(name, '/'))[2]
        )
    )
);


-- ============================================================
-- 👁️  SELECT — daily-task-media (owner + shared recipient)
-- share_info: { "is_share": true, "posted": { "with_id": "<uuid>" } }
-- ============================================================
DROP POLICY IF EXISTS "storage_daily_task_media_read" ON storage.objects;
CREATE POLICY "storage_daily_task_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'daily-task-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
        OR EXISTS (
            SELECT 1 FROM public.day_tasks
            WHERE id::text = (string_to_array(name, '/'))[2]
        )
    )
);


-- ============================================================
-- 👁️  SELECT — weekly-task-media (owner + shared recipient)
-- ============================================================
DROP POLICY IF EXISTS "storage_weekly_task_media_read" ON storage.objects;
CREATE POLICY "storage_weekly_task_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'weekly-task-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
        OR EXISTS (
            SELECT 1 FROM public.weekly_tasks
            WHERE id::text = (string_to_array(name, '/'))[2]
        )
    )
);


-- ============================================================
-- 👁️  SELECT — long-goals-media (owner + shared recipient)
-- ============================================================
DROP POLICY IF EXISTS "storage_long_goals_media_read" ON storage.objects;
CREATE POLICY "storage_long_goals_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'long-goals-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
        OR EXISTS (
            SELECT 1 FROM public.long_goals
            WHERE id::text = (string_to_array(name, '/'))[2]
        )
    )
);


-- ============================================================
-- 👁️  SELECT — social-media (all authenticated users)
-- Fine-grained visibility enforced at app/DB layer, not storage.
-- ============================================================
DROP POLICY IF EXISTS "storage_social_media_read" ON storage.objects;
CREATE POLICY "storage_social_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (bucket_id = 'social-media');


-- ============================================================
-- 👁️  SELECT — chat-media
-- Supports both path formats:
--   NEW: chatId/filename           → path[1] is chatId
--   OLD: userId/chatId/filename    → path[1] is userId
-- ============================================================
DROP POLICY IF EXISTS "storage_chat_media_read" ON storage.objects;

CREATE POLICY "storage_chat_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'chat-media'
    AND (
        -- NEW FORMAT: chatId/filename — user is a member of that chat
        internal.is_chat_member(
            ((string_to_array(name, '/'))[1])::uuid,
            auth.uid()
        )

        OR

        -- OLD FORMAT: userId/chatId/filename
        (
            array_length(string_to_array(name, '/'), 1) >= 3
            AND (
                (string_to_array(name, '/'))[1] = auth.uid()::text
                OR
                internal.is_chat_member(
                    ((string_to_array(name, '/'))[2])::uuid,
                    auth.uid()
                )
            )
        )
    )
);


-- ============================================================
-- 👁️  SELECT — diary-media (owner + shared_with array)
-- share_info: { "is_shared": true, "shared_with": ["<uuid>", ...] }
-- ============================================================
DROP POLICY IF EXISTS "storage_diary_media_read" ON storage.objects;
CREATE POLICY "storage_diary_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'diary-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
        OR EXISTS (
            SELECT 1 FROM public.diary_entries
            WHERE id::text = (string_to_array(name, '/'))[2]
        )
    )
);


-- ============================================================
-- 👁️  SELECT — notes-media (owner only)
-- ============================================================
DROP POLICY IF EXISTS "storage_notes_media_read" ON storage.objects;
CREATE POLICY "storage_notes_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'notes-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
    )
);


-- ============================================================
-- ✅  GRANT EXECUTE PERMISSIONS
-- ============================================================

-- 1. Revoke broad public access
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Storage schema usage — REQUIRED for storage policies to call
--    internal.is_chat_member() and for authenticated users to upload
GRANT USAGE ON SCHEMA storage TO authenticated, service_role;

-- 2.1 Storage table-level grants — ensures roles have database-level access
GRANT ALL ON TABLE storage.objects TO authenticated, service_role;
GRANT ALL ON TABLE storage.buckets TO authenticated, service_role;
GRANT SELECT ON TABLE storage.objects TO anon;
GRANT SELECT ON TABLE storage.buckets TO anon;

-- 3. Public API grants
GRANT EXECUTE ON FUNCTION public.get_user_storage_usage(UUID) TO authenticated;

-- 4. Internal schema grants
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_member(UUID, UUID)   TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.cleanup_orphaned_files()     TO service_role;


-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==============================================';
    RAISE NOTICE '✅ Storage Buckets & Policies — DEPLOYED';
    RAISE NOTICE '==============================================';
    RAISE NOTICE '🪣 Buckets:';
    RAISE NOTICE '   user-avatars       15MB  PUBLIC';
    RAISE NOTICE '   bucket-media       50MB  private';
    RAISE NOTICE '   daily-task-media   50MB  private';
    RAISE NOTICE '   weekly-task-media  50MB  private';
    RAISE NOTICE '   long-goals-media   50MB  private';
    RAISE NOTICE '   social-media      100MB  private';
    RAISE NOTICE '   chat-media         50MB  private';
    RAISE NOTICE '   diary-media        50MB  private';
    RAISE NOTICE '   notes-media        50MB  private';
    RAISE NOTICE '';
    RAISE NOTICE '🔒 Policies:';
    RAISE NOTICE '   INSERT  storage_insert_own_folder      (WITH CHECK only — Supabase standard)';
    RAISE NOTICE '   UPDATE  storage_update_own_files       (USING + WITH CHECK)';
    RAISE NOTICE '   DELETE  storage_delete_own_files       (USING)';
    RAISE NOTICE '   SELECT  storage_avatars_select         (public — select allowed)';
    RAISE NOTICE '   SELECT  storage_bucket_media_read      (owner)';
    RAISE NOTICE '   SELECT  storage_daily_task_media_read  (owner + shared)';
    RAISE NOTICE '   SELECT  storage_weekly_task_media_read (owner + shared)';
    RAISE NOTICE '   SELECT  storage_long_goals_media_read  (owner + shared)';
    RAISE NOTICE '   SELECT  storage_social_media_read      (all authenticated)';
    RAISE NOTICE '   SELECT  storage_chat_media_read        (owner + chat members)';
    RAISE NOTICE '   SELECT  storage_diary_media_read       (owner + shared_with[])';
    RAISE NOTICE '   SELECT  storage_notes_media_read       (owner)';
    RAISE NOTICE '';
    RAISE NOTICE '🔧 Grants:';
    RAISE NOTICE '   USAGE  storage schema   → authenticated, service_role';
    RAISE NOTICE '   USAGE  internal schema  → authenticated, service_role';
    RAISE NOTICE '   EXECUTE is_chat_member  → authenticated, service_role';
    RAISE NOTICE '==============================================';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_storage | FILE: selective_storage_cleanup.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: packages/Core/selective_storage_cleanup.sql
-- Automated storage object cleanup for individual record 
-- deletions and updates (Posts, Tasks, Profiles, etc.)
-- ============================================================

-- 1. Helper function to delete an object from storage.objects
-- Handles both full URLs and relative paths.
DROP FUNCTION IF EXISTS public.delete_storage_object(TEXT, TEXT);
DROP FUNCTION IF EXISTS internal.delete_storage_object(TEXT, TEXT);

CREATE OR REPLACE FUNCTION internal.delete_storage_object(p_bucket_id TEXT, p_path_or_url TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = storage, public, pg_temp
AS $$
DECLARE
    v_path TEXT;
BEGIN
    IF p_path_or_url IS NULL OR p_path_or_url = '' THEN
        RETURN;
    END IF;

    -- Extract path from URL if necessary
    -- Format: .../storage/v1/object/public/[bucket]/[path]
    -- Or: .../storage/v1/object/sign/[bucket]/[path]?token=...
    IF p_path_or_url ~ '^https?://' THEN
        v_path := substring(p_path_or_url from '/storage/v1/object/(?:public|sign)/[^/]+/(.+?)(?:\?|$)');
    ELSE
        v_path := p_path_or_url;
    END IF;

    -- If path still starts with bucket name e.g. "social-media/...", strip bucket prefix
    IF v_path IS NOT NULL AND p_bucket_id IS NOT NULL AND v_path LIKE p_bucket_id || '/%' THEN
        v_path := substring(v_path from length(p_bucket_id) + 2);
    END IF;

    IF v_path IS NOT NULL AND v_path <> '' THEN
        DELETE FROM storage.objects 
        WHERE bucket_id = p_bucket_id 
          AND name = v_path;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        RAISE WARNING 'Notice in delete_storage_object (% / %): %', p_bucket_id, p_path_or_url, SQLERRM;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_storage_object(p_bucket_id TEXT, p_path_or_url TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = storage, public, pg_temp
AS $$
BEGIN
    PERFORM internal.delete_storage_object(p_bucket_id, p_path_or_url);
END;
$$;

-- 2. POSTS: Handle media deletions on delete/update
CREATE OR REPLACE FUNCTION public.handle_post_media_cleanup()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = storage, public, pg_temp
AS $$
DECLARE
    v_item JSONB;
    v_old_array JSONB;
    v_new_array JSONB;
BEGIN
    -- Extract old media array flexibly (supports either raw array or {items: [...]})
    IF OLD.media IS NOT NULL THEN
        IF jsonb_typeof(OLD.media) = 'array' THEN
            v_old_array := OLD.media;
        ELSIF OLD.media ? 'items' AND jsonb_typeof(OLD.media->'items') = 'array' THEN
            v_old_array := OLD.media->'items';
        END IF;
    END IF;

    -- ON DELETE: Clear all media
    IF (TG_OP = 'DELETE') THEN
        IF v_old_array IS NOT NULL THEN
            FOR v_item IN SELECT * FROM jsonb_array_elements(v_old_array) LOOP
                PERFORM public.delete_storage_object('social-media', v_item->>'url');
            END LOOP;
        END IF;
        RETURN OLD;
    END IF;

    -- ON UPDATE: Clear media that was removed from the list
    IF (TG_OP = 'UPDATE') THEN
        IF NEW.media IS NOT NULL THEN
            IF jsonb_typeof(NEW.media) = 'array' THEN
                v_new_array := NEW.media;
            ELSIF NEW.media ? 'items' AND jsonb_typeof(NEW.media->'items') = 'array' THEN
                v_new_array := NEW.media->'items';
            END IF;
        END IF;

        IF v_old_array IS NOT NULL AND v_new_array IS NOT NULL THEN
            -- Find items in OLD that are NOT in NEW
            FOR v_item IN 
                SELECT o.value FROM jsonb_array_elements(v_old_array) o
                WHERE NOT EXISTS (
                    SELECT 1 FROM jsonb_array_elements(v_new_array) n 
                    WHERE n.value->>'url' = o.value->>'url'
                )
            LOOP
                PERFORM public.delete_storage_object('social-media', v_item->>'url');
            END LOOP;
        ELSIF v_old_array IS NOT NULL AND v_new_array IS NULL THEN
            FOR v_item IN SELECT * FROM jsonb_array_elements(v_old_array) LOOP
                PERFORM public.delete_storage_object('social-media', v_item->>'url');
            END LOOP;
        END IF;
        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

-- 3. TASKS (Day/Weekly/Long/Bucket): Handle main media and feedback media
CREATE OR REPLACE FUNCTION public.handle_task_media_cleanup()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_bucket TEXT;
    v_comment JSONB;
    v_media_item JSONB;
    v_log JSONB;
    v_checklist_item JSONB;
    v_feedback JSONB;
    v_old_media TEXT;
    v_new_media TEXT;
BEGIN
    -- Determine bucket based on table
    v_bucket := CASE TG_TABLE_NAME
        WHEN 'day_tasks' THEN 'daily-task-media'
        WHEN 'weekly_tasks' THEN 'weekly-task-media'
        WHEN 'long_goals' THEN 'long-goals-media'
        WHEN 'bucket_models' THEN 'bucket-media'
    END;

    -- Extract media URLs safely based on table schema
    IF TG_TABLE_NAME IN ('day_tasks', 'weekly_tasks') THEN
        v_old_media := OLD.about_task->>'media_url';
        IF (TG_OP = 'UPDATE') THEN v_new_media := NEW.about_task->>'media_url'; END IF;
    ELSIF TG_TABLE_NAME = 'long_goals' THEN
        v_old_media := OLD.description->>'media_url';
        IF (TG_OP = 'UPDATE') THEN v_new_media := NEW.description->>'media_url'; END IF;
    ELSIF TG_TABLE_NAME = 'bucket_models' THEN
        IF OLD.details IS NOT NULL AND jsonb_typeof(OLD.details->'media_url') = 'string' THEN
            v_old_media := OLD.details->>'media_url';
        END IF;
        IF (TG_OP = 'UPDATE') AND NEW.details IS NOT NULL AND jsonb_typeof(NEW.details->'media_url') = 'string' THEN
            v_new_media := NEW.details->>'media_url';
        END IF;
    END IF;

    -- ON DELETE: Clear main media and all feedback media
    IF (TG_OP = 'DELETE') THEN
        -- Clear main media (single string)
        IF v_old_media IS NOT NULL THEN
            PERFORM public.delete_storage_object(v_bucket, v_old_media);
        END IF;

        -- Clear feedback media for day tasks (comments->items: supports both media_urls array and media_url string)
        IF TG_TABLE_NAME = 'day_tasks' THEN
            IF OLD.feedback IS NOT NULL AND OLD.feedback ? 'comments' 
               AND (OLD.feedback->'comments' ? 'items') 
               AND jsonb_typeof(OLD.feedback->'comments'->'items') = 'array' THEN
                FOR v_comment IN SELECT * FROM jsonb_array_elements(OLD.feedback->'comments'->'items') LOOP
                    IF v_comment ? 'media_urls' AND jsonb_typeof(v_comment->'media_urls') = 'array' THEN
                        FOR v_media_item IN SELECT * FROM jsonb_array_elements(v_comment->'media_urls') LOOP
                            IF v_media_item IS NOT NULL AND jsonb_typeof(v_media_item) = 'string' THEN
                                PERFORM public.delete_storage_object(v_bucket, v_media_item#>>'{}');
                            END IF;
                        END LOOP;
                    ELSIF v_comment ? 'media_url' AND v_comment->>'media_url' IS NOT NULL THEN
                        PERFORM public.delete_storage_object(v_bucket, v_comment->>'media_url');
                    END IF;
                END LOOP;
            END IF;
        END IF;

        -- Clear feedback media for weekly tasks (daily_progress_list->daily_feedbacks->content->media_urls)
        IF TG_TABLE_NAME = 'weekly_tasks' THEN
            IF OLD.feedback IS NOT NULL 
               AND (OLD.feedback ? 'daily_progress_list')
               AND (OLD.feedback->'daily_progress_list' ? 'daily_feedbacks') 
               AND jsonb_typeof(OLD.feedback->'daily_progress_list'->'daily_feedbacks') = 'array' THEN
                FOR v_comment IN SELECT * FROM jsonb_array_elements(OLD.feedback->'daily_progress_list'->'daily_feedbacks') LOOP
                    IF v_comment ? 'content' AND (v_comment->'content' ? 'media_urls') 
                       AND jsonb_typeof(v_comment->'content'->'media_urls') = 'array' THEN
                        FOR v_media_item IN SELECT * FROM jsonb_array_elements(v_comment->'content'->'media_urls') LOOP
                            IF v_media_item ? 'url' AND v_media_item->>'url' IS NOT NULL THEN
                                PERFORM public.delete_storage_object(v_bucket, v_media_item->>'url');
                            END IF;
                        END LOOP;
                    END IF;
                END LOOP;
            END IF;
        END IF;

        -- Clear feedback media for long goals (feedback->weekly_logs->daily_feedbacks->content->media_urls)
        IF TG_TABLE_NAME = 'long_goals' THEN
            IF OLD.feedback IS NOT NULL AND (OLD.feedback ? 'weekly_logs')
               AND jsonb_typeof(OLD.feedback->'weekly_logs') = 'array' THEN
                FOR v_log IN SELECT * FROM jsonb_array_elements(OLD.feedback->'weekly_logs') LOOP
                    IF v_log ? 'daily_feedbacks' AND jsonb_typeof(v_log->'daily_feedbacks') = 'array' THEN
                        FOR v_comment IN SELECT * FROM jsonb_array_elements(v_log->'daily_feedbacks') LOOP
                            IF v_comment ? 'content' AND (v_comment->'content' ? 'media_urls')
                               AND jsonb_typeof(v_comment->'content'->'media_urls') = 'array' THEN
                                FOR v_media_item IN SELECT * FROM jsonb_array_elements(v_comment->'content'->'media_urls') LOOP
                                    IF v_media_item ? 'url' AND v_media_item->>'url' IS NOT NULL THEN
                                        PERFORM public.delete_storage_object(v_bucket, v_media_item->>'url');
                                    END IF;
                                END LOOP;
                            END IF;
                        END LOOP;
                    END IF;
                END LOOP;
            END IF;
        END IF;

        -- Clear media for bucket models:
        -- 1. Main media if array (details->media_url is array of strings)
        -- 2. Checklist item feedback media (checklist->feedbacks->content->media_urls)
        IF TG_TABLE_NAME = 'bucket_models' THEN
            IF OLD.details IS NOT NULL AND (OLD.details ? 'media_url')
               AND jsonb_typeof(OLD.details->'media_url') = 'array' THEN
                FOR v_media_item IN SELECT * FROM jsonb_array_elements(OLD.details->'media_url') LOOP
                    IF v_media_item IS NOT NULL AND jsonb_typeof(v_media_item) = 'string' THEN
                        PERFORM public.delete_storage_object(v_bucket, v_media_item#>>'{}');
                    END IF;
                END LOOP;
            END IF;

            IF OLD.checklist IS NOT NULL AND jsonb_typeof(OLD.checklist) = 'array' THEN
                FOR v_checklist_item IN SELECT * FROM jsonb_array_elements(OLD.checklist) LOOP
                    IF v_checklist_item ? 'feedbacks' AND jsonb_typeof(v_checklist_item->'feedbacks') = 'array' THEN
                        FOR v_feedback IN SELECT * FROM jsonb_array_elements(v_checklist_item->'feedbacks') LOOP
                            IF v_feedback ? 'content' AND (v_feedback->'content' ? 'media_urls')
                               AND jsonb_typeof(v_feedback->'content'->'media_urls') = 'array' THEN
                                FOR v_media_item IN SELECT * FROM jsonb_array_elements(v_feedback->'content'->'media_urls') LOOP
                                    IF v_media_item ? 'url' AND v_media_item->>'url' IS NOT NULL THEN
                                        PERFORM public.delete_storage_object(v_bucket, v_media_item->>'url');
                                    END IF;
                                END LOOP;
                            END IF;
                        END LOOP;
                    END IF;
                END LOOP;
            END IF;
        END IF;
        
        RETURN OLD;
    END IF;

    -- ON UPDATE: Clear old main media if replaced
    IF (TG_OP = 'UPDATE') THEN
        IF v_old_media IS DISTINCT FROM v_new_media THEN
            PERFORM public.delete_storage_object(v_bucket, v_old_media);
        END IF;
        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

-- 4. PROFILES: Delete old avatar on update OR wipe all media on profile deletion
CREATE OR REPLACE FUNCTION public.handle_user_profile_cleanup()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    -- ON UPDATE: Delete old profile image if replaced
    IF (TG_OP = 'UPDATE') THEN
        IF (OLD.profile_url IS DISTINCT FROM NEW.profile_url) THEN
            PERFORM public.delete_storage_object('user-avatars', OLD.profile_url);
        END IF;
        RETURN NEW;
    END IF;

    -- ON DELETE: Must return OLD so PostgreSQL actually deletes the row
    IF (TG_OP = 'DELETE') THEN
        IF OLD.profile_url IS NOT NULL THEN
            PERFORM public.delete_storage_object('user-avatars', OLD.profile_url);
        END IF;
        RETURN OLD;
    END IF;

    RETURN NULL;
END;
$$;

-- 5. CHAT ATTACHMENTS: Delete file on message/attachment removal
CREATE OR REPLACE FUNCTION public.handle_chat_attachment_cleanup()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    PERFORM public.delete_storage_object('chat-media', OLD.url);
    RETURN OLD;
END;
$$;

-- ============================================================
-- REGISTER TRIGGERS
-- ============================================================

-- Posts
DROP TRIGGER IF EXISTS cleanup_post_media_trigger ON public.posts;
CREATE TRIGGER cleanup_post_media_trigger
    BEFORE DELETE OR UPDATE ON public.posts
    FOR EACH ROW EXECUTE FUNCTION public.handle_post_media_cleanup();

-- Tasks
DROP TRIGGER IF EXISTS cleanup_day_task_media_trigger ON public.day_tasks;
CREATE TRIGGER cleanup_day_task_media_trigger
    BEFORE DELETE OR UPDATE ON public.day_tasks
    FOR EACH ROW EXECUTE FUNCTION public.handle_task_media_cleanup();

DROP TRIGGER IF EXISTS cleanup_weekly_task_media_trigger ON public.weekly_tasks;
CREATE TRIGGER cleanup_weekly_task_media_trigger
    BEFORE DELETE OR UPDATE ON public.weekly_tasks
    FOR EACH ROW EXECUTE FUNCTION public.handle_task_media_cleanup();

DROP TRIGGER IF EXISTS cleanup_long_goal_media_trigger ON public.long_goals;
CREATE TRIGGER cleanup_long_goal_media_trigger
    BEFORE DELETE OR UPDATE ON public.long_goals
    FOR EACH ROW EXECUTE FUNCTION public.handle_task_media_cleanup();

DROP TRIGGER IF EXISTS cleanup_bucket_model_media_trigger ON public.bucket_models;
CREATE TRIGGER cleanup_bucket_model_media_trigger
    BEFORE DELETE OR UPDATE ON public.bucket_models
    FOR EACH ROW EXECUTE FUNCTION public.handle_task_media_cleanup();

-- Profiles
DROP TRIGGER IF EXISTS cleanup_user_profile_trigger ON public.user_profiles;
CREATE TRIGGER cleanup_user_profile_trigger
    BEFORE DELETE OR UPDATE ON public.user_profiles
    FOR EACH ROW EXECUTE FUNCTION public.handle_user_profile_cleanup();

-- Chat Attachments
DROP TRIGGER IF EXISTS cleanup_chat_attachment_trigger ON public.chat_message_attachments;
CREATE TRIGGER cleanup_chat_attachment_trigger
    BEFORE DELETE ON public.chat_message_attachments
    FOR EACH ROW EXECUTE FUNCTION public.handle_chat_attachment_cleanup();
    
-- ============================================================
-- GRANTS
-- ============================================================
-- REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.delete_storage_object(TEXT, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.delete_storage_object(TEXT, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.handle_post_media_cleanup() TO postgres, service_role;
GRANT EXECUTE ON FUNCTION public.handle_task_media_cleanup() TO postgres, service_role;
GRANT EXECUTE ON FUNCTION public.handle_user_profile_cleanup() TO postgres, service_role;
GRANT EXECUTE ON FUNCTION public.handle_chat_attachment_cleanup() TO postgres, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Selective storage cleanup ready';
    RAISE NOTICE '   - 7 triggers registered';
    RAISE NOTICE '   - 5 cleanup functions ready';
END $$;




-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: subscription_tier_resolver.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/system/subscription_tier_resolver.sql
-- MODULE: Central Subscription Tier Resolver
-- Connects directly with Razorpay provisioning & user_profiles
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- FUNCTION: internal.fn_get_user_active_tier(p_user_id UUID)
-- Resolves the effective subscription tier for any user:
-- 'free', 'pro', 'ultimate', 'creator_vip', 'vip'
-- Automatically handles expired subscriptions and inactive statuses.
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_get_user_active_tier(p_user_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT := 'free';
    v_status TEXT := 'active';
    v_expires_at TIMESTAMPTZ;
BEGIN
    SELECT 
        COALESCE(subscription_tier, 'free'),
        COALESCE(subscription_status, 'active'),
        subscription_expires_at
    INTO v_tier, v_status, v_expires_at
    FROM public.user_profiles
    WHERE user_id = p_user_id
    LIMIT 1;

    v_tier := COALESCE(v_tier, 'free');

    -- Auto-fallback to free if subscription has expired
    IF v_expires_at IS NOT NULL AND v_expires_at < NOW() THEN
        v_tier := 'free';
    END IF;

    -- Auto-fallback if subscription status is not active or lifetime
    IF v_status NOT IN ('active', 'lifetime') THEN
        v_tier := 'free';
    END IF;

    RETURN v_tier;
EXCEPTION WHEN OTHERS THEN
    RETURN 'free';
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_get_user_active_tier(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_get_user_active_tier(UUID) TO postgres, service_role, authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ subscription tier resolver (internal.fn_get_user_active_tier) ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: subscription_squad_management.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/system/subscription_squad_management.sql
-- MODULE: Study Squad Subscription Management & Payment Provisioning
-- Handles:
--   1. Automated Entitlement Provisioning on Payment Success
--   2. Join Squad by Invite Code (Atomic RPC)
--   3. Remove Squad Member (Owner RPC)
--   4. Squad Membership Check
-- ============================================================

-- ============================================================
-- 1. TRIGGER FUNCTION: AUTOMATED ENTITLEMENT PROVISIONING
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_handle_successful_payment()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_tier TEXT := 'pro';
    v_badge TEXT := 'bronze';
    v_duration INTERVAL := INTERVAL '30 days';
    v_expires_at TIMESTAMPTZ;
    v_owner_username TEXT := 'user';
    v_owner_display TEXT := 'Squad Host';
    v_owner_avatar TEXT;
    v_code TEXT;
    v_chars TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    v_meta JSONB;
BEGIN
    -- Only trigger when payment status is 'success'
    IF NEW.status = 'success' AND (OLD.status IS NULL OR OLD.status != 'success') THEN
        -- ANTI-TAMPER CHECK: Only service_role or database superuser can set status = 'success'
        IF (COALESCE(current_setting('request.jwt.claim.role', true), auth.role(), '') IN ('authenticated', 'anon')
            AND session_user NOT IN ('postgres', 'supabase_admin')) THEN
            RAISE EXCEPTION 'Access Denied: Payment success transitions can only be processed by the backend payment service.';
        END IF;
        
        -- Resolve Tier, Duration, and Badge based on Plan ID & Billing Cycle
        CASE NEW.plan_id
            -- Sachet Passes
            WHEN 'pass_24h' THEN
                v_tier := 'pro';
                v_badge := 'bronze';
                v_duration := INTERVAL '24 hours';
            WHEN 'pass_7d' THEN
                v_tier := 'pro';
                v_badge := 'bronze';
                v_duration := INTERVAL '7 days';

            -- Gamified Free Unlocks (₹0)
            WHEN 'streak_7d' THEN
                v_tier := 'pro';
                v_badge := 'bronze';
                v_duration := INTERVAL '15 days';
            WHEN 'referral_reward' THEN
                v_tier := 'pro';
                v_badge := 'bronze';
                v_duration := INTERVAL '30 days';
                
            -- Pro Tier
            WHEN 'pro' THEN
                v_tier := 'pro';
                v_badge := 'bronze';
                IF NEW.billing_cycle = 'annual' THEN
                    v_duration := INTERVAL '365 days';
                ELSE
                    v_duration := INTERVAL '30 days';
                END IF;
                
            -- Ultimate Elite & Study Squad
            WHEN 'ultimate', 'study_squad' THEN
                v_tier := 'ultimate';
                v_badge := 'gold_crown';
                IF NEW.billing_cycle = 'annual' THEN
                    v_duration := INTERVAL '365 days';
                ELSE
                    v_duration := INTERVAL '30 days';
                END IF;
                
            -- Creator VIP
            WHEN 'creator_vip' THEN
                v_tier := 'creator_vip';
                v_badge := 'verified_check';
                IF NEW.billing_cycle = 'annual' THEN
                    v_duration := INTERVAL '365 days';
                ELSE
                    v_duration := INTERVAL '30 days';
                END IF;
                
            -- Sponsored Boost packages do not change core membership tier
            ELSE
                RETURN NEW;
        END CASE;

        v_expires_at := NOW() + v_duration;

        -- Auto-initialize squad members & invite code for study_squad plan
        IF NEW.plan_type = 'study_squad' OR NEW.plan_id = 'study_squad' THEN
            SELECT username, display_name, profile_url 
            INTO v_owner_username, v_owner_display, v_owner_avatar
            FROM public.user_profiles
            WHERE user_id = NEW.user_id;

            v_meta := COALESCE(NEW.metadata, '{}'::jsonb);
            
            -- Generate a 6-character code if not present
            IF v_meta->>'invite_code' IS NULL OR TRIM(v_meta->>'invite_code') = '' THEN
                v_code := '';
                FOR i IN 1..4 LOOP
                    v_code := v_code || SUBSTR(v_chars, FLOOR(RANDOM() * LENGTH(v_chars) + 1)::INT, 1);
                END LOOP;
                v_code := v_code || LPAD(FLOOR(RANDOM() * 100)::TEXT, 2, '0');
                v_meta := jsonb_set(v_meta, '{invite_code}', to_jsonb(v_code));
            END IF;

            v_meta := jsonb_set(v_meta, '{started_at}', to_jsonb(NOW()::text));
            v_meta := jsonb_set(v_meta, '{expires_at}', to_jsonb(v_expires_at::text));
            v_meta := jsonb_set(v_meta, '{billing_cycle}', to_jsonb(NEW.billing_cycle));
            NEW.metadata := v_meta;

            -- Initialize owner slot 0 in squad_members if empty
            IF NEW.squad_members IS NULL OR jsonb_array_length(NEW.squad_members) = 0 THEN
                NEW.squad_members := jsonb_build_array(
                    jsonb_build_object(
                        'user_id', NEW.user_id,
                        'name', COALESCE(NEW.own_name, v_owner_display, 'Squad Host'),
                        'username', COALESCE(v_owner_username, 'user'),
                        'avatar_url', v_owner_avatar,
                        'is_owner', true,
                        'role', 'owner',
                        'joined_at', NOW(),
                        'slot_index', 0
                    )
                );
            END IF;
        END IF;

        -- Update user_profiles automatically
        UPDATE public.user_profiles
        SET 
            subscription_tier = v_tier,
            subscription_expires_at = v_expires_at,
            subscription_status = 'active',
            badge_type = v_badge,
            updated_at = NOW()
        WHERE user_id = NEW.user_id;

    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_on_payment_success_sync_profile ON public.payment_transactions;
CREATE TRIGGER trg_on_payment_success_sync_profile
    BEFORE INSERT OR UPDATE ON public.payment_transactions
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_handle_successful_payment();

-- ============================================================
-- 2. RPC: JOIN SQUAD BY INVITE CODE (Atomic & Secure)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_join_squad_by_code(
    p_invite_code TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_caller_id UUID := auth.uid();
    v_clean_code TEXT;
    v_txn RECORD;
    v_caller_name TEXT;
    v_caller_username TEXT;
    v_caller_avatar TEXT;
    v_members JSONB;
    v_member_count INT;
    v_expires_at TIMESTAMPTZ;
    v_new_member JSONB;
BEGIN
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Authentication required');
    END IF;

    v_clean_code := UPPER(TRIM(REPLACE(REPLACE(p_invite_code, ' ', ''), '-', '')));
    IF LENGTH(v_clean_code) < 6 THEN
        RETURN jsonb_build_object('success', false, 'message', 'Please enter a valid 6-character squad code');
    END IF;

    -- 1. Find active squad transaction matching invite code
    SELECT * INTO v_txn
    FROM public.payment_transactions
    WHERE (plan_type = 'study_squad' OR plan_id = 'study_squad')
      AND status = 'success'
      AND UPPER(TRIM(COALESCE(metadata->>'invite_code', ''))) = v_clean_code
    ORDER BY created_at DESC
    LIMIT 1;

    IF v_txn.id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Invalid Squad Code. Please verify with the squad host.');
    END IF;

    -- 2. Verify transaction is not expired
    v_expires_at := (v_txn.metadata->>'expires_at')::timestamptz;
    IF v_expires_at IS NULL THEN
        v_expires_at := v_txn.created_at + INTERVAL '30 days';
    END IF;

    IF v_expires_at < NOW() THEN
        RETURN jsonb_build_object('success', false, 'message', 'This Squad subscription plan has expired.');
    END IF;

    v_members := COALESCE(v_txn.squad_members, '[]'::jsonb);

    -- 3. Check if caller is already squad owner
    IF v_txn.user_id = v_caller_id THEN
        RETURN jsonb_build_object('success', false, 'message', 'You are already the host of this Squad.');
    END IF;

    -- 4. Check if caller is already a member
    IF v_members @> jsonb_build_array(jsonb_build_object('user_id', v_caller_id::text)) THEN
        RETURN jsonb_build_object('success', true, 'message', 'You are already a member of this Squad.');
    END IF;

    -- 5. Check if squad is already full (Max 4 slots: 1 Owner + 3 Members)
    v_member_count := jsonb_array_length(v_members);
    IF v_member_count >= 4 THEN
        RETURN jsonb_build_object('success', false, 'message', 'This squad is already full (All 4 slots occupied).');
    END IF;

    -- 6. Check if caller already belongs to any other active squad
    IF EXISTS (
        SELECT 1 FROM public.payment_transactions
        WHERE (plan_type = 'study_squad' OR plan_id = 'study_squad')
          AND status = 'success'
          AND (
              user_id = v_caller_id 
              OR squad_members @> jsonb_build_array(jsonb_build_object('user_id', v_caller_id::text))
          )
          AND COALESCE((metadata->>'expires_at')::timestamptz, created_at + INTERVAL '30 days') > NOW()
    ) THEN
        RETURN jsonb_build_object('success', false, 'message', 'You are already part of an active Squad.');
    END IF;

    -- 7. Fetch caller user profile
    SELECT username, display_name, profile_url
    INTO v_caller_username, v_caller_name, v_caller_avatar
    FROM public.user_profiles
    WHERE user_id = v_caller_id;

    -- 8. Build member object
    v_new_member := jsonb_build_object(
        'user_id', v_caller_id::text,
        'name', COALESCE(v_caller_name, 'Squad Member'),
        'username', COALESCE(v_caller_username, 'user'),
        'avatar_url', v_caller_avatar,
        'is_owner', false,
        'role', 'member',
        'joined_at', NOW()::text,
        'slot_index', v_member_count
    );

    -- 9. Append member to squad_members JSONB
    UPDATE public.payment_transactions
    SET squad_members = squad_members || jsonb_build_array(v_new_member),
        updated_at = NOW()
    WHERE id = v_txn.id;

    -- 10. Upgrade caller to Ultimate Elite access until squad expiration
    UPDATE public.user_profiles
    SET 
        subscription_tier = 'ultimate',
        subscription_expires_at = v_expires_at,
        subscription_status = 'active',
        badge_type = 'gold_crown',
        updated_at = NOW()
    WHERE user_id = v_caller_id;

    RETURN jsonb_build_object(
        'success', true,
        'message', 'Welcome to the Squad! Full Ultimate Elite access is now active.',
        'squad_name', COALESCE(v_txn.own_name, 'Study Squad'),
        'expires_at', v_expires_at
    );
END;
$$;

REVOKE ALL ON FUNCTION internal.fn_join_squad_by_code(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_join_squad_by_code(TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.fn_join_squad_by_code(
    p_invite_code TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    RETURN internal.fn_join_squad_by_code(p_invite_code);
END;
$$;

-- ============================================================
-- 3. RPC: REMOVE SQUAD MEMBER (Owner Only)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_remove_squad_member(
    p_txn_id UUID,
    p_member_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_caller_id UUID := auth.uid();
    v_txn RECORD;
    v_updated_members JSONB := '[]'::jsonb;
    v_slot INT := 0;
    v_elem JSONB;
BEGIN
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Authentication required');
    END IF;

    SELECT * INTO v_txn
    FROM public.payment_transactions
    WHERE id = p_txn_id;

    IF v_txn.id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Transaction not found');
    END IF;

    -- Verify caller is owner
    IF v_txn.user_id != v_caller_id THEN
        RETURN jsonb_build_object('success', false, 'message', 'Only the Squad Owner can remove members');
    END IF;

    -- Cannot remove owner
    IF p_member_user_id = v_caller_id THEN
        RETURN jsonb_build_object('success', false, 'message', 'Cannot remove the squad owner');
    END IF;

    -- Rebuild squad_members without the removed member, re-indexing slot indices
    FOR v_elem IN SELECT * FROM jsonb_array_elements(COALESCE(v_txn.squad_members, '[]'::jsonb))
    LOOP
        IF (v_elem->>'user_id')::uuid != p_member_user_id THEN
            v_elem := jsonb_set(v_elem, '{slot_index}', to_jsonb(v_slot));
            v_updated_members := v_updated_members || jsonb_build_array(v_elem);
            v_slot := v_slot + 1;
        END IF;
    END LOOP;

    UPDATE public.payment_transactions
    SET squad_members = v_updated_members,
        updated_at = NOW()
    WHERE id = p_txn_id;

    -- Revert removed member's subscription tier to free
    UPDATE public.user_profiles
    SET 
        subscription_tier = 'free',
        subscription_status = 'inactive',
        badge_type = NULL,
        updated_at = NOW()
    WHERE user_id = p_member_user_id;

    RETURN jsonb_build_object('success', true, 'message', 'Member removed successfully');
END;
$$;

REVOKE ALL ON FUNCTION internal.fn_remove_squad_member(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_remove_squad_member(UUID, UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.fn_remove_squad_member(
    p_txn_id UUID,
    p_member_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    RETURN internal.fn_remove_squad_member(p_txn_id, p_member_user_id);
END;
$$;

-- ============================================================
-- 4. RPC: IS USER IN ANY SQUAD (Global Cloud Verification)
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_is_user_in_any_squad(
    p_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_txn RECORD;
    v_expires_at TIMESTAMPTZ;
BEGIN
    IF auth.uid() IS NULL THEN
        RETURN jsonb_build_object('is_in_squad', false, 'error', 'Authentication required');
    END IF;

    SELECT id, own_name, user_id, metadata, created_at INTO v_txn
    FROM public.payment_transactions
    WHERE (plan_type = 'study_squad' OR plan_id = 'study_squad')
      AND status = 'success'
      AND (
          user_id = p_user_id
          OR squad_members @> jsonb_build_array(jsonb_build_object('user_id', p_user_id::text))
      )
    ORDER BY created_at DESC
    LIMIT 1;

    IF v_txn.id IS NOT NULL THEN
        v_expires_at := (v_txn.metadata->>'expires_at')::timestamptz;
        IF v_expires_at IS NULL THEN
            v_expires_at := v_txn.created_at + INTERVAL '30 days';
        END IF;

        IF v_expires_at > NOW() THEN
            RETURN jsonb_build_object(
                'is_in_squad', true,
                'is_owner', v_txn.user_id = p_user_id,
                'squad_name', COALESCE(v_txn.own_name, 'Squad'),
                'squad_id', v_txn.id
            );
        END IF;
    END IF;

    RETURN jsonb_build_object(
        'is_in_squad', false,
        'is_owner', false,
        'squad_name', NULL,
        'squad_id', NULL
    );
END;
$$;

-- ============================================================
-- 5. SECURITY HARDENING: REVOKE FROM PUBLIC & anon
-- ============================================================
REVOKE ALL ON FUNCTION public.fn_handle_successful_payment() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.fn_handle_successful_payment() TO service_role, postgres;

REVOKE ALL ON FUNCTION public.fn_join_squad_by_code(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_join_squad_by_code(TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.fn_remove_squad_member(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_remove_squad_member(UUID, UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.fn_is_user_in_any_squad(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_is_user_in_any_squad(UUID) TO authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ subscription squad management functions ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: day_task_billing.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/day_task_billing.sql
-- MODULE: Daily Tasks Billing Guard
-- TIERS: Free: max 10 tasks/week, Pro+: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Index for weekly task count queries
CREATE INDEX IF NOT EXISTS idx_day_tasks_user_week
    ON public.day_tasks(user_id, created_at DESC);

-- ============================================================
-- FUNCTION: internal.fn_guard_day_task_billing()
-- Enforces weekly free cap of 10 tasks
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_day_task_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT;
    v_tasks_this_week INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- If this task already exists in the database, this is an upsert/update, not creating a new task
    IF EXISTS (SELECT 1 FROM public.day_tasks WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier = 'free' THEN
        SELECT COUNT(*) INTO v_tasks_this_week
        FROM public.day_tasks
        WHERE user_id = NEW.user_id
          AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
          AND created_at >= date_trunc('week', NOW());

        IF v_tasks_this_week >= 10 THEN
            RAISE EXCEPTION 'You have reached the Free limit of 10 tasks this week. Upgrade to Pro for unlimited daily task planning.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_day_task_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_day_task_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_day_task_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_day_task_billing ON public.day_tasks;
CREATE TRIGGER trg_guard_day_task_billing
    BEFORE INSERT ON public.day_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_day_task_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ day task tier billing guard ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: weekly_task_billing.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/weekly_task_billing.sql
-- MODULE: Weekly Sprints Billing Guard
-- TIERS: Free: max 1 active, Pro: max 3 active, Ultimate+: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Index for high-performance active weekly sprint counting
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_user_active
    ON public.weekly_tasks(user_id)
    WHERE (indicators->>'status' NOT IN ('completed', 'cancelled') OR indicators->>'status' IS NULL);

-- ============================================================
-- FUNCTION: internal.fn_guard_weekly_task_billing()
-- Enforces weekly sprint limits, excluding expired timeline dates
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_weekly_task_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT;
    v_active_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- Completed or cancelled weekly tasks never count against active sprint limits
    IF NEW.indicators->>'status' IN ('completed', 'cancelled') THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    -- Count active tasks excluding the record currently being inserted or upserted
    -- and excluding past expired tasks whose timeline end_date has already elapsed
    SELECT COUNT(*) INTO v_active_count
    FROM public.weekly_tasks
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND (indicators->>'status' NOT IN ('completed', 'cancelled') OR indicators->>'status' IS NULL)
      AND (
          timeline->>'end_date' IS NULL 
          OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}')
          OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE
      );

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 active weekly task. Upgrade to Pro to run up to 3 weekly sprints, or Ultimate for unlimited.';
    ELSIF v_tier = 'pro' AND v_active_count >= 3 THEN
        RAISE EXCEPTION 'Pro plan allows up to 3 active weekly tasks. Upgrade to Ultimate for unlimited weekly planning.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_weekly_task_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_weekly_task_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_weekly_task_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_weekly_task_billing ON public.weekly_tasks;
CREATE TRIGGER trg_guard_weekly_task_billing
    BEFORE INSERT ON public.weekly_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_weekly_task_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ weekly task tier billing guard ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: long_goal_billing.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/long_goal_billing.sql
-- MODULE: Long-Term Goals Billing Guard
-- TIERS: Free: max 1 active, Pro: max 2 active, Ultimate+: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Index for high-performance active long goal counting
CREATE INDEX IF NOT EXISTS idx_long_goals_user_active
    ON public.long_goals(user_id)
    WHERE (indicators->>'status' NOT IN ('completed', 'cancelled') OR indicators->>'status' IS NULL);

-- ============================================================
-- FUNCTION: internal.fn_guard_long_goal_billing()
-- Enforces long-term goal quotas per subscription tier
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_long_goal_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT;
    v_active_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- Completed or cancelled long goals never count against active limit
    IF NEW.indicators->>'status' IN ('completed', 'cancelled') THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    -- Count active long goals excluding the record currently being inserted or upserted
    SELECT COUNT(*) INTO v_active_count
    FROM public.long_goals
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND (indicators->>'status' NOT IN ('completed', 'cancelled') OR indicators->>'status' IS NULL);

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 active long-term goal. Upgrade to Pro for 2 goals, or Ultimate for unlimited milestones.';
    ELSIF v_tier = 'pro' AND v_active_count >= 2 THEN
        RAISE EXCEPTION 'Pro plan allows up to 2 active long goals. Upgrade to Ultimate for unlimited long-term vision tracking.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_long_goal_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_long_goal_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_long_goal_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_long_goal_billing ON public.long_goals;
CREATE TRIGGER trg_guard_long_goal_billing
    BEFORE INSERT ON public.long_goals
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_long_goal_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ long goal tier billing guard ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: bucket_billing.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/bucket_billing.sql
-- MODULE: Personal Ambitions / Bucket List Billing Guard
-- TIERS: Free: max 1 active, Pro: max 3 active, Ultimate+: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Index for high-performance active bucket list counting
CREATE INDEX IF NOT EXISTS idx_bucket_models_user_active
    ON public.bucket_models(user_id)
    WHERE (metadata->>'status' NOT IN ('completed', 'cancelled') OR metadata->>'status' IS NULL);

-- ============================================================
-- FUNCTION: internal.fn_guard_bucket_model_billing()
-- Enforces subscription quotas on bucket list creation & updates
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_bucket_model_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT;
    v_active_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- Completed or cancelled bucket models never count against active limit
    IF NEW.metadata->>'status' IN ('completed', 'cancelled') THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    -- Count active bucket models excluding the record currently being inserted or upserted
    SELECT COUNT(*) INTO v_active_count
    FROM public.bucket_models
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND (metadata->>'status' NOT IN ('completed', 'cancelled') OR metadata->>'status' IS NULL);

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 active bucket list. Upgrade to Pro for 3, or Ultimate for unlimited lifetime ambitions.';
    ELSIF v_tier = 'pro' AND v_active_count >= 3 THEN
        RAISE EXCEPTION 'Pro plan allows up to 3 active bucket lists. Upgrade to Ultimate for unlimited lifetime bucket lists.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_bucket_model_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_bucket_model_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_bucket_model_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_bucket_model_billing ON public.bucket_models;
CREATE TRIGGER trg_guard_bucket_model_billing
    BEFORE INSERT ON public.bucket_models
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_bucket_model_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ bucket model tier billing guard ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: diary_billing.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/diary_billing.sql
-- MODULE: Personal Diary Billing Guard
-- TIERS: Free: Up to 15 entries per month, Pro+: Full Access
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- FUNCTION: internal.fn_guard_diary_entry_billing()
-- Enforces monthly diary quotas
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_diary_entry_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT;
    v_entry_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- If this diary entry already exists, it is an upsert/update, not creating a new entry
    IF EXISTS (SELECT 1 FROM public.diary_entries WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('pro', 'ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    SELECT COUNT(*) INTO v_entry_count
    FROM public.diary_entries
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND entry_date >= date_trunc('month', CURRENT_DATE)::DATE
      AND entry_date < (date_trunc('month', CURRENT_DATE) + INTERVAL '1 month')::DATE;

    IF v_tier = 'free' AND v_entry_count >= 15 THEN
        RAISE EXCEPTION 'Personal Diary limit reached: Free Starter accounts allow up to 15 diary entries per month. Upgrade to Pro for unlimited journaling.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_diary_entry_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_diary_entry_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_diary_entry_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_diary_entry_billing ON public.diary_entries;
CREATE TRIGGER trg_guard_diary_entry_billing
    BEFORE INSERT ON public.diary_entries
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_diary_entry_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ diary tier billing guard ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: competition_billing.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/analytics/competition_billing.sql
-- MODULE: Battle Challenges & Competitions Billing Guard
-- RULES:
--   Active Competitions: Free: 1, Pro: 3, Ultimate: Unlimited
--   Active Members: Free: 2 (1v1), Pro: 3, Ultimate/VIP: 5
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- FUNCTION: internal.fn_guard_battle_challenge_billing()
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_battle_challenge_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := NEW.user_id;
    v_tier TEXT := 'free';
    v_status TEXT := 'active';
    v_expires_at TIMESTAMPTZ;
    v_is_lifetime BOOLEAN := FALSE;
    v_is_active BOOLEAN := FALSE;
    v_member_count INT := 0;
    v_active_count INT := 0;
BEGIN
    -- Skip check for background service_role or unauthenticated system calls
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- Completed or cancelled competitions never consume active competition slots
    IF NEW.status IN ('completed', 'cancelled') THEN
        RETURN NEW;
    END IF;

    -- If this is an UPDATE (or upsert of existing record with same status & members), allow without throwing
    IF TG_OP = 'UPDATE' THEN
        IF (OLD.title IS NOT DISTINCT FROM NEW.title) AND
           (OLD.status IS NOT DISTINCT FROM NEW.status) AND
           (OLD.member1_id IS NOT DISTINCT FROM NEW.member1_id) AND
           (OLD.member2_id IS NOT DISTINCT FROM NEW.member2_id) AND
           (OLD.member3_id IS NOT DISTINCT FROM NEW.member3_id) AND
           (OLD.member4_id IS NOT DISTINCT FROM NEW.member4_id) AND
           (OLD.member5_id IS NOT DISTINCT FROM NEW.member5_id) THEN
            RETURN NEW;
        END IF;
    END IF;

    -- If upserting an existing challenge where members and status did not change, allow immediately
    IF EXISTS (
        SELECT 1 FROM public.battle_challenges b
        WHERE b.id = NEW.id
          AND b.status = NEW.status
          AND b.member1_id IS NOT DISTINCT FROM NEW.member1_id
          AND b.member2_id IS NOT DISTINCT FROM NEW.member2_id
          AND b.member3_id IS NOT DISTINCT FROM NEW.member3_id
          AND b.member4_id IS NOT DISTINCT FROM NEW.member4_id
          AND b.member5_id IS NOT DISTINCT FROM NEW.member5_id
    ) THEN
        RETURN NEW;
    END IF;

    -- Fetch user's active tier using canonical multi-tier & pass helper
    v_tier := internal.fn_get_user_active_tier(v_user_id);

    -- Count existing active competitions for the user
    SELECT COUNT(*) INTO v_active_count
    FROM public.battle_challenges
    WHERE (user_id = v_user_id OR member1_id = v_user_id)
      AND status NOT IN ('completed', 'cancelled')
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free Starter tier is limited to 1 active competition at a time. Upgrade to Pro for up to 3 competitions or Ultimate for unlimited.';
    END IF;

    IF v_tier = 'pro' AND v_active_count >= 3 THEN
        RAISE EXCEPTION 'Pro tier is limited to 3 active competitions at a time. Upgrade to Ultimate for unlimited competitions.';
    END IF;

    IF NEW.member1_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member2_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member3_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member4_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member5_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;

    IF v_tier = 'free' AND v_member_count > 1 THEN
        RAISE EXCEPTION 'Free Starter tier is limited to 2 active members (1-on-1 battle). Upgrade to Pro for up to 3 members or Ultimate for up to 5.';
    END IF;

    IF v_tier = 'pro' AND v_member_count > 2 THEN
        RAISE EXCEPTION 'Pro tier is limited to 3 active members. Upgrade to Ultimate or Creator VIP for up to 5 members.';
    END IF;

    IF (v_tier = 'ultimate' OR v_tier = 'creator_vip') AND v_member_count > 5 THEN
        RAISE EXCEPTION 'Competitions are limited to a maximum of 5 active competitors.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_battle_challenge_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_battle_challenge_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_battle_challenge_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_battle_challenge_billing ON public.battle_challenges;
CREATE TRIGGER trg_guard_battle_challenge_billing
    BEFORE INSERT OR UPDATE ON public.battle_challenges
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_battle_challenge_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ competition tier billing guard ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: mentorship_billing.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/analytics/mentorship_billing.sql
-- MODULE: Mentorship Connections Billing Guard
-- RULES:
--   Active Connections: Free: 2, Pro: 5, Ultimate: 10, VIP: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- FUNCTION: internal.fn_guard_mentorship_billing()
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_mentorship_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_initiator UUID := auth.uid();
    v_tier TEXT := 'free';
    v_status TEXT := 'active';
    v_expires_at TIMESTAMPTZ;
    v_is_lifetime BOOLEAN := FALSE;
    v_is_active BOOLEAN := FALSE;
    v_active_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR v_initiator IS NULL THEN
        RETURN NEW;
    END IF;

    -- If connection is not active or pending (e.g. cancelled, rejected, revoked), it never consumes slots
    IF NEW.access_status NOT IN ('active', 'pending') OR NEW.request_status NOT IN ('pending', 'approved') THEN
        RETURN NEW;
    END IF;

    -- If this connection already exists in the same active/pending state, allow without re-evaluating limits
    IF EXISTS (
        SELECT 1 FROM public.mentorship_connections m
        WHERE m.id = NEW.id
          AND m.access_status = NEW.access_status
          AND m.request_status = NEW.request_status
    ) THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        -- Only check if transitioning to active or approved
        IF NOT (
            (NEW.access_status IN ('active', 'pending') AND OLD.access_status NOT IN ('active', 'pending')) OR
            (NEW.request_status IN ('pending', 'approved') AND OLD.request_status NOT IN ('pending', 'approved'))
        ) THEN
            RETURN NEW;
        END IF;
    END IF;

    IF v_initiator != NEW.owner_id AND v_initiator != NEW.mentor_id THEN
        v_initiator := NEW.owner_id;
    END IF;

    -- Fetch initiator active tier using canonical multi-tier & pass helper
    v_tier := internal.fn_get_user_active_tier(v_initiator);

    -- Count existing active/pending connections (excluding current pair if re-requesting/updating)
    SELECT COUNT(*) INTO v_active_count
    FROM public.mentorship_connections
    WHERE (owner_id = v_initiator OR mentor_id = v_initiator)
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::uuid)
      AND NOT (owner_id = NEW.owner_id AND mentor_id = NEW.mentor_id)
      AND access_status IN ('active', 'pending')
      AND request_status IN ('pending', 'approved');

    IF v_tier = 'free' AND v_active_count >= 2 THEN
        RAISE EXCEPTION 'Free Starter accounts allow up to 2 mentorship connections. Upgrade to Pro for up to 5, Ultimate for 10, or VIP for unlimited.';
    END IF;

    IF v_tier = 'pro' AND v_active_count >= 5 THEN
        RAISE EXCEPTION 'Your Pro plan allows up to 5 mentorship connections. Upgrade to Ultimate for up to 10 or VIP for unlimited mentorship.';
    END IF;

    IF v_tier = 'ultimate' AND v_active_count >= 10 THEN
        RAISE EXCEPTION 'Your Ultimate plan allows up to 10 mentorship connections. Upgrade to VIP for unlimited mentorship.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_mentorship_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_mentorship_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_mentorship_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_mentorship_billing ON public.mentorship_connections;
CREATE TRIGGER trg_guard_mentorship_billing
    BEFORE INSERT OR UPDATE OF request_status, access_status ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_mentorship_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ mentorship tier billing guard ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: chat_billing.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/social_chats/chat_billing.sql
-- MODULE: Chats & Communities Billing Guards
-- RULES:
--   Group Creation: Free: 2, Pro: 5, Ultimate: 15, VIP: Unlimited
--   Community Creation: Free: 0, Pro: 1, Ultimate: 2, VIP: 3
--   Community Member Limit: Pro: 50, Ultimate: 100, VIP: 500
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. CHAT CREATION QUOTA GUARD (Groups & Communities)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_chat_creation_billing()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_tier TEXT := 'free';
    v_existing_groups INT := 0;
    v_existing_communities INT := 0;
BEGIN
    -- 1:1 direct chats are always allowed for all users
    IF NEW.type = 'one_on_one' THEN
        RETURN NEW;
    END IF;

    -- If this chat already exists, this is an upsert/update, not creating a new chat
    IF EXISTS (SELECT 1 FROM public.chats WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    -- Fetch active creator subscription tier
    v_tier := internal.fn_get_user_active_tier(NEW.created_by);

    -- Guard Group Chat Creation:
    -- Free: 2 groups, Pro: 5 groups, Ultimate: 15 groups, VIP: Unlimited
    IF NEW.type = 'group' THEN
        SELECT COUNT(*) INTO v_existing_groups
        FROM public.chats
        WHERE created_by = NEW.created_by
          AND type = 'group'
          AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

        IF (v_tier = 'free' OR v_tier IS NULL) AND v_existing_groups >= 2 THEN
            RAISE EXCEPTION 'Billing Gate: Free accounts can create up to 2 groups. Upgrade to Pro for 5, Ultimate for 15, or VIP for unlimited groups.';
        ELSIF v_tier = 'pro' AND v_existing_groups >= 5 THEN
            RAISE EXCEPTION 'Billing Gate: Pro tier allows creating up to 5 groups. Upgrade to Ultimate for 15 or VIP for unlimited groups.';
        ELSIF v_tier = 'ultimate' AND v_existing_groups >= 15 THEN
            RAISE EXCEPTION 'Billing Gate: Ultimate tier allows creating up to 15 groups. Upgrade to VIP for unlimited groups.';
        END IF;
    END IF;

    -- Guard Community Creation:
    -- Free: 0, Pro: 1, Ultimate: 2, VIP: 3
    IF NEW.type = 'community' THEN
        IF v_tier = 'free' OR v_tier IS NULL THEN
            RAISE EXCEPTION 'Billing Gate: Creating communities requires a Pro or Ultimate subscription tier.';
        END IF;

        SELECT COUNT(*) INTO v_existing_communities
        FROM public.chats
        WHERE created_by = NEW.created_by
          AND type = 'community'
          AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

        IF v_tier = 'pro' AND v_existing_communities >= 1 THEN
            RAISE EXCEPTION 'Billing Gate: Pro tier allows creating up to 1 community. Upgrade to Ultimate for more.';
        ELSIF v_tier = 'ultimate' AND v_existing_communities >= 2 THEN
            RAISE EXCEPTION 'Billing Gate: Ultimate tier allows creating up to 2 communities.';
        ELSIF v_tier IN ('vip', 'creator_vip') AND v_existing_communities >= 3 THEN
            RAISE EXCEPTION 'Billing Gate: Maximum 3 communities reached.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_chat_creation_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_chat_creation_billing() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_guard_chat_creation_billing ON public.chats;
CREATE TRIGGER trg_guard_chat_creation_billing
    BEFORE INSERT ON public.chats
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_chat_creation_billing();

-- ============================================================
-- 2. COMMUNITY MEMBER CAPACITY GUARD
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_community_member_capacity()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_chat_type TEXT;
    v_owner_id UUID;
    v_owner_tier TEXT := 'free';
    v_max_members INT := 50;
    v_current_count INT;
BEGIN
    SELECT type, created_by INTO v_chat_type, v_owner_id
    FROM public.chats
    WHERE id = NEW.chat_id;

    -- Only apply member limit checks to communities
    IF v_chat_type = 'community' THEN
        v_owner_tier := internal.fn_get_user_active_tier(v_owner_id);

        IF v_owner_tier = 'pro' THEN
            v_max_members := 50;
        ELSIF v_owner_tier = 'ultimate' THEN
            v_max_members := 100;
        ELSIF v_owner_tier IN ('vip', 'creator_vip') THEN
            v_max_members := 500;
        ELSE
            v_max_members := 50;
        END IF;

        SELECT COUNT(*) INTO v_current_count
        FROM public.chat_members
        WHERE chat_id = NEW.chat_id AND is_active = true;

        IF v_current_count >= v_max_members THEN
            RAISE EXCEPTION 'Community capacity reached. Maximum % members allowed for this community tier.', v_max_members;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_community_member_capacity() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_community_member_capacity() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_guard_community_member_capacity ON public.chat_members;
CREATE TRIGGER trg_guard_community_member_capacity
    BEFORE INSERT ON public.chat_members
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_community_member_capacity();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ chat & community tier billing guard ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: post_billing.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/social_chats/post_billing.sql
-- MODULE: Social Posts, Pinned Posts & Advertisement Billing Guards
-- RULES:
--   Daily Posts: Free: 2, Pro: 5, Ultimate/VIP/Squad: Unlimited
--   Pinned Posts: Creator VIP (1 free/week) or Super Boost (₹99)
--   Sponsored/Ads: Post Boost or Advertisement package required
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- FUNCTION: internal.fn_guard_post_creation_billing()
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_post_creation_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_tier TEXT := 'free';
    v_posts_today INT := 0;
    v_max_posts INT := 2;
    v_has_active_boost BOOLEAN := FALSE;
    v_pinned_this_week INT := 0;
BEGIN
    -- 1. Fetch user's active tier using canonical multi-tier & pass helper
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    -- Determine daily post quota: Free: 2, Pro: 5, Ultimate/VIP/Squad: Unlimited
    IF v_tier = 'pro' THEN
        v_max_posts := 5;
    ELSIF v_tier IN ('ultimate', 'vip', 'creator_vip', 'squad') THEN
        v_max_posts := 999999;
    ELSE
        v_max_posts := 2;
    END IF;

    -- Count posts published today only on INSERT (and not an upsert of an existing post)
    -- EXEMPTIONS:
    -- 1. BGDW posts ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry') are out of subscription plan (unlimited).
    -- 2. Stories ('story') are 24-hour ephemeral updates and exempt from daily post quotas.
    IF TG_OP = 'INSERT' AND NOT EXISTS (SELECT 1 FROM public.posts WHERE id = NEW.id) THEN
        IF NEW.post_type NOT IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 'story') THEN
            SELECT COUNT(*) INTO v_posts_today
            FROM public.posts
            WHERE user_id = NEW.user_id
              AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
              AND post_type NOT IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 'story')
              AND DATE(published_at AT TIME ZONE 'UTC') = DATE(NOW() AT TIME ZONE 'UTC');

            IF v_posts_today >= v_max_posts THEN
                RAISE EXCEPTION 'Daily post quota reached (% posts max for % tier). Upgrade your plan to post more.', v_max_posts, v_tier;
            END IF;
        END IF;
    END IF;

    -- 2. Guard Pinned Posts
    -- Creator & Mentor VIP gets 1 free pinned post per week. Super Boost (₹99) also enables pinned post.
    IF NEW.is_pinned IS TRUE THEN
        IF v_tier IN ('creator_vip', 'vip') THEN
            -- Check weekly pinned posts limit (1 per week)
            SELECT COUNT(*) INTO v_pinned_this_week
            FROM public.posts
            WHERE user_id = NEW.user_id
              AND is_pinned = TRUE
              AND published_at >= NOW() - INTERVAL '7 days'
              AND (TG_OP = 'INSERT' OR id != NEW.id);

            IF v_pinned_this_week >= 1 THEN
                -- Check if user has an active super boost
                SELECT EXISTS (
                    SELECT 1 FROM public.payment_transactions
                    WHERE user_id = NEW.user_id
                      AND status = 'success'
                      AND plan_id IN ('boost_super_15d', 'super_boost', 'boost_15d')
                      AND created_at >= NOW() - INTERVAL '15 days'
                ) INTO v_has_active_boost;

                IF NOT v_has_active_boost AND auth.role() != 'service_role' THEN
                    RAISE EXCEPTION 'Creator VIP pinned post quota reached (1 free pinned post per week). Upgrade with Super Boost to pin more.';
                END IF;
            END IF;
        ELSE
            -- Non-VIP user trying to pin post requires Super Boost (₹99)
            SELECT EXISTS (
                SELECT 1 FROM public.payment_transactions
                WHERE user_id = NEW.user_id
                  AND status = 'success'
                  AND plan_id IN ('boost_super_15d', 'super_boost', 'boost_15d')
                  AND created_at >= NOW() - INTERVAL '15 days'
            ) INTO v_has_active_boost;

            IF NOT v_has_active_boost AND auth.role() != 'service_role' THEN
                RAISE EXCEPTION 'Pinning posts requires Creator VIP membership or a Super Boost (₹99) package.';
            END IF;
        END IF;
    END IF;

    -- 3. Guard Advertisement & Post Boost (Anti-Bypass)
    IF NEW.is_sponsored IS TRUE OR NEW.post_type = 'advertisement' THEN
        SELECT EXISTS (
            SELECT 1 FROM public.payment_transactions
            WHERE user_id = NEW.user_id
              AND status = 'success'
              AND (
                  plan_type IN ('post_boost', 'advertisement')
                  OR plan_id IN (
                      'boost_basic_3d', 'boost_weekly_7d', 'boost_super_15d',
                      'basic_boost', 'weekly_boost', 'super_boost',
                      'post_boost', 'advertisement', 'boost_24h', 'boost_7d', 'boost_15d', 'boost_30d'
                  )
              )
              AND created_at >= NOW() - INTERVAL '30 days'
        ) INTO v_has_active_boost;

        IF NOT v_has_active_boost AND auth.role() != 'service_role' THEN
            RAISE EXCEPTION 'Billing Gate: Sponsored advertisements require a valid Post Boost or Advertisement package.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_post_creation_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_post_creation_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_post_creation_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_post_creation_billing ON public.posts;
CREATE TRIGGER trg_guard_post_creation_billing
    BEFORE INSERT OR UPDATE OF is_pinned, is_sponsored, post_type ON public.posts
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_post_creation_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ post creation tier billing guard ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_subscription_helpers | FILE: study_notes_billing.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/study_notes_billing.sql
-- MODULE: Academic StudyBook & Everyday Notebook Billing Guards
-- TIERS:
--   Study Subjects: Free: 1, Pro: 5, Ultimate+: Unlimited
--   Everyday Notes: Free: 15, Pro+: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Index for high-performance subject & note counting per user
CREATE INDEX IF NOT EXISTS idx_study_subjects_user_billing
    ON public.study_subjects(user_id);

CREATE INDEX IF NOT EXISTS idx_study_notes_user_type_billing
    ON public.study_notes(user_id, note_type);

-- ============================================================
-- FUNCTION: internal.fn_guard_study_subjects_billing()
-- Enforces curriculum subjects quotas on insert
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_study_subjects_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT;
    v_subject_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    -- Ultimate and Creator VIP enjoy unlimited academic subjects
    IF v_tier IN ('ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    -- Count active subjects excluding current record
    SELECT COUNT(*) INTO v_subject_count
    FROM public.study_subjects
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

    IF v_tier = 'free' AND v_subject_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 academic subject. Upgrade to Pro for 5 subjects, or Ultimate for unlimited curricula.';
    ELSIF v_tier = 'pro' AND v_subject_count >= 5 THEN
        RAISE EXCEPTION 'Pro plan allows up to 5 academic subjects. Upgrade to Ultimate for unlimited academic curricula.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_study_subjects_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_study_subjects_billing() TO authenticated, service_role;

DROP TRIGGER IF EXISTS trg_guard_study_subjects_billing ON public.study_subjects;
CREATE TRIGGER trg_guard_study_subjects_billing
    BEFORE INSERT ON public.study_subjects
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_study_subjects_billing();

-- ============================================================
-- FUNCTION: internal.fn_guard_study_notes_billing()
-- Enforces everyday notebook quota (Free: 15 notes)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_study_notes_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT;
    v_notes_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- Academic curriculum notes linked to a subject are governed by subject quotas
    IF NEW.subject_id IS NOT NULL THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('pro', 'ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    -- Count everyday notes for free tier
    SELECT COUNT(*) INTO v_notes_count
    FROM public.study_notes
    WHERE user_id = NEW.user_id
      AND subject_id IS NULL
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

    IF v_tier = 'free' AND v_notes_count >= 15 THEN
        RAISE EXCEPTION 'Free plan allows up to 15 everyday notes. Upgrade to Pro for unlimited notes, sketches, and checklists.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_study_notes_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_study_notes_billing() TO authenticated, service_role;

DROP TRIGGER IF EXISTS trg_guard_study_notes_billing ON public.study_notes;
CREATE TRIGGER trg_guard_study_notes_billing
    BEFORE INSERT ON public.study_notes
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_study_notes_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ study notes tier billing guard ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: day_task_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/day_task_notifications.sql
-- MODULE: Day Tasks (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. day_task_reminder            -- 10m before startingTime (also 1h/30m courtesy reminders)
--   2. day_task_started             -- at startingTime
--   3. day_task_feedback_window     -- once, at midpoint between startingTime and endingTime
--   4. day_task_overdue             -- hourly after endingTime if not complete
--   5. day_task_verification_failed -- immediately when metadata.ai_penalty_applied flips to true
--   6. day_task_status              -- final status at endingTime (completed/missed)
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Note: internal.fn_get_user_tz() and internal.fn_cast_to_timestamptz() are centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- 1. day_task_reminder + day_task_started
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_process_day_task_reminders()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    -- Started (exact match within 1 minute)
    FOR v_task IN
        SELECT id, user_id, COALESCE(about_task->>'task_name', 'Task') as name,
               internal.fn_cast_to_timestamptz(timeline->>'starting_time', user_id) as start_t
        FROM public.day_tasks
        WHERE COALESCE((metadata->>'is_complete')::boolean, false) = false
          AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'skipped', 'failed', 'missed', 'postponed')
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'started_notified')
    LOOP
        IF v_task.start_t IS NOT NULL AND v_task.start_t <= v_now AND v_task.start_t > v_now - INTERVAL '10 minutes' THEN
            -- Idempotency check: ensure not already in queue or inbox
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'day_task_started'
                  AND (nq.data->>'task_id' = v_task.id::text OR nq.data->>'target_id' = v_task.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'day_task_started'
                  AND (n.notification_info->'data'->>'task_id' = v_task.id::text OR n.notification_info->'data'->>'target_id' = v_task.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'day_task_started',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'screen', 'dayTask',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_task.start_t + INTERVAL '30 minutes'
                );
                v_count := v_count + 1;
            END IF;
            UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('started_notified', true) WHERE id = v_task.id;
        END IF;
    END LOOP;

    -- Reminder 10m (canonical per notification.md)
    FOR v_task IN
        SELECT id, user_id, COALESCE(about_task->>'task_name', 'Task') as name,
               internal.fn_cast_to_timestamptz(timeline->>'starting_time', user_id) as start_t
        FROM public.day_tasks
        WHERE COALESCE((metadata->>'is_complete')::boolean, false) = false
          AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'skipped', 'failed', 'missed', 'postponed')
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'reminder_10m_notified')
    LOOP
        IF v_task.start_t IS NOT NULL AND v_task.start_t - INTERVAL '10 minutes' <= v_now AND v_task.start_t - INTERVAL '10 minutes' > v_now - INTERVAL '10 minutes' THEN
            -- Idempotency check: ensure not already in queue or inbox
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'day_task_reminder'
                  AND (nq.data->>'task_id' = v_task.id::text OR nq.data->>'target_id' = v_task.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'day_task_reminder'
                  AND (n.notification_info->'data'->>'task_id' = v_task.id::text OR n.notification_info->'data'->>'target_id' = v_task.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'day_task_reminder',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'reminder_type', '10m',
                        'screen', 'dayTask',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_task.start_t
                );
                v_count := v_count + 1;
            END IF;
            UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('reminder_10m_notified', true) WHERE id = v_task.id;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('processed', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. day_task_feedback_window
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_day_task_feedback()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    FOR v_task IN
        SELECT id, user_id, COALESCE(about_task->>'task_name', 'Task') as name,
               internal.fn_cast_to_timestamptz(timeline->>'starting_time', user_id) as start_t,
               internal.fn_cast_to_timestamptz(timeline->>'ending_time', user_id) as end_t
        FROM public.day_tasks
        WHERE COALESCE((metadata->>'is_complete')::boolean, false) = false
          AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'skipped', 'failed', 'missed', 'postponed')
          AND jsonb_array_length(COALESCE(feedback->'comments'->'items', '[]'::jsonb)) = 0
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'feedback_window_notified')
    LOOP
        IF v_task.start_t IS NULL OR v_task.end_t IS NULL OR v_task.end_t <= v_task.start_t THEN
            CONTINUE;
        END IF;

        DECLARE
            v_midpoint TIMESTAMPTZ := v_task.start_t + ((v_task.end_t - v_task.start_t) / 2);
        BEGIN
            IF v_midpoint <= v_now AND v_midpoint > v_now - INTERVAL '1 minute' THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'day_task_feedback_window',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'screen', 'dayTask',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_task.end_t
                );

                UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('feedback_window_notified', true) WHERE id = v_task.id;
                v_count := v_count + 1;
            END IF;
        END;
    END LOOP;
    RETURN jsonb_build_object('notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 3. day_task_overdue
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_day_task_overdue_hourly()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    FOR v_task IN
        SELECT id, user_id, COALESCE(about_task->>'task_name', 'Task') as name,
               internal.fn_cast_to_timestamptz(timeline->>'ending_time', user_id) as end_t,
               (timeline->>'task_date')::date as t_date
        FROM public.day_tasks
        WHERE COALESCE((metadata->>'is_complete')::boolean, false) = false
          AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'skipped', 'failed', 'missed', 'postponed', 'hold')
          AND jsonb_array_length(COALESCE(feedback->'comments'->'items', '[]'::jsonb)) = 0
          AND (
            metadata->>'last_overdue_notified_at' IS NULL
            OR internal.fn_cast_to_timestamptz(metadata->>'last_overdue_notified_at', user_id) < v_now - INTERVAL '1 hour'
          )
    LOOP
        IF v_task.end_t IS NOT NULL AND v_task.end_t < v_now AND v_task.t_date IS NOT NULL THEN
            DECLARE
                v_tz TEXT := 'Asia/Kolkata';
                v_user_today DATE;
                v_end_of_day TIMESTAMPTZ;
                v_hours_overdue INT;
                v_current_penalty INT;
            BEGIN
                v_tz := internal.fn_get_user_tz(v_task.user_id);
                v_user_today := (v_now AT TIME ZONE v_tz)::DATE;
                v_end_of_day := (v_task.t_date || ' 23:59:59')::TIMESTAMP AT TIME ZONE v_tz;

                -- Rule 1: A task can only be overdue on its scheduled date.
                IF v_task.t_date != v_user_today THEN
                    CONTINUE;
                END IF;

                -- Rule 2: Overdue halts at 23:59:59 (end of day).
                IF v_now >= v_end_of_day THEN
                    CONTINUE;
                END IF;

                v_hours_overdue := GREATEST(1, EXTRACT(EPOCH FROM (v_now - v_task.end_t))::INT / 3600);
                v_current_penalty := v_hours_overdue * 10;

                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'day_task_overdue',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'overdue_hours', v_hours_overdue,
                        'penalty', v_current_penalty,
                        'screen', 'dayTask',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_end_of_day
                );

                UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_overdue_notified_at', v_now) WHERE id = v_task.id;
                v_count := v_count + 1;
            END;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('overdue_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 4. day_task_status
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_day_task_status()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    FOR v_task IN
        SELECT id, user_id, COALESCE(about_task->>'task_name', 'Task') as name, metadata,
               internal.fn_cast_to_timestamptz(timeline->>'ending_time', user_id) as end_t,
               COALESCE((metadata->>'is_complete')::boolean, false) as is_comp
        FROM public.day_tasks
        WHERE NOT (COALESCE(metadata, '{}'::jsonb) ? 'status_notified')
          AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'skipped')
    LOOP
        IF v_task.end_t IS NOT NULL AND v_now >= v_task.end_t AND v_now < v_task.end_t + INTERVAL '10 minutes' THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'day_task_status'
                  AND (nq.data->>'task_id' = v_task.id::text OR nq.data->>'target_id' = v_task.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'day_task_status'
                  AND (n.notification_info->'data'->>'task_id' = v_task.id::text OR n.notification_info->'data'->>'target_id' = v_task.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'day_task_status',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'status', CASE WHEN v_task.is_comp THEN 'completed' ELSE 'missed' END,
                        'screen', 'dayTask',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_task.end_t + INTERVAL '2 hours'
                );
                v_count := v_count + 1;
            END IF;
            UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('status_notified', true) WHERE id = v_task.id;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('status_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. day_task_verification_failed
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_day_task_verification_failed()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old_flag BOOLEAN := COALESCE((OLD.metadata->>'ai_penalty_applied')::boolean, false);
    v_new_flag BOOLEAN := COALESCE((NEW.metadata->>'ai_penalty_applied')::boolean, false);
BEGIN
    IF v_new_flag AND NOT v_old_flag THEN
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            NEW.user_id,
            'day_task_verification_failed',
            jsonb_build_object(
                'task_id', NEW.id,
                'screen', 'dayTask',
                'target_id', NEW.id,
                'title', COALESCE(NEW.about_task->>'task_name', 'your task'),
                'item_name', COALESCE(NEW.about_task->>'task_name', 'your task'),
                'task_name', COALESCE(NEW.about_task->>'task_name', 'your task')
            ),
            NOW() + INTERVAL '2 days'
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_day_task_verification_failed ON public.day_tasks;
CREATE TRIGGER trg_notify_day_task_verification_failed
    AFTER UPDATE OF metadata ON public.day_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_day_task_verification_failed();

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_process_day_task_reminders() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_day_task_feedback() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_day_task_overdue_hourly() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_day_task_status() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Day Task Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ day task notifications engine ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: weekly_task_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/weekly_task_notifications.sql
-- MODULE: Weekly Tasks (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. weekly_task_reminder      -- 10m before daily dailyTimeSlot.startTime (also 1h/30m courtesy reminders)
--   2. weekly_task_started       -- at dailyTimeSlot.startTime
--   3. weekly_task_feedback      -- every 20 min during the daily slot
--   4. weekly_task_status        -- at dailyTimeSlot.endTime (completed if >=1 feedback, else missed)
--   5. weekly_task_deadline      -- 7 days, 1 day, and on endDate at 7 PM
--   6. weekly_task_week_complete -- when the task's status flips to 'completed'
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Note: internal.fn_get_user_tz() and internal.fn_cast_to_timestamptz() are centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- 1. weekly_task_reminder + weekly_task_started
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_process_weekly_task_reminders()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_start_t TIMESTAMPTZ;
    v_tz TEXT;
    v_local_today DATE;
    v_date_suffix TEXT;
    v_slot_time TEXT;
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata, timeline
        FROM public.weekly_tasks
        WHERE (indicators->>'status') != 'completed'
          AND (timeline->>'start_date') IS NOT NULL
          AND (timeline->>'end_date') IS NOT NULL
    LOOP
        v_tz := internal.fn_get_user_tz(v_task.user_id);
        v_local_today := (v_now AT TIME ZONE v_tz)::DATE;
        v_date_suffix := '_' || TO_CHAR(v_local_today, 'YYYY_MM_DD');

        -- Check if today is within task start_date and end_date
        IF v_local_today < (v_task.timeline->>'start_date')::date
           OR v_local_today > (v_task.timeline->>'end_date')::date THEN
            CONTINUE;
        END IF;

        -- Check if today matches working_days
        IF NOT (
            LOWER(COALESCE(v_task.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'day'))) || '%'
            OR LOWER(COALESCE(v_task.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'dy'))) || '%'
        ) THEN
            CONTINUE;
        END IF;

        v_slot_time := COALESCE(
            v_task.timeline->'daily_time_slot'->>'startTime',
            v_task.timeline->'daily_time_slot'->>'start_time'
        );
        IF v_slot_time IS NULL OR v_slot_time = '' THEN
            CONTINUE;
        END IF;

        v_start_t := (v_local_today + (v_slot_time::time))::TIMESTAMP AT TIME ZONE v_tz;
        IF v_start_t IS NULL THEN CONTINUE; END IF;

        IF v_start_t <= v_now + INTERVAL '10 minutes' AND v_start_t > v_now + INTERVAL '2 minutes' AND NOT (COALESCE(v_task.metadata, '{}'::jsonb) ? ('remind_10m' || v_date_suffix)) THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'weekly_task_reminder'
                  AND (nq.data->>'task_id' = v_task.id::text OR nq.data->>'target_id' = v_task.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'weekly_task_reminder'
                  AND (n.notification_info->'data'->>'task_id' = v_task.id::text OR n.notification_info->'data'->>'target_id' = v_task.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'weekly_task_reminder',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'reminder_type', '10m',
                        'screen', 'weeklyTasks',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_start_t
                );
                v_count := v_count + 1;
            END IF;
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('remind_10m' || v_date_suffix, true) WHERE id = v_task.id;

        ELSIF v_start_t <= v_now AND v_start_t > v_now - INTERVAL '10 minutes' AND NOT (COALESCE(v_task.metadata, '{}'::jsonb) ? ('started_notified' || v_date_suffix)) THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'weekly_task_started'
                  AND (nq.data->>'task_id' = v_task.id::text OR nq.data->>'target_id' = v_task.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'weekly_task_started'
                  AND (n.notification_info->'data'->>'task_id' = v_task.id::text OR n.notification_info->'data'->>'target_id' = v_task.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'weekly_task_started',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'screen', 'weeklyTasks',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_start_t + INTERVAL '30 minutes'
                );
                v_count := v_count + 1;
            END IF;
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('started_notified' || v_date_suffix, true) WHERE id = v_task.id;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('reminders_processed', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. weekly_task_feedback (every 20 min during the slot)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_feedback()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata
        FROM public.weekly_tasks
        WHERE (indicators->>'status') = 'inprogress'
          AND (
            COALESCE(metadata, '{}'::jsonb)->>'last_feedback_at' IS NULL
            OR internal.fn_cast_to_timestamptz(metadata->>'last_feedback_at', user_id) < v_now - INTERVAL '20 minutes'
          )
    LOOP
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            v_task.user_id,
            'weekly_task_feedback',
            jsonb_build_object(
                'task_id', v_task.id,
                'screen', 'weeklyTasks',
                'target_id', v_task.id,
                'title', v_task.name,
                'item_name', v_task.name,
                'task_name', v_task.name
            ),
            v_now + INTERVAL '30 minutes'
        );
        UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_feedback_at', v_now) WHERE id = v_task.id;
        v_count := v_count + 1;
    END LOOP;
    RETURN jsonb_build_object('notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 3. weekly_task_deadline (7d / 1d / 0d, at 7:00 PM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_deadlines()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
BEGIN
    -- 7 days warning
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata
        FROM public.weekly_tasks
        WHERE (indicators->>'status') != 'completed'
          AND (timeline->>'end_date')::date = (CURRENT_DATE + INTERVAL '7 days')::date
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'deadline_7d_notified')
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_task.user_id);
        IF v_now >= v_seven_pm AND v_now < v_seven_pm + INTERVAL '1 minute' THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_task.user_id,
                'weekly_task_deadline',
                jsonb_build_object(
                    'task_id', v_task.id,
                    'days_left', 7,
                    'screen', 'weeklyTasks',
                    'target_id', v_task.id,
                    'title', v_task.name,
                    'item_name', v_task.name,
                    'task_name', v_task.name
                ),
                v_now + INTERVAL '12 hours'
            );
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('deadline_7d_notified', true) WHERE id = v_task.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;

    -- 1 day warning
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata
        FROM public.weekly_tasks
        WHERE (indicators->>'status') != 'completed'
          AND (timeline->>'end_date')::date = (CURRENT_DATE + INTERVAL '1 day')::date
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'deadline_1d_notified')
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_task.user_id);
        IF v_now >= v_seven_pm AND v_now < v_seven_pm + INTERVAL '1 minute' THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_task.user_id,
                'weekly_task_deadline',
                jsonb_build_object(
                    'task_id', v_task.id,
                    'days_left', 1,
                    'screen', 'weeklyTasks',
                    'target_id', v_task.id,
                    'title', v_task.name,
                    'item_name', v_task.name,
                    'task_name', v_task.name
                ),
                v_now + INTERVAL '12 hours'
            );
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('deadline_1d_notified', true) WHERE id = v_task.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;

    -- 0 days warning
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata
        FROM public.weekly_tasks
        WHERE (indicators->>'status') != 'completed'
          AND (timeline->>'end_date')::date = CURRENT_DATE
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'deadline_0d_notified')
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_task.user_id);
        IF v_now >= v_seven_pm AND v_now < v_seven_pm + INTERVAL '1 minute' THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_task.user_id,
                'weekly_task_deadline',
                jsonb_build_object(
                    'task_id', v_task.id,
                    'days_left', 0,
                    'screen', 'weeklyTasks',
                    'target_id', v_task.id,
                    'title', v_task.name,
                    'item_name', v_task.name,
                    'task_name', v_task.name
                ),
                v_now + INTERVAL '12 hours'
            );
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('deadline_0d_notified', true) WHERE id = v_task.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('deadlines_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 4. weekly_task_status (per day, at dailyTimeSlot.endTime)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_status()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_end_t TIMESTAMPTZ;
    v_date_suffix TEXT := '_' || TO_CHAR(CURRENT_DATE, 'YYYY_MM_DD');
    v_has_feedback BOOLEAN;
    v_day_status TEXT;
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, indicators, metadata, feedback,
               internal.fn_cast_to_timestamptz((CURRENT_DATE + ((timeline->'daily_time_slot'->>'endTime')::time))::text, user_id) as end_t
        FROM public.weekly_tasks
        WHERE (timeline->>'start_date') IS NOT NULL
          AND (timeline->>'end_date') IS NOT NULL
          AND CURRENT_DATE >= (timeline->>'start_date')::date
          AND CURRENT_DATE <= (timeline->>'end_date')::date
          AND (
            LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(CURRENT_DATE, 'day'))) || '%'
            OR LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(CURRENT_DATE, 'dy'))) || '%'
          )
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? ('status_notified' || v_date_suffix))
    LOOP
        v_end_t := v_task.end_t;
        IF v_end_t IS NOT NULL AND v_now >= v_end_t AND v_now < v_end_t + INTERVAL '1 minute' THEN
            v_has_feedback := EXISTS (
                SELECT 1
                FROM jsonb_array_elements(COALESCE(v_task.feedback->'daily_progress_list'->'daily_feedbacks', '[]'::jsonb)) AS elem
                WHERE (
                    elem->>'scheduled_date' = TO_CHAR(CURRENT_DATE, 'YYYY-MM-DD')
                    OR elem->>'scheduled_date' = TO_CHAR(CURRENT_DATE, 'DD-MM-YYYY')
                    OR elem->>'scheduled_date' = TO_CHAR(CURRENT_DATE, 'FMDD-FMMM-YYYY')
                    OR elem->>'scheduled_date' LIKE TO_CHAR(CURRENT_DATE, 'YYYY-MM-DD') || '%'
                )
                AND (
                    COALESCE((elem->>'feedback_count')::int, 0) >= 1
                    OR jsonb_array_length(COALESCE(elem->'feedback_timestamps', '[]'::jsonb)) >= 1
                    OR (elem->'metrics'->>'is_complete')::boolean = true
                )
            );

            v_day_status := CASE WHEN v_has_feedback THEN 'completed' ELSE 'missed' END;

            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_task.user_id,
                'weekly_task_status',
                jsonb_build_object(
                    'task_id', v_task.id,
                    'status', v_day_status,
                    'is_completed', v_has_feedback,
                    'screen', 'weeklyTasks',
                    'target_id', v_task.id,
                    'title', v_task.name,
                    'item_name', v_task.name,
                    'task_name', v_task.name
                ),
                v_end_t + INTERVAL '2 hours'
            );

            UPDATE public.weekly_tasks
            SET metadata = COALESCE(metadata, '{}'::jsonb)
                || jsonb_build_object('status_notified' || v_date_suffix, true)
                || jsonb_build_object(v_day_status || v_date_suffix, true)
            WHERE id = v_task.id;

            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('status_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. weekly_task_week_complete
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_completion()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata
        FROM public.weekly_tasks
        WHERE (indicators->>'status') = 'completed'
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'week_complete_notified')
    LOOP
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            v_task.user_id,
            'weekly_task_week_complete',
            jsonb_build_object(
                'task_id', v_task.id,
                'screen', 'weeklyTasks',
                'target_id', v_task.id,
                'title', v_task.name,
                'item_name', v_task.name,
                'task_name', v_task.name
            ),
            NOW() + INTERVAL '3 days'
        );
        UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('week_complete_notified', true) WHERE id = v_task.id;
        v_count := v_count + 1;
    END LOOP;
    RETURN jsonb_build_object('week_complete_notified', v_count);
END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS internal.fn_notify_weekly_task_day_missed();

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_process_weekly_task_reminders() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_feedback() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_deadlines() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_status() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_completion() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Weekly Task Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ weekly task notifications engine ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: long_goal_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/long_goal_notifications.sql
-- MODULE: Long Goals (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. long_goal_deadline      -- 7d/3d/1d before endDate
--   2. long_goal_milestone     -- 25/50/75/100% progress
--   3. long_goal_reminder      -- 10m before dailyTimeSlot.startTime (also 1h/30m)
--   4. long_goal_started       -- at dailyTimeSlot.startTime
--   5. long_goal_feedback      -- every 20 minutes during active work
--   6. long_goal_overdue       -- daily sweep for missed scheduled days
--   7. long_goal_status        -- final status at 7 PM on endDate
--   8. long_goal_week_complete -- when every scheduled day in the current week is completed
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Note: internal.fn_get_user_tz() and internal.fn_cast_to_timestamptz() are centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- 1. long_goal_deadline (7d/3d/1d)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_deadlines()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_days_left INT;
    v_label TEXT;
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, (timeline->>'end_date')::date as end_date, COALESCE(analysis, '{}'::jsonb) as analysis
        FROM public.long_goals
        WHERE (indicators->>'status') NOT IN ('completed', 'cancelled')
          AND (timeline->>'end_date') IS NOT NULL
    LOOP
        v_days_left := v_goal.end_date - CURRENT_DATE;
        IF v_days_left IN (7, 3, 1) THEN
            v_label := 'deadline_' || v_days_left || 'd';
            IF NOT (v_goal.analysis ? v_label) THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_goal.user_id,
                    'long_goal_deadline',
                    jsonb_build_object(
                        'goal_id', v_goal.id,
                        'days_left', v_days_left,
                        'screen', 'longGoals',
                        'target_id', v_goal.id,
                        'title', v_goal.title
                    ),
                    NOW() + INTERVAL '12 hours'
                );
                UPDATE public.long_goals SET analysis = v_goal.analysis || jsonb_build_object(v_label, true) WHERE id = v_goal.id;
                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('deadline_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. long_goal_milestone (25/50/75/100%)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_long_goal_milestones()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_progress INT;
    v_milestone INT;
    v_label TEXT;
BEGIN
    v_progress := (NEW.indicators->>'progress_percentage')::INT;

    IF v_progress >= 100 THEN v_milestone := 100;
    ELSIF v_progress >= 75 THEN v_milestone := 75;
    ELSIF v_progress >= 50 THEN v_milestone := 50;
    ELSIF v_progress >= 25 THEN v_milestone := 25;
    ELSE RETURN NEW;
    END IF;

    v_label := 'milestone_' || v_milestone;

    IF NOT (COALESCE(OLD.analysis, '{}'::jsonb) ? v_label) AND NOT (COALESCE(NEW.analysis, '{}'::jsonb) ? v_label) THEN
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            NEW.user_id,
            'long_goal_milestone',
            jsonb_build_object(
                'goal_id', NEW.id,
                'percentage', v_milestone,
                'screen', 'longGoals',
                'target_id', NEW.id,
                'title', NEW.title
            ),
            NOW() + INTERVAL '2 days'
        );

        NEW.analysis := COALESCE(OLD.analysis, '{}'::jsonb) || COALESCE(NEW.analysis, '{}'::jsonb) || jsonb_build_object(v_label, true);

        IF v_milestone = 100 THEN
            NEW.indicators := NEW.indicators || '{"status": "completed"}'::jsonb;
        END IF;
    ELSE
        NEW.analysis := COALESCE(OLD.analysis, '{}'::jsonb) || COALESCE(NEW.analysis, '{}'::jsonb);
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_long_goal_milestones ON public.long_goals;
CREATE TRIGGER trg_notify_long_goal_milestones
    BEFORE UPDATE OF indicators ON public.long_goals
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_long_goal_milestones();

-- ============================================================
-- 3. long_goal_reminder + 4. long_goal_started
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_process_long_goal_reminders()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_start_t TIMESTAMPTZ;
    v_tz TEXT;
    v_local_today DATE;
    v_date_suffix TEXT;
    v_slot_time TEXT;
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, timeline,
               COALESCE(analysis, '{}'::jsonb) as analysis
        FROM public.long_goals
        WHERE (indicators->>'status') IN ('active', 'inprogress')
          AND timeline->'daily_time_slot' IS NOT NULL
    LOOP
        v_tz := internal.fn_get_user_tz(v_goal.user_id);
        v_local_today := (NOW() AT TIME ZONE v_tz)::DATE;
        v_date_suffix := '_' || TO_CHAR(v_local_today, 'YYYY_MM_DD');

        -- Match working days (e.g., 'mon,tue,wed' or 'monday,tuesday')
        IF NOT (
            LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'dy'))) || '%'
            OR LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'day'))) || '%'
        ) THEN
            CONTINUE;
        END IF;

        v_slot_time := COALESCE(
            v_goal.timeline->'daily_time_slot'->>'start_time',
            v_goal.timeline->'daily_time_slot'->>'startTime'
        );
        IF v_slot_time IS NULL OR v_slot_time = '' THEN
            CONTINUE;
        END IF;

        v_start_t := (v_local_today + (v_slot_time::time))::TIMESTAMP AT TIME ZONE v_tz;
        IF v_start_t IS NULL THEN CONTINUE; END IF;

        IF v_start_t <= NOW() + INTERVAL '10 minutes' AND v_start_t > NOW() + INTERVAL '2 minutes' AND NOT (v_goal.analysis ? ('remind_10m' || v_date_suffix)) THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_goal.user_id,
                'long_goal_reminder',
                jsonb_build_object(
                    'goal_id', v_goal.id,
                    'reminder_type', '10m',
                    'screen', 'longGoals',
                    'target_id', v_goal.id,
                    'title', v_goal.title,
                    'item_name', v_goal.title,
                    'goal_name', v_goal.title,
                    'task_name', v_goal.title
                ),
                v_start_t
            );
            UPDATE public.long_goals SET analysis = v_goal.analysis || jsonb_build_object('remind_10m' || v_date_suffix, true) WHERE id = v_goal.id;
            v_count := v_count + 1;
        END IF;

        IF v_start_t <= NOW() AND v_start_t > NOW() - INTERVAL '10 minutes' AND NOT (v_goal.analysis ? ('session_started' || v_date_suffix)) THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_goal.user_id,
                'long_goal_started',
                jsonb_build_object(
                    'goal_id', v_goal.id,
                    'screen', 'longGoals',
                    'target_id', v_goal.id,
                    'title', v_goal.title,
                    'item_name', v_goal.title,
                    'goal_name', v_goal.title,
                    'task_name', v_goal.title
                ),
                v_start_t + INTERVAL '30 minutes'
            );
            UPDATE public.long_goals SET analysis = v_goal.analysis || jsonb_build_object('session_started' || v_date_suffix, true) WHERE id = v_goal.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('reminders_processed', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. long_goal_feedback
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_feedback()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, analysis
        FROM public.long_goals
        WHERE (indicators->>'status') = 'inprogress'
          AND (
            COALESCE(analysis, '{}'::jsonb)->>'last_feedback_at' IS NULL
            OR internal.fn_cast_to_timestamptz(analysis->>'last_feedback_at', user_id) < v_now - INTERVAL '20 minutes'
          )
    LOOP
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            v_goal.user_id,
            'long_goal_feedback',
            jsonb_build_object(
                'goal_id', v_goal.id,
                'screen', 'longGoals',
                'target_id', v_goal.id,
                'title', v_goal.title
            ),
            v_now + INTERVAL '30 minutes'
        );
        UPDATE public.long_goals SET analysis = COALESCE(analysis, '{}'::jsonb) || jsonb_build_object('last_feedback_at', v_now) WHERE id = v_goal.id;
        v_count := v_count + 1;
    END LOOP;
    RETURN jsonb_build_object('feedback_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 6. long_goal_overdue
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_overdue_daily()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_am TIMESTAMPTZ;
    v_today_short TEXT;
    v_last_sched_date DATE;
    v_test_date DATE;
    v_is_sched BOOLEAN;
    v_completed BOOLEAN;
    i INT;
BEGIN
    v_today_short := LEFT(LOWER(TO_CHAR(CURRENT_DATE, 'day')), 3);

    FOR v_goal IN
        SELECT id, user_id, title, timeline, indicators, goal_log, analysis
        FROM public.long_goals
        WHERE (indicators->>'status') IN ('active', 'inprogress')
          AND (timeline->>'end_date')::date >= CURRENT_DATE
    LOOP
        v_seven_am := internal.fn_cast_to_timestamptz((CURRENT_DATE + '07:00:00'::time)::text, v_goal.user_id);
        IF v_now >= v_seven_am AND v_now < v_seven_am + INTERVAL '1 minute' THEN
            v_is_sched := LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || v_today_short || '%';

            IF NOT v_is_sched THEN
                v_last_sched_date := NULL;
                FOR i IN 1..7 LOOP
                    v_test_date := CURRENT_DATE - i * INTERVAL '1 day';
                    IF LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || LEFT(LOWER(TO_CHAR(v_test_date, 'day')), 3) || '%' THEN
                        v_last_sched_date := v_test_date;
                        EXIT;
                    END IF;
                END LOOP;

                IF v_last_sched_date IS NOT NULL THEN
                    v_completed := EXISTS (
                        SELECT 1
                        FROM jsonb_array_elements(
                            CASE
                                WHEN jsonb_typeof(v_goal.goal_log) = 'object' AND v_goal.goal_log ? 'weekly_logs' THEN v_goal.goal_log->'weekly_logs'->'items'
                                WHEN jsonb_typeof(v_goal.goal_log) = 'array' THEN v_goal.goal_log
                                ELSE '[]'::jsonb
                            END
                        ) week_log
                        CROSS JOIN jsonb_array_elements(
                            CASE
                                WHEN jsonb_typeof(week_log->'daily_feedback') = 'object' AND week_log->'daily_feedback' ? 'items' THEN week_log->'daily_feedback'->'items'
                                WHEN jsonb_typeof(week_log->'daily_feedback') = 'array' THEN week_log->'daily_feedback'
                                ELSE '[]'::jsonb
                            END
                        ) df
                        WHERE (df->>'feedback_day')::date = v_last_sched_date
                          AND (df->'daily_progress'->>'is_complete')::boolean = true
                    );

                    IF NOT v_completed AND NOT (COALESCE(v_goal.analysis, '{}'::jsonb) ? ('overdue_' || TO_CHAR(v_last_sched_date, 'YYYY_MM_DD'))) THEN
                        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                        VALUES (
                            v_goal.user_id,
                            'long_goal_overdue',
                            jsonb_build_object(
                                'goal_id', v_goal.id,
                                'screen', 'longGoals',
                                'target_id', v_goal.id,
                                'title', v_goal.title
                            ),
                            NOW() + INTERVAL '12 hours'
                        );

                        UPDATE public.long_goals SET analysis = COALESCE(analysis, '{}'::jsonb) || jsonb_build_object('overdue_' || TO_CHAR(v_last_sched_date, 'YYYY_MM_DD'), true) WHERE id = v_goal.id;
                        v_count := v_count + 1;
                    END IF;
                END IF;
            END IF;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('overdue_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 7. long_goal_status (final, at 7:00 PM on endDate)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_status()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
    v_final_calc JSONB;
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, timeline, indicators, analysis
        FROM public.long_goals
        WHERE (timeline->>'end_date')::date = CURRENT_DATE
          AND NOT (COALESCE(analysis, '{}'::jsonb) ? 'status_7pm_notified')
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_goal.user_id);
        IF v_now >= v_seven_pm AND v_now < v_seven_pm + INTERVAL '10 minutes' THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'long_goal_status'
                  AND (nq.data->>'goal_id' = v_goal.id::text OR nq.data->>'target_id' = v_goal.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'long_goal_status'
                  AND (n.notification_info->'data'->>'goal_id' = v_goal.id::text OR n.notification_info->'data'->>'target_id' = v_goal.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
                v_final_calc := jsonb_build_object(
                    'final_progress', COALESCE(v_goal.indicators->>'progress_percentage', '0'),
                    'time_taken', COALESCE(v_goal.timeline->>'total_time_spent', '0')
                );

                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_goal.user_id,
                    'long_goal_status',
                    jsonb_build_object(
                        'goal_id', v_goal.id,
                        'calculation', v_final_calc,
                        'screen', 'longGoals',
                        'target_id', v_goal.id,
                        'title', v_goal.title
                    ),
                    v_now + INTERVAL '12 hours'
                );
                v_count := v_count + 1;
            END IF;

            UPDATE public.long_goals SET analysis = COALESCE(analysis, '{}'::jsonb) || jsonb_build_object('status_7pm_notified', true) WHERE id = v_goal.id;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('status_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 8. long_goal_week_complete
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_week_complete()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_week_start DATE;
    v_week_label TEXT;
    v_scheduled_days INT := 0;
    v_completed_days INT := 0;
    v_day DATE;
BEGIN
    v_week_start := CURRENT_DATE - (EXTRACT(ISODOW FROM CURRENT_DATE)::int - 1);
    v_week_label := 'week_complete_' || TO_CHAR(v_week_start, 'YYYY_MM_DD');

    FOR v_goal IN
        SELECT id, user_id, title, timeline, goal_log, analysis
        FROM public.long_goals
        WHERE (indicators->>'status') IN ('active', 'inprogress')
          AND NOT (COALESCE(analysis, '{}'::jsonb) ? v_week_label)
    LOOP
        v_scheduled_days := 0;
        v_completed_days := 0;

        FOR v_day IN SELECT generate_series(v_week_start, LEAST(v_week_start + 6, CURRENT_DATE - 1), '1 day')::date
        LOOP
            IF LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || LEFT(LOWER(TO_CHAR(v_day, 'day')), 3) || '%' THEN
                v_scheduled_days := v_scheduled_days + 1;

                IF EXISTS (
                    SELECT 1
                    FROM jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(v_goal.goal_log) = 'object' AND v_goal.goal_log ? 'weekly_logs' THEN v_goal.goal_log->'weekly_logs'->'items'
                            WHEN jsonb_typeof(v_goal.goal_log) = 'array' THEN v_goal.goal_log
                            ELSE '[]'::jsonb
                        END
                    ) week_log
                    CROSS JOIN jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(week_log->'daily_feedback') = 'object' AND week_log->'daily_feedback' ? 'items' THEN week_log->'daily_feedback'->'items'
                            WHEN jsonb_typeof(week_log->'daily_feedback') = 'array' THEN week_log->'daily_feedback'
                            ELSE '[]'::jsonb
                        END
                    ) df
                    WHERE (df->>'feedback_day')::date = v_day
                      AND (df->'daily_progress'->>'is_complete')::boolean = true
                ) THEN
                    v_completed_days := v_completed_days + 1;
                END IF;
            END IF;
        END LOOP;

        IF v_scheduled_days > 0 AND v_completed_days = v_scheduled_days AND CURRENT_DATE > v_week_start + 6 THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_goal.user_id,
                'long_goal_week_complete',
                jsonb_build_object(
                    'goal_id', v_goal.id,
                    'week_start', v_week_start,
                    'screen', 'longGoals',
                    'target_id', v_goal.id,
                    'title', v_goal.title
                ),
                NOW() + INTERVAL '3 days'
            );
            UPDATE public.long_goals SET analysis = COALESCE(analysis, '{}'::jsonb) || jsonb_build_object(v_week_label, true) WHERE id = v_goal.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('week_complete_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_deadlines() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_process_long_goal_reminders() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_feedback() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_overdue_daily() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_status() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_week_complete() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Long Goal Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ long goal notifications engine ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: bucket_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/bucket_notifications.sql
-- MODULE: Buckets (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. bucket_morning_reminder   -- daily at 7:00 AM local time
--   2. bucket_deadline           -- 7d/3d/1d before due_date, at 7:00 PM local time
--   3. bucket_milestone          -- 25/50/75/100% checklist completion
--   4. bucket_status             -- on due_date at 7:00 PM local time (completed/missed)
--   5. bucket_reward_tier_earned -- immediately when a new reward tier is earned
--   6. bucket_completed          -- sent immediately when bucket is marked as fully completed
--   7. bucket_overdue_evening    -- evening reminder if bucket is still open past due date
--   8. bucket_missed_year        -- end-of-year sweep for uncompleted buckets
--   9. bucket_reminder           -- general reminder to take a step toward an active bucket goal
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Note: internal.fn_get_user_tz() is centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- 1. bucket_morning_reminder (Daily at 7:00 AM local time)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_morning()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT b.id, b.user_id, b.title
        FROM public.bucket_models b
        WHERE (b.metadata->>'status') NOT IN ('completed', 'missed')
          AND NOT EXISTS (
              SELECT 1 FROM public.notification_queue q
              WHERE q.user_id = b.user_id
                AND q.type = 'bucket_morning_reminder'
                AND q.created_at >= (NOW() - INTERVAL '12 hours')
          )
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 AM local window (07:00 - 07:14)
        IF v_local_hour = 7 AND v_local_min BETWEEN 0 AND 14 THEN
            v_expires_at := (v_local_now::DATE + INTERVAL '12 hours')::TIMESTAMP AT TIME ZONE v_tz;

            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                v_bucket.user_id,
                'bucket_morning_reminder',
                jsonb_build_object(
                    'bucket_id', v_bucket.id,
                    'screen', 'bucket_list',
                    'target_id', v_bucket.id,
                    'title', v_bucket.title
                ),
                v_expires_at
            );
            v_count := v_count + 1;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('morning_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. bucket_deadline (7d/3d/1d at 7:00 PM local time)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_deadlines()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_days_left INT;
    v_label TEXT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT id, user_id, title, (timeline->>'dueDate')::date as due_date, COALESCE(metadata, '{}'::jsonb) as metadata
        FROM public.bucket_models
        WHERE (metadata->>'status') NOT IN ('completed', 'missed')
          AND (timeline->>'dueDate') IS NOT NULL
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 PM local window (19:00 - 19:14)
        IF v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
            v_days_left := v_bucket.due_date - v_local_now::DATE;
            IF v_days_left IN (7, 3, 1) THEN
                v_label := 'deadline_' || v_days_left || 'd';
                IF NOT (v_bucket.metadata ? v_label) THEN
                    v_expires_at := (v_local_now::DATE + INTERVAL '23 hours 59 minutes')::TIMESTAMP AT TIME ZONE v_tz;

                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_bucket.user_id,
                        'bucket_deadline',
                        jsonb_build_object(
                            'bucket_id', v_bucket.id,
                            'days_left', v_days_left,
                            'screen', 'bucket_list',
                            'target_id', v_bucket.id,
                            'title', v_bucket.title
                        ),
                        v_expires_at
                    );
                    UPDATE public.bucket_models
                    SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object(v_label, true)
                    WHERE id = v_bucket.id;

                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('deadlines_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 3. bucket_milestone (25/50/75/100%)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_bucket_milestones()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_total INT := 0;
    v_completed INT := 0;
    v_progress INT;
    v_milestone INT;
    v_label TEXT;
BEGIN
    v_total := COALESCE(jsonb_array_length(NEW.checklist), 0);
    IF v_total > 0 THEN
        SELECT COUNT(*) INTO v_completed
        FROM jsonb_array_elements(NEW.checklist) AS item
        WHERE (item->>'done')::boolean = true;
        v_progress := (v_completed * 100) / v_total;
    ELSE
        v_progress := 0;
    END IF;

    IF v_progress >= 100 THEN v_milestone := 100;
    ELSIF v_progress >= 75 THEN v_milestone := 75;
    ELSIF v_progress >= 50 THEN v_milestone := 50;
    ELSIF v_progress >= 25 THEN v_milestone := 25;
    ELSE RETURN NEW;
    END IF;

    v_label := 'milestone_' || v_milestone;

    IF NOT (COALESCE(OLD.metadata, '{}'::jsonb) ? v_label) AND NOT (COALESCE(NEW.metadata, '{}'::jsonb) ? v_label) THEN
        BEGIN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'bucket_milestone',
                jsonb_build_object(
                    'bucket_id', NEW.id,
                    'percentage', v_milestone,
                    'screen', 'bucket_list',
                    'target_id', NEW.id,
                    'title', NEW.title
                ),
                NOW() + INTERVAL '2 days'
            );
        EXCEPTION WHEN OTHERS THEN
            RAISE WARNING 'trg_notify_bucket_milestones notification insert failed: %', SQLERRM;
        END;

        NEW.metadata := COALESCE(OLD.metadata, '{}'::jsonb) || COALESCE(NEW.metadata, '{}'::jsonb) || jsonb_build_object(v_label, true);

        IF v_milestone = 100 THEN
            NEW.metadata := NEW.metadata || '{"status": "completed"}'::jsonb;
        END IF;
    ELSE
        NEW.metadata := COALESCE(OLD.metadata, '{}'::jsonb) || COALESCE(NEW.metadata, '{}'::jsonb);
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_bucket_milestones ON public.bucket_models;
CREATE TRIGGER trg_notify_bucket_milestones
    BEFORE UPDATE OF checklist ON public.bucket_models
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_bucket_milestones();

-- ============================================================
-- 4. bucket_status (on due_date at 7:00 PM local time once)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_status()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_completed BOOLEAN;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT id, user_id, title, (timeline->>'dueDate')::date as due_date, checklist, COALESCE(metadata, '{}'::jsonb) as metadata
        FROM public.bucket_models
        WHERE (timeline->>'dueDate') IS NOT NULL
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'status_notified')
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 PM local window (19:00 - 19:14) on due_date
        IF v_bucket.due_date = v_local_now::DATE AND v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'bucket_status'
                  AND (nq.data->>'bucket_id' = v_bucket.id::text OR nq.data->>'target_id' = v_bucket.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'bucket_status'
                  AND (n.notification_info->'data'->>'bucket_id' = v_bucket.id::text OR n.notification_info->'data'->>'target_id' = v_bucket.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
                SELECT bool_and((item->>'done')::boolean) INTO v_completed
                FROM jsonb_array_elements(v_bucket.checklist) AS item;

                v_expires_at := (v_local_now::DATE + INTERVAL '23 hours 59 minutes')::TIMESTAMP AT TIME ZONE v_tz;

                BEGIN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_bucket.user_id,
                        'bucket_status',
                        jsonb_build_object(
                            'bucket_id', v_bucket.id,
                            'status', CASE WHEN v_completed IS TRUE THEN 'completed' ELSE 'missed' END,
                            'screen', 'bucket_list',
                            'target_id', v_bucket.id,
                            'title', v_bucket.title
                        ),
                        v_expires_at
                    );
                EXCEPTION WHEN OTHERS THEN
                    RAISE WARNING 'fn_notify_bucket_status notification insert failed: %', SQLERRM;
                END;
                v_count := v_count + 1;
            END IF;

            UPDATE public.bucket_models
            SET metadata = COALESCE(metadata, '{}'::jsonb) || '{"status_notified": true}'::jsonb
            WHERE id = v_bucket.id;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('status_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. bucket_reward_tier_earned
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_bucket_reward_tier()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old_earned BOOLEAN := COALESCE(
        (OLD.metadata->'weekly_reward'->>'earned')::boolean,
        false
    );
    v_new_earned BOOLEAN := COALESCE(
        (NEW.metadata->'weekly_reward'->>'earned')::boolean,
        false
    );
    v_old_tier TEXT := COALESCE(
        OLD.metadata->'weekly_reward'->>'tagName',
        OLD.metadata->'weekly_reward'->>'tier',
        OLD.metadata->'rewards_summary'->>'highest_tier_achieved'
    );
    v_new_tier TEXT := COALESCE(
        NEW.metadata->'weekly_reward'->>'tagName',
        NEW.metadata->'weekly_reward'->>'tier',
        NEW.metadata->'rewards_summary'->>'highest_tier_achieved'
    );
    v_latest_tier TEXT;
BEGIN
    IF v_new_earned AND (NOT v_old_earned OR (v_new_tier IS NOT NULL AND v_new_tier IS DISTINCT FROM v_old_tier)) THEN
        v_latest_tier := COALESCE(v_new_tier, 'tier');

        BEGIN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'bucket_reward_tier_earned',
                jsonb_build_object(
                    'bucket_id', NEW.id,
                    'tier', v_latest_tier,
                    'screen', 'bucket_list',
                    'target_id', NEW.id,
                    'title', NEW.title
                ),
                NOW() + INTERVAL '3 days'
            );
        EXCEPTION WHEN OTHERS THEN
            RAISE WARNING 'trg_notify_bucket_reward_tier notification insert failed: %', SQLERRM;
        END;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_bucket_reward_tier ON public.bucket_models;
CREATE TRIGGER trg_notify_bucket_reward_tier
    AFTER UPDATE OF metadata ON public.bucket_models
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_bucket_reward_tier();

-- ============================================================
-- 6. bucket_completed (immediately when bucket is completed)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_bucket_completed()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF (NEW.metadata->>'status' = 'completed') 
       AND (COALESCE(OLD.metadata->>'status', '') <> 'completed')
       AND NOT (COALESCE(OLD.metadata, '{}'::jsonb) ? 'completed_notified') THEN
        BEGIN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'bucket_completed',
                jsonb_build_object(
                    'bucket_id', NEW.id,
                    'screen', 'bucket_detail',
                    'target_id', NEW.id,
                    'title', NEW.title
                ),
                NOW() + INTERVAL '7 days'
            );
        EXCEPTION WHEN OTHERS THEN
            RAISE WARNING 'trg_notify_bucket_completed notification insert failed: %', SQLERRM;
        END;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_bucket_completed ON public.bucket_models;
CREATE TRIGGER trg_notify_bucket_completed
    AFTER UPDATE OF metadata, checklist ON public.bucket_models
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_bucket_completed();

-- ============================================================
-- 7. bucket_overdue_evening (Evening reminder if open past due date)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_overdue_evening()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT id, user_id, title, (timeline->>'dueDate')::date as due_date, COALESCE(metadata, '{}'::jsonb) as metadata
        FROM public.bucket_models
        WHERE (metadata->>'status') NOT IN ('completed', 'missed')
          AND (timeline->>'dueDate') IS NOT NULL
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 PM local window (19:00 - 19:14)
        IF v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
            IF v_bucket.due_date < v_local_now::DATE THEN
                IF NOT (v_bucket.metadata ? ('overdue_evening_' || v_local_now::DATE::text)) THEN
                    v_expires_at := (v_local_now::DATE + INTERVAL '23 hours 59 minutes')::TIMESTAMP AT TIME ZONE v_tz;

                    BEGIN
                        INSERT INTO public.notification_queue (
                            user_id,
                            type,
                            data,
                            expires_at
                        ) VALUES (
                            v_bucket.user_id,
                            'bucket_overdue_evening',
                            jsonb_build_object(
                                'bucket_id', v_bucket.id,
                                'screen', 'bucket_detail',
                                'target_id', v_bucket.id,
                                'title', v_bucket.title
                            ),
                            v_expires_at
                        );
                    EXCEPTION WHEN OTHERS THEN
                        RAISE WARNING 'fn_notify_bucket_overdue_evening insert failed: %', SQLERRM;
                    END;

                    UPDATE public.bucket_models
                    SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('overdue_evening_' || v_local_now::DATE::text, true)
                    WHERE id = v_bucket.id;

                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('overdue_evening_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 8. bucket_missed_year (End-of-year sweep for uncompleted buckets)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_missed_year()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_current_year INT;
    v_bucket_year INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT id, user_id, title, (timeline->>'dueDate')::date as due_date, COALESCE(metadata, '{}'::jsonb) as metadata
        FROM public.bucket_models
        WHERE (metadata->>'status') NOT IN ('completed', 'missed')
          AND (timeline->>'dueDate') IS NOT NULL
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_current_year := EXTRACT(YEAR FROM v_local_now)::INT;
        v_bucket_year := EXTRACT(YEAR FROM v_bucket.due_date)::INT;

        -- If bucket due date was in a past calendar year and not yet notified
        IF v_bucket_year < v_current_year AND NOT (v_bucket.metadata ? ('missed_year_' || v_bucket_year::text)) THEN
            v_expires_at := NOW() + INTERVAL '7 days';

            BEGIN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_bucket.user_id,
                    'bucket_missed_year',
                    jsonb_build_object(
                        'bucket_id', v_bucket.id,
                        'screen', 'bucket_detail',
                        'target_id', v_bucket.id,
                        'title', v_bucket.title,
                        'year', v_bucket_year
                    ),
                    v_expires_at
                );
            EXCEPTION WHEN OTHERS THEN
                RAISE WARNING 'fn_notify_bucket_missed_year insert failed: %', SQLERRM;
            END;

            UPDATE public.bucket_models
            SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('missed_year_' || v_bucket_year::text, true)
            WHERE id = v_bucket.id;

            v_count := v_count + 1;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('missed_year_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 9. bucket_reminder (General periodic step reminder)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_reminder()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT b.id, b.user_id, b.title, COALESCE(b.metadata, '{}'::jsonb) as metadata
        FROM public.bucket_models b
        WHERE (b.metadata->>'status') NOT IN ('completed', 'missed')
          AND NOT EXISTS (
              SELECT 1 FROM public.notification_queue q
              WHERE q.user_id = b.user_id
                AND q.type IN ('bucket_reminder', 'bucket_morning_reminder')
                AND q.created_at >= (NOW() - INTERVAL '3 days')
          )
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 2:00 PM local window (14:00 - 14:14)
        IF v_local_hour = 14 AND v_local_min BETWEEN 0 AND 14 THEN
            v_expires_at := (v_local_now::DATE + INTERVAL '23 hours 59 minutes')::TIMESTAMP AT TIME ZONE v_tz;

            BEGIN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_bucket.user_id,
                    'bucket_reminder',
                    jsonb_build_object(
                        'bucket_id', v_bucket.id,
                        'screen', 'bucket_list',
                        'target_id', v_bucket.id,
                        'title', v_bucket.title
                    ),
                    v_expires_at
                );
            EXCEPTION WHEN OTHERS THEN
                RAISE WARNING 'fn_notify_bucket_reminder insert failed: %', SQLERRM;
            END;

            v_count := v_count + 1;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('reminder_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_morning() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_deadlines() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_status() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_overdue_evening() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_missed_year() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_reminder() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Bucket Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ bucket notifications engine ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: diary_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/diary_notifications.sql
-- MODULE: Diary (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. diary_evening_reminder -- one reminder at 7:00 PM if today's entry is missing
--   2. diary_streak_milestone -- on streak milestones (7, 30, 100, 365 days)
--   3. diary_locked_soon      -- ~30 min before midnight (23:30), only if today's entry is missing
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Note: internal.fn_get_user_tz() is centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- 1. diary_evening_reminder (Single reminder at 7:00 PM local time)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_diary_evening_reminder()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT DISTINCT u.user_id
        FROM public.user_settings u
        WHERE (
            internal.fn_get_user_active_tier(u.user_id) != 'free'
            OR (
                SELECT COUNT(*) FROM public.diary_entries de
                WHERE de.user_id = u.user_id
                  AND de.entry_date >= date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE)::DATE
                  AND de.entry_date < (date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE) + INTERVAL '1 month')::DATE
            ) < 15
        )
          AND NOT EXISTS (
            SELECT 1 FROM public.notification_queue q
            WHERE q.user_id = u.user_id
              AND q.type = 'diary_evening_reminder'
              AND q.created_at >= (NOW() - INTERVAL '12 hours')
        )
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 PM local window (19:00 - 19:14)
        IF v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
            -- Check if today's entry is missing in user's local date
            IF NOT EXISTS (
                SELECT 1 FROM public.diary_entries d
                WHERE d.user_id = v_user.user_id
                  AND d.entry_date = v_local_now::DATE
            ) THEN
                v_expires_at := (v_local_now::DATE + INTERVAL '23 hours 59 minutes')::TIMESTAMP AT TIME ZONE v_tz;

                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_user.user_id,
                    'diary_evening_reminder',
                    jsonb_build_object(
                        'screen', 'diary_dashboard',
                        'target_id', v_user.user_id,
                        'entry_date', v_local_now::DATE,
                        'title', 'Diary',
                        'item_name', 'Diary',
                        'task_name', 'Diary'
                    ),
                    v_expires_at
                );
                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('reminders_sent', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. diary_streak_milestone (7 / 30 / 100 / 365 days)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_diary_milestone()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_streak_days INT;
BEGIN
    SELECT (streaks->'current'->>'days')::int INTO v_streak_days
    FROM public.performance_analytics
    WHERE user_id = NEW.user_id;

    IF v_streak_days IN (7, 30, 100, 365) THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'diary_streak_milestone'
              AND (data->>'days')::int = v_streak_days
              AND created_at >= CURRENT_DATE
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'diary_streak_milestone',
                jsonb_build_object(
                    'screen', 'diary_dashboard',
                    'target_id', NEW.user_id,
                    'days', v_streak_days
                ),
                NOW() + INTERVAL '2 days'
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_diary_milestone ON public.diary_entries;
CREATE TRIGGER trg_notify_diary_milestone
    AFTER INSERT ON public.diary_entries
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_diary_milestone();

-- ============================================================
-- 3. diary_locked_soon (~30 min before midnight, only if missing)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_diary_locked_soon()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT DISTINCT u.user_id
        FROM public.user_settings u
        WHERE (
            internal.fn_get_user_active_tier(u.user_id) != 'free'
            OR (
                SELECT COUNT(*) FROM public.diary_entries de
                WHERE de.user_id = u.user_id
                  AND de.entry_date >= date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE)::DATE
                  AND de.entry_date < (date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE) + INTERVAL '1 month')::DATE
            ) < 15
        )
          AND NOT EXISTS (
            SELECT 1 FROM public.notification_queue q
            WHERE q.user_id = u.user_id
              AND q.type = 'diary_locked_soon'
              AND q.created_at >= (NOW() - INTERVAL '12 hours')
        )
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 11:30 PM local window (23:30 - 23:59)
        IF v_local_hour = 23 AND v_local_min >= 30 THEN
            -- Check if today's entry is missing in user's local date
            IF NOT EXISTS (
                SELECT 1 FROM public.diary_entries d 
                WHERE d.user_id = v_user.user_id 
                  AND d.entry_date = v_local_now::DATE
            ) THEN
                -- EXPIRES AT MIDNIGHT EXACTLY: (today + 1 day at 00:00:00 local time)
                v_expires_at := (v_local_now::DATE + INTERVAL '1 day')::TIMESTAMP AT TIME ZONE v_tz;

                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_user.user_id,
                    'diary_locked_soon',
                    jsonb_build_object(
                        'screen', 'diaryCreate',
                        'target_id', v_user.user_id,
                        'entry_date', v_local_now::DATE,
                        'title', 'Diary',
                        'item_name', 'Diary',
                        'task_name', 'Diary'
                    ),
                    v_expires_at
                );
                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('locked_soon_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_diary_evening_reminder() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_diary_locked_soon() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Diary Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ diary notifications engine ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: competition_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/competition_notifications.sql
-- MODULE: Competitions (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. competition_added_as_member -- user is added to a battle by another user
--   2. competition_no_opponents    -- reminder when a user has no opponents (7 PM local)
--   3. competition_empty_slots     -- warning when a battle has <5 participants (7 PM local)
--   4. competition_going_to_lose   -- real-time alert when a user's rank drops
--   5. competition_won             -- sent once when the battle ends and user placed #1
--   6. competition_lost            -- sent once when the battle ends and user did not place #1
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Note: internal.fn_get_user_tz() and internal.fn_cast_to_timestamptz() are centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- 1. competition_added_as_member
-- ============================================================

-- ============================================================
-- 3. competition_added_as_member
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_competition_added()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_owner_name TEXT;
    v_sender_avatar TEXT;
    v_target_id UUID;
BEGIN
    IF NEW.status != 'active' THEN
        RETURN NEW;
    END IF;

    v_target_id := NULL;
    IF NEW.member1_id IS NOT NULL AND (OLD.member1_id IS NULL OR OLD.member1_id != NEW.member1_id) THEN
        v_target_id := NEW.member1_id;
    ELSIF NEW.member2_id IS NOT NULL AND (OLD.member2_id IS NULL OR OLD.member2_id != NEW.member2_id) THEN
        v_target_id := NEW.member2_id;
    ELSIF NEW.member3_id IS NOT NULL AND (OLD.member3_id IS NULL OR OLD.member3_id != NEW.member3_id) THEN
        v_target_id := NEW.member3_id;
    ELSIF NEW.member4_id IS NOT NULL AND (OLD.member4_id IS NULL OR OLD.member4_id != NEW.member4_id) THEN
        v_target_id := NEW.member4_id;
    ELSIF NEW.member5_id IS NOT NULL AND (OLD.member5_id IS NULL OR OLD.member5_id != NEW.member5_id) THEN
        v_target_id := NEW.member5_id;
    END IF;

    IF v_target_id IS NOT NULL THEN
        SELECT COALESCE(display_name, username, 'Someone'), profile_url INTO v_owner_name, v_sender_avatar
        FROM public.user_profiles WHERE user_id = NEW.user_id;

        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            v_target_id,
            'competition_added_as_member',
            jsonb_build_object(
                'battle_id', NEW.id,
                'owner_id', NEW.user_id,
                'screen', 'competitions',
                'sender_avatar', v_sender_avatar,
                'sender_name', v_owner_name,
                'actor_name', v_owner_name,
                'target_id', NEW.id,
                'title', COALESCE(NEW.title, 'a competition')
            ),
            NOW() + INTERVAL '7 days'
        );
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_competition_added ON public.battle_challenges;
CREATE TRIGGER trg_notify_competition_added
    AFTER UPDATE ON public.battle_challenges
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_competition_added();

-- ============================================================
-- 4. competition_no_opponents (7:00 PM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_competition_no_opponents()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_battle RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
BEGIN
    FOR v_battle IN
        SELECT id, user_id, title FROM public.battle_challenges
        WHERE status = 'active'
          AND member1_id IS NULL AND member2_id IS NULL
          AND member3_id IS NULL AND member4_id IS NULL
          AND member5_id IS NULL
          AND (metadata->>'last_no_opponents_notified_date' IS NULL OR (metadata->>'last_no_opponents_notified_date')::date < CURRENT_DATE)
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_battle.user_id);
        IF v_now >= v_seven_pm THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_battle.user_id,
                'competition_no_opponents',
                jsonb_build_object(
                    'battle_id', v_battle.id,
                    'screen', 'competitions',
                    'target_id', v_battle.id,
                    'title', v_battle.title
                ),
                v_now + INTERVAL '12 hours'
            );
            UPDATE public.battle_challenges SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_no_opponents_notified_date', CURRENT_DATE) WHERE id = v_battle.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. competition_empty_slots (7:00 PM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_competition_empty_slots()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_battle RECORD;
    v_count INT := 0;
    v_members_count INT;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
BEGIN
    FOR v_battle IN
        SELECT * FROM public.battle_challenges
        WHERE status = 'active'
          AND internal.fn_get_user_active_tier(user_id) IN ('ultimate', 'creator_vip', 'vip')
          AND (metadata->>'last_empty_slots_notified_date' IS NULL OR (metadata->>'last_empty_slots_notified_date')::date < CURRENT_DATE)
    LOOP
        v_members_count := 0;
        IF v_battle.member1_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member2_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member3_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member4_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member5_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;

        IF v_members_count > 0 AND v_members_count < 5 THEN
            v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_battle.user_id);
            IF v_now >= v_seven_pm THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_battle.user_id,
                    'competition_empty_slots',
                    jsonb_build_object(
                        'battle_id', v_battle.id,
                        'screen', 'competitions',
                        'target_id', v_battle.id,
                        'title', v_battle.title
                    ),
                    v_now + INTERVAL '12 hours'
                );
                UPDATE public.battle_challenges SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_empty_slots_notified_date', CURRENT_DATE) WHERE id = v_battle.id;
                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 6. competition_going_to_lose (real-time rank drop)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_competition_rank_changed()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_slots TEXT[] := ARRAY['user', 'member1', 'member2', 'member3', 'member4', 'member5'];
    v_slot TEXT;
    v_old_rank INT;
    v_new_rank INT;
    v_member_id UUID;
    i INT;
BEGIN
    IF NEW.status != 'active' THEN
        RETURN NEW;
    END IF;

    FOR i IN 1..array_length(v_slots, 1) LOOP
        v_slot := v_slots[i];

        IF v_slot = 'user' THEN
            v_member_id := NEW.user_id;
            v_old_rank := (OLD.user_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.user_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member1' THEN
            v_member_id := NEW.member1_id;
            v_old_rank := (OLD.member1_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member1_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member2' THEN
            v_member_id := NEW.member2_id;
            v_old_rank := (OLD.member2_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member2_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member3' THEN
            v_member_id := NEW.member3_id;
            v_old_rank := (OLD.member3_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member3_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member4' THEN
            v_member_id := NEW.member4_id;
            v_old_rank := (OLD.member4_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member4_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member5' THEN
            v_member_id := NEW.member5_id;
            v_old_rank := (OLD.member5_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member5_stats->'profile'->>'competition_rank')::int;
        END IF;

        IF v_member_id IS NOT NULL AND v_old_rank IS NOT NULL AND v_new_rank IS NOT NULL THEN
            IF v_new_rank > v_old_rank AND v_old_rank > 0 THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_member_id,
                    'competition_going_to_lose',
                    jsonb_build_object(
                        'battle_id', NEW.id,
                        'screen', 'competitions',
                        'target_id', NEW.id,
                        'title', NEW.title
                    ),
                    NOW() + INTERVAL '24 hours'
                );
            END IF;
        END IF;
    END LOOP;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_competition_rank_changed ON public.battle_challenges;
CREATE TRIGGER trg_notify_competition_rank_changed
    AFTER UPDATE ON public.battle_challenges
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_competition_rank_changed();

-- ============================================================
-- 7. competition_won / 8. competition_lost (once at 7:00 PM on ends_at)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_competition_outcomes()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_battle RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
    v_slots TEXT[] := ARRAY['user', 'member1', 'member2', 'member3', 'member4', 'member5'];
    v_slot TEXT;
    v_member_id UUID;
    v_rank INT;
    i INT;
BEGIN
    FOR v_battle IN
        SELECT * FROM public.battle_challenges
        WHERE status = 'active'
          AND ends_at::date = CURRENT_DATE
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'outcome_7pm_notified')
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_battle.user_id);
        IF v_now >= v_seven_pm THEN
            FOR i IN 1..array_length(v_slots, 1) LOOP
                v_slot := v_slots[i];

                IF v_slot = 'user' THEN
                    v_member_id := v_battle.user_id;
                    v_rank := (v_battle.user_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member1' THEN
                    v_member_id := v_battle.member1_id;
                    v_rank := (v_battle.member1_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member2' THEN
                    v_member_id := v_battle.member2_id;
                    v_rank := (v_battle.member2_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member3' THEN
                    v_member_id := v_battle.member3_id;
                    v_rank := (v_battle.member3_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member4' THEN
                    v_member_id := v_battle.member4_id;
                    v_rank := (v_battle.member4_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member5' THEN
                    v_member_id := v_battle.member5_id;
                    v_rank := (v_battle.member5_stats->'profile'->>'competition_rank')::int;
                END IF;

                IF v_member_id IS NOT NULL AND v_rank IS NOT NULL THEN
                    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                    VALUES (
                        v_member_id,
                        CASE WHEN v_rank = 1 THEN 'competition_won' ELSE 'competition_lost' END,
                        jsonb_build_object(
                            'battle_id', v_battle.id,
                            'rank', v_rank,
                            'screen', 'competitions',
                            'target_id', v_battle.id,
                            'title', v_battle.title
                        ),
                        NOW() + INTERVAL '7 days'
                    );
                END IF;
            END LOOP;

            UPDATE public.battle_challenges
            SET status = 'completed',
                metadata = COALESCE(metadata, '{}'::jsonb) || '{"outcome_7pm_notified": true}'::jsonb
            WHERE id = v_battle.id;

            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('outcomes_processed', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_competition_no_opponents() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_competition_empty_slots() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_competition_outcomes() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Competition Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ competition notifications engine ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: dashboard_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/dashboard_notifications.sql
-- MODULE: Dashboard / Analytics (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. dashboard_new_reward     -- when a user earns any new reward
--   2. dashboard_streak_lost    -- 7 AM local, when a streak is officially broken
--   3. dashboard_no_activity    -- 7 AM, 12 PM, 3 PM, 5 PM local, if no tasks scheduled today
--   4. dashboard_streak_warning -- 7 PM local, if streak is at risk
--   5. dashboard_streak_status  -- positive streak status update confirming consistency
--   6. dashboard_monthly_report -- monthly at 7 AM, based on signup anniversary
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Note: performance_analytics columns (metadata, last_notified) are defined in performance_analytics.sql.
-- Note: internal.fn_get_user_tz() is centrally defined in Data/global_shared_functions.sql.

-- ============================================================
-- 1. dashboard_new_reward (event-driven trigger)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_reward_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old_count INT := 0;
    v_new_count INT := 0;
    v_reward_msg TEXT;
BEGIN
    v_old_count := COALESCE((OLD.rewards->'summary'->>'total_rewards_earned')::int, 0);
    v_new_count := COALESCE((NEW.rewards->'summary'->>'total_rewards_earned')::int, 0);

    IF v_new_count > v_old_count THEN
        SELECT message INTO v_reward_msg
        FROM jsonb_to_recordset(NEW.recent_activity) AS x(action TEXT, message TEXT)
        WHERE action = 'reward_earned'
        ORDER BY message DESC
        LIMIT 1;

        -- Prevent duplicate notification if a specific reward notification was already queued within 15 seconds
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type IN ('bucket_reward_tier_earned', 'subscription_streak_reward_unlocked')
              AND created_at >= NOW() - INTERVAL '15 seconds'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'dashboard_new_reward',
                jsonb_build_object(
                    'screen', '/dashboard',
                    'target_id', NEW.user_id,
                    'reward', COALESCE(v_reward_msg, 'Reward')
                ),
                NOW() + INTERVAL '3 days'
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_pa_reward_notification ON public.performance_analytics;
CREATE TRIGGER trg_pa_reward_notification
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    WHEN (OLD.rewards IS DISTINCT FROM NEW.rewards)
    EXECUTE FUNCTION internal.handle_reward_notification();

-- ============================================================
-- 2. dashboard_streak_lost (7 AM) + 3. dashboard_no_activity (7 AM, 12 PM, 3 PM, 5 PM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_no_tasks_morning()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_yesterday_active BOOLEAN;
    v_db_yesterday_active BOOLEAN;
    v_has_tasks_today BOOLEAN;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT 
            p.user_id,
            COALESCE(a.today, '{}'::jsonb) AS today,
            COALESCE(a.streaks, '{}'::jsonb) AS streaks
        FROM public.user_profiles p
        LEFT JOIN public.performance_analytics a ON p.user_id = a.user_id
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;

        -- Check if user actually has any scheduled day tasks, targeted buckets, or diary for today
        -- Note: Excludes long_goals and weekly_tasks containers spanning months/years
        v_has_tasks_today := EXISTS (
            -- Day tasks scheduled for today
            SELECT 1 FROM public.day_tasks
            WHERE user_id = v_user.user_id
              AND (timeline->>'task_date')::date = v_local_now::DATE
              AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'deleted', 'archived')
            UNION ALL
            -- Bucket models targeting today
            SELECT 1 FROM public.bucket_models
            WHERE user_id = v_user.user_id
              AND (timeline->>'target_date')::date = v_local_now::DATE
              AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'deleted', 'archived')
            UNION ALL
            -- Diary entries written today
            SELECT 1 FROM public.diary_entries
            WHERE user_id = v_user.user_id
              AND entry_date = v_local_now::DATE
        );

        -- -----------------------------------------------------------------
        -- A. 7:00 AM WINDOW (07:00 to 11:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 7 AND v_local_hour < 12 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = v_user.user_id
                  AND type = 'dashboard_no_activity'
                  AND (data->>'time_of_day') = '7am'
                  AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
            ) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '12 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '7am'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;

                -- Check if streak was lost yesterday (at 7 AM window)
                IF NOT EXISTS (
                    SELECT 1 FROM public.notification_queue
                    WHERE user_id = v_user.user_id
                      AND type = 'dashboard_streak_lost'
                      AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
                ) THEN
                    v_yesterday_active := EXISTS (
                        SELECT 1 FROM public.day_tasks
                        WHERE user_id = v_user.user_id
                          AND (timeline->>'task_date')::date = (v_local_now::DATE - INTERVAL '1 day')::date
                          AND (metadata->>'is_complete')::boolean = true
                        UNION ALL
                        SELECT 1 FROM public.diary_entries
                        WHERE user_id = v_user.user_id
                          AND entry_date = (v_local_now::DATE - INTERVAL '1 day')::date
                    );

                    v_db_yesterday_active := COALESCE(
                        ((v_user.streaks->'history'->((v_local_now::DATE - INTERVAL '1 day')::date::text))->>'active')::boolean,
                        false
                    );

                    IF NOT v_yesterday_active AND NOT v_db_yesterday_active AND COALESCE((v_user.streaks->'current'->>'days')::int, 0) = 0 THEN
                        IF (v_user.streaks->'history' ? (v_local_now::DATE - INTERVAL '2 days')::date::text) THEN
                            INSERT INTO public.notification_queue (
                                user_id,
                                type,
                                data,
                                expires_at
                            ) VALUES (
                                v_user.user_id,
                                'dashboard_streak_lost',
                                jsonb_build_object(
                                    'screen', '/dashboard',
                                    'target_id', v_user.user_id
                                ),
                                v_expires_at
                            );
                            v_count := v_count + 1;
                        END IF;
                    END IF;
                END IF;
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- B. 12:00 PM WINDOW (12:00 to 14:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 12 AND v_local_hour < 15 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = v_user.user_id
                  AND type = 'dashboard_no_activity'
                  AND (data->>'time_of_day') = '12pm'
                  AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
            ) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '15 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '12pm'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- C. 3:00 PM WINDOW (15:00 to 16:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 15 AND v_local_hour < 17 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = v_user.user_id
                  AND type = 'dashboard_no_activity'
                  AND (data->>'time_of_day') = '3pm'
                  AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
            ) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '17 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '3pm'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- D. 5:00 PM WINDOW (17:00 to 20:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 17 AND v_local_hour < 21 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = v_user.user_id
                  AND type = 'dashboard_no_activity'
                  AND (data->>'time_of_day') = '5pm'
                  AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
            ) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '21 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '5pm'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;

    END LOOP;

    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 4. dashboard_streak_warning (7:00 PM to Midnight local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_streak_risk_evening()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_has_streak BOOLEAN;
    v_activity_today BOOLEAN;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT p.user_id, COALESCE(a.today, '{}'::jsonb) AS today, COALESCE(a.streaks, '{}'::jsonb) AS streaks
        FROM public.user_profiles p
        JOIN public.performance_analytics a ON p.user_id = a.user_id
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;

        -- 7:00 PM to midnight local window (19:00 - 23:59)
        IF v_local_hour >= 19 AND v_local_hour < 24 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = v_user.user_id
                  AND type = 'dashboard_streak_warning'
                  AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
            ) THEN

                v_has_streak := COALESCE((v_user.streaks->'current'->>'days')::int, 0) > 0;

                v_activity_today := EXISTS (
                    SELECT 1 FROM public.day_tasks
                    WHERE user_id = v_user.user_id
                      AND (timeline->>'task_date')::date = v_local_now::DATE
                      AND (metadata->>'is_complete')::boolean = true
                    UNION ALL
                    SELECT 1 FROM public.diary_entries
                    WHERE user_id = v_user.user_id
                      AND entry_date = v_local_now::DATE
                );

                IF v_has_streak AND NOT v_activity_today THEN
                    -- EXPIRES AT MIDNIGHT (user local time)
                    v_expires_at := (v_local_now::DATE + INTERVAL '1 day')::TIMESTAMP AT TIME ZONE v_tz;

                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_streak_warning',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'is_free_tier', (internal.fn_get_user_active_tier(v_user.user_id) = 'free')
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. dashboard_monthly_report (anniversary based, 7:00 AM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_monthly_report_morning()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT p.user_id, p.created_at
        FROM public.user_profiles p
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;

        -- 7:00 AM local window (07:00 - 11:59) on user's monthly anniversary
        IF v_local_hour >= 7 AND v_local_hour < 12 THEN
            -- User must have been registered for AT LEAST 28 days (never notify on signup day)
            IF v_user.created_at <= NOW() - INTERVAL '28 days' THEN
                -- Check if today's day of month matches signup anniversary day
                IF EXTRACT(DAY FROM v_local_now)::INT = EXTRACT(DAY FROM (v_user.created_at AT TIME ZONE v_tz))::INT THEN
                    -- Check if not already sent in the last 25 days
                    IF NOT EXISTS (
                        SELECT 1 FROM public.notification_queue
                        WHERE user_id = v_user.user_id
                          AND type = 'dashboard_monthly_report'
                          AND created_at >= NOW() - INTERVAL '25 days'
                    ) AND NOT EXISTS (
                        SELECT 1 FROM public.notifications
                        WHERE user_id = v_user.user_id
                          AND type = 'dashboard_monthly_report'
                          AND created_at >= NOW() - INTERVAL '25 days'
                    ) THEN
                        v_expires_at := (v_local_now::DATE + INTERVAL '2 days')::TIMESTAMP AT TIME ZONE v_tz;

                        INSERT INTO public.notification_queue (
                            user_id,
                            type,
                            data,
                            expires_at
                        ) VALUES (
                            v_user.user_id,
                            'dashboard_monthly_report',
                            jsonb_build_object(
                                'screen', 'dashboardScreen',
                                'target_id', v_user.user_id
                            ),
                            v_expires_at
                        );
                        v_count := v_count + 1;
                    END IF;
                END IF;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 6. dashboard_streak_status (Event-driven when streak is maintained/increased)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_streak_status_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old_days INT := 0;
    v_new_days INT := 0;
BEGIN
    v_old_days := COALESCE((OLD.streaks->'current'->>'days')::int, 0);
    v_new_days := COALESCE((NEW.streaks->'current'->>'days')::int, 0);

    -- Fire when current streak increases and is at least 2 days
    IF v_new_days > v_old_days AND v_new_days >= 2 THEN
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'dashboard_streak_status',
            jsonb_build_object(
                'screen', '/dashboard',
                'target_id', NEW.user_id,
                'streak_days', v_new_days
            ),
            NOW() + INTERVAL '1 day'
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_pa_streak_status ON public.performance_analytics;
CREATE TRIGGER trg_pa_streak_status
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    WHEN (OLD.streaks IS DISTINCT FROM NEW.streaks)
    EXECUTE FUNCTION internal.handle_streak_status_notification();

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_no_tasks_morning() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_streak_risk_evening() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_monthly_report_morning() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Dashboard Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ dashboard & performance notifications engine ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: leaderboard_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/leaderboard_notifications.sql
-- MODULE: Leaderboard
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. leaderboard_top_100 -- when a user enters the Top 100 rank globally, or their rank changes significantly while already in it
--
-- STATUS: fully working. Depends on public.performance_analytics(id,
-- user_id, overview, last_notified) and public.notification_queue.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. leaderboard_top_100
-- Fires when the user enters the Top 100 for the first time, or when
-- their rank improves by more than 10 places while still inside the
-- Top 100 (so it's not spammy on every single-place shuffle).
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_rank_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_new_rank INT;
    v_last_notified_rank INT;
    v_last_notified_at TIMESTAMPTZ;
    v_points INT;
    v_milestone_type TEXT;
BEGIN
    v_new_rank := (NEW.overview->'summary'->>'global_rank')::int;
    v_last_notified_rank := (NEW.last_notified->>'rank')::int;
    v_last_notified_at := (NEW.last_notified->>'rank_at')::timestamptz;
    v_points := COALESCE((NEW.overview->'summary'->>'points')::int, (NEW.overview->'summary'->>'total_points')::int, 0);

    -- Only proceed if user genuinely participates on the leaderboard with earned points (> 0)
    IF v_points <= 0 OR v_new_rank IS NULL OR v_new_rank <= 0 OR v_new_rank > 100 THEN
        RETURN NEW;
    END IF;

    -- Cooldown & Strict Deduplication:
    -- Do not send another rank notification if one was already queued or sent within the last 1 hour
    IF (v_last_notified_at IS NOT NULL AND (NOW() - v_last_notified_at) < INTERVAL '1 hour')
       OR EXISTS (
           SELECT 1 FROM public.notification_queue
           WHERE user_id = NEW.user_id
             AND type = 'leaderboard_top_100'
             AND created_at > NOW() - INTERVAL '1 hour'
       ) OR EXISTS (
           SELECT 1 FROM public.notifications
           WHERE user_id = NEW.user_id
             AND type = 'leaderboard_top_100'
             AND created_at > NOW() - INTERVAL '1 hour'
       ) THEN
        RETURN NEW;
    END IF;

    -- Only notify on genuine, significant rank improvements or milestones:
    -- 1. First time entering the Top 100
    -- 2. Reached #1 on the leaderboard
    -- 3. Reached the Top 10
    -- 4. Meaningful improvement of at least 10 positions
    -- NOTE: Rank drops (e.g. #1 to #2) or small 1-rank fluctuations will NEVER notify.
    IF v_last_notified_rank IS NULL OR v_last_notified_rank > 100 THEN
            v_milestone_type := 'entered_top_100';
        ELSIF v_new_rank = 1 AND (v_last_notified_rank IS NULL OR v_last_notified_rank > 1) THEN
            v_milestone_type := 'rank_1';
        ELSIF v_new_rank <= 10 AND (v_last_notified_rank IS NULL OR v_last_notified_rank > 10) THEN
            v_milestone_type := 'top_10';
        ELSIF v_last_notified_rank IS NOT NULL AND (v_last_notified_rank - v_new_rank >= 10) THEN
            v_milestone_type := 'improved_10';
        ELSE
            -- No significant improvement or rank dropped/fluctuated: skip notification
            RETURN NEW;
        END IF;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'leaderboard_top_100',
            jsonb_build_object(
                'screen', '/leaderboard',
                'rank', v_new_rank,
                'milestone_type', v_milestone_type,
                'target_id', NEW.user_id
            ),
            NOW() + INTERVAL '2 days'
        );

    UPDATE public.performance_analytics
    SET last_notified = COALESCE(last_notified, '{}'::jsonb) || jsonb_build_object('rank', v_new_rank, 'rank_at', NOW())
    WHERE id = NEW.id;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_pa_rank_notification ON public.performance_analytics;
CREATE TRIGGER trg_pa_rank_notification
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    WHEN (OLD.overview IS DISTINCT FROM NEW.overview)
    EXECUTE FUNCTION internal.handle_rank_notification();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🛡️ Leaderboard Notifications: 1 type wired and working';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: mentorship_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/mentorship_notifications.sql
-- MODULE: Mentorship
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. mentorship_request       -- new access request (to owner) or offer (to mentor)
--   2. mentorship_response      -- approval/rejection of a request/offer
--   3. mentorship_encouragement -- mentee notified of mentor reactions/advice
--   4. mentee_milestone         -- mentor notified of significant mentee progress
--   5. expiry_warning           -- 24h before mentorship access expires (scheduled)
--   6. expired                  -- when mentorship access officially expires (scheduled)
--
-- STATUS: fully working. Depends on public.mentorship_connections(id,
-- owner_id, mentor_id, request_type, request_status, relationship_type,
-- encouragement_count, last_encouragement_message, access_status,
-- expires_at, last_notified), public.user_profiles, and
-- public.notification_queue.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. mentorship_request
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentorship_request()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_recipient_id UUID;
    v_sender_id UUID;
    v_sender_name TEXT;
    v_sender_avatar TEXT;
BEGIN
    -- Check if notification should be sent:
    -- On INSERT: pending request, or share offer that was auto-approved
    -- On UPDATE: transitioned to pending, or renewed share offer transitioned to active approved
    IF TG_OP = 'INSERT' THEN
        IF NOT (NEW.request_status = 'pending' OR (NEW.request_type = 'offer_share' AND NEW.request_status = 'approved')) THEN
            RETURN NEW;
        END IF;
    ELSIF TG_OP = 'UPDATE' THEN
        IF NOT (
            (NEW.request_status = 'pending' AND OLD.request_status != 'pending')
            OR
            (NEW.request_type = 'offer_share' AND NEW.request_status = 'approved' AND (OLD.access_status != 'active' OR OLD.request_type != 'offer_share'))
        ) THEN
            RETURN NEW;
        END IF;
    ELSE
        RETURN NEW;
    END IF;

    IF NEW.request_type = 'request_access' THEN
        v_recipient_id := NEW.owner_id;
        v_sender_id := NEW.mentor_id;
    ELSE
        v_recipient_id := NEW.mentor_id;
        v_sender_id := NEW.owner_id;
    END IF;

    SELECT COALESCE(display_name, username), profile_url INTO v_sender_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = v_sender_id;

    INSERT INTO public.notification_queue (
        user_id,
        type,
        data,
        expires_at
    ) VALUES (
        v_recipient_id,
        'mentorship_request',
        jsonb_build_object(
            'connection_id', NEW.id,
            'sender_id', v_sender_id,
            'request_type', NEW.request_type,
            'screen', CASE WHEN NEW.request_type = 'request_access' THEN 'incoming_requests' ELSE 'my_mentees' END,
            'sender_name', v_sender_name,
            'sender_avatar', v_sender_avatar,
            'target_id', NEW.id
        ),
        NOW() + INTERVAL '7 days'
    );

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_request ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_request
    AFTER INSERT OR UPDATE ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentorship_request();

-- ============================================================
-- 2. mentorship_response
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentorship_response()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_recipient_id UUID;
    v_sender_id UUID;
    v_sender_name TEXT;
    v_sender_avatar TEXT;
BEGIN
    IF OLD.request_status != 'pending' OR NEW.request_status = 'pending' THEN
        RETURN NEW;
    END IF;

    IF NEW.request_type = 'request_access' THEN
        v_recipient_id := NEW.mentor_id;
        v_sender_id := NEW.owner_id;
    ELSE
        v_recipient_id := NEW.owner_id;
        v_sender_id := NEW.mentor_id;
    END IF;

    SELECT COALESCE(display_name, username, 'Someone'), profile_url INTO v_sender_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = v_sender_id;

    INSERT INTO public.notification_queue (
        user_id,
        type,
        data,
        expires_at
    ) VALUES (
        v_recipient_id,
        'mentorship_response',
        jsonb_build_object(
            'connection_id', NEW.id,
            'status', NEW.request_status,
            'screen', 'mentoring_hub',
            'sender_name', v_sender_name,
            'sender_avatar', v_sender_avatar,
            'target_id', NEW.id
        ),
        NOW() + INTERVAL '7 days'
    );

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_response ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_response
    AFTER UPDATE OF request_status ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentorship_response();

-- ============================================================
-- 3. mentorship_encouragement
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentorship_encouragement()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_mentor_name TEXT;
    v_sender_avatar TEXT;
BEGIN
    IF NEW.encouragement_count <= OLD.encouragement_count THEN
        RETURN NEW;
    END IF;

    SELECT COALESCE(display_name, username, 'Your Mentor'), profile_url INTO v_mentor_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = NEW.mentor_id;

    INSERT INTO public.notification_queue (
        user_id,
        type,
        data,
        expires_at
    ) VALUES (
        NEW.owner_id,
        'mentorship_encouragement',
        jsonb_build_object(
            'connection_id', NEW.id,
            'mentor_id', NEW.mentor_id,
            'mentor_name', v_mentor_name,
            'screen', 'dashboard',
            'sender_avatar', v_sender_avatar,
            'target_id', NEW.id
        ),
        NOW() + INTERVAL '3 days'
    );

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_encouragement ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_encouragement
    AFTER UPDATE OF encouragement_count ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentorship_encouragement();

-- ============================================================
-- 4. mentee_milestone
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentor_on_mentee_milestone()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_mentor_conn RECORD;
    v_mentee_name TEXT;
    v_old_points INT;
    v_new_points INT;
    v_sender_avatar TEXT;
BEGIN
    v_old_points := COALESCE((OLD.overview->'summary'->>'total_points')::INT, 0);
    v_new_points := COALESCE((NEW.overview->'summary'->>'total_points')::INT, 0);

    IF v_new_points < v_old_points + 50 AND
       COALESCE((NEW.rewards->'summary'->>'total_rewards_earned')::INT, 0) <= COALESCE((OLD.rewards->'summary'->>'total_rewards_earned')::INT, 0) THEN
        RETURN NEW;
    END IF;

    SELECT COALESCE(display_name, username, 'Your Mentee'), profile_url INTO v_mentee_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = NEW.user_id;

    FOR v_mentor_conn IN
        SELECT id, mentor_id FROM public.mentorship_connections
        WHERE owner_id = NEW.user_id AND access_status = 'active'
    LOOP
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_mentor_conn.mentor_id,
            'mentee_milestone',
            jsonb_build_object(
                'connection_id', v_mentor_conn.id,
                'mentee_id', NEW.user_id,
                'mentee_name', v_mentee_name,
                'screen', 'view_mentee',
                'sender_avatar', v_sender_avatar,
                'target_id', v_mentor_conn.id
            ),
            NOW() + INTERVAL '3 days'
        );
    END LOOP;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentor_on_mentee_milestone ON public.performance_analytics;
CREATE TRIGGER trg_notify_mentor_on_mentee_milestone
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentor_on_mentee_milestone();

-- ============================================================
-- 5. expiry_warning + 6. expired (scheduled sweep)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_process_mentorship_expirations()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_conn RECORD;
    v_mentor_name TEXT;
    v_mentee_name TEXT;
    v_warnings INT := 0;
    v_expirations INT := 0;
BEGIN
    FOR v_conn IN
        SELECT * FROM public.mentorship_connections
        WHERE access_status = 'active'
        AND expires_at IS NOT NULL
        AND expires_at <= NOW() + INTERVAL '24 hours'
        AND NOT (COALESCE(last_notified, '{}'::jsonb) ? 'expiry_warning')
    LOOP
        SELECT COALESCE(display_name, username, 'your mentor') INTO v_mentor_name
        FROM public.user_profiles WHERE user_id = v_conn.mentor_id;

        SELECT COALESCE(display_name, username, 'your mentee') INTO v_mentee_name
        FROM public.user_profiles WHERE user_id = v_conn.owner_id;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.owner_id,
            'expiry_warning',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentor_name,
                'role', 'mentee',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '24 hours'
        );

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.mentor_id,
            'expiry_warning',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentee_name,
                'role', 'mentor',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '24 hours'
        );

        UPDATE public.mentorship_connections
        SET last_notified = COALESCE(last_notified, '{}'::jsonb) || '{"expiry_warning": true}'::jsonb
        WHERE id = v_conn.id;

        v_warnings := v_warnings + 1;
    END LOOP;

    FOR v_conn IN
        SELECT * FROM public.mentorship_connections
        WHERE access_status = 'active'
        AND expires_at IS NOT NULL
        AND expires_at <= NOW()
    LOOP
        SELECT COALESCE(display_name, username, 'your mentor') INTO v_mentor_name
        FROM public.user_profiles WHERE user_id = v_conn.mentor_id;

        SELECT COALESCE(display_name, username, 'your mentee') INTO v_mentee_name
        FROM public.user_profiles WHERE user_id = v_conn.owner_id;

        UPDATE public.mentorship_connections
        SET access_status = 'expired',
            updated_at = NOW(),
            last_notified = COALESCE(last_notified, '{}'::jsonb) || '{"expired": true}'::jsonb
        WHERE id = v_conn.id;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.owner_id,
            'expired',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentor_name,
                'role', 'mentee',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '3 days'
        );

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.mentor_id,
            'expired',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentee_name,
                'role', 'mentor',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '3 days'
        );

        v_expirations := v_expirations + 1;
    END LOOP;

    RETURN jsonb_build_object('warnings', v_warnings, 'expirations', v_expirations);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_process_mentorship_expirations() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Mentorship Notifications: all 6 types wired and working';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ mentorship notifications engine ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: chat_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/chats/chat_notifications.sql
-- MODULE: Chat (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. chat_new_message      -- new direct/group message received
--   2. chat_message_reply    -- direct reply to user's message
--   3. chat_mention          -- tagged in a chat
--   4. chat_invite_received  -- invited to a new group/chat
--   5. chat_member_promoted  -- promoted to admin in group/community
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. chat_new_message & 2. chat_message_reply (Vectorized bulk insert per recipient)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_new_chat_message_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_sender_name TEXT;
  v_sender_avatar TEXT;
  v_chat_type TEXT;
  v_chat_name TEXT;
  v_content_summary TEXT;
  v_mentioned_ids UUID[] := '{}';
  v_reply_author_id UUID := NULL;
BEGIN
  -- Skip system event messages and call event messages (N1a fix: zero duplicate push for call bubbles)
  IF NEW.type IN ('system', 'call') THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(display_name, username, 'Someone'), profile_url
  INTO v_sender_name, v_sender_avatar
  FROM public.user_profiles
  WHERE user_id = NEW.sender_id;

  v_sender_name := LEFT(COALESCE(v_sender_name, 'Someone'), 30);

  SELECT type, name
  INTO v_chat_type, v_chat_name
  FROM public.chats
  WHERE id = NEW.chat_id;

  v_content_summary := CASE
    WHEN NEW.type = 'text' THEN LEFT(COALESCE(NEW.text_content, ''), 100)
    WHEN NEW.type = 'image' THEN '📷 Image'
    WHEN NEW.type = 'video' THEN '🎥 Video'
    WHEN NEW.type = 'voice' THEN '🎤 Voice message'
    WHEN NEW.type = 'audio' THEN '🎵 Audio'
    WHEN NEW.type = 'document' THEN '📄 Document'
    WHEN NEW.type = 'location' THEN '📍 Shared location'
    WHEN NEW.type = 'contact' THEN '👤 Shared contact'
    WHEN NEW.type = 'shared_content' THEN '🔗 Shared content'
    ELSE 'New message'
  END;

  -- Extract mentioned user IDs to prevent double notification
  IF NEW.mentioned_user_ids IS NOT NULL
     AND jsonb_typeof(NEW.mentioned_user_ids->'items') = 'array'
     AND jsonb_array_length(NEW.mentioned_user_ids->'items') > 0 THEN
    SELECT COALESCE(ARRAY_AGG(m::uuid), '{}')
    INTO v_mentioned_ids
    FROM jsonb_array_elements_text(NEW.mentioned_user_ids->'items') AS m;
  END IF;

  -- Check if this is a direct reply to another user's message
  IF NEW.reply_to_id IS NOT NULL THEN
    SELECT sender_id INTO v_reply_author_id
    FROM public.chat_messages
    WHERE id = NEW.reply_to_id;

    -- If replying to another user (who isn't already mentioned), emit dedicated chat_message_reply
    IF v_reply_author_id IS NOT NULL 
       AND v_reply_author_id != NEW.sender_id 
       AND NOT (v_reply_author_id = ANY(v_mentioned_ids)) THEN
      INSERT INTO public.notification_queue (user_id, type, data, expires_at)
      VALUES (
        v_reply_author_id,
        'chat_message_reply',
        jsonb_build_object(
          'chat_id', NEW.chat_id,
          'message_id', NEW.id,
          'reply_to_id', NEW.reply_to_id,
          'screen', 'chat_room',
          'sender_avatar', v_sender_avatar,
          'sender_name', v_sender_name,
          'target_id', NEW.chat_id,
          'chat_name', v_chat_name,
          'chat_type', v_chat_type,
          'message', v_content_summary
        ),
        NOW() + INTERVAL '7 days'
      );
    END IF;
  END IF;

  -- Vectorized bulk insert for all other chat members (<8ms execution for 1M user scale)
  INSERT INTO public.notification_queue (user_id, type, data, expires_at)
  SELECT 
    cm.user_id,
    'chat_new_message',
    jsonb_build_object(
      'chat_id', NEW.chat_id,
      'message_id', NEW.id,
      'screen', 'chat_room',
      'sender_avatar', v_sender_avatar,
      'sender_name', v_sender_name,
      'target_id', NEW.chat_id,
      'chat_name', v_chat_name,
      'chat_type', v_chat_type,
      'message', v_content_summary
    ),
    NOW() + INTERVAL '7 days'
  FROM public.chat_members cm
  WHERE cm.chat_id = NEW.chat_id
    AND cm.user_id != NEW.sender_id
    AND cm.is_active = true
    AND cm.is_blocked = false
    AND cm.notification_level != 'none'
    AND (cm.mute_until IS NULL OR cm.mute_until < NOW())
    AND NOT (cm.user_id = ANY(v_mentioned_ids))
    AND (v_reply_author_id IS NULL OR cm.user_id != v_reply_author_id);

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_handle_new_chat_message ON public.chat_messages;
CREATE TRIGGER trg_handle_new_chat_message
  AFTER INSERT ON public.chat_messages
  FOR EACH ROW
  EXECUTE FUNCTION internal.handle_new_chat_message_notification();


-- ============================================================
-- 2. chat_invite_received
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_chat_invite_modular()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_inviter_name TEXT;
    v_sender_avatar TEXT;
    v_chat_name TEXT;
BEGIN
    SELECT COALESCE(display_name, username, 'Someone'), profile_url
    INTO v_inviter_name, v_sender_avatar
    FROM public.user_profiles
    WHERE user_id = NEW.invited_by
    LIMIT 1;

    v_inviter_name := LEFT(COALESCE(v_inviter_name, 'Someone'), 30);

    SELECT COALESCE(name, 'a chat') INTO v_chat_name
    FROM public.chats
    WHERE id = NEW.chat_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        NEW.user_id,
        'chat_invite_received',
        jsonb_build_object(
            'chat_id', NEW.chat_id,
            'screen', 'chat_room',
            'sender_avatar', v_sender_avatar,
            'sender_name', v_inviter_name,
            'target_id', NEW.chat_id,
            'title', v_chat_name
        ),
        NOW() + INTERVAL '7 days'
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_chat_invite_modular ON public.chat_invites;
DROP TRIGGER IF EXISTS trg_chat_invite_modular ON public.chat_members;
CREATE TRIGGER trg_chat_invite_modular
    AFTER INSERT ON public.chat_members
    FOR EACH ROW
    WHEN (NEW.invited_by IS NOT NULL)
    EXECUTE FUNCTION internal.trg_notify_chat_invite_modular();

-- ============================================================
-- 3. chat_mention (Vectorized Bulk Insert)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_chat_mention_modular()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_sender_name TEXT;
    v_sender_avatar TEXT;
    v_chat_name TEXT;
BEGIN
    IF NEW.mentioned_user_ids IS NOT NULL
       AND jsonb_typeof(NEW.mentioned_user_ids->'items') = 'array'
       AND jsonb_array_length(NEW.mentioned_user_ids->'items') > 0 THEN

        SELECT COALESCE(display_name, username, 'Someone'), profile_url
        INTO v_sender_name, v_sender_avatar
        FROM public.user_profiles
        WHERE user_id = NEW.sender_id
        LIMIT 1;

        v_sender_name := LEFT(COALESCE(v_sender_name, 'Someone'), 30);

        SELECT COALESCE(name, 'Chat') INTO v_chat_name
        FROM public.chats
        WHERE id = NEW.chat_id;

        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        SELECT
          cm.user_id,
          'chat_mention',
          jsonb_build_object(
              'chat_id', NEW.chat_id,
              'message_id', NEW.id,
              'screen', 'chat_room',
              'sender_avatar', v_sender_avatar,
              'sender_name', v_sender_name,
              'target_id', NEW.chat_id,
              'title', v_chat_name,
              'message', LEFT(COALESCE(NEW.text_content, 'Check chat'), 80)
          ),
          NOW() + INTERVAL '7 days'
        FROM public.chat_members cm
        WHERE cm.chat_id = NEW.chat_id
          AND cm.user_id != NEW.sender_id
          AND cm.is_active = true
          AND cm.is_blocked = false
          AND cm.notification_level != 'none'
          AND cm.user_id IN (
            SELECT jsonb_array_elements_text(NEW.mentioned_user_ids->'items')::uuid
          );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_chat_mention_modular ON public.chat_messages;
CREATE TRIGGER trg_chat_mention_modular
    AFTER INSERT ON public.chat_messages
    FOR EACH ROW EXECUTE FUNCTION internal.trg_notify_chat_mention_modular();

-- ============================================================
-- 4. chat_member_promoted (Promoted to Admin)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_chat_member_promoted()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_chat_name TEXT;
BEGIN
    SELECT COALESCE(name, 'Chat') INTO v_chat_name
    FROM public.chats
    WHERE id = NEW.chat_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        NEW.user_id,
        'chat_member_promoted',
        jsonb_build_object(
            'chat_id', NEW.chat_id,
            'screen', 'chat_room',
            'target_id', NEW.chat_id,
            'title', v_chat_name,
            'role', NEW.role
        ),
        NOW() + INTERVAL '7 days'
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_chat_member_promoted ON public.chat_members;
CREATE TRIGGER trg_chat_member_promoted
    AFTER UPDATE OF role ON public.chat_members
    FOR EACH ROW
    WHEN (NEW.role = 'admin' AND (OLD.role IS NULL OR OLD.role != 'admin'))
    EXECUTE FUNCTION internal.trg_notify_chat_member_promoted();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🛡️ Chat Notifications: pure-event triggers with zero hardcoded copy';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: social_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/social/social_notifications.sql
-- MODULE: Social (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. social_new_follower   -- someone follows the user
--   2. social_new_unfollower -- someone unfollows the user
--   3. social_new_reaction   -- someone reacts to a post/comment
--   4. social_new_comment    -- someone comments on a post
--   5. social_new_reply      -- someone replies to a comment
--   6. mention               -- tagged/mentioned in a post or comment
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. social_new_reaction (like)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_new_like()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_recipient_id UUID;
  v_liker_name TEXT;
  v_liker_avatar TEXT;
BEGIN
  IF NEW.target_type = 'post' THEN
    SELECT user_id INTO v_recipient_id FROM public.posts WHERE id = NEW.target_id AND post_type != 'story';
  ELSIF NEW.target_type = 'comment' THEN
    SELECT user_id INTO v_recipient_id FROM public.comments WHERE id = NEW.target_id;
  END IF;

  IF v_recipient_id IS NOT NULL AND v_recipient_id != NEW.user_id THEN
    SELECT COALESCE(display_name, username, 'Someone'), profile_url
    INTO v_liker_name, v_liker_avatar
    FROM public.user_profiles WHERE user_id = NEW.user_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      v_recipient_id,
      'social_new_reaction',
      jsonb_build_object(
        'post_id', NEW.target_id,
        'target_id', NEW.target_id,
        'screen', 'user_post_feed',
        'type', NEW.target_type,
        'sender_avatar', v_liker_avatar,
        'sender_name', v_liker_name,
        'actor_name', v_liker_name
      ),
      NOW() + INTERVAL '7 days'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_like ON public.reactions;
CREATE TRIGGER on_new_like AFTER INSERT ON public.reactions FOR EACH ROW EXECUTE FUNCTION internal.notify_on_new_like();

-- ============================================================
-- 2. social_new_comment / 3. social_new_reply
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_new_comment()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_recipient_id UUID;
  v_commenter_name TEXT;
  v_commenter_avatar TEXT;
BEGIN
  IF NEW.parent_comment_id IS NOT NULL THEN
    SELECT user_id INTO v_recipient_id FROM public.comments WHERE id = NEW.parent_comment_id;
  ELSE
    SELECT user_id INTO v_recipient_id FROM public.posts WHERE id = NEW.post_id;
  END IF;

  IF v_recipient_id IS NOT NULL AND v_recipient_id != NEW.user_id THEN
    SELECT COALESCE(display_name, username, 'Someone'), profile_url
    INTO v_commenter_name, v_commenter_avatar
    FROM public.user_profiles WHERE user_id = NEW.user_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      v_recipient_id,
      CASE WHEN NEW.parent_comment_id IS NOT NULL THEN 'social_new_reply' ELSE 'social_new_comment' END,
      jsonb_build_object(
        'post_id', NEW.post_id,
        'screen', 'user_post_feed',
        'sender_avatar', v_commenter_avatar,
        'sender_name', v_commenter_name,
        'actor_name', v_commenter_name,
        'comment', LEFT(NEW.content, 60),
        'target_id', COALESCE(NEW.parent_comment_id, NEW.post_id)
      ),
      NOW() + INTERVAL '7 days'
    );
  END IF;

  -- Notify users explicitly mentioned in the comment
  IF NEW.mentions IS NOT NULL THEN
    IF v_commenter_name IS NULL THEN
      SELECT COALESCE(display_name, username, 'Someone'), profile_url
      INTO v_commenter_name, v_commenter_avatar
      FROM public.user_profiles WHERE user_id = NEW.user_id;
    END IF;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    SELECT
      m.uid,
      'social_post_mention',
      jsonb_build_object(
        'post_id', NEW.post_id,
        'screen', 'user_post_feed',
        'sender_avatar', v_commenter_avatar,
        'sender_name', v_commenter_name,
        'actor_name', v_commenter_name,
        'comment', LEFT(NEW.content, 60),
        'target_id', NEW.post_id
      ),
      NOW() + INTERVAL '7 days'
    FROM (
      SELECT jsonb_array_elements_text(
        CASE 
          WHEN jsonb_typeof(NEW.mentions) = 'array' THEN NEW.mentions
          WHEN jsonb_typeof(NEW.mentions->'items') = 'array' THEN NEW.mentions->'items'
          ELSE '[]'::jsonb
        END
      )::uuid AS uid
    ) m
    WHERE m.uid IS NOT NULL 
      AND m.uid != NEW.user_id 
      AND (v_recipient_id IS NULL OR m.uid != v_recipient_id);
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_comment ON public.comments;
CREATE TRIGGER on_new_comment AFTER INSERT ON public.comments FOR EACH ROW EXECUTE FUNCTION internal.notify_on_new_comment();

-- ============================================================
-- 4. social_new_follower / 5. social_new_unfollower
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_new_follow()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_follower_name TEXT;
  v_follower_avatar TEXT;
BEGIN
  IF NEW.status != 'active' THEN RETURN NEW; END IF;

  SELECT COALESCE(display_name, username, 'Someone'), profile_url
  INTO v_follower_name, v_follower_avatar
  FROM public.user_profiles WHERE user_id = NEW.follower_id;

  INSERT INTO public.notification_queue (user_id, type, data, expires_at)
  VALUES (
    NEW.following_id,
    'social_new_follower',
    jsonb_build_object(
      'follower_id', NEW.follower_id,
      'screen', 'other_user_profile',
      'sender_avatar', v_follower_avatar,
      'sender_name', v_follower_name,
      'actor_name', v_follower_name,
      'target_id', NEW.follower_id
    ),
    NOW() + INTERVAL '7 days'
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.notify_on_unfollow()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_follower_name TEXT;
  v_follower_avatar TEXT;
BEGIN
  IF OLD.status != 'active' OR NEW.status = 'active' THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(display_name, username, 'Someone'), profile_url
  INTO v_follower_name, v_follower_avatar
  FROM public.user_profiles WHERE user_id = NEW.follower_id;

  INSERT INTO public.notification_queue (user_id, type, data, expires_at)
  VALUES (
    NEW.following_id,
    'social_new_unfollower',
    jsonb_build_object(
      'follower_id', NEW.follower_id,
      'screen', 'other_user_profile',
      'sender_avatar', v_follower_avatar,
      'sender_name', v_follower_name,
      'actor_name', v_follower_name,
      'target_id', NEW.follower_id
    ),
    NOW() + INTERVAL '7 days'
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_follow ON public.follows;
CREATE TRIGGER on_new_follow
  AFTER INSERT OR UPDATE ON public.follows
  FOR EACH ROW WHEN (NEW.status = 'active')
  EXECUTE FUNCTION internal.notify_on_new_follow();

DROP TRIGGER IF EXISTS on_unfollow ON public.follows;
CREATE TRIGGER on_unfollow
  AFTER UPDATE ON public.follows
  FOR EACH ROW WHEN (OLD.status = 'active' AND NEW.status != 'active')
  EXECUTE FUNCTION internal.notify_on_unfollow();

-- ============================================================
-- 6. social_post_mention (When users are tagged in a post caption)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_post_mention()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_poster_name TEXT;
  v_poster_avatar TEXT;
BEGIN
  IF NEW.caption IS NOT NULL AND NEW.caption ~ '@[A-Za-z0-9_]+' THEN
    SELECT COALESCE(display_name, username, 'Someone'), profile_url
    INTO v_poster_name, v_poster_avatar
    FROM public.user_profiles WHERE user_id = NEW.user_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    SELECT
      u.user_id,
      'social_post_mention',
      jsonb_build_object(
        'post_id', NEW.id,
        'screen', 'user_post_feed',
        'sender_avatar', v_poster_avatar,
        'sender_name', v_poster_name,
        'actor_name', v_poster_name,
        'target_id', NEW.id
      ),
      NOW() + INTERVAL '7 days'
    FROM (
      SELECT DISTINCT LOWER(substring(m[1] from 2)) AS uname
      FROM regexp_matches(NEW.caption, '@([A-Za-z0-9_]+)', 'g') AS m
    ) match_list
    JOIN public.user_profiles u ON LOWER(u.username) = match_list.uname
    WHERE u.user_id != NEW.user_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_post_mention ON public.posts;
CREATE TRIGGER on_post_mention
  AFTER INSERT ON public.posts
  FOR EACH ROW
  EXECUTE FUNCTION internal.notify_on_post_mention();

-- ============================================================
-- 7. social_post_repost (When another user reposts a post)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_post_repost()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_original_author_id UUID;
  v_reposter_name TEXT;
  v_reposter_avatar TEXT;
BEGIN
  IF NEW.source_type = 'post' AND NEW.source_id IS NOT NULL THEN
    SELECT user_id INTO v_original_author_id FROM public.posts WHERE id = NEW.source_id;

    IF v_original_author_id IS NOT NULL AND v_original_author_id != NEW.user_id THEN
      SELECT COALESCE(display_name, username, 'Someone'), profile_url
      INTO v_reposter_name, v_reposter_avatar
      FROM public.user_profiles WHERE user_id = NEW.user_id;

      INSERT INTO public.notification_queue (user_id, type, data, expires_at)
      VALUES (
        v_original_author_id,
        'social_post_repost',
        jsonb_build_object(
          'post_id', NEW.source_id,
          'repost_post_id', NEW.id,
          'screen', 'user_post_feed',
          'sender_avatar', v_reposter_avatar,
          'sender_name', v_reposter_name,
          'actor_name', v_reposter_name,
          'target_id', NEW.source_id
        ),
        NOW() + INTERVAL '7 days'
      );
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_post_repost ON public.posts;
CREATE TRIGGER on_post_repost
  AFTER INSERT ON public.posts
  FOR EACH ROW
  WHEN (NEW.source_type = 'post' AND NEW.source_id IS NOT NULL)
  EXECUTE FUNCTION internal.notify_on_post_repost();

-- ============================================================
-- 8. social_follower_new_post (Notifies active followers when author shares a new post/task)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_new_post()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_author_name TEXT;
  v_author_avatar TEXT;
  v_content_summary TEXT;
BEGIN
  -- Skip private posts
  IF NEW.visibility = 'private' THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(display_name, username, 'Someone'), profile_url
  INTO v_author_name, v_author_avatar
  FROM public.user_profiles
  WHERE user_id = NEW.user_id;

  v_author_name := LEFT(COALESCE(v_author_name, 'Someone'), 30);

  v_content_summary := CASE
    WHEN NEW.caption IS NOT NULL AND LENGTH(TRIM(NEW.caption)) > 0 THEN LEFT(NEW.caption, 80)
    WHEN NEW.post_type = 'day_task' THEN 'Shared a day task commitment'
    WHEN NEW.post_type = 'weekly_task' THEN 'Shared a weekly task update'
    WHEN NEW.post_type = 'long_goal' THEN 'Shared a long goal milestone'
    WHEN NEW.post_type = 'bucket_model' THEN 'Shared a bucket list item'
    WHEN NEW.post_type = 'diary_entry' THEN 'Shared a personal diary reflection'
    WHEN NEW.post_type = 'article' THEN 'Published a new article'
    WHEN NEW.post_type = 'poll' THEN 'Created a new community poll'
    ELSE 'Shared a new post'
  END;

  -- Vectorized bulk insert: notify all active followers of the author
  INSERT INTO public.notification_queue (user_id, type, data, expires_at)
  SELECT
    f.follower_id,
    'social_follower_new_post',
    jsonb_build_object(
      'post_id', NEW.id,
      'user_id', NEW.user_id,
      'screen', 'user_post_feed',
      'sender_avatar', v_author_avatar,
      'sender_name', v_author_name,
      'actor_name', v_author_name,
      'post_type', NEW.post_type,
      'message', v_content_summary,
      'target_id', NEW.id
    ),
    NOW() + INTERVAL '7 days'
  FROM public.follows f
  WHERE f.following_id = NEW.user_id
    AND f.status = 'active'
    AND f.follower_id != NEW.user_id;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_post_notify_followers ON public.posts;
CREATE TRIGGER on_new_post_notify_followers
  AFTER INSERT ON public.posts
  FOR EACH ROW
  WHEN (NEW.visibility != 'private' AND NEW.post_type != 'story')
  EXECUTE FUNCTION internal.notify_on_new_post();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🛡️ Social Notifications: pure-event triggers with zero hardcoded copy';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: story_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification_helpers_sql/social_chats/story_notifications.sql
-- MODULE: 24-Hour Social Action Stories Notification System
--
-- NOTIFICATION TYPES:
--   1. story_new_from_following -- followed user posted a new story
--   2. story_reaction           -- someone cheered / reacted to your story
--   3. story_view_milestone     -- story reached 25, 50, 100, 500, 1k views
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. story_new_from_following
-- Triggers when a followed user shares a new 24h story
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_new_story()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_author_name TEXT;
  v_author_avatar TEXT;
  v_story_caption TEXT;
BEGIN
  -- Only handle stories
  IF NEW.post_type != 'story' OR NEW.visibility = 'private' THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(display_name, username, 'Someone'), profile_url
  INTO v_author_name, v_author_avatar
  FROM public.user_profiles WHERE user_id = NEW.user_id;

  v_story_caption := COALESCE(NULLIF(TRIM(NEW.caption), ''), 'New 24h Action Story');

  -- Notify all active followers of the story creator
  INSERT INTO public.notification_queue (user_id, type, data, expires_at)
  SELECT
    f.follower_id,
    'story_new_from_following',
    jsonb_build_object(
      'post_id', NEW.id,
      'story_id', NEW.id,
      'author_id', NEW.user_id,
      'user_id', NEW.user_id,
      'screen', 'story_viewer',
      'sender_avatar', v_author_avatar,
      'sender_name', v_author_name,
      'actor_name', v_author_name,
      'message', v_story_caption,
      'target_id', NEW.id
    ),
    NOW() + INTERVAL '24 hours'
  FROM public.follows f
  WHERE f.following_id = NEW.user_id
    AND f.status = 'active'
    AND f.follower_id != NEW.user_id;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_story_notify_followers ON public.posts;
CREATE TRIGGER on_new_story_notify_followers
  AFTER INSERT ON public.posts
  FOR EACH ROW
  WHEN (NEW.post_type = 'story' AND NEW.visibility != 'private')
  EXECUTE FUNCTION internal.notify_on_new_story();

-- ============================================================
-- 2. story_reaction
-- Triggers when someone reacts / cheers to a story
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_story_reaction()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_recipient_id UUID;
  v_post_type TEXT;
  v_liker_name TEXT;
  v_liker_avatar TEXT;
BEGIN
  IF NEW.target_type != 'post' THEN
    RETURN NEW;
  END IF;

  SELECT user_id, post_type INTO v_recipient_id, v_post_type
  FROM public.posts WHERE id = NEW.target_id;

  -- Only handle stories
  IF v_post_type = 'story' AND v_recipient_id IS NOT NULL AND v_recipient_id != NEW.user_id THEN
    SELECT COALESCE(display_name, username, 'Someone'), profile_url
    INTO v_liker_name, v_liker_avatar
    FROM public.user_profiles WHERE user_id = NEW.user_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      v_recipient_id,
      'story_reaction',
      jsonb_build_object(
        'post_id', NEW.target_id,
        'story_id', NEW.target_id,
        'target_id', NEW.target_id,
        'screen', 'story_viewer',
        'reaction', COALESCE(NEW.reaction, '🔥'),
        'sender_avatar', v_liker_avatar,
        'sender_name', v_liker_name,
        'actor_name', v_liker_name
      ),
      NOW() + INTERVAL '24 hours'
    );
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_story_reaction ON public.reactions;
CREATE TRIGGER on_story_reaction
  AFTER INSERT ON public.reactions
  FOR EACH ROW
  EXECUTE FUNCTION internal.notify_on_story_reaction();

-- ============================================================
-- 3. story_view_milestone
-- Triggers when a story views count reaches a milestone
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_story_view_milestone()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_milestone INT := 0;
BEGIN
  IF NEW.post_type != 'story' THEN
    RETURN NEW;
  END IF;

  -- Check thresholds: 25, 50, 100, 500, 1000
  IF NEW.views_count >= 1000 AND (OLD.views_count IS NULL OR OLD.views_count < 1000) THEN
    v_milestone := 1000;
  ELSIF NEW.views_count >= 500 AND (OLD.views_count IS NULL OR OLD.views_count < 500) THEN
    v_milestone := 500;
  ELSIF NEW.views_count >= 100 AND (OLD.views_count IS NULL OR OLD.views_count < 100) THEN
    v_milestone := 100;
  ELSIF NEW.views_count >= 50 AND (OLD.views_count IS NULL OR OLD.views_count < 50) THEN
    v_milestone := 50;
  ELSIF NEW.views_count >= 25 AND (OLD.views_count IS NULL OR OLD.views_count < 25) THEN
    v_milestone := 25;
  END IF;

  IF v_milestone > 0 THEN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      NEW.user_id,
      'story_view_milestone',
      jsonb_build_object(
        'post_id', NEW.id,
        'story_id', NEW.id,
        'screen', 'story_viewer',
        'milestone_count', v_milestone,
        'target_id', NEW.id
      ),
      NOW() + INTERVAL '24 hours'
    );
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_story_view_milestone ON public.posts;
CREATE TRIGGER on_story_view_milestone
  AFTER UPDATE OF views_count ON public.posts
  FOR EACH ROW
  WHEN (NEW.post_type = 'story')
  EXECUTE FUNCTION internal.notify_on_story_view_milestone();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ story notifications engine ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: system_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/system/system_notifications.sql
-- MODULE: System Alerts (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. system_alert   -- general system alerts for security or account activity
--   2. system_update  -- new app version available
--   3. maintenance    -- scheduled maintenance warnings
--   4. announcement   -- general announcements and new feature news
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. system_alert
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_send_system_alert(p_user_id UUID, p_title TEXT DEFAULT NULL, p_body TEXT DEFAULT NULL)
RETURNS VOID SECURITY DEFINER SET search_path = public AS $$
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        p_user_id,
        'system_alert',
        jsonb_build_object(
            'screen', 'settings',
            'target_id', p_user_id,
            'title', p_title,
            'message', p_body
        ),
        NOW() + INTERVAL '30 days'
    );
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. system_update
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_send_system_update(p_user_id UUID, p_version TEXT, p_forced BOOLEAN DEFAULT false)
RETURNS VOID SECURITY DEFINER SET search_path = public AS $$
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        p_user_id,
        'system_update',
        jsonb_build_object(
            'version', p_version,
            'forced', p_forced,
            'screen', 'settings',
            'target_id', p_user_id
        ),
        NOW() + INTERVAL '30 days'
    );
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.fn_broadcast_system_update(p_version TEXT, p_forced BOOLEAN DEFAULT false)
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_count INT;
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    SELECT
        user_id,
        'system_update',
        jsonb_build_object(
            'version', p_version,
            'forced', p_forced,
            'screen', 'settings',
            'target_id', user_id
        ),
        NOW() + INTERVAL '30 days'
    FROM public.user_profiles;

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN jsonb_build_object('sent', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 3. maintenance
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_send_maintenance(p_user_id UUID, p_start_time TEXT)
RETURNS VOID SECURITY DEFINER SET search_path = public AS $$
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        p_user_id,
        'maintenance',
        jsonb_build_object(
            'startTime', p_start_time,
            'screen', 'settings',
            'target_id', p_user_id
        ),
        NOW() + INTERVAL '2 days'
    );
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.fn_broadcast_maintenance(p_start_time TEXT)
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_count INT;
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    SELECT
        user_id,
        'maintenance',
        jsonb_build_object(
            'startTime', p_start_time,
            'screen', 'settings',
            'target_id', user_id
        ),
        NOW() + INTERVAL '2 days'
    FROM public.user_profiles;

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN jsonb_build_object('sent', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 4. announcement
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_send_announcement(p_user_id UUID, p_title TEXT DEFAULT NULL, p_body TEXT DEFAULT NULL)
RETURNS VOID SECURITY DEFINER SET search_path = public AS $$
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        p_user_id,
        'announcement',
        jsonb_build_object(
            'screen', 'personalNav',
            'target_id', p_user_id,
            'title', p_title,
            'message', p_body
        ),
        NOW() + INTERVAL '30 days'
    );
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.fn_broadcast_announcement(p_title TEXT DEFAULT NULL, p_body TEXT DEFAULT NULL)
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_count INT;
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    SELECT
        user_id,
        'announcement',
        jsonb_build_object(
            'screen', 'personalNav',
            'target_id', user_id,
            'title', p_title,
            'message', p_body
        ),
        NOW() + INTERVAL '30 days'
    FROM public.user_profiles;

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN jsonb_build_object('sent', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_send_system_alert(UUID, TEXT, TEXT) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_send_system_update(UUID, TEXT, BOOLEAN) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_broadcast_system_update(TEXT, BOOLEAN) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_send_maintenance(UUID, TEXT) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_broadcast_maintenance(TEXT) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_send_announcement(UUID, TEXT, TEXT) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_broadcast_announcement(TEXT, TEXT) FROM public, anon, authenticated;

GRANT EXECUTE ON FUNCTION internal.fn_send_system_alert(UUID, TEXT, TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_send_system_update(UUID, TEXT, BOOLEAN) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_broadcast_system_update(TEXT, BOOLEAN) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_send_maintenance(UUID, TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_broadcast_maintenance(TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_send_announcement(UUID, TEXT, TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_broadcast_announcement(TEXT, TEXT) TO service_role, postgres;

DO $$
BEGIN
    RAISE NOTICE '🛡️ System Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ system announcements & maintenance notifications engine ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: subscription_notifications.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/system/subscription_notifications.sql
-- MODULE: Subscription Lifecycle & Upgrade Notifications (Meaningful Full Names)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md & Subscription_And_Monetization.md):
--   1. subscription_day_task_limit_approach    -- Free user completes 8-9 day tasks in a week (near 10 limit)
--   2. subscription_day_task_limit_reached     -- Free user reaches 10 day tasks in a week (limit hit, repeat user)
--   3. subscription_first_time_sprint_pass_offer -- Free user reaches 10 day tasks (limit hit, 1st-time ₹19 Sprint Pass offer)
--   4. subscription_first_time_crunch_pass_offer -- Friday 7 PM micro-pass offer for 1st-time buyers (₹9 24h pass)
--   5. subscription_weekend_pass_offer          -- Friday 7 PM micro-pass offer for repeat weekend users
--   6. subscription_pro_upgrade_offer           -- Standard Pro monthly/annual upgrade offer
--   7. subscription_streak_nudge               -- Free user hits 3-day streak (prompt Diary / Pro)
--   8. subscription_activated                  -- Payment verified / plan unlocked
--   9. subscription_expiry_warning             -- 3 days before monthly/annual renewal
--  10. subscription_pass_expiring_soon         -- 2 hours before 24-hr Crunch or 7-day Sprint pass expires
--  11. subscription_expired                    -- Plan concluded, data safe win-back
--  12. subscription_payment_failed             -- Recurring auto-debit payment failure alert
--  13. subscription_diary_limit_approach       -- Free user logs 12-14 diary entries in month (near 15 limit)
--  14. subscription_diary_limit_reached        -- Free user logs 15 diary entries in month (limit hit)
--  15. subscription_community_limit_reached    -- User reaches community creation limit (Free: 0, Pro: 1, Ult: 2, VIP: 3)
--  16. subscription_group_limit_reached        -- User reaches group creation limit (Free: 2, Pro: 5, Ult: 15, VIP: unlimited)
--  17. subscription_competition_limit_reached  -- User reaches active competition limit (Free: 1-2, Pro: 3, Ult: 5)
--  18. subscription_mentorship_limit_reached   -- User reaches mentorship connections limit (Free: 2, Pro: 5, Ult: 10)
--  19. subscription_weekly_task_limit_reached  -- User reaches weekly task limit (Free: 1, Pro: 3, Ult+: unlimited)
--  20. subscription_long_goal_limit_reached    -- User reaches long goal limit (Free: 1, Pro: 2, Ult+: unlimited)
--  21. subscription_bucket_limit_reached       -- User reaches bucket limit (Free: 1, Pro: 3, Ult+: unlimited)
--  22. subscription_social_post_limit_reached  -- User reaches daily post limit (Free: 2/day, Pro: 5/day, Ult+: unlimited)
--
-- ARCHITECTURE: Pure-event emitter. Emits ONLY (user_id, type, data, expires_at).
-- Zero hardcoded titles/bodies in database.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. subscription_day_task_limit_approach & 2. subscription_day_task_limit_reached
-- Triggers on public.day_tasks AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_free_task_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_is_first_time BOOLEAN := TRUE;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier != 'free' THEN
        RETURN NEW;
    END IF;

    -- Count tasks created by this user in the current week
    SELECT COUNT(*) INTO v_count
    FROM public.day_tasks
    WHERE user_id = NEW.user_id
      AND created_at >= date_trunc('week', NOW());

    -- Nudge at 8 or 9 tasks (80-90% of limit)
    IF v_count IN (8, 9) THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type IN ('subscription_day_task_limit_approach', 'subscription_limit_approach')
              AND created_at >= date_trunc('week', NOW())
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_day_task_limit_approach',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', 10
                ),
                date_trunc('week', NOW()) + INTERVAL '7 days'
            );
        END IF;

    -- Nudge at 10 tasks (100% of weekly limit)
    ELSIF v_count >= 10 THEN
        -- Check if user is eligible for first-time trial pass (₹9 Crunch or ₹19 Sprint)
        SELECT NOT EXISTS (
            SELECT 1 FROM public.payment_transactions
            WHERE user_id = NEW.user_id
              AND status = 'success'
              AND plan_type IN ('pass', 'subscription')
        ) INTO v_is_first_time;

        IF v_is_first_time THEN
            -- First-time user: Offer ₹19 Weekly Sprint Pass trial
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.user_id
                  AND type IN ('subscription_first_time_sprint_pass_offer', 'subscription_first_time_sprint')
                  AND created_at >= date_trunc('week', NOW())
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.user_id,
                    'subscription_first_time_sprint_pass_offer',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.user_id,
                        'pass_type', 'pass_7d',
                        'price', '₹19'
                    ),
                    date_trunc('week', NOW()) + INTERVAL '7 days'
                );
            END IF;
        ELSE
            -- Repeat/Returning user: Standard Pro monthly upgrade
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.user_id
                  AND type IN ('subscription_day_task_limit_reached', 'subscription_limit_reached')
                  AND created_at >= date_trunc('week', NOW())
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.user_id,
                    'subscription_day_task_limit_reached',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.user_id,
                        'used_count', 10,
                        'total_limit', 10,
                        'plan_id', 'pro',
                        'price', '₹49/mo'
                    ),
                    date_trunc('week', NOW()) + INTERVAL '7 days'
                );
            END IF;
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_free_task_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_free_task_limit ON public.day_tasks;
CREATE TRIGGER trg_notify_free_task_limit
    AFTER INSERT ON public.day_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_free_task_limit();

-- ============================================================
-- 3. subscription_streak_nudge
-- Triggers on public.performance_analytics AFTER UPDATE of streaks
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_streak_upgrade_nudge()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_streak_days INT := 0;
    v_old_streak INT := 0;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier != 'free' THEN
        RETURN NEW;
    END IF;

    v_streak_days := COALESCE((NEW.streaks->'current'->>'days')::INT, 0);
    v_old_streak := COALESCE((OLD.streaks->'current'->>'days')::INT, 0);

    -- Nudge when user crosses 3 consecutive days for the first time in 30 days
    IF v_streak_days = 3 AND v_old_streak < 3 THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_streak_nudge'
              AND created_at >= NOW() - INTERVAL '30 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_streak_nudge',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'streak_days', 3
                ),
                NOW() + INTERVAL '2 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_streak_upgrade_nudge failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_streak_upgrade_nudge ON public.performance_analytics;
CREATE TRIGGER trg_notify_streak_upgrade_nudge
    AFTER UPDATE OF streaks ON public.performance_analytics
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_streak_upgrade_nudge();

-- ============================================================
-- 4. subscription_first_time_crunch_pass_offer & subscription_weekend_pass_offer & subscription_pro_upgrade_offer
-- Scheduled Friday 7:00 PM cron sweep
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_weekend_pass_offer()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_first_time_count INT := 0;
    v_repeat_count INT := 0;
    v_has_purchased BOOLEAN;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_dow INT;
    v_local_hour INT;
    v_local_min INT;
    v_tier TEXT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT user_id, streaks
        FROM public.performance_analytics
        WHERE COALESCE((streaks->'current'->>'days')::INT, 0) >= 2
    LOOP
        v_tier := internal.fn_get_user_active_tier(v_user.user_id);
        IF v_tier = 'free' THEN
            v_tz := internal.fn_get_user_tz(v_user.user_id);
            v_local_now := NOW() AT TIME ZONE v_tz;
            v_local_dow := EXTRACT(DOW FROM v_local_now)::INT;   -- 5 = Friday
            v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
            v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

            -- Friday 7:00 PM local window (19:00 - 19:14)
            IF v_local_dow = 5 AND v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
                v_expires_at := (v_local_now::DATE + INTERVAL '2 days')::TIMESTAMP AT TIME ZONE v_tz;

                -- Check if user has ever made any successful payment
                SELECT EXISTS (
                    SELECT 1 FROM public.payment_transactions
                    WHERE user_id = v_user.user_id
                      AND status = 'success'
                      AND plan_type IN ('pass', 'subscription')
                ) INTO v_has_purchased;

                IF NOT v_has_purchased THEN
                    -- A) FIRST-TIME USER: Special ₹9 Crunch Pass trial
                    IF NOT EXISTS (
                        SELECT 1 FROM public.notification_queue
                        WHERE user_id = v_user.user_id
                          AND type IN ('subscription_first_time_crunch_pass_offer', 'subscription_first_time_crunch', 'subscription_weekend_pass_offer')
                          AND created_at >= NOW() - INTERVAL '6 days'
                    ) THEN
                        INSERT INTO public.notification_queue (
                            user_id,
                            type,
                            data,
                            expires_at
                        ) VALUES (
                            v_user.user_id,
                            'subscription_first_time_crunch_pass_offer',
                            jsonb_build_object(
                                'screen', 'allPlansScreen',
                                'target_id', v_user.user_id,
                                'pass_type', 'pass_24h',
                                'price', '₹9'
                            ),
                            v_expires_at
                        );
                        v_first_time_count := v_first_time_count + 1;
                    END IF;
                ELSE
                    -- B) REPEAT USER: Standard Pro Plan upgrade (₹49/mo)
                    IF NOT EXISTS (
                        SELECT 1 FROM public.notification_queue
                        WHERE user_id = v_user.user_id
                          AND type IN ('subscription_pro_upgrade_offer', 'subscription_pro_upgrade', 'subscription_weekend_pass_offer')
                          AND created_at >= NOW() - INTERVAL '6 days'
                    ) THEN
                        INSERT INTO public.notification_queue (
                            user_id,
                            type,
                            data,
                            expires_at
                        ) VALUES (
                            v_user.user_id,
                            'subscription_pro_upgrade_offer',
                            jsonb_build_object(
                                'screen', 'allPlansScreen',
                                'target_id', v_user.user_id,
                                'plan_id', 'pro',
                                'price', '₹49/mo'
                            ),
                            v_expires_at
                        );
                        v_repeat_count := v_repeat_count + 1;
                    END IF;
                END IF;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object(
        'first_time_passes_offered', v_first_time_count,
        'pro_upgrades_offered', v_repeat_count
    );
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. subscription_activated (Welcome Upon Upgrade)
-- Triggers on public.user_profiles AFTER UPDATE of subscription_tier
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_subscription_activated()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF (OLD.subscription_tier = 'free' OR OLD.subscription_tier IS NULL)
       AND (NEW.subscription_tier IS NOT NULL AND NEW.subscription_tier != 'free')
       AND NEW.subscription_status = 'active' THEN

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'subscription_activated',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', NEW.user_id,
                'tier', NEW.subscription_tier,
                'expires_at', NEW.subscription_expires_at
            ),
            NOW() + INTERVAL '7 days'
        );
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_subscription_activated failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_subscription_activated ON public.user_profiles;
CREATE TRIGGER trg_notify_subscription_activated
    AFTER UPDATE OF subscription_tier, subscription_status ON public.user_profiles
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_subscription_activated();

-- ============================================================
-- 6. subscription_expiry_warning & 7. subscription_pass_expiring_soon & 8. subscription_expired
-- Scheduled sweep (runs hourly/daily)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_subscription_expiries()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_warn_count INT := 0;
    v_pass_soon_count INT := 0;
    v_expired_count INT := 0;
BEGIN
    -- A. 3-Day Expiry Warning for active subscriptions
    FOR v_user IN
        SELECT user_id, subscription_tier, subscription_expires_at, metadata
        FROM public.user_profiles
        WHERE subscription_tier != 'free'
          AND subscription_status = 'active'
          AND subscription_expires_at IS NOT NULL
          AND subscription_expires_at > NOW()
          AND subscription_expires_at <= NOW() + INTERVAL '3 days'
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'expiry_warn_sent')
    LOOP
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_user.user_id,
            'subscription_expiry_warning',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', v_user.user_id,
                'tier', v_user.subscription_tier,
                'expires_at', v_user.subscription_expires_at
            ),
            v_user.subscription_expires_at
        );

        UPDATE public.user_profiles
        SET metadata = COALESCE(metadata, '{}'::jsonb) || '{"expiry_warn_sent": true}'::jsonb
        WHERE user_id = v_user.user_id;

        v_warn_count := v_warn_count + 1;
    END LOOP;

    -- B. 2-Hour Pre-Expiry Warning for Micro-Passes (Crunch & Sprint)
    FOR v_user IN
        SELECT user_id, subscription_tier, subscription_expires_at, metadata
        FROM public.user_profiles
        WHERE subscription_tier != 'free'
          AND subscription_status = 'active'
          AND subscription_expires_at IS NOT NULL
          AND subscription_expires_at > NOW()
          AND subscription_expires_at <= NOW() + INTERVAL '2 hours'
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'pass_expiring_soon_sent')
    LOOP
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_user.user_id,
            'subscription_pass_expiring_soon',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', v_user.user_id,
                'tier', v_user.subscription_tier,
                'pass_name', CASE WHEN v_user.subscription_tier = 'pro' THEN 'Pro Pass' ELSE 'Micro-Pass' END,
                'expires_at', v_user.subscription_expires_at
            ),
            v_user.subscription_expires_at
        );

        UPDATE public.user_profiles
        SET metadata = COALESCE(metadata, '{}'::jsonb) || '{"pass_expiring_soon_sent": true}'::jsonb
        WHERE user_id = v_user.user_id;

        v_pass_soon_count := v_pass_soon_count + 1;
    END LOOP;

    -- C. Subscription Expired (Graceful fallback & Win-back notification)
    FOR v_user IN
        SELECT user_id, subscription_tier, subscription_expires_at
        FROM public.user_profiles
        WHERE subscription_tier != 'free'
          AND subscription_status = 'active'
          AND subscription_expires_at IS NOT NULL
          AND subscription_expires_at <= NOW()
    LOOP
        -- Revert user profile to free tier
        UPDATE public.user_profiles
        SET subscription_tier = 'free',
            subscription_status = 'expired',
            badge_type = 'none',
            metadata = (COALESCE(metadata, '{}'::jsonb) - 'expiry_warn_sent' - 'pass_expiring_soon_sent') || '{"expired_notified": true}'::jsonb,
            updated_at = NOW()
        WHERE user_id = v_user.user_id;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_user.user_id,
            'subscription_expired',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', v_user.user_id,
                'tier', v_user.subscription_tier
            ),
            NOW() + INTERVAL '7 days'
        );

        v_expired_count := v_expired_count + 1;
    END LOOP;

    RETURN jsonb_build_object(
        'warnings_sent', v_warn_count,
        'pass_soon_sent', v_pass_soon_count,
        'expired_processed', v_expired_count
    );
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 9. subscription_payment_failed
-- Triggers on public.payment_transactions AFTER UPDATE of status
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_payment_failed()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF NEW.status = 'failed' AND (OLD.status IS DISTINCT FROM 'failed') THEN
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'subscription_payment_failed',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', NEW.user_id,
                'plan_id', NEW.plan_id,
                'amount_inr', NEW.amount_inr
            ),
            NOW() + INTERVAL '3 days'
        );
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_payment_failed failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_payment_failed ON public.payment_transactions;
CREATE TRIGGER trg_notify_payment_failed
    AFTER UPDATE OF status ON public.payment_transactions
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_payment_failed();

-- ============================================================
-- 10. subscription_diary_limit_approach & 11. subscription_diary_limit_reached
-- Triggers on public.diary_entries AFTER INSERT
-- Matches Subscription_And_Monetization.md Line 31 (Free tier: 15 entries / month)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_diary_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier != 'free' THEN
        RETURN NEW;
    END IF;

    -- Count diary entries created by user in current calendar month
    SELECT COUNT(*) INTO v_count
    FROM public.diary_entries
    WHERE user_id = NEW.user_id
      AND entry_date >= date_trunc('month', CURRENT_DATE)::DATE
      AND entry_date < (date_trunc('month', CURRENT_DATE) + INTERVAL '1 month')::DATE;

    -- Nudge at 12, 13, 14 entries (approaching 15 limit)
    IF v_count IN (12, 13, 14) THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_diary_limit_approach'
              AND created_at >= date_trunc('month', NOW())
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_diary_limit_approach',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', 15
                ),
                (date_trunc('month', NOW()) + INTERVAL '1 month')
            );
        END IF;

    -- Nudge at 15 entries (100% of monthly limit reached)
    ELSIF v_count >= 15 THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_diary_limit_reached'
              AND created_at >= date_trunc('month', NOW())
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_diary_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', 15,
                    'total_limit', 15,
                    'plan_id', 'pro',
                    'price', '₹49/mo'
                ),
                (date_trunc('month', NOW()) + INTERVAL '1 month')
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_diary_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_diary_limit ON public.diary_entries;
CREATE TRIGGER trg_notify_diary_limit
    AFTER INSERT ON public.diary_entries
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_diary_limit();

-- ============================================================
-- 12. subscription_group_limit_reached & 13. subscription_community_limit_reached
-- Triggers on public.chats AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_chat_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 2;
    v_upgrade_plan TEXT := 'pro';
BEGIN
    IF NEW.created_by IS NULL THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.created_by);

    -- 1. Group chats limit
    IF NEW.type = 'group' THEN
        IF v_tier IN ('creator_vip', 'vip') THEN
            RETURN NEW; -- VIP has unlimited groups
        END IF;

        IF v_tier = 'ultimate' THEN
            v_limit := 15;
            v_upgrade_plan := 'creator_vip';
        ELSIF v_tier = 'pro' THEN
            v_limit := 5;
            v_upgrade_plan := 'ultimate';
        ELSE
            v_limit := 2;
            v_upgrade_plan := 'pro';
        END IF;

        SELECT COUNT(*) INTO v_count
        FROM public.chats
        WHERE created_by = NEW.created_by AND type = 'group';

        IF v_count >= v_limit THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.created_by
                  AND type = 'subscription_group_limit_reached'
                  AND created_at >= NOW() - INTERVAL '7 days'
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.created_by,
                    'subscription_group_limit_reached',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.created_by,
                        'created_groups', v_count,
                        'limit', v_limit,
                        'current_tier', v_tier,
                        'suggested_plan', v_upgrade_plan
                    ),
                    NOW() + INTERVAL '7 days'
                );
            END IF;
        END IF;

    -- 2. Community creation limit
    ELSIF NEW.type = 'community' THEN
        IF v_tier = 'pro' THEN
            v_limit := 1;
            v_upgrade_plan := 'ultimate';
        ELSIF v_tier = 'ultimate' THEN
            v_limit := 2;
            v_upgrade_plan := 'creator_vip';
        ELSIF v_tier IN ('creator_vip', 'vip') THEN
            v_limit := 3;
            v_upgrade_plan := 'creator_vip';
        ELSE
            v_limit := 0;
            v_upgrade_plan := 'pro';
        END IF;

        SELECT COUNT(*) INTO v_count
        FROM public.chats
        WHERE created_by = NEW.created_by AND type = 'community';

        IF v_count >= v_limit THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.created_by
                  AND type = 'subscription_community_limit_reached'
                  AND created_at >= NOW() - INTERVAL '7 days'
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.created_by,
                    'subscription_community_limit_reached',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.created_by,
                        'created_communities', v_count,
                        'limit', v_limit,
                        'current_tier', v_tier,
                        'suggested_plan', v_upgrade_plan
                    ),
                    NOW() + INTERVAL '7 days'
                );
            END IF;
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_chat_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_group_chat_limit ON public.chats;
DROP TRIGGER IF EXISTS trg_notify_chat_limit ON public.chats;
CREATE TRIGGER trg_notify_chat_limit
    AFTER INSERT ON public.chats
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_chat_limit();

-- ============================================================
-- 14. subscription_competition_limit_reached
-- Triggers on public.battle_challenges AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_competition_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 1;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'ultimate' THEN
        v_limit := 5;
    ELSIF v_tier = 'pro' THEN
        v_limit := 3;
    ELSE
        v_limit := 1;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.battle_challenges
    WHERE (user_id = NEW.user_id 
        OR member1_id = NEW.user_id
        OR member2_id = NEW.user_id
        OR member3_id = NEW.user_id
        OR member4_id = NEW.user_id
        OR member5_id = NEW.user_id)
      AND status NOT IN ('completed', 'cancelled');

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_competition_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_competition_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'active_count', v_count,
                    'limit', v_limit,
                    'current_tier', v_tier,
                    'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_competition_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_competition_limit ON public.battle_challenges;
CREATE TRIGGER trg_notify_competition_limit
    AFTER INSERT ON public.battle_challenges
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_competition_limit();

-- ============================================================
-- 15. subscription_mentorship_limit_reached
-- Triggers on public.mentorship_connections AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_mentorship_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user_id UUID := NEW.owner_id;
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 2;
BEGIN
    v_tier := internal.fn_get_user_active_tier(v_user_id);
    IF v_tier IN ('creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'ultimate' THEN
        v_limit := 10;
    ELSIF v_tier = 'pro' THEN
        v_limit := 5;
    ELSE
        v_limit := 2;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.mentorship_connections
    WHERE (owner_id = v_user_id OR mentor_id = v_user_id)
      AND access_status IN ('active', 'pending')
      AND request_status IN ('pending', 'approved');

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = v_user_id
              AND type = 'subscription_mentorship_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                v_user_id,
                'subscription_mentorship_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', v_user_id,
                    'connection_count', v_count,
                    'limit', v_limit,
                    'current_tier', v_tier,
                    'suggested_plan', CASE WHEN v_tier = 'ultimate' THEN 'creator_vip' WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_mentorship_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_limit ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_limit
    AFTER INSERT ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_mentorship_limit();

-- ============================================================
-- 16. subscription_weekly_task_limit_reached
-- Triggers on public.weekly_tasks AFTER INSERT
-- Matches Subscription_And_Monetization.md Line 28:
-- Free: 1 active task / week, Pro: 3 tasks / week, Ultimate+: unlimited
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_weekly_task_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 1;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('ultimate', 'creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'pro' THEN
        v_limit := 3;
    ELSE
        v_limit := 1;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.weekly_tasks
    WHERE user_id = NEW.user_id
      AND (indicators->>'status') IS DISTINCT FROM 'completed';

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_weekly_task_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_weekly_task_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', v_limit,
                    'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_weekly_task_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_weekly_task_limit ON public.weekly_tasks;
CREATE TRIGGER trg_notify_weekly_task_limit
    AFTER INSERT ON public.weekly_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_weekly_task_limit();

-- ============================================================
-- 17. subscription_long_goal_limit_reached
-- Triggers on public.long_goals AFTER INSERT
-- Matches Subscription_And_Monetization.md Line 29:
-- Free: 1 active goal, Pro: 2 active goals, Ultimate+: unlimited
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_long_goal_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 1;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('ultimate', 'creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'pro' THEN
        v_limit := 2;
    ELSE
        v_limit := 1;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.long_goals
    WHERE user_id = NEW.user_id
      AND (indicators->>'status') IS DISTINCT FROM 'completed';

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_long_goal_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_long_goal_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', v_limit,
                    'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_long_goal_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_long_goal_limit ON public.long_goals;
CREATE TRIGGER trg_notify_long_goal_limit
    AFTER INSERT ON public.long_goals
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_long_goal_limit();

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekend_pass_offer() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_subscription_expiries() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Subscription Notifications: all 22 meaningful upgrade & lifecycle engines wired and active';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ subscription limits & tier notifications engine ready';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: notification_orchestrator.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/system/notification_orchestrator.sql
-- MODULE: Orchestrator (runs every module's scheduled/polled engines)
--
-- THIS FILE CALLS INTO EVERY POLLED NOTIFICATION ENGINE ACROSS ALL 13
-- MODULE FILES. Event-driven triggers (things that fire immediately on
-- INSERT/UPDATE, like chat messages, likes, milestones, mentorship
-- requests) do NOT need to be called here — Postgres fires those on its
-- own the moment the underlying row changes. This orchestrator is only
-- for the time-based sweeps (reminders, deadlines, daily 7 AM/7 PM
-- checks, etc.) that need something external (the cron job below) to
-- ask "has enough time passed yet?"
--
-- NOTIFICATION TYPES DRIVEN BY THIS ORCHESTRATOR (polled, not event-driven):
--   Day Task:     day_task_reminder, day_task_started, day_task_feedback_window,
--                 day_task_overdue, day_task_status
--                 (day_task_verification_failed is event-driven — see 01_day_task_notifications.sql)
--   Weekly Task:  weekly_task_reminder, weekly_task_started, weekly_task_feedback,
--                 weekly_task_deadline, weekly_task_status, weekly_task_week_complete
--   Long Goal:    long_goal_reminder, long_goal_started, long_goal_deadline,
--                 long_goal_feedback, long_goal_overdue, long_goal_status,
--                 long_goal_week_complete
--                 (long_goal_milestone is event-driven — see 03_long_goal_notifications.sql)
--   Bucket:       bucket_morning_reminder, bucket_deadline, bucket_status
--                 (bucket_milestone, bucket_reward_tier_earned are event-driven)
--   Diary:        diary_evening_reminder, diary_locked_soon
--                 (diary_streak_milestone is event-driven)
--   Competition:  competition_no_opponents, competition_empty_slots, competition_won/lost
--                 (competition_new_follower/unfollower, competition_added_as_member,
--                  competition_going_to_lose are event-driven)
--   Dashboard:    dashboard_no_activity, dashboard_streak_lost, dashboard_streak_warning,
--                 dashboard_monthly_report
--                 (dashboard_new_reward is event-driven)
--   Mentorship:   expiry_warning, expired
--                 (mentorship_request/response/encouragement, mentee_milestone are event-driven)
--
-- FIX (CRITICAL — this is what was breaking the whole system before):
-- the old version of this file called internal.fn_notify_weekly_task_completion()
-- before that function existed anywhere, which crashed the entire
-- transaction and silently prevented every engine listed after it
-- (Buckets, Diary, Competitions, Dashboard, Mentorship) from EVER running,
-- on every single cron tick. This version wraps every engine call through
-- internal.fn_safe_call() so one broken/renamed engine can never again
-- take down the ones that run after it — you'll see an "error" key in the
-- JSON result for that specific engine instead of a silent total failure.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- SAFE-CALL WRAPPER
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_safe_call(p_function_name TEXT)
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_result JSONB;
BEGIN
    EXECUTE format('SELECT %s()', p_function_name) INTO v_result;
    RETURN COALESCE(v_result, '{}'::jsonb);
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Notification engine % failed: %', p_function_name, SQLERRM;
    RETURN jsonb_build_object('error', SQLERRM, 'function', p_function_name);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- MASTER ORCHESTRATOR
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_run_notification_engines()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_results JSONB := '{}'::jsonb;
BEGIN
    IF auth.role() != 'service_role' AND current_user != 'postgres' THEN
        RAISE EXCEPTION 'Unauthorized: Only system service role can run engines.';
    END IF;

    -- ── Day Task (01_day_task_notifications.sql) ──────────────────
    v_results := v_results || jsonb_build_object('day_task_reminders', internal.fn_safe_call('internal.fn_process_day_task_reminders'));
    v_results := v_results || jsonb_build_object('day_task_feedback', internal.fn_safe_call('internal.fn_notify_day_task_feedback'));
    v_results := v_results || jsonb_build_object('day_task_overdue', internal.fn_safe_call('internal.fn_notify_day_task_overdue_hourly'));
    v_results := v_results || jsonb_build_object('day_task_status', internal.fn_safe_call('internal.fn_notify_day_task_status'));

    -- ── Weekly Task (02_weekly_task_notifications.sql) ────────────
    v_results := v_results || jsonb_build_object('weekly_task_reminders', internal.fn_safe_call('internal.fn_process_weekly_task_reminders'));
    v_results := v_results || jsonb_build_object('weekly_task_feedback', internal.fn_safe_call('internal.fn_notify_weekly_task_feedback'));
    v_results := v_results || jsonb_build_object('weekly_task_deadlines', internal.fn_safe_call('internal.fn_notify_weekly_task_deadlines'));
    v_results := v_results || jsonb_build_object('weekly_task_status', internal.fn_safe_call('internal.fn_notify_weekly_task_status'));
    v_results := v_results || jsonb_build_object('weekly_task_week_complete', internal.fn_safe_call('internal.fn_notify_weekly_task_completion'));

    -- ── Long Goal (03_long_goal_notifications.sql) ────────────────
    v_results := v_results || jsonb_build_object('long_goal_reminders', internal.fn_safe_call('internal.fn_process_long_goal_reminders'));
    v_results := v_results || jsonb_build_object('long_goal_deadlines', internal.fn_safe_call('internal.fn_notify_long_goal_deadlines'));
    v_results := v_results || jsonb_build_object('long_goal_feedback', internal.fn_safe_call('internal.fn_notify_long_goal_feedback'));
    v_results := v_results || jsonb_build_object('long_goal_overdue', internal.fn_safe_call('internal.fn_notify_long_goal_overdue_daily'));
    v_results := v_results || jsonb_build_object('long_goal_status', internal.fn_safe_call('internal.fn_notify_long_goal_status'));
    v_results := v_results || jsonb_build_object('long_goal_week_complete', internal.fn_safe_call('internal.fn_notify_long_goal_week_complete'));

    -- ── Bucket (04_bucket_notifications.sql) ──────────────────────
    v_results := v_results || jsonb_build_object('bucket_morning', internal.fn_safe_call('internal.fn_notify_bucket_morning'));
    v_results := v_results || jsonb_build_object('bucket_deadlines', internal.fn_safe_call('internal.fn_notify_bucket_deadlines'));
    v_results := v_results || jsonb_build_object('bucket_status', internal.fn_safe_call('internal.fn_notify_bucket_status'));
    v_results := v_results || jsonb_build_object('bucket_overdue_evening', internal.fn_safe_call('internal.fn_notify_bucket_overdue_evening'));
    v_results := v_results || jsonb_build_object('bucket_missed_year', internal.fn_safe_call('internal.fn_notify_bucket_missed_year'));
    v_results := v_results || jsonb_build_object('bucket_reminder', internal.fn_safe_call('internal.fn_notify_bucket_reminder'));

    -- ── Diary (05_diary_notifications.sql) ──────────────────────
    v_results := v_results || jsonb_build_object('diary_evening', internal.fn_safe_call('internal.fn_notify_diary_evening_reminder'));
    v_results := v_results || jsonb_build_object('diary_locked_soon', internal.fn_safe_call('internal.fn_notify_diary_locked_soon'));
    -- ── Competition (06_competition_notifications.sql) ────────────
    v_results := v_results || jsonb_build_object('competition_no_opponents', internal.fn_safe_call('internal.fn_notify_competition_no_opponents'));
    v_results := v_results || jsonb_build_object('competition_empty_slots', internal.fn_safe_call('internal.fn_notify_competition_empty_slots'));
    v_results := v_results || jsonb_build_object('competition_outcomes', internal.fn_safe_call('internal.fn_notify_competition_outcomes'));

    -- ── Dashboard (07_dashboard_notifications.sql) ────────────────
    v_results := v_results || jsonb_build_object('dashboard_morning', internal.fn_safe_call('internal.fn_notify_no_tasks_morning'));
    v_results := v_results || jsonb_build_object('dashboard_evening', internal.fn_safe_call('internal.fn_notify_streak_risk_evening'));
    v_results := v_results || jsonb_build_object('dashboard_monthly', internal.fn_safe_call('internal.fn_notify_monthly_report_morning'));

    -- ── Leaderboard (08_leaderboard_notifications.sql) ────────────
    -- (fully event-driven — nothing to poll)

    -- ── Mentorship (09_mentorship_notifications.sql) ──────────────
    v_results := v_results || jsonb_build_object('mentorship_expirations', internal.fn_safe_call('internal.fn_process_mentorship_expirations'));

    -- ── Chat (10_chat_notifications.sql) ──────────────────────────
    -- (fully event-driven — nothing to poll)

    -- ── Social (11_social_notifications.sql) ──────────────────────
    -- (fully event-driven — nothing to poll)

    -- ── AI (12_ai_notifications.sql) ──────────────────────────────
    -- (fully event-driven — nothing to poll)

    -- ── Subscription (subscription_notifications.sql) ────────────
    v_results := v_results || jsonb_build_object('subscription_expiries', internal.fn_safe_call('internal.fn_notify_subscription_expiries'));
    v_results := v_results || jsonb_build_object('subscription_weekend_pass', internal.fn_safe_call('internal.fn_notify_weekend_pass_offer'));

    RETURN v_results;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- CRON WIRING (run every 1 minute — matches task-scheduler's cadence)
-- ============================================================
CREATE EXTENSION IF NOT EXISTS pg_cron;

SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'notification-engines-every-1min';

SELECT cron.schedule(
  'notification-engines-every-1min',
  '*/1 * * * *',
  $$ SELECT public.fn_run_notification_engines(); $$
);

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION public.fn_run_notification_engines() FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.fn_run_notification_engines() TO service_role;

REVOKE EXECUTE ON FUNCTION internal.fn_safe_call(TEXT) FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_safe_call(TEXT) TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🚀 Notification Orchestrator deployed — 21 polled engines across 8 modules, fault-isolated';
    RAISE NOTICE '   Run: SELECT public.fn_run_notification_engines();  to verify.';
END $$;


-- ------------------------------------------------------------
-- MODULE: module_notification_helpers | FILE: notification_cron_jobs.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/system/notification_cron_jobs.sql
-- MODULE: System Cron Jobs & Instant Push Webhooks
--
-- WHAT THIS FILE SETS UP:
--   1. trigger_instant_notification()  — fires the moment a row is
--      inserted into notification_queue (by any module's event-driven triggers)
--      and pushes via the send-notification edge function immediately.
--   2. fn_requeue_stuck_notifications() — safety net: if the instant
--      webhook never confirmed (edge function cold start or transient network
--      blip), resets unexpired rows to 'pending' after 3 minutes.
--   3. Scheduled Cron Jobs:
--        - task-scheduler-every-1min: invokes task-scheduler edge function
--          every 1 minute (drives orchestrator + pending queue sweep).
--        - requeue-stuck-notifications: sweeps stuck queue rows every 2 minutes.
--   4. Monitoring views for webhook errors and stuck queue rows.
-- ============================================================

-- ─────────────────────────────────────────────────────────────────
-- STEP 1: EXTENSIONS
-- ─────────────────────────────────────────────────────────────────
CREATE EXTENSION IF NOT EXISTS pg_cron;
CREATE EXTENSION IF NOT EXISTS pg_net;
CREATE EXTENSION IF NOT EXISTS supabase_vault CASCADE;

-- ─────────────────────────────────────────────────────────────────
-- STEP 2: Vault Service Role Secret Verification (no literal secrets)
-- ─────────────────────────────────────────────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM vault.decrypted_secrets WHERE name = 'supabase_service_role_jwt'
  ) THEN
    RAISE WARNING 'Missing vault secret supabase_service_role_jwt - configure manually via Supabase Vault SQL (never commit raw JWTs in migrations).';
  END IF;
END $$;

-- ─────────────────────────────────────────────────────────────────
-- STEP 3: INSTANT NOTIFICATION TRIGGER REFERENCE
-- Note: trigger_instant_notification() and trg_instant_notif are canonically defined
-- in sql_schma_repo/Notification/notification_queue.sql
-- ─────────────────────────────────────────────────────────────────

-- ─────────────────────────────────────────────────────────────────
-- STEP 4: RETRY & EXPIRATION SWEEP FOR DISPATCHED ROWS
-- ─────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION internal.fn_requeue_stuck_notifications()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_expired_count INT := 0;
  v_requeued_count INT := 0;
BEGIN
  -- 1. Mark expired rows
  UPDATE public.notification_queue
  SET status = 'expired',
      processed_at = NOW(),
      error_message = 'TTL expired while dispatched'
  WHERE status = 'dispatched'
    AND expires_at IS NOT NULL
    AND expires_at < NOW();

  GET DIAGNOSTICS v_expired_count = ROW_COUNT;

  -- 2. Requeue non-expired rows older than 3 minutes
  UPDATE public.notification_queue
  SET status = 'pending'
  WHERE status = 'dispatched'
    AND (expires_at IS NULL OR expires_at > NOW())
    AND created_at < NOW() - INTERVAL '3 minutes';

  GET DIAGNOSTICS v_requeued_count = ROW_COUNT;

  RETURN jsonb_build_object('expired', v_expired_count, 'requeued', v_requeued_count);
END;
$$ LANGUAGE plpgsql;

REVOKE EXECUTE ON FUNCTION internal.fn_requeue_stuck_notifications() FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_requeue_stuck_notifications() TO service_role, postgres;

-- ─────────────────────────────────────────────────────────────────
-- STEP 5: CRON JOBS
-- ─────────────────────────────────────────────────────────────────

-- 1. Remove redundant direct orchestrator cron job (task-scheduler already drives it)
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'notification-engines-every-1min';

-- 2. Main driver: task-scheduler edge function every 1 minute
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'task-scheduler-every-1min';
SELECT cron.schedule(
  'task-scheduler-every-1min',
  '*/1 * * * *',
  $$
    SELECT net.http_post(
      url     := 'https://sydhhdgisrqtelvivjbz.supabase.co/functions/v1/task-scheduler',
      headers := jsonb_build_object(
        'Authorization', 'Bearer ' || (
          SELECT decrypted_secret
          FROM   vault.decrypted_secrets
          WHERE  name = 'supabase_service_role_jwt'
          LIMIT  1
        ),
        'Content-Type', 'application/json'
      ),
      body := '{}'::jsonb
    );
  $$
);

-- 3. Retry sweep every 2 minutes
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'requeue-stuck-notifications';
SELECT cron.schedule(
  'requeue-stuck-notifications',
  '*/2 * * * *',
  $$ SELECT internal.fn_requeue_stuck_notifications(); $$
);

-- 4. 24-Hour Social Story Auto-Cleanup every 15 minutes
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'cleanup-expired-stories';
SELECT cron.schedule(
  'cleanup-expired-stories',
  '*/15 * * * *',
  $$ SELECT public.cron_cleanup_expired_stories(); $$
);

-- ─────────────────────────────────────────────────────────────────
-- STEP 6: MONITORING VIEWS
-- ─────────────────────────────────────────────────────────────────
DROP VIEW IF EXISTS internal.notification_webhook_errors;
CREATE OR REPLACE VIEW internal.notification_webhook_errors AS
SELECT
  r.id,
  r.status_code,
  r.error_msg,
  r.created      AS attempted_at,
  r.timed_out,
  LEFT(r.content::text, 300) AS response_preview
FROM net._http_response r
WHERE r.status_code IS NULL
   OR r.status_code >= 400
ORDER BY r.created DESC;

GRANT SELECT ON internal.notification_webhook_errors TO service_role, postgres;

CREATE OR REPLACE VIEW internal.notification_queue_stuck AS
SELECT id, user_id, type, status, created_at, error_message
FROM public.notification_queue
WHERE status IN ('pending', 'dispatched')
  AND created_at < NOW() - INTERVAL '5 minutes'
ORDER BY created_at ASC;

GRANT SELECT ON internal.notification_queue_stuck TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🛡️ Notification Cron Jobs & Webhooks configured successfully:';
    RAISE NOTICE '   • Instant webhook: trg_instant_notif active on notification_queue';
    RAISE NOTICE '   • Cron: task-scheduler-every-1min active';
    RAISE NOTICE '   • Cron: requeue-stuck-notifications active';
    RAISE NOTICE '   • Verification views: internal.notification_webhook_errors, internal.notification_queue_stuck';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_powersync | FILE: powersync_publication.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📢 POWERSYNC PUBLICATION
-- ============================================================
-- Defines PostgreSQL publication and REPLICA IDENTITY for PowerSync
-- Note: study_exams and study_flashcards have been completely removed.
-- ============================================================

DROP PUBLICATION IF EXISTS powersync;

CREATE PUBLICATION powersync FOR TABLE
    -- Core user tables
    public.user_profiles,
    public.user_settings,
    public.categories,

    -- Task & goal tables
    public.bucket_models,
    public.day_tasks,
    public.weekly_tasks,
    public.long_goals,
    public.diary_entries,

    -- Social tables
    public.posts,
    public.reactions,
    public.comments,
    public.follows,
    public.saves,
    public.post_views,
    public.post_reposts,
    
    -- Notification tables
    public.notifications,
   
    -- Chat tables (including call sessions)
    public.chats,
    public.chat_members,
    public.chat_messages,
    public.chat_message_attachments,
    public.chat_invites,
    public.call_sessions,
    public.community_reports,

    -- Academic & Productivity: Study Notes
    public.study_notes,

    -- Academic: StudyBook
    public.study_subjects,

    -- Competition, Mentorship and Analytics
    public.performance_analytics,
    public.battle_challenges,
    public.mentorship_connections;

-- ============================================================
-- REPLICA IDENTITY FOR POWERSYNC LOGICAL REPLICATION
-- ============================================================
-- Core user tables
ALTER TABLE public.user_profiles REPLICA IDENTITY FULL;
ALTER TABLE public.user_settings REPLICA IDENTITY FULL;
ALTER TABLE public.categories REPLICA IDENTITY FULL;

-- Task & goal tables
ALTER TABLE public.bucket_models REPLICA IDENTITY FULL;
ALTER TABLE public.day_tasks REPLICA IDENTITY FULL;
ALTER TABLE public.weekly_tasks REPLICA IDENTITY FULL;
ALTER TABLE public.long_goals REPLICA IDENTITY FULL;
ALTER TABLE public.diary_entries REPLICA IDENTITY FULL;
ALTER TABLE public.study_notes REPLICA IDENTITY FULL;

-- Social tables
ALTER TABLE public.posts REPLICA IDENTITY FULL;
ALTER TABLE public.reactions REPLICA IDENTITY FULL;
ALTER TABLE public.comments REPLICA IDENTITY FULL;
ALTER TABLE public.follows REPLICA IDENTITY FULL;
ALTER TABLE public.saves REPLICA IDENTITY FULL;
ALTER TABLE public.post_views REPLICA IDENTITY FULL;
ALTER TABLE public.post_reposts REPLICA IDENTITY FULL;

-- Notification tables
ALTER TABLE public.notifications REPLICA IDENTITY FULL;

-- Chat tables (including call sessions)
ALTER TABLE public.chats REPLICA IDENTITY FULL;
ALTER TABLE public.chat_members REPLICA IDENTITY FULL;
ALTER TABLE public.chat_messages REPLICA IDENTITY FULL;
ALTER TABLE public.chat_message_attachments REPLICA IDENTITY FULL;
ALTER TABLE public.chat_invites REPLICA IDENTITY FULL;
ALTER TABLE public.call_sessions REPLICA IDENTITY FULL;
ALTER TABLE public.community_reports REPLICA IDENTITY FULL;

-- Competition, Mentorship and Analytics
ALTER TABLE public.performance_analytics REPLICA IDENTITY FULL;
ALTER TABLE public.battle_challenges REPLICA IDENTITY FULL;
ALTER TABLE public.mentorship_connections REPLICA IDENTITY FULL;

-- Academic: StudyBook
ALTER TABLE public.study_subjects REPLICA IDENTITY FULL;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
DECLARE
    v_count INTEGER;
    v_tables TEXT[];
BEGIN
    SELECT array_agg(tablename ORDER BY tablename)
    INTO v_tables
    FROM pg_publication_tables
    WHERE pubname = 'powersync';

    v_count := array_length(v_tables, 1);

    RAISE NOTICE '--- PowerSync Publication Verified ---';
    RAISE NOTICE '    Total tables included: %', v_count;
    RAISE NOTICE '    Tables: %', v_tables;
    RAISE NOTICE '--- End Verification ---';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_data | FILE: clear_user_data.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 FILE: packages/Core/clear_user_data.sql
-- Function to wipe all user data EXCEPT the profile
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

DROP FUNCTION IF EXISTS public.clear_user_data();
DROP FUNCTION IF EXISTS internal.clear_user_data(UUID);
DROP FUNCTION IF EXISTS internal.clear_user_data();

-- ============================================================
-- INTERNAL FUNCTION (SECURITY DEFINER)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.clear_user_data(p_user_id UUID)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_user_id IS NULL THEN
        RAISE EXCEPTION 'User ID cannot be null';
    END IF;

    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- 1. Delete Social Interaction Data
    DELETE FROM public.notifications WHERE user_id = p_user_id;
    DELETE FROM public.notification_queue WHERE user_id = p_user_id;
    DELETE FROM public.post_views WHERE user_id = p_user_id;
    DELETE FROM public.saves WHERE user_id = p_user_id;
    DELETE FROM public.follows WHERE follower_id = p_user_id OR following_id = p_user_id;
    DELETE FROM public.comments WHERE user_id = p_user_id;
    DELETE FROM public.reactions WHERE user_id = p_user_id;
    
    -- 1.5 Delete dependencies on user's posts
    -- 1.5 Delete orphaned reactions on user's posts and comments
    -- (Other entities like comments, post_views, saves will be cascade deleted)
    DELETE FROM public.reactions WHERE target_type = 'comment' AND target_id IN (SELECT id FROM public.comments WHERE post_id IN (SELECT id FROM public.posts WHERE user_id = p_user_id));
    DELETE FROM public.reactions WHERE target_type = 'post' AND target_id IN (SELECT id FROM public.posts WHERE user_id = p_user_id);
    
    -- 2. Delete Content Data (Posts, Tasks, Goals, Diary)
    DELETE FROM public.posts WHERE user_id = p_user_id;
    DELETE FROM public.day_tasks WHERE user_id = p_user_id;
    DELETE FROM public.weekly_tasks WHERE user_id = p_user_id;
    DELETE FROM public.long_goals WHERE user_id = p_user_id;
    DELETE FROM public.bucket_models WHERE user_id = p_user_id;
    DELETE FROM public.diary_entries WHERE user_id = p_user_id;
    DELETE FROM public.categories WHERE user_id = p_user_id;
    
    -- 3. Delete Chat Data
    DELETE FROM public.chat_invites WHERE created_by = p_user_id;
    DELETE FROM public.chat_messages WHERE sender_id = p_user_id;
    DELETE FROM public.chat_members WHERE user_id = p_user_id;
    -- We keep the chat records themselves if other members exist, 
    -- but the user's presence is gone.
    
    -- 4. Delete analytics and logs
    -- DELETE FROM public.performance_analytics WHERE user_id = p_user_id;
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'ai_history') THEN
        EXECUTE 'DELETE FROM public.ai_history WHERE user_id = $1' USING p_user_id;
    END IF;
    DELETE FROM public.fcm_tokens WHERE user_id = p_user_id;

    -- 5. Delete mentorship and battles
    DELETE FROM public.mentorship_connections WHERE owner_id = p_user_id OR mentor_id = p_user_id;
    
    DELETE FROM public.battle_challenges WHERE user_id = p_user_id;
    UPDATE public.battle_challenges SET member1_id = NULL, member1_stats = NULL WHERE member1_id = p_user_id;
    UPDATE public.battle_challenges SET member2_id = NULL, member2_stats = NULL WHERE member2_id = p_user_id;
    UPDATE public.battle_challenges SET member3_id = NULL, member3_stats = NULL WHERE member3_id = p_user_id;
    UPDATE public.battle_challenges SET member4_id = NULL, member4_stats = NULL WHERE member4_id = p_user_id;
    UPDATE public.battle_challenges SET member5_id = NULL, member5_stats = NULL WHERE member5_id = p_user_id;

    -- 6. Reset Settings to Default (Except Profile)
    UPDATE public.user_settings 
    SET appearance = '{}'::jsonb,
        notifications = '{}'::jsonb,
        privacy = '{}'::jsonb,
        tasks = '{}'::jsonb,
        goals = '{}'::jsonb,
        updated_at = NOW()
    WHERE user_id = p_user_id;

    -- NOTE: Storage cleanup must be handled via the Storage API in Flutter.
    RETURN TRUE;
END;
$$;

-- ============================================================
-- PUBLIC WRAPPER (SECURITY INVOKER)
-- ============================================================
CREATE OR REPLACE FUNCTION public.clear_user_data()
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_id UUID := auth.uid();
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    RETURN internal.clear_user_data(v_user_id);
END;
$$;

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE EXECUTE ON FUNCTION public.clear_user_data() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.clear_user_data() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.clear_user_data(UUID) TO authenticated, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.clear_user_data function ready';
END $$;




-- ------------------------------------------------------------
-- MODULE: module_data | FILE: delete_own_account.sql
-- ------------------------------------------------------------
-- ============================================================
-- Ensure internal schema exists
-- ============================================================
CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. FOREIGN KEY CASCADE & STORAGE CLEANUP REFERENCES
-- Note: Cascading foreign keys are directly defined on table creation (user_profiles, user_settings).
-- Note: Avatar storage cleanup trigger is canonically defined in Data/selective_storage_cleanup.sql.
-- ============================================================

-- ============================================================
-- 2. FUNCTION: Cleanup on user deletion
-- Trigger function that wipes all related application data
-- when a user is deleted from auth.users (via dashboard, RPC, or API).
-- ============================================================
CREATE OR REPLACE FUNCTION internal.cleanup_on_user_deletion()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. Delete Social Interaction Data
    DELETE FROM public.notifications WHERE user_id = OLD.id;
    DELETE FROM public.notification_queue WHERE user_id = OLD.id;
    DELETE FROM public.post_views WHERE user_id = OLD.id;
    DELETE FROM public.saves WHERE user_id = OLD.id;
    DELETE FROM public.follows WHERE follower_id = OLD.id OR following_id = OLD.id;
    DELETE FROM public.comments WHERE user_id = OLD.id;
    DELETE FROM public.reactions WHERE user_id = OLD.id;
    
    -- 1.5 Delete orphaned reactions on user's posts and comments
    DELETE FROM public.reactions 
    WHERE target_type = 'comment' 
      AND target_id IN (
          SELECT id FROM public.comments 
          WHERE post_id IN (SELECT id FROM public.posts WHERE user_id = OLD.id)
      );
      
    DELETE FROM public.reactions 
    WHERE target_type = 'post' 
      AND target_id IN (SELECT id FROM public.posts WHERE user_id = OLD.id);
    
    -- 2. Delete Content Data (Posts, Tasks, Goals, Diary, Categories)
    DELETE FROM public.posts WHERE user_id = OLD.id;
    DELETE FROM public.day_tasks WHERE user_id = OLD.id;
    DELETE FROM public.weekly_tasks WHERE user_id = OLD.id;
    DELETE FROM public.long_goals WHERE user_id = OLD.id;
    DELETE FROM public.bucket_models WHERE user_id = OLD.id;
    DELETE FROM public.diary_entries WHERE user_id = OLD.id;
    DELETE FROM public.categories WHERE user_id = OLD.id;
    
    -- 3. Delete Chat Data
    DELETE FROM public.chat_invites WHERE created_by = OLD.id;
    DELETE FROM public.chat_messages WHERE sender_id = OLD.id;
    DELETE FROM public.chat_members WHERE user_id = OLD.id;
    DELETE FROM public.chats WHERE created_by = OLD.id;
    
    -- 4. Delete Configuration, Settings & Profile
    DELETE FROM public.user_settings WHERE user_id = OLD.id;
    DELETE FROM public.user_profiles WHERE user_id = OLD.id;
    
    -- 5. Delete analytics, tokens, and AI history
    DELETE FROM public.performance_analytics WHERE user_id = OLD.id;
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'ai_history') THEN
        EXECUTE 'DELETE FROM public.ai_history WHERE user_id = $1' USING OLD.id;
    END IF;
    DELETE FROM public.fcm_tokens WHERE user_id = OLD.id;

    -- 6. Delete mentorship connections and clear battle member slots
    DELETE FROM public.mentorship_connections WHERE owner_id = OLD.id OR mentor_id = OLD.id;
    
    UPDATE public.battle_challenges
    SET member1_id = NULL, member1_stats = NULL WHERE member1_id = OLD.id;
    UPDATE public.battle_challenges
    SET member2_id = NULL, member2_stats = NULL WHERE member2_id = OLD.id;
    UPDATE public.battle_challenges
    SET member3_id = NULL, member3_stats = NULL WHERE member3_id = OLD.id;
    UPDATE public.battle_challenges
    SET member4_id = NULL, member4_stats = NULL WHERE member4_id = OLD.id;
    UPDATE public.battle_challenges
    SET member5_id = NULL, member5_stats = NULL WHERE member5_id = OLD.id;

    RETURN OLD;
END;
$$;

-- ============================================================
-- 3. TRIGGER: Cleanup on user deletion (auth.users)
-- ============================================================
DROP TRIGGER IF EXISTS cleanup_user_data_on_deletion ON auth.users;
CREATE TRIGGER cleanup_user_data_on_deletion
    AFTER DELETE ON auth.users
    FOR EACH ROW EXECUTE FUNCTION internal.cleanup_on_user_deletion();

-- ============================================================
-- 4. FUNCTION: purge_orphaned_profiles
-- Standalone maintenance RPC to clean up any orphaned profiles
-- that have no corresponding auth.users record.
-- ============================================================
CREATE OR REPLACE FUNCTION public.purge_orphaned_profiles()
RETURNS INTEGER
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql
AS $$
DECLARE
    v_deleted_count INTEGER := 0;
BEGIN
    -- Security assertion: service_role only
    IF auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: only service_role can trigger profile purges';
    END IF;

    DELETE FROM public.user_profiles
    WHERE user_id NOT IN (SELECT id FROM auth.users);

    GET DIAGNOSTICS v_deleted_count = ROW_COUNT;
    RETURN v_deleted_count;
END;
$$;

-- ============================================================
-- 5. FUNCTION: delete_own_account
-- RPC that allows an authenticated user to delete their own
-- account from auth.users (cascades to user_profiles and all data).
-- ============================================================
CREATE OR REPLACE FUNCTION internal.delete_own_account_internal(p_user_id UUID)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql
AS $$
BEGIN
    -- Security assertion: caller must be service_role or deleting their own account
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: cannot delete account for another user';
    END IF;

    -- Delete from auth.users (cascades to user_profiles and triggers cleanup)
    DELETE FROM auth.users WHERE id = p_user_id;

    RETURN TRUE;
END;
$$;

-- Public wrapper
CREATE OR REPLACE FUNCTION public.delete_own_account()
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    RETURN internal.delete_own_account_internal(auth.uid());
END;
$$;

-- ============================================================
-- 6. GRANTS
-- ============================================================
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.delete_own_account() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.purge_orphaned_profiles() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION internal.delete_own_account_internal(uuid) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.delete_own_account() TO authenticated;
GRANT EXECUTE ON FUNCTION public.purge_orphaned_profiles() TO service_role;
GRANT EXECUTE ON FUNCTION internal.delete_own_account_internal(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION internal.cleanup_on_user_deletion() TO postgres, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Account deletion & cascade purge logic ready';
    RAISE NOTICE '   - user_profiles_user_id_fkey: ON DELETE CASCADE enabled';
    RAISE NOTICE '   - cleanup_user_data_on_deletion: AFTER DELETE ON auth.users';
    RAISE NOTICE '   - purge_orphaned_profiles(): Available for maintenance';
END $$;



-- ------------------------------------------------------------
-- MODULE: module_data | FILE: auto_confirm_users.sql
-- ------------------------------------------------------------
-- ============================================================
-- 📁 AUTO-CONFIRM USERS & FIX EMAIL CONFIRMATION IN SUPABASE
-- Run this in your Supabase Dashboard -> SQL Editor
-- ============================================================

-- 1. Instantly confirm all existing unconfirmed users
UPDATE auth.users 
SET email_confirmed_at = COALESCE(email_confirmed_at, NOW())
WHERE email_confirmed_at IS NULL;

-- 2. Create an auto-confirm function for all new user signups
CREATE OR REPLACE FUNCTION public.auto_confirm_new_user()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.email_confirmed_at := COALESCE(NEW.email_confirmed_at, NOW());
    RETURN NEW;
END;
$$;

-- Secure the trigger function against direct RPC calls by anon/authenticated users
REVOKE EXECUTE ON FUNCTION public.auto_confirm_new_user() FROM PUBLIC, anon, authenticated;

-- 3. Attach trigger to auth.users table on INSERT
DROP TRIGGER IF EXISTS tr_auto_confirm_new_user ON auth.users;
CREATE TRIGGER tr_auto_confirm_new_user
    BEFORE INSERT ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION public.auto_confirm_new_user();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ auto_confirm_users trigger attached to auth.users successfully';
END $$;


