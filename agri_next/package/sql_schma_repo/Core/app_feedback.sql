-- ============================================================
-- 💬 AGRINEXT SQL SCHEMA: APP FEEDBACK & RATINGS
-- ============================================================
-- Description:
--   Collects in-app bug reports, feature suggestions, UI feedback, and satisfaction
--   ratings (1 to 5 stars) from farmers and marketplace participants.
--
-- How It Is Used:
--   - Flutter screen: Settings -> "Help & Feedback" / Rate AgriNext.
--   - Users submit feedback categorizing issues (e.g., 'marketplace', 'crop_ai', 'general').
--   - Admins review customer feedback via internal admin dashboards.
--
-- Structure:
--   - Table: public.app_feedback
--   - Triggers: None (immutable submission record)
--   - Functions: None
--   - RLS: Authenticated users can insert and view their own feedback; service_role manages all.
-- ============================================================

-- ============================================================
-- 1. TABLE DEFINITION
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
-- 2. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_app_feedback_user_id ON public.app_feedback(user_id);
CREATE INDEX IF NOT EXISTS idx_app_feedback_category ON public.app_feedback(category);
CREATE INDEX IF NOT EXISTS idx_app_feedback_created_at ON public.app_feedback(created_at DESC);

-- ============================================================
-- 3. ROW LEVEL SECURITY (RLS) POLICIES
-- ============================================================
ALTER TABLE public.app_feedback ENABLE ROW LEVEL SECURITY;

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

-- ============================================================
-- 4. PERMISSIONS & GRANTS
-- ============================================================
REVOKE ALL ON TABLE public.app_feedback FROM PUBLIC, anon;
GRANT SELECT, INSERT ON TABLE public.app_feedback TO authenticated;
GRANT ALL ON TABLE public.app_feedback TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.app_feedback table ready';
    RAISE NOTICE '   - 0 triggers (immutable submission record)';
    RAISE NOTICE '   - 0 functions';
    RAISE NOTICE '   - 3 RLS policies (insert own, select own, service_role all)';
    RAISE NOTICE '   - 3 indexes (user_id, category, created_at)';
    RAISE NOTICE '==========================================================';
END $$;
