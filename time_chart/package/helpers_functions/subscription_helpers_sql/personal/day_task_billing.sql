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
-- Purpose : Server-side Free tier quota guard (max 10 day_tasks per week).
-- Params  : Trigger NEW/OLD row on public.day_tasks (BEFORE INSERT).
-- Returns : TRIGGER (NEW row if allowed; raises exception on quota exceed).
-- Effects : Blocks excess Free-tier inserts without blocking updates/upserts.
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_day_task_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_tier TEXT;
    v_tz TEXT;
    v_week_start TIMESTAMPTZ;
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
        v_tz := COALESCE(NULLIF(internal.fn_get_user_tz(NEW.user_id), ''), 'UTC');
        v_week_start := date_trunc('week', NOW() AT TIME ZONE v_tz) AT TIME ZONE v_tz;

        SELECT COUNT(*) INTO v_tasks_this_week
        FROM public.day_tasks
        WHERE user_id = NEW.user_id
          AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
          AND created_at >= v_week_start;

        IF v_tasks_this_week >= 10 THEN
            RAISE EXCEPTION 'You have reached the Free limit of 10 tasks this week. Upgrade to Pro for unlimited daily task planning.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_day_task_billing() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_guard_day_task_billing() TO postgres, service_role;

-- ============================================================
-- TRIGGER: trg_guard_day_task_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_day_task_billing ON public.day_tasks;
CREATE TRIGGER trg_guard_day_task_billing
    BEFORE INSERT ON public.day_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_day_task_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ day task tier billing guard ready';
END $$;
