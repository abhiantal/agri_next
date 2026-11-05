-- ============================================================
-- 📁 FILE 02: USER PROFILES TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- SCHEMAS & HELPER FUNCTIONS
-- ============================================================
CREATE SCHEMA IF NOT EXISTS internal;
REVOKE ALL ON SCHEMA internal FROM PUBLIC;
GRANT USAGE ON SCHEMA internal TO authenticated, anon, service_role;

-- Helper function to automatically update updated_at timestamp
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
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.user_profiles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL UNIQUE,
    username TEXT NOT NULL UNIQUE,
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

-- Ensure subscription and badge columns exist for existing deployments
ALTER TABLE public.user_profiles 
    ADD COLUMN IF NOT EXISTS subscription_tier TEXT DEFAULT 'free',
    ADD COLUMN IF NOT EXISTS subscription_expires_at TIMESTAMPTZ DEFAULT NULL,
    ADD COLUMN IF NOT EXISTS badge_type TEXT DEFAULT 'none';

-- Ensure foreign key constraint on user_id enforces ON DELETE CASCADE for existing deployments
DO $$
BEGIN
    ALTER TABLE public.user_profiles DROP CONSTRAINT IF EXISTS user_profiles_user_id_fkey;
    ALTER TABLE public.user_profiles
        ADD CONSTRAINT user_profiles_user_id_fkey
        FOREIGN KEY (user_id)
        REFERENCES auth.users(id)
        ON DELETE CASCADE;
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE '⚠️ Notice during user_profiles_user_id_fkey cascade check: %', SQLERRM;
END $$;

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_user_profiles_user_id ON public.user_profiles(user_id);
CREATE INDEX IF NOT EXISTS idx_user_profiles_email ON public.user_profiles(email);
CREATE INDEX IF NOT EXISTS idx_user_profiles_username ON public.user_profiles(username);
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
        CREATE POLICY "user_profiles_select_own" ON public.user_profiles
            FOR SELECT TO authenticated
            USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_profiles' AND policyname = 'user_profiles_insert_own') THEN
        CREATE POLICY "user_profiles_insert_own" ON public.user_profiles
            FOR INSERT TO authenticated
            WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_profiles' AND policyname = 'user_profiles_update_own') THEN
        CREATE POLICY "user_profiles_update_own" ON public.user_profiles
            FOR UPDATE TO authenticated
            USING (auth.uid() = user_id)
            WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_profiles' AND policyname = 'user_profiles_delete_own') THEN
        CREATE POLICY "user_profiles_delete_own" ON public.user_profiles
            FOR DELETE TO authenticated
            USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'user_profiles' AND policyname = 'user_profiles_select_public') THEN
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

    IF EXISTS (SELECT 1 FROM public.user_profiles WHERE username = new_username) THEN
        new_username := new_username || '_' || substr(md5(random()::text), 1, 4);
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
    RAISE NOTICE '   - 7 indexes (including idx_user_profiles_subscription and idx_user_profiles_score_rank)';
END $$;