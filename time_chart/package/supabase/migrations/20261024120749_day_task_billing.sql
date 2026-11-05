-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/day_task_billing.sql
-- MODULE: Daily Tasks Billing Guard
-- TIERS: Free: max 10 tasks/week, Pro+: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Index for weekly task count queries
CREATE INDEX IF NOT EXISTS idx_day_tasks_user_week
    ON public.day_tasks(user_id, created_at DESC);

-- ============================================================
-- FUNCTION: internal.fn_guard_day_task_billing()
-- Enforces weekly free cap of 10 tasks
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_day_task_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT;
    v_tasks_this_week INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- If this task already exists in the database, this is an upsert/update, not creating a new task
    IF EXISTS (SELECT 1 FROM public.day_tasks WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier = 'free' THEN
        SELECT COUNT(*) INTO v_tasks_this_week
        FROM public.day_tasks
        WHERE user_id = NEW.user_id
          AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
          AND created_at >= date_trunc('week', NOW());

        IF v_tasks_this_week >= 10 THEN
            RAISE EXCEPTION 'You have reached the Free limit of 10 tasks this week. Upgrade to Pro for unlimited daily task planning.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_day_task_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_day_task_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_day_task_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_day_task_billing ON public.day_tasks;
CREATE TRIGGER trg_guard_day_task_billing
    BEFORE INSERT ON public.day_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_day_task_billing();
