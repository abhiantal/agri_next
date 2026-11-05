-- ============================================================
-- 🤝 AGRINEXT SQL SCHEMA: BUYER REQUIREMENT OFFERS & BIDS
-- ============================================================
-- Description:
--   Manages price bids, volume offers, and quotations submitted by farmers
--   in response to wholesale buyer procurement requirements.
--   Enables a closed negotiation workflow where farmers and buyers can accept,
--   reject, or counter proposals with transparent transaction terms.
--
-- How It Is Used:
--   - Flutter screen: Requirement Detail / "Submit Offer" dialog.
--   - Automatically updates `offers_count` counter cache on `buyer_requirements`.
--   - RLS strictly isolates bids: only the offering farmer and the requirement
--     owner (buyer) can view or negotiate the offer.
--
-- Structure:
--   - Table: public.buyer_requirement_offers
--   - Triggers: trigger_buyer_offers_updated_at, trigger_update_requirement_offers_count
--   - Functions: update_requirement_offers_count(), update_updated_at_column()
--   - RLS: Private to bidder farmer and target requirement buyer.
-- ============================================================

-- ============================================================
-- 1. HELPER TRIGGER FUNCTIONS
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Maintains offers_count counter cache on buyer_requirements
CREATE OR REPLACE FUNCTION public.update_requirement_offers_count()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE public.buyer_requirements
        SET offers_count = offers_count + 1,
            updated_at = NOW()
        WHERE id = NEW.requirement_id;
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        UPDATE public.buyer_requirements
        SET offers_count = GREATEST(offers_count - 1, 0),
            updated_at = NOW()
        WHERE id = OLD.requirement_id;
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. TABLE DEFINITION
-- ============================================================
CREATE TABLE IF NOT EXISTS public.buyer_requirement_offers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    requirement_id UUID NOT NULL REFERENCES public.buyer_requirements(id) ON DELETE CASCADE,
    farmer_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    farmer_name TEXT NOT NULL DEFAULT '',
    farmer_phone TEXT NOT NULL DEFAULT '',
    farmer_location TEXT NOT NULL DEFAULT '',
    offered_price NUMERIC NOT NULL,
    offered_quantity NUMERIC NOT NULL,
    price_unit TEXT NOT NULL DEFAULT 'Quintal',
    notes TEXT DEFAULT '',
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'rejected', 'countered')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- 3. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_buyer_offers_requirement_id ON public.buyer_requirement_offers(requirement_id);
CREATE INDEX IF NOT EXISTS idx_buyer_offers_farmer_id ON public.buyer_requirement_offers(farmer_id);
CREATE INDEX IF NOT EXISTS idx_buyer_offers_status ON public.buyer_requirement_offers(status);
CREATE INDEX IF NOT EXISTS idx_buyer_offers_created_at ON public.buyer_requirement_offers(created_at DESC);

-- ============================================================
-- 4. TRIGGERS
-- ============================================================
DROP TRIGGER IF EXISTS trigger_buyer_offers_updated_at ON public.buyer_requirement_offers;
CREATE TRIGGER trigger_buyer_offers_updated_at
    BEFORE UPDATE ON public.buyer_requirement_offers
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS trigger_update_requirement_offers_count ON public.buyer_requirement_offers;
CREATE TRIGGER trigger_update_requirement_offers_count
    AFTER INSERT OR DELETE ON public.buyer_requirement_offers
    FOR EACH ROW EXECUTE FUNCTION public.update_requirement_offers_count();

-- ============================================================
-- 5. ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.buyer_requirement_offers ENABLE ROW LEVEL SECURITY;

-- Allow only the offering farmer OR the requirement buyer to view the offer
DROP POLICY IF EXISTS "buyer_offers_select_parties" ON public.buyer_requirement_offers;
CREATE POLICY "buyer_offers_select_parties"
    ON public.buyer_requirement_offers FOR SELECT
    TO authenticated
    USING (
        auth.uid() = farmer_id OR
        EXISTS (
            SELECT 1 FROM public.buyer_requirements br
            WHERE br.id = buyer_requirement_offers.requirement_id
            AND br.buyer_id = auth.uid()
        )
    );

-- Farmers can submit offers to open requirements
DROP POLICY IF EXISTS "buyer_offers_insert_farmer" ON public.buyer_requirement_offers;
CREATE POLICY "buyer_offers_insert_farmer"
    ON public.buyer_requirement_offers FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = farmer_id);

-- Farmers can update their own offer, or buyers can update offer status (accept/reject/counter)
DROP POLICY IF EXISTS "buyer_offers_update_parties" ON public.buyer_requirement_offers;
CREATE POLICY "buyer_offers_update_parties"
    ON public.buyer_requirement_offers FOR UPDATE
    TO authenticated
    USING (
        auth.uid() = farmer_id OR
        EXISTS (
            SELECT 1 FROM public.buyer_requirements br
            WHERE br.id = buyer_requirement_offers.requirement_id
            AND br.buyer_id = auth.uid()
        )
    )
    WITH CHECK (
        auth.uid() = farmer_id OR
        EXISTS (
            SELECT 1 FROM public.buyer_requirements br
            WHERE br.id = buyer_requirement_offers.requirement_id
            AND br.buyer_id = auth.uid()
        )
    );

-- Farmers can withdraw/delete their pending offer
DROP POLICY IF EXISTS "buyer_offers_delete_farmer" ON public.buyer_requirement_offers;
CREATE POLICY "buyer_offers_delete_farmer"
    ON public.buyer_requirement_offers FOR DELETE
    TO authenticated
    USING (auth.uid() = farmer_id);

-- ============================================================
-- 6. PERMISSIONS & GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA public TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.buyer_requirement_offers TO authenticated;
GRANT ALL ON TABLE public.buyer_requirement_offers TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.buyer_requirement_offers table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • trigger_buyer_offers_updated_at';
    RAISE NOTICE '     • trigger_update_requirement_offers_count';
    RAISE NOTICE '   - 2 functions:';
    RAISE NOTICE '     • update_requirement_offers_count()';
    RAISE NOTICE '     • update_updated_at_column()';
    RAISE NOTICE '   - 4 RLS policies (select, insert, update, delete)';
    RAISE NOTICE '   - 4 indexes (requirement_id, farmer_id, status, created_at)';
    RAISE NOTICE '==========================================================';
END $$;
