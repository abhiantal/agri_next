-- ============================================================
-- 📁 FILE: subscription_helpers_sql/social_chats/chat_billing.sql
-- MODULE: Chats & Communities Billing Guards
-- RULES:
--   Group Creation: Free: 2, Pro: 5, Ultimate: 15, VIP: Unlimited
--   Community Creation: Free: 0, Pro: 1, Ultimate: 2, VIP: 3
--   Community Member Limit: Pro: 50, Ultimate: 100, VIP: 500
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. CHAT CREATION QUOTA GUARD (Groups & Communities)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_chat_creation_billing()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_tier TEXT := 'free';
    v_existing_groups INT := 0;
    v_existing_communities INT := 0;
BEGIN
    -- If this chat already exists, this is an upsert/update, not creating a new chat.
    -- Let ON CONFLICT DO UPDATE evaluate the UPDATE RLS policies normally.
    IF NEW.id IS NOT NULL AND EXISTS (SELECT 1 FROM public.chats WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    -- Enforce creator identity on brand-new chat inserts when invoked by a client.
    IF auth.uid() IS NOT NULL AND auth.role() != 'service_role' AND NEW.created_by != auth.uid() THEN
        RAISE EXCEPTION 'Unauthorized: created_by must match authenticated user.';
    END IF;

    -- 1:1 direct chats are always allowed for all users
    IF NEW.type = 'one_on_one' THEN
        RETURN NEW;
    END IF;

    -- Fetch active creator subscription tier
    v_tier := internal.fn_get_user_active_tier(NEW.created_by);

    -- Guard Group Chat Creation:
    -- Free: 2 groups, Pro: 5 groups, Ultimate: 15 groups, VIP: Unlimited
    IF NEW.type = 'group' THEN
        SELECT COUNT(*) INTO v_existing_groups
        FROM public.chats
        WHERE created_by = NEW.created_by
          AND type = 'group'
          AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

        IF (v_tier = 'free' OR v_tier IS NULL) AND v_existing_groups >= 2 THEN
            RAISE EXCEPTION 'Billing Gate: Free accounts can create up to 2 groups. Upgrade to Pro for 5, Ultimate for 15, or VIP for unlimited groups.';
        ELSIF v_tier = 'pro' AND v_existing_groups >= 5 THEN
            RAISE EXCEPTION 'Billing Gate: Pro tier allows creating up to 5 groups. Upgrade to Ultimate for 15 or VIP for unlimited groups.';
        ELSIF v_tier = 'ultimate' AND v_existing_groups >= 15 THEN
            RAISE EXCEPTION 'Billing Gate: Ultimate tier allows creating up to 15 groups. Upgrade to VIP for unlimited groups.';
        END IF;
    END IF;

    -- Guard Community Creation:
    -- Free: 0, Pro: 1, Ultimate: 2, VIP: 3
    IF NEW.type IN ('community', 'community_channel') THEN
        IF v_tier = 'free' OR v_tier IS NULL THEN
            RAISE EXCEPTION 'Billing Gate: Creating communities requires a Pro or Ultimate subscription tier.';
        END IF;

        SELECT COUNT(*) INTO v_existing_communities
        FROM public.chats
        WHERE created_by = NEW.created_by
          AND type IN ('community', 'community_channel')
          AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

        IF v_tier = 'pro' AND v_existing_communities >= 1 THEN
            RAISE EXCEPTION 'Billing Gate: Pro tier allows creating up to 1 community. Upgrade to Ultimate for more.';
        ELSIF v_tier = 'ultimate' AND v_existing_communities >= 2 THEN
            RAISE EXCEPTION 'Billing Gate: Ultimate tier allows creating up to 2 communities.';
        ELSIF v_tier IN ('vip', 'creator_vip') AND v_existing_communities >= 3 THEN
            RAISE EXCEPTION 'Billing Gate: Maximum 3 communities reached.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_chat_creation_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_chat_creation_billing() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_guard_chat_creation_billing ON public.chats;
CREATE TRIGGER trg_guard_chat_creation_billing
    BEFORE INSERT ON public.chats
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_chat_creation_billing();

-- ============================================================
-- 2. COMMUNITY MEMBER CAPACITY GUARD
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_community_member_capacity()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_chat_type TEXT;
    v_owner_id UUID;
    v_owner_tier TEXT := 'free';
    v_max_members INT := 50;
    v_current_count INT;
BEGIN
    -- Only enforce when activating a membership row
    IF NEW.is_active IS NOT TRUE THEN
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE' AND OLD.is_active IS TRUE THEN
        RETURN NEW;
    END IF;

    SELECT type, created_by INTO v_chat_type, v_owner_id
    FROM public.chats
    WHERE id = NEW.chat_id;

    -- Only apply member limit checks to communities
    IF v_chat_type IN ('community', 'community_channel') THEN
        v_owner_tier := internal.fn_get_user_active_tier(v_owner_id);

        IF v_owner_tier = 'pro' THEN
            v_max_members := 50;
        ELSIF v_owner_tier = 'ultimate' THEN
            v_max_members := 100;
        ELSIF v_owner_tier IN ('vip', 'creator_vip') THEN
            v_max_members := 500;
        ELSE
            v_max_members := 50;
        END IF;

        SELECT COUNT(*) INTO v_current_count
        FROM public.chat_members
        WHERE chat_id = NEW.chat_id
          AND is_active = true
          AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

        IF v_current_count >= v_max_members THEN
            RAISE EXCEPTION 'Community capacity reached. Maximum % members allowed for this community tier.', v_max_members;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_community_member_capacity() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_guard_community_member_capacity() TO postgres, service_role;

DROP TRIGGER IF EXISTS trg_guard_community_member_capacity ON public.chat_members;
CREATE TRIGGER trg_guard_community_member_capacity
    BEFORE INSERT OR UPDATE OF is_active ON public.chat_members
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_community_member_capacity();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ chat & community tier billing guard ready';
END $$;
