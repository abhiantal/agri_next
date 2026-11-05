-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/weekly_task_billing.sql
-- MODULE: Weekly Sprints Billing Guard
-- TIERS: Free: max 1 active, Pro: max 3 active, Ultimate+: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Index for high-performance active weekly sprint counting
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_user_active
    ON public.weekly_tasks(user_id)
    WHERE (indicators->>'status' NOT IN ('completed', 'cancelled') OR indicators->>'status' IS NULL);

-- ============================================================
-- FUNCTION: internal.fn_guard_weekly_task_billing()
-- Enforces weekly sprint limits, excluding expired timeline dates
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_weekly_task_billing()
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

    -- Completed or cancelled weekly tasks never count against active sprint limits
    IF NEW.indicators->>'status' IN ('completed', 'cancelled') THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    -- Count active tasks excluding the record currently being inserted or upserted
    -- and excluding past expired tasks whose timeline end_date has already elapsed
    SELECT COUNT(*) INTO v_active_count
    FROM public.weekly_tasks
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND (indicators->>'status' NOT IN ('completed', 'cancelled') OR indicators->>'status' IS NULL)
      AND (
          timeline->>'end_date' IS NULL 
          OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}')
          OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE
      );

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 active weekly task. Upgrade to Pro to run up to 3 weekly sprints, or Ultimate for unlimited.';
    ELSIF v_tier = 'pro' AND v_active_count >= 3 THEN
        RAISE EXCEPTION 'Pro plan allows up to 3 active weekly tasks. Upgrade to Ultimate for unlimited weekly planning.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_weekly_task_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_weekly_task_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_weekly_task_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_weekly_task_billing ON public.weekly_tasks;
CREATE TRIGGER trg_guard_weekly_task_billing
    BEFORE INSERT ON public.weekly_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_weekly_task_billing();
