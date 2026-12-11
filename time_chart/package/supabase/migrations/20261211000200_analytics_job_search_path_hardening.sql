-- =============================================================================
-- Migration: 20261211000200_analytics_job_search_path_hardening.sql
-- Purpose:
--   Zero-data-loss incremental sync of pending modular SQL hardening:
--   1. Set immutable search_path (public, internal, pg_temp) on both
--      internal.enqueue_analytics_job overloads in performance_analytics.sql.
--   2. Re-verify explicit PUBLIC revocation and anon/authenticated/service_role
--      EXECUTE grants on public web RPCs from Data/public_web_grants.sql.
-- =============================================================================

CREATE OR REPLACE FUNCTION internal.enqueue_analytics_job(
    job_type internal.analytics_job_type,
    user_id UUID,
    payload JSONB DEFAULT '{}'::jsonb,
    priority INTEGER DEFAULT 1
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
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
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    RETURN gen_random_uuid();
END;
$$;

DO $$
BEGIN
    IF to_regprocedure('public.check_username_available(text, uuid)') IS NOT NULL THEN
        REVOKE ALL ON FUNCTION public.check_username_available(TEXT, UUID) FROM PUBLIC;
        GRANT EXECUTE ON FUNCTION public.check_username_available(TEXT, UUID) TO anon, authenticated, service_role;
    END IF;

    IF to_regprocedure('public.suggest_usernames(text, text, integer)') IS NOT NULL THEN
        REVOKE ALL ON FUNCTION public.suggest_usernames(TEXT, TEXT, INT) FROM PUBLIC;
        GRANT EXECUTE ON FUNCTION public.suggest_usernames(TEXT, TEXT, INT) TO anon, authenticated, service_role;
    END IF;

    IF to_regprocedure('public.submit_web_feedback(text, integer, text)') IS NOT NULL THEN
        REVOKE ALL ON FUNCTION public.submit_web_feedback(TEXT, INTEGER, TEXT) FROM PUBLIC;
        GRANT EXECUTE ON FUNCTION public.submit_web_feedback(TEXT, INTEGER, TEXT) TO anon, authenticated, service_role;
    END IF;
END $$;
