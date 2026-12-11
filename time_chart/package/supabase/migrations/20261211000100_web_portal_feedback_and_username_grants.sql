-- =============================================================================
-- Migration: 20261211000100_web_portal_feedback_and_username_grants.sql
-- Purpose:
--   1. Allow nullable user_id in public.app_feedback so anonymous public
--      website feedback can be recorded cleanly while preserving FK CASCADE.
--   2. Add public.submit_web_feedback(TEXT, INTEGER, TEXT) SECURITY DEFINER RPC
--      with length/range validation and server-derived auth.uid() attribution so
--      both guests and logged-in users can submit feedback without granting
--      direct anon table access on public.app_feedback.
--   3. Restore EXECUTE grants for anon/authenticated on username check/suggest
--      RPCs (check_username_available, suggest_usernames) needed on Sign Up.
-- =============================================================================

ALTER TABLE public.app_feedback
    ALTER COLUMN user_id DROP NOT NULL;

CREATE OR REPLACE FUNCTION public.submit_web_feedback(
    p_category TEXT,
    p_rating INTEGER DEFAULT 5,
    p_description TEXT DEFAULT ''
)
RETURNS UUID
SECURITY DEFINER
SET search_path = public, auth, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_category TEXT := LEFT(TRIM(COALESCE(p_category, 'General Feedback')), 80);
    v_description TEXT := TRIM(COALESCE(p_description, ''));
    v_rating INTEGER := COALESCE(p_rating, 5);
    v_user_id UUID := auth.uid();
    v_id UUID;
BEGIN
    IF length(v_category) < 1 THEN
        v_category := 'General Feedback';
    END IF;
    IF v_rating < 1 OR v_rating > 5 THEN
        RAISE EXCEPTION 'Invalid rating: must be between 1 and 5';
    END IF;
    IF length(v_description) < 3 OR length(v_description) > 4000 THEN
        RAISE EXCEPTION 'Feedback description must be between 3 and 4000 characters';
    END IF;

    INSERT INTO public.app_feedback (user_id, category, rating, description)
    VALUES (v_user_id, v_category, v_rating, v_description)
    RETURNING id INTO v_id;

    RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_web_feedback(TEXT, INTEGER, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_web_feedback(TEXT, INTEGER, TEXT) TO anon, authenticated, service_role;

DO $$
BEGIN
    IF to_regprocedure('public.check_username_available(text, uuid)') IS NOT NULL THEN
        GRANT EXECUTE ON FUNCTION public.check_username_available(TEXT, UUID) TO anon, authenticated, service_role;
    END IF;
    IF to_regprocedure('public.suggest_usernames(text, text, integer)') IS NOT NULL THEN
        GRANT EXECUTE ON FUNCTION public.suggest_usernames(TEXT, TEXT, INT) TO anon, authenticated, service_role;
    END IF;
END $$;
