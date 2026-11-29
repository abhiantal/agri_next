-- ============================================================
-- 📁 FILE: COMMUNITY REPORTS TABLE
-- Tracks user reports and flagged content in communities
-- ============================================================

CREATE TABLE IF NOT EXISTS public.community_reports (
    id TEXT PRIMARY KEY,
    type TEXT NOT NULL DEFAULT 'message',
    chat_id UUID REFERENCES public.chats(id) ON DELETE CASCADE,
    content TEXT NOT NULL,
    reporter_id UUID NOT NULL,
    reporter_name TEXT,
    reported_id UUID NOT NULL,
    reported_name TEXT,
    reported_content TEXT,
    reason TEXT NOT NULL,
    severity TEXT DEFAULT 'medium' CHECK (severity IN ('low', 'medium', 'high')),
    status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'resolved', 'dismissed')),
    action TEXT,
    resolved_by TEXT,
    resolved_at TIMESTAMPTZ,
    timestamp TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_community_reports_chat_id ON public.community_reports(chat_id);
CREATE INDEX IF NOT EXISTS idx_community_reports_status ON public.community_reports(status);
CREATE INDEX IF NOT EXISTS idx_community_reports_reporter ON public.community_reports(reporter_id);
CREATE INDEX IF NOT EXISTS idx_community_reports_reported ON public.community_reports(reported_id);
CREATE INDEX IF NOT EXISTS idx_community_reports_timestamp ON public.community_reports(timestamp DESC);

-- ============================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.community_reports ENABLE ROW LEVEL SECURITY;

-- 1. Insert: Authenticated users can submit reports
DROP POLICY IF EXISTS "Authenticated users can create reports" ON public.community_reports;
CREATE POLICY "Authenticated users can create reports"
    ON public.community_reports
    FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = reporter_id);

-- 2. Select: Report creator OR Community admins/owners can view reports
DROP POLICY IF EXISTS "Users and admins can view reports" ON public.community_reports;
CREATE POLICY "Users and admins can view reports"
    ON public.community_reports
    FOR SELECT
    TO authenticated
    USING (
        auth.uid() = reporter_id OR
        EXISTS (
            SELECT 1 FROM public.chat_members cm
            WHERE cm.chat_id = community_reports.chat_id
              AND cm.user_id = auth.uid()
              AND cm.role IN ('owner', 'admin')
              AND cm.is_active = true
        )
    );

-- 3. Update: Community admins/owners can update/resolve reports
DROP POLICY IF EXISTS "Community admins can update reports" ON public.community_reports;
CREATE POLICY "Community admins can update reports"
    ON public.community_reports
    FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.chat_members cm
            WHERE cm.chat_id = community_reports.chat_id
              AND cm.user_id = auth.uid()
              AND cm.role IN ('owner', 'admin')
              AND cm.is_active = true
              AND cm.is_blocked = false
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.chat_members cm
            WHERE cm.chat_id = community_reports.chat_id
              AND cm.user_id = auth.uid()
              AND cm.role IN ('owner', 'admin')
              AND cm.is_active = true
              AND cm.is_blocked = false
        )
    );

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE ALL ON TABLE public.community_reports FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON TABLE public.community_reports TO authenticated;
GRANT ALL ON TABLE public.community_reports TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.community_reports table ready';
    RAISE NOTICE '   - 3 RLS policies:';
    RAISE NOTICE '     • Authenticated users can create reports (INSERT)';
    RAISE NOTICE '     • Users and admins can view reports (SELECT)';
    RAISE NOTICE '     • Community admins can update reports (UPDATE)';
    RAISE NOTICE '   - 5 indexes:';
    RAISE NOTICE '     • idx_community_reports_chat_id';
    RAISE NOTICE '     • idx_community_reports_status';
    RAISE NOTICE '     • idx_community_reports_reporter';
    RAISE NOTICE '     • idx_community_reports_reported';
    RAISE NOTICE '     • idx_community_reports_timestamp';
    RAISE NOTICE '   - Grants: ALL to authenticated, service_role';
END $$;
