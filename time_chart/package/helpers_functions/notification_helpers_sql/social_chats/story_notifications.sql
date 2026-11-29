-- ============================================================
-- 📁 FILE: notification_helpers_sql/social_chats/story_notifications.sql
-- MODULE: 24-Hour Social Action Stories Notification System
--
-- NOTIFICATION TYPES:
--   1. story_new_from_following -- followed user posted a new story
--   2. story_reaction           -- someone cheered / reacted to your story
--   3. story_view_milestone     -- story reached 25, 50, 100, 500, 1k views
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. story_new_from_following
-- Triggers when a followed user shares a new 24h story
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_new_story()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
  v_author_name TEXT;
  v_author_avatar TEXT;
  v_story_caption TEXT;
BEGIN
  -- Only handle stories
  IF NEW.post_type != 'story' OR NEW.visibility = 'private' THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(display_name, username, 'Someone'), profile_url
  INTO v_author_name, v_author_avatar
  FROM public.user_profiles WHERE user_id = NEW.user_id;

  v_story_caption := COALESCE(NULLIF(TRIM(NEW.caption), ''), 'New 24h Action Story');

  -- Notify all active followers of the story creator
  INSERT INTO public.notification_queue (user_id, type, data, expires_at)
  SELECT
    f.follower_id,
    'story_new_from_following',
    jsonb_build_object(
      'post_id', NEW.id,
      'story_id', NEW.id,
      'author_id', NEW.user_id,
      'user_id', NEW.user_id,
      'screen', 'story_viewer',
      'sender_avatar', v_author_avatar,
      'sender_name', v_author_name,
      'actor_name', v_author_name,
      'message', v_story_caption,
      'target_id', NEW.id
    ),
    NOW() + INTERVAL '24 hours'
  FROM public.follows f
  WHERE f.following_id = NEW.user_id
    AND f.status = 'active'
    AND f.follower_id != NEW.user_id;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_story_notify_followers ON public.posts;
CREATE TRIGGER on_new_story_notify_followers
  AFTER INSERT ON public.posts
  FOR EACH ROW
  WHEN (NEW.post_type = 'story' AND NEW.visibility != 'private')
  EXECUTE FUNCTION internal.notify_on_new_story();

-- ============================================================
-- 2. story_reaction
-- Triggers when someone reacts / cheers to a story
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_story_reaction()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
  v_recipient_id UUID;
  v_post_type TEXT;
  v_liker_name TEXT;
  v_liker_avatar TEXT;
BEGIN
  IF NEW.target_type != 'post' THEN
    RETURN NEW;
  END IF;

  SELECT user_id, post_type INTO v_recipient_id, v_post_type
  FROM public.posts WHERE id = NEW.target_id;

  -- Only handle stories
  IF v_post_type = 'story' AND v_recipient_id IS NOT NULL AND v_recipient_id != NEW.user_id THEN
    SELECT COALESCE(display_name, username, 'Someone'), profile_url
    INTO v_liker_name, v_liker_avatar
    FROM public.user_profiles WHERE user_id = NEW.user_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      v_recipient_id,
      'story_reaction',
      jsonb_build_object(
        'post_id', NEW.target_id,
        'story_id', NEW.target_id,
        'target_id', NEW.target_id,
        'screen', 'story_viewer',
        'reaction', COALESCE(NEW.reaction, '🔥'),
        'sender_avatar', v_liker_avatar,
        'sender_name', v_liker_name,
        'actor_name', v_liker_name
      ),
      NOW() + INTERVAL '24 hours'
    );
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_story_reaction ON public.reactions;
CREATE TRIGGER on_story_reaction
  AFTER INSERT ON public.reactions
  FOR EACH ROW
  EXECUTE FUNCTION internal.notify_on_story_reaction();

-- ============================================================
-- 3. story_view_milestone
-- Triggers when a story views count reaches a milestone
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_story_view_milestone()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
  v_milestone INT := 0;
BEGIN
  IF NEW.post_type != 'story' THEN
    RETURN NEW;
  END IF;

  -- Check thresholds: 25, 50, 100, 500, 1000
  IF NEW.views_count >= 1000 AND (OLD.views_count IS NULL OR OLD.views_count < 1000) THEN
    v_milestone := 1000;
  ELSIF NEW.views_count >= 500 AND (OLD.views_count IS NULL OR OLD.views_count < 500) THEN
    v_milestone := 500;
  ELSIF NEW.views_count >= 100 AND (OLD.views_count IS NULL OR OLD.views_count < 100) THEN
    v_milestone := 100;
  ELSIF NEW.views_count >= 50 AND (OLD.views_count IS NULL OR OLD.views_count < 50) THEN
    v_milestone := 50;
  ELSIF NEW.views_count >= 25 AND (OLD.views_count IS NULL OR OLD.views_count < 25) THEN
    v_milestone := 25;
  END IF;

  IF v_milestone > 0 THEN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      NEW.user_id,
      'story_view_milestone',
      jsonb_build_object(
        'post_id', NEW.id,
        'story_id', NEW.id,
        'screen', 'story_viewer',
        'count', v_milestone,
        'milestone_count', v_milestone,
        'target_id', NEW.id
      ),
      NOW() + INTERVAL '24 hours'
    );
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_story_view_milestone ON public.posts;
CREATE TRIGGER on_story_view_milestone
  AFTER UPDATE OF views_count ON public.posts
  FOR EACH ROW
  WHEN (NEW.post_type = 'story')
  EXECUTE FUNCTION internal.notify_on_story_view_milestone();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ story notifications engine ready';
END $$;
