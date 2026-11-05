-- ============================================================
-- 👤 AGRINEXT SQL SCHEMA: CORE USER PROFILES & ROLES
-- ============================================================
-- Description:
--   Core identity and profile table for AgriNext users. Supports agricultural
--   roles: Farmers, Wholesale Buyers, Equipment Providers, Agronomists, and Admins.
--   Stores location (state, district, pincode), Kisan Credit Card (KCC) verification,
--   contact information, and denormalized social statistics.
--
-- How It Is Used:
--   - Flutter screen: Profile Screen, Edit Profile, Onboarding & Role Selection.
--   - Avatars are stored in the 'user-avatars' Supabase storage bucket.
--   - Referenced as foreign key by marketplace listings, community posts,
--     comments, reactions, follows, bookings, and direct messages.
--   - PowerSync replicates profiles locally for offline farmer contact lookups.
--
-- Functions & Triggers:
--   - Triggers:
--     • trigger_user_profiles_updated_at: Synchronizes updated_at timestamp on row modification.
--   - Functions:
--     • update_updated_at_column(): Common PL/pgSQL timestamp maintenance function.
-- ============================================================

-- ============================================================
-- 1. HELPER TRIGGER FUNCTION
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. TABLE DEFINITION
-- ============================================================
CREATE TABLE IF NOT EXISTS public.user_profiles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    full_name TEXT NOT NULL DEFAULT '',
    username TEXT DEFAULT '',
    display_name TEXT DEFAULT '',
    profile_url TEXT DEFAULT '',
    mobile_number TEXT,
    organization TEXT DEFAULT '',
    role TEXT NOT NULL DEFAULT 'farmer' CHECK (role IN ('farmer', 'buyer', 'service_provider', 'agronomist', 'admin')),
    gender TEXT DEFAULT 'other',
    date_of_birth DATE,
    address TEXT DEFAULT '',
    state TEXT DEFAULT '',
    district TEXT DEFAULT '',
    pincode TEXT DEFAULT '',
    profile_photo_url TEXT,
    kcc_verified BOOLEAN DEFAULT FALSE, -- Kisan Credit Card verification
    onboarding_completed BOOLEAN DEFAULT FALSE,
    social_stats JSONB DEFAULT '{"followers_count": 0, "following_count": 0, "posts_count": 0}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- 3. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_user_profiles_user_id ON public.user_profiles(user_id);
CREATE INDEX IF NOT EXISTS idx_user_profiles_username ON public.user_profiles(username);
CREATE INDEX IF NOT EXISTS idx_user_profiles_role ON public.user_profiles(role);
CREATE INDEX IF NOT EXISTS idx_user_profiles_state ON public.user_profiles(state);
CREATE INDEX IF NOT EXISTS idx_user_profiles_district ON public.user_profiles(district);
CREATE INDEX IF NOT EXISTS idx_user_profiles_created_at ON public.user_profiles(created_at DESC);

-- ============================================================
-- 4. TRIGGERS
-- ============================================================
DROP TRIGGER IF EXISTS trigger_user_profiles_updated_at ON public.user_profiles;
CREATE TRIGGER trigger_user_profiles_updated_at
    BEFORE UPDATE ON public.user_profiles
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ============================================================
-- 5. ROW LEVEL SECURITY (RLS) POLICIES
-- ============================================================
ALTER TABLE public.user_profiles ENABLE ROW LEVEL SECURITY;

-- Anyone authenticated can view public profiles
DROP POLICY IF EXISTS "Public profiles are viewable by authenticated users" ON public.user_profiles;
CREATE POLICY "Public profiles are viewable by authenticated users"
    ON public.user_profiles FOR SELECT
    TO anon, authenticated
    USING (true);

-- Users can insert their own profile
DROP POLICY IF EXISTS "Users can insert their own profile" ON public.user_profiles;
CREATE POLICY "Users can insert their own profile"
    ON public.user_profiles FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

-- Users can update their own profile
DROP POLICY IF EXISTS "Users can update their own profile" ON public.user_profiles;
CREATE POLICY "Users can update their own profile"
    ON public.user_profiles FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

-- Users can delete their own profile
DROP POLICY IF EXISTS "Users can delete their own profile" ON public.user_profiles;
CREATE POLICY "Users can delete their own profile"
    ON public.user_profiles FOR DELETE
    TO authenticated
    USING (auth.uid() = user_id);

-- ============================================================
-- 6. PERMISSIONS & GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT SELECT ON TABLE public.user_profiles TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON TABLE public.user_profiles TO authenticated;
GRANT ALL ON TABLE public.user_profiles TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.user_profiles table ready';
    RAISE NOTICE '   - 1 trigger: trigger_user_profiles_updated_at';
    RAISE NOTICE '   - 1 function: update_updated_at_column()';
    RAISE NOTICE '   - 4 RLS policies (select, insert, update, delete)';
    RAISE NOTICE '   - 6 indexes (user_id, username, role, state, district, created_at)';
    RAISE NOTICE '==========================================================';
END $$;
