-- ============================================================
-- 📁 FILE: subscription_helpers_sql/system/subscription_squad_management.sql
-- MODULE: Study Squad Subscription Management & Payment Provisioning
-- Handles:
--   1. Automated Entitlement Provisioning on Payment Success
--   2. Join Squad by Invite Code (Atomic RPC)
--   3. Remove Squad Member (Owner RPC)
--   4. Squad Membership Check
-- ============================================================

-- ============================================================
-- 1. TRIGGER FUNCTION: AUTOMATED ENTITLEMENT PROVISIONING
-- ============================================================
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
    -- Only trigger when payment status transitions into 'success'
    IF NEW.status = 'success' AND (OLD.status IS NULL OR OLD.status != 'success') THEN
        -- ANTI-TAMPER CHECK: Only service_role or database superuser can set status = 'success'
        IF (COALESCE(current_setting('request.jwt.claim.role', true), auth.role(), '') IN ('authenticated', 'anon')
            AND current_user NOT IN ('postgres', 'supabase_admin')
            AND session_user NOT IN ('postgres', 'supabase_admin')) THEN
            RAISE EXCEPTION 'Access Denied: Payment success transitions can only be processed by the backend payment service.';
        END IF;
        
        -- Resolve Tier, Duration, and Badge based on Plan ID & Billing Cycle
        CASE NEW.plan_id
            -- Sachet Passes
            WHEN 'pass_24h' THEN
                v_tier := 'pro';
                v_badge := 'bronze';
                v_duration := INTERVAL '24 hours';
            WHEN 'pass_7d' THEN
                v_tier := 'pro';
                v_badge := 'bronze';
                v_duration := INTERVAL '7 days';

            -- Gamified Free Unlocks (₹0)
            WHEN 'streak_7d' THEN
                v_tier := 'pro';
                v_badge := 'bronze';
                v_duration := INTERVAL '15 days';
            WHEN 'referral_reward' THEN
                v_tier := 'pro';
                v_badge := 'bronze';
                v_duration := INTERVAL '30 days';
                
            -- Pro Tier
            WHEN 'pro' THEN
                v_tier := 'pro';
                v_badge := 'bronze';
                IF NEW.billing_cycle = 'annual' THEN
                    v_duration := INTERVAL '365 days';
                ELSE
                    v_duration := INTERVAL '30 days';
                END IF;
                
            -- Ultimate Elite & Study Squad
            WHEN 'ultimate', 'study_squad' THEN
                v_tier := 'ultimate';
                v_badge := 'gold_crown';
                IF NEW.billing_cycle = 'annual' THEN
                    v_duration := INTERVAL '365 days';
                ELSE
                    v_duration := INTERVAL '30 days';
                END IF;
                
            -- Creator VIP
            WHEN 'creator_vip' THEN
                v_tier := 'creator_vip';
                v_badge := 'verified_check';
                IF NEW.billing_cycle = 'annual' THEN
                    v_duration := INTERVAL '365 days';
                ELSE
                    v_duration := INTERVAL '30 days';
                END IF;
                
            -- Sponsored Boost packages do not change core membership tier
            ELSE
                RETURN NEW;
        END CASE;

        v_expires_at := COALESCE(
            NULLIF(NEW.metadata->>'expires_at', '')::timestamptz,
            NOW() + v_duration
        );
        IF v_expires_at < NOW() + v_duration - INTERVAL '5 minutes' THEN
            v_expires_at := NOW() + v_duration;
        END IF;

        -- Auto-initialize squad members & invite code for study_squad plan
        IF NEW.plan_type = 'study_squad' OR NEW.plan_id = 'study_squad' THEN
            SELECT username, display_name, profile_url 
            INTO v_owner_username, v_owner_display, v_owner_avatar
            FROM public.user_profiles
            WHERE user_id = NEW.user_id;

            v_meta := COALESCE(NEW.metadata, '{}'::jsonb);
            
            -- Generate a 6-character code if not present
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

            -- Initialize owner slot 0 in squad_members if empty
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

        -- Preserve active higher tier & never shorten an existing active longer expiry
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
                v_target_expires := COALESCE(
                    CASE WHEN v_existing_expires IS NULL THEN NULL ELSE GREATEST(v_existing_expires, v_expires_at) END,
                    v_existing_expires
                );
            ELSIF internal.fn_subscription_tier_rank(v_existing_tier) = internal.fn_subscription_tier_rank(v_tier)
                  AND v_existing_expires IS NOT NULL THEN
                v_target_expires := GREATEST(v_existing_expires, v_expires_at);
            END IF;
        END IF;

        UPDATE public.user_profiles
        SET 
            subscription_tier = v_target_tier,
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

DROP TRIGGER IF EXISTS trg_on_payment_success_sync_profile ON public.payment_transactions;
CREATE TRIGGER trg_on_payment_success_sync_profile
    BEFORE INSERT OR UPDATE ON public.payment_transactions
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_handle_successful_payment();

-- ============================================================
-- 2. RPC: JOIN SQUAD BY INVITE CODE (Atomic & Secure)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_join_squad_by_code(
    p_invite_code TEXT
)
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

    -- 1. Find & row-lock active squad transaction matching invite code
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

    -- 2. Verify transaction is not expired
    v_expires_at := (v_txn.metadata->>'expires_at')::timestamptz;
    IF v_expires_at IS NULL THEN
        v_expires_at := v_txn.created_at + INTERVAL '30 days';
    END IF;

    IF v_expires_at < NOW() THEN
        RETURN jsonb_build_object('success', false, 'message', 'This Squad subscription plan has expired.');
    END IF;

    v_members := COALESCE(v_txn.squad_members, '[]'::jsonb);

    -- 3. Check if caller is already squad owner
    IF v_txn.user_id = v_caller_id THEN
        RETURN jsonb_build_object('success', false, 'message', 'You are already the host of this Squad.');
    END IF;

    -- 4. Check if caller is already a member
    IF v_members @> jsonb_build_array(jsonb_build_object('user_id', v_caller_id::text)) THEN
        RETURN jsonb_build_object('success', true, 'message', 'You are already a member of this Squad.');
    END IF;

    -- 5. Check if squad is already full (Max 4 slots: 1 Owner + 3 Members)
    v_member_count := jsonb_array_length(v_members);
    IF v_member_count >= 4 THEN
        RETURN jsonb_build_object('success', false, 'message', 'This squad is already full (All 4 slots occupied).');
    END IF;

    -- 6. Check if caller already belongs to any other active squad
    IF EXISTS (
        SELECT 1 FROM public.payment_transactions
        WHERE (plan_type = 'study_squad' OR plan_id = 'study_squad')
          AND status = 'success'
          AND (
              user_id = v_caller_id 
              OR squad_members @> jsonb_build_array(jsonb_build_object('user_id', v_caller_id::text))
          )
          AND COALESCE((metadata->>'expires_at')::timestamptz, created_at + INTERVAL '30 days') > NOW()
    ) THEN
        RETURN jsonb_build_object('success', false, 'message', 'You are already part of an active Squad.');
    END IF;

    -- 7. Fetch caller user profile
    SELECT username, display_name, profile_url
    INTO v_caller_username, v_caller_name, v_caller_avatar
    FROM public.user_profiles
    WHERE user_id = v_caller_id;

    -- 8. Build member object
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

    -- 9. Append member to squad_members JSONB
    UPDATE public.payment_transactions
    SET squad_members = squad_members || jsonb_build_array(v_new_member),
        updated_at = NOW()
    WHERE id = v_txn.id;

    -- 10. Upgrade caller to Ultimate Elite access (without downgrading Creator VIP or shortening longer active expiry)
    SELECT subscription_tier, subscription_status, subscription_expires_at, badge_type
    INTO v_existing_tier, v_existing_status, v_existing_expires, v_existing_badge
    FROM public.user_profiles
    WHERE user_id = v_caller_id
    FOR UPDATE;

    IF v_existing_status IN ('active', 'lifetime')
       AND (v_existing_expires IS NULL OR v_existing_expires > NOW())
       AND internal.fn_subscription_tier_rank(v_existing_tier) > 2 THEN
        UPDATE public.user_profiles
        SET
            subscription_expires_at = CASE
                WHEN v_existing_expires IS NULL THEN NULL
                ELSE GREATEST(v_existing_expires, v_expires_at)
            END,
            subscription_status = 'active',
            updated_at = NOW()
        WHERE user_id = v_caller_id;
    ELSE
        UPDATE public.user_profiles
        SET 
            subscription_tier = 'ultimate',
            subscription_expires_at = CASE
                WHEN v_existing_status IN ('active', 'lifetime') AND v_existing_expires IS NOT NULL
                THEN GREATEST(v_existing_expires, v_expires_at)
                ELSE v_expires_at
            END,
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

CREATE OR REPLACE FUNCTION public.fn_join_squad_by_code(
    p_invite_code TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    RETURN internal.fn_join_squad_by_code(p_invite_code);
END;
$$;

-- ============================================================
-- 2B. RPC: HOST ADD SQUAD MEMBER DIRECTLY (Host Only, Atomic)
-- ============================================================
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

    v_expires_at := COALESCE(
        NULLIF(v_txn.metadata->>'expires_at', '')::timestamptz,
        v_txn.created_at + INTERVAL '30 days'
    );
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
          AND (
              user_id = p_member_user_id
              OR squad_members @> jsonb_build_array(jsonb_build_object('user_id', p_member_user_id::text))
          )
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
        SET
            subscription_expires_at = CASE
                WHEN v_existing_expires IS NULL THEN NULL
                ELSE GREATEST(v_existing_expires, v_expires_at)
            END,
            subscription_status = 'active',
            updated_at = NOW()
        WHERE user_id = p_member_user_id;
    ELSE
        UPDATE public.user_profiles
        SET
            subscription_tier = 'ultimate',
            subscription_expires_at = CASE
                WHEN v_existing_status IN ('active', 'lifetime') AND v_existing_expires IS NOT NULL
                THEN GREATEST(v_existing_expires, v_expires_at)
                ELSE v_expires_at
            END,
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

-- ============================================================
-- 3. RPC: REMOVE SQUAD MEMBER (Owner Only)
-- ============================================================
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

    SELECT * INTO v_txn
    FROM public.payment_transactions
    WHERE id = p_txn_id
    FOR UPDATE;

    IF v_txn.id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'message', 'Transaction not found');
    END IF;

    -- Verify caller is owner
    IF v_txn.user_id != v_caller_id THEN
        RETURN jsonb_build_object('success', false, 'message', 'Only the Squad Owner can remove members');
    END IF;

    -- Cannot remove owner
    IF p_member_user_id = v_caller_id THEN
        RETURN jsonb_build_object('success', false, 'message', 'Cannot remove the squad owner');
    END IF;

    -- Rebuild squad_members without the removed member, re-indexing slot indices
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

    -- Restore removed member's own active non-squad subscription if one exists, else revert to free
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
        CASE plan_id
            WHEN 'creator_vip' THEN 'creator_vip'
            WHEN 'ultimate' THEN 'ultimate'
            ELSE 'pro'
        END
    ) DESC,
    COALESCE(NULLIF(metadata->>'expires_at', '')::timestamptz, created_at + INTERVAL '30 days') DESC
    LIMIT 1;

    IF v_own_paid.plan_id IS NOT NULL THEN
        v_restore_tier := CASE v_own_paid.plan_id
            WHEN 'creator_vip' THEN 'creator_vip'
            WHEN 'ultimate' THEN 'ultimate'
            ELSE 'pro'
        END;
        v_restore_badge := CASE v_own_paid.plan_id
            WHEN 'creator_vip' THEN 'verified_check'
            WHEN 'ultimate' THEN 'gold_crown'
            ELSE 'bronze'
        END;
        v_restore_expires := v_own_paid.exp_at;

        UPDATE public.user_profiles
        SET
            subscription_tier = v_restore_tier,
            subscription_expires_at = v_restore_expires,
            subscription_status = 'active',
            badge_type = v_restore_badge,
            updated_at = NOW()
        WHERE user_id = p_member_user_id;
    ELSE
        UPDATE public.user_profiles
        SET 
            subscription_tier = 'free',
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

CREATE OR REPLACE FUNCTION public.fn_remove_squad_member(
    p_txn_id UUID,
    p_member_user_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    RETURN internal.fn_remove_squad_member(p_txn_id, p_member_user_id);
END;
$$;

-- ============================================================
-- 3B. RPC: REGENERATE SQUAD INVITE CODE (Host Only, Atomic)
-- ============================================================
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

-- ============================================================
-- 4. RPC: IS USER IN ANY SQUAD (Global Cloud Verification)
-- Note: Returns full squad metadata ONLY when querying self (auth.uid()).
-- When a host queries another user's eligibility, returns only boolean is_in_squad
-- to avoid exposing third-party squad names/transaction IDs.
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_is_user_in_any_squad(
    p_user_id UUID
)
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
      AND (
          user_id = p_user_id
          OR squad_members @> jsonb_build_array(jsonb_build_object('user_id', p_user_id::text))
      )
    ORDER BY created_at DESC
    LIMIT 1;

    IF v_txn.id IS NOT NULL THEN
        v_expires_at := COALESCE(NULLIF(v_txn.metadata->>'expires_at', '')::timestamptz, v_txn.created_at + INTERVAL '30 days');

        IF v_expires_at > NOW() THEN
            IF v_caller_id = p_user_id THEN
                RETURN jsonb_build_object(
                    'is_in_squad', true,
                    'is_owner', v_txn.user_id = p_user_id,
                    'squad_name', COALESCE(v_txn.own_name, 'Squad'),
                    'squad_id', v_txn.id
                );
            ELSE
                RETURN jsonb_build_object(
                    'is_in_squad', true,
                    'is_owner', false,
                    'squad_name', NULL,
                    'squad_id', NULL
                );
            END IF;
        END IF;
    END IF;

    RETURN jsonb_build_object(
        'is_in_squad', false,
        'is_owner', false,
        'squad_name', NULL,
        'squad_id', NULL
    );
END;
$$;

ALTER FUNCTION public.fn_is_user_in_any_squad(UUID) OWNER TO postgres;

-- ============================================================
-- 5. SECURITY HARDENING: REVOKE FROM PUBLIC & anon
-- ============================================================
REVOKE ALL ON FUNCTION public.fn_handle_successful_payment() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.fn_handle_successful_payment() TO service_role, postgres;

REVOKE ALL ON FUNCTION public.fn_join_squad_by_code(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_join_squad_by_code(TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.fn_add_squad_member(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_add_squad_member(UUID, UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.fn_remove_squad_member(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_remove_squad_member(UUID, UUID) TO authenticated;

REVOKE ALL ON FUNCTION public.fn_is_user_in_any_squad(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_is_user_in_any_squad(UUID) TO authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ subscription squad management functions ready';
END $$;
