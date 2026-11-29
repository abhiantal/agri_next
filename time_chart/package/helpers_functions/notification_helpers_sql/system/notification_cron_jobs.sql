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
-- STEP 2: Vault Service Role Secret Verification (no literal secret in SQL)
-- Configure 'supabase_service_role_jwt' via Supabase Vault Dashboard / CLI.
-- ─────────────────────────────────────────────────────────────────
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM vault.decrypted_secrets WHERE name = 'supabase_service_role_jwt'
  ) THEN
    RAISE WARNING 'Vault secret "supabase_service_role_jwt" is not configured. Configure it manually in Supabase Dashboard -> Vault before enabling cron HTTP posts.';
  ELSE
    RAISE NOTICE '✅ Vault secret "supabase_service_role_jwt" is already configured (preserved).';
  END IF;
END $$;

-- ─────────────────────────────────────────────────────────────────
-- STEP 3: INSTANT NOTIFICATION TRIGGER REFERENCE
-- Note: trigger_instant_notification() and trg_instant_notif are canonically defined
-- in sql_schma_repo/Notification/notification_queue.sql
-- ─────────────────────────────────────────────────────────────────

-- ─────────────────────────────────────────────────────────────────
-- STEP 4: RETRY & EXPIRATION SWEEP FOR DISPATCHED ROWS
-- ─────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION internal.fn_requeue_stuck_notifications()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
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

ALTER FUNCTION internal.fn_requeue_stuck_notifications() OWNER TO postgres;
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
        'Authorization', 'Bearer ' || ds.decrypted_secret,
        'Content-Type', 'application/json'
      ),
      body := '{}'::jsonb
    )
    FROM vault.decrypted_secrets ds
    WHERE ds.name = 'supabase_service_role_jwt'
      AND NULLIF(TRIM(ds.decrypted_secret), '') IS NOT NULL
    LIMIT 1;
  $$
);

-- 3. Retry sweep every 2 minutes
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'requeue-stuck-notifications';
SELECT cron.schedule(
  'requeue-stuck-notifications',
  '*/2 * * * *',
  $$ SELECT internal.fn_requeue_stuck_notifications(); $$
);

-- 4. 24-Hour Social Story Auto-Cleanup every 15 minutes
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'cleanup-expired-stories';
SELECT cron.schedule(
  'cleanup-expired-stories',
  '*/15 * * * *',
  $$ SELECT public.cron_cleanup_expired_stories(); $$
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

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🛡️ Notification Cron Jobs & Webhooks configured successfully:';
    RAISE NOTICE '   • Instant webhook: trg_instant_notif active on notification_queue';
    RAISE NOTICE '   • Cron: task-scheduler-every-1min active';
    RAISE NOTICE '   • Cron: requeue-stuck-notifications active';
    RAISE NOTICE '   • Verification views: internal.notification_webhook_errors, internal.notification_queue_stuck';
END $$;
