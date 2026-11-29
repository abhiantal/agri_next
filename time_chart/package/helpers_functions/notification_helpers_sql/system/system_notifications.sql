-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/system/system_notifications.sql
-- MODULE: System Alerts (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. system_alert   -- general system alerts for security or account activity
--   2. system_update  -- new app version available
--   3. maintenance    -- scheduled maintenance warnings
--   4. announcement   -- general announcements and new feature news
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. system_alert
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_send_system_alert(p_user_id UUID, p_title TEXT DEFAULT NULL, p_body TEXT DEFAULT NULL)
RETURNS VOID SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        p_user_id,
        'system_alert',
        jsonb_build_object(
            'screen', 'settings',
            'target_id', p_user_id,
            'title', p_title,
            'message', p_body
        ),
        NOW() + INTERVAL '30 days'
    );
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. system_update
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_send_system_update(p_user_id UUID, p_version TEXT, p_forced BOOLEAN DEFAULT false)
RETURNS VOID SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        p_user_id,
        'system_update',
        jsonb_build_object(
            'version', p_version,
            'forced', p_forced,
            'screen', 'settings',
            'target_id', p_user_id
        ),
        NOW() + INTERVAL '30 days'
    );
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.fn_broadcast_system_update(p_version TEXT, p_forced BOOLEAN DEFAULT false)
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_count INT;
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    SELECT
        user_id,
        'system_update',
        jsonb_build_object(
            'version', p_version,
            'forced', p_forced,
            'screen', 'settings',
            'target_id', user_id
        ),
        NOW() + INTERVAL '30 days'
    FROM public.user_profiles;

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN jsonb_build_object('sent', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 3. maintenance
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_send_maintenance(p_user_id UUID, p_start_time TEXT)
RETURNS VOID SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        p_user_id,
        'maintenance',
        jsonb_build_object(
            'startTime', p_start_time,
            'screen', 'settings',
            'target_id', p_user_id
        ),
        NOW() + INTERVAL '2 days'
    );
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.fn_broadcast_maintenance(p_start_time TEXT)
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_count INT;
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    SELECT
        user_id,
        'maintenance',
        jsonb_build_object(
            'startTime', p_start_time,
            'screen', 'settings',
            'target_id', user_id
        ),
        NOW() + INTERVAL '2 days'
    FROM public.user_profiles;

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN jsonb_build_object('sent', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 4. announcement
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_send_announcement(p_user_id UUID, p_title TEXT DEFAULT NULL, p_body TEXT DEFAULT NULL)
RETURNS VOID SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
        p_user_id,
        'announcement',
        jsonb_build_object(
            'screen', 'personalNav',
            'target_id', p_user_id,
            'title', p_title,
            'message', p_body
        ),
        NOW() + INTERVAL '30 days'
    );
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.fn_broadcast_announcement(p_title TEXT DEFAULT NULL, p_body TEXT DEFAULT NULL)
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_count INT;
BEGIN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    SELECT
        user_id,
        'announcement',
        jsonb_build_object(
            'screen', 'personalNav',
            'target_id', user_id,
            'title', p_title,
            'message', p_body
        ),
        NOW() + INTERVAL '30 days'
    FROM public.user_profiles;

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN jsonb_build_object('sent', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_send_system_alert(UUID, TEXT, TEXT) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_send_system_update(UUID, TEXT, BOOLEAN) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_broadcast_system_update(TEXT, BOOLEAN) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_send_maintenance(UUID, TEXT) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_broadcast_maintenance(TEXT) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_send_announcement(UUID, TEXT, TEXT) FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_broadcast_announcement(TEXT, TEXT) FROM public, anon, authenticated;

GRANT EXECUTE ON FUNCTION internal.fn_send_system_alert(UUID, TEXT, TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_send_system_update(UUID, TEXT, BOOLEAN) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_broadcast_system_update(TEXT, BOOLEAN) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_send_maintenance(UUID, TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_broadcast_maintenance(TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_send_announcement(UUID, TEXT, TEXT) TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.fn_broadcast_announcement(TEXT, TEXT) TO service_role, postgres;

DO $$
BEGIN
    RAISE NOTICE '🛡️ System Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ system announcements & maintenance notifications engine ready';
END $$;
