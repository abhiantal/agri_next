-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/bucket_billing.sql
-- MODULE: Personal Ambitions / Bucket List Billing Guard
-- TIERS: Free: max 1 active, Pro: max 3 active, Ultimate+: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Index for high-performance active bucket list counting
CREATE INDEX IF NOT EXISTS idx_bucket_models_user_active
    ON public.bucket_models(user_id)
    WHERE (metadata->>'status' NOT IN ('completed', 'cancelled') OR metadata->>'status' IS NULL);

-- ============================================================
-- FUNCTION: internal.fn_guard_bucket_model_billing()
-- Enforces subscription quotas on bucket list creation & updates
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_bucket_model_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT;
    v_active_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- Completed or cancelled bucket models never count against active limit
    IF NEW.metadata->>'status' IN ('completed', 'cancelled') THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    -- Count active bucket models excluding the record currently being inserted or upserted
    SELECT COUNT(*) INTO v_active_count
    FROM public.bucket_models
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND (metadata->>'status' NOT IN ('completed', 'cancelled') OR metadata->>'status' IS NULL);

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 active bucket list. Upgrade to Pro for 3, or Ultimate for unlimited lifetime ambitions.';
    ELSIF v_tier = 'pro' AND v_active_count >= 3 THEN
        RAISE EXCEPTION 'Pro plan allows up to 3 active bucket lists. Upgrade to Ultimate for unlimited lifetime bucket lists.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_bucket_model_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_bucket_model_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_bucket_model_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_bucket_model_billing ON public.bucket_models;
CREATE TRIGGER trg_guard_bucket_model_billing
    BEFORE INSERT ON public.bucket_models
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_bucket_model_billing();
