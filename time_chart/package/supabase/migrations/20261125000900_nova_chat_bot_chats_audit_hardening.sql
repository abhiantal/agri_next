-- ============================================================================
-- MIGRATION: 20261125000900_nova_chat_bot_chats_audit_hardening.sql
-- Purpose  : Idempotent, non-destructive security, RLS, trigger, notification,
--            billing, and storage hardening for the Chats & Community module
--            (public.chats, public.chat_members, public.chat_messages,
--             public.chat_message_attachments, public.chat_invites,
--             public.community_reports, storage.objects chat-media,
--             internal chat helpers, billing & notification triggers).
--            Note: nova_chat_bot stores session history locally via SQLite
--            with no dedicated Supabase Postgres tables.
-- Notes    : Zero tables, columns, or signatures dropped; zero user data modified.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================================
-- 1. INTERNAL CHAT SECURITY HELPERS (search_path + active non-blocked checks)
-- ============================================================================
CREATE OR REPLACE FUNCTION internal.is_chat_creator(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.chats
        WHERE id = p_chat_id
          AND created_by = p_user_id
    );
END;
$$;

ALTER FUNCTION internal.is_chat_creator(UUID, UUID) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_creator(UUID, UUID) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION internal.is_chat_member(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id = p_chat_id
          AND user_id = p_user_id
          AND (is_active IS NOT FALSE)
          AND (is_blocked IS NULL OR is_blocked = false)
    );
END;
$$;

ALTER FUNCTION internal.is_chat_member(UUID, UUID) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_member(UUID, UUID) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION internal.is_chat_admin_or_owner(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.chats
        WHERE id = p_chat_id
          AND created_by = p_user_id
    ) OR EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id = p_chat_id
          AND user_id = p_user_id
          AND role IN ('owner', 'admin')
          AND is_active = true
          AND (is_blocked IS NULL OR is_blocked = false)
    );
END;
$$;

ALTER FUNCTION internal.is_chat_admin_or_owner(UUID, UUID) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_admin_or_owner(UUID, UUID) TO postgres, service_role, authenticated;

CREATE OR REPLACE FUNCTION internal.is_shared_in_my_chats(
    content_id UUID,
    content_type TEXT
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1
        FROM public.chat_messages cm
        JOIN public.chat_members cmem ON cmem.chat_id = cm.chat_id
        WHERE cmem.user_id = auth.uid()
          AND cmem.is_active = true
          AND (cmem.is_blocked IS NULL OR cmem.is_blocked = false)
          AND cm.shared_content_id = content_id
          AND cm.shared_content_type = content_type
          AND (cm.is_deleted IS NULL OR cm.is_deleted = false)
    );
END;
$$;

ALTER FUNCTION internal.is_shared_in_my_chats(UUID, TEXT) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_shared_in_my_chats(UUID, TEXT) TO postgres, service_role, authenticated;

-- ============================================================================
-- 2. PUBLIC.CHATS — REVOKE DIRECT INTERNAL EXEC & HARDEN PUBLIC RPCS
-- ============================================================================
CREATE OR REPLACE FUNCTION public.mark_chat_as_read(
    p_chat_id UUID,
    p_user_id UUID
)
RETURNS VOID
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_last_message_id UUID;
BEGIN
    IF auth.uid() IS NOT NULL AND auth.uid() != p_user_id THEN
        RAISE EXCEPTION 'Unauthorized: You can only mark your own chats as read';
    END IF;
    IF NOT internal.is_chat_member(p_chat_id, p_user_id) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You are not an active member of this chat';
    END IF;

    SELECT id INTO v_last_message_id
    FROM public.chat_messages
    WHERE chat_id = p_chat_id AND is_deleted = false
    ORDER BY sent_at DESC
    LIMIT 1;

    UPDATE public.chat_members
    SET
        last_read_message_id = v_last_message_id,
        last_read_at = NOW(),
        unread_count = 0,
        unread_mentions = 0,
        updated_at = NOW()
    WHERE chat_id = p_chat_id AND user_id = p_user_id;

    UPDATE public.chat_messages
    SET status = 'read', updated_at = NOW()
    WHERE chat_id = p_chat_id
      AND sender_id != p_user_id
      AND status != 'read';
END;
$$;

CREATE OR REPLACE FUNCTION public.get_user_chats(
    p_user_id UUID,
    p_limit INTEGER DEFAULT 20,
    p_offset INTEGER DEFAULT 0,
    p_include_archived BOOLEAN DEFAULT FALSE
)
RETURNS TABLE (
    chat_id UUID,
    chat_type TEXT,
    chat_name TEXT,
    chat_avatar TEXT,
    last_message_at TIMESTAMPTZ,
    unread_count INTEGER,
    unread_mentions INTEGER,
    is_pinned BOOLEAN,
    is_muted BOOLEAN,
    is_archived BOOLEAN,
    member_role TEXT,
    total_members INTEGER
)
SECURITY INVOKER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND auth.uid() != p_user_id AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only view your own chats';
    END IF;

    RETURN QUERY
    SELECT
        c.id as chat_id,
        c.type as chat_type,
        c.name as chat_name,
        c.avatar as chat_avatar,
        c.last_message_at,
        cm.unread_count,
        cm.unread_mentions,
        cm.is_pinned,
        cm.is_muted,
        cm.is_archived,
        cm.role as member_role,
        c.total_members
    FROM public.chats c
    JOIN public.chat_members cm ON cm.chat_id = c.id
    WHERE cm.user_id = p_user_id
      AND cm.is_active = true
      AND (p_include_archived OR cm.is_archived = false)
    ORDER BY cm.is_pinned DESC, c.last_message_at DESC NULLS LAST
    LIMIT p_limit OFFSET p_offset;
END;
$$;

DO $$
BEGIN
    IF to_regprocedure('internal.get_or_create_direct_chat(uuid,uuid,jsonb)') IS NOT NULL THEN
        REVOKE EXECUTE ON FUNCTION internal.get_or_create_direct_chat(UUID, UUID, JSONB) FROM PUBLIC, anon, authenticated;
        GRANT EXECUTE ON FUNCTION internal.get_or_create_direct_chat(UUID, UUID, JSONB) TO service_role, postgres;
    END IF;
    IF to_regprocedure('internal.create_group_chat(uuid,text,uuid[],text,text)') IS NOT NULL THEN
        REVOKE EXECUTE ON FUNCTION internal.create_group_chat(UUID, TEXT, UUID[], TEXT, TEXT) FROM PUBLIC, anon, authenticated;
        GRANT EXECUTE ON FUNCTION internal.create_group_chat(UUID, TEXT, UUID[], TEXT, TEXT) TO service_role, postgres;
    END IF;
    IF to_regprocedure('internal.delete_chat(uuid,uuid)') IS NOT NULL THEN
        REVOKE EXECUTE ON FUNCTION internal.delete_chat(UUID, UUID) FROM PUBLIC, anon, authenticated;
        GRANT EXECUTE ON FUNCTION internal.delete_chat(UUID, UUID) TO service_role, postgres;
    END IF;
END $$;

-- ============================================================================
-- 3. PUBLIC.CHAT_MEMBERS — ROLE ESCALATION & SELF-UNBAN PROTECTION
-- ============================================================================
DO $$
BEGIN
    DROP POLICY IF EXISTS "chat_members_own_insert" ON public.chat_members;
    CREATE POLICY "chat_members_own_insert" ON public.chat_members FOR INSERT
        WITH CHECK (
            user_id = auth.uid() AND
            role = 'member' AND
            is_active = true AND
            is_blocked = false AND
            EXISTS (
                SELECT 1 FROM public.chats
                WHERE chats.id = chat_members.chat_id
                  AND chats.type IN ('group', 'community', 'community_channel')
                  AND chats.visibility = 'public'
            )
        );
END $$;

CREATE OR REPLACE FUNCTION internal.fn_guard_chat_member_update()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NULL OR auth.role() = 'service_role' THEN
        RETURN NEW;
    END IF;

    IF NEW.chat_id IS DISTINCT FROM OLD.chat_id OR NEW.user_id IS DISTINCT FROM OLD.user_id THEN
        RAISE EXCEPTION 'Unauthorized: Cannot reassign chat member identity';
    END IF;

    IF internal.is_chat_admin_or_owner(OLD.chat_id, auth.uid()) THEN
        RETURN NEW;
    END IF;

    IF NEW.role IS DISTINCT FROM OLD.role THEN
        RAISE EXCEPTION 'Unauthorized: Only chat admins or owners can change member roles';
    END IF;
    IF NEW.is_blocked IS DISTINCT FROM OLD.is_blocked THEN
        RAISE EXCEPTION 'Unauthorized: Only chat admins or owners can modify block status';
    END IF;
    IF OLD.is_blocked = true AND NEW.is_active = true AND OLD.is_active = false THEN
        RAISE EXCEPTION 'Unauthorized: Blocked users cannot reactivate membership';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_chat_member_update ON public.chat_members;
CREATE TRIGGER trg_guard_chat_member_update
    BEFORE UPDATE ON public.chat_members
    FOR EACH ROW EXECUTE FUNCTION internal.fn_guard_chat_member_update();

-- ============================================================================
-- 4. PUBLIC.CHAT_MESSAGES & ATTACHMENTS — IDOR & IMMUTABLE FIELD GUARDS
-- ============================================================================
CREATE OR REPLACE FUNCTION public.get_chat_messages(
    p_chat_id UUID,
    p_user_id UUID,
    p_limit INTEGER DEFAULT 50,
    p_before_id UUID DEFAULT NULL
)
RETURNS TABLE (
    id UUID,
    chat_id UUID,
    sender_id UUID,
    type TEXT,
    text_content TEXT,
    metadata JSONB,
    reply_to_id UUID,
    shared_content_type TEXT,
    shared_content_id UUID,
    reactions JSONB,
    is_edited BOOLEAN,
    is_deleted BOOLEAN,
    is_pinned BOOLEAN,
    sent_at TIMESTAMPTZ
)
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND auth.uid() != p_user_id AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only fetch messages for yourself';
    END IF;
    IF NOT EXISTS(
        SELECT 1 FROM public.chat_members
        WHERE chat_members.chat_id = p_chat_id
          AND user_id = p_user_id
          AND is_active = true
          AND (is_blocked IS NULL OR is_blocked = false)
    ) THEN
        RAISE EXCEPTION 'You are not a member of this chat';
    END IF;

    RETURN QUERY
    SELECT
        m.id, m.chat_id, m.sender_id, m.type, m.text_content,
        m.metadata, m.reply_to_id, m.shared_content_type, m.shared_content_id,
        m.reactions, m.is_edited, m.is_deleted,
        m.is_pinned, m.sent_at
    FROM public.chat_messages m
    WHERE m.chat_id = p_chat_id
      AND m.is_deleted = false
      AND (p_before_id IS NULL OR m.sent_at < (
          SELECT sent_at FROM public.chat_messages WHERE chat_messages.id = p_before_id
      ))
    ORDER BY m.sent_at DESC
    LIMIT p_limit;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_message_for_me(p_message_id UUID)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_chat_id UUID;
    v_meta JSONB;
    v_deleted_users JSONB;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    SELECT chat_id, COALESCE(metadata, '{}'::jsonb)
    INTO v_chat_id, v_meta
    FROM public.chat_messages
    WHERE id = p_message_id;

    IF NOT FOUND THEN
        RETURN FALSE;
    END IF;

    IF NOT internal.is_chat_member(v_chat_id, v_user_id) THEN
        RAISE EXCEPTION 'Unauthorized: You are not a member of this chat';
    END IF;

    v_deleted_users := COALESCE(v_meta->'deleted_for_users', '[]'::jsonb);
    IF NOT (v_deleted_users @> to_jsonb(v_user_id::text)) THEN
        v_deleted_users := v_deleted_users || to_jsonb(v_user_id::text);
        v_meta := jsonb_set(v_meta, '{deleted_for_users}', v_deleted_users);

        UPDATE public.chat_messages
        SET metadata = v_meta, updated_at = NOW()
        WHERE id = p_message_id;
    END IF;

    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION internal.search_chat_messages(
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
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND auth.uid() != p_user_id AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only search messages for yourself';
    END IF;
    IF NOT EXISTS(
        SELECT 1 FROM public.chat_members
        WHERE chat_members.chat_id = p_chat_id
          AND user_id = p_user_id
          AND is_active = true
          AND (is_blocked IS NULL OR is_blocked = false)
    ) THEN
        RAISE EXCEPTION 'You are not a member of this chat';
    END IF;

    RETURN QUERY
    SELECT
        m.id, m.sender_id, m.text_content, m.sent_at,
        ts_rank(to_tsvector('english', COALESCE(m.text_content, '')), plainto_tsquery('english', p_query)) as rank
    FROM public.chat_messages m
    WHERE m.chat_id = p_chat_id
      AND m.is_deleted = false
      AND to_tsvector('english', COALESCE(m.text_content, '')) @@ plainto_tsquery('english', p_query)
    ORDER BY rank DESC, m.sent_at DESC
    LIMIT p_limit;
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
SECURITY INVOKER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND auth.uid() != p_user_id AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only search messages for yourself';
    END IF;

    RETURN QUERY SELECT * FROM internal.search_chat_messages(p_chat_id, p_user_id, p_query, p_limit);
END;
$$;

CREATE OR REPLACE FUNCTION internal.fn_guard_message_update()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF (auth.uid() IS NOT NULL AND auth.role() != 'service_role') THEN
        IF NEW.chat_id IS DISTINCT FROM OLD.chat_id
           OR NEW.sender_id IS DISTINCT FROM OLD.sender_id
           OR NEW.type IS DISTINCT FROM OLD.type
           OR NEW.shared_content_type IS DISTINCT FROM OLD.shared_content_type
           OR NEW.shared_content_id IS DISTINCT FROM OLD.shared_content_id THEN
            RAISE EXCEPTION 'Unauthorized: Immutable message fields cannot be altered';
        END IF;
    END IF;

    IF auth.uid() IS NULL OR auth.uid() = OLD.sender_id OR auth.role() = 'service_role' THEN
        RETURN NEW;
    END IF;

    IF NEW.text_content IS DISTINCT FROM OLD.text_content AND NEW.is_deleted = OLD.is_deleted THEN
        RAISE EXCEPTION 'Unauthorized: You cannot edit another user''s message text';
    END IF;
    IF NEW.is_edited IS DISTINCT FROM OLD.is_edited THEN
        RAISE EXCEPTION 'Unauthorized: You cannot alter another user''s edit flag';
    END IF;

    IF NEW.is_deleted IS TRUE AND OLD.is_deleted IS FALSE THEN
        IF NOT internal.is_chat_admin_or_owner(OLD.chat_id, auth.uid()) THEN
            RAISE EXCEPTION 'Unauthorized: Only chat admins or owners can delete other members'' messages';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DO $$
BEGIN
    IF to_regprocedure('internal.toggle_message_reaction(uuid,uuid,text)') IS NOT NULL THEN
        REVOKE EXECUTE ON FUNCTION internal.toggle_message_reaction(UUID, UUID, TEXT) FROM PUBLIC, anon, authenticated;
        GRANT EXECUTE ON FUNCTION internal.toggle_message_reaction(UUID, UUID, TEXT) TO service_role, postgres;
    END IF;
    IF to_regprocedure('internal.search_chat_messages(uuid,uuid,text,integer)') IS NOT NULL THEN
        REVOKE EXECUTE ON FUNCTION internal.search_chat_messages(UUID, UUID, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
        GRANT EXECUTE ON FUNCTION internal.search_chat_messages(UUID, UUID, TEXT, INTEGER) TO service_role, postgres;
    END IF;
END $$;

CREATE OR REPLACE FUNCTION public.set_attachment_chat_id()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.chat_id IS NULL THEN
        SELECT chat_id INTO NEW.chat_id
        FROM public.chat_messages
        WHERE id = NEW.message_id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_chat_media_gallery(
    p_chat_id UUID,
    p_user_id UUID,
    p_type TEXT DEFAULT NULL,
    p_limit INTEGER DEFAULT 50,
    p_offset INTEGER DEFAULT 0
)
RETURNS TABLE (
    id UUID,
    message_id UUID,
    type TEXT,
    url TEXT,
    thumbnail_url TEXT,
    file_name TEXT,
    width INTEGER,
    height INTEGER,
    duration INTEGER,
    created_at TIMESTAMPTZ
)
SECURITY INVOKER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND auth.uid() != p_user_id AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: You can only view media galleries for yourself';
    END IF;
    IF NOT EXISTS(
        SELECT 1 FROM public.chat_members
        WHERE chat_members.chat_id = p_chat_id
          AND user_id = p_user_id
          AND is_active = true
          AND (is_blocked IS NULL OR is_blocked = false)
    ) THEN
        RAISE EXCEPTION 'You are not a member of this chat';
    END IF;

    RETURN QUERY
    SELECT
        a.id, a.message_id, a.type, a.url, a.thumbnail_url,
        a.file_name, a.width, a.height, a.duration, a.created_at
    FROM public.chat_message_attachments a
    JOIN public.chat_messages m ON m.id = a.message_id
    WHERE m.chat_id = p_chat_id
      AND m.is_deleted = false
      AND (p_type IS NULL OR a.type = p_type)
    ORDER BY a.created_at DESC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

REVOKE ALL ON TABLE public.chat_message_attachments FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.chat_message_attachments TO authenticated;
GRANT ALL ON TABLE public.chat_message_attachments TO service_role;
REVOKE EXECUTE ON FUNCTION public.set_attachment_chat_id() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_attachment_chat_id() TO postgres, service_role;

-- ============================================================================
-- 5. PUBLIC.CHAT_INVITES & PUBLIC.COMMUNITY_REPORTS HARDENING
-- ============================================================================
CREATE OR REPLACE FUNCTION public.join_chat_via_invite(
    p_user_id UUID DEFAULT auth.uid(),
    p_code TEXT DEFAULT NULL,
    p_invite_code TEXT DEFAULT NULL
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_effective_code TEXT;
    v_user_id UUID;
    v_invite RECORD;
BEGIN
    v_user_id := COALESCE(p_user_id, auth.uid());
    v_effective_code := COALESCE(p_code, p_invite_code);

    IF v_user_id IS NULL OR (auth.uid() IS NOT NULL AND auth.uid() != v_user_id AND auth.role() != 'service_role') THEN
        RETURN jsonb_build_object(
            'success', false,
            'error', 'Unauthorized: You can only join for yourself'
        );
    END IF;

    IF v_effective_code IS NULL THEN
        RETURN jsonb_build_object(
            'success', false,
            'error', 'No invite code provided'
        );
    END IF;

    SELECT * INTO v_invite
    FROM public.chat_invites
    WHERE code = v_effective_code
      AND is_active = true
      AND is_revoked = false
      AND (expires_at IS NULL OR expires_at > NOW())
      AND (max_uses IS NULL OR uses_count < max_uses)
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'success', false,
            'error', 'Invite not found, expired, or fully used'
        );
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id = v_invite.chat_id
          AND user_id = v_user_id
          AND is_blocked = true
    ) THEN
        RETURN jsonb_build_object(
            'success', false,
            'error', 'You cannot join this chat'
        );
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id = v_invite.chat_id
          AND user_id = v_user_id
          AND is_active = true
    ) THEN
        RETURN jsonb_build_object(
            'success', true,
            'chat_id', v_invite.chat_id,
            'role', v_invite.invited_role,
            'message', 'Already a member of this chat'
        );
    END IF;

    INSERT INTO public.chat_members (chat_id, user_id, role, invited_by)
    VALUES (v_invite.chat_id, v_user_id, v_invite.invited_role, v_invite.created_by)
    ON CONFLICT (chat_id, user_id) DO UPDATE SET
        is_active = true,
        role = v_invite.invited_role,
        joined_at = NOW(),
        invited_by = v_invite.created_by,
        updated_at = NOW();

    UPDATE public.chat_invites
    SET uses_count = uses_count + 1
    WHERE id = v_invite.id;

    INSERT INTO public.chat_messages (
        chat_id, sender_id, type,
        system_event_type, system_event_data
    ) VALUES (
        v_invite.chat_id, v_user_id, 'system',
        'member_joined',
        jsonb_build_object('user_id', v_user_id, 'via', 'invite')
    );

    RETURN jsonb_build_object(
        'success', true,
        'chat_id', v_invite.chat_id,
        'role', v_invite.invited_role,
        'message', 'Joined chat successfully'
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_chat_invite_by_code(
    p_code TEXT,
    p_invite_code TEXT DEFAULT NULL
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_effective_code TEXT;
    v_invite RECORD;
    v_chat RECORD;
BEGIN
    v_effective_code := COALESCE(p_code, p_invite_code);
    IF v_effective_code IS NULL THEN
        RETURN NULL;
    END IF;

    SELECT * INTO v_invite
    FROM public.chat_invites
    WHERE code = v_effective_code
      AND is_active = true
      AND is_revoked = false
      AND (expires_at IS NULL OR expires_at > NOW())
      AND (max_uses IS NULL OR uses_count < max_uses)
    LIMIT 1;

    IF NOT FOUND THEN
        RETURN NULL;
    END IF;

    SELECT id, name, avatar, type, total_members, description
    INTO v_chat
    FROM public.chats
    WHERE id = v_invite.chat_id;

    RETURN jsonb_build_object(
        'id', v_invite.id,
        'chat_id', v_invite.chat_id,
        'code', v_invite.code,
        'type', CASE
            WHEN v_invite.max_uses = 1 THEN 'one_time'
            WHEN v_invite.expires_at IS NOT NULL THEN 'temporary'
            ELSE 'multi_use'
        END,
        'created_by', v_invite.created_by,
        'max_uses', v_invite.max_uses,
        'used_count', v_invite.uses_count,
        'uses_count', v_invite.uses_count,
        'expires_at', v_invite.expires_at,
        'invited_role', v_invite.invited_role,
        'is_active', v_invite.is_active,
        'is_revoked', v_invite.is_revoked,
        'created_at', v_invite.created_at,
        'chat', jsonb_build_object(
            'id', v_chat.id,
            'name', v_chat.name,
            'avatar', v_chat.avatar,
            'type', v_chat.type,
            'total_members', v_chat.total_members,
            'description', v_chat.description
        )
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_invite_info(p_invite_code TEXT)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_invite RECORD;
    v_chat RECORD;
BEGIN
    SELECT * INTO v_invite
    FROM public.chat_invites
    WHERE code = p_invite_code
      AND is_active = true
      AND is_revoked = false;

    IF NOT FOUND THEN
        RETURN jsonb_build_object(
            'valid', false,
            'error', 'Invite not found or revoked'
        );
    END IF;

    IF v_invite.expires_at IS NOT NULL AND v_invite.expires_at < NOW() THEN
        RETURN jsonb_build_object(
            'valid', false,
            'error', 'Invite has expired'
        );
    END IF;

    IF v_invite.max_uses IS NOT NULL AND v_invite.uses_count >= v_invite.max_uses THEN
        RETURN jsonb_build_object(
            'valid', false,
            'error', 'Invite has reached maximum uses'
        );
    END IF;

    SELECT * INTO v_chat
    FROM public.chats
    WHERE id = v_invite.chat_id;

    RETURN jsonb_build_object(
        'valid', true,
        'chat_id', v_chat.id,
        'chat_name', v_chat.name,
        'chat_avatar', v_chat.avatar,
        'chat_type', v_chat.type,
        'total_members', v_chat.total_members,
        'invited_role', v_invite.invited_role,
        'expires_at', v_invite.expires_at
    );
END;
$$;

DO $$
BEGIN
    DROP POLICY IF EXISTS "Community admins can update reports" ON public.community_reports;
    CREATE POLICY "Community admins can update reports"
        ON public.community_reports
        FOR UPDATE
        TO authenticated
        USING (
            EXISTS (
                SELECT 1 FROM public.chat_members cm
                WHERE cm.chat_id = community_reports.chat_id
                  AND cm.user_id = auth.uid()
                  AND cm.role IN ('owner', 'admin')
                  AND cm.is_active = true
                  AND cm.is_blocked = false
            )
        )
        WITH CHECK (
            EXISTS (
                SELECT 1 FROM public.chat_members cm
                WHERE cm.chat_id = community_reports.chat_id
                  AND cm.user_id = auth.uid()
                  AND cm.role IN ('owner', 'admin')
                  AND cm.is_active = true
                  AND cm.is_blocked = false
            )
        );
END $$;

REVOKE ALL ON TABLE public.community_reports FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON TABLE public.community_reports TO authenticated;
GRANT ALL ON TABLE public.community_reports TO service_role;

-- ============================================================================
-- 6. BILLING & NOTIFICATION TRIGGERS HARDENING
-- ============================================================================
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
    IF auth.uid() IS NOT NULL AND auth.role() != 'service_role' AND NEW.created_by != auth.uid() THEN
        RAISE EXCEPTION 'Unauthorized: created_by must match authenticated user.';
    END IF;

    IF NEW.type = 'one_on_one' THEN
        RETURN NEW;
    END IF;

    IF EXISTS (SELECT 1 FROM public.chats WHERE id = NEW.id) THEN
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
    IF NEW.is_active IS NOT TRUE THEN
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE' AND OLD.is_active IS TRUE THEN
        RETURN NEW;
    END IF;

    SELECT type, created_by INTO v_chat_type, v_owner_id
    FROM public.chats
    WHERE id = NEW.chat_id;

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

CREATE OR REPLACE FUNCTION internal.handle_new_chat_message_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_sender_name TEXT;
  v_sender_avatar TEXT;
  v_chat_type TEXT;
  v_chat_name TEXT;
  v_content_summary TEXT;
  v_mentioned_ids UUID[] := '{}';
  v_reply_author_id UUID := NULL;
BEGIN
  IF NEW.type IN ('system', 'call') THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(display_name, username, 'Someone'), profile_url
  INTO v_sender_name, v_sender_avatar
  FROM public.user_profiles
  WHERE user_id = NEW.sender_id;

  v_sender_name := LEFT(COALESCE(v_sender_name, 'Someone'), 30);

  SELECT type, name
  INTO v_chat_type, v_chat_name
  FROM public.chats
  WHERE id = NEW.chat_id;

  v_content_summary := CASE
    WHEN NEW.type = 'text' THEN LEFT(COALESCE(NEW.text_content, ''), 100)
    WHEN NEW.type = 'image' THEN '📷 Image'
    WHEN NEW.type = 'video' THEN '🎥 Video'
    WHEN NEW.type = 'voice' THEN '🎤 Voice message'
    WHEN NEW.type = 'audio' THEN '🎵 Audio'
    WHEN NEW.type = 'document' THEN '📄 Document'
    WHEN NEW.type = 'location' THEN '📍 Shared location'
    WHEN NEW.type = 'contact' THEN '👤 Shared contact'
    WHEN NEW.type = 'shared_content' THEN '🔗 Shared content'
    ELSE 'New message'
  END;

  IF NEW.mentioned_user_ids IS NOT NULL
     AND jsonb_typeof(NEW.mentioned_user_ids->'items') = 'array'
     AND jsonb_array_length(NEW.mentioned_user_ids->'items') > 0 THEN
    SELECT COALESCE(ARRAY_AGG(m::uuid), '{}')
    INTO v_mentioned_ids
    FROM jsonb_array_elements_text(NEW.mentioned_user_ids->'items') AS m
    WHERE m ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  END IF;

  IF NEW.reply_to_id IS NOT NULL THEN
    SELECT sender_id INTO v_reply_author_id
    FROM public.chat_messages
    WHERE id = NEW.reply_to_id;

    IF v_reply_author_id IS NOT NULL
       AND v_reply_author_id != NEW.sender_id
       AND NOT (v_reply_author_id = ANY(v_mentioned_ids)) THEN
      INSERT INTO public.notification_queue (user_id, type, data, expires_at)
      VALUES (
        v_reply_author_id,
        'chat_message_reply',
        jsonb_build_object(
          'chat_id', NEW.chat_id,
          'message_id', NEW.id,
          'reply_to_id', NEW.reply_to_id,
          'screen', 'chat_room',
          'sender_avatar', v_sender_avatar,
          'sender_name', v_sender_name,
          'target_id', NEW.chat_id,
          'chat_name', v_chat_name,
          'chat_type', v_chat_type,
          'message', v_content_summary
        ),
        NOW() + INTERVAL '7 days'
      );
    END IF;
  END IF;

  INSERT INTO public.notification_queue (user_id, type, data, expires_at)
  SELECT
    cm.user_id,
    'chat_new_message',
    jsonb_build_object(
      'chat_id', NEW.chat_id,
      'message_id', NEW.id,
      'screen', 'chat_room',
      'sender_avatar', v_sender_avatar,
      'sender_name', v_sender_name,
      'target_id', NEW.chat_id,
      'chat_name', v_chat_name,
      'chat_type', v_chat_type,
      'message', v_content_summary
    ),
    NOW() + INTERVAL '7 days'
  FROM public.chat_members cm
  WHERE cm.chat_id = NEW.chat_id
    AND cm.user_id != NEW.sender_id
    AND cm.is_active = true
    AND cm.is_blocked = false
    AND cm.notification_level != 'none'
    AND (cm.is_muted IS NULL OR cm.is_muted = false)
    AND (cm.mute_until IS NULL OR cm.mute_until < NOW())
    AND NOT (cm.user_id = ANY(v_mentioned_ids))
    AND (v_reply_author_id IS NULL OR cm.user_id != v_reply_author_id);

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.trg_notify_chat_invite_modular()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
    v_inviter_name TEXT;
    v_sender_avatar TEXT;
    v_chat_name TEXT;
BEGIN
    SELECT COALESCE(display_name, username, 'Someone'), profile_url
    INTO v_inviter_name, v_sender_avatar
    FROM public.user_profiles
    WHERE user_id = NEW.invited_by
    LIMIT 1;

    v_inviter_name := LEFT(COALESCE(v_inviter_name, 'Someone'), 30);

    SELECT COALESCE(name, 'a chat') INTO v_chat_name
    FROM public.chats
    WHERE id = NEW.chat_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        NEW.user_id,
        'chat_invite_received',
        jsonb_build_object(
            'chat_id', NEW.chat_id,
            'screen', 'chat_room',
            'sender_avatar', v_sender_avatar,
            'sender_name', v_inviter_name,
            'target_id', NEW.chat_id,
            'title', v_chat_name
        ),
        NOW() + INTERVAL '7 days'
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_chat_invite_modular ON public.chat_members;
CREATE TRIGGER trg_chat_invite_modular
    AFTER INSERT ON public.chat_members
    FOR EACH ROW
    WHEN (NEW.invited_by IS NOT NULL AND NEW.user_id != NEW.invited_by)
    EXECUTE FUNCTION internal.trg_notify_chat_invite_modular();

CREATE OR REPLACE FUNCTION internal.trg_notify_chat_mention_modular()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
    v_sender_name TEXT;
    v_sender_avatar TEXT;
    v_chat_name TEXT;
BEGIN
    IF NEW.mentioned_user_ids IS NOT NULL
       AND jsonb_typeof(NEW.mentioned_user_ids->'items') = 'array'
       AND jsonb_array_length(NEW.mentioned_user_ids->'items') > 0 THEN

        SELECT COALESCE(display_name, username, 'Someone'), profile_url
        INTO v_sender_name, v_sender_avatar
        FROM public.user_profiles
        WHERE user_id = NEW.sender_id
        LIMIT 1;

        v_sender_name := LEFT(COALESCE(v_sender_name, 'Someone'), 30);

        SELECT COALESCE(name, 'Chat') INTO v_chat_name
        FROM public.chats
        WHERE id = NEW.chat_id;

        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        SELECT
          cm.user_id,
          'chat_mention',
          jsonb_build_object(
              'chat_id', NEW.chat_id,
              'message_id', NEW.id,
              'screen', 'chat_room',
              'sender_avatar', v_sender_avatar,
              'sender_name', v_sender_name,
              'target_id', NEW.chat_id,
              'title', v_chat_name,
              'message', LEFT(COALESCE(NEW.text_content, 'Check chat'), 80)
          ),
          NOW() + INTERVAL '7 days'
        FROM public.chat_members cm
        WHERE cm.chat_id = NEW.chat_id
          AND cm.user_id != NEW.sender_id
          AND cm.is_active = true
          AND cm.is_blocked = false
          AND cm.notification_level != 'none'
          AND (cm.mute_until IS NULL OR cm.mute_until < NOW())
          AND cm.user_id IN (
            SELECT m::uuid
            FROM jsonb_array_elements_text(NEW.mentioned_user_ids->'items') AS m
            WHERE m ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
          );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.trg_notify_chat_member_promoted()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
    v_chat_name TEXT;
BEGIN
    SELECT COALESCE(name, 'Chat') INTO v_chat_name
    FROM public.chats
    WHERE id = NEW.chat_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        NEW.user_id,
        'chat_member_promoted',
        jsonb_build_object(
            'chat_id', NEW.chat_id,
            'screen', 'chat_room',
            'target_id', NEW.chat_id,
            'title', v_chat_name,
            'role', NEW.role
        ),
        NOW() + INTERVAL '7 days'
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- 7. STORAGE.OBJECTS CHAT-MEDIA POLICIES — SAFE UUID REGEX GUARDS
-- ============================================================================
DO $$
BEGIN
    DROP POLICY IF EXISTS "storage_update_own_files" ON storage.objects;
    CREATE POLICY "storage_update_own_files"
    ON storage.objects
    FOR UPDATE
    TO authenticated
    USING (
        bucket_id IN (
            'user-avatars','bucket-media','daily-task-media',
            'weekly-task-media','long-goals-media','social-media',
            'chat-media','diary-media','notes-media'
        )
        AND (
            (string_to_array(name, '/'))[1] = auth.uid()::text
            OR (
                bucket_id = 'chat-media'
                AND (string_to_array(name, '/'))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                AND internal.is_chat_member(((string_to_array(name, '/'))[1])::uuid, auth.uid())
            )
            OR owner = auth.uid()
        )
    )
    WITH CHECK (
        bucket_id IN (
            'user-avatars','bucket-media','daily-task-media',
            'weekly-task-media','long-goals-media','social-media',
            'chat-media','diary-media','notes-media'
        )
        AND (
            (string_to_array(name, '/'))[1] = auth.uid()::text
            OR (
                bucket_id = 'chat-media'
                AND (string_to_array(name, '/'))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                AND internal.is_chat_member(((string_to_array(name, '/'))[1])::uuid, auth.uid())
            )
            OR owner = auth.uid()
        )
    );

    DROP POLICY IF EXISTS "storage_delete_own_files" ON storage.objects;
    CREATE POLICY "storage_delete_own_files"
    ON storage.objects
    FOR DELETE
    TO authenticated
    USING (
        bucket_id IN (
            'user-avatars','bucket-media','daily-task-media',
            'weekly-task-media','long-goals-media','social-media',
            'chat-media','diary-media','notes-media'
        )
        AND (
            (string_to_array(name, '/'))[1] = auth.uid()::text
            OR (
                bucket_id = 'chat-media'
                AND (string_to_array(name, '/'))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                AND internal.is_chat_member(((string_to_array(name, '/'))[1])::uuid, auth.uid())
            )
            OR owner = auth.uid()
        )
    );

    DROP POLICY IF EXISTS "storage_chat_media_read" ON storage.objects;
    CREATE POLICY "storage_chat_media_read"
    ON storage.objects
    FOR SELECT
    TO authenticated
    USING (
        bucket_id = 'chat-media'
        AND (
            (
                (string_to_array(name, '/'))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                AND internal.is_chat_member(((string_to_array(name, '/'))[1])::uuid, auth.uid())
            )
            OR (
                array_length(string_to_array(name, '/'), 1) >= 3
                AND (
                    (string_to_array(name, '/'))[1] = auth.uid()::text
                    OR (
                        (string_to_array(name, '/'))[2] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                        AND internal.is_chat_member(((string_to_array(name, '/'))[2])::uuid, auth.uid())
                    )
                )
            )
        )
    );
END $$;

DO $$
BEGIN
    RAISE NOTICE '✅ Migration 20261125000900 (nova_chat_bot & chats audit hardening) applied';
END $$;
