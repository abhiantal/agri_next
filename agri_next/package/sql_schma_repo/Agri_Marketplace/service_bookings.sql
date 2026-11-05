-- ============================================================
-- 📅 AGRINEXT SQL SCHEMA: SERVICE BOOKINGS & RESERVATIONS
-- ============================================================
-- Description:
--   Manages farm equipment rentals and agricultural service bookings made
--   by farmers (e.g., booking a tractor or harvester for a specific date,
--   specifying acreage, notes, and tracking fulfillment status).
--
-- How It Is Used:
--   - Flutter screen: Service Details -> "Book Service" bottom sheet/screen.
--   - Farmers specify date, area/hours required, and contact details.
--   - Equipment owners receive booking alerts, confirm, complete, or reject.
--   - Automatically increments or decrements bookings_count on public.services.
--   - Enables two-way status updates between provider and farmer.
--
-- Structure:
--   - Table: public.service_bookings
--   - Triggers: trigger_service_bookings_updated_at, trigger_update_service_bookings_count
--   - Functions: update_updated_at_column(), update_service_bookings_count()
--   - RLS: Accessible only to booking farmer and service provider.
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

-- Bookings Count Counter Cache Trigger Function
CREATE OR REPLACE FUNCTION public.update_service_bookings_count()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE public.services
        SET bookings_count = bookings_count + 1,
            updated_at = NOW()
        WHERE id = NEW.service_id;
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        UPDATE public.services
        SET bookings_count = GREATEST(bookings_count - 1, 0),
            updated_at = NOW()
        WHERE id = OLD.service_id;
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. TABLE DEFINITION
-- ============================================================
CREATE TABLE IF NOT EXISTS public.service_bookings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    service_id UUID NOT NULL REFERENCES public.services(id) ON DELETE CASCADE,
    farmer_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    farmer_name TEXT NOT NULL DEFAULT '',
    farmer_phone TEXT NOT NULL DEFAULT '',
    farmer_location TEXT NOT NULL DEFAULT '',
    booking_date DATE NOT NULL DEFAULT CURRENT_DATE,
    area_or_hours NUMERIC NOT NULL DEFAULT 1.0,
    unit TEXT NOT NULL DEFAULT 'Acres',
    estimated_cost NUMERIC NOT NULL DEFAULT 0,
    notes TEXT DEFAULT '',
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'confirmed', 'completed', 'cancelled')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- 3. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_service_bookings_service_id ON public.service_bookings(service_id);
CREATE INDEX IF NOT EXISTS idx_service_bookings_farmer_id ON public.service_bookings(farmer_id);
CREATE INDEX IF NOT EXISTS idx_service_bookings_status ON public.service_bookings(status);
CREATE INDEX IF NOT EXISTS idx_service_bookings_date ON public.service_bookings(booking_date);
CREATE INDEX IF NOT EXISTS idx_service_bookings_created_at ON public.service_bookings(created_at DESC);

-- ============================================================
-- 4. TRIGGERS
-- ============================================================
DROP TRIGGER IF EXISTS trigger_service_bookings_updated_at ON public.service_bookings;
CREATE TRIGGER trigger_service_bookings_updated_at
    BEFORE UPDATE ON public.service_bookings
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

DROP TRIGGER IF EXISTS trigger_update_service_bookings_count ON public.service_bookings;
CREATE TRIGGER trigger_update_service_bookings_count
    AFTER INSERT OR DELETE ON public.service_bookings
    FOR EACH ROW EXECUTE FUNCTION public.update_service_bookings_count();

-- ============================================================
-- 5. ROW LEVEL SECURITY (RLS) POLICIES
-- ============================================================
ALTER TABLE public.service_bookings ENABLE ROW LEVEL SECURITY;

-- Farmers can view their own bookings, and providers can view bookings for their services
DROP POLICY IF EXISTS "View bookings for service owners and clients" ON public.service_bookings;
CREATE POLICY "View bookings for service owners and clients"
    ON public.service_bookings FOR SELECT
    TO authenticated
    USING (
        auth.uid() = farmer_id OR
        EXISTS (
            SELECT 1 FROM public.services s
            WHERE s.id = service_bookings.service_id
            AND s.provider_id = auth.uid()
        )
    );

-- Farmers can create bookings
DROP POLICY IF EXISTS "Farmers can insert bookings" ON public.service_bookings;
CREATE POLICY "Farmers can insert bookings"
    ON public.service_bookings FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = farmer_id);

-- Service owners and farmers can update booking status
DROP POLICY IF EXISTS "Service owners and clients can update bookings" ON public.service_bookings;
CREATE POLICY "Service owners and clients can update bookings"
    ON public.service_bookings FOR UPDATE
    TO authenticated
    USING (
        auth.uid() = farmer_id OR
        EXISTS (
            SELECT 1 FROM public.services s
            WHERE s.id = service_bookings.service_id
            AND s.provider_id = auth.uid()
        )
    )
    WITH CHECK (
        auth.uid() = farmer_id OR
        EXISTS (
            SELECT 1 FROM public.services s
            WHERE s.id = service_bookings.service_id
            AND s.provider_id = auth.uid()
        )
    );

-- Service owners and farmers can delete bookings
DROP POLICY IF EXISTS "Service owners and clients can delete bookings" ON public.service_bookings;
CREATE POLICY "Service owners and clients can delete bookings"
    ON public.service_bookings FOR DELETE
    TO authenticated
    USING (
        auth.uid() = farmer_id OR
        EXISTS (
            SELECT 1 FROM public.services s
            WHERE s.id = service_bookings.service_id
            AND s.provider_id = auth.uid()
        )
    );

-- ============================================================
-- 6. PERMISSIONS & GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA public TO authenticated, service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.service_bookings TO authenticated;
GRANT ALL ON TABLE public.service_bookings TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.service_bookings table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • trigger_service_bookings_updated_at';
    RAISE NOTICE '     • trigger_update_service_bookings_count';
    RAISE NOTICE '   - 2 functions:';
    RAISE NOTICE '     • update_updated_at_column()';
    RAISE NOTICE '     • update_service_bookings_count()';
    RAISE NOTICE '   - 4 RLS policies (select, insert, update, delete)';
    RAISE NOTICE '   - 5 indexes (service_id, farmer_id, status, date, created_at)';
    RAISE NOTICE '==========================================================';
END $$;
