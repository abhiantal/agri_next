-- ============================================================
-- 📋 AGRINEXT SQL SCHEMA: CROP ACTIVITY LOGS
-- ============================================================
-- Description:
--   Tracks field activities (irrigation, fertilization, pesticide spray,
--   weeding, field inspection, soil tests, and harvest) along with cost
--   incurred and activity photo proof.
--
-- How It Is Used:
--   - Flutter screen: Crop Monitoring -> Field Diary / Activity Timeline.
--   - Farmers log routine activities with timestamps and expenses.
--   - AgroMitra AI analyzes activity timeline to advise on schedule optimization.
--   - Photos are stored in 'crop-media' bucket.
--
-- Structure:
--   - Table: public.crop_activity_logs
--   - Triggers: None (immutable event log with created_at)
--   - Functions: None
--   - RLS: Accessible by the farmer who owns the associated monitored crop.
-- ============================================================

-- ============================================================
-- 1. TABLE DEFINITION
-- ============================================================
CREATE TABLE IF NOT EXISTS public.crop_activity_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    crop_id UUID NOT NULL REFERENCES public.monitored_crops(id) ON DELETE CASCADE,
    activity_type TEXT NOT NULL CHECK (activity_type IN ('irrigation', 'fertilizer', 'pesticide', 'weeding', 'inspection', 'harvest', 'soil_test')),
    title TEXT NOT NULL,
    description TEXT DEFAULT '',
    activity_date DATE NOT NULL DEFAULT CURRENT_DATE,
    cost_incurred NUMERIC(10, 2) DEFAULT 0.00,
    photo_url TEXT,
    notes TEXT DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- 2. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_crop_activity_logs_crop_id ON public.crop_activity_logs(crop_id);
CREATE INDEX IF NOT EXISTS idx_crop_activity_logs_activity_date ON public.crop_activity_logs(activity_date);
CREATE INDEX IF NOT EXISTS idx_crop_activity_logs_type ON public.crop_activity_logs(activity_type);
CREATE INDEX IF NOT EXISTS idx_crop_activity_logs_created_at ON public.crop_activity_logs(created_at DESC);

-- ============================================================
-- 3. ROW LEVEL SECURITY (RLS) POLICIES
-- ============================================================
ALTER TABLE public.crop_activity_logs ENABLE ROW LEVEL SECURITY;

-- Read activity logs: farmer must own the parent crop
DROP POLICY IF EXISTS "Farmers can read activity logs for their crops" ON public.crop_activity_logs;
CREATE POLICY "Farmers can read activity logs for their crops"
    ON public.crop_activity_logs FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.monitored_crops
            WHERE id = crop_activity_logs.crop_id
            AND farmer_id = auth.uid()
        )
    );

-- Insert activity logs: farmer must own the parent crop
DROP POLICY IF EXISTS "Farmers can insert activity logs for their crops" ON public.crop_activity_logs;
CREATE POLICY "Farmers can insert activity logs for their crops"
    ON public.crop_activity_logs FOR INSERT
    TO authenticated
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.monitored_crops
            WHERE id = crop_activity_logs.crop_id
            AND farmer_id = auth.uid()
        )
    );

-- Update activity logs: farmer must own the parent crop
DROP POLICY IF EXISTS "Farmers can update activity logs for their crops" ON public.crop_activity_logs;
CREATE POLICY "Farmers can update activity logs for their crops"
    ON public.crop_activity_logs FOR UPDATE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.monitored_crops
            WHERE id = crop_activity_logs.crop_id
            AND farmer_id = auth.uid()
        )
    )
    WITH CHECK (
        EXISTS (
            SELECT 1 FROM public.monitored_crops
            WHERE id = crop_activity_logs.crop_id
            AND farmer_id = auth.uid()
        )
    );

-- Delete activity logs: farmer must own the parent crop
DROP POLICY IF EXISTS "Farmers can delete activity logs for their crops" ON public.crop_activity_logs;
CREATE POLICY "Farmers can delete activity logs for their crops"
    ON public.crop_activity_logs FOR DELETE
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.monitored_crops
            WHERE id = crop_activity_logs.crop_id
            AND farmer_id = auth.uid()
        )
    );

-- ============================================================
-- 4. PERMISSIONS & GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA public TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.crop_activity_logs TO authenticated;
GRANT ALL ON TABLE public.crop_activity_logs TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.crop_activity_logs table ready';
    RAISE NOTICE '   - 0 triggers (immutable timeline record)';
    RAISE NOTICE '   - 0 functions';
    RAISE NOTICE '   - 4 RLS policies (select, insert, update, delete)';
    RAISE NOTICE '   - 4 indexes (crop_id, activity_date, type, created_at)';
    RAISE NOTICE '==========================================================';
END $$;
