-- ==============================================================================
-- 🔔 NOTIFICATION QUEUE TABLE & DISPATCH TRIGGER
-- File: package/sql_schma_repo/Notification/notification_queue.sql
-- Purpose: Transient queue buffer for outbound push notifications (FCM / APNs)
-- and automatic synchronization to in-app public.notifications inbox.
-- ==============================================================================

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

-- Indexes for lightning-fast queue polling & TTL sweeps
CREATE INDEX IF NOT EXISTS idx_notification_queue_user_status ON public.notification_queue(user_id, status);
CREATE INDEX IF NOT EXISTS idx_notification_queue_status ON public.notification_queue(status) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS idx_notification_queue_pending_expires ON public.notification_queue(status, expires_at) WHERE status = 'pending';

-- ==============================================================================
-- 2. ROW LEVEL SECURITY
-- ==============================================================================
ALTER TABLE public.notification_queue ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    -- User Select Policy (Users can see notifications addressed to them)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notification_queue' AND policyname = 'user_view_own') THEN
        DROP POLICY IF EXISTS "user_view_own" ON public.notification_queue;
        CREATE POLICY "user_view_own" ON public.notification_queue
            FOR SELECT TO authenticated
            USING (auth.uid() = user_id);
    END IF;

    -- User Insert Policy (In-App Queued Push triggers)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notification_queue' AND policyname = 'user_insert_own') THEN
        DROP POLICY IF EXISTS "user_insert_own" ON public.notification_queue;
        CREATE POLICY "user_insert_own" ON public.notification_queue
            FOR INSERT TO authenticated
            WITH CHECK (auth.uid() = user_id);
    END IF;

    -- User Delete Policy (Seen-and-Purge support)
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notification_queue' AND policyname = 'user_delete_own') THEN
        DROP POLICY IF EXISTS "user_delete_own" ON public.notification_queue;
        CREATE POLICY "user_delete_own" ON public.notification_queue
            FOR DELETE TO authenticated
            USING (auth.uid() = user_id);
    END IF;
END $$;

-- ==============================================================================
-- 3. PERMISSIONS & GRANTS
-- ==============================================================================
REVOKE ALL ON TABLE public.notification_queue FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON TABLE public.notification_queue TO authenticated;
GRANT ALL ON TABLE public.notification_queue TO postgres, service_role;
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;

-- ==============================================================================
-- 4. PG_NET WEBHOOK ERROR MONITORING VIEW
-- Helper view to debug background HTTP posts failing inside PostgreSQL
-- ==============================================================================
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

GRANT SELECT ON internal.notification_webhook_errors TO service_role;

-- ==============================================================================
-- 5. INSTANT NOTIFICATION PROPAGATION & DISPATCH TRIGGER
-- Synchronizes queued item to public.notifications and triggers Edge Function
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.trigger_instant_notification()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_jwt         TEXT;
    v_image_url   TEXT;
    v_request_id  BIGINT;
    v_target_id   TEXT;
    v_edge_url    TEXT;
    v_project_ref TEXT;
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

    -- 1. Ensure notification exists immediately in public.notifications inbox (excluding transient call signaling)
    IF NEW.type NOT IN ('incoming_call', 'call_cancelled', 'call_ended') THEN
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
    END IF;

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

            -- Dynamically resolve project URL from vault or settings
            BEGIN
                SELECT decrypted_secret INTO v_project_ref
                FROM vault.decrypted_secrets
                WHERE name = 'supabase_project_ref'
                LIMIT 1;
            EXCEPTION WHEN OTHERS THEN
                v_project_ref := NULL;
            END;

            IF v_project_ref IS NOT NULL AND v_project_ref <> '' THEN
                v_edge_url := 'https://' || v_project_ref || '.supabase.co/functions/v1/send-notification';
            ELSE
                v_edge_url := 'https://sydhhdgisrqtelvivjbz.supabase.co/functions/v1/send-notification';
            END IF;

            SELECT net.http_post(
                url     := v_edge_url,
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

ALTER FUNCTION internal.trigger_instant_notification() OWNER TO postgres;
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
    RAISE NOTICE '✅ public.notification_queue & instant dispatch trigger ready';
END $$;
