-- ============================================================
-- 📁 FILE: subscription_helpers_sql/system/subscription_tier_resolver.sql
-- MODULE: Central Subscription Tier Resolver
-- Connects directly with Razorpay provisioning & user_profiles
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- FUNCTION: internal.fn_get_user_active_tier(p_user_id UUID)
-- Resolves the effective subscription tier for any user:
-- 'free', 'pro', 'ultimate', 'creator_vip', 'vip'
-- Automatically handles expired subscriptions and inactive statuses.
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_get_user_active_tier(p_user_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_tier TEXT := 'free';
    v_status TEXT := 'active';
    v_expires_at TIMESTAMPTZ;
BEGIN
    SELECT 
        COALESCE(subscription_tier, 'free'),
        COALESCE(subscription_status, 'active'),
        subscription_expires_at
    INTO v_tier, v_status, v_expires_at
    FROM public.user_profiles
    WHERE user_id = p_user_id
    LIMIT 1;

    v_tier := COALESCE(v_tier, 'free');

    -- Auto-fallback to free if subscription has expired
    IF v_expires_at IS NOT NULL AND v_expires_at < NOW() THEN
        v_tier := 'free';
    END IF;

    -- Auto-fallback if subscription status is not active or lifetime
    IF v_status NOT IN ('active', 'lifetime') THEN
        v_tier := 'free';
    END IF;

    RETURN v_tier;
EXCEPTION WHEN OTHERS THEN
    RETURN 'free';
END;
$$;

ALTER FUNCTION internal.fn_get_user_active_tier(UUID) OWNER TO postgres;
REVOKE EXECUTE ON FUNCTION internal.fn_get_user_active_tier(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_get_user_active_tier(UUID) TO postgres, service_role, authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ subscription tier resolver (internal.fn_get_user_active_tier) ready';
END $$;
