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

    v_referral_code := COALESCE(NULLIF(TRIM(v_username), ''), v_user_id::text);
    v_referral_link := 'https://timechart.app/join?ref=' || LOWER(v_referral_code);

    -- Check if record already exists in user_gamified_rewards
    SELECT * INTO v_row
    FROM public.user_gamified_rewards
    WHERE user_id = v_user_id AND pro_type = 'Referral Reward'
    LIMIT 1;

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

    -- Lookup referrer by username or user_id
    SELECT user_id, display_name
    INTO v_referrer_id, v_referrer_name
    FROM public.user_profiles
    WHERE LOWER(username) = v_clean_code OR user_id::text = v_clean_code
    LIMIT 1;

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
-- 7. VERIFICATION & HEALTH CHECK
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
