-- ============================================================
-- 🔑 AGRINEXT SQL SCHEMA: AUTO-CONFIRM USERS TRIGGER
-- ============================================================
-- Description:
--   Automatically confirms user emails upon registration in Supabase Auth.
--   Prevents farmers from getting blocked by unconfirmed email barriers in rural areas.
--
-- How It Is Used:
--   - Executed once in Supabase SQL editor during project setup.
--   - Binds to auth.users BEFORE INSERT to set email_confirmed_at = NOW().
--
-- Functions & Triggers:
--   - Triggers:
--     • tr_auto_confirm_new_user: Attached to auth.users BEFORE INSERT.
--   - Functions:
--     • public.auto_confirm_new_user(): SECURITY DEFINER function to stamp confirmation time.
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
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ auth.users auto-confirm configuration ready';
    RAISE NOTICE '   - 1 trigger: tr_auto_confirm_new_user';
    RAISE NOTICE '   - 1 function: auto_confirm_new_user()';
    RAISE NOTICE '==========================================================';
END $$;
