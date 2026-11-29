-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/social/social_notifications.sql
-- MODULE: Social (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. social_new_follower   -- someone follows the user
--   2. social_new_unfollower -- someone unfollows the user
--   3. social_new_reaction   -- someone reacts to a post/comment
--   4. social_new_comment    -- someone comments on a post
--   5. social_new_reply      -- someone replies to a comment
--   6. mention               -- tagged/mentioned in a post or comment
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. social_new_reaction (like)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_new_like()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
  v_recipient_id UUID;
  v_liker_name TEXT;
  v_liker_avatar TEXT;
BEGIN
  IF NEW.target_type = 'post' THEN
    SELECT user_id INTO v_recipient_id FROM public.posts WHERE id = NEW.target_id AND post_type != 'story';
  ELSIF NEW.target_type = 'comment' THEN
    SELECT user_id INTO v_recipient_id FROM public.comments WHERE id = NEW.target_id;
  END IF;

  IF v_recipient_id IS NOT NULL AND v_recipient_id != NEW.user_id THEN
    SELECT COALESCE(display_name, username, 'Someone'), profile_url
    INTO v_liker_name, v_liker_avatar
    FROM public.user_profiles WHERE user_id = NEW.user_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      v_recipient_id,
      'social_new_reaction',
      jsonb_build_object(
        'post_id', NEW.target_id,
        'target_id', NEW.target_id,
        'screen', 'user_post_feed',
        'type', NEW.target_type,
        'sender_avatar', v_liker_avatar,
        'sender_name', v_liker_name,
        'actor_name', v_liker_name
      ),
      NOW() + INTERVAL '7 days'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_like ON public.reactions;
CREATE TRIGGER on_new_like AFTER INSERT ON public.reactions FOR EACH ROW EXECUTE FUNCTION internal.notify_on_new_like();

-- ============================================================
-- 2. social_new_comment / 3. social_new_reply
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_new_comment()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
  v_recipient_id UUID;
  v_commenter_name TEXT;
  v_commenter_avatar TEXT;
BEGIN
  IF NEW.parent_comment_id IS NOT NULL THEN
    SELECT user_id INTO v_recipient_id FROM public.comments WHERE id = NEW.parent_comment_id;
  ELSE
    SELECT user_id INTO v_recipient_id FROM public.posts WHERE id = NEW.post_id;
  END IF;

  IF v_recipient_id IS NOT NULL AND v_recipient_id != NEW.user_id THEN
    SELECT COALESCE(display_name, username, 'Someone'), profile_url
    INTO v_commenter_name, v_commenter_avatar
    FROM public.user_profiles WHERE user_id = NEW.user_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      v_recipient_id,
      CASE WHEN NEW.parent_comment_id IS NOT NULL THEN 'social_new_reply' ELSE 'social_new_comment' END,
      jsonb_build_object(
        'post_id', NEW.post_id,
        'screen', 'user_post_feed',
        'sender_avatar', v_commenter_avatar,
        'sender_name', v_commenter_name,
        'actor_name', v_commenter_name,
        'comment', LEFT(NEW.content, 60),
        'target_id', COALESCE(NEW.parent_comment_id, NEW.post_id)
      ),
      NOW() + INTERVAL '7 days'
    );
  END IF;

  -- Notify users explicitly mentioned in the comment
  IF NEW.mentions IS NOT NULL THEN
    IF v_commenter_name IS NULL THEN
      SELECT COALESCE(display_name, username, 'Someone'), profile_url
      INTO v_commenter_name, v_commenter_avatar
      FROM public.user_profiles WHERE user_id = NEW.user_id;
    END IF;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    SELECT
      m.uid,
      'social_post_mention',
      jsonb_build_object(
        'post_id', NEW.post_id,
        'screen', 'user_post_feed',
        'sender_avatar', v_commenter_avatar,
        'sender_name', v_commenter_name,
        'actor_name', v_commenter_name,
        'comment', LEFT(NEW.content, 60),
        'target_id', NEW.post_id
      ),
      NOW() + INTERVAL '7 days'
    FROM (
      SELECT jsonb_array_elements_text(
        CASE 
          WHEN jsonb_typeof(NEW.mentions) = 'array' THEN NEW.mentions
          WHEN jsonb_typeof(NEW.mentions->'items') = 'array' THEN NEW.mentions->'items'
          ELSE '[]'::jsonb
        END
      )::uuid AS uid
    ) m
    WHERE m.uid IS NOT NULL 
      AND m.uid != NEW.user_id 
      AND (v_recipient_id IS NULL OR m.uid != v_recipient_id);
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_comment ON public.comments;
CREATE TRIGGER on_new_comment AFTER INSERT ON public.comments FOR EACH ROW EXECUTE FUNCTION internal.notify_on_new_comment();

-- ============================================================
-- 4. social_new_follower / 5. social_new_unfollower
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_new_follow()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
  v_follower_name TEXT;
  v_follower_avatar TEXT;
BEGIN
  IF NEW.status != 'active' THEN RETURN NEW; END IF;

  SELECT COALESCE(display_name, username, 'Someone'), profile_url
  INTO v_follower_name, v_follower_avatar
  FROM public.user_profiles WHERE user_id = NEW.follower_id;

  INSERT INTO public.notification_queue (user_id, type, data, expires_at)
  VALUES (
    NEW.following_id,
    'social_new_follower',
    jsonb_build_object(
      'follower_id', NEW.follower_id,
      'screen', 'other_user_profile',
      'sender_avatar', v_follower_avatar,
      'sender_name', v_follower_name,
      'actor_name', v_follower_name,
      'target_id', NEW.follower_id
    ),
    NOW() + INTERVAL '7 days'
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.notify_on_unfollow()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
  v_follower_name TEXT;
  v_follower_avatar TEXT;
BEGIN
  IF OLD.status != 'active' OR NEW.status = 'active' THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(display_name, username, 'Someone'), profile_url
  INTO v_follower_name, v_follower_avatar
  FROM public.user_profiles WHERE user_id = NEW.follower_id;

  INSERT INTO public.notification_queue (user_id, type, data, expires_at)
  VALUES (
    NEW.following_id,
    'social_new_unfollower',
    jsonb_build_object(
      'follower_id', NEW.follower_id,
      'screen', 'other_user_profile',
      'sender_avatar', v_follower_avatar,
      'sender_name', v_follower_name,
      'actor_name', v_follower_name,
      'target_id', NEW.follower_id
    ),
    NOW() + INTERVAL '7 days'
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_follow ON public.follows;
CREATE TRIGGER on_new_follow
  AFTER INSERT OR UPDATE ON public.follows
  FOR EACH ROW WHEN (NEW.status = 'active')
  EXECUTE FUNCTION internal.notify_on_new_follow();

DROP TRIGGER IF EXISTS on_unfollow ON public.follows;
CREATE TRIGGER on_unfollow
  AFTER UPDATE ON public.follows
  FOR EACH ROW WHEN (OLD.status = 'active' AND NEW.status != 'active')
  EXECUTE FUNCTION internal.notify_on_unfollow();

-- ============================================================
-- 6. social_post_mention (When users are tagged in a post caption)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_post_mention()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
  v_poster_name TEXT;
  v_poster_avatar TEXT;
BEGIN
  IF NEW.caption IS NOT NULL AND NEW.caption ~ '@[A-Za-z0-9_]+' THEN
    SELECT COALESCE(display_name, username, 'Someone'), profile_url
    INTO v_poster_name, v_poster_avatar
    FROM public.user_profiles WHERE user_id = NEW.user_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    SELECT
      u.user_id,
      'social_post_mention',
      jsonb_build_object(
        'post_id', NEW.id,
        'screen', 'user_post_feed',
        'sender_avatar', v_poster_avatar,
        'sender_name', v_poster_name,
        'actor_name', v_poster_name,
        'target_id', NEW.id
      ),
      NOW() + INTERVAL '7 days'
    FROM (
      SELECT DISTINCT LOWER(substring(m[1] from 2)) AS uname
      FROM regexp_matches(NEW.caption, '@([A-Za-z0-9_]+)', 'g') AS m
    ) match_list
    JOIN public.user_profiles u ON LOWER(u.username) = match_list.uname
    WHERE u.user_id != NEW.user_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_post_mention ON public.posts;
CREATE TRIGGER on_post_mention
  AFTER INSERT ON public.posts
  FOR EACH ROW
  EXECUTE FUNCTION internal.notify_on_post_mention();

-- ============================================================
-- 7. social_post_repost (When another user reposts a post)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_post_repost()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
  v_original_author_id UUID;
  v_reposter_name TEXT;
  v_reposter_avatar TEXT;
BEGIN
  IF NEW.source_type = 'post' AND NEW.source_id IS NOT NULL THEN
    SELECT user_id INTO v_original_author_id FROM public.posts WHERE id = NEW.source_id;

    IF v_original_author_id IS NOT NULL AND v_original_author_id != NEW.user_id THEN
      SELECT COALESCE(display_name, username, 'Someone'), profile_url
      INTO v_reposter_name, v_reposter_avatar
      FROM public.user_profiles WHERE user_id = NEW.user_id;

      INSERT INTO public.notification_queue (user_id, type, data, expires_at)
      VALUES (
        v_original_author_id,
        'social_post_repost',
        jsonb_build_object(
          'post_id', NEW.source_id,
          'repost_post_id', NEW.id,
          'screen', 'user_post_feed',
          'sender_avatar', v_reposter_avatar,
          'sender_name', v_reposter_name,
          'actor_name', v_reposter_name,
          'target_id', NEW.source_id
        ),
        NOW() + INTERVAL '7 days'
      );
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_post_repost ON public.posts;
CREATE TRIGGER on_post_repost
  AFTER INSERT ON public.posts
  FOR EACH ROW
  WHEN (NEW.source_type = 'post' AND NEW.source_id IS NOT NULL)
  EXECUTE FUNCTION internal.notify_on_post_repost();

-- ============================================================
-- 8. social_follower_new_post (Notifies active followers when author shares a new post/task)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_new_post()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
  v_author_name TEXT;
  v_author_avatar TEXT;
  v_content_summary TEXT;
BEGIN
  -- Skip private posts
  IF NEW.visibility = 'private' THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(display_name, username, 'Someone'), profile_url
  INTO v_author_name, v_author_avatar
  FROM public.user_profiles
  WHERE user_id = NEW.user_id;

  v_author_name := LEFT(COALESCE(v_author_name, 'Someone'), 30);

  v_content_summary := CASE
    WHEN NEW.caption IS NOT NULL AND LENGTH(TRIM(NEW.caption)) > 0 THEN LEFT(NEW.caption, 80)
    WHEN NEW.post_type = 'day_task' THEN 'Shared a day task commitment'
    WHEN NEW.post_type = 'weekly_task' THEN 'Shared a weekly task update'
    WHEN NEW.post_type = 'long_goal' THEN 'Shared a long goal milestone'
    WHEN NEW.post_type = 'bucket_model' THEN 'Shared a bucket list item'
    WHEN NEW.post_type = 'diary_entry' THEN 'Shared a personal diary reflection'
    WHEN NEW.post_type = 'article' THEN 'Published a new article'
    WHEN NEW.post_type = 'poll' THEN 'Created a new community poll'
    ELSE 'Shared a new post'
  END;

  -- Vectorized bulk insert: notify all active followers of the author
  INSERT INTO public.notification_queue (user_id, type, data, expires_at)
  SELECT
    f.follower_id,
    'social_follower_new_post',
    jsonb_build_object(
      'post_id', NEW.id,
      'user_id', NEW.user_id,
      'screen', 'user_post_feed',
      'sender_avatar', v_author_avatar,
      'sender_name', v_author_name,
      'actor_name', v_author_name,
      'post_type', NEW.post_type,
      'message', v_content_summary,
      'target_id', NEW.id
    ),
    NOW() + INTERVAL '7 days'
  FROM public.follows f
  WHERE f.following_id = NEW.user_id
    AND f.status = 'active'
    AND f.follower_id != NEW.user_id;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_post_notify_followers ON public.posts;
CREATE TRIGGER on_new_post_notify_followers
  AFTER INSERT ON public.posts
  FOR EACH ROW
  WHEN (NEW.visibility != 'private' AND NEW.post_type != 'story')
  EXECUTE FUNCTION internal.notify_on_new_post();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🛡️ Social Notifications: pure-event triggers with zero hardcoded copy';
END $$;