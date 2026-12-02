-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/diary_billing.sql
-- MODULE: Personal Diary Billing Guard
-- TIERS: Free: Up to 15 entries per month, Pro+: Unlimited entries.
--        AI Insights & Reflection Questions are permitted on ALL tiers.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- FUNCTION: internal.fn_guard_diary_entry_billing()
-- Enforces monthly diary quotas
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_diary_entry_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_tier TEXT;
    v_entry_count INT := 0;
    v_tz TEXT;
    v_local_today DATE;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- If this diary entry already exists, it is an upsert/update, not creating a new entry
    IF EXISTS (SELECT 1 FROM public.diary_entries WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('pro', 'ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    v_tz := COALESCE(internal.fn_get_user_tz(NEW.user_id), 'UTC');
    v_local_today := (NOW() AT TIME ZONE v_tz)::DATE;

    SELECT COUNT(*) INTO v_entry_count
    FROM public.diary_entries
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND entry_date >= date_trunc('month', v_local_today)::DATE
      AND entry_date < (date_trunc('month', v_local_today) + INTERVAL '1 month')::DATE;

    IF v_tier = 'free' AND v_entry_count >= 15 THEN
        RAISE EXCEPTION 'Personal Diary limit reached: Free Starter accounts allow up to 15 diary entries per month. Upgrade to Pro for unlimited journaling.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_diary_entry_billing() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_guard_diary_entry_billing() TO postgres, service_role;

-- ============================================================
-- TRIGGER: trg_guard_diary_entry_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_diary_entry_billing ON public.diary_entries;
CREATE TRIGGER trg_guard_diary_entry_billing
    BEFORE INSERT ON public.diary_entries
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_diary_entry_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ diary tier billing guard ready';
END $$;
