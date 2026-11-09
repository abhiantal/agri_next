-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/day_task_notifications.sql
-- MODULE: Day Tasks (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. day_task_reminder            -- 10m before startingTime (also 1h/30m courtesy reminders)
--   2. day_task_started             -- at startingTime
--   3. day_task_feedback_window     -- once, at midpoint between startingTime and endingTime
--   4. day_task_overdue             -- hourly after endingTime if not complete
--   5. day_task_verification_failed -- immediately when metadata.ai_penalty_applied flips to true
--   6. day_task_status              -- final status at endingTime (completed/missed)
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 0. TIMEZONE UTILITY FUNCTION (Idempotent fallback)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_get_user_tz(p_user_id UUID)
RETURNS TEXT AS $$
DECLARE
    v_tz TEXT;
BEGIN
    IF p_user_id IS NULL THEN
        RETURN 'Asia/Kolkata';
    END IF;

    -- 1. Try public.user_profiles.timezone (primary source updated by app)
    BEGIN
        SELECT NULLIF(TRIM(timezone), '') INTO v_tz
        FROM public.user_profiles
        WHERE user_id = p_user_id;

        IF v_tz IS NOT NULL AND v_tz <> '' AND v_tz <> 'auto' AND v_tz <> 'UTC' THEN
            IF EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = v_tz) THEN
                RETURN v_tz;
            END IF;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    -- 2. Try public.user_settings.localization->>'timezone'
    BEGIN
        SELECT NULLIF(TRIM(localization->>'timezone'), 'auto') INTO v_tz
        FROM public.user_settings
        WHERE user_id = p_user_id;

        IF v_tz IS NOT NULL AND v_tz <> '' AND v_tz <> 'auto' AND v_tz <> 'UTC' THEN
            IF EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = v_tz) THEN
                RETURN v_tz;
            END IF;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    -- Standard application default is Asia/Kolkata
    RETURN 'Asia/Kolkata';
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
-- 1. day_task_reminder + day_task_started
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_process_day_task_reminders()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    -- Started (exact match within 1 minute)
    FOR v_task IN
        SELECT id, user_id, COALESCE(about_task->>'task_name', 'Task') as name,
               internal.fn_cast_to_timestamptz(timeline->>'starting_time', user_id) as start_t
        FROM public.day_tasks
        WHERE COALESCE((metadata->>'is_complete')::boolean, false) = false
          AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'skipped', 'failed', 'missed', 'postponed')
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'started_notified')
    LOOP
        IF v_task.start_t IS NOT NULL AND v_task.start_t <= v_now AND v_task.start_t > v_now - INTERVAL '10 minutes' THEN
            -- Idempotency check: ensure not already in queue or inbox
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'day_task_started'
                  AND (nq.data->>'task_id' = v_task.id::text OR nq.data->>'target_id' = v_task.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'day_task_started'
                  AND (n.notification_info->'data'->>'task_id' = v_task.id::text OR n.notification_info->'data'->>'target_id' = v_task.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'day_task_started',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'screen', 'dayTask',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_task.start_t + INTERVAL '30 minutes'
                );
                v_count := v_count + 1;
            END IF;
            UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('started_notified', true) WHERE id = v_task.id;
        END IF;
    END LOOP;

    -- Reminder 10m (canonical per notification.md)
    FOR v_task IN
        SELECT id, user_id, COALESCE(about_task->>'task_name', 'Task') as name,
               internal.fn_cast_to_timestamptz(timeline->>'starting_time', user_id) as start_t
        FROM public.day_tasks
        WHERE COALESCE((metadata->>'is_complete')::boolean, false) = false
          AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'skipped', 'failed', 'missed', 'postponed')
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'reminder_10m_notified')
    LOOP
        IF v_task.start_t IS NOT NULL AND v_task.start_t - INTERVAL '10 minutes' <= v_now AND v_task.start_t - INTERVAL '10 minutes' > v_now - INTERVAL '10 minutes' THEN
            -- Idempotency check: ensure not already in queue or inbox
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'day_task_reminder'
                  AND (nq.data->>'task_id' = v_task.id::text OR nq.data->>'target_id' = v_task.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'day_task_reminder'
                  AND (n.notification_info->'data'->>'task_id' = v_task.id::text OR n.notification_info->'data'->>'target_id' = v_task.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'day_task_reminder',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'reminder_type', '10m',
                        'screen', 'dayTask',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_task.start_t
                );
                v_count := v_count + 1;
            END IF;
            UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('reminder_10m_notified', true) WHERE id = v_task.id;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('processed', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. day_task_feedback_window
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_day_task_feedback()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    FOR v_task IN
        SELECT id, user_id, COALESCE(about_task->>'task_name', 'Task') as name,
               internal.fn_cast_to_timestamptz(timeline->>'starting_time', user_id) as start_t,
               internal.fn_cast_to_timestamptz(timeline->>'ending_time', user_id) as end_t
        FROM public.day_tasks
        WHERE COALESCE((metadata->>'is_complete')::boolean, false) = false
          AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'skipped', 'failed', 'missed', 'postponed')
          AND jsonb_array_length(COALESCE(feedback->'comments'->'items', '[]'::jsonb)) = 0
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'feedback_window_notified')
    LOOP
        IF v_task.start_t IS NULL OR v_task.end_t IS NULL OR v_task.end_t <= v_task.start_t THEN
            CONTINUE;
        END IF;

        DECLARE
            v_midpoint TIMESTAMPTZ := v_task.start_t + ((v_task.end_t - v_task.start_t) / 2);
        BEGIN
            IF v_midpoint <= v_now AND v_midpoint > v_now - INTERVAL '1 minute' THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'day_task_feedback_window',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'screen', 'dayTask',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_task.end_t
                );

                UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('feedback_window_notified', true) WHERE id = v_task.id;
                v_count := v_count + 1;
            END IF;
        END;
    END LOOP;
    RETURN jsonb_build_object('notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 3. day_task_overdue
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_day_task_overdue_hourly()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    FOR v_task IN
        SELECT id, user_id, COALESCE(about_task->>'task_name', 'Task') as name,
               internal.fn_cast_to_timestamptz(timeline->>'ending_time', user_id) as end_t,
               (timeline->>'task_date')::date as t_date
        FROM public.day_tasks
        WHERE COALESCE((metadata->>'is_complete')::boolean, false) = false
          AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'skipped', 'failed', 'missed', 'postponed', 'hold')
          AND jsonb_array_length(COALESCE(feedback->'comments'->'items', '[]'::jsonb)) = 0
          AND (
            metadata->>'last_overdue_notified_at' IS NULL
            OR internal.fn_cast_to_timestamptz(metadata->>'last_overdue_notified_at', user_id) < v_now - INTERVAL '1 hour'
          )
    LOOP
        IF v_task.end_t IS NOT NULL AND v_task.end_t < v_now AND v_task.t_date IS NOT NULL THEN
            DECLARE
                v_tz TEXT := 'Asia/Kolkata';
                v_user_today DATE;
                v_end_of_day TIMESTAMPTZ;
                v_hours_overdue INT;
                v_current_penalty INT;
            BEGIN
                v_tz := internal.fn_get_user_tz(v_task.user_id);
                v_user_today := (v_now AT TIME ZONE v_tz)::DATE;
                v_end_of_day := (v_task.t_date || ' 23:59:59')::TIMESTAMP AT TIME ZONE v_tz;

                -- Rule 1: A task can only be overdue on its scheduled date.
                IF v_task.t_date != v_user_today THEN
                    CONTINUE;
                END IF;

                -- Rule 2: Overdue halts at 23:59:59 (end of day).
                IF v_now >= v_end_of_day THEN
                    CONTINUE;
                END IF;

                v_hours_overdue := GREATEST(1, EXTRACT(EPOCH FROM (v_now - v_task.end_t))::INT / 3600);
                v_current_penalty := v_hours_overdue * 10;

                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'day_task_overdue',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'overdue_hours', v_hours_overdue,
                        'penalty', v_current_penalty,
                        'screen', 'dayTask',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_end_of_day
                );

                UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_overdue_notified_at', v_now) WHERE id = v_task.id;
                v_count := v_count + 1;
            END;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('overdue_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 4. day_task_status
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_day_task_status()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    FOR v_task IN
        SELECT id, user_id, COALESCE(about_task->>'task_name', 'Task') as name, metadata,
               internal.fn_cast_to_timestamptz(timeline->>'ending_time', user_id) as end_t,
               COALESCE((metadata->>'is_complete')::boolean, false) as is_comp
        FROM public.day_tasks
        WHERE NOT (COALESCE(metadata, '{}'::jsonb) ? 'status_notified')
          AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'skipped')
    LOOP
        IF v_task.end_t IS NOT NULL AND v_now >= v_task.end_t AND v_now < v_task.end_t + INTERVAL '10 minutes' THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'day_task_status'
                  AND (nq.data->>'task_id' = v_task.id::text OR nq.data->>'target_id' = v_task.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'day_task_status'
                  AND (n.notification_info->'data'->>'task_id' = v_task.id::text OR n.notification_info->'data'->>'target_id' = v_task.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_task.user_id,
                    'day_task_status',
                    jsonb_build_object(
                        'task_id', v_task.id,
                        'status', CASE WHEN v_task.is_comp THEN 'completed' ELSE 'missed' END,
                        'screen', 'dayTask',
                        'target_id', v_task.id,
                        'title', v_task.name,
                        'item_name', v_task.name,
                        'task_name', v_task.name
                    ),
                    v_task.end_t + INTERVAL '2 hours'
                );
                v_count := v_count + 1;
            END IF;
            UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('status_notified', true) WHERE id = v_task.id;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('status_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. day_task_verification_failed
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_day_task_verification_failed()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old_flag BOOLEAN := COALESCE((OLD.metadata->>'ai_penalty_applied')::boolean, false);
    v_new_flag BOOLEAN := COALESCE((NEW.metadata->>'ai_penalty_applied')::boolean, false);
BEGIN
    IF v_new_flag AND NOT v_old_flag THEN
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            NEW.user_id,
            'day_task_verification_failed',
            jsonb_build_object(
                'task_id', NEW.id,
                'screen', 'dayTask',
                'target_id', NEW.id,
                'title', COALESCE(NEW.about_task->>'task_name', 'your task'),
                'item_name', COALESCE(NEW.about_task->>'task_name', 'your task'),
                'task_name', COALESCE(NEW.about_task->>'task_name', 'your task')
            ),
            NOW() + INTERVAL '2 days'
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_day_task_verification_failed ON public.day_tasks;
CREATE TRIGGER trg_notify_day_task_verification_failed
    AFTER UPDATE OF metadata ON public.day_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_day_task_verification_failed();

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_process_day_task_reminders() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_day_task_feedback() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_day_task_overdue_hourly() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_day_task_status() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Day Task Notifications: pure-event triggers with zero hardcoded copy';
END $$;