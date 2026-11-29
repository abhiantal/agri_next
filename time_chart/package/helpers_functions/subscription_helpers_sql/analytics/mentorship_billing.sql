-- ============================================================
-- 📁 FILE: subscription_helpers_sql/analytics/mentorship_billing.sql
-- MODULE: Mentorship Connections Billing Guard
-- RULES:
--   Active Connections: Free: 2, Pro: 5, Ultimate: 10, VIP: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- FUNCTION: internal.fn_guard_mentorship_billing()
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_mentorship_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_initiator UUID := auth.uid();
    v_tier TEXT := 'free';
    v_status TEXT := 'active';
    v_expires_at TIMESTAMPTZ;
    v_is_lifetime BOOLEAN := FALSE;
    v_is_active BOOLEAN := FALSE;
    v_active_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR v_initiator IS NULL THEN
        RETURN NEW;
    END IF;

    -- If connection is not active or pending (e.g. cancelled, rejected, revoked), it never consumes slots
    IF NEW.access_status NOT IN ('active', 'pending') OR NEW.request_status NOT IN ('pending', 'approved') THEN
        RETURN NEW;
    END IF;

    -- If this connection already exists in the same active/pending state, allow without re-evaluating limits
    IF EXISTS (
        SELECT 1 FROM public.mentorship_connections m
        WHERE m.id = NEW.id
          AND m.access_status = NEW.access_status
          AND m.request_status = NEW.request_status
    ) THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        -- Only check if transitioning to active or approved
        IF NOT (
            (NEW.access_status IN ('active', 'pending') AND OLD.access_status NOT IN ('active', 'pending')) OR
            (NEW.request_status IN ('pending', 'approved') AND OLD.request_status NOT IN ('pending', 'approved'))
        ) THEN
            RETURN NEW;
        END IF;
    END IF;

    IF v_initiator != NEW.owner_id AND v_initiator != NEW.mentor_id THEN
        v_initiator := NEW.owner_id;
    END IF;

    -- Fetch initiator active tier using canonical multi-tier & pass helper
    v_tier := internal.fn_get_user_active_tier(v_initiator);

    -- Count existing active/pending connections (excluding current pair if re-requesting/updating)
    SELECT COUNT(*) INTO v_active_count
    FROM public.mentorship_connections
    WHERE (owner_id = v_initiator OR mentor_id = v_initiator)
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::uuid)
      AND NOT (owner_id = NEW.owner_id AND mentor_id = NEW.mentor_id)
      AND access_status IN ('active', 'pending')
      AND request_status IN ('pending', 'approved');

    IF v_tier = 'free' AND v_active_count >= 2 THEN
        RAISE EXCEPTION 'Free Starter accounts allow up to 2 mentorship connections. Upgrade to Pro for up to 5, Ultimate for 10, or VIP for unlimited.';
    END IF;

    IF v_tier = 'pro' AND v_active_count >= 5 THEN
        RAISE EXCEPTION 'Your Pro plan allows up to 5 mentorship connections. Upgrade to Ultimate for up to 10 or VIP for unlimited mentorship.';
    END IF;

    IF v_tier = 'ultimate' AND v_active_count >= 10 THEN
        RAISE EXCEPTION 'Your Ultimate plan allows up to 10 mentorship connections. Upgrade to VIP for unlimited mentorship.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_mentorship_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_mentorship_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_mentorship_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_mentorship_billing ON public.mentorship_connections;
CREATE TRIGGER trg_guard_mentorship_billing
    BEFORE INSERT OR UPDATE OF request_status, access_status ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_mentorship_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ mentorship tier billing guard ready';
END $$;
