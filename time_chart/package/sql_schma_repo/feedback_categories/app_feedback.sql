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
