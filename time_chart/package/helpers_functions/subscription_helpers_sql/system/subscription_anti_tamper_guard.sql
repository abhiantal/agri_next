-- ============================================================
-- FILE: subscription_helpers_sql/system/subscription_anti_tamper_guard.sql
-- MODULE: Anti-Tamper Profile & Tier Integrity Guard
-- Purpose: Prevents authenticated/anon clients from directly spoofing or
-- modifying protected subscription, badge, leaderboard score, or social stats
-- columns on public.user_profiles via direct Supabase table writes.
-- Only service_role, postgres/supabase_admin, and postgres-owned SECURITY
-- DEFINER triggers/RPCs may mutate these protected columns.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. TIER RANK HELPER: internal.fn_subscription_tier_rank(TEXT)
-- Canonical rank ordering: free(0) < pro(1) < ultimate(2) < creator_vip(3)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_subscription_tier_rank(p_tier TEXT)
RETURNS INT
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT CASE LOWER(COALESCE(TRIM(p_tier), 'free'))
        WHEN 'creator_vip' THEN 3
        WHEN 'vip'         THEN 3
        WHEN 'elite'       THEN 3
        WHEN 'ultimate'    THEN 2
        WHEN 'squad'       THEN 2
        WHEN 'pro'         THEN 1
        ELSE 0
    END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_subscription_tier_rank(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_subscription_tier_rank(TEXT) TO postgres, service_role, authenticated;

-- ============================================================
-- 2. BEFORE INSERT/UPDATE GUARD ON public.user_profiles
-- IMPORTANT: Kept SECURITY INVOKER so current_user reflects whether the
-- statement comes directly from an authenticated/anon PostgREST caller
-- versus a postgres-owned SECURITY DEFINER RPC or service_role backend.
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_user_profile_protected_fields()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
    v_claim_role TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
BEGIN
    IF v_claim_role = 'service_role'
       OR current_user IN ('postgres', 'supabase_admin', 'service_role')
       OR session_user IN ('postgres', 'supabase_admin') THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'INSERT' THEN
        NEW.subscription_tier := 'free';
        NEW.subscription_expires_at := NULL;
        NEW.subscription_status := 'active';
        NEW.badge_type := 'none';
        NEW.score := 0;
        NEW.global_rank := 0;
        NEW.social_stats := '{"followers_count":0,"following_count":0,"posts_count":0,"competitions_count":0}'::jsonb;
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        IF NEW.user_id IS DISTINCT FROM OLD.user_id THEN
            RAISE EXCEPTION 'Unauthorized: user_id cannot be reassigned.';
        END IF;

        IF NEW.subscription_tier IS DISTINCT FROM OLD.subscription_tier
           OR NEW.subscription_expires_at IS DISTINCT FROM OLD.subscription_expires_at
           OR NEW.subscription_status IS DISTINCT FROM OLD.subscription_status
           OR NEW.badge_type IS DISTINCT FROM OLD.badge_type
           OR NEW.score IS DISTINCT FROM OLD.score
           OR NEW.global_rank IS DISTINCT FROM OLD.global_rank
           OR NEW.social_stats IS DISTINCT FROM OLD.social_stats THEN
            RAISE EXCEPTION 'Unauthorized: Protected subscription, badge, and leaderboard fields cannot be modified directly.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_user_profile_protected_fields() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_user_profile_protected_fields() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_guard_user_profile_protected_fields ON public.user_profiles;
CREATE TRIGGER trg_guard_user_profile_protected_fields
    BEFORE INSERT OR UPDATE ON public.user_profiles
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_user_profile_protected_fields();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ subscription_anti_tamper_guard (trg_guard_user_profile_protected_fields) active';
END $$;
