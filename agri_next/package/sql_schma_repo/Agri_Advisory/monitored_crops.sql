-- ============================================================
-- 🌱 AGRINEXT SQL SCHEMA: MONITORED CROPS (FIELDS & PLOTS)
-- ============================================================
-- Description:
--   Tracks farmer fields, registered plots, active crops, sow dates,
--   growth stages, health scores, soil moisture %, NDVI, and pest risks.
--
-- How It Is Used:
--   - Flutter screen: Crop Advisory / "My Farm" / Precision Crop Monitor.
--   - Farmers register plots, view satellite NDVI & soil metrics.
--   - AgroMitra AI uses crop status and stage to generate timely advice.
--   - Powersync caches fields locally for seamless offline farming access.
--
-- Structure:
--   - Table: public.monitored_crops
--   - Triggers: trigger_monitored_crops_updated_at
--   - Functions: handle_monitored_crops_updated_at()
--   - RLS: Farmers have full CRUD over their own fields and crops.
-- ============================================================

-- ============================================================
-- 1. HELPER TRIGGER FUNCTION
-- ============================================================
CREATE OR REPLACE FUNCTION public.handle_monitored_crops_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. TABLE DEFINITION
-- ============================================================
CREATE TABLE IF NOT EXISTS public.monitored_crops (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farmer_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    field_name TEXT NOT NULL,
    crop_name TEXT NOT NULL,
    variety TEXT DEFAULT '',
    area_acres NUMERIC(6, 2) NOT NULL DEFAULT 1.00,
    sowing_date DATE NOT NULL DEFAULT CURRENT_DATE,
    expected_harvest_date DATE,
    current_stage TEXT NOT NULL DEFAULT 'Germination',
    stage_progress NUMERIC(3, 2) NOT NULL DEFAULT 0.15,
    health_status TEXT NOT NULL DEFAULT 'good' CHECK (health_status IN ('excellent', 'good', 'warning', 'critical')),
    health_score INTEGER NOT NULL DEFAULT 85 CHECK (health_score BETWEEN 0 AND 100),
    soil_moisture_percent NUMERIC(5, 2) DEFAULT 65.00,
    nitrogen_level TEXT DEFAULT 'optimal' CHECK (nitrogen_level IN ('deficient', 'low', 'optimal', 'excess')),
    ndvi_score NUMERIC(4, 2) DEFAULT 0.75,
    pest_risk TEXT DEFAULT 'low' CHECK (pest_risk IN ('low', 'medium', 'high', 'critical')),
    next_action TEXT DEFAULT '',
    location TEXT DEFAULT '',
    state TEXT DEFAULT '',
    district TEXT DEFAULT '',
    crop_image_url TEXT,
    notes TEXT DEFAULT '',
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- 3. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_monitored_crops_farmer_id ON public.monitored_crops(farmer_id);
CREATE INDEX IF NOT EXISTS idx_monitored_crops_health_status ON public.monitored_crops(health_status);
CREATE INDEX IF NOT EXISTS idx_monitored_crops_is_active ON public.monitored_crops(is_active);
CREATE INDEX IF NOT EXISTS idx_monitored_crops_created_at ON public.monitored_crops(created_at DESC);

-- ============================================================
-- 4. TRIGGERS
-- ============================================================
DROP TRIGGER IF EXISTS trigger_monitored_crops_updated_at ON public.monitored_crops;
CREATE TRIGGER trigger_monitored_crops_updated_at
    BEFORE UPDATE ON public.monitored_crops
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_monitored_crops_updated_at();

-- ============================================================
-- 5. ROW LEVEL SECURITY (RLS) POLICIES
-- ============================================================
ALTER TABLE public.monitored_crops ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Farmers can read their monitored crops" ON public.monitored_crops;
CREATE POLICY "Farmers can read their monitored crops"
    ON public.monitored_crops FOR SELECT
    TO authenticated
    USING (auth.uid() = farmer_id);

DROP POLICY IF EXISTS "Farmers can insert their monitored crops" ON public.monitored_crops;
CREATE POLICY "Farmers can insert their monitored crops"
    ON public.monitored_crops FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = farmer_id);

DROP POLICY IF EXISTS "Farmers can update their monitored crops" ON public.monitored_crops;
CREATE POLICY "Farmers can update their monitored crops"
    ON public.monitored_crops FOR UPDATE
    TO authenticated
    USING (auth.uid() = farmer_id)
    WITH CHECK (auth.uid() = farmer_id);

DROP POLICY IF EXISTS "Farmers can delete their monitored crops" ON public.monitored_crops;
CREATE POLICY "Farmers can delete their monitored crops"
    ON public.monitored_crops FOR DELETE
    TO authenticated
    USING (auth.uid() = farmer_id);

-- ============================================================
-- 6. PERMISSIONS & GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA public TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.monitored_crops TO authenticated;
GRANT ALL ON TABLE public.monitored_crops TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.monitored_crops table ready';
    RAISE NOTICE '   - 1 trigger: trigger_monitored_crops_updated_at';
    RAISE NOTICE '   - 1 function: handle_monitored_crops_updated_at()';
    RAISE NOTICE '   - 4 RLS policies (select, insert, update, delete)';
    RAISE NOTICE '   - 4 indexes (farmer_id, health_status, is_active, created_at)';
    RAISE NOTICE '==========================================================';
END $$;
