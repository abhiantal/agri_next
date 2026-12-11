-- ============================================================
-- 📁 FILE: APP FEEDBACK TABLE
-- Allows authenticated users and public website visitors (via submit_web_feedback RPC)
-- to submit app feedback & ratings
-- ============================================================

CREATE TABLE IF NOT EXISTS public.app_feedback (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    category TEXT NOT NULL,
    rating INTEGER CHECK (rating >= 1 AND rating <= 5),
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Ensure existing databases created prior to guest web feedback support allow nullable user_id
ALTER TABLE public.app_feedback
    ALTER COLUMN user_id DROP NOT NULL;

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
-- RPC: Public Web & Authenticated Feedback Submission
-- Allows website guests and signed-in members to submit validated
-- feedback without opening direct anon table access.
-- ============================================================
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

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE ALL ON TABLE public.app_feedback FROM PUBLIC, anon;
GRANT SELECT, INSERT ON TABLE public.app_feedback TO authenticated;
GRANT ALL ON TABLE public.app_feedback TO service_role;
REVOKE ALL ON FUNCTION public.submit_web_feedback(TEXT, INTEGER, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_web_feedback(TEXT, INTEGER, TEXT) TO anon, authenticated, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.app_feedback table ready';
END $$;
