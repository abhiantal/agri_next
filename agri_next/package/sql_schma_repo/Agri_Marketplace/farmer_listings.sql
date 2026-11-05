-- ============================================================
-- 🌾 AGRINEXT SQL SCHEMA: FARMER PRODUCE LISTINGS
-- ============================================================
-- Description:
--   Manages farm produce and harvest listings created by farmers.
--   Allows farmers to showcase standing crops, freshly harvested grains,
--   fruits, vegetables, and bulk agricultural commodities directly to
--   wholesale buyers, food processors, and traders without middlemen.
--
-- How It Is Used:
--   - Flutter screen: Farmer Marketplace / "Sell Produce" screen.
--   - Farmers upload harvest photos/videos to the 'crop-media' bucket.
--   - Buyers filter listings by category, state, district, price, and grade.
--   - Synchronized locally to farmer devices using PowerSync for offline review.
--
-- Structure:
--   - Table: public.farmer_listings
--   - Triggers: trigger_farmer_listings_updated_at
--   - Functions: update_updated_at_column()
--   - RLS: Public/authenticated read for active listings; owner-only write.
-- ============================================================

-- ============================================================
-- 1. HELPER TRIGGER FUNCTION
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. TABLE DEFINITION
-- ============================================================
CREATE TABLE IF NOT EXISTS public.farmer_listings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    farmer_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    crop_name TEXT NOT NULL,
    category TEXT NOT NULL DEFAULT 'Grains',
    variety TEXT DEFAULT '',
    quantity NUMERIC NOT NULL DEFAULT 1.0,
    quality_grade TEXT NOT NULL DEFAULT 'Standard',
    price NUMERIC NOT NULL,
    price_unit TEXT NOT NULL DEFAULT 'Quintal',
    description TEXT DEFAULT '',
    crop_image TEXT,
    crop_video TEXT,
    is_bulk_discount BOOLEAN DEFAULT FALSE,
    verified BOOLEAN DEFAULT FALSE,
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'sold', 'expired')),
    location_state TEXT DEFAULT '',
    location_district TEXT DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- 3. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_farmer_listings_farmer_id ON public.farmer_listings(farmer_id);
CREATE INDEX IF NOT EXISTS idx_farmer_listings_category ON public.farmer_listings(category);
CREATE INDEX IF NOT EXISTS idx_farmer_listings_status ON public.farmer_listings(status);
CREATE INDEX IF NOT EXISTS idx_farmer_listings_created_at ON public.farmer_listings(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_farmer_listings_price ON public.farmer_listings(price);
CREATE INDEX IF NOT EXISTS idx_farmer_listings_state ON public.farmer_listings(location_state);

-- ============================================================
-- 4. TRIGGERS
-- ============================================================
DROP TRIGGER IF EXISTS trigger_farmer_listings_updated_at ON public.farmer_listings;
CREATE TRIGGER trigger_farmer_listings_updated_at
    BEFORE UPDATE ON public.farmer_listings
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ============================================================
-- 5. ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.farmer_listings ENABLE ROW LEVEL SECURITY;

-- Allow public and authenticated users to browse active listings or own listings
DROP POLICY IF EXISTS "farmer_listings_select_active" ON public.farmer_listings;
CREATE POLICY "farmer_listings_select_active"
    ON public.farmer_listings FOR SELECT
    TO anon, authenticated
    USING (status = 'active' OR auth.uid() = farmer_id);

-- Farmers can create their own listings
DROP POLICY IF EXISTS "farmer_listings_insert_own" ON public.farmer_listings;
CREATE POLICY "farmer_listings_insert_own"
    ON public.farmer_listings FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = farmer_id);

-- Farmers can update their own listings
DROP POLICY IF EXISTS "farmer_listings_update_own" ON public.farmer_listings;
CREATE POLICY "farmer_listings_update_own"
    ON public.farmer_listings FOR UPDATE
    TO authenticated
    USING (auth.uid() = farmer_id)
    WITH CHECK (auth.uid() = farmer_id);

-- Farmers can delete their own listings
DROP POLICY IF EXISTS "farmer_listings_delete_own" ON public.farmer_listings;
CREATE POLICY "farmer_listings_delete_own"
    ON public.farmer_listings FOR DELETE
    TO authenticated
    USING (auth.uid() = farmer_id);

-- ============================================================
-- 6. PERMISSIONS & GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT SELECT ON TABLE public.farmer_listings TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON TABLE public.farmer_listings TO authenticated;
GRANT ALL ON TABLE public.farmer_listings TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.farmer_listings table ready';
    RAISE NOTICE '   - 1 trigger: trigger_farmer_listings_updated_at';
    RAISE NOTICE '   - 1 function: update_updated_at_column()';
    RAISE NOTICE '   - 4 RLS policies (select, insert, update, delete)';
    RAISE NOTICE '   - 6 indexes (farmer_id, category, status, price, state, created_at)';
    RAISE NOTICE '==========================================================';
END $$;
