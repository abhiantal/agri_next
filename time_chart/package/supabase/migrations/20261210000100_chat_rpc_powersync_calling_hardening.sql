-- =============================================================================
-- Migration: 20261210000100_chat_rpc_powersync_calling_hardening.sql
-- Purpose:
--   1. Make public chat RPC wrappers SECURITY DEFINER so authenticated clients
--      can invoke them without hitting REVOKE EXECUTE on internal.* helpers
--      (fixes _repairDirectMembershipIfNeeded / get_or_create_direct_chat,
--       create_group_chat, delete_chat, toggle_message_reaction, search_chat_messages).
--   2. Move existing-row UPSERT bypass above the creator check in
--      internal.fn_guard_chat_creation_billing() so UPSERTs on existing chats
--      do not fail BEFORE ON CONFLICT DO UPDATE evaluates UPDATE RLS policies.
--   3. Increase cron_cleanup_stale_calls() connected heartbeat grace window
--      from 30s to 90s to tolerate mobile Doze / background throttling.
-- =============================================================================

CREATE OR REPLACE FUNCTION public.get_or_create_direct_chat(
    p_user1_id UUID,
    p_user2_id UUID,
    p_metadata JSONB DEFAULT '{}'::jsonb
)
RETURNS UUID
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: authentication required';
    END IF;
    IF auth.uid() NOT IN (p_user1_id, p_user2_id) THEN
        RAISE EXCEPTION 'Unauthorized: You can only create chats for yourself';
    END IF;

    RETURN internal.get_or_create_direct_chat(p_user1_id, p_user2_id, p_metadata);
END;
$$;

CREATE OR REPLACE FUNCTION public.create_group_chat(
    p_creator_id UUID,
    p_name TEXT,
    p_member_ids UUID[],
    p_avatar TEXT DEFAULT NULL,
    p_description TEXT DEFAULT NULL
)
RETURNS UUID
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: authentication required';
    END IF;
    IF auth.uid() != p_creator_id THEN
        RAISE EXCEPTION 'Unauthorized: You can only create chats for yourself';
    END IF;

    RETURN internal.create_group_chat(p_creator_id, p_name, p_member_ids, p_avatar, p_description);
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_chat(p_chat_id UUID)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_id UUID;
BEGIN
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    RETURN internal.delete_chat(p_chat_id, v_user_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.toggle_message_reaction(
    p_message_id UUID,
    p_user_id UUID,
    p_emoji TEXT
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: authentication required';
    END IF;
    IF auth.uid() != p_user_id THEN
        RAISE EXCEPTION 'Unauthorized: You can only toggle reactions for yourself';
    END IF;

    RETURN internal.toggle_message_reaction(p_message_id, p_user_id, p_emoji);
END;
$$;

CREATE OR REPLACE FUNCTION public.search_chat_messages(
    p_chat_id UUID,
    p_user_id UUID,
    p_query TEXT,
    p_limit INTEGER DEFAULT 20
)
RETURNS TABLE (
    id UUID,
    sender_id UUID,
    text_content TEXT,
    sent_at TIMESTAMPTZ,
    rank REAL
)
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NULL AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: authentication required';
    END IF;
    IF auth.uid() IS NOT NULL AND auth.uid() != p_user_id AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only search messages for yourself';
    END IF;

    RETURN QUERY SELECT * FROM internal.search_chat_messages(p_chat_id, p_user_id, p_query, p_limit);
END;
$$;

-- Fix BEFORE INSERT UPSERT guard order so existing chats fall through to
-- ON CONFLICT DO UPDATE (where UPDATE RLS applies) instead of failing early.
CREATE OR REPLACE FUNCTION internal.fn_guard_chat_creation_billing()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, internal, pg_temp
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

    IF NEW.type = 'one_on_one' THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.created_by);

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

-- Increase connected heartbeat watchdog timeout from 30s to 90s for mobile Doze resilience
CREATE OR REPLACE FUNCTION public.cron_cleanup_stale_calls()
RETURNS VOID
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE public.call_sessions
    SET status = 'missed',
        ended_at = NOW(),
        updated_at = NOW()
    WHERE (status = 'calling' AND started_at < NOW() - INTERVAL '50 seconds')
       OR (status = 'ringing' AND started_at < NOW() - INTERVAL '60 seconds');

    UPDATE public.call_sessions
    SET status = 'failed',
        ended_at = NOW(),
        updated_at = NOW()
    WHERE status = 'connecting'
      AND updated_at < NOW() - INTERVAL '60 seconds';

    UPDATE public.call_sessions
    SET status = 'ended',
        ended_at = NOW(),
        duration_seconds = COALESCE(
            GREATEST(0, EXTRACT(EPOCH FROM (NOW() - COALESCE(connected_at, started_at, NOW())))::INT),
            0
        ),
        updated_at = NOW()
    WHERE status = 'connected'
      AND COALESCE(last_heartbeat_at, connected_at, started_at) < NOW() - INTERVAL '90 seconds';

    DELETE FROM public.call_signals
    WHERE created_at < NOW() - INTERVAL '10 minutes';
END;
$$;
