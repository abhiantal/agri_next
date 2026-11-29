-- ============================================================
-- 📁 FILE 10: NOTIFICATIONS TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    type TEXT,
    notification_info JSONB NOT NULL,
    is_read BOOLEAN DEFAULT FALSE,
    read_at TIMESTAMPTZ,
    metadata JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_notifications_user_id ON public.notifications(user_id);
CREATE INDEX IF NOT EXISTS idx_notifications_is_read ON public.notifications(user_id, is_read) WHERE is_read = FALSE;
CREATE INDEX IF NOT EXISTS idx_notifications_created ON public.notifications(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_type ON public.notifications((notification_info->>'type'));
CREATE INDEX IF NOT EXISTS idx_notifications_type_col ON public.notifications(type);
CREATE INDEX IF NOT EXISTS idx_notifications_user_unread ON public.notifications(user_id, created_at DESC) WHERE is_read = FALSE;
CREATE INDEX IF NOT EXISTS idx_notifications_updated ON public.notifications(updated_at DESC);

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notifications' AND policyname = 'notifications_select_own') THEN
DROP POLICY IF EXISTS "notifications_select_own" ON public.notifications;
        CREATE POLICY "notifications_select_own" ON public.notifications
            FOR SELECT USING (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notifications' AND policyname = 'notifications_insert_system') THEN
DROP POLICY IF EXISTS "notifications_insert_system" ON public.notifications;
        CREATE POLICY "notifications_insert_system" ON public.notifications
            FOR INSERT WITH CHECK (auth.uid() IS NOT NULL AND user_id = auth.uid());
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notifications' AND policyname = 'notifications_update_own') THEN
DROP POLICY IF EXISTS "notifications_update_own" ON public.notifications;
        CREATE POLICY "notifications_update_own" ON public.notifications
            FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'notifications' AND policyname = 'notifications_delete_own') THEN
DROP POLICY IF EXISTS "notifications_delete_own" ON public.notifications;
        CREATE POLICY "notifications_delete_own" ON public.notifications
            FOR DELETE USING (auth.uid() = user_id);
    END IF;
END $$;

-- ============================================================
-- FUNCTION 1: Create notification
-- ============================================================
CREATE OR REPLACE FUNCTION public.create_notification(
    p_user_id UUID,
    p_type TEXT,
    p_title TEXT,
    p_body TEXT,
    p_data JSONB DEFAULT NULL,
    p_action_url TEXT DEFAULT NULL,
    p_image_url TEXT DEFAULT NULL
)
RETURNS UUID
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_notification_id UUID;
BEGIN
    INSERT INTO public.notifications (
        user_id,
        type,
        notification_info,
        metadata
    )
    VALUES (
        p_user_id,
        p_type,
        jsonb_build_object(
            'type', p_type,
            'title', p_title,
            'body', p_body,
            'data', COALESCE(p_data, '{}'::jsonb),
            'action_url', p_action_url,
            'image_url', p_image_url
        ),
        jsonb_build_object('created_by', 'system')
    )
    RETURNING id INTO v_notification_id;

    RETURN v_notification_id;
END;
$$;

-- ============================================================
-- FUNCTION 2: Mark notification as read
-- ============================================================
CREATE OR REPLACE FUNCTION public.mark_notification_read(
    p_notification_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check (handles NULL p_user_id / NULL auth.uid())
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized: You can only mark your own notifications as read';
    END IF;

    UPDATE public.notifications
    SET is_read = TRUE, read_at = NOW(), updated_at = NOW()
    WHERE id = p_notification_id AND user_id = p_user_id;

    RETURN FOUND;
END;
$$;

-- ============================================================
-- FUNCTION 3: Mark all notifications as read
-- ============================================================
CREATE OR REPLACE FUNCTION public.mark_all_notifications_read(
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS INTEGER
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_count INTEGER;
BEGIN
    -- [SECURITY] Ownership check (handles NULL p_user_id / NULL auth.uid())
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized: You can only mark your own notifications as read';
    END IF;

    UPDATE public.notifications
    SET is_read = TRUE, read_at = NOW(), updated_at = NOW()
    WHERE user_id = p_user_id AND (is_read = FALSE OR is_read IS NULL);

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;

-- ============================================================
-- FUNCTION 4: Get unread notification count
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_unread_notification_count(
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS INTEGER
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_count INTEGER;
BEGIN
    -- [SECURITY] Ownership check (handles NULL p_user_id / NULL auth.uid())
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.notifications
    WHERE user_id = p_user_id AND (is_read = FALSE OR is_read IS NULL);

    RETURN v_count;
END;
$$;

-- ============================================================
-- FUNCTION 5: Delete user notification (Seen-and-Purge)
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_delete_user_notification(
    p_user_id UUID,
    p_notification_id UUID
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check (handles NULL p_user_id / NULL auth.uid())
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized: You can only delete your own notifications';
    END IF;

    -- Delete from persistent history
    DELETE FROM public.notifications
    WHERE id = p_notification_id AND user_id = p_user_id;

    -- Delete from transient push queue if still pending
    DELETE FROM public.notification_queue
    WHERE id = p_notification_id AND user_id = p_user_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- FUNCTION 6: Delete all user notifications (Seen-and-Purge)
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_delete_all_user_notifications(
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check (handles NULL p_user_id / NULL auth.uid())
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized: You can only delete your own notifications';
    END IF;

    -- Delete all from persistent history
    DELETE FROM public.notifications
    WHERE user_id = p_user_id;

    -- Delete all from transient push queue if still pending
    DELETE FROM public.notification_queue
    WHERE user_id = p_user_id;

    RETURN TRUE;
END;
$$;

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE EXECUTE ON FUNCTION public.fn_delete_user_notification(UUID, UUID) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.fn_delete_all_user_notifications(UUID) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.create_notification(UUID, TEXT, TEXT, TEXT, JSONB, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.notifications TO postgres, service_role, authenticated;
GRANT EXECUTE ON FUNCTION public.create_notification(UUID, TEXT, TEXT, TEXT, JSONB, TEXT, TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.mark_notification_read(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.mark_all_notifications_read(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_unread_notification_count(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.fn_delete_user_notification(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.fn_delete_all_user_notifications(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- TRIGGER: Updated at
-- ============================================================
-- Note: update_updated_at_column should exist in common helpers
DROP TRIGGER IF EXISTS update_notifications_updated_at ON public.notifications;
CREATE TRIGGER update_notifications_updated_at
    BEFORE UPDATE ON public.notifications
    FOR EACH ROW 
    EXECUTE FUNCTION public.update_updated_at_column();
-- ============================================================
-- TRIGGER: Ensure notification type and data completeness
-- ============================================================
CREATE SCHEMA IF NOT EXISTS internal;

-- Drop legacy public function if present to resolve Supabase linter warnings
DROP TRIGGER IF EXISTS trg_ensure_notification_type ON public.notifications;
DROP FUNCTION IF EXISTS public.trg_fn_ensure_notification_type() CASCADE;

CREATE OR REPLACE FUNCTION internal.trg_fn_ensure_notification_type()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    -- 1. Ensure type column is not null or empty
    IF NEW.type IS NULL OR trim(NEW.type) = '' THEN
        NEW.type := NULLIF(NEW.notification_info->>'type', '');
    END IF;

    IF NEW.type IS NULL OR trim(NEW.type) = '' THEN
        NEW.type := NULLIF(NEW.notification_info->'data'->>'type', '');
    END IF;

    IF NEW.type IS NULL OR trim(NEW.type) = '' THEN
        NEW.type := 'system';
    END IF;

    -- 2. Ensure notification_info structure and type alignment
    IF NEW.notification_info IS NULL THEN
        NEW.notification_info := jsonb_build_object(
            'type', NEW.type,
            'title', 'Notification',
            'body', '',
            'data', jsonb_build_object(
                'id', COALESCE(NEW.id, gen_random_uuid()),
                'notification_id', COALESCE(NEW.id, gen_random_uuid()),
                'type', NEW.type,
                'user_id', NEW.user_id,
                'userId', NEW.user_id
            )
        );
    ELSE
        -- Ensure top-level type matches NEW.type
        IF NEW.notification_info->>'type' IS NULL OR trim(NEW.notification_info->>'type') = '' THEN
            NEW.notification_info := jsonb_set(NEW.notification_info, '{type}', to_jsonb(NEW.type));
        END IF;

        -- Ensure data is an object and contains normalized fields
        NEW.notification_info := jsonb_set(
            NEW.notification_info,
            '{data}',
            COALESCE(NEW.notification_info->'data', '{}'::jsonb) || jsonb_build_object(
                'id', COALESCE(NEW.id, gen_random_uuid()),
                'notification_id', COALESCE(NEW.id, gen_random_uuid()),
                'type', NEW.type,
                'user_id', NEW.user_id,
                'userId', NEW.user_id,
                'target_id', COALESCE(
                    NEW.notification_info->'data'->>'target_id',
                    NEW.notification_info->'data'->>'targetId',
                    NEW.notification_info->'data'->>'task_id',
                    NEW.notification_info->'data'->>'taskId',
                    NEW.notification_info->'data'->>'bucket_id',
                    NEW.notification_info->'data'->>'goal_id',
                    NEW.notification_info->'data'->>'diary_id'
                ),
                'targetId', COALESCE(
                    NEW.notification_info->'data'->>'target_id',
                    NEW.notification_info->'data'->>'targetId',
                    NEW.notification_info->'data'->>'task_id',
                    NEW.notification_info->'data'->>'taskId',
                    NEW.notification_info->'data'->>'bucket_id',
                    NEW.notification_info->'data'->>'goal_id',
                    NEW.notification_info->'data'->>'diary_id'
                )
            )
        );
    END IF;

    RETURN NEW;
END;
$$;

-- Revoke execute from public/anon, grant to authenticated and service roles
REVOKE EXECUTE ON FUNCTION internal.trg_fn_ensure_notification_type() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.trg_fn_ensure_notification_type() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_ensure_notification_type ON public.notifications;
CREATE TRIGGER trg_ensure_notification_type
    BEFORE INSERT OR UPDATE ON public.notifications
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_fn_ensure_notification_type();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.notifications table ready';
    RAISE NOTICE '   - 2 triggers (update_updated_at, trg_ensure_notification_type)';
    RAISE NOTICE '   - 5 functions:';
    RAISE NOTICE '     • create_notification()';
    RAISE NOTICE '     • mark_notification_read()';
    RAISE NOTICE '     • mark_all_notifications_read()';
    RAISE NOTICE '     • get_unread_notification_count()';
    RAISE NOTICE '     • internal.trg_fn_ensure_notification_type()';
    RAISE NOTICE '   - 4 RLS policies';
    RAISE NOTICE '   - 7 indexes';
END $$;