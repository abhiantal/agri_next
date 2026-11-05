-- ============================================================
-- 🏢 AGRINEXT SQL SCHEMA: BUYER WHOLESALE REQUIREMENTS
-- ============================================================
-- Description:
--   Manages wholesale produce procurement requirements posted by bulk buyers,
--   traders, food processing businesses, millers, and institutional exporters.
--   Enables buyers to broadcast exact quantity, target price ranges, quality
--   grades, delivery locations, and delivery timelines directly to farmers.
--
-- How It Is Used:
--   - Flutter screen: Buyer Marketplace / "Procure Produce" screen.
--   - Farmers can view open requirements and submit direct quotations/offers.
--   - Tracks aggregate offers received via `offers_count`.
--   - Replicated via PowerSync for offline browsing in rural areas.
--
-- Structure:
--   - Table: public.buyer_requirements
--   - Triggers: trigger_buyer_requirements_updated_at
--   - Functions: update_updated_at_column()
--   - RLS: Public/authenticated read for open requests; buyer-only write.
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
CREATE TABLE IF NOT EXISTS public.buyer_requirements (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    buyer_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    crop_name TEXT NOT NULL,
    category TEXT NOT NULL DEFAULT 'Grains',
    variety TEXT DEFAULT '',
    quantity NUMERIC NOT NULL,
    price_min NUMERIC NOT NULL DEFAULT 0,
    price_max NUMERIC NOT NULL DEFAULT 0,
    price_unit TEXT NOT NULL DEFAULT 'Quintal',
    timeline TEXT NOT NULL DEFAULT 'Immediate',
    quality_grade TEXT NOT NULL DEFAULT 'Standard',
    delivery_location TEXT NOT NULL DEFAULT '',
    delivery_state TEXT NOT NULL DEFAULT '',
    delivery_district TEXT NOT NULL DEFAULT '',
    buyer_name TEXT NOT NULL DEFAULT '',
    buyer_phone TEXT NOT NULL DEFAULT '',
    buyer_organization TEXT NOT NULL DEFAULT '',
    buyer_image TEXT,
    payment_terms TEXT NOT NULL DEFAULT 'On Delivery',
    is_organic_only BOOLEAN NOT NULL DEFAULT FALSE,
    description TEXT DEFAULT '',
    verified BOOLEAN NOT NULL DEFAULT FALSE,
    status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'in_negotiation', 'fulfilled', 'cancelled')),
    offers_count INT NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- 3. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_buyer_requirements_buyer_id ON public.buyer_requirements(buyer_id);
CREATE INDEX IF NOT EXISTS idx_buyer_requirements_crop_name ON public.buyer_requirements(crop_name);
CREATE INDEX IF NOT EXISTS idx_buyer_requirements_category ON public.buyer_requirements(category);
CREATE INDEX IF NOT EXISTS idx_buyer_requirements_status ON public.buyer_requirements(status);
CREATE INDEX IF NOT EXISTS idx_buyer_requirements_state ON public.buyer_requirements(delivery_state);
CREATE INDEX IF NOT EXISTS idx_buyer_requirements_created_at ON public.buyer_requirements(created_at DESC);

-- ============================================================
-- 4. TRIGGERS
-- ============================================================
DROP TRIGGER IF EXISTS trigger_buyer_requirements_updated_at ON public.buyer_requirements;
CREATE TRIGGER trigger_buyer_requirements_updated_at
    BEFORE UPDATE ON public.buyer_requirements
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ============================================================
-- 5. ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.buyer_requirements ENABLE ROW LEVEL SECURITY;

-- Allow anyone to view open / active requirements
DROP POLICY IF EXISTS "buyer_requirements_select_active" ON public.buyer_requirements;
CREATE POLICY "buyer_requirements_select_active"
    ON public.buyer_requirements FOR SELECT
    TO anon, authenticated
    USING (status = 'open' OR status = 'in_negotiation' OR auth.uid() = buyer_id);

-- Buyers can insert their own requirements
DROP POLICY IF EXISTS "buyer_requirements_insert_own" ON public.buyer_requirements;
CREATE POLICY "buyer_requirements_insert_own"
    ON public.buyer_requirements FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = buyer_id);

-- Buyers can update their own requirements
DROP POLICY IF EXISTS "buyer_requirements_update_own" ON public.buyer_requirements;
CREATE POLICY "buyer_requirements_update_own"
    ON public.buyer_requirements FOR UPDATE
    TO authenticated
    USING (auth.uid() = buyer_id)
    WITH CHECK (auth.uid() = buyer_id);

-- Buyers can delete their own requirements
DROP POLICY IF EXISTS "buyer_requirements_delete_own" ON public.buyer_requirements;
CREATE POLICY "buyer_requirements_delete_own"
    ON public.buyer_requirements FOR DELETE
    TO authenticated
    USING (auth.uid() = buyer_id);

-- ============================================================
-- 6. PERMISSIONS & GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT SELECT ON TABLE public.buyer_requirements TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON TABLE public.buyer_requirements TO authenticated;
GRANT ALL ON TABLE public.buyer_requirements TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.buyer_requirements table ready';
    RAISE NOTICE '   - 1 trigger: trigger_buyer_requirements_updated_at';
    RAISE NOTICE '   - 1 function: update_updated_at_column()';
    RAISE NOTICE '   - 4 RLS policies (select, insert, update, delete)';
    RAISE NOTICE '   - 6 indexes (buyer_id, crop_name, category, status, state, created_at)';
    RAISE NOTICE '==========================================================';
END $$;
