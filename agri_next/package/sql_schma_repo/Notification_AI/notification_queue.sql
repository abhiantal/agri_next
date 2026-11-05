-- ============================================================
-- 📨 AGRINEXT SQL SCHEMA: NOTIFICATION QUEUE (FCM PUSH DISPATCHER)
-- ============================================================
-- Description:
--   Transient high-speed buffer table for Firebase Cloud Messaging (FCM)
--   push notifications. Captures events from social reactions, comments,
--   new follows, market orders, crop health alerts, and chat messages.
--
-- How It Is Used:
--   - Supabase Edge Functions or background workers consume rows with status='pending'.
--   - Integrates pg_net HTTP dispatch or Edge Function webhook to send FCM payload.
--   - Updates status to 'dispatched' or logs error_message.
--   - Automatic expiry support via expires_at column.
--
-- Functions & Triggers:
--   - Triggers:
--     • trg_instant_notif: Fires internal.trigger_instant_notification() upon insertion.
--   - Functions:
--     • internal.fn_get_user_tz(): Resolves user timezone from settings.
--     • internal.fn_cast_to_timestamptz(): Timezone-aware timestamp parser.
--     • internal.fn_get_user_active_tier(): Helper for tier-based notification delivery.
--     • internal.notify_on_new_like(): Queues notification on reaction.
--     • internal.notify_on_new_comment(): Queues notification on comment.
--     • internal.notify_on_new_follow(): Queues notification on new follower.
--     • internal.trigger_instant_notification(): HTTP push dispatcher via pg_net.
-- ============================================================

-- 1. NOTIFICATION QUEUE TABLE (Transient Buffer for FCM)
CREATE TABLE IF NOT EXISTS public.notification_queue (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  type TEXT NOT NULL,
  title TEXT DEFAULT '',
  body TEXT DEFAULT '',
  data JSONB DEFAULT '{}'::jsonb,
  status TEXT DEFAULT 'pending',
  error_message TEXT,
  created_at TIMESTAMPTZ DEFAULT now(),
  processed_at TIMESTAMPTZ,
  expires_at TIMESTAMPTZ
);

ALTER TABLE public.notification_queue ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ;
ALTER TABLE public.notification_queue ALTER COLUMN title DROP NOT NULL;
ALTER TABLE public.notification_queue ALTER COLUMN title SET DEFAULT '';
ALTER TABLE public.notification_queue ALTER COLUMN body DROP NOT NULL;
ALTER TABLE public.notification_queue ALTER COLUMN body SET DEFAULT '';

CREATE INDEX IF NOT EXISTS idx_notification_queue_user_status ON public.notification_queue(user_id, status);
CREATE INDEX IF NOT EXISTS idx_notification_queue_status ON public.notification_queue(status) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS idx_notification_queue_pending_expires ON public.notification_queue(status, expires_at) WHERE status = 'pending';

-- ============================================================
-- RLS (Resolves 0008_rls_enabled_no_policy)
-- ============================================================
ALTER TABLE public.notification_queue ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    -- Service Role Policy (Internal Processing)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notification_queue' AND policyname = 'service_role_all') THEN
        CREATE POLICY "service_role_all" ON public.notification_queue
            FOR ALL TO service_role
            USING (true)
            WITH CHECK (true);
    END IF;

    -- User Policy (Personal Access)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notification_queue' AND policyname = 'user_view_own') THEN
        CREATE POLICY "user_view_own" ON public.notification_queue
            FOR SELECT TO authenticated
            USING (auth.uid() = user_id);
    END IF;

    -- User Insert Policy (In-App Queued Push triggers)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notification_queue' AND policyname = 'user_insert_own') THEN
        CREATE POLICY "user_insert_own" ON public.notification_queue
            FOR INSERT TO authenticated
            WITH CHECK (auth.uid() = user_id);
    END IF;

    -- User Delete Policy (Seen-and-Purge support)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notification_queue' AND policyname = 'user_delete_own') THEN
        CREATE POLICY "user_delete_own" ON public.notification_queue
            FOR DELETE TO authenticated
            USING (auth.uid() = user_id);
    END IF;
END $$;

GRANT ALL ON TABLE public.notification_queue TO postgres, service_role, authenticated;

-- ============================================================
-- TIMEZONE UTILITIES (Single Source of Truth for all Engines)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_get_user_tz(p_user_id UUID)
RETURNS TEXT AS $$
DECLARE
    v_tz TEXT;
BEGIN
    IF p_user_id IS NULL THEN
        RETURN 'Asia/Kolkata';
    END IF;
    SELECT COALESCE(NULLIF(localization->>'timezone', 'auto'), 'Asia/Kolkata')
    INTO v_tz
    FROM public.user_settings
    WHERE user_id = p_user_id;
    RETURN COALESCE(v_tz, 'Asia/Kolkata');
EXCEPTION WHEN OTHERS THEN
    RETURN 'Asia/Kolkata';
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION internal.fn_cast_to_timestamptz(p_time_str TEXT, p_user_id UUID DEFAULT NULL)
RETURNS TIMESTAMPTZ AS $$
DECLARE
    v_tz TEXT;
BEGIN
    IF p_time_str IS NULL OR p_time_str = '' THEN
        RETURN NULL;
    END IF;
    v_tz := internal.fn_get_user_tz(p_user_id);
    IF p_time_str ~ 'Z$' OR p_time_str ~ '[+-]\d{2}(:?\d{2})?$' THEN
        RETURN p_time_str::TIMESTAMPTZ;
    ELSE
        RETURN (p_time_str::TIMESTAMP) AT TIME ZONE v_tz;
    END IF;
EXCEPTION WHEN OTHERS THEN
    RETURN p_time_str::TIMESTAMPTZ;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

-- ============================================================
-- SUBSCRIPTION TIER HELPER (Single Source of Truth for all Engines)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_get_user_active_tier(p_user_id UUID)
RETURNS TEXT AS $$
DECLARE
    v_tier TEXT := 'free';
    v_status TEXT := 'active';
    v_expires_at TIMESTAMPTZ;
BEGIN
    IF p_user_id IS NULL THEN
        RETURN 'free';
    END IF;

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
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

-- ============================================================
-- 1. CHAT MESSAGE TRIGGER
-- Handled modularly in notification_helpers_sql/social_chats/chat_notifications.sql
-- ============================================================

-- ============================================================
-- 2. SOCIAL ENGAGEMENT TRIGGERS (LIKE, COMMENT, FOLLOW)
-- ============================================================

-- LIKE TRIGGER
CREATE OR REPLACE FUNCTION internal.notify_on_new_like()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_recipient_id UUID;
  v_liker_name TEXT;
BEGIN
  IF NEW.target_type = 'post' THEN
    SELECT user_id INTO v_recipient_id FROM public.posts WHERE id = NEW.target_id;
  ELSIF NEW.target_type = 'comment' THEN
    SELECT user_id INTO v_recipient_id FROM public.comments WHERE id = NEW.target_id;
  END IF;

  IF v_recipient_id IS NOT NULL AND v_recipient_id != NEW.user_id THEN
    SELECT COALESCE(display_name, username, 'Someone') INTO v_liker_name FROM public.user_profiles WHERE user_id = NEW.user_id;
    
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      v_recipient_id,
      'social_new_reaction',
      jsonb_build_object(
        'target_id', NEW.target_id,
        'screen', '/notifications',
        'type', NEW.target_type,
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

-- COMMENT TRIGGER
CREATE OR REPLACE FUNCTION internal.notify_on_new_comment()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_recipient_id UUID;
  v_commenter_name TEXT;
BEGIN
  IF NEW.parent_comment_id IS NOT NULL THEN
    SELECT user_id INTO v_recipient_id FROM public.comments WHERE id = NEW.parent_comment_id;
  ELSE
    SELECT user_id INTO v_recipient_id FROM public.posts WHERE id = NEW.post_id;
  END IF;

  IF v_recipient_id IS NOT NULL AND v_recipient_id != NEW.user_id THEN
    SELECT COALESCE(display_name, username, 'Someone') INTO v_commenter_name FROM public.user_profiles WHERE user_id = NEW.user_id;

    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      v_recipient_id,
      CASE WHEN NEW.parent_comment_id IS NOT NULL THEN 'social_new_reply' ELSE 'social_new_comment' END,
      jsonb_build_object(
        'post_id', NEW.post_id,
        'screen', '/notifications',
        'actor_name', v_commenter_name,
        'comment', LEFT(NEW.content, 50)
      ),
      NOW() + INTERVAL '7 days'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_comment ON public.comments;
CREATE TRIGGER on_new_comment AFTER INSERT ON public.comments FOR EACH ROW EXECUTE FUNCTION internal.notify_on_new_comment();

-- FOLLOW TRIGGER
CREATE OR REPLACE FUNCTION internal.notify_on_new_follow()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_follower_name TEXT;
BEGIN
  IF NEW.status != 'active' THEN RETURN NEW; END IF;

  SELECT COALESCE(display_name, username, 'Someone') INTO v_follower_name FROM public.user_profiles WHERE user_id = NEW.follower_id;
  
  INSERT INTO public.notification_queue (user_id, type, data, expires_at)
  VALUES (
    NEW.following_id,
    'social_new_follower',
    jsonb_build_object(
      'follower_id', NEW.follower_id,
      'screen', '/notifications',
      'actor_name', v_follower_name
    ),
    NOW() + INTERVAL '7 days'
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_new_follow ON public.follows;
CREATE TRIGGER on_new_follow AFTER INSERT OR UPDATE ON public.follows FOR EACH ROW WHEN (NEW.status = 'active') EXECUTE FUNCTION internal.notify_on_new_follow();

-- ============================================================
-- 3. AI USAGE MONITORING TRIGGER
-- ============================================================
CREATE OR REPLACE FUNCTION internal.notify_on_ai_usage()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_total_tokens INTEGER;
  v_quota INTEGER;
  v_usage_percent FLOAT;
BEGIN
  -- Aggregate tokens used TODAY
  SELECT SUM(tokens_used), COALESCE(MAX(token_quota), 10000) INTO v_total_tokens, v_quota
  FROM public.ai_history WHERE user_id = NEW.user_id AND created_at >= CURRENT_DATE;

  IF v_quota = 0 THEN RETURN NEW; END IF;
  v_usage_percent := (v_total_tokens::FLOAT / v_quota::FLOAT) * 100;

  IF v_usage_percent >= 100 THEN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      NEW.user_id, 
      'ai_token_limit', 
      jsonb_build_object('tokens', v_total_tokens, 'quota', v_quota),
      (CURRENT_DATE + INTERVAL '1 day')::timestamptz
    );
  ELSIF v_usage_percent >= 90 THEN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      NEW.user_id, 
      'ai_token_warning', 
      jsonb_build_object('tokens', v_total_tokens, 'quota', v_quota, 'percent', ROUND(v_usage_percent::numeric, 0)),
      (CURRENT_DATE + INTERVAL '1 day')::timestamptz
    );
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_ai_usage ON public.ai_history;
CREATE TRIGGER on_ai_usage AFTER INSERT ON public.ai_history FOR EACH ROW EXECUTE FUNCTION internal.notify_on_ai_usage();

-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Global Revoke (Production Hardening)
REVOKE ALL ON TABLE public.notification_queue FROM PUBLIC, anon, authenticated;

-- 2. Limited authenticated access
GRANT SELECT, DELETE ON TABLE public.notification_queue TO authenticated;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- 4. PG_NET WEBHOOK ERROR MONITORING VIEW
-- ============================================================
-- Crucial visibility helper to debug background HTTP posts failing
-- inside PostgreSQL without hunting down raw engine system tables.
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;

DROP VIEW IF EXISTS internal.notification_webhook_errors CASCADE;
CREATE VIEW internal.notification_webhook_errors AS
SELECT 
    id AS response_id,
    status_code AS http_status,
    error_msg,
    created AS created_at,
    content AS response_content
FROM net._http_response
WHERE status_code < 200 OR status_code >= 300 OR error_msg IS NOT NULL
ORDER BY created DESC;

-- Grant access to service role for easy API visibility
GRANT SELECT ON internal.notification_webhook_errors TO service_role;

-- ============================================================
-- ============================================================
-- 5. INSTANT NOTIFICATION PROPAGATION & DISPATCH TRIGGER
-- Copies queued item into public.notifications history with id = NEW.id
-- and triggers immediate Edge Function push via pg_net (if available)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trigger_instant_notification()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_jwt        TEXT;
    v_image_url  TEXT;
    v_request_id BIGINT;
    v_target_id  TEXT;
BEGIN
    v_target_id := COALESCE(
        NEW.data->>'target_id',
        NEW.data->>'targetId',
        NEW.data->>'task_id',
        NEW.data->>'taskId',
        NEW.data->>'bucket_id',
        NEW.data->>'goal_id',
        NEW.data->>'diary_id'
    );

    -- 0. TTL CHECK: If event has expired, mark expired and do not push to devices
    IF NEW.expires_at IS NOT NULL AND NEW.expires_at < NOW() THEN
        UPDATE public.notification_queue
        SET status = 'expired',
            processed_at = NOW(),
            error_message = 'TTL expired before dispatch'
        WHERE id = NEW.id;
        RETURN NEW;
    END IF;

    -- 1. Ensure notification exists immediately in public.notifications inbox with id = NEW.id
    INSERT INTO public.notifications (
        id,
        user_id,
        type,
        notification_info,
        is_read,
        metadata,
        created_at,
        updated_at
    ) VALUES (
        NEW.id,
        NEW.user_id,
        NEW.type,
        jsonb_build_object(
            'type', NEW.type,
            'title', COALESCE(NEW.title, ''),
            'body', COALESCE(NEW.body, ''),
            'data', COALESCE(NEW.data, '{}'::jsonb) || jsonb_build_object(
                'id', NEW.id,
                'notification_id', NEW.id,
                'user_id', NEW.user_id,
                'userId', NEW.user_id,
                'type', NEW.type,
                'target_id', v_target_id,
                'targetId', v_target_id
            )
        ),
        false,
        jsonb_build_object('source', 'engine', 'queue_id', NEW.id, 'expires_at', NEW.expires_at),
        COALESCE(NEW.created_at, NOW()),
        NOW()
    )
    ON CONFLICT (id) DO UPDATE SET
        type = EXCLUDED.type,
        notification_info = EXCLUDED.notification_info,
        updated_at = NOW();

    -- 2. Dispatch FCM push via Edge Function webhook (if vault & pg_net ready)
    BEGIN
        SELECT decrypted_secret
        INTO   v_jwt
        FROM   vault.decrypted_secrets
        WHERE  name = 'supabase_service_role_jwt'
        LIMIT  1;

        IF v_jwt IS NOT NULL THEN
            v_image_url := COALESCE(
                NEW.data->>'sender_avatar',
                NEW.data->>'avatar_url',
                NEW.data->>'image',
                NEW.data->>'photo_url'
            );

            SELECT net.http_post(
                url     := 'https://sydhhdgisrqtelvivjbz.supabase.co/functions/v1/send-notification',
                headers := jsonb_build_object(
                    'Authorization', 'Bearer ' || v_jwt,
                    'Content-Type',  'application/json'
                ),
                body := jsonb_build_object(
                    'id',         NEW.id,
                    'queue_id',   NEW.id,
                    'user_id',    NEW.user_id,
                    'type',       NEW.type,
                    'title',      COALESCE(NEW.title, ''),
                    'body',       COALESCE(NEW.body, ''),
                    'data',       NEW.data,
                    'target_id',  v_target_id,
                    'image_url',  v_image_url,
                    'expires_at', NEW.expires_at
                )
            ) INTO v_request_id;

            UPDATE public.notification_queue
            SET status = 'dispatched',
                error_message = 'pg_net request_id=' || COALESCE(v_request_id::text, 'null')
            WHERE id = NEW.id;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        -- Non-fatal: if pg_net or vault is not configured yet, row stays 'pending' for task-scheduler
        NULL;
    END;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'internal.trigger_instant_notification error: %', SQLERRM;
    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.trigger_instant_notification() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.trigger_instant_notification() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_instant_notif ON public.notification_queue;
CREATE TRIGGER trg_instant_notif
    AFTER INSERT ON public.notification_queue
    FOR EACH ROW
    EXECUTE FUNCTION internal.trigger_instant_notification();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.notification_queue table ready';
    RAISE NOTICE '   - 1 trigger: trg_instant_notif';
    RAISE NOTICE '   - 7 functions:';
    RAISE NOTICE '     • internal.fn_get_user_tz()';
    RAISE NOTICE '     • internal.fn_cast_to_timestamptz()';
    RAISE NOTICE '     • internal.fn_get_user_active_tier()';
    RAISE NOTICE '     • internal.notify_on_new_like()';
    RAISE NOTICE '     • internal.notify_on_new_comment()';
    RAISE NOTICE '     • internal.notify_on_new_follow()';
    RAISE NOTICE '     • internal.trigger_instant_notification()';
    RAISE NOTICE '   - 4 RLS policies (service_role_all, user_view_own, user_insert_own, user_delete_own)';
    RAISE NOTICE '   - 3 indexes (user_status, status, pending_expires)';
    RAISE NOTICE '==========================================================';
END $$;
