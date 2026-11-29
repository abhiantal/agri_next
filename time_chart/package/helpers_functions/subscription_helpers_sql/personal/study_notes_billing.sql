-- ============================================================
-- 📁 FILE: subscription_helpers_sql/personal/study_notes_billing.sql
-- MODULE: Academic StudyBook & Everyday Notebook Billing Guards
-- TIERS:
--   Study Subjects: Free: 1, Pro: 5, Ultimate+: Unlimited
--   Everyday Notes: Free: 15, Pro+: Unlimited
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Index for high-performance subject & note counting per user
CREATE INDEX IF NOT EXISTS idx_study_subjects_user_billing
    ON public.study_subjects(user_id);

CREATE INDEX IF NOT EXISTS idx_study_notes_user_type_billing
    ON public.study_notes(user_id, note_type);

-- ============================================================
-- FUNCTION: internal.fn_guard_study_subjects_billing()
-- Enforces curriculum subjects quotas on insert
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_study_subjects_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = internal, public, pg_temp
AS $$
DECLARE
    v_tier TEXT;
    v_subject_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    IF NEW.user_id IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Unauthorized: user_id mismatch';
    END IF;

    IF EXISTS (SELECT 1 FROM public.study_subjects WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    -- Ultimate and Creator VIP enjoy unlimited academic subjects
    IF v_tier IN ('ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    -- Count active subjects excluding current record
    SELECT COUNT(*) INTO v_subject_count
    FROM public.study_subjects
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

    IF v_tier = 'free' AND v_subject_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 academic subject. Upgrade to Pro for 5 subjects, or Ultimate for unlimited curricula.';
    ELSIF v_tier = 'pro' AND v_subject_count >= 5 THEN
        RAISE EXCEPTION 'Pro plan allows up to 5 academic subjects. Upgrade to Ultimate for unlimited academic curricula.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_study_subjects_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_study_subjects_billing() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_guard_study_subjects_billing ON public.study_subjects;
CREATE TRIGGER trg_guard_study_subjects_billing
    BEFORE INSERT ON public.study_subjects
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_study_subjects_billing();

-- ============================================================
-- FUNCTION: internal.fn_guard_study_notes_billing()
-- Enforces everyday notebook quota (Free: 15 notes)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_study_notes_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = internal, public, pg_temp
AS $$
DECLARE
    v_tier TEXT;
    v_notes_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    IF NEW.user_id IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Unauthorized: user_id mismatch';
    END IF;

    IF EXISTS (SELECT 1 FROM public.study_notes WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    -- Academic curriculum notes linked to a subject are governed by subject quotas
    IF NEW.subject_id IS NOT NULL THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('pro', 'ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    -- Count everyday notes for free tier
    SELECT COUNT(*) INTO v_notes_count
    FROM public.study_notes
    WHERE user_id = NEW.user_id
      AND subject_id IS NULL
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

    IF v_tier = 'free' AND v_notes_count >= 15 THEN
        RAISE EXCEPTION 'Free plan allows up to 15 everyday notes. Upgrade to Pro for unlimited notes, sketches, and checklists.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_study_notes_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_study_notes_billing() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_guard_study_notes_billing ON public.study_notes;
CREATE TRIGGER trg_guard_study_notes_billing
    BEFORE INSERT ON public.study_notes
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_study_notes_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ study notes tier billing guard ready';
END $$;
