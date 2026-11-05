-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/long_goal_billing.sql
-- MODULE: Long-Term Goals Billing Guard
-- TIERS: Free: max 1 active, Pro: max 2 active, Ultimate+: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Index for high-performance active long goal counting
CREATE INDEX IF NOT EXISTS idx_long_goals_user_active
    ON public.long_goals(user_id)
    WHERE (indicators->>'status' NOT IN ('completed', 'cancelled') OR indicators->>'status' IS NULL);

-- ============================================================
-- FUNCTION: internal.fn_guard_long_goal_billing()
-- Enforces long-term goal quotas per subscription tier
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_long_goal_billing()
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

    -- Completed or cancelled long goals never count against active limit
    IF NEW.indicators->>'status' IN ('completed', 'cancelled') THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    -- Count active long goals excluding the record currently being inserted or upserted
    SELECT COUNT(*) INTO v_active_count
    FROM public.long_goals
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND (indicators->>'status' NOT IN ('completed', 'cancelled') OR indicators->>'status' IS NULL);

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 active long-term goal. Upgrade to Pro for 2 goals, or Ultimate for unlimited milestones.';
    ELSIF v_tier = 'pro' AND v_active_count >= 2 THEN
        RAISE EXCEPTION 'Pro plan allows up to 2 active long goals. Upgrade to Ultimate for unlimited long-term vision tracking.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_long_goal_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_long_goal_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_long_goal_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_long_goal_billing ON public.long_goals;
CREATE TRIGGER trg_guard_long_goal_billing
    BEFORE INSERT ON public.long_goals
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_long_goal_billing();
