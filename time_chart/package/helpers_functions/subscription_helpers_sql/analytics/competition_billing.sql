-- ============================================================
-- 📁 FILE: subscription_helpers_sql/analytics/competition_billing.sql
-- MODULE: Battle Challenges & Competitions Billing Guard
-- RULES:
--   Active Competitions: Free: 1, Pro: 3, Ultimate: Unlimited
--   Active Members: Free: 2 (1v1), Pro: 3, Ultimate/VIP: 5
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- FUNCTION: internal.fn_guard_battle_challenge_billing()
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_battle_challenge_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_user_id UUID := NEW.user_id;
    v_tier TEXT := 'free';
    v_status TEXT := 'active';
    v_expires_at TIMESTAMPTZ;
    v_is_lifetime BOOLEAN := FALSE;
    v_is_active BOOLEAN := FALSE;
    v_member_count INT := 0;
    v_active_count INT := 0;
BEGIN
    -- Skip check for background service_role or unauthenticated system calls
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- Completed or cancelled competitions never consume active competition slots
    IF NEW.status IN ('completed', 'cancelled') THEN
        RETURN NEW;
    END IF;

    -- If this is an UPDATE (or upsert of existing record with same status & members), allow without throwing
    IF TG_OP = 'UPDATE' THEN
        IF (OLD.title IS NOT DISTINCT FROM NEW.title) AND
           (OLD.status IS NOT DISTINCT FROM NEW.status) AND
           (OLD.member1_id IS NOT DISTINCT FROM NEW.member1_id) AND
           (OLD.member2_id IS NOT DISTINCT FROM NEW.member2_id) AND
           (OLD.member3_id IS NOT DISTINCT FROM NEW.member3_id) AND
           (OLD.member4_id IS NOT DISTINCT FROM NEW.member4_id) AND
           (OLD.member5_id IS NOT DISTINCT FROM NEW.member5_id) THEN
            RETURN NEW;
        END IF;
    END IF;

    -- If upserting an existing challenge where members and status did not change, allow immediately
    IF EXISTS (
        SELECT 1 FROM public.battle_challenges b
        WHERE b.id = NEW.id
          AND b.status = NEW.status
          AND b.member1_id IS NOT DISTINCT FROM NEW.member1_id
          AND b.member2_id IS NOT DISTINCT FROM NEW.member2_id
          AND b.member3_id IS NOT DISTINCT FROM NEW.member3_id
          AND b.member4_id IS NOT DISTINCT FROM NEW.member4_id
          AND b.member5_id IS NOT DISTINCT FROM NEW.member5_id
    ) THEN
        RETURN NEW;
    END IF;

    -- Fetch user's active tier using canonical multi-tier & pass helper
    v_tier := internal.fn_get_user_active_tier(v_user_id);

    -- Count existing active competitions created by the user
    SELECT COUNT(*) INTO v_active_count
    FROM public.battle_challenges
    WHERE user_id = v_user_id
      AND status NOT IN ('completed', 'cancelled')
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free Starter tier is limited to 1 active competition at a time. Upgrade to Pro for up to 3 competitions or Ultimate for unlimited.';
    END IF;

    IF v_tier = 'pro' AND v_active_count >= 3 THEN
        RAISE EXCEPTION 'Pro tier is limited to 3 active competitions at a time. Upgrade to Ultimate for unlimited competitions.';
    END IF;

    IF NEW.member1_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member2_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member3_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member4_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member5_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;

    IF v_tier = 'free' AND v_member_count > 1 THEN
        RAISE EXCEPTION 'Free Starter tier is limited to 2 active members (1-on-1 battle). Upgrade to Pro for up to 3 members or Ultimate for up to 5.';
    END IF;

    IF v_tier = 'pro' AND v_member_count > 2 THEN
        RAISE EXCEPTION 'Pro tier is limited to 3 active members. Upgrade to Ultimate or Creator VIP for up to 5 members.';
    END IF;

    IF (v_tier = 'ultimate' OR v_tier = 'creator_vip') AND v_member_count > 5 THEN
        RAISE EXCEPTION 'Competitions are limited to a maximum of 5 active competitors.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_battle_challenge_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_battle_challenge_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_battle_challenge_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_battle_challenge_billing ON public.battle_challenges;
CREATE TRIGGER trg_guard_battle_challenge_billing
    BEFORE INSERT OR UPDATE ON public.battle_challenges
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_battle_challenge_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ competition tier billing guard ready';
END $$;
