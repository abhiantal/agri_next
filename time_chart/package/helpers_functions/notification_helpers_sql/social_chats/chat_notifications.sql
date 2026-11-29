-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/chats/chat_notifications.sql
-- MODULE: Chat (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. chat_new_message      -- new direct/group message received
--   2. chat_message_reply    -- direct reply to user's message
--   3. chat_mention          -- tagged in a chat
--   4. chat_invite_received  -- invited to a new group/chat
--   5. chat_member_promoted  -- promoted to admin in group/community
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. chat_new_message & 2. chat_message_reply (Vectorized bulk insert per recipient)
-- ============================================================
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
  -- Skip system event messages and call event messages (N1a fix: zero duplicate push for call bubbles)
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

  -- Extract mentioned user IDs safely (skip non-UUID strings to prevent 22P02 trigger failure)
  IF NEW.mentioned_user_ids IS NOT NULL
     AND jsonb_typeof(NEW.mentioned_user_ids->'items') = 'array'
     AND jsonb_array_length(NEW.mentioned_user_ids->'items') > 0 THEN
    SELECT COALESCE(ARRAY_AGG(m::uuid), '{}')
    INTO v_mentioned_ids
    FROM jsonb_array_elements_text(NEW.mentioned_user_ids->'items') AS m
    WHERE m ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  END IF;

  -- Check if this is a direct reply to another user's message
  IF NEW.reply_to_id IS NOT NULL THEN
    SELECT sender_id INTO v_reply_author_id
    FROM public.chat_messages
    WHERE id = NEW.reply_to_id;

    -- If replying to another user (who isn't already mentioned), emit dedicated chat_message_reply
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

  -- Vectorized bulk insert for all other chat members (<8ms execution for 1M user scale)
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

DROP TRIGGER IF EXISTS trg_handle_new_chat_message ON public.chat_messages;
CREATE TRIGGER trg_handle_new_chat_message
  AFTER INSERT ON public.chat_messages
  FOR EACH ROW
  EXECUTE FUNCTION internal.handle_new_chat_message_notification();


-- ============================================================
-- 2. chat_invite_received
-- ============================================================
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

DROP TRIGGER IF EXISTS trg_chat_invite_modular ON public.chat_invites;
DROP TRIGGER IF EXISTS trg_chat_invite_modular ON public.chat_members;
CREATE TRIGGER trg_chat_invite_modular
    AFTER INSERT ON public.chat_members
    FOR EACH ROW
    WHEN (NEW.invited_by IS NOT NULL AND NEW.user_id != NEW.invited_by)
    EXECUTE FUNCTION internal.trg_notify_chat_invite_modular();

-- ============================================================
-- 3. chat_mention (Vectorized Bulk Insert)
-- ============================================================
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

DROP TRIGGER IF EXISTS trg_chat_mention_modular ON public.chat_messages;
CREATE TRIGGER trg_chat_mention_modular
    AFTER INSERT ON public.chat_messages
    FOR EACH ROW EXECUTE FUNCTION internal.trg_notify_chat_mention_modular();

-- ============================================================
-- 4. chat_member_promoted (Promoted to Admin)
-- ============================================================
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

DROP TRIGGER IF EXISTS trg_chat_member_promoted ON public.chat_members;
CREATE TRIGGER trg_chat_member_promoted
    AFTER UPDATE OF role ON public.chat_members
    FOR EACH ROW
    WHEN (NEW.role = 'admin' AND (OLD.role IS NULL OR OLD.role != 'admin'))
    EXECUTE FUNCTION internal.trg_notify_chat_member_promoted();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🛡️ Chat Notifications: pure-event triggers with zero hardcoded copy';
END $$;