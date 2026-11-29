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
SET search_path = public, internal, pg_temp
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
