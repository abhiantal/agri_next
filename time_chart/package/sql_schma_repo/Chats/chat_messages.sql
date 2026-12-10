-- ============================================================
-- 📁 FILE 22: CHAT MESSAGES TABLE
-- Messages with replies, forwards, reactions, shared content
-- Shared content stores only ID reference (no data duplication)
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.chat_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID NOT NULL REFERENCES public.chats(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL,

    -- Message type
    type TEXT NOT NULL DEFAULT 'text' CHECK (type IN (
        'text', 'image', 'video', 'audio', 'voice', 'document',
        'location', 'contact', 'shared_content', 'system', 'call'
    )),

    -- Content
    text_content TEXT,

    -- Flexible data (location coords, contact info, etc.)
    metadata JSONB DEFAULT '{}'::jsonb,

    -- Reply
    reply_to_id UUID REFERENCES public.chat_messages(id) ON DELETE SET NULL,

    -- Forward
    forwarded_from_message_id UUID,
    forward_count INTEGER DEFAULT 0,

    -- ============================================================
    -- SHARED CONTENT (task, goal, diary, bucket, post, profile)
    -- Stores ONLY references - NO data duplication
    -- Client fetches live data using these IDs
    -- ============================================================
    shared_content_type TEXT CHECK (shared_content_type IN (
        'day_task', 'weekly_task', 'long_goal',
        'bucket_model', 'diary_entry', 'post', 'profile',
        'chat_task', 'chat_poll', NULL
    )),
    shared_content_id UUID,

    -- System events
    system_event_type TEXT CHECK (system_event_type IN (
        'chat_created', 'member_joined', 'member_left',
        'member_added', 'member_removed', 'member_promoted',
        'member_demoted', 'name_changed', 'avatar_changed',
        'disappearing_enabled', 'disappearing_disabled', NULL
    )),
    system_event_data JSONB,

    -- Reactions (inline JSONB instead of separate table)
    -- Format: {"👍": ["user-id-1", "user-id-2"], "❤️": ["user-id-3"]}
    reactions JSONB DEFAULT '{}'::jsonb,

    -- Mentions
    mentioned_user_ids JSONB DEFAULT '{"items": []}'::jsonb,

    -- State
    is_edited BOOLEAN DEFAULT false,
    is_deleted BOOLEAN DEFAULT false,
    is_pinned BOOLEAN DEFAULT false,
    pinned_at TIMESTAMPTZ,
    pinned_by UUID,
    status TEXT DEFAULT 'sent' CHECK (status IN ('sending', 'sent', 'delivered', 'read', 'failed')),

    -- Timestamps
    sent_at TIMESTAMPTZ DEFAULT NOW(),
    edited_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_chat_messages_chat_sent ON public.chat_messages(chat_id, sent_at DESC);
CREATE INDEX IF NOT EXISTS idx_chat_messages_sender ON public.chat_messages(sender_id);
CREATE INDEX IF NOT EXISTS idx_chat_messages_reply ON public.chat_messages(reply_to_id) WHERE reply_to_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_chat_messages_pinned ON public.chat_messages(chat_id) WHERE is_pinned = true;
CREATE INDEX IF NOT EXISTS idx_chat_messages_not_deleted ON public.chat_messages(chat_id, sent_at DESC) WHERE is_deleted = false;
CREATE INDEX IF NOT EXISTS idx_chat_messages_shared ON public.chat_messages(shared_content_type, shared_content_id) WHERE shared_content_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_chat_messages_expires ON public.chat_messages(expires_at) WHERE expires_at IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_chat_messages_mentions ON public.chat_messages USING GIN(mentioned_user_ids) WHERE mentioned_user_ids IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_chat_messages_type ON public.chat_messages(chat_id, type);
CREATE INDEX IF NOT EXISTS idx_chat_messages_search ON public.chat_messages USING GIN(to_tsvector('english', COALESCE(text_content, '')));

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.chat_messages ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    DROP POLICY IF EXISTS "chat_messages_sender_all" ON public.chat_messages;
    CREATE POLICY "chat_messages_sender_all" ON public.chat_messages
        FOR ALL
        USING (
            sender_id = auth.uid() AND
            internal.is_chat_member(chat_id)
        )
        WITH CHECK (
            sender_id = auth.uid() AND
            internal.is_chat_member(chat_id)
        );

    DROP POLICY IF EXISTS "chat_messages_member_select" ON public.chat_messages;
    CREATE POLICY "chat_messages_member_select" ON public.chat_messages
        FOR SELECT
        USING (
            internal.is_chat_member(chat_id)
        );

    DROP POLICY IF EXISTS "chat_messages_member_update" ON public.chat_messages;
    CREATE POLICY "chat_messages_member_update" ON public.chat_messages
        FOR UPDATE
        USING (
            internal.is_chat_member(chat_id)
        )
        WITH CHECK (
            internal.is_chat_member(chat_id)
        );
END $$;

-- ============================================================
-- FUNCTION: Set chat message defaults (status sending -> sent, disappearing expires_at)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.set_chat_message_defaults()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_disappearing BOOLEAN;
    v_duration INT;
BEGIN
    -- Transition initial sending status to sent
    IF NEW.status = 'sending' THEN
        NEW.status := 'sent';
    END IF;

    -- Calculate expires_at for disappearing messages BEFORE insert
    IF NEW.expires_at IS NULL THEN
        SELECT disappearing_messages, disappearing_duration
        INTO v_disappearing, v_duration
        FROM public.chats
        WHERE id = NEW.chat_id;

        IF v_disappearing IS TRUE AND v_duration IS NOT NULL AND v_duration > 0 THEN
            NEW.expires_at := COALESCE(NEW.sent_at, NOW()) + (v_duration * INTERVAL '1 second');
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

-- Keep backward compatible alias if needed
CREATE OR REPLACE FUNCTION internal.acknowledge_message_receipt()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN internal.set_chat_message_defaults();
END;
$$;

-- ============================================================
-- FUNCTION: Handle message changes (update unread counts)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.on_chat_message_change()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        -- Update chat last_message_at
        UPDATE public.chats
        SET last_message_at = NEW.sent_at, updated_at = NOW()
        WHERE id = NEW.chat_id;

        -- Self-healing for 1:1 chats: Ensure both members exist and are active
        IF EXISTS (SELECT 1 FROM public.chats WHERE id = NEW.chat_id AND type = 'one_on_one') THEN
            -- Ensure sender is member
            INSERT INTO public.chat_members (chat_id, user_id, role, is_active, is_archived, is_blocked)
            VALUES (NEW.chat_id, NEW.sender_id, 'member', true, false, false)
            ON CONFLICT (chat_id, user_id) DO UPDATE SET is_active = true, updated_at = NOW();

            -- If recipient is in metadata or message metadata, ensure recipient is member
            INSERT INTO public.chat_members (chat_id, user_id, role, is_active, is_archived, is_blocked)
            SELECT NEW.chat_id, (m.other_uid)::uuid, 'member', true, false, false
            FROM (
                SELECT 
                    CASE 
                        WHEN (metadata->>'user1_id') = NEW.sender_id::text THEN metadata->>'user2_id'
                        WHEN (metadata->>'user2_id') = NEW.sender_id::text THEN metadata->>'user1_id'
                        WHEN (metadata->>'other_user_id') != NEW.sender_id::text THEN metadata->>'other_user_id'
                        WHEN (NEW.metadata->>'receiver_id') IS NOT NULL AND (NEW.metadata->>'receiver_id') != NEW.sender_id::text THEN NEW.metadata->>'receiver_id'
                        ELSE NULL
                    END as other_uid
                FROM public.chats WHERE id = NEW.chat_id
            ) m
            WHERE m.other_uid IS NOT NULL
            ON CONFLICT (chat_id, user_id) DO UPDATE SET is_active = true, is_archived = false, updated_at = NOW();
        END IF;

        -- Reactivate and increment unread for 1:1 members, increment unread for active members
        UPDATE public.chat_members
        SET
            is_active = true, -- Re-activate if it was soft-deleted (for 1:1)
            is_archived = false, -- Unarchive if new message arrives (like WhatsApp)
            unread_count = unread_count + 1,
            unread_mentions = CASE
                WHEN NEW.mentioned_user_ids IS NOT NULL
                     AND (NEW.mentioned_user_ids->'items') ? (chat_members.user_id::text)
                THEN unread_mentions + 1
                ELSE unread_mentions
            END,
            updated_at = NOW()
        WHERE chat_id = NEW.chat_id
          AND user_id != NEW.sender_id
          AND (
            is_active = true 
            OR 
            EXISTS (SELECT 1 FROM public.chats WHERE id = NEW.chat_id AND type = 'one_on_one')
          );

        RETURN NEW;

    ELSIF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$$;

-- ============================================================
-- NOTE: send_chat_message and share_content_in_chat 
-- have been removed. Use standard supabase .insert() instead.
-- ============================================================

-- ============================================================
-- NOTE: get_shared_content_data has been removed.
-- The Flutter client is now responsible for fetching shared
-- content data dynamically using shared_content_type and 
-- shared_content_id to keep the database lean and scalable.
-- ============================================================

-- ============================================================
-- FUNCTION: Toggle reaction
-- ============================================================
DROP FUNCTION IF EXISTS public.toggle_message_reaction(UUID, UUID, TEXT);
DROP FUNCTION IF EXISTS internal.toggle_message_reaction(UUID, UUID, TEXT);

CREATE OR REPLACE FUNCTION internal.toggle_message_reaction(
    p_message_id UUID,
    p_user_id UUID,
    p_emoji TEXT
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_message RECORD;
    v_reactions JSONB;
    v_emoji_users JSONB;
    v_action TEXT;
BEGIN
    -- Get message
    SELECT * INTO v_message
    FROM public.chat_messages
    WHERE id = p_message_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Message not found';
    END IF;

    -- Check if user is chat member
    IF NOT EXISTS(
        SELECT 1 FROM public.chat_members
        WHERE chat_id = v_message.chat_id AND user_id = p_user_id AND is_active = true
    ) THEN
        RAISE EXCEPTION 'You are not a member of this chat';
    END IF;

    v_reactions := COALESCE(v_message.reactions, '{}'::jsonb);
    v_emoji_users := COALESCE(v_reactions->p_emoji, '[]'::jsonb);

    -- Toggle reaction
    IF v_emoji_users @> to_jsonb(p_user_id::text) THEN
        -- Remove user from emoji
        v_emoji_users := (
            SELECT COALESCE(jsonb_agg(u), '[]'::jsonb)
            FROM jsonb_array_elements_text(v_emoji_users) u
            WHERE u != p_user_id::text
        );
        v_action := 'removed';
    ELSE
        -- Add user to emoji
        v_emoji_users := v_emoji_users || to_jsonb(p_user_id::text);
        v_action := 'added';
    END IF;

    -- Update or remove emoji key
    IF jsonb_array_length(v_emoji_users) = 0 THEN
        v_reactions := v_reactions - p_emoji;
    ELSE
        v_reactions := jsonb_set(v_reactions, ARRAY[p_emoji], v_emoji_users);
    END IF;

    -- Update message
    UPDATE public.chat_messages
    SET reactions = v_reactions, updated_at = NOW()
    WHERE id = p_message_id;

    RETURN jsonb_build_object(
        'success', true,
        'action', v_action,
        'emoji', p_emoji,
        'reactions', v_reactions
    );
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

-- ============================================================
-- NOTE: edit, delete, and pin functions have been removed.
-- Use standard supabase .update() instead.
-- ============================================================

-- ============================================================
-- FUNCTION: Get chat messages
-- ============================================================
DROP FUNCTION IF EXISTS public.get_chat_messages(UUID, UUID, INTEGER, UUID);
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
    -- Validate caller & membership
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

-- ============================================================
-- FUNCTION: Delete message for me (Per-user soft delete)
-- ============================================================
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

REVOKE EXECUTE ON FUNCTION public.delete_message_for_me(UUID) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.delete_message_for_me(UUID) FROM anon;
GRANT EXECUTE ON FUNCTION public.delete_message_for_me(UUID) TO authenticated;

-- ============================================================
-- FUNCTION: Cleanup disappearing messages
-- ============================================================
CREATE OR REPLACE FUNCTION public.cleanup_disappearing_messages()
RETURNS INTEGER
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_deleted INTEGER;
BEGIN
    WITH deleted AS (
        DELETE FROM public.chat_messages
        WHERE expires_at IS NOT NULL AND expires_at < NOW()
        RETURNING id
    )
    SELECT COUNT(*) INTO v_deleted FROM deleted;

    RETURN v_deleted;
END;
$$;

-- ============================================================
-- FUNCTION: Search messages
-- ============================================================
DROP FUNCTION IF EXISTS public.search_chat_messages(UUID, UUID, TEXT, INTEGER);
DROP FUNCTION IF EXISTS internal.search_chat_messages(UUID, UUID, TEXT, INTEGER);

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
    -- Validate caller & membership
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

-- ============================================================
-- FUNCTION & TRIGGER: Guard Message Updates (Anti-Tampering)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_message_update()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    -- Prevent identity spoofing on any message update
    IF (auth.uid() IS NOT NULL AND auth.role() != 'service_role') THEN
        IF NEW.chat_id IS DISTINCT FROM OLD.chat_id
           OR NEW.sender_id IS DISTINCT FROM OLD.sender_id
           OR NEW.type IS DISTINCT FROM OLD.type
           OR NEW.shared_content_type IS DISTINCT FROM OLD.shared_content_type
           OR NEW.shared_content_id IS DISTINCT FROM OLD.shared_content_id THEN
            RAISE EXCEPTION 'Unauthorized: Immutable message fields cannot be altered';
        END IF;
    END IF;

    -- If caller is the sender or service_role, allow message edits and deletion
    IF auth.uid() IS NULL OR auth.uid() = OLD.sender_id OR auth.role() = 'service_role' THEN
        RETURN NEW;
    END IF;

    -- If caller is NOT the sender:
    -- Cannot edit someone else's text content or mark edited
    IF NEW.text_content IS DISTINCT FROM OLD.text_content AND NEW.is_deleted = OLD.is_deleted THEN
        RAISE EXCEPTION 'Unauthorized: You cannot edit another user''s message text';
    END IF;
    IF NEW.is_edited IS DISTINCT FROM OLD.is_edited THEN
        RAISE EXCEPTION 'Unauthorized: You cannot alter another user''s edit flag';
    END IF;

    -- If marking is_deleted = true (moderation), caller must be admin or owner of the chat
    IF NEW.is_deleted IS TRUE AND OLD.is_deleted IS FALSE THEN
        IF NOT internal.is_chat_admin_or_owner(OLD.chat_id, auth.uid()) THEN
            RAISE EXCEPTION 'Unauthorized: Only chat admins or owners can delete other members'' messages';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

-- ============================================================
-- TRIGGERS
-- ============================================================
DO $$
BEGIN
    DROP TRIGGER IF EXISTS update_chat_messages_updated_at ON public.chat_messages;
    CREATE TRIGGER update_chat_messages_updated_at
        BEFORE UPDATE ON public.chat_messages
        FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trg_acknowledge_message_receipt ON public.chat_messages;
    DROP TRIGGER IF EXISTS trg_set_chat_message_defaults ON public.chat_messages;
    CREATE TRIGGER trg_set_chat_message_defaults
        BEFORE INSERT ON public.chat_messages
        FOR EACH ROW
        EXECUTE FUNCTION internal.set_chat_message_defaults();

    DROP TRIGGER IF EXISTS trg_guard_message_update ON public.chat_messages;
    CREATE TRIGGER trg_guard_message_update
        BEFORE UPDATE ON public.chat_messages
        FOR EACH ROW
        EXECUTE FUNCTION internal.fn_guard_message_update();

    DROP TRIGGER IF EXISTS trg_chat_message_change ON public.chat_messages;
    CREATE TRIGGER trg_chat_message_change
        AFTER INSERT OR UPDATE OR DELETE ON public.chat_messages
        FOR EACH ROW
        EXECUTE FUNCTION internal.on_chat_message_change();
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;
GRANT ALL ON TABLE public.chat_messages TO authenticated;
GRANT EXECUTE ON FUNCTION public.toggle_message_reaction(UUID, UUID, TEXT) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION internal.toggle_message_reaction(UUID, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.toggle_message_reaction(UUID, UUID, TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.get_chat_messages(UUID, UUID, INTEGER, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.search_chat_messages(UUID, UUID, TEXT, INTEGER) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION internal.search_chat_messages(UUID, UUID, TEXT, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.search_chat_messages(UUID, UUID, TEXT, INTEGER) TO service_role, postgres;

-- [Administrative/Internal]
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;
REVOKE EXECUTE ON FUNCTION public.cleanup_disappearing_messages() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_disappearing_messages() TO service_role, postgres;
REVOKE EXECUTE ON FUNCTION internal.on_chat_message_change() FROM authenticated, anon;
REVOKE EXECUTE ON FUNCTION internal.acknowledge_message_receipt() FROM authenticated, anon;
-- ============================================================
-- Note: internal.is_shared_in_my_chats() is centrally defined in Chats/chat_shared_functions.sql

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.chat_messages table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • update_chat_messages_updated_at';
    RAISE NOTICE '     • trigger_on_chat_message_change';
    RAISE NOTICE '   - 4 functions:';
    RAISE NOTICE '     • on_chat_message_change()';
    RAISE NOTICE '     • toggle_message_reaction()';
    RAISE NOTICE '     • get_chat_messages()';
    RAISE NOTICE '     • cleanup_disappearing_messages()';
    RAISE NOTICE '     • search_chat_messages()';
    RAISE NOTICE '   - 2 RLS policies';
    RAISE NOTICE '   - 10 indexes';
    RAISE NOTICE '';
    RAISE NOTICE '   📌 Shared Content Note:';
    RAISE NOTICE '   - Only stores content_type + content_id (NO data duplication)';
    RAISE NOTICE '   - Client fetches live data using get_shared_content_data()';
    RAISE NOTICE '   - Optional snapshot mode for offline/deleted content';
END $$;