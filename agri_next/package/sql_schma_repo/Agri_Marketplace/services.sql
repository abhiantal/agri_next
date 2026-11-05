-- ============================================================
-- 🚜 AGRINEXT SQL SCHEMA: AGRICULTURAL SERVICES & MACHINERY
-- ============================================================
-- Description:
--   Manages farm equipment, machinery rental, and agri-service listings
--   (e.g., tractor rentals, drone sprayers, harvesters, solar water pump
--   maintenance, skilled farm labor teams).
--
-- How It Is Used:
--   - Flutter screen: Services & Equipment Marketplace / "Rent Machinery".
--   - Service providers showcase equipment with rates (per hour / per acre).
--   - Farmers search and filter by category, district, state, and availability.
--   - Booking counts and ratings provide trust indicators for farmers.
--   - Media images are uploaded to the 'services-media' storage bucket.
--
-- Structure:
--   - Table: public.services
--   - Triggers: trigger_services_updated_at
--   - Functions: update_updated_at_column()
--   - RLS: Public/authenticated view; providers control own listings.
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
CREATE TABLE IF NOT EXISTS public.services (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    provider_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    description TEXT DEFAULT '',
    category TEXT NOT NULL DEFAULT 'Machinery',
    equipment_model TEXT DEFAULT '',
    price_rate NUMERIC NOT NULL DEFAULT 0,
    price_range TEXT NOT NULL DEFAULT '',
    price_unit TEXT NOT NULL DEFAULT 'Per Acre',
    availability TEXT NOT NULL DEFAULT 'Immediate',
    region TEXT NOT NULL DEFAULT '',
    state TEXT NOT NULL DEFAULT '',
    district TEXT NOT NULL DEFAULT '',
    provider_name TEXT NOT NULL DEFAULT '',
    provider_phone TEXT NOT NULL DEFAULT '',
    provider_image TEXT,
    service_images TEXT[] DEFAULT '{}',
    negotiable BOOLEAN NOT NULL DEFAULT TRUE,
    verified BOOLEAN NOT NULL DEFAULT FALSE,
    rating NUMERIC NOT NULL DEFAULT 4.8,
    reviews_count INT NOT NULL DEFAULT 0,
    bookings_count INT NOT NULL DEFAULT 0,
    special_tags TEXT[] DEFAULT '{}',
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'busy', 'maintenance', 'paused')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- 3. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_services_provider_id ON public.services(provider_id);
CREATE INDEX IF NOT EXISTS idx_services_category ON public.services(category);
CREATE INDEX IF NOT EXISTS idx_services_state ON public.services(state);
CREATE INDEX IF NOT EXISTS idx_services_district ON public.services(district);
CREATE INDEX IF NOT EXISTS idx_services_status ON public.services(status);
CREATE INDEX IF NOT EXISTS idx_services_created_at ON public.services(created_at DESC);

-- ============================================================
-- 4. TRIGGERS
-- ============================================================
DROP TRIGGER IF EXISTS trigger_services_updated_at ON public.services;
CREATE TRIGGER trigger_services_updated_at
    BEFORE UPDATE ON public.services
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ============================================================
-- 5. ROW LEVEL SECURITY (RLS) POLICIES
-- ============================================================
ALTER TABLE public.services ENABLE ROW LEVEL SECURITY;

-- Allow anyone (public/anon + authenticated users) to view active services
DROP POLICY IF EXISTS "Anyone can view services" ON public.services;
CREATE POLICY "Anyone can view services"
    ON public.services FOR SELECT
    TO anon, authenticated
    USING (status = 'active' OR status = 'busy' OR auth.uid() = provider_id);

-- Providers can insert their own services
DROP POLICY IF EXISTS "Providers can insert their own services" ON public.services;
CREATE POLICY "Providers can insert their own services"
    ON public.services FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = provider_id);

-- Providers can update their own services
DROP POLICY IF EXISTS "Providers can update their own services" ON public.services;
CREATE POLICY "Providers can update their own services"
    ON public.services FOR UPDATE
    TO authenticated
    USING (auth.uid() = provider_id)
    WITH CHECK (auth.uid() = provider_id);

-- Providers can delete their own services
DROP POLICY IF EXISTS "Providers can delete their own services" ON public.services;
CREATE POLICY "Providers can delete their own services"
    ON public.services FOR DELETE
    TO authenticated
    USING (auth.uid() = provider_id);

-- ============================================================
-- 6. PERMISSIONS & GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT SELECT ON TABLE public.services TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON TABLE public.services TO authenticated;
GRANT ALL ON TABLE public.services TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.services table ready';
    RAISE NOTICE '   - 1 trigger: trigger_services_updated_at';
    RAISE NOTICE '   - 1 function: update_updated_at_column()';
    RAISE NOTICE '   - 4 RLS policies (select, insert, update, delete)';
    RAISE NOTICE '   - 6 indexes (provider_id, category, state, district, status, created_at)';
    RAISE NOTICE '==========================================================';
END $$;
