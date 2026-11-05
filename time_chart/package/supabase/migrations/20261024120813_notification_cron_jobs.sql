-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/system/notification_cron_jobs.sql
-- MODULE: System Cron Jobs & Instant Push Webhooks
--
-- WHAT THIS FILE SETS UP:
--   1. trigger_instant_notification()  — fires the moment a row is
--      inserted into notification_queue (by any module's event-driven triggers)
--      and pushes via the send-notification edge function immediately.
--   2. fn_requeue_stuck_notifications() — safety net: if the instant
--      webhook never confirmed (edge function cold start or transient network
--      blip), resets unexpired rows to 'pending' after 3 minutes.
--   3. Scheduled Cron Jobs:
--        - task-scheduler-every-1min: invokes task-scheduler edge function
--          every 1 minute (drives orchestrator + pending queue sweep).
--        - requeue-stuck-notifications: sweeps stuck queue rows every 2 minutes.
--   4. Monitoring views for webhook errors and stuck queue rows.
-- ============================================================

-- ─────────────────────────────────────────────────────────────────
-- STEP 1: EXTENSIONS
-- ─────────────────────────────────────────────────────────────────
CREATE EXTENSION IF NOT EXISTS pg_cron;
CREATE EXTENSION IF NOT EXISTS pg_net;
CREATE EXTENSION IF NOT EXISTS supabase_vault CASCADE;

-- ─────────────────────────────────────────────────────────────────
-- STEP 2: Vault Service Role Secret (idempotent)
-- ─────────────────────────────────────────────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM vault.decrypted_secrets WHERE name = 'supabase_service_role_jwt'
  ) THEN
    PERFORM vault.create_secret(
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN5ZGhoZGdpc3JxdGVsdml2amJ6Iiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc4ODc2Mjc0NCwiZXhwIjoyMTA0MzM4NzQ0fQ.-5bb4rFGxshttTuuqLD5zuI5E58J5vKKiIgYNgMOB6M',
      'supabase_service_role_jwt',
      'Service role JWT for internal webhook and cron calls'
    );
  ELSE
    PERFORM vault.update_secret(
      (SELECT id FROM vault.decrypted_secrets WHERE name = 'supabase_service_role_jwt' LIMIT 1),
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN5ZGhoZGdpc3JxdGVsdml2amJ6Iiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc4ODc2Mjc0NCwiZXhwIjoyMTA0MzM4NzQ0fQ.-5bb4rFGxshttTuuqLD5zuI5E58J5vKKiIgYNgMOB6M'
    );
  END IF;
END $$;

-- ─────────────────────────────────────────────────────────────────
-- STEP 3: INSTANT NOTIFICATION WEBHOOK
-- ─────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION internal.trigger_instant_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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

  -- 2. Dispatch FCM push via Edge Function webhook
  SELECT decrypted_secret
  INTO   v_jwt
  FROM   vault.decrypted_secrets
  WHERE  name = 'supabase_service_role_jwt'
  LIMIT  1;

  IF v_jwt IS NULL THEN
    RAISE WARNING 'trigger_instant_notification: supabase_service_role_jwt not found in vault. Row stays pending for cron sweep.';
    RETURN NEW;
  END IF;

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

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

REVOKE EXECUTE ON FUNCTION internal.trigger_instant_notification() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.trigger_instant_notification() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_instant_notif ON public.notification_queue;
CREATE TRIGGER trg_instant_notif
  AFTER INSERT ON public.notification_queue
  FOR EACH ROW EXECUTE FUNCTION internal.trigger_instant_notification();

-- ─────────────────────────────────────────────────────────────────
-- STEP 4: RETRY & EXPIRATION SWEEP FOR DISPATCHED ROWS
-- ─────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION internal.fn_requeue_stuck_notifications()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_expired_count INT := 0;
  v_requeued_count INT := 0;
BEGIN
  -- 1. Mark expired rows
  UPDATE public.notification_queue
  SET status = 'expired',
      processed_at = NOW(),
      error_message = 'TTL expired while dispatched'
  WHERE status = 'dispatched'
    AND expires_at IS NOT NULL
    AND expires_at < NOW();

  GET DIAGNOSTICS v_expired_count = ROW_COUNT;

  -- 2. Requeue non-expired rows older than 3 minutes
  UPDATE public.notification_queue
  SET status = 'pending'
  WHERE status = 'dispatched'
    AND (expires_at IS NULL OR expires_at > NOW())
    AND created_at < NOW() - INTERVAL '3 minutes';

  GET DIAGNOSTICS v_requeued_count = ROW_COUNT;

  RETURN jsonb_build_object('expired', v_expired_count, 'requeued', v_requeued_count);
END;
$$ LANGUAGE plpgsql;

REVOKE EXECUTE ON FUNCTION internal.fn_requeue_stuck_notifications() FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_requeue_stuck_notifications() TO service_role, postgres;

-- ─────────────────────────────────────────────────────────────────
-- STEP 5: CRON JOBS
-- ─────────────────────────────────────────────────────────────────

-- 1. Remove redundant direct orchestrator cron job (task-scheduler already drives it)
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'notification-engines-every-1min';

-- 2. Main driver: task-scheduler edge function every 1 minute
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'task-scheduler-every-1min';
SELECT cron.schedule(
  'task-scheduler-every-1min',
  '*/1 * * * *',
  $$
    SELECT net.http_post(
      url     := 'https://sydhhdgisrqtelvivjbz.supabase.co/functions/v1/task-scheduler',
      headers := jsonb_build_object(
        'Authorization', 'Bearer ' || (
          SELECT decrypted_secret
          FROM   vault.decrypted_secrets
          WHERE  name = 'supabase_service_role_jwt'
          LIMIT  1
        ),
        'Content-Type', 'application/json'
      ),
      body := '{}'::jsonb
    );
  $$
);

-- 3. Retry sweep every 2 minutes
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'requeue-stuck-notifications';
SELECT cron.schedule(
  'requeue-stuck-notifications',
  '*/2 * * * *',
  $$ SELECT internal.fn_requeue_stuck_notifications(); $$
);

-- ─────────────────────────────────────────────────────────────────
-- STEP 6: MONITORING VIEWS
-- ─────────────────────────────────────────────────────────────────
DROP VIEW IF EXISTS internal.notification_webhook_errors;
CREATE OR REPLACE VIEW internal.notification_webhook_errors AS
SELECT
  r.id,
  r.status_code,
  r.error_msg,
  r.created      AS attempted_at,
  r.timed_out,
  LEFT(r.content::text, 300) AS response_preview
FROM net._http_response r
WHERE r.status_code IS NULL
   OR r.status_code >= 400
ORDER BY r.created DESC;

GRANT SELECT ON internal.notification_webhook_errors TO service_role, postgres;

CREATE OR REPLACE VIEW internal.notification_queue_stuck AS
SELECT id, user_id, type, status, created_at, error_message
FROM public.notification_queue
WHERE status IN ('pending', 'dispatched')
  AND created_at < NOW() - INTERVAL '5 minutes'
ORDER BY created_at ASC;

GRANT SELECT ON internal.notification_queue_stuck TO service_role, postgres;

-- ─────────────────────────────────────────────────────────────────
-- VERIFICATION
-- ─────────────────────────────────────────────────────────────────
DO $$
BEGIN
  RAISE NOTICE '🛡️ Notification Cron Jobs & Webhooks configured successfully:';
  RAISE NOTICE '   • Instant webhook: trg_instant_notif active on notification_queue';
  RAISE NOTICE '   • Cron: task-scheduler-every-1min active';
  RAISE NOTICE '   • Cron: requeue-stuck-notifications active';
END $$;
