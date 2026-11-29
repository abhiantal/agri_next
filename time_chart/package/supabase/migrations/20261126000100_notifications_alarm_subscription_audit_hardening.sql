-- ============================================================================
-- MIGRATION: 20261126000100_notifications_alarm_subscription_audit_hardening.sql
-- Purpose  : Idempotent, non-destructive security, RLS, trigger, notification,
--            anti-tamper, gamified rewards, and Razorpay/squad billing hardening
--            for Notifications, Alarms, and Subscription modules:
--              1. Add internal.fn_subscription_tier_rank + anti-tamper trigger
--                 trg_guard_user_profile_protected_fields on public.user_profiles
--              2. Drop leaky cross-user RLS policies on payment_transactions,
--                 user_gamified_rewards, and user_profiles
--              3. Fix NULL-unsafe ownership checks in notifications & fcm_tokens RPCs
--              4. Harden fn_handle_successful_payment, fn_join_squad_by_code,
--                 fn_remove_squad_member, fn_is_user_in_any_squad, and add
--                 host-add RPC public.fn_add_squad_member(UUID, UUID)
--              5. Fix gamified_rewards weekly streak day counting, referral
--                 metadata preservation, and tier/expiry protection
--              6. Fix internal.fn_notify_subscription_expiries() (remove
--                 non-existent user_profiles.metadata reference), TZ-align limits,
--                 exclude ₹0 rewards from first-time pass checks, and add
--                 trg_notify_bucket_limit + trg_notify_social_post_limit
--              7. Harden post_billing.sql TZ alignment & boost expiry checks
--              8. Safe cron schedule guard checking Vault secret without literal JWT
-- Notes    : Zero tables, columns, or existing user data dropped/altered.
--            Does NOT store or overwrite any Vault secret literals.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================================
-- 2. SUBSCRIPTION TIER RANK & USER_PROFILES ANTI-TAMPER GUARD
-- ============================================================================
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

-- ============================================================================
-- 3. RLS LOCKDOWN ON PAYMENT_TRANSACTIONS, USER_GAMIFIED_REWARDS & FCM_TOKENS
-- ============================================================================
DROP POLICY IF EXISTS "Users can find active squad by invite code" ON public.payment_transactions;
DROP POLICY IF EXISTS "Users can insert own payment transactions" ON public.payment_transactions;
DROP POLICY IF EXISTS "Users can update own payment transactions" ON public.payment_transactions;
DROP POLICY IF EXISTS "Users can join active squad" ON public.payment_transactions;
DROP POLICY IF EXISTS "Squad owner can revert removed member subscription" ON public.user_profiles;

REVOKE ALL ON TABLE public.payment_transactions FROM PUBLIC, anon;
GRANT SELECT ON TABLE public.payment_transactions TO authenticated;
GRANT ALL ON TABLE public.payment_transactions TO service_role, postgres;

DROP POLICY IF EXISTS "Authenticated users can lookup referral rewards" ON public.user_gamified_rewards;
DROP POLICY IF EXISTS "Referral reward can upgrade referrer profile" ON public.user_profiles;

DROP POLICY IF EXISTS "fcm_tokens_all_own" ON public.fcm_tokens;
CREATE POLICY "fcm_tokens_all_own" ON public.fcm_tokens
    FOR ALL
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

-- ============================================================================
-- 4. FIX NULL-UNSAFE OWNERSHIP CHECKS IN NOTIFICATIONS & FCM_TOKENS RPCs
-- ============================================================================
CREATE OR REPLACE FUNCTION public.mark_notification_read(
    p_notification_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized: You can only mark your own notifications as read';
    END IF;

    UPDATE public.notifications
    SET is_read = TRUE, read_at = NOW(), updated_at = NOW()
    WHERE id = p_notification_id AND user_id = p_user_id;

    RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.mark_all_notifications_read(
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS INTEGER
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_count INTEGER;
BEGIN
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized: You can only mark your own notifications as read';
    END IF;

    UPDATE public.notifications
    SET is_read = TRUE, read_at = NOW(), updated_at = NOW()
    WHERE user_id = p_user_id AND (is_read = FALSE OR is_read IS NULL);

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_unread_notification_count(
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS INTEGER
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_count INTEGER;
BEGIN
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.notifications
    WHERE user_id = p_user_id AND (is_read = FALSE OR is_read IS NULL);

    RETURN v_count;
END;
$$;

CREATE OR REPLACE FUNCTION public.fn_delete_user_notification(
    p_user_id UUID,
    p_notification_id UUID
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized: You can only delete your own notifications';
    END IF;

    DELETE FROM public.notifications
    WHERE id = p_notification_id AND user_id = p_user_id;

    DELETE FROM public.notification_queue
    WHERE id = p_notification_id AND user_id = p_user_id;

    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.fn_delete_all_user_notifications(
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized: You can only delete your own notifications';
    END IF;

    DELETE FROM public.notifications
    WHERE user_id = p_user_id;

    DELETE FROM public.notification_queue
    WHERE user_id = p_user_id;

    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.upsert_fcm_token(
    p_user_id UUID,
    p_token TEXT,
    p_platform TEXT,
    p_device_info JSONB DEFAULT NULL,
    p_app_version TEXT DEFAULT NULL
)
RETURNS void
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    INSERT INTO public.fcm_tokens (user_id, token, platform, device_info, app_version, is_active)
    VALUES (p_user_id, p_token, p_platform, COALESCE(p_device_info, '{}'::jsonb), p_app_version, TRUE)
    ON CONFLICT (user_id, token)
    DO UPDATE SET
        platform = EXCLUDED.platform,
        device_info = EXCLUDED.device_info,
        app_version = EXCLUDED.app_version,
        is_active = TRUE,
        updated_at = NOW();
END;
$$;

CREATE OR REPLACE FUNCTION public.remove_fcm_token(
    p_user_id UUID,
    p_token TEXT DEFAULT NULL
)
RETURNS void
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_token IS NULL THEN
        UPDATE public.fcm_tokens SET is_active = FALSE, updated_at = NOW() WHERE user_id = p_user_id;
    ELSE
        UPDATE public.fcm_tokens SET is_active = FALSE, updated_at = NOW() WHERE user_id = p_user_id AND token = p_token;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.claim_fcm_token(p_token TEXT)
RETURNS void
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    UPDATE public.fcm_tokens
    SET is_active = FALSE, updated_at = NOW()
    WHERE token = p_token AND user_id != auth.uid();
END;
$$;

ALTER FUNCTION public.claim_fcm_token(TEXT) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.claim_fcm_token(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_fcm_token(TEXT) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.get_user_fcm_tokens(p_user_id UUID)
RETURNS TABLE (token TEXT, platform TEXT)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    SELECT ft.token, ft.platform
    FROM public.fcm_tokens ft
    WHERE ft.user_id = p_user_id AND ft.is_active = TRUE;
END;
$$;

-- ============================================================================
-- 5. SUBSCRIPTION PROVISIONING & SQUAD RPCs (INCLUDING HOST-ADD RPC)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.fn_handle_successful_payment()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_tier TEXT := 'pro';
    v_badge TEXT := 'bronze';
    v_duration INTERVAL := INTERVAL '30 days';
    v_expires_at TIMESTAMPTZ;
    v_existing_tier TEXT;
    v_existing_status TEXT;
    v_existing_expires TIMESTAMPTZ;
    v_existing_badge TEXT;
    v_target_tier TEXT;
    v_target_badge TEXT;
    v_target_expires TIMESTAMPTZ;
    v_owner_username TEXT := 'user';
    v_owner_display TEXT := 'Squad Host';
    v_owner_avatar TEXT;
    v_code TEXT;
    v_chars TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    v_meta JSONB;
BEGIN
    IF NEW.status = 'success' AND (OLD.status IS NULL OR OLD.status != 'success') THEN
        IF (COALESCE(current_setting('request.jwt.claim.role', true), auth.role(), '') IN ('authenticated', 'anon')
            AND current_user NOT IN ('postgres', 'supabase_admin')
            AND session_user NOT IN ('postgres', 'supabase_admin')) THEN
            RAISE EXCEPTION 'Access Denied: Payment success transitions can only be processed by the backend payment service.';
        END IF;

        CASE NEW.plan_id
            WHEN 'pass_24h' THEN v_tier := 'pro'; v_badge := 'bronze'; v_duration := INTERVAL '24 hours';
            WHEN 'pass_7d' THEN v_tier := 'pro'; v_badge := 'bronze'; v_duration := INTERVAL '7 days';
            WHEN 'streak_7d' THEN v_tier := 'pro'; v_badge := 'bronze'; v_duration := INTERVAL '15 days';
            WHEN 'referral_reward' THEN v_tier := 'pro'; v_badge := 'bronze'; v_duration := INTERVAL '30 days';
            WHEN 'pro' THEN
                v_tier := 'pro'; v_badge := 'bronze';
                v_duration := CASE WHEN NEW.billing_cycle = 'annual' THEN INTERVAL '365 days' ELSE INTERVAL '30 days' END;
            WHEN 'ultimate', 'study_squad' THEN
                v_tier := 'ultimate'; v_badge := 'gold_crown';
                v_duration := CASE WHEN NEW.billing_cycle = 'annual' THEN INTERVAL '365 days' ELSE INTERVAL '30 days' END;
            WHEN 'creator_vip' THEN
                v_tier := 'creator_vip'; v_badge := 'verified_check';
                v_duration := CASE WHEN NEW.billing_cycle = 'annual' THEN INTERVAL '365 days' ELSE INTERVAL '30 days' END;
            ELSE
                RETURN NEW;
        END CASE;

        v_expires_at := COALESCE(NULLIF(NEW.metadata->>'expires_at', '')::timestamptz, NOW() + v_duration);
        IF v_expires_at < NOW() + v_duration - INTERVAL '5 minutes' THEN
            v_expires_at := NOW() + v_duration;
        END IF;

        IF NEW.plan_type = 'study_squad' OR NEW.plan_id = 'study_squad' THEN
            SELECT username, display_name, profile_url
            INTO v_owner_username, v_owner_display, v_owner_avatar
            FROM public.user_profiles
            WHERE user_id = NEW.user_id;

            v_meta := COALESCE(NEW.metadata, '{}'::jsonb);

            IF v_meta->>'invite_code' IS NULL OR TRIM(v_meta->>'invite_code') = '' THEN
                v_code := '';
                FOR i IN 1..4 LOOP
                    v_code := v_code || SUBSTR(v_chars, FLOOR(RANDOM() * LENGTH(v_chars) + 1)::INT, 1);
                END LOOP;
                v_code := v_code || LPAD(FLOOR(RANDOM() * 100)::TEXT, 2, '0');
                v_meta := jsonb_set(v_meta, '{invite_code}', to_jsonb(v_code));
            END IF;

            v_meta := jsonb_set(v_meta, '{started_at}', to_jsonb(NOW()::text));
            v_meta := jsonb_set(v_meta, '{expires_at}', to_jsonb(v_expires_at::text));
            v_meta := jsonb_set(v_meta, '{billing_cycle}', to_jsonb(NEW.billing_cycle));
            NEW.metadata := v_meta;

            IF NEW.squad_members IS NULL OR jsonb_array_length(NEW.squad_members) = 0 THEN
                NEW.squad_members := jsonb_build_array(
                    jsonb_build_object(
                        'user_id', NEW.user_id::text,
                        'name', COALESCE(NEW.own_name, v_owner_display, 'Squad Host'),
                        'username', COALESCE(v_owner_username, 'user'),
                        'avatar_url', v_owner_avatar,
                        'is_owner', true,
                        'role', 'owner',
                        'joined_at', NOW()::text,
                        'slot_index', 0
                    )
                );
            END IF;
        END IF;

        SELECT subscription_tier, subscription_status, subscription_expires_at, badge_type
        INTO v_existing_tier, v_existing_status, v_existing_expires, v_existing_badge
        FROM public.user_profiles
        WHERE user_id = NEW.user_id
        FOR UPDATE;

        v_target_tier := v_tier;
        v_target_badge := v_badge;
        v_target_expires := v_expires_at;

        IF v_existing_status IN ('active', 'lifetime')
           AND (v_existing_expires IS NULL OR v_existing_expires > NOW()) THEN
            IF internal.fn_subscription_tier_rank(v_existing_tier) > internal.fn_subscription_tier_rank(v_tier) THEN
                v_target_tier := v_existing_tier;
                v_target_badge := COALESCE(NULLIF(v_existing_badge, ''), v_badge);
                v_target_expires := CASE WHEN v_existing_expires IS NULL THEN NULL ELSE GREATEST(v_existing_expires, v_expires_at) END;
            ELSIF internal.fn_subscription_tier_rank(v_existing_tier) = internal.fn_subscription_tier_rank(v_tier)
                  AND v_existing_expires IS NOT NULL THEN
                v_target_expires := GREATEST(v_existing_expires, v_expires_at);
            END IF;
        END IF;

        UPDATE public.user_profiles
        SET subscription_tier = v_target_tier,
            subscription_expires_at = v_target_expires,
            subscription_status = 'active',
            badge_type = v_target_badge,
            updated_at = NOW()
        WHERE user_id = NEW.user_id;
    END IF;

    RETURN NEW;
END;
$$;

ALTER FUNCTION public.fn_handle_successful_payment() OWNER TO postgres;

CREATE OR REPLACE FUNCTION internal.fn_join_squad_by_code(p_invite_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_caller_id UUID := auth.uid();
    v_clean_code TEXT;
    v_txn RECORD;
    v_caller_name TEXT;
    v_caller_username TEXT;
    v_caller_avatar TEXT;
    v_existing_tier TEXT;
    v_existing_status TEXT;
    v_existing_expires TIMESTAMPTZ;
    v_existing_badge TEXT;
    v_members JSONB;
    v_member_count INT;
    v_expires_at TIMESTAMPTZ;
    v_new_member JSONB;
BEGIN
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Authentication required');
    END IF;

    v_clean_code := UPPER(TRIM(REPLACE(REPLACE(p_invite_code, ' ', ''), '-', '')));
    IF LENGTH(v_clean_code) < 6 THEN
        RETURN jsonb_build_object('success', false, 'message', 'Please enter a valid 6-character squad code');
    END IF;

    SELECT * INTO v_txn
    FROM public.payment_transactions
    WHERE (plan_type = 'study_squad' OR plan_id = 'study_squad')
      AND status = 'success'
      AND UPPER(TRIM(COALESCE(metadata->>'invite_code', ''))) = v_clean_code
    ORDER BY created_at DESC
    LIMIT 1
    FOR UPDATE;

    IF v_txn.id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Invalid Squad Code. Please verify with the squad host.');
    END IF;

    v_expires_at := COALESCE(NULLIF(v_txn.metadata->>'expires_at', '')::timestamptz, v_txn.created_at + INTERVAL '30 days');
    IF v_expires_at < NOW() THEN
        RETURN jsonb_build_object('success', false, 'message', 'This Squad subscription plan has expired.');
    END IF;

    v_members := COALESCE(v_txn.squad_members, '[]'::jsonb);

    IF v_txn.user_id = v_caller_id THEN
        RETURN jsonb_build_object('success', false, 'message', 'You are already the host of this Squad.');
    END IF;

    IF v_members @> jsonb_build_array(jsonb_build_object('user_id', v_caller_id::text)) THEN
        RETURN jsonb_build_object('success', true, 'message', 'You are already a member of this Squad.');
    END IF;

    v_member_count := jsonb_array_length(v_members);
    IF v_member_count >= 4 THEN
        RETURN jsonb_build_object('success', false, 'message', 'This squad is already full (All 4 slots occupied).');
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.payment_transactions
        WHERE (plan_type = 'study_squad' OR plan_id = 'study_squad')
          AND status = 'success'
          AND (user_id = v_caller_id OR squad_members @> jsonb_build_array(jsonb_build_object('user_id', v_caller_id::text)))
          AND COALESCE(NULLIF(metadata->>'expires_at', '')::timestamptz, created_at + INTERVAL '30 days') > NOW()
    ) THEN
        RETURN jsonb_build_object('success', false, 'message', 'You are already part of an active Squad.');
    END IF;

    SELECT username, display_name, profile_url, subscription_tier, subscription_status, subscription_expires_at, badge_type
    INTO v_caller_username, v_caller_name, v_caller_avatar, v_existing_tier, v_existing_status, v_existing_expires, v_existing_badge
    FROM public.user_profiles
    WHERE user_id = v_caller_id
    FOR UPDATE;

    v_new_member := jsonb_build_object(
        'user_id', v_caller_id::text,
        'name', COALESCE(v_caller_name, 'Squad Member'),
        'username', COALESCE(v_caller_username, 'user'),
        'avatar_url', v_caller_avatar,
        'is_owner', false,
        'role', 'member',
        'joined_at', NOW()::text,
        'slot_index', v_member_count
    );

    UPDATE public.payment_transactions
    SET squad_members = COALESCE(squad_members, '[]'::jsonb) || jsonb_build_array(v_new_member),
        updated_at = NOW()
    WHERE id = v_txn.id;

    IF v_existing_status IN ('active', 'lifetime')
       AND (v_existing_expires IS NULL OR v_existing_expires > NOW())
       AND internal.fn_subscription_tier_rank(v_existing_tier) > 2 THEN
        UPDATE public.user_profiles
        SET subscription_expires_at = CASE WHEN v_existing_expires IS NULL THEN NULL ELSE GREATEST(v_existing_expires, v_expires_at) END,
            subscription_status = 'active',
            updated_at = NOW()
        WHERE user_id = v_caller_id;
    ELSE
        UPDATE public.user_profiles
        SET subscription_tier = 'ultimate',
            subscription_expires_at = CASE WHEN v_existing_status IN ('active', 'lifetime') AND v_existing_expires IS NOT NULL THEN GREATEST(v_existing_expires, v_expires_at) ELSE v_expires_at END,
            subscription_status = 'active',
            badge_type = 'gold_crown',
            updated_at = NOW()
        WHERE user_id = v_caller_id;
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'message', 'Welcome to the Squad! Full Ultimate Elite access is now active.',
        'squad_name', COALESCE(v_txn.own_name, 'Study Squad'),
        'expires_at', v_expires_at
    );
END;
$$;

ALTER FUNCTION internal.fn_join_squad_by_code(TEXT) OWNER TO postgres;
REVOKE ALL ON FUNCTION internal.fn_join_squad_by_code(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_join_squad_by_code(TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION internal.fn_add_squad_member(
    p_txn_id UUID,
    p_member_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_caller_id UUID := auth.uid();
    v_txn RECORD;
    v_members JSONB;
    v_member_count INT;
    v_expires_at TIMESTAMPTZ;
    v_member_username TEXT;
    v_member_name TEXT;
    v_member_avatar TEXT;
    v_existing_tier TEXT;
    v_existing_status TEXT;
    v_existing_expires TIMESTAMPTZ;
    v_existing_badge TEXT;
    v_new_member JSONB;
BEGIN
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Authentication required');
    END IF;

    IF p_txn_id IS NULL OR p_member_user_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Squad transaction and target user are required');
    END IF;

    IF p_member_user_id = v_caller_id THEN
        RETURN jsonb_build_object('success', false, 'message', 'You are already the host of this Squad.');
    END IF;

    SELECT * INTO v_txn
    FROM public.payment_transactions
    WHERE id = p_txn_id
      AND (plan_type = 'study_squad' OR plan_id = 'study_squad')
      AND status = 'success'
    FOR UPDATE;

    IF v_txn.id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Active Squad subscription not found');
    END IF;

    IF v_txn.user_id != v_caller_id THEN
        RETURN jsonb_build_object('success', false, 'message', 'Only the Squad Owner can add members');
    END IF;

    v_expires_at := COALESCE(NULLIF(v_txn.metadata->>'expires_at', '')::timestamptz, v_txn.created_at + INTERVAL '30 days');
    IF v_expires_at < NOW() THEN
        RETURN jsonb_build_object('success', false, 'message', 'This Squad subscription plan has expired.');
    END IF;

    v_members := COALESCE(v_txn.squad_members, '[]'::jsonb);

    IF v_members @> jsonb_build_array(jsonb_build_object('user_id', p_member_user_id::text)) THEN
        RETURN jsonb_build_object('success', true, 'message', 'User is already a member of this Squad.');
    END IF;

    v_member_count := jsonb_array_length(v_members);
    IF v_member_count >= 4 THEN
        RETURN jsonb_build_object('success', false, 'message', 'Your squad is already full (All 4 slots occupied).');
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.payment_transactions
        WHERE (plan_type = 'study_squad' OR plan_id = 'study_squad')
          AND status = 'success'
          AND id != v_txn.id
          AND (user_id = p_member_user_id OR squad_members @> jsonb_build_array(jsonb_build_object('user_id', p_member_user_id::text)))
          AND COALESCE(NULLIF(metadata->>'expires_at', '')::timestamptz, created_at + INTERVAL '30 days') > NOW()
    ) THEN
        RETURN jsonb_build_object('success', false, 'message', 'This user already belongs to another active Squad.');
    END IF;

    SELECT username, display_name, profile_url, subscription_tier, subscription_status, subscription_expires_at, badge_type
    INTO v_member_username, v_member_name, v_member_avatar, v_existing_tier, v_existing_status, v_existing_expires, v_existing_badge
    FROM public.user_profiles
    WHERE user_id = p_member_user_id
    FOR UPDATE;

    IF v_member_username IS NULL AND v_member_name IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Target user profile not found.');
    END IF;

    v_new_member := jsonb_build_object(
        'user_id', p_member_user_id::text,
        'name', COALESCE(v_member_name, 'Squad Member'),
        'username', COALESCE(v_member_username, 'user'),
        'avatar_url', v_member_avatar,
        'is_owner', false,
        'role', 'member',
        'joined_at', NOW()::text,
        'slot_index', v_member_count
    );

    UPDATE public.payment_transactions
    SET squad_members = COALESCE(squad_members, '[]'::jsonb) || jsonb_build_array(v_new_member),
        updated_at = NOW()
    WHERE id = v_txn.id;

    IF v_existing_status IN ('active', 'lifetime')
       AND (v_existing_expires IS NULL OR v_existing_expires > NOW())
       AND internal.fn_subscription_tier_rank(v_existing_tier) > 2 THEN
        UPDATE public.user_profiles
        SET subscription_expires_at = CASE WHEN v_existing_expires IS NULL THEN NULL ELSE GREATEST(v_existing_expires, v_expires_at) END,
            subscription_status = 'active',
            updated_at = NOW()
        WHERE user_id = p_member_user_id;
    ELSE
        UPDATE public.user_profiles
        SET subscription_tier = 'ultimate',
            subscription_expires_at = CASE WHEN v_existing_status IN ('active', 'lifetime') AND v_existing_expires IS NOT NULL THEN GREATEST(v_existing_expires, v_expires_at) ELSE v_expires_at END,
            subscription_status = 'active',
            badge_type = 'gold_crown',
            updated_at = NOW()
        WHERE user_id = p_member_user_id;
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'message', 'Member added to your Squad! Ultimate Elite access unlocked.',
        'member', v_new_member,
        'slots_used', v_member_count + 1,
        'slots_max', 4,
        'squad_name', COALESCE(v_txn.own_name, 'Study Squad'),
        'expires_at', v_expires_at
    );
END;
$$;

ALTER FUNCTION internal.fn_add_squad_member(UUID, UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION internal.fn_add_squad_member(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_add_squad_member(UUID, UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.fn_add_squad_member(
    p_txn_id UUID,
    p_member_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    RETURN internal.fn_add_squad_member(p_txn_id, p_member_user_id);
END;
$$;

REVOKE ALL ON FUNCTION public.fn_add_squad_member(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_add_squad_member(UUID, UUID) TO authenticated;

CREATE OR REPLACE FUNCTION internal.fn_remove_squad_member(
    p_txn_id UUID,
    p_member_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_caller_id UUID := auth.uid();
    v_txn RECORD;
    v_updated_members JSONB := '[]'::jsonb;
    v_slot INT := 0;
    v_elem JSONB;
    v_own_paid RECORD;
    v_restore_tier TEXT;
    v_restore_badge TEXT;
    v_restore_expires TIMESTAMPTZ;
BEGIN
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Authentication required');
    END IF;

    SELECT * INTO v_txn FROM public.payment_transactions WHERE id = p_txn_id FOR UPDATE;
    IF v_txn.id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Transaction not found');
    END IF;

    IF v_txn.user_id != v_caller_id THEN
        RETURN jsonb_build_object('success', false, 'message', 'Only the Squad Owner can remove members');
    END IF;

    IF p_member_user_id = v_caller_id THEN
        RETURN jsonb_build_object('success', false, 'message', 'Cannot remove the squad owner');
    END IF;

    FOR v_elem IN SELECT * FROM jsonb_array_elements(COALESCE(v_txn.squad_members, '[]'::jsonb))
    LOOP
        IF (v_elem->>'user_id')::uuid != p_member_user_id THEN
            v_elem := jsonb_set(v_elem, '{slot_index}', to_jsonb(v_slot));
            v_updated_members := v_updated_members || jsonb_build_array(v_elem);
            v_slot := v_slot + 1;
        END IF;
    END LOOP;

    UPDATE public.payment_transactions
    SET squad_members = v_updated_members,
        updated_at = NOW()
    WHERE id = p_txn_id;

    SELECT plan_id,
           COALESCE(NULLIF(metadata->>'expires_at', '')::timestamptz, created_at + INTERVAL '30 days') AS exp_at
    INTO v_own_paid
    FROM public.payment_transactions
    WHERE user_id = p_member_user_id
      AND status = 'success'
      AND id != p_txn_id
      AND plan_id IN ('pro', 'ultimate', 'creator_vip', 'pass_24h', 'pass_7d', 'streak_7d', 'referral_reward')
      AND COALESCE(NULLIF(metadata->>'expires_at', '')::timestamptz, created_at + INTERVAL '30 days') > NOW()
    ORDER BY internal.fn_subscription_tier_rank(
        CASE plan_id WHEN 'creator_vip' THEN 'creator_vip' WHEN 'ultimate' THEN 'ultimate' ELSE 'pro' END
    ) DESC,
    COALESCE(NULLIF(metadata->>'expires_at', '')::timestamptz, created_at + INTERVAL '30 days') DESC
    LIMIT 1;

    IF v_own_paid.plan_id IS NOT NULL THEN
        v_restore_tier := CASE v_own_paid.plan_id WHEN 'creator_vip' THEN 'creator_vip' WHEN 'ultimate' THEN 'ultimate' ELSE 'pro' END;
        v_restore_badge := CASE v_own_paid.plan_id WHEN 'creator_vip' THEN 'verified_check' WHEN 'ultimate' THEN 'gold_crown' ELSE 'bronze' END;
        v_restore_expires := v_own_paid.exp_at;

        UPDATE public.user_profiles
        SET subscription_tier = v_restore_tier,
            subscription_expires_at = v_restore_expires,
            subscription_status = 'active',
            badge_type = v_restore_badge,
            updated_at = NOW()
        WHERE user_id = p_member_user_id;
    ELSE
        UPDATE public.user_profiles
        SET subscription_tier = 'free',
            subscription_expires_at = NULL,
            subscription_status = 'inactive',
            badge_type = 'none',
            updated_at = NOW()
        WHERE user_id = p_member_user_id;
    END IF;

    RETURN jsonb_build_object('success', true, 'message', 'Member removed successfully');
END;
$$;

ALTER FUNCTION internal.fn_remove_squad_member(UUID, UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION internal.fn_remove_squad_member(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_remove_squad_member(UUID, UUID) TO authenticated;

CREATE OR REPLACE FUNCTION internal.fn_regenerate_squad_code(
    p_txn_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_caller_id UUID := auth.uid();
    v_txn RECORD;
    v_chars TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    v_new_code TEXT := '';
    v_meta JSONB;
BEGIN
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Authentication required');
    END IF;

    SELECT * INTO v_txn
    FROM public.payment_transactions
    WHERE id = p_txn_id
      AND user_id = v_caller_id
      AND (plan_type = 'study_squad' OR plan_id = 'study_squad')
      AND status = 'success'
    FOR UPDATE;

    IF v_txn.id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Only the Squad Owner can regenerate the invite code.');
    END IF;

    FOR i IN 1..4 LOOP
        v_new_code := v_new_code || SUBSTR(v_chars, FLOOR(RANDOM() * LENGTH(v_chars) + 1)::INT, 1);
    END LOOP;
    v_new_code := v_new_code || LPAD(FLOOR(RANDOM() * 100)::TEXT, 2, '0');

    v_meta := jsonb_set(COALESCE(v_txn.metadata, '{}'::jsonb), '{invite_code}', to_jsonb(v_new_code));

    UPDATE public.payment_transactions
    SET metadata = v_meta,
        updated_at = NOW()
    WHERE id = v_txn.id;

    RETURN jsonb_build_object('success', true, 'invite_code', v_new_code);
END;
$$;

ALTER FUNCTION internal.fn_regenerate_squad_code(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION internal.fn_regenerate_squad_code(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_regenerate_squad_code(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.fn_regenerate_squad_code(
    p_txn_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    RETURN internal.fn_regenerate_squad_code(p_txn_id);
END;
$$;

REVOKE ALL ON FUNCTION public.fn_regenerate_squad_code(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_regenerate_squad_code(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.fn_is_user_in_any_squad(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_caller_id UUID := auth.uid();
    v_txn RECORD;
    v_expires_at TIMESTAMPTZ;
BEGIN
    IF v_caller_id IS NULL THEN
        RETURN jsonb_build_object('is_in_squad', false, 'error', 'Authentication required');
    END IF;

    IF p_user_id IS NULL THEN
        RETURN jsonb_build_object('is_in_squad', false, 'is_owner', false, 'squad_name', NULL, 'squad_id', NULL);
    END IF;

    SELECT id, own_name, user_id, metadata, created_at INTO v_txn
    FROM public.payment_transactions
    WHERE (plan_type = 'study_squad' OR plan_id = 'study_squad')
      AND status = 'success'
      AND (user_id = p_user_id OR squad_members @> jsonb_build_array(jsonb_build_object('user_id', p_user_id::text)))
    ORDER BY created_at DESC
    LIMIT 1;

    IF v_txn.id IS NOT NULL THEN
        v_expires_at := COALESCE(NULLIF(v_txn.metadata->>'expires_at', '')::timestamptz, v_txn.created_at + INTERVAL '30 days');
        IF v_expires_at > NOW() THEN
            IF v_caller_id = p_user_id THEN
                RETURN jsonb_build_object('is_in_squad', true, 'is_owner', v_txn.user_id = p_user_id, 'squad_name', COALESCE(v_txn.own_name, 'Squad'), 'squad_id', v_txn.id);
            ELSE
                RETURN jsonb_build_object('is_in_squad', true, 'is_owner', false, 'squad_name', NULL, 'squad_id', NULL);
            END IF;
        END IF;
    END IF;

    RETURN jsonb_build_object('is_in_squad', false, 'is_owner', false, 'squad_name', NULL, 'squad_id', NULL);
END;
$$;

ALTER FUNCTION public.fn_is_user_in_any_squad(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.fn_is_user_in_any_squad(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_is_user_in_any_squad(UUID) TO authenticated;

-- ============================================================================
-- 6. GAMIFIED REWARDS HARDENING (WEEKLY DAYS, REFERRAL USERNAME & TIER SAFE)
-- ============================================================================
CREATE OR REPLACE FUNCTION internal.fn_apply_referral_code(p_referral_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_referee_id UUID := auth.uid();
    v_referee_username TEXT;
    v_referee_display TEXT;
    v_referee_avatar TEXT;
    v_referrer_id UUID;
    v_referrer_username TEXT;
    v_referrer_name TEXT;
    v_referrer_code TEXT;
    v_clean_code TEXT;
    v_ref_row RECORD;
    v_meta JSONB;
    v_referred_list JSONB;
    v_total INT;
    v_needed INT;
    v_unlocked INT;
    v_new_referee JSONB;
    v_existing_tier TEXT;
    v_existing_status TEXT;
    v_existing_expires TIMESTAMPTZ;
    v_existing_badge TEXT;
    v_reward_expiry TIMESTAMPTZ;
    v_target_tier TEXT;
    v_target_badge TEXT;
    v_target_expires TIMESTAMPTZ;
BEGIN
    IF v_referee_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Authentication required');
    END IF;

    v_clean_code := UPPER(TRIM(COALESCE(p_referral_code, '')));
    IF v_clean_code = '' THEN
        RETURN jsonb_build_object('success', false, 'error', 'Referral code cannot be empty');
    END IF;

    SELECT username, display_name, profile_url
    INTO v_referee_username, v_referee_display, v_referee_avatar
    FROM public.user_profiles
    WHERE user_id = v_referee_id
    LIMIT 1;

    SELECT user_id, UPPER(NULLIF(TRIM(metadata->>'referral_code'), ''))
    INTO v_referrer_id, v_referrer_code
    FROM public.user_gamified_rewards
    WHERE pro_type = 'Referral Reward'
      AND UPPER(TRIM(COALESCE(metadata->>'referral_code', ''))) = v_clean_code
    LIMIT 1;

    IF v_referrer_id IS NULL THEN
        SELECT user_id, username, display_name
        INTO v_referrer_id, v_referrer_username, v_referrer_name
        FROM public.user_profiles
        WHERE UPPER(username) = v_clean_code OR UPPER(user_id::text) = v_clean_code
        LIMIT 1;
    ELSE
        SELECT username, display_name INTO v_referrer_username, v_referrer_name
        FROM public.user_profiles
        WHERE user_id = v_referrer_id
        LIMIT 1;
    END IF;

    IF v_referrer_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Invalid referral code');
    END IF;

    IF v_referrer_id = v_referee_id THEN
        RETURN jsonb_build_object('success', false, 'error', 'You cannot use your own referral code');
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.user_gamified_rewards
        WHERE pro_type = 'Referral Reward'
          AND metadata->'referred_users' @> jsonb_build_array(jsonb_build_object('user_id', v_referee_id::text))
    ) THEN
        RETURN jsonb_build_object('success', false, 'error', 'You have already applied a referral code');
    END IF;

    SELECT * INTO v_ref_row
    FROM public.user_gamified_rewards
    WHERE user_id = v_referrer_id AND pro_type = 'Referral Reward'
    FOR UPDATE;

    IF v_ref_row.id IS NULL THEN
        v_referred_list := '[]'::jsonb;
        v_total := 0;
        v_unlocked := 0;
    ELSE
        v_meta := v_ref_row.metadata;
        IF v_referrer_code IS NULL THEN
            v_referrer_code := UPPER(NULLIF(TRIM(v_meta->>'referral_code'), ''));
        END IF;
        v_referred_list := COALESCE(v_meta->'referred_users', '[]'::jsonb);
        v_total := COALESCE((v_meta->>'total_referrals')::int, jsonb_array_length(v_referred_list));
        v_unlocked := COALESCE((v_meta->>'rewards_unlocked_count')::int, v_total / 3);
    END IF;

    IF v_referrer_code IS NULL
       OR LENGTH(v_referrer_code) != 6
       OR UPPER(v_referrer_code) = UPPER(COALESCE(v_referrer_username, ''))
       OR v_referrer_code ~ '^[A-Z_]+$' THEN
        SELECT string_agg(substr('23456789ABCDEFGHJKLMNPQRSTUVWXYZ', ceil(random() * 32)::integer, 1), '')
        INTO v_referrer_code
        FROM generate_series(1, 6);
    END IF;

    v_new_referee := jsonb_build_object(
        'user_id', v_referee_id::text,
        'username', COALESCE(v_referee_username, 'user'),
        'display_name', COALESCE(v_referee_display, 'Time Chart User'),
        'profile_url', v_referee_avatar,
        'joined_at', NOW()::text
    );

    v_referred_list := v_referred_list || jsonb_build_array(v_new_referee);
    v_total := v_total + 1;
    v_unlocked := v_total / 3;
    v_needed := CASE WHEN (v_total % 3) = 0 THEN 3 ELSE 3 - (v_total % 3) END;

    v_meta := jsonb_build_object(
        'success', true,
        'user_id', v_referrer_id,
        'username', COALESCE(v_referrer_username, 'user'),
        'display_name', COALESCE(v_referrer_name, 'Referrer'),
        'referral_code', UPPER(v_referrer_code),
        'referral_link', 'https://abhiantal.github.io/timechart-web/?ref=' || UPPER(v_referrer_code),
        'total_referrals', v_total,
        'friends_needed_for_next', v_needed,
        'rewards_unlocked_count', v_unlocked,
        'referred_users', v_referred_list
    );

    INSERT INTO public.user_gamified_rewards (user_id, pro_type, pro_status, reward_duration_days, metadata)
    VALUES (v_referrer_id, 'Referral Reward', 'completed', 30, v_meta)
    ON CONFLICT (user_id, pro_type)
    DO UPDATE SET pro_status = 'completed', metadata = v_meta, updated_at = NOW();

    IF v_total > 0 AND (v_total % 3 = 0) THEN
        v_reward_expiry := NOW() + INTERVAL '30 days';

        SELECT subscription_tier, subscription_status, subscription_expires_at, badge_type
        INTO v_existing_tier, v_existing_status, v_existing_expires, v_existing_badge
        FROM public.user_profiles WHERE user_id = v_referrer_id FOR UPDATE;

        v_target_tier := 'pro';
        v_target_badge := 'bronze';
        v_target_expires := v_reward_expiry;

        IF v_existing_status IN ('active', 'lifetime')
           AND (v_existing_expires IS NULL OR v_existing_expires > NOW()) THEN
            IF internal.fn_subscription_tier_rank(v_existing_tier) > 1 THEN
                v_target_tier := v_existing_tier;
                v_target_badge := COALESCE(NULLIF(v_existing_badge, ''), 'bronze');
                v_target_expires := CASE WHEN v_existing_expires IS NULL THEN NULL ELSE GREATEST(v_existing_expires, v_reward_expiry) END;
            ELSIF internal.fn_subscription_tier_rank(v_existing_tier) = 1 AND v_existing_expires IS NOT NULL THEN
                v_target_expires := GREATEST(v_existing_expires, NOW()) + INTERVAL '30 days';
            END IF;
        END IF;

        UPDATE public.user_profiles
        SET subscription_tier = v_target_tier,
            subscription_expires_at = v_target_expires,
            subscription_status = 'active',
            badge_type = v_target_badge,
            updated_at = NOW()
        WHERE user_id = v_referrer_id;

        INSERT INTO public.payment_transactions (
            user_id, plan_id, plan_type, billing_cycle, amount_inr, currency,
            razorpay_order_id, razorpay_payment_id, status, metadata
        ) VALUES (
            v_referrer_id, 'referral_reward', 'subscription', 'one_time', 0.00, 'INR',
            'ref_reward_' || gen_random_uuid(), 'gamified_unlock_referral_30d', 'success', v_meta
        );
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'referrer_name', v_referrer_name,
        'total_referrals', v_total,
        'friends_needed_for_next', v_needed,
        'rewards_unlocked_count', v_unlocked
    );
END;
$$;

ALTER FUNCTION internal.fn_apply_referral_code(TEXT) OWNER TO postgres;
REVOKE ALL ON FUNCTION internal.fn_apply_referral_code(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_apply_referral_code(TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.fn_check_streak_progress()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_username TEXT;
    v_display_name TEXT;
    v_day_tasks_count INT := 0;
    v_weekly_days_count INT := 0;
    v_goals_count INT := 0;
    v_is_eligible BOOLEAN := FALSE;
    v_already_claimed BOOLEAN := FALSE;
    v_claimed_count INT := 0;
    v_last_claimed_at TIMESTAMPTZ;
    v_streak_row RECORD;
    v_streak_start TIMESTAMPTZ := NOW() - INTERVAL '7 days';
    v_streak_end TIMESTAMPTZ := NOW();
    v_meta JSONB;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Authentication required');
    END IF;

    SELECT username, display_name INTO v_username, v_display_name
    FROM public.user_profiles WHERE user_id = v_user_id LIMIT 1;

    SELECT * INTO v_streak_row
    FROM public.user_gamified_rewards WHERE user_id = v_user_id AND pro_type = '7-Day Streak Reward';

    IF v_streak_row.id IS NOT NULL THEN
        v_claimed_count := COALESCE((v_streak_row.metadata->>'claimed_count')::int, 0);
    END IF;

    SELECT created_at INTO v_last_claimed_at
    FROM public.payment_transactions
    WHERE user_id = v_user_id AND plan_id = 'streak_7d' AND status = 'success'
    ORDER BY created_at DESC LIMIT 1;

    IF v_last_claimed_at IS NOT NULL AND v_last_claimed_at > (NOW() - INTERVAL '15 days') THEN
        v_already_claimed := TRUE;
    END IF;

    SELECT COUNT(*) INTO v_day_tasks_count
    FROM public.day_tasks
    WHERE user_id = v_user_id
      AND (COALESCE(indicators->>'status', '') = 'completed' OR COALESCE((metadata->>'is_complete')::boolean, false) = TRUE)
      AND (
          COALESCE((metadata->>'ai_verified')::boolean, false) = TRUE
          OR metadata->'ai_proof' IS NOT NULL
          OR metadata->'insights' IS NOT NULL
          OR metadata->'task_insights' IS NOT NULL
          OR metadata->'breakdown' IS NOT NULL
      )
      AND created_at >= (NOW() - INTERVAL '7 days');

    SELECT COALESCE(MAX(task_days), 0) INTO v_weekly_days_count
    FROM (
        SELECT wt.id,
               GREATEST(
                   (
                       SELECT COUNT(*)
                       FROM jsonb_array_elements(
                           CASE
                               WHEN jsonb_typeof(wt.feedback->'daily_progress_list'->'daily_feedbacks') = 'array'
                               THEN wt.feedback->'daily_progress_list'->'daily_feedbacks'
                               ELSE '[]'::jsonb
                           END
                       ) df
                       WHERE (
                           COALESCE((df->'metrics'->>'is_complete')::boolean, false) = TRUE
                           OR LOWER(COALESCE(df->'metrics'->>'status', '')) = 'completed'
                       )
                       AND COALESCE(df->'metrics'->>'submission_quality', '') NOT IN ('insufficient', 'verified:fail')
                   ),
                   COALESCE((wt.metadata->>'completed_days')::int, NULLIF(wt.weekly_info->>'completed_days', '')::int, 0),
                   CASE WHEN LOWER(COALESCE(wt.indicators->>'status', '')) = 'completed' THEN 5 ELSE 0 END
               ) AS task_days
        FROM public.weekly_tasks wt
        WHERE wt.user_id = v_user_id AND wt.updated_at >= (NOW() - INTERVAL '7 days')
    ) weekly_eval;

    IF v_weekly_days_count > 5 THEN v_weekly_days_count := 5; END IF;

    SELECT COUNT(*) INTO v_goals_count
    FROM (
        SELECT id FROM public.long_goals
        WHERE user_id = v_user_id
          AND (
              COALESCE(jsonb_array_length(CASE WHEN jsonb_typeof(weekly_info->'weeks') = 'array' THEN weekly_info->'weeks' ELSE '[]'::jsonb END), 0) >= 3
              OR COALESCE(jsonb_array_length(CASE WHEN jsonb_typeof(weekly_info->'checklist') = 'array' THEN weekly_info->'checklist' ELSE '[]'::jsonb END), 0) >= 3
              OR COALESCE(jsonb_array_length(CASE WHEN jsonb_typeof(metadata->'checklist') = 'array' THEN metadata->'checklist' ELSE '[]'::jsonb END), 0) >= 3
              OR COALESCE((indicators->>'status'), '') = 'completed'
          )
        UNION
        SELECT id FROM public.bucket_models
        WHERE user_id = v_user_id
          AND jsonb_array_length(
              CASE
                  WHEN jsonb_typeof(checklist) = 'object' AND checklist ? 'items' THEN checklist->'items'
                  WHEN jsonb_typeof(checklist) = 'array' THEN checklist
                  ELSE '[]'::jsonb
              END
          ) >= 3
          AND EXISTS (
              SELECT 1
              FROM jsonb_array_elements(
                  CASE
                      WHEN jsonb_typeof(checklist) = 'object' AND checklist ? 'items' THEN checklist->'items'
                      WHEN jsonb_typeof(checklist) = 'array' THEN checklist
                      ELSE '[]'::jsonb
                  END
              ) elem
              WHERE COALESCE((elem->>'done')::boolean, false) = TRUE
                 OR COALESCE((elem->>'is_completed')::boolean, false) = TRUE
                 OR COALESCE((elem->>'ai_verified')::boolean, false) = TRUE
          )
    ) active_goals;

    IF v_goals_count > 1 THEN v_goals_count := 1; END IF;
    IF v_day_tasks_count >= 7 AND v_weekly_days_count >= 5 AND v_goals_count >= 1 AND NOT v_already_claimed THEN
        v_is_eligible := TRUE;
    END IF;

    v_meta := jsonb_build_object(
        'success', true,
        'user_id', v_user_id,
        'username', COALESCE(v_username, 'user'),
        'display_name', COALESCE(v_display_name, 'Time Chart User'),
        'day_tasks_completed', v_day_tasks_count,
        'day_tasks_target', 7,
        'weekly_days_completed', v_weekly_days_count,
        'weekly_days_target', 5,
        'goals_completed', v_goals_count,
        'goals_target', 1,
        'is_eligible', v_is_eligible,
        'streak_start', v_streak_start,
        'streak_end', v_streak_end,
        'claimed_count', v_claimed_count,
        'already_claimed', v_already_claimed,
        'last_claimed_at', v_last_claimed_at
    );

    INSERT INTO public.user_gamified_rewards (user_id, pro_type, pro_status, reward_duration_days, metadata)
    VALUES (v_user_id, '7-Day Streak Reward', CASE WHEN v_is_eligible THEN 'completed' ELSE 'pending' END, 15, v_meta)
    ON CONFLICT (user_id, pro_type)
    DO UPDATE SET pro_status = CASE WHEN v_is_eligible THEN 'completed' ELSE 'pending' END, metadata = v_meta, updated_at = NOW();

    RETURN v_meta;
END;
$$;

CREATE OR REPLACE FUNCTION internal.fn_claim_streak_reward()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_progress JSONB;
    v_is_eligible BOOLEAN;
    v_already_claimed BOOLEAN;
    v_new_expiry TIMESTAMPTZ;
    v_claimed_count INT := 0;
    v_existing_tier TEXT;
    v_existing_status TEXT;
    v_existing_expires TIMESTAMPTZ;
    v_existing_badge TEXT;
    v_target_tier TEXT;
    v_target_badge TEXT;
    v_target_expires TIMESTAMPTZ;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Authentication required');
    END IF;

    v_progress := public.fn_check_streak_progress();
    v_is_eligible := COALESCE((v_progress->>'is_eligible')::boolean, false);
    v_already_claimed := COALESCE((v_progress->>'already_claimed')::boolean, false);
    v_claimed_count := COALESCE((v_progress->>'claimed_count')::int, 0) + 1;

    IF v_already_claimed THEN
        RETURN jsonb_build_object('success', false, 'error', 'You have already claimed your 15-day streak reward recently. Please maintain consistency for the next cycle.');
    END IF;

    IF NOT v_is_eligible THEN
        RETURN jsonb_build_object('success', false, 'error', 'Requirements not fully met. Complete 7 AI-verified tasks, 5 weekly days, and 1 goal checklist.', 'progress', v_progress);
    END IF;

    v_progress := jsonb_set(v_progress, '{claimed_count}', to_jsonb(v_claimed_count));
    v_progress := jsonb_set(v_progress, '{already_claimed}', to_jsonb(true));

    UPDATE public.user_gamified_rewards
    SET pro_status = 'completed', metadata = v_progress, updated_at = NOW()
    WHERE user_id = v_user_id AND pro_type = '7-Day Streak Reward';

    v_new_expiry := NOW() + INTERVAL '15 days';

    SELECT subscription_tier, subscription_status, subscription_expires_at, badge_type
    INTO v_existing_tier, v_existing_status, v_existing_expires, v_existing_badge
    FROM public.user_profiles WHERE user_id = v_user_id FOR UPDATE;

    v_target_tier := 'pro';
    v_target_badge := 'bronze';
    v_target_expires := v_new_expiry;

    IF v_existing_status IN ('active', 'lifetime')
       AND (v_existing_expires IS NULL OR v_existing_expires > NOW()) THEN
        IF internal.fn_subscription_tier_rank(v_existing_tier) > 1 THEN
            v_target_tier := v_existing_tier;
            v_target_badge := COALESCE(NULLIF(v_existing_badge, ''), 'bronze');
            v_target_expires := CASE WHEN v_existing_expires IS NULL THEN NULL ELSE GREATEST(v_existing_expires, v_new_expiry) END;
        ELSIF internal.fn_subscription_tier_rank(v_existing_tier) = 1 AND v_existing_expires IS NOT NULL THEN
            v_target_expires := GREATEST(v_existing_expires, NOW()) + INTERVAL '15 days';
        END IF;
    END IF;

    UPDATE public.user_profiles
    SET subscription_tier = v_target_tier,
        subscription_expires_at = v_target_expires,
        subscription_status = 'active',
        badge_type = v_target_badge,
        updated_at = NOW()
    WHERE user_id = v_user_id;

    INSERT INTO public.payment_transactions (
        user_id, plan_id, plan_type, billing_cycle, amount_inr, currency,
        razorpay_order_id, razorpay_payment_id, status, metadata
    ) VALUES (
        v_user_id, 'streak_7d', 'subscription', 'one_time', 0.00, 'INR',
        'streak_rew_' || gen_random_uuid(), 'gamified_unlock_streak_15d', 'success', v_progress
    );

    RETURN jsonb_build_object('success', true, 'message', 'Congratulations! 15 Days of Pro access has been activated for free.', 'tier', v_target_tier, 'expires_at', v_target_expires, 'claimed_count', v_claimed_count);
END;
$$;

ALTER FUNCTION internal.fn_claim_streak_reward() OWNER TO postgres;
REVOKE ALL ON FUNCTION internal.fn_claim_streak_reward() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_claim_streak_reward() TO authenticated;

-- ============================================================================
-- 7. SUBSCRIPTION NOTIFICATIONS: EXPIRIES, TZ WINDOWS, BUCKET & POST LIMITS
-- ============================================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_subscription_expiries()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_user RECORD;
    v_warn_count INT := 0;
    v_pass_soon_count INT := 0;
    v_expired_count INT := 0;
BEGIN
    FOR v_user IN
        SELECT u.user_id, u.subscription_tier, u.subscription_expires_at
        FROM public.user_profiles u
        WHERE u.subscription_tier != 'free'
          AND u.subscription_status = 'active'
          AND u.subscription_expires_at IS NOT NULL
          AND u.subscription_expires_at > NOW()
          AND u.subscription_expires_at <= NOW() + INTERVAL '3 days'
          AND NOT EXISTS (
              SELECT 1 FROM public.notification_queue nq
              WHERE nq.user_id = u.user_id
                AND nq.type = 'subscription_expiry_warning'
                AND (nq.data->>'expires_at') = u.subscription_expires_at::text
          )
    LOOP
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            v_user.user_id,
            'subscription_expiry_warning',
            jsonb_build_object('screen', 'allPlansScreen', 'target_id', v_user.user_id, 'tier', v_user.subscription_tier, 'expires_at', v_user.subscription_expires_at),
            v_user.subscription_expires_at
        );
        v_warn_count := v_warn_count + 1;
    END LOOP;

    FOR v_user IN
        SELECT u.user_id, u.subscription_tier, u.subscription_expires_at
        FROM public.user_profiles u
        WHERE u.subscription_tier != 'free'
          AND u.subscription_status = 'active'
          AND u.subscription_expires_at IS NOT NULL
          AND u.subscription_expires_at > NOW()
          AND u.subscription_expires_at <= NOW() + INTERVAL '2 hours'
          AND NOT EXISTS (
              SELECT 1 FROM public.notification_queue nq
              WHERE nq.user_id = u.user_id
                AND nq.type = 'subscription_pass_expiring_soon'
                AND (nq.data->>'expires_at') = u.subscription_expires_at::text
          )
    LOOP
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            v_user.user_id,
            'subscription_pass_expiring_soon',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', v_user.user_id,
                'tier', v_user.subscription_tier,
                'pass_name', CASE WHEN v_user.subscription_tier = 'pro' THEN 'Pro Pass' ELSE 'Plan' END,
                'expires_at', v_user.subscription_expires_at
            ),
            v_user.subscription_expires_at
        );
        v_pass_soon_count := v_pass_soon_count + 1;
    END LOOP;

    FOR v_user IN
        SELECT u.user_id, u.subscription_tier, u.subscription_expires_at
        FROM public.user_profiles u
        WHERE u.subscription_tier != 'free'
          AND u.subscription_status = 'active'
          AND u.subscription_expires_at IS NOT NULL
          AND u.subscription_expires_at <= NOW()
    LOOP
        UPDATE public.user_profiles
        SET subscription_tier = 'free', subscription_status = 'expired', badge_type = 'none', updated_at = NOW()
        WHERE user_id = v_user.user_id;

        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue nq
            WHERE nq.user_id = v_user.user_id
              AND nq.type = 'subscription_expired'
              AND (nq.data->>'expires_at') = v_user.subscription_expires_at::text
        ) THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_user.user_id,
                'subscription_expired',
                jsonb_build_object('screen', 'allPlansScreen', 'target_id', v_user.user_id, 'tier', v_user.subscription_tier, 'expires_at', v_user.subscription_expires_at),
                NOW() + INTERVAL '7 days'
            );
        END IF;

        v_expired_count := v_expired_count + 1;
    END LOOP;

    RETURN jsonb_build_object('warnings_sent', v_warn_count, 'pass_soon_sent', v_pass_soon_count, 'expired_processed', v_expired_count);
END;
$$ LANGUAGE plpgsql;

ALTER FUNCTION internal.fn_notify_subscription_expiries() OWNER TO postgres;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_subscription_expiries() FROM public, anon, authenticated;

CREATE OR REPLACE FUNCTION internal.trg_notify_bucket_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 1;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('ultimate', 'creator_vip', 'vip') THEN RETURN NEW; END IF;
    v_limit := CASE WHEN v_tier = 'pro' THEN 3 ELSE 1 END;

    SELECT COUNT(*) INTO v_count FROM public.bucket_models
    WHERE user_id = NEW.user_id AND (metadata->>'status' NOT IN ('completed', 'cancelled', 'missed') OR metadata->>'status' IS NULL);

    IF v_count >= v_limit AND NOT EXISTS (
        SELECT 1 FROM public.notification_queue WHERE user_id = NEW.user_id AND type = 'subscription_bucket_limit_reached' AND created_at >= NOW() - INTERVAL '7 days'
    ) THEN
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            NEW.user_id, 'subscription_bucket_limit_reached',
            jsonb_build_object('screen', 'allPlansScreen', 'target_id', NEW.user_id, 'used_count', v_count, 'total_limit', v_limit, 'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END),
            NOW() + INTERVAL '7 days'
        );
    END IF;
    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_bucket_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

ALTER FUNCTION internal.trg_notify_bucket_limit() OWNER TO postgres;
REVOKE EXECUTE ON FUNCTION internal.trg_notify_bucket_limit() FROM public, anon;
DROP TRIGGER IF EXISTS trg_notify_bucket_limit ON public.bucket_models;
CREATE TRIGGER trg_notify_bucket_limit AFTER INSERT ON public.bucket_models FOR EACH ROW EXECUTE FUNCTION internal.trg_notify_bucket_limit();

CREATE OR REPLACE FUNCTION internal.trg_notify_social_post_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_tier TEXT;
    v_tz TEXT;
    v_count INT := 0;
    v_limit INT := 2;
BEGIN
    IF NEW.post_type IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 'story') THEN RETURN NEW; END IF;
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('ultimate', 'creator_vip', 'vip', 'squad') THEN RETURN NEW; END IF;
    v_limit := CASE WHEN v_tier = 'pro' THEN 5 ELSE 2 END;
    v_tz := internal.fn_get_user_tz(NEW.user_id);

    SELECT COUNT(*) INTO v_count FROM public.posts
    WHERE user_id = NEW.user_id
      AND post_type NOT IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 'story')
      AND DATE(published_at AT TIME ZONE v_tz) = (NOW() AT TIME ZONE v_tz)::date;

    IF v_count >= v_limit AND NOT EXISTS (
        SELECT 1 FROM public.notification_queue WHERE user_id = NEW.user_id AND type = 'subscription_social_post_limit_reached'
        AND created_at >= date_trunc('day', NOW() AT TIME ZONE v_tz) AT TIME ZONE v_tz
    ) THEN
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            NEW.user_id, 'subscription_social_post_limit_reached',
            jsonb_build_object('screen', 'allPlansScreen', 'target_id', NEW.user_id, 'used_count', v_count, 'total_limit', v_limit, 'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END),
            (date_trunc('day', NOW() AT TIME ZONE v_tz) + INTERVAL '1 day') AT TIME ZONE v_tz
        );
    END IF;
    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_social_post_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

ALTER FUNCTION internal.trg_notify_social_post_limit() OWNER TO postgres;
REVOKE EXECUTE ON FUNCTION internal.trg_notify_social_post_limit() FROM public, anon;
DROP TRIGGER IF EXISTS trg_notify_social_post_limit ON public.posts;
CREATE TRIGGER trg_notify_social_post_limit AFTER INSERT ON public.posts FOR EACH ROW EXECUTE FUNCTION internal.trg_notify_social_post_limit();

-- ============================================================================
-- 8. SAFE TASK-SCHEDULER CRON SCHEDULE (NO LITERAL SECRET IN MIGRATION)
-- ============================================================================
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'task-scheduler-every-1min';
SELECT cron.schedule(
  'task-scheduler-every-1min',
  '*/1 * * * *',
  $$
    SELECT net.http_post(
      url     := 'https://sydhhdgisrqtelvivjbz.supabase.co/functions/v1/task-scheduler',
      headers := jsonb_build_object(
        'Authorization', 'Bearer ' || ds.decrypted_secret,
        'Content-Type', 'application/json'
      ),
      body := '{}'::jsonb
    )
    FROM vault.decrypted_secrets ds
    WHERE ds.name = 'supabase_service_role_jwt'
      AND NULLIF(TRIM(ds.decrypted_secret), '') IS NOT NULL
    LIMIT 1;
  $$
);

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM vault.decrypted_secrets WHERE name = 'supabase_service_role_jwt') THEN
        RAISE WARNING 'Vault secret "supabase_service_role_jwt" is not configured. Add the rotated service_role JWT via Supabase Vault UI/CLI.';
    END IF;
    RAISE NOTICE '✅ 20261126000100_notifications_alarm_subscription_audit_hardening migration ready.';
END $$;
