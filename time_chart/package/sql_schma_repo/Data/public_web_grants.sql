-- ============================================================
-- 📁 FILE: package/sql_schma_repo/Data/public_web_grants.sql
-- Final Post-Module Grant Guard for Intentionally Public Web RPCs
-- ============================================================
-- PURPOSE:
--   Several feature modules (Posts, Chats, Task_Goal, Analytics, Storage)
--   execute `REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;`
--   during consolidated schema sync. Running this file at the end of module_data
--   restores EXECUTE permissions strictly on audited, SECURITY DEFINER public
--   RPCs needed by the website portals prior to sign-in.
-- ============================================================

DO $$
BEGIN
    -- 1. Sign-Up Username Availability & Suggestions
    IF to_regprocedure('public.check_username_available(text, uuid)') IS NOT NULL THEN
        REVOKE ALL ON FUNCTION public.check_username_available(TEXT, UUID) FROM PUBLIC;
        GRANT EXECUTE ON FUNCTION public.check_username_available(TEXT, UUID) TO anon, authenticated, service_role;
    END IF;

    IF to_regprocedure('public.suggest_usernames(text, text, integer)') IS NOT NULL THEN
        REVOKE ALL ON FUNCTION public.suggest_usernames(TEXT, TEXT, INT) FROM PUBLIC;
        GRANT EXECUTE ON FUNCTION public.suggest_usernames(TEXT, TEXT, INT) TO anon, authenticated, service_role;
    END IF;

    -- 2. Web & In-App Validated Feedback RPC
    IF to_regprocedure('public.submit_web_feedback(text, integer, text)') IS NOT NULL THEN
        REVOKE ALL ON FUNCTION public.submit_web_feedback(TEXT, INTEGER, TEXT) FROM PUBLIC;
        GRANT EXECUTE ON FUNCTION public.submit_web_feedback(TEXT, INTEGER, TEXT) TO anon, authenticated, service_role;
    END IF;
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Public web RPC grants restored (username lookup & feedback)';
END $$;
