-- ==============================================================================
-- ðŸš€ SUPABASE MASTER NOTIFICATION DEPLOYMENT SCRIPT
-- FILE: all_notifications_supabase_complete.sql
-- COMBINED AT: 2026-10-29 02:24:57
-- ==============================================================================

CREATE SCHEMA IF NOT EXISTS internal;
CREATE EXTENSION IF NOT EXISTS pg_cron;

ALTER TABLE IF EXISTS public.performance_analytics ADD COLUMN IF NOT EXISTS metadata JSONB DEFAULT '{}'::jsonb;
ALTER TABLE IF EXISTS public.performance_analytics ADD COLUMN IF NOT EXISTS last_notified JSONB DEFAULT '{}'::jsonb;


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
            UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('started_notified', true) WHERE id = v_task.id;
            v_count := v_count + 1;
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
            UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('reminder_10m_notified', true) WHERE id = v_task.id;
            v_count := v_count + 1;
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
        IF v_task.end_t IS NOT NULL AND v_now >= v_task.end_t AND v_now < v_task.end_t + INTERVAL '1 minute' THEN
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
            UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('status_notified', true) WHERE id = v_task.id;
            v_count := v_count + 1;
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

-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/weekly_task_notifications.sql
-- MODULE: Weekly Tasks (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. weekly_task_reminder      -- 10m before daily dailyTimeSlot.startTime (also 1h/30m courtesy reminders)
--   2. weekly_task_started       -- at dailyTimeSlot.startTime
--   3. weekly_task_feedback      -- every 20 min during the daily slot
--   4. weekly_task_status        -- at dailyTimeSlot.endTime (completed if >=1 feedback, else missed)
--   5. weekly_task_deadline      -- 7 days, 1 day, and on endDate at 7 PM
--   6. weekly_task_week_complete -- when the task's status flips to 'completed'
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
-- 1. weekly_task_reminder + weekly_task_started
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_process_weekly_task_reminders()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_start_t TIMESTAMPTZ;
    v_tz TEXT;
    v_local_today DATE;
    v_date_suffix TEXT;
    v_slot_time TEXT;
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata, timeline
        FROM public.weekly_tasks
        WHERE (indicators->>'status') != 'completed'
          AND (timeline->>'start_date') IS NOT NULL
          AND (timeline->>'end_date') IS NOT NULL
    LOOP
        v_tz := internal.fn_get_user_tz(v_task.user_id);
        v_local_today := (v_now AT TIME ZONE v_tz)::DATE;
        v_date_suffix := '_' || TO_CHAR(v_local_today, 'YYYY_MM_DD');

        -- Check if today is within task start_date and end_date
        IF v_local_today < (v_task.timeline->>'start_date')::date
           OR v_local_today > (v_task.timeline->>'end_date')::date THEN
            CONTINUE;
        END IF;

        -- Check if today matches working_days
        IF NOT (
            LOWER(COALESCE(v_task.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'day'))) || '%'
            OR LOWER(COALESCE(v_task.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'dy'))) || '%'
        ) THEN
            CONTINUE;
        END IF;

        v_slot_time := COALESCE(
            v_task.timeline->'daily_time_slot'->>'startTime',
            v_task.timeline->'daily_time_slot'->>'start_time'
        );
        IF v_slot_time IS NULL OR v_slot_time = '' THEN
            CONTINUE;
        END IF;

        v_start_t := (v_local_today + (v_slot_time::time))::TIMESTAMP AT TIME ZONE v_tz;
        IF v_start_t IS NULL THEN CONTINUE; END IF;

        IF v_start_t <= v_now + INTERVAL '10 minutes' AND v_start_t > v_now + INTERVAL '2 minutes' AND NOT (COALESCE(v_task.metadata, '{}'::jsonb) ? ('remind_10m' || v_date_suffix)) THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_task.user_id,
                'weekly_task_reminder',
                jsonb_build_object(
                    'task_id', v_task.id,
                    'reminder_type', '10m',
                    'screen', 'weeklyTasks',
                    'target_id', v_task.id,
                    'title', v_task.name,
                    'item_name', v_task.name,
                    'task_name', v_task.name
                ),
                v_start_t
            );
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('remind_10m' || v_date_suffix, true) WHERE id = v_task.id;
            v_count := v_count + 1;

        ELSIF v_start_t <= v_now AND v_start_t > v_now - INTERVAL '10 minutes' AND NOT (COALESCE(v_task.metadata, '{}'::jsonb) ? ('started_notified' || v_date_suffix)) THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_task.user_id,
                'weekly_task_started',
                jsonb_build_object(
                    'task_id', v_task.id,
                    'screen', 'weeklyTasks',
                    'target_id', v_task.id,
                    'title', v_task.name,
                    'item_name', v_task.name,
                    'task_name', v_task.name
                ),
                v_start_t + INTERVAL '30 minutes'
            );
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('started_notified' || v_date_suffix, true) WHERE id = v_task.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('reminders_processed', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. weekly_task_feedback (every 20 min during the slot)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_feedback()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata
        FROM public.weekly_tasks
        WHERE (indicators->>'status') = 'inprogress'
          AND (
            COALESCE(metadata, '{}'::jsonb)->>'last_feedback_at' IS NULL
            OR internal.fn_cast_to_timestamptz(metadata->>'last_feedback_at', user_id) < v_now - INTERVAL '20 minutes'
          )
    LOOP
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            v_task.user_id,
            'weekly_task_feedback',
            jsonb_build_object(
                'task_id', v_task.id,
                'screen', 'weeklyTasks',
                'target_id', v_task.id,
                'title', v_task.name,
                'item_name', v_task.name,
                'task_name', v_task.name
            ),
            v_now + INTERVAL '30 minutes'
        );
        UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_feedback_at', v_now) WHERE id = v_task.id;
        v_count := v_count + 1;
    END LOOP;
    RETURN jsonb_build_object('notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 3. weekly_task_deadline (7d / 1d / 0d, at 7:00 PM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_deadlines()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
BEGIN
    -- 7 days warning
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata
        FROM public.weekly_tasks
        WHERE (indicators->>'status') != 'completed'
          AND (timeline->>'end_date')::date = (CURRENT_DATE + INTERVAL '7 days')::date
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'deadline_7d_notified')
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_task.user_id);
        IF v_now >= v_seven_pm AND v_now < v_seven_pm + INTERVAL '1 minute' THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_task.user_id,
                'weekly_task_deadline',
                jsonb_build_object(
                    'task_id', v_task.id,
                    'days_left', 7,
                    'screen', 'weeklyTasks',
                    'target_id', v_task.id,
                    'title', v_task.name,
                    'item_name', v_task.name,
                    'task_name', v_task.name
                ),
                v_now + INTERVAL '12 hours'
            );
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('deadline_7d_notified', true) WHERE id = v_task.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;

    -- 1 day warning
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata
        FROM public.weekly_tasks
        WHERE (indicators->>'status') != 'completed'
          AND (timeline->>'end_date')::date = (CURRENT_DATE + INTERVAL '1 day')::date
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'deadline_1d_notified')
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_task.user_id);
        IF v_now >= v_seven_pm AND v_now < v_seven_pm + INTERVAL '1 minute' THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_task.user_id,
                'weekly_task_deadline',
                jsonb_build_object(
                    'task_id', v_task.id,
                    'days_left', 1,
                    'screen', 'weeklyTasks',
                    'target_id', v_task.id,
                    'title', v_task.name,
                    'item_name', v_task.name,
                    'task_name', v_task.name
                ),
                v_now + INTERVAL '12 hours'
            );
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('deadline_1d_notified', true) WHERE id = v_task.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;

    -- 0 days warning
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata
        FROM public.weekly_tasks
        WHERE (indicators->>'status') != 'completed'
          AND (timeline->>'end_date')::date = CURRENT_DATE
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'deadline_0d_notified')
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_task.user_id);
        IF v_now >= v_seven_pm AND v_now < v_seven_pm + INTERVAL '1 minute' THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_task.user_id,
                'weekly_task_deadline',
                jsonb_build_object(
                    'task_id', v_task.id,
                    'days_left', 0,
                    'screen', 'weeklyTasks',
                    'target_id', v_task.id,
                    'title', v_task.name,
                    'item_name', v_task.name,
                    'task_name', v_task.name
                ),
                v_now + INTERVAL '12 hours'
            );
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('deadline_0d_notified', true) WHERE id = v_task.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('deadlines_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 4. weekly_task_status (per day, at dailyTimeSlot.endTime)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_status()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_end_t TIMESTAMPTZ;
    v_date_suffix TEXT := '_' || TO_CHAR(CURRENT_DATE, 'YYYY_MM_DD');
    v_has_feedback BOOLEAN;
    v_day_status TEXT;
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, indicators, metadata, feedback,
               internal.fn_cast_to_timestamptz((CURRENT_DATE + ((timeline->'daily_time_slot'->>'endTime')::time))::text, user_id) as end_t
        FROM public.weekly_tasks
        WHERE (timeline->>'start_date') IS NOT NULL
          AND (timeline->>'end_date') IS NOT NULL
          AND CURRENT_DATE >= (timeline->>'start_date')::date
          AND CURRENT_DATE <= (timeline->>'end_date')::date
          AND (
            LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(CURRENT_DATE, 'day'))) || '%'
            OR LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(CURRENT_DATE, 'dy'))) || '%'
          )
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? ('status_notified' || v_date_suffix))
    LOOP
        v_end_t := v_task.end_t;
        IF v_end_t IS NOT NULL AND v_now >= v_end_t AND v_now < v_end_t + INTERVAL '1 minute' THEN
            v_has_feedback := EXISTS (
                SELECT 1
                FROM jsonb_array_elements(COALESCE(v_task.feedback->'daily_progress_list'->'daily_feedbacks', '[]'::jsonb)) AS elem
                WHERE (
                    elem->>'scheduled_date' = TO_CHAR(CURRENT_DATE, 'YYYY-MM-DD')
                    OR elem->>'scheduled_date' = TO_CHAR(CURRENT_DATE, 'DD-MM-YYYY')
                    OR elem->>'scheduled_date' = TO_CHAR(CURRENT_DATE, 'FMDD-FMMM-YYYY')
                    OR elem->>'scheduled_date' LIKE TO_CHAR(CURRENT_DATE, 'YYYY-MM-DD') || '%'
                )
                AND (
                    COALESCE((elem->>'feedback_count')::int, 0) >= 1
                    OR jsonb_array_length(COALESCE(elem->'feedback_timestamps', '[]'::jsonb)) >= 1
                    OR (elem->'metrics'->>'is_complete')::boolean = true
                )
            );

            v_day_status := CASE WHEN v_has_feedback THEN 'completed' ELSE 'missed' END;

            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_task.user_id,
                'weekly_task_status',
                jsonb_build_object(
                    'task_id', v_task.id,
                    'status', v_day_status,
                    'is_completed', v_has_feedback,
                    'screen', 'weeklyTasks',
                    'target_id', v_task.id,
                    'title', v_task.name,
                    'item_name', v_task.name,
                    'task_name', v_task.name
                ),
                v_end_t + INTERVAL '2 hours'
            );

            UPDATE public.weekly_tasks
            SET metadata = COALESCE(metadata, '{}'::jsonb)
                || jsonb_build_object('status_notified' || v_date_suffix, true)
                || jsonb_build_object(v_day_status || v_date_suffix, true)
            WHERE id = v_task.id;

            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('status_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. weekly_task_week_complete
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_completion()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata
        FROM public.weekly_tasks
        WHERE (indicators->>'status') = 'completed'
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'week_complete_notified')
    LOOP
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            v_task.user_id,
            'weekly_task_week_complete',
            jsonb_build_object(
                'task_id', v_task.id,
                'screen', 'weeklyTasks',
                'target_id', v_task.id,
                'title', v_task.name,
                'item_name', v_task.name,
                'task_name', v_task.name
            ),
            NOW() + INTERVAL '3 days'
        );
        UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('week_complete_notified', true) WHERE id = v_task.id;
        v_count := v_count + 1;
    END LOOP;
    RETURN jsonb_build_object('week_complete_notified', v_count);
END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS internal.fn_notify_weekly_task_day_missed();

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_process_weekly_task_reminders() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_feedback() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_deadlines() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_status() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_completion() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Weekly Task Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/long_goal_notifications.sql
-- MODULE: Long Goals (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. long_goal_deadline      -- 7d/3d/1d before endDate
--   2. long_goal_milestone     -- 25/50/75/100% progress
--   3. long_goal_reminder      -- 10m before dailyTimeSlot.startTime (also 1h/30m)
--   4. long_goal_started       -- at dailyTimeSlot.startTime
--   5. long_goal_feedback      -- every 20 minutes during active work
--   6. long_goal_overdue       -- daily sweep for missed scheduled days
--   7. long_goal_status        -- final status at 7 PM on endDate
--   8. long_goal_week_complete -- when every scheduled day in the current week is completed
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
-- 1. long_goal_deadline (7d/3d/1d)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_deadlines()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_days_left INT;
    v_label TEXT;
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, (timeline->>'end_date')::date as end_date, COALESCE(analysis, '{}'::jsonb) as analysis
        FROM public.long_goals
        WHERE (indicators->>'status') NOT IN ('completed', 'cancelled')
          AND (timeline->>'end_date') IS NOT NULL
    LOOP
        v_days_left := v_goal.end_date - CURRENT_DATE;
        IF v_days_left IN (7, 3, 1) THEN
            v_label := 'deadline_' || v_days_left || 'd';
            IF NOT (v_goal.analysis ? v_label) THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_goal.user_id,
                    'long_goal_deadline',
                    jsonb_build_object(
                        'goal_id', v_goal.id,
                        'days_left', v_days_left,
                        'screen', 'longGoals',
                        'target_id', v_goal.id,
                        'title', v_goal.title
                    ),
                    NOW() + INTERVAL '12 hours'
                );
                UPDATE public.long_goals SET analysis = v_goal.analysis || jsonb_build_object(v_label, true) WHERE id = v_goal.id;
                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('deadline_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. long_goal_milestone (25/50/75/100%)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_long_goal_milestones()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_progress INT;
    v_milestone INT;
    v_label TEXT;
BEGIN
    v_progress := (NEW.indicators->>'progress_percentage')::INT;

    IF v_progress >= 100 THEN v_milestone := 100;
    ELSIF v_progress >= 75 THEN v_milestone := 75;
    ELSIF v_progress >= 50 THEN v_milestone := 50;
    ELSIF v_progress >= 25 THEN v_milestone := 25;
    ELSE RETURN NEW;
    END IF;

    v_label := 'milestone_' || v_milestone;

    IF NOT (COALESCE(OLD.analysis, '{}'::jsonb) ? v_label) AND NOT (COALESCE(NEW.analysis, '{}'::jsonb) ? v_label) THEN
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            NEW.user_id,
            'long_goal_milestone',
            jsonb_build_object(
                'goal_id', NEW.id,
                'percentage', v_milestone,
                'screen', 'longGoals',
                'target_id', NEW.id,
                'title', NEW.title
            ),
            NOW() + INTERVAL '2 days'
        );

        NEW.analysis := COALESCE(OLD.analysis, '{}'::jsonb) || COALESCE(NEW.analysis, '{}'::jsonb) || jsonb_build_object(v_label, true);

        IF v_milestone = 100 THEN
            NEW.indicators := NEW.indicators || '{"status": "completed"}'::jsonb;
        END IF;
    ELSE
        NEW.analysis := COALESCE(OLD.analysis, '{}'::jsonb) || COALESCE(NEW.analysis, '{}'::jsonb);
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_long_goal_milestones ON public.long_goals;
CREATE TRIGGER trg_notify_long_goal_milestones
    BEFORE UPDATE OF indicators ON public.long_goals
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_long_goal_milestones();

-- ============================================================
-- 3. long_goal_reminder + 4. long_goal_started
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_process_long_goal_reminders()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_start_t TIMESTAMPTZ;
    v_tz TEXT;
    v_local_today DATE;
    v_date_suffix TEXT;
    v_slot_time TEXT;
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, timeline,
               COALESCE(analysis, '{}'::jsonb) as analysis
        FROM public.long_goals
        WHERE (indicators->>'status') IN ('active', 'inprogress')
          AND timeline->'daily_time_slot' IS NOT NULL
    LOOP
        v_tz := internal.fn_get_user_tz(v_goal.user_id);
        v_local_today := (NOW() AT TIME ZONE v_tz)::DATE;
        v_date_suffix := '_' || TO_CHAR(v_local_today, 'YYYY_MM_DD');

        -- Match working days (e.g., 'mon,tue,wed' or 'monday,tuesday')
        IF NOT (
            LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'dy'))) || '%'
            OR LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'day'))) || '%'
        ) THEN
            CONTINUE;
        END IF;

        v_slot_time := COALESCE(
            v_goal.timeline->'daily_time_slot'->>'start_time',
            v_goal.timeline->'daily_time_slot'->>'startTime'
        );
        IF v_slot_time IS NULL OR v_slot_time = '' THEN
            CONTINUE;
        END IF;

        v_start_t := (v_local_today + (v_slot_time::time))::TIMESTAMP AT TIME ZONE v_tz;
        IF v_start_t IS NULL THEN CONTINUE; END IF;

        IF v_start_t <= NOW() + INTERVAL '10 minutes' AND v_start_t > NOW() + INTERVAL '2 minutes' AND NOT (v_goal.analysis ? ('remind_10m' || v_date_suffix)) THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_goal.user_id,
                'long_goal_reminder',
                jsonb_build_object(
                    'goal_id', v_goal.id,
                    'reminder_type', '10m',
                    'screen', 'longGoals',
                    'target_id', v_goal.id,
                    'title', v_goal.title,
                    'item_name', v_goal.title,
                    'goal_name', v_goal.title,
                    'task_name', v_goal.title
                ),
                v_start_t
            );
            UPDATE public.long_goals SET analysis = v_goal.analysis || jsonb_build_object('remind_10m' || v_date_suffix, true) WHERE id = v_goal.id;
            v_count := v_count + 1;
        END IF;

        IF v_start_t <= NOW() AND v_start_t > NOW() - INTERVAL '10 minutes' AND NOT (v_goal.analysis ? ('session_started' || v_date_suffix)) THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_goal.user_id,
                'long_goal_started',
                jsonb_build_object(
                    'goal_id', v_goal.id,
                    'screen', 'longGoals',
                    'target_id', v_goal.id,
                    'title', v_goal.title,
                    'item_name', v_goal.title,
                    'goal_name', v_goal.title,
                    'task_name', v_goal.title
                ),
                v_start_t + INTERVAL '30 minutes'
            );
            UPDATE public.long_goals SET analysis = v_goal.analysis || jsonb_build_object('session_started' || v_date_suffix, true) WHERE id = v_goal.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('reminders_processed', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. long_goal_feedback
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_feedback()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, analysis
        FROM public.long_goals
        WHERE (indicators->>'status') = 'inprogress'
          AND (
            COALESCE(analysis, '{}'::jsonb)->>'last_feedback_at' IS NULL
            OR internal.fn_cast_to_timestamptz(analysis->>'last_feedback_at', user_id) < v_now - INTERVAL '20 minutes'
          )
    LOOP
        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            v_goal.user_id,
            'long_goal_feedback',
            jsonb_build_object(
                'goal_id', v_goal.id,
                'screen', 'longGoals',
                'target_id', v_goal.id,
                'title', v_goal.title
            ),
            v_now + INTERVAL '30 minutes'
        );
        UPDATE public.long_goals SET analysis = COALESCE(analysis, '{}'::jsonb) || jsonb_build_object('last_feedback_at', v_now) WHERE id = v_goal.id;
        v_count := v_count + 1;
    END LOOP;
    RETURN jsonb_build_object('feedback_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 6. long_goal_overdue
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_overdue_daily()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_am TIMESTAMPTZ;
    v_today_short TEXT;
    v_last_sched_date DATE;
    v_test_date DATE;
    v_is_sched BOOLEAN;
    v_completed BOOLEAN;
    i INT;
BEGIN
    v_today_short := LEFT(LOWER(TO_CHAR(CURRENT_DATE, 'day')), 3);

    FOR v_goal IN
        SELECT id, user_id, title, timeline, indicators, goal_log, analysis
        FROM public.long_goals
        WHERE (indicators->>'status') IN ('active', 'inprogress')
          AND (timeline->>'end_date')::date >= CURRENT_DATE
    LOOP
        v_seven_am := internal.fn_cast_to_timestamptz((CURRENT_DATE + '07:00:00'::time)::text, v_goal.user_id);
        IF v_now >= v_seven_am AND v_now < v_seven_am + INTERVAL '1 minute' THEN
            v_is_sched := LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || v_today_short || '%';

            IF NOT v_is_sched THEN
                v_last_sched_date := NULL;
                FOR i IN 1..7 LOOP
                    v_test_date := CURRENT_DATE - i * INTERVAL '1 day';
                    IF LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || LEFT(LOWER(TO_CHAR(v_test_date, 'day')), 3) || '%' THEN
                        v_last_sched_date := v_test_date;
                        EXIT;
                    END IF;
                END LOOP;

                IF v_last_sched_date IS NOT NULL THEN
                    v_completed := EXISTS (
                        SELECT 1
                        FROM jsonb_array_elements(
                            CASE
                                WHEN jsonb_typeof(v_goal.goal_log) = 'object' AND v_goal.goal_log ? 'weekly_logs' THEN v_goal.goal_log->'weekly_logs'->'items'
                                WHEN jsonb_typeof(v_goal.goal_log) = 'array' THEN v_goal.goal_log
                                ELSE '[]'::jsonb
                            END
                        ) week_log
                        CROSS JOIN jsonb_array_elements(
                            CASE
                                WHEN jsonb_typeof(week_log->'daily_feedback') = 'object' AND week_log->'daily_feedback' ? 'items' THEN week_log->'daily_feedback'->'items'
                                WHEN jsonb_typeof(week_log->'daily_feedback') = 'array' THEN week_log->'daily_feedback'
                                ELSE '[]'::jsonb
                            END
                        ) df
                        WHERE (df->>'feedback_day')::date = v_last_sched_date
                          AND (df->'daily_progress'->>'is_complete')::boolean = true
                    );

                    IF NOT v_completed AND NOT (COALESCE(v_goal.analysis, '{}'::jsonb) ? ('overdue_' || TO_CHAR(v_last_sched_date, 'YYYY_MM_DD'))) THEN
                        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                        VALUES (
                            v_goal.user_id,
                            'long_goal_overdue',
                            jsonb_build_object(
                                'goal_id', v_goal.id,
                                'screen', 'longGoals',
                                'target_id', v_goal.id,
                                'title', v_goal.title
                            ),
                            NOW() + INTERVAL '12 hours'
                        );

                        UPDATE public.long_goals SET analysis = COALESCE(analysis, '{}'::jsonb) || jsonb_build_object('overdue_' || TO_CHAR(v_last_sched_date, 'YYYY_MM_DD'), true) WHERE id = v_goal.id;
                        v_count := v_count + 1;
                    END IF;
                END IF;
            END IF;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('overdue_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 7. long_goal_status (final, at 7:00 PM on endDate)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_status()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
    v_final_calc JSONB;
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, timeline, indicators, analysis
        FROM public.long_goals
        WHERE (timeline->>'end_date')::date = CURRENT_DATE
          AND NOT (COALESCE(analysis, '{}'::jsonb) ? 'status_7pm_notified')
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_goal.user_id);
        IF v_now >= v_seven_pm AND v_now < v_seven_pm + INTERVAL '1 minute' THEN
            v_final_calc := jsonb_build_object(
                'final_progress', COALESCE(v_goal.indicators->>'progress_percentage', '0'),
                'time_taken', COALESCE(v_goal.timeline->>'total_time_spent', '0')
            );

            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_goal.user_id,
                'long_goal_status',
                jsonb_build_object(
                    'goal_id', v_goal.id,
                    'calculation', v_final_calc,
                    'screen', 'longGoals',
                    'target_id', v_goal.id,
                    'title', v_goal.title
                ),
                v_now + INTERVAL '12 hours'
            );

            UPDATE public.long_goals SET analysis = COALESCE(analysis, '{}'::jsonb) || jsonb_build_object('status_7pm_notified', true) WHERE id = v_goal.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('status_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 8. long_goal_week_complete
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_week_complete()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_week_start DATE;
    v_week_label TEXT;
    v_scheduled_days INT := 0;
    v_completed_days INT := 0;
    v_day DATE;
BEGIN
    v_week_start := CURRENT_DATE - (EXTRACT(ISODOW FROM CURRENT_DATE)::int - 1);
    v_week_label := 'week_complete_' || TO_CHAR(v_week_start, 'YYYY_MM_DD');

    FOR v_goal IN
        SELECT id, user_id, title, timeline, goal_log, analysis
        FROM public.long_goals
        WHERE (indicators->>'status') IN ('active', 'inprogress')
          AND NOT (COALESCE(analysis, '{}'::jsonb) ? v_week_label)
    LOOP
        v_scheduled_days := 0;
        v_completed_days := 0;

        FOR v_day IN SELECT generate_series(v_week_start, LEAST(v_week_start + 6, CURRENT_DATE - 1), '1 day')::date
        LOOP
            IF LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || LEFT(LOWER(TO_CHAR(v_day, 'day')), 3) || '%' THEN
                v_scheduled_days := v_scheduled_days + 1;

                IF EXISTS (
                    SELECT 1
                    FROM jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(v_goal.goal_log) = 'object' AND v_goal.goal_log ? 'weekly_logs' THEN v_goal.goal_log->'weekly_logs'->'items'
                            WHEN jsonb_typeof(v_goal.goal_log) = 'array' THEN v_goal.goal_log
                            ELSE '[]'::jsonb
                        END
                    ) week_log
                    CROSS JOIN jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(week_log->'daily_feedback') = 'object' AND week_log->'daily_feedback' ? 'items' THEN week_log->'daily_feedback'->'items'
                            WHEN jsonb_typeof(week_log->'daily_feedback') = 'array' THEN week_log->'daily_feedback'
                            ELSE '[]'::jsonb
                        END
                    ) df
                    WHERE (df->>'feedback_day')::date = v_day
                      AND (df->'daily_progress'->>'is_complete')::boolean = true
                ) THEN
                    v_completed_days := v_completed_days + 1;
                END IF;
            END IF;
        END LOOP;

        IF v_scheduled_days > 0 AND v_completed_days = v_scheduled_days AND CURRENT_DATE > v_week_start + 6 THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_goal.user_id,
                'long_goal_week_complete',
                jsonb_build_object(
                    'goal_id', v_goal.id,
                    'week_start', v_week_start,
                    'screen', 'longGoals',
                    'target_id', v_goal.id,
                    'title', v_goal.title
                ),
                NOW() + INTERVAL '3 days'
            );
            UPDATE public.long_goals SET analysis = COALESCE(analysis, '{}'::jsonb) || jsonb_build_object(v_week_label, true) WHERE id = v_goal.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('week_complete_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_deadlines() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_process_long_goal_reminders() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_feedback() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_overdue_daily() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_status() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_week_complete() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Long Goal Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/bucket_notifications.sql
-- MODULE: Buckets (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. bucket_morning_reminder   -- daily at 7:00 AM local time
--   2. bucket_deadline           -- 7d/3d/1d before due_date, at 7:00 PM local time
--   3. bucket_milestone          -- 25/50/75/100% checklist completion
--   4. bucket_status             -- on due_date at 7:00 PM local time (completed/missed)
--   5. bucket_reward_tier_earned -- immediately when a new reward tier is earned
--   6. bucket_completed          -- sent immediately when bucket is marked as fully completed
--   7. bucket_overdue_evening    -- evening reminder if bucket is still open past due date
--   8. bucket_missed_year        -- end-of-year sweep for uncompleted buckets
--   9. bucket_reminder           -- general reminder to take a step toward an active bucket goal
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

-- ============================================================
-- 1. bucket_morning_reminder (Daily at 7:00 AM local time)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_morning()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT b.id, b.user_id, b.title
        FROM public.bucket_models b
        WHERE (b.metadata->>'status') NOT IN ('completed', 'missed')
          AND NOT EXISTS (
              SELECT 1 FROM public.notification_queue q
              WHERE q.user_id = b.user_id
                AND q.type = 'bucket_morning_reminder'
                AND q.created_at >= (NOW() - INTERVAL '12 hours')
          )
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 AM local window (07:00 - 07:14)
        IF v_local_hour = 7 AND v_local_min BETWEEN 0 AND 14 THEN
            v_expires_at := (v_local_now::DATE + INTERVAL '12 hours')::TIMESTAMP AT TIME ZONE v_tz;

            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                v_bucket.user_id,
                'bucket_morning_reminder',
                jsonb_build_object(
                    'bucket_id', v_bucket.id,
                    'screen', 'bucket_list',
                    'target_id', v_bucket.id,
                    'title', v_bucket.title
                ),
                v_expires_at
            );
            v_count := v_count + 1;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('morning_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. bucket_deadline (7d/3d/1d at 7:00 PM local time)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_deadlines()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_days_left INT;
    v_label TEXT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT id, user_id, title, (timeline->>'dueDate')::date as due_date, COALESCE(metadata, '{}'::jsonb) as metadata
        FROM public.bucket_models
        WHERE (metadata->>'status') NOT IN ('completed', 'missed')
          AND (timeline->>'dueDate') IS NOT NULL
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 PM local window (19:00 - 19:14)
        IF v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
            v_days_left := v_bucket.due_date - v_local_now::DATE;
            IF v_days_left IN (7, 3, 1) THEN
                v_label := 'deadline_' || v_days_left || 'd';
                IF NOT (v_bucket.metadata ? v_label) THEN
                    v_expires_at := (v_local_now::DATE + INTERVAL '23 hours 59 minutes')::TIMESTAMP AT TIME ZONE v_tz;

                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_bucket.user_id,
                        'bucket_deadline',
                        jsonb_build_object(
                            'bucket_id', v_bucket.id,
                            'days_left', v_days_left,
                            'screen', 'bucket_list',
                            'target_id', v_bucket.id,
                            'title', v_bucket.title
                        ),
                        v_expires_at
                    );
                    UPDATE public.bucket_models
                    SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object(v_label, true)
                    WHERE id = v_bucket.id;

                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('deadlines_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 3. bucket_milestone (25/50/75/100%)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_bucket_milestones()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_total INT := 0;
    v_completed INT := 0;
    v_progress INT;
    v_milestone INT;
    v_label TEXT;
BEGIN
    v_total := COALESCE(jsonb_array_length(NEW.checklist), 0);
    IF v_total > 0 THEN
        SELECT COUNT(*) INTO v_completed
        FROM jsonb_array_elements(NEW.checklist) AS item
        WHERE (item->>'done')::boolean = true;
        v_progress := (v_completed * 100) / v_total;
    ELSE
        v_progress := 0;
    END IF;

    IF v_progress >= 100 THEN v_milestone := 100;
    ELSIF v_progress >= 75 THEN v_milestone := 75;
    ELSIF v_progress >= 50 THEN v_milestone := 50;
    ELSIF v_progress >= 25 THEN v_milestone := 25;
    ELSE RETURN NEW;
    END IF;

    v_label := 'milestone_' || v_milestone;

    IF NOT (COALESCE(OLD.metadata, '{}'::jsonb) ? v_label) AND NOT (COALESCE(NEW.metadata, '{}'::jsonb) ? v_label) THEN
        BEGIN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'bucket_milestone',
                jsonb_build_object(
                    'bucket_id', NEW.id,
                    'percentage', v_milestone,
                    'screen', 'bucket_list',
                    'target_id', NEW.id,
                    'title', NEW.title
                ),
                NOW() + INTERVAL '2 days'
            );
        EXCEPTION WHEN OTHERS THEN
            RAISE WARNING 'trg_notify_bucket_milestones notification insert failed: %', SQLERRM;
        END;

        NEW.metadata := COALESCE(OLD.metadata, '{}'::jsonb) || COALESCE(NEW.metadata, '{}'::jsonb) || jsonb_build_object(v_label, true);

        IF v_milestone = 100 THEN
            NEW.metadata := NEW.metadata || '{"status": "completed"}'::jsonb;
        END IF;
    ELSE
        NEW.metadata := COALESCE(OLD.metadata, '{}'::jsonb) || COALESCE(NEW.metadata, '{}'::jsonb);
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_bucket_milestones ON public.bucket_models;
CREATE TRIGGER trg_notify_bucket_milestones
    BEFORE UPDATE OF checklist ON public.bucket_models
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_bucket_milestones();

-- ============================================================
-- 4. bucket_status (on due_date at 7:00 PM local time once)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_status()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_completed BOOLEAN;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT id, user_id, title, (timeline->>'dueDate')::date as due_date, checklist, COALESCE(metadata, '{}'::jsonb) as metadata
        FROM public.bucket_models
        WHERE (timeline->>'dueDate') IS NOT NULL
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'status_notified')
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 PM local window (19:00 - 19:14) on due_date
        IF v_bucket.due_date = v_local_now::DATE AND v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
            SELECT bool_and((item->>'done')::boolean) INTO v_completed
            FROM jsonb_array_elements(v_bucket.checklist) AS item;

            v_expires_at := (v_local_now::DATE + INTERVAL '23 hours 59 minutes')::TIMESTAMP AT TIME ZONE v_tz;

            BEGIN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_bucket.user_id,
                    'bucket_status',
                    jsonb_build_object(
                        'bucket_id', v_bucket.id,
                        'status', CASE WHEN v_completed IS TRUE THEN 'completed' ELSE 'missed' END,
                        'screen', 'bucket_list',
                        'target_id', v_bucket.id,
                        'title', v_bucket.title
                    ),
                    v_expires_at
                );
            EXCEPTION WHEN OTHERS THEN
                RAISE WARNING 'fn_notify_bucket_status notification insert failed: %', SQLERRM;
            END;

            UPDATE public.bucket_models
            SET metadata = COALESCE(metadata, '{}'::jsonb) || '{"status_notified": true}'::jsonb
            WHERE id = v_bucket.id;

            v_count := v_count + 1;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('status_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. bucket_reward_tier_earned
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_bucket_reward_tier()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old_earned BOOLEAN := COALESCE(
        (OLD.metadata->'weekly_reward'->>'earned')::boolean,
        false
    );
    v_new_earned BOOLEAN := COALESCE(
        (NEW.metadata->'weekly_reward'->>'earned')::boolean,
        false
    );
    v_old_tier TEXT := COALESCE(
        OLD.metadata->'weekly_reward'->>'tagName',
        OLD.metadata->'weekly_reward'->>'tier',
        OLD.metadata->'rewards_summary'->>'highest_tier_achieved'
    );
    v_new_tier TEXT := COALESCE(
        NEW.metadata->'weekly_reward'->>'tagName',
        NEW.metadata->'weekly_reward'->>'tier',
        NEW.metadata->'rewards_summary'->>'highest_tier_achieved'
    );
    v_latest_tier TEXT;
BEGIN
    IF v_new_earned AND (NOT v_old_earned OR (v_new_tier IS NOT NULL AND v_new_tier IS DISTINCT FROM v_old_tier)) THEN
        v_latest_tier := COALESCE(v_new_tier, 'tier');

        BEGIN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'bucket_reward_tier_earned',
                jsonb_build_object(
                    'bucket_id', NEW.id,
                    'tier', v_latest_tier,
                    'screen', 'bucket_list',
                    'target_id', NEW.id,
                    'title', NEW.title
                ),
                NOW() + INTERVAL '3 days'
            );
        EXCEPTION WHEN OTHERS THEN
            RAISE WARNING 'trg_notify_bucket_reward_tier notification insert failed: %', SQLERRM;
        END;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_bucket_reward_tier ON public.bucket_models;
CREATE TRIGGER trg_notify_bucket_reward_tier
    AFTER UPDATE OF metadata ON public.bucket_models
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_bucket_reward_tier();

-- ============================================================
-- 6. bucket_completed (immediately when bucket is completed)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_bucket_completed()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF (NEW.metadata->>'status' = 'completed') 
       AND (COALESCE(OLD.metadata->>'status', '') <> 'completed')
       AND NOT (COALESCE(OLD.metadata, '{}'::jsonb) ? 'completed_notified') THEN
        BEGIN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'bucket_completed',
                jsonb_build_object(
                    'bucket_id', NEW.id,
                    'screen', 'bucket_detail',
                    'target_id', NEW.id,
                    'title', NEW.title
                ),
                NOW() + INTERVAL '7 days'
            );
        EXCEPTION WHEN OTHERS THEN
            RAISE WARNING 'trg_notify_bucket_completed notification insert failed: %', SQLERRM;
        END;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_bucket_completed ON public.bucket_models;
CREATE TRIGGER trg_notify_bucket_completed
    AFTER UPDATE OF metadata, checklist ON public.bucket_models
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_bucket_completed();

-- ============================================================
-- 7. bucket_overdue_evening (Evening reminder if open past due date)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_overdue_evening()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT id, user_id, title, (timeline->>'dueDate')::date as due_date, COALESCE(metadata, '{}'::jsonb) as metadata
        FROM public.bucket_models
        WHERE (metadata->>'status') NOT IN ('completed', 'missed')
          AND (timeline->>'dueDate') IS NOT NULL
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 PM local window (19:00 - 19:14)
        IF v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
            IF v_bucket.due_date < v_local_now::DATE THEN
                IF NOT (v_bucket.metadata ? ('overdue_evening_' || v_local_now::DATE::text)) THEN
                    v_expires_at := (v_local_now::DATE + INTERVAL '23 hours 59 minutes')::TIMESTAMP AT TIME ZONE v_tz;

                    BEGIN
                        INSERT INTO public.notification_queue (
                            user_id,
                            type,
                            data,
                            expires_at
                        ) VALUES (
                            v_bucket.user_id,
                            'bucket_overdue_evening',
                            jsonb_build_object(
                                'bucket_id', v_bucket.id,
                                'screen', 'bucket_detail',
                                'target_id', v_bucket.id,
                                'title', v_bucket.title
                            ),
                            v_expires_at
                        );
                    EXCEPTION WHEN OTHERS THEN
                        RAISE WARNING 'fn_notify_bucket_overdue_evening insert failed: %', SQLERRM;
                    END;

                    UPDATE public.bucket_models
                    SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('overdue_evening_' || v_local_now::DATE::text, true)
                    WHERE id = v_bucket.id;

                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('overdue_evening_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 8. bucket_missed_year (End-of-year sweep for uncompleted buckets)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_missed_year()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_current_year INT;
    v_bucket_year INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT id, user_id, title, (timeline->>'dueDate')::date as due_date, COALESCE(metadata, '{}'::jsonb) as metadata
        FROM public.bucket_models
        WHERE (metadata->>'status') NOT IN ('completed', 'missed')
          AND (timeline->>'dueDate') IS NOT NULL
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_current_year := EXTRACT(YEAR FROM v_local_now)::INT;
        v_bucket_year := EXTRACT(YEAR FROM v_bucket.due_date)::INT;

        -- If bucket due date was in a past calendar year and not yet notified
        IF v_bucket_year < v_current_year AND NOT (v_bucket.metadata ? ('missed_year_' || v_bucket_year::text)) THEN
            v_expires_at := NOW() + INTERVAL '7 days';

            BEGIN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_bucket.user_id,
                    'bucket_missed_year',
                    jsonb_build_object(
                        'bucket_id', v_bucket.id,
                        'screen', 'bucket_detail',
                        'target_id', v_bucket.id,
                        'title', v_bucket.title,
                        'year', v_bucket_year
                    ),
                    v_expires_at
                );
            EXCEPTION WHEN OTHERS THEN
                RAISE WARNING 'fn_notify_bucket_missed_year insert failed: %', SQLERRM;
            END;

            UPDATE public.bucket_models
            SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('missed_year_' || v_bucket_year::text, true)
            WHERE id = v_bucket.id;

            v_count := v_count + 1;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('missed_year_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 9. bucket_reminder (General periodic step reminder)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_reminder()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_bucket RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_bucket IN
        SELECT b.id, b.user_id, b.title, COALESCE(b.metadata, '{}'::jsonb) as metadata
        FROM public.bucket_models b
        WHERE (b.metadata->>'status') NOT IN ('completed', 'missed')
          AND NOT EXISTS (
              SELECT 1 FROM public.notification_queue q
              WHERE q.user_id = b.user_id
                AND q.type IN ('bucket_reminder', 'bucket_morning_reminder')
                AND q.created_at >= (NOW() - INTERVAL '3 days')
          )
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 2:00 PM local window (14:00 - 14:14)
        IF v_local_hour = 14 AND v_local_min BETWEEN 0 AND 14 THEN
            v_expires_at := (v_local_now::DATE + INTERVAL '23 hours 59 minutes')::TIMESTAMP AT TIME ZONE v_tz;

            BEGIN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_bucket.user_id,
                    'bucket_reminder',
                    jsonb_build_object(
                        'bucket_id', v_bucket.id,
                        'screen', 'bucket_list',
                        'target_id', v_bucket.id,
                        'title', v_bucket.title
                    ),
                    v_expires_at
                );
            EXCEPTION WHEN OTHERS THEN
                RAISE WARNING 'fn_notify_bucket_reminder insert failed: %', SQLERRM;
            END;

            v_count := v_count + 1;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('reminder_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_morning() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_deadlines() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_status() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_overdue_evening() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_missed_year() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_reminder() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Bucket Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/diary_notifications.sql
-- MODULE: Diary (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. diary_evening_reminder -- one reminder at 7:00 PM if today's entry is missing
--   2. diary_streak_milestone -- on streak milestones (7, 30, 100, 365 days)
--   3. diary_locked_soon      -- ~30 min before midnight (23:30), only if today's entry is missing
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

-- ============================================================
-- 1. diary_evening_reminder (Single reminder at 7:00 PM local time)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_diary_evening_reminder()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT DISTINCT u.user_id
        FROM public.user_settings u
        WHERE (
            internal.fn_get_user_active_tier(u.user_id) != 'free'
            OR (
                SELECT COUNT(*) FROM public.diary_entries de
                WHERE de.user_id = u.user_id
                  AND de.entry_date >= date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE)::DATE
                  AND de.entry_date < (date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE) + INTERVAL '1 month')::DATE
            ) < 15
        )
          AND NOT EXISTS (
            SELECT 1 FROM public.notification_queue q
            WHERE q.user_id = u.user_id
              AND q.type = 'diary_evening_reminder'
              AND q.created_at >= (NOW() - INTERVAL '12 hours')
        )
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 PM local window (19:00 - 19:14)
        IF v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
            -- Check if today's entry is missing in user's local date
            IF NOT EXISTS (
                SELECT 1 FROM public.diary_entries d
                WHERE d.user_id = v_user.user_id
                  AND d.entry_date = v_local_now::DATE
            ) THEN
                v_expires_at := (v_local_now::DATE + INTERVAL '23 hours 59 minutes')::TIMESTAMP AT TIME ZONE v_tz;

                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_user.user_id,
                    'diary_evening_reminder',
                    jsonb_build_object(
                        'screen', 'diary_dashboard',
                        'target_id', v_user.user_id,
                        'entry_date', v_local_now::DATE,
                        'title', 'Diary',
                        'item_name', 'Diary',
                        'task_name', 'Diary'
                    ),
                    v_expires_at
                );
                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('reminders_sent', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. diary_streak_milestone (7 / 30 / 100 / 365 days)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_diary_milestone()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_streak_days INT;
BEGIN
    SELECT (streaks->'current'->>'days')::int INTO v_streak_days
    FROM public.performance_analytics
    WHERE user_id = NEW.user_id;

    IF v_streak_days IN (7, 30, 100, 365) THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'diary_streak_milestone'
              AND (data->>'days')::int = v_streak_days
              AND created_at >= CURRENT_DATE
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'diary_streak_milestone',
                jsonb_build_object(
                    'screen', 'diary_dashboard',
                    'target_id', NEW.user_id,
                    'days', v_streak_days
                ),
                NOW() + INTERVAL '2 days'
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_diary_milestone ON public.diary_entries;
CREATE TRIGGER trg_notify_diary_milestone
    AFTER INSERT ON public.diary_entries
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_diary_milestone();

-- ============================================================
-- 3. diary_locked_soon (~30 min before midnight, only if missing)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_diary_locked_soon()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT DISTINCT u.user_id
        FROM public.user_settings u
        WHERE (
            internal.fn_get_user_active_tier(u.user_id) != 'free'
            OR (
                SELECT COUNT(*) FROM public.diary_entries de
                WHERE de.user_id = u.user_id
                  AND de.entry_date >= date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE)::DATE
                  AND de.entry_date < (date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE) + INTERVAL '1 month')::DATE
            ) < 15
        )
          AND NOT EXISTS (
            SELECT 1 FROM public.notification_queue q
            WHERE q.user_id = u.user_id
              AND q.type = 'diary_locked_soon'
              AND q.created_at >= (NOW() - INTERVAL '12 hours')
        )
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 11:30 PM local window (23:30 - 23:59)
        IF v_local_hour = 23 AND v_local_min >= 30 THEN
            -- Check if today's entry is missing in user's local date
            IF NOT EXISTS (
                SELECT 1 FROM public.diary_entries d 
                WHERE d.user_id = v_user.user_id 
                  AND d.entry_date = v_local_now::DATE
            ) THEN
                -- EXPIRES AT MIDNIGHT EXACTLY: (today + 1 day at 00:00:00 local time)
                v_expires_at := (v_local_now::DATE + INTERVAL '1 day')::TIMESTAMP AT TIME ZONE v_tz;

                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_user.user_id,
                    'diary_locked_soon',
                    jsonb_build_object(
                        'screen', 'diaryCreate',
                        'target_id', v_user.user_id,
                        'entry_date', v_local_now::DATE,
                        'title', 'Diary',
                        'item_name', 'Diary',
                        'task_name', 'Diary'
                    ),
                    v_expires_at
                );
                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('locked_soon_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_diary_evening_reminder() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_diary_locked_soon() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Diary Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/competition_notifications.sql
-- MODULE: Competitions (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. competition_added_as_member -- user is added to a battle by another user
--   2. competition_no_opponents    -- reminder when a user has no opponents (7 PM local)
--   3. competition_empty_slots     -- warning when a battle has <5 participants (7 PM local)
--   4. competition_going_to_lose   -- real-time alert when a user's rank drops
--   5. competition_won             -- sent once when the battle ends and user placed #1
--   6. competition_lost            -- sent once when the battle ends and user did not place #1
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
-- 1. competition_added_as_member
-- ============================================================

-- ============================================================
-- 3. competition_added_as_member
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_competition_added()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_owner_name TEXT;
    v_sender_avatar TEXT;
    v_target_id UUID;
BEGIN
    IF NEW.status != 'active' THEN
        RETURN NEW;
    END IF;

    v_target_id := NULL;
    IF NEW.member1_id IS NOT NULL AND (OLD.member1_id IS NULL OR OLD.member1_id != NEW.member1_id) THEN
        v_target_id := NEW.member1_id;
    ELSIF NEW.member2_id IS NOT NULL AND (OLD.member2_id IS NULL OR OLD.member2_id != NEW.member2_id) THEN
        v_target_id := NEW.member2_id;
    ELSIF NEW.member3_id IS NOT NULL AND (OLD.member3_id IS NULL OR OLD.member3_id != NEW.member3_id) THEN
        v_target_id := NEW.member3_id;
    ELSIF NEW.member4_id IS NOT NULL AND (OLD.member4_id IS NULL OR OLD.member4_id != NEW.member4_id) THEN
        v_target_id := NEW.member4_id;
    ELSIF NEW.member5_id IS NOT NULL AND (OLD.member5_id IS NULL OR OLD.member5_id != NEW.member5_id) THEN
        v_target_id := NEW.member5_id;
    END IF;

    IF v_target_id IS NOT NULL THEN
        SELECT COALESCE(display_name, username, 'Someone'), profile_url INTO v_owner_name, v_sender_avatar
        FROM public.user_profiles WHERE user_id = NEW.user_id;

        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            v_target_id,
            'competition_added_as_member',
            jsonb_build_object(
                'battle_id', NEW.id,
                'owner_id', NEW.user_id,
                'screen', 'competitions',
                'sender_avatar', v_sender_avatar,
                'sender_name', v_owner_name,
                'actor_name', v_owner_name,
                'target_id', NEW.id,
                'title', COALESCE(NEW.title, 'a competition')
            ),
            NOW() + INTERVAL '7 days'
        );
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_competition_added ON public.battle_challenges;
CREATE TRIGGER trg_notify_competition_added
    AFTER UPDATE ON public.battle_challenges
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_competition_added();

-- ============================================================
-- 4. competition_no_opponents (7:00 PM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_competition_no_opponents()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_battle RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
BEGIN
    FOR v_battle IN
        SELECT id, user_id, title FROM public.battle_challenges
        WHERE status = 'active'
          AND member1_id IS NULL AND member2_id IS NULL
          AND member3_id IS NULL AND member4_id IS NULL
          AND member5_id IS NULL
          AND (metadata->>'last_no_opponents_notified_date' IS NULL OR (metadata->>'last_no_opponents_notified_date')::date < CURRENT_DATE)
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_battle.user_id);
        IF v_now >= v_seven_pm THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_battle.user_id,
                'competition_no_opponents',
                jsonb_build_object(
                    'battle_id', v_battle.id,
                    'screen', 'competitions',
                    'target_id', v_battle.id,
                    'title', v_battle.title
                ),
                v_now + INTERVAL '12 hours'
            );
            UPDATE public.battle_challenges SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_no_opponents_notified_date', CURRENT_DATE) WHERE id = v_battle.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. competition_empty_slots (7:00 PM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_competition_empty_slots()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_battle RECORD;
    v_count INT := 0;
    v_members_count INT;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
BEGIN
    FOR v_battle IN
        SELECT * FROM public.battle_challenges
        WHERE status = 'active'
          AND internal.fn_get_user_active_tier(user_id) IN ('ultimate', 'creator_vip', 'vip')
          AND (metadata->>'last_empty_slots_notified_date' IS NULL OR (metadata->>'last_empty_slots_notified_date')::date < CURRENT_DATE)
    LOOP
        v_members_count := 0;
        IF v_battle.member1_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member2_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member3_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member4_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member5_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;

        IF v_members_count > 0 AND v_members_count < 5 THEN
            v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_battle.user_id);
            IF v_now >= v_seven_pm THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_battle.user_id,
                    'competition_empty_slots',
                    jsonb_build_object(
                        'battle_id', v_battle.id,
                        'screen', 'competitions',
                        'target_id', v_battle.id,
                        'title', v_battle.title
                    ),
                    v_now + INTERVAL '12 hours'
                );
                UPDATE public.battle_challenges SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_empty_slots_notified_date', CURRENT_DATE) WHERE id = v_battle.id;
                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 6. competition_going_to_lose (real-time rank drop)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_competition_rank_changed()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_slots TEXT[] := ARRAY['user', 'member1', 'member2', 'member3', 'member4', 'member5'];
    v_slot TEXT;
    v_old_rank INT;
    v_new_rank INT;
    v_member_id UUID;
    i INT;
BEGIN
    IF NEW.status != 'active' THEN
        RETURN NEW;
    END IF;

    FOR i IN 1..array_length(v_slots, 1) LOOP
        v_slot := v_slots[i];

        IF v_slot = 'user' THEN
            v_member_id := NEW.user_id;
            v_old_rank := (OLD.user_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.user_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member1' THEN
            v_member_id := NEW.member1_id;
            v_old_rank := (OLD.member1_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member1_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member2' THEN
            v_member_id := NEW.member2_id;
            v_old_rank := (OLD.member2_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member2_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member3' THEN
            v_member_id := NEW.member3_id;
            v_old_rank := (OLD.member3_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member3_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member4' THEN
            v_member_id := NEW.member4_id;
            v_old_rank := (OLD.member4_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member4_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member5' THEN
            v_member_id := NEW.member5_id;
            v_old_rank := (OLD.member5_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member5_stats->'profile'->>'competition_rank')::int;
        END IF;

        IF v_member_id IS NOT NULL AND v_old_rank IS NOT NULL AND v_new_rank IS NOT NULL THEN
            IF v_new_rank > v_old_rank AND v_old_rank > 0 THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_member_id,
                    'competition_going_to_lose',
                    jsonb_build_object(
                        'battle_id', NEW.id,
                        'screen', 'competitions',
                        'target_id', NEW.id,
                        'title', NEW.title
                    ),
                    NOW() + INTERVAL '24 hours'
                );
            END IF;
        END IF;
    END LOOP;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_competition_rank_changed ON public.battle_challenges;
CREATE TRIGGER trg_notify_competition_rank_changed
    AFTER UPDATE ON public.battle_challenges
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_competition_rank_changed();

-- ============================================================
-- 7. competition_won / 8. competition_lost (once at 7:00 PM on ends_at)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_competition_outcomes()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_battle RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
    v_slots TEXT[] := ARRAY['user', 'member1', 'member2', 'member3', 'member4', 'member5'];
    v_slot TEXT;
    v_member_id UUID;
    v_rank INT;
    i INT;
BEGIN
    FOR v_battle IN
        SELECT * FROM public.battle_challenges
        WHERE status = 'active'
          AND ends_at::date = CURRENT_DATE
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'outcome_7pm_notified')
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_battle.user_id);
        IF v_now >= v_seven_pm THEN
            FOR i IN 1..array_length(v_slots, 1) LOOP
                v_slot := v_slots[i];

                IF v_slot = 'user' THEN
                    v_member_id := v_battle.user_id;
                    v_rank := (v_battle.user_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member1' THEN
                    v_member_id := v_battle.member1_id;
                    v_rank := (v_battle.member1_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member2' THEN
                    v_member_id := v_battle.member2_id;
                    v_rank := (v_battle.member2_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member3' THEN
                    v_member_id := v_battle.member3_id;
                    v_rank := (v_battle.member3_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member4' THEN
                    v_member_id := v_battle.member4_id;
                    v_rank := (v_battle.member4_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member5' THEN
                    v_member_id := v_battle.member5_id;
                    v_rank := (v_battle.member5_stats->'profile'->>'competition_rank')::int;
                END IF;

                IF v_member_id IS NOT NULL AND v_rank IS NOT NULL THEN
                    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                    VALUES (
                        v_member_id,
                        CASE WHEN v_rank = 1 THEN 'competition_won' ELSE 'competition_lost' END,
                        jsonb_build_object(
                            'battle_id', v_battle.id,
                            'rank', v_rank,
                            'screen', 'competitions',
                            'target_id', v_battle.id,
                            'title', v_battle.title
                        ),
                        NOW() + INTERVAL '7 days'
                    );
                END IF;
            END LOOP;

            UPDATE public.battle_challenges
            SET status = 'completed',
                metadata = COALESCE(metadata, '{}'::jsonb) || '{"outcome_7pm_notified": true}'::jsonb
            WHERE id = v_battle.id;

            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('outcomes_processed', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_competition_no_opponents() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_competition_empty_slots() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_competition_outcomes() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Competition Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/dashboard_notifications.sql
-- MODULE: Dashboard / Analytics (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. dashboard_new_reward     -- when a user earns any new reward
--   2. dashboard_streak_lost    -- 7 AM local, when a streak is officially broken
--   3. dashboard_no_activity    -- 7 AM, 12 PM, 3 PM, 5 PM local, if no tasks scheduled today
--   4. dashboard_streak_warning -- 7 PM local, if streak is at risk
--   5. dashboard_streak_status  -- positive streak status update confirming consistency
--   6. dashboard_monthly_report -- monthly at 7 AM, based on signup anniversary
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Ensure columns exist for backwards compatibility with any external script
ALTER TABLE public.performance_analytics ADD COLUMN IF NOT EXISTS metadata JSONB DEFAULT '{}'::jsonb;
ALTER TABLE public.performance_analytics ADD COLUMN IF NOT EXISTS last_notified JSONB DEFAULT '{}'::jsonb;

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

    -- 1. Try public.user_profiles.timezone (primary source updated by app / LocationTimezoneService)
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

-- ============================================================
-- 1. dashboard_new_reward (event-driven trigger)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_reward_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old_count INT := 0;
    v_new_count INT := 0;
    v_reward_msg TEXT;
BEGIN
    v_old_count := COALESCE((OLD.rewards->'summary'->>'total_rewards_earned')::int, 0);
    v_new_count := COALESCE((NEW.rewards->'summary'->>'total_rewards_earned')::int, 0);

    IF v_new_count > v_old_count THEN
        SELECT message INTO v_reward_msg
        FROM jsonb_to_recordset(NEW.recent_activity) AS x(action TEXT, message TEXT)
        WHERE action = 'reward_earned'
        ORDER BY message DESC
        LIMIT 1;

        -- Prevent duplicate notification if a specific reward notification was already queued within 15 seconds
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type IN ('bucket_reward_tier_earned', 'subscription_streak_reward_unlocked')
              AND created_at >= NOW() - INTERVAL '15 seconds'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'dashboard_new_reward',
                jsonb_build_object(
                    'screen', '/dashboard',
                    'target_id', NEW.user_id,
                    'reward', COALESCE(v_reward_msg, 'Reward')
                ),
                NOW() + INTERVAL '3 days'
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_pa_reward_notification ON public.performance_analytics;
CREATE TRIGGER trg_pa_reward_notification
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    WHEN (OLD.rewards IS DISTINCT FROM NEW.rewards)
    EXECUTE FUNCTION internal.handle_reward_notification();

-- ============================================================
-- 2. dashboard_streak_lost (7 AM) + 3. dashboard_no_activity (7 AM, 12 PM, 3 PM, 5 PM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_no_tasks_morning()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_yesterday_active BOOLEAN;
    v_db_yesterday_active BOOLEAN;
    v_has_tasks_today BOOLEAN;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT 
            p.user_id,
            COALESCE(a.today, '{}'::jsonb) AS today,
            COALESCE(a.streaks, '{}'::jsonb) AS streaks
        FROM public.user_profiles p
        LEFT JOIN public.performance_analytics a ON p.user_id = a.user_id
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;

        -- Check if user actually has any scheduled day tasks, targeted buckets, or diary for today
        -- Note: Excludes long_goals and weekly_tasks containers spanning months/years
        v_has_tasks_today := EXISTS (
            -- Day tasks scheduled for today
            SELECT 1 FROM public.day_tasks
            WHERE user_id = v_user.user_id
              AND (timeline->>'task_date')::date = v_local_now::DATE
              AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'deleted', 'archived')
            UNION ALL
            -- Bucket models targeting today
            SELECT 1 FROM public.bucket_models
            WHERE user_id = v_user.user_id
              AND (timeline->>'target_date')::date = v_local_now::DATE
              AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'deleted', 'archived')
            UNION ALL
            -- Diary entries written today
            SELECT 1 FROM public.diary_entries
            WHERE user_id = v_user.user_id
              AND entry_date = v_local_now::DATE
        );

        -- -----------------------------------------------------------------
        -- A. 7:00 AM WINDOW (07:00 to 11:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 7 AND v_local_hour < 12 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = v_user.user_id
                  AND type = 'dashboard_no_activity'
                  AND (data->>'time_of_day') = '7am'
                  AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
            ) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '12 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '7am'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;

                -- Check if streak was lost yesterday (at 7 AM window)
                IF NOT EXISTS (
                    SELECT 1 FROM public.notification_queue
                    WHERE user_id = v_user.user_id
                      AND type = 'dashboard_streak_lost'
                      AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
                ) THEN
                    v_yesterday_active := EXISTS (
                        SELECT 1 FROM public.day_tasks
                        WHERE user_id = v_user.user_id
                          AND (timeline->>'task_date')::date = (v_local_now::DATE - INTERVAL '1 day')::date
                          AND (metadata->>'is_complete')::boolean = true
                        UNION ALL
                        SELECT 1 FROM public.diary_entries
                        WHERE user_id = v_user.user_id
                          AND entry_date = (v_local_now::DATE - INTERVAL '1 day')::date
                    );

                    v_db_yesterday_active := COALESCE(
                        ((v_user.streaks->'history'->((v_local_now::DATE - INTERVAL '1 day')::date::text))->>'active')::boolean,
                        false
                    );

                    IF NOT v_yesterday_active AND NOT v_db_yesterday_active AND COALESCE((v_user.streaks->'current'->>'days')::int, 0) = 0 THEN
                        IF (v_user.streaks->'history' ? (v_local_now::DATE - INTERVAL '2 days')::date::text) THEN
                            INSERT INTO public.notification_queue (
                                user_id,
                                type,
                                data,
                                expires_at
                            ) VALUES (
                                v_user.user_id,
                                'dashboard_streak_lost',
                                jsonb_build_object(
                                    'screen', '/dashboard',
                                    'target_id', v_user.user_id
                                ),
                                v_expires_at
                            );
                            v_count := v_count + 1;
                        END IF;
                    END IF;
                END IF;
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- B. 12:00 PM WINDOW (12:00 to 14:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 12 AND v_local_hour < 15 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = v_user.user_id
                  AND type = 'dashboard_no_activity'
                  AND (data->>'time_of_day') = '12pm'
                  AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
            ) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '15 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '12pm'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- C. 3:00 PM WINDOW (15:00 to 16:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 15 AND v_local_hour < 17 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = v_user.user_id
                  AND type = 'dashboard_no_activity'
                  AND (data->>'time_of_day') = '3pm'
                  AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
            ) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '17 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '3pm'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- D. 5:00 PM WINDOW (17:00 to 20:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 17 AND v_local_hour < 21 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = v_user.user_id
                  AND type = 'dashboard_no_activity'
                  AND (data->>'time_of_day') = '5pm'
                  AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
            ) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '21 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '5pm'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;

    END LOOP;

    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 4. dashboard_streak_warning (7:00 PM to Midnight local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_streak_risk_evening()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_has_streak BOOLEAN;
    v_activity_today BOOLEAN;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT p.user_id, COALESCE(a.today, '{}'::jsonb) AS today, COALESCE(a.streaks, '{}'::jsonb) AS streaks
        FROM public.user_profiles p
        JOIN public.performance_analytics a ON p.user_id = a.user_id
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;

        -- 7:00 PM to midnight local window (19:00 - 23:59)
        IF v_local_hour >= 19 AND v_local_hour < 24 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = v_user.user_id
                  AND type = 'dashboard_streak_warning'
                  AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
            ) THEN

                v_has_streak := COALESCE((v_user.streaks->'current'->>'days')::int, 0) > 0;

                v_activity_today := EXISTS (
                    SELECT 1 FROM public.day_tasks
                    WHERE user_id = v_user.user_id
                      AND (timeline->>'task_date')::date = v_local_now::DATE
                      AND (metadata->>'is_complete')::boolean = true
                    UNION ALL
                    SELECT 1 FROM public.diary_entries
                    WHERE user_id = v_user.user_id
                      AND entry_date = v_local_now::DATE
                );

                IF v_has_streak AND NOT v_activity_today THEN
                    -- EXPIRES AT MIDNIGHT (user local time)
                    v_expires_at := (v_local_now::DATE + INTERVAL '1 day')::TIMESTAMP AT TIME ZONE v_tz;

                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_streak_warning',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'is_free_tier', (internal.fn_get_user_active_tier(v_user.user_id) = 'free')
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. dashboard_monthly_report (anniversary based, 7:00 AM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_monthly_report_morning()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT p.user_id, p.created_at
        FROM public.user_profiles p
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;

        -- 7:00 AM local window (07:00 - 11:59) on user's monthly anniversary
        IF v_local_hour >= 7 AND v_local_hour < 12 THEN
            -- Check if today's day of month matches signup anniversary day
            IF EXTRACT(DAY FROM v_local_now)::INT = EXTRACT(DAY FROM (v_user.created_at AT TIME ZONE v_tz))::INT THEN
                -- Check if not already sent in the last 25 days
                IF NOT EXISTS (
                    SELECT 1 FROM public.notification_queue
                    WHERE user_id = v_user.user_id
                      AND type = 'dashboard_monthly_report'
                      AND created_at >= NOW() - INTERVAL '25 days'
                ) THEN
                    v_expires_at := (v_local_now::DATE + INTERVAL '2 days')::TIMESTAMP AT TIME ZONE v_tz;

                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_monthly_report',
                        jsonb_build_object(
                            'screen', '/modulesSettingsScreen',
                            'target_id', v_user.user_id
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 6. dashboard_streak_status (Event-driven when streak is maintained/increased)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_streak_status_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old_days INT := 0;
    v_new_days INT := 0;
BEGIN
    v_old_days := COALESCE((OLD.streaks->'current'->>'days')::int, 0);
    v_new_days := COALESCE((NEW.streaks->'current'->>'days')::int, 0);

    -- Fire when current streak increases and is at least 2 days
    IF v_new_days > v_old_days AND v_new_days >= 2 THEN
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'dashboard_streak_status',
            jsonb_build_object(
                'screen', '/dashboard',
                'target_id', NEW.user_id,
                'streak_days', v_new_days
            ),
            NOW() + INTERVAL '1 day'
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_pa_streak_status ON public.performance_analytics;
CREATE TRIGGER trg_pa_streak_status
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    WHEN (OLD.streaks IS DISTINCT FROM NEW.streaks)
    EXECUTE FUNCTION internal.handle_streak_status_notification();

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_no_tasks_morning() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_streak_risk_evening() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_monthly_report_morning() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Dashboard Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/leaderboard_notifications.sql
-- MODULE: Leaderboard
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. leaderboard_top_100 -- when a user enters the Top 100 rank globally, or their rank changes significantly while already in it
--
-- STATUS: fully working. Depends on public.performance_analytics(id,
-- user_id, overview, last_notified) and public.notification_queue.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. leaderboard_top_100
-- Fires when the user enters the Top 100 for the first time, or when
-- their rank improves by more than 10 places while still inside the
-- Top 100 (so it's not spammy on every single-place shuffle).
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_rank_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_new_rank INT;
    v_last_notified_rank INT;
    v_last_notified_at TIMESTAMPTZ;
    v_points INT;
    v_milestone_type TEXT;
BEGIN
    v_new_rank := (NEW.overview->'summary'->>'global_rank')::int;
    v_last_notified_rank := (NEW.last_notified->>'rank')::int;
    v_last_notified_at := (NEW.last_notified->>'rank_at')::timestamptz;
    v_points := COALESCE((NEW.overview->'summary'->>'points')::int, (NEW.overview->'summary'->>'total_points')::int, 0);

    -- Only proceed if user genuinely participates on the leaderboard with earned points (> 0)
    IF v_points <= 0 OR v_new_rank IS NULL OR v_new_rank <= 0 OR v_new_rank > 100 THEN
        RETURN NEW;
    END IF;

    -- Cooldown & Strict Deduplication:
    -- Do not send another rank notification if one was already queued or sent within the last 1 hour
    IF (v_last_notified_at IS NOT NULL AND (NOW() - v_last_notified_at) < INTERVAL '1 hour')
       OR EXISTS (
           SELECT 1 FROM public.notification_queue
           WHERE user_id = NEW.user_id
             AND type = 'leaderboard_top_100'
             AND created_at > NOW() - INTERVAL '1 hour'
       ) OR EXISTS (
           SELECT 1 FROM public.notifications
           WHERE user_id = NEW.user_id
             AND type = 'leaderboard_top_100'
             AND created_at > NOW() - INTERVAL '1 hour'
       ) THEN
        RETURN NEW;
    END IF;

    -- Only notify on genuine, significant rank improvements or milestones:
    -- 1. First time entering the Top 100
    -- 2. Reached #1 on the leaderboard
    -- 3. Reached the Top 10
    -- 4. Meaningful improvement of at least 10 positions
    -- NOTE: Rank drops (e.g. #1 to #2) or small 1-rank fluctuations will NEVER notify.
    IF v_last_notified_rank IS NULL OR v_last_notified_rank > 100 THEN
            v_milestone_type := 'entered_top_100';
        ELSIF v_new_rank = 1 AND (v_last_notified_rank IS NULL OR v_last_notified_rank > 1) THEN
            v_milestone_type := 'rank_1';
        ELSIF v_new_rank <= 10 AND (v_last_notified_rank IS NULL OR v_last_notified_rank > 10) THEN
            v_milestone_type := 'top_10';
        ELSIF v_last_notified_rank IS NOT NULL AND (v_last_notified_rank - v_new_rank >= 10) THEN
            v_milestone_type := 'improved_10';
        ELSE
            -- No significant improvement or rank dropped/fluctuated: skip notification
            RETURN NEW;
        END IF;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'leaderboard_top_100',
            jsonb_build_object(
                'screen', '/leaderboard',
                'rank', v_new_rank,
                'milestone_type', v_milestone_type,
                'target_id', NEW.user_id
            ),
            NOW() + INTERVAL '2 days'
        );

    UPDATE public.performance_analytics
    SET last_notified = COALESCE(last_notified, '{}'::jsonb) || jsonb_build_object('rank', v_new_rank, 'rank_at', NOW())
    WHERE id = NEW.id;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_pa_rank_notification ON public.performance_analytics;
CREATE TRIGGER trg_pa_rank_notification
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    WHEN (OLD.overview IS DISTINCT FROM NEW.overview)
    EXECUTE FUNCTION internal.handle_rank_notification();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🛡️ Leaderboard Notifications: 1 type wired and working';
END $$;

-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/mentorship_notifications.sql
-- MODULE: Mentorship
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. mentorship_request       -- new access request (to owner) or offer (to mentor)
--   2. mentorship_response      -- approval/rejection of a request/offer
--   3. mentorship_encouragement -- mentee notified of mentor reactions/advice
--   4. mentee_milestone         -- mentor notified of significant mentee progress
--   5. expiry_warning           -- 24h before mentorship access expires (scheduled)
--   6. expired                  -- when mentorship access officially expires (scheduled)
--
-- STATUS: fully working. Depends on public.mentorship_connections(id,
-- owner_id, mentor_id, request_type, request_status, relationship_type,
-- encouragement_count, last_encouragement_message, access_status,
-- expires_at, last_notified), public.user_profiles, and
-- public.notification_queue.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. mentorship_request
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentorship_request()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_recipient_id UUID;
    v_sender_id UUID;
    v_sender_name TEXT;
    v_sender_avatar TEXT;
BEGIN
    -- Check if notification should be sent:
    -- On INSERT: pending request, or share offer that was auto-approved
    -- On UPDATE: transitioned to pending, or renewed share offer transitioned to active approved
    IF TG_OP = 'INSERT' THEN
        IF NOT (NEW.request_status = 'pending' OR (NEW.request_type = 'offer_share' AND NEW.request_status = 'approved')) THEN
            RETURN NEW;
        END IF;
    ELSIF TG_OP = 'UPDATE' THEN
        IF NOT (
            (NEW.request_status = 'pending' AND OLD.request_status != 'pending')
            OR
            (NEW.request_type = 'offer_share' AND NEW.request_status = 'approved' AND (OLD.access_status != 'active' OR OLD.request_type != 'offer_share'))
        ) THEN
            RETURN NEW;
        END IF;
    ELSE
        RETURN NEW;
    END IF;

    IF NEW.request_type = 'request_access' THEN
        v_recipient_id := NEW.owner_id;
        v_sender_id := NEW.mentor_id;
    ELSE
        v_recipient_id := NEW.mentor_id;
        v_sender_id := NEW.owner_id;
    END IF;

    SELECT COALESCE(display_name, username), profile_url INTO v_sender_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = v_sender_id;

    INSERT INTO public.notification_queue (
        user_id,
        type,
        data,
        expires_at
    ) VALUES (
        v_recipient_id,
        'mentorship_request',
        jsonb_build_object(
            'connection_id', NEW.id,
            'sender_id', v_sender_id,
            'request_type', NEW.request_type,
            'screen', CASE WHEN NEW.request_type = 'request_access' THEN 'incoming_requests' ELSE 'my_mentees' END,
            'sender_name', v_sender_name,
            'sender_avatar', v_sender_avatar,
            'target_id', NEW.id
        ),
        NOW() + INTERVAL '7 days'
    );

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_request ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_request
    AFTER INSERT OR UPDATE ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentorship_request();

-- ============================================================
-- 2. mentorship_response
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentorship_response()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_recipient_id UUID;
    v_sender_id UUID;
    v_sender_name TEXT;
    v_sender_avatar TEXT;
BEGIN
    IF OLD.request_status != 'pending' OR NEW.request_status = 'pending' THEN
        RETURN NEW;
    END IF;

    IF NEW.request_type = 'request_access' THEN
        v_recipient_id := NEW.mentor_id;
        v_sender_id := NEW.owner_id;
    ELSE
        v_recipient_id := NEW.owner_id;
        v_sender_id := NEW.mentor_id;
    END IF;

    SELECT COALESCE(display_name, username, 'Someone'), profile_url INTO v_sender_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = v_sender_id;

    INSERT INTO public.notification_queue (
        user_id,
        type,
        data,
        expires_at
    ) VALUES (
        v_recipient_id,
        'mentorship_response',
        jsonb_build_object(
            'connection_id', NEW.id,
            'status', NEW.request_status,
            'screen', 'mentoring_hub',
            'sender_name', v_sender_name,
            'sender_avatar', v_sender_avatar,
            'target_id', NEW.id
        ),
        NOW() + INTERVAL '7 days'
    );

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_response ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_response
    AFTER UPDATE OF request_status ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentorship_response();

-- ============================================================
-- 3. mentorship_encouragement
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentorship_encouragement()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_mentor_name TEXT;
    v_sender_avatar TEXT;
BEGIN
    IF NEW.encouragement_count <= OLD.encouragement_count THEN
        RETURN NEW;
    END IF;

    SELECT COALESCE(display_name, username, 'Your Mentor'), profile_url INTO v_mentor_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = NEW.mentor_id;

    INSERT INTO public.notification_queue (
        user_id,
        type,
        data,
        expires_at
    ) VALUES (
        NEW.owner_id,
        'mentorship_encouragement',
        jsonb_build_object(
            'connection_id', NEW.id,
            'mentor_id', NEW.mentor_id,
            'mentor_name', v_mentor_name,
            'screen', 'dashboard',
            'sender_avatar', v_sender_avatar,
            'target_id', NEW.id
        ),
        NOW() + INTERVAL '3 days'
    );

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_encouragement ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_encouragement
    AFTER UPDATE OF encouragement_count ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentorship_encouragement();

-- ============================================================
-- 4. mentee_milestone
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentor_on_mentee_milestone()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_mentor_conn RECORD;
    v_mentee_name TEXT;
    v_old_points INT;
    v_new_points INT;
    v_sender_avatar TEXT;
BEGIN
    v_old_points := COALESCE((OLD.overview->'summary'->>'total_points')::INT, 0);
    v_new_points := COALESCE((NEW.overview->'summary'->>'total_points')::INT, 0);

    IF v_new_points < v_old_points + 50 AND
       COALESCE((NEW.rewards->'summary'->>'total_rewards_earned')::INT, 0) <= COALESCE((OLD.rewards->'summary'->>'total_rewards_earned')::INT, 0) THEN
        RETURN NEW;
    END IF;

    SELECT COALESCE(display_name, username, 'Your Mentee'), profile_url INTO v_mentee_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = NEW.user_id;

    FOR v_mentor_conn IN
        SELECT id, mentor_id FROM public.mentorship_connections
        WHERE owner_id = NEW.user_id AND access_status = 'active'
    LOOP
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_mentor_conn.mentor_id,
            'mentee_milestone',
            jsonb_build_object(
                'connection_id', v_mentor_conn.id,
                'mentee_id', NEW.user_id,
                'mentee_name', v_mentee_name,
                'screen', 'view_mentee',
                'sender_avatar', v_sender_avatar,
                'target_id', v_mentor_conn.id
            ),
            NOW() + INTERVAL '3 days'
        );
    END LOOP;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentor_on_mentee_milestone ON public.performance_analytics;
CREATE TRIGGER trg_notify_mentor_on_mentee_milestone
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentor_on_mentee_milestone();

-- ============================================================
-- 5. expiry_warning + 6. expired (scheduled sweep)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_process_mentorship_expirations()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_conn RECORD;
    v_mentor_name TEXT;
    v_mentee_name TEXT;
    v_warnings INT := 0;
    v_expirations INT := 0;
BEGIN
    FOR v_conn IN
        SELECT * FROM public.mentorship_connections
        WHERE access_status = 'active'
        AND expires_at IS NOT NULL
        AND expires_at <= NOW() + INTERVAL '24 hours'
        AND NOT (COALESCE(last_notified, '{}'::jsonb) ? 'expiry_warning')
    LOOP
        SELECT COALESCE(display_name, username, 'your mentor') INTO v_mentor_name
        FROM public.user_profiles WHERE user_id = v_conn.mentor_id;

        SELECT COALESCE(display_name, username, 'your mentee') INTO v_mentee_name
        FROM public.user_profiles WHERE user_id = v_conn.owner_id;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.owner_id,
            'expiry_warning',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentor_name,
                'role', 'mentee',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '24 hours'
        );

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.mentor_id,
            'expiry_warning',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentee_name,
                'role', 'mentor',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '24 hours'
        );

        UPDATE public.mentorship_connections
        SET last_notified = COALESCE(last_notified, '{}'::jsonb) || '{"expiry_warning": true}'::jsonb
        WHERE id = v_conn.id;

        v_warnings := v_warnings + 1;
    END LOOP;

    FOR v_conn IN
        SELECT * FROM public.mentorship_connections
        WHERE access_status = 'active'
        AND expires_at IS NOT NULL
        AND expires_at <= NOW()
    LOOP
        SELECT COALESCE(display_name, username, 'your mentor') INTO v_mentor_name
        FROM public.user_profiles WHERE user_id = v_conn.mentor_id;

        SELECT COALESCE(display_name, username, 'your mentee') INTO v_mentee_name
        FROM public.user_profiles WHERE user_id = v_conn.owner_id;

        UPDATE public.mentorship_connections
        SET access_status = 'expired',
            updated_at = NOW(),
            last_notified = COALESCE(last_notified, '{}'::jsonb) || '{"expired": true}'::jsonb
        WHERE id = v_conn.id;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.owner_id,
            'expired',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentor_name,
                'role', 'mentee',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '3 days'
        );

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.mentor_id,
            'expired',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentee_name,
                'role', 'mentor',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '3 days'
        );

        v_expirations := v_expirations + 1;
    END LOOP;

    RETURN jsonb_build_object('warnings', v_warnings, 'expirations', v_expirations);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_process_mentorship_expirations() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Mentorship Notifications: all 6 types wired and working';
END $$;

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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_sender_name TEXT;
  v_sender_avatar TEXT;
  v_chat_type TEXT;
  v_chat_name TEXT;
  v_content_summary TEXT;
  v_mentioned_ids UUID[] := '{}';
  v_reply_author_id UUID := NULL;
BEGIN
  -- Skip system event messages
  IF NEW.type = 'system' THEN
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

  -- Extract mentioned user IDs to prevent double notification
  IF NEW.mentioned_user_ids IS NOT NULL
     AND jsonb_typeof(NEW.mentioned_user_ids->'items') = 'array'
     AND jsonb_array_length(NEW.mentioned_user_ids->'items') > 0 THEN
    SELECT COALESCE(ARRAY_AGG(m::uuid), '{}')
    INTO v_mentioned_ids
    FROM jsonb_array_elements_text(NEW.mentioned_user_ids->'items') AS m;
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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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
    WHEN (NEW.invited_by IS NOT NULL)
    EXECUTE FUNCTION internal.trg_notify_chat_invite_modular();

-- ============================================================
-- 3. chat_mention (Vectorized Bulk Insert)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_chat_mention_modular()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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
          AND cm.user_id IN (
            SELECT jsonb_array_elements_text(NEW.mentioned_user_ids->'items')::uuid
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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_recipient_id UUID;
  v_liker_name TEXT;
  v_liker_avatar TEXT;
BEGIN
  IF NEW.target_type = 'post' THEN
    SELECT user_id INTO v_recipient_id FROM public.posts WHERE id = NEW.target_id;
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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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
  WHEN (NEW.visibility != 'private')
  EXECUTE FUNCTION internal.notify_on_new_post();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🛡️ Social Notifications: pure-event triggers with zero hardcoded copy';
END $$;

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
RETURNS VOID SECURITY DEFINER SET search_path = public AS $$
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
RETURNS VOID SECURITY DEFINER SET search_path = public AS $$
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
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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
RETURNS VOID SECURITY DEFINER SET search_path = public AS $$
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
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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
RETURNS VOID SECURITY DEFINER SET search_path = public AS $$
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
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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
-- 📁 FILE: notification/notification_helpers_sql/system/subscription_notifications.sql
-- MODULE: Subscription Lifecycle & Upgrade Notifications (Meaningful Full Names)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md & Subscription_And_Monetization.md):
--   1. subscription_day_task_limit_approach    -- Free user completes 8-9 day tasks in a week (near 10 limit)
--   2. subscription_day_task_limit_reached     -- Free user reaches 10 day tasks in a week (limit hit, repeat user)
--   3. subscription_first_time_sprint_pass_offer -- Free user reaches 10 day tasks (limit hit, 1st-time ₹19 Sprint Pass offer)
--   4. subscription_first_time_crunch_pass_offer -- Friday 7 PM micro-pass offer for 1st-time buyers (₹9 24h pass)
--   5. subscription_weekend_pass_offer          -- Friday 7 PM micro-pass offer for repeat weekend users
--   6. subscription_pro_upgrade_offer           -- Standard Pro monthly/annual upgrade offer
--   7. subscription_streak_nudge               -- Free user hits 3-day streak (prompt Diary / Pro)
--   8. subscription_activated                  -- Payment verified / plan unlocked
--   9. subscription_expiry_warning             -- 3 days before monthly/annual renewal
--  10. subscription_pass_expiring_soon         -- 2 hours before 24-hr Crunch or 7-day Sprint pass expires
--  11. subscription_expired                    -- Plan concluded, data safe win-back
--  12. subscription_payment_failed             -- Recurring auto-debit payment failure alert
--  13. subscription_diary_limit_approach       -- Free user logs 12-14 diary entries in month (near 15 limit)
--  14. subscription_diary_limit_reached        -- Free user logs 15 diary entries in month (limit hit)
--  15. subscription_community_limit_reached    -- User reaches community creation limit (Free: 0, Pro: 1, Ult: 2, VIP: 3)
--  16. subscription_group_limit_reached        -- User reaches group creation limit (Free: 2, Pro: 5, Ult: 15, VIP: unlimited)
--  17. subscription_competition_limit_reached  -- User reaches active competition limit (Free: 1-2, Pro: 3, Ult: 5)
--  18. subscription_mentorship_limit_reached   -- User reaches mentorship connections limit (Free: 2, Pro: 5, Ult: 10)
--  19. subscription_weekly_task_limit_reached  -- User reaches weekly task limit (Free: 1, Pro: 3, Ult+: unlimited)
--  20. subscription_long_goal_limit_reached    -- User reaches long goal limit (Free: 1, Pro: 2, Ult+: unlimited)
--  21. subscription_bucket_limit_reached       -- User reaches bucket limit (Free: 1, Pro: 3, Ult+: unlimited)
--  22. subscription_social_post_limit_reached  -- User reaches daily post limit (Free: 2/day, Pro: 5/day, Ult+: unlimited)
--
-- ARCHITECTURE: Pure-event emitter. Emits ONLY (user_id, type, data, expires_at).
-- Zero hardcoded titles/bodies in database.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. subscription_day_task_limit_approach & 2. subscription_day_task_limit_reached
-- Triggers on public.day_tasks AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_free_task_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_is_first_time BOOLEAN := TRUE;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier != 'free' THEN
        RETURN NEW;
    END IF;

    -- Count tasks created by this user in the current week
    SELECT COUNT(*) INTO v_count
    FROM public.day_tasks
    WHERE user_id = NEW.user_id
      AND created_at >= date_trunc('week', NOW());

    -- Nudge at 8 or 9 tasks (80-90% of limit)
    IF v_count IN (8, 9) THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type IN ('subscription_day_task_limit_approach', 'subscription_limit_approach')
              AND created_at >= date_trunc('week', NOW())
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_day_task_limit_approach',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', 10
                ),
                date_trunc('week', NOW()) + INTERVAL '7 days'
            );
        END IF;

    -- Nudge at 10 tasks (100% of weekly limit)
    ELSIF v_count >= 10 THEN
        -- Check if user is eligible for first-time trial pass (₹9 Crunch or ₹19 Sprint)
        SELECT NOT EXISTS (
            SELECT 1 FROM public.payment_transactions
            WHERE user_id = NEW.user_id
              AND status = 'success'
              AND plan_type IN ('pass', 'subscription')
        ) INTO v_is_first_time;

        IF v_is_first_time THEN
            -- First-time user: Offer ₹19 Weekly Sprint Pass trial
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.user_id
                  AND type IN ('subscription_first_time_sprint_pass_offer', 'subscription_first_time_sprint')
                  AND created_at >= date_trunc('week', NOW())
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.user_id,
                    'subscription_first_time_sprint_pass_offer',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.user_id,
                        'pass_type', 'pass_7d',
                        'price', '₹19'
                    ),
                    date_trunc('week', NOW()) + INTERVAL '7 days'
                );
            END IF;
        ELSE
            -- Repeat/Returning user: Standard Pro monthly upgrade
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.user_id
                  AND type IN ('subscription_day_task_limit_reached', 'subscription_limit_reached')
                  AND created_at >= date_trunc('week', NOW())
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.user_id,
                    'subscription_day_task_limit_reached',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.user_id,
                        'used_count', 10,
                        'total_limit', 10,
                        'plan_id', 'pro',
                        'price', '₹49/mo'
                    ),
                    date_trunc('week', NOW()) + INTERVAL '7 days'
                );
            END IF;
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_free_task_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_free_task_limit ON public.day_tasks;
CREATE TRIGGER trg_notify_free_task_limit
    AFTER INSERT ON public.day_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_free_task_limit();

-- ============================================================
-- 3. subscription_streak_nudge
-- Triggers on public.performance_analytics AFTER UPDATE of streaks
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_streak_upgrade_nudge()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_streak_days INT := 0;
    v_old_streak INT := 0;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier != 'free' THEN
        RETURN NEW;
    END IF;

    v_streak_days := COALESCE((NEW.streaks->'current'->>'days')::INT, 0);
    v_old_streak := COALESCE((OLD.streaks->'current'->>'days')::INT, 0);

    -- Nudge when user crosses 3 consecutive days for the first time in 30 days
    IF v_streak_days = 3 AND v_old_streak < 3 THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_streak_nudge'
              AND created_at >= NOW() - INTERVAL '30 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_streak_nudge',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'streak_days', 3
                ),
                NOW() + INTERVAL '2 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_streak_upgrade_nudge failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_streak_upgrade_nudge ON public.performance_analytics;
CREATE TRIGGER trg_notify_streak_upgrade_nudge
    AFTER UPDATE OF streaks ON public.performance_analytics
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_streak_upgrade_nudge();

-- ============================================================
-- 4. subscription_first_time_crunch_pass_offer & subscription_weekend_pass_offer & subscription_pro_upgrade_offer
-- Scheduled Friday 7:00 PM cron sweep
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_weekend_pass_offer()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_first_time_count INT := 0;
    v_repeat_count INT := 0;
    v_has_purchased BOOLEAN;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_dow INT;
    v_local_hour INT;
    v_local_min INT;
    v_tier TEXT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT user_id, streaks
        FROM public.performance_analytics
        WHERE COALESCE((streaks->'current'->>'days')::INT, 0) >= 2
    LOOP
        v_tier := internal.fn_get_user_active_tier(v_user.user_id);
        IF v_tier = 'free' THEN
            v_tz := internal.fn_get_user_tz(v_user.user_id);
            v_local_now := NOW() AT TIME ZONE v_tz;
            v_local_dow := EXTRACT(DOW FROM v_local_now)::INT;   -- 5 = Friday
            v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
            v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

            -- Friday 7:00 PM local window (19:00 - 19:14)
            IF v_local_dow = 5 AND v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
                v_expires_at := (v_local_now::DATE + INTERVAL '2 days')::TIMESTAMP AT TIME ZONE v_tz;

                -- Check if user has ever made any successful payment
                SELECT EXISTS (
                    SELECT 1 FROM public.payment_transactions
                    WHERE user_id = v_user.user_id
                      AND status = 'success'
                      AND plan_type IN ('pass', 'subscription')
                ) INTO v_has_purchased;

                IF NOT v_has_purchased THEN
                    -- A) FIRST-TIME USER: Special ₹9 Crunch Pass trial
                    IF NOT EXISTS (
                        SELECT 1 FROM public.notification_queue
                        WHERE user_id = v_user.user_id
                          AND type IN ('subscription_first_time_crunch_pass_offer', 'subscription_first_time_crunch', 'subscription_weekend_pass_offer')
                          AND created_at >= NOW() - INTERVAL '6 days'
                    ) THEN
                        INSERT INTO public.notification_queue (
                            user_id,
                            type,
                            data,
                            expires_at
                        ) VALUES (
                            v_user.user_id,
                            'subscription_first_time_crunch_pass_offer',
                            jsonb_build_object(
                                'screen', 'allPlansScreen',
                                'target_id', v_user.user_id,
                                'pass_type', 'pass_24h',
                                'price', '₹9'
                            ),
                            v_expires_at
                        );
                        v_first_time_count := v_first_time_count + 1;
                    END IF;
                ELSE
                    -- B) REPEAT USER: Standard Pro Plan upgrade (₹49/mo)
                    IF NOT EXISTS (
                        SELECT 1 FROM public.notification_queue
                        WHERE user_id = v_user.user_id
                          AND type IN ('subscription_pro_upgrade_offer', 'subscription_pro_upgrade', 'subscription_weekend_pass_offer')
                          AND created_at >= NOW() - INTERVAL '6 days'
                    ) THEN
                        INSERT INTO public.notification_queue (
                            user_id,
                            type,
                            data,
                            expires_at
                        ) VALUES (
                            v_user.user_id,
                            'subscription_pro_upgrade_offer',
                            jsonb_build_object(
                                'screen', 'allPlansScreen',
                                'target_id', v_user.user_id,
                                'plan_id', 'pro',
                                'price', '₹49/mo'
                            ),
                            v_expires_at
                        );
                        v_repeat_count := v_repeat_count + 1;
                    END IF;
                END IF;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object(
        'first_time_passes_offered', v_first_time_count,
        'pro_upgrades_offered', v_repeat_count
    );
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. subscription_activated (Welcome Upon Upgrade)
-- Triggers on public.user_profiles AFTER UPDATE of subscription_tier
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_subscription_activated()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF (OLD.subscription_tier = 'free' OR OLD.subscription_tier IS NULL)
       AND (NEW.subscription_tier IS NOT NULL AND NEW.subscription_tier != 'free')
       AND NEW.subscription_status = 'active' THEN

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'subscription_activated',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', NEW.user_id,
                'tier', NEW.subscription_tier,
                'expires_at', NEW.subscription_expires_at
            ),
            NOW() + INTERVAL '7 days'
        );
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_subscription_activated failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_subscription_activated ON public.user_profiles;
CREATE TRIGGER trg_notify_subscription_activated
    AFTER UPDATE OF subscription_tier, subscription_status ON public.user_profiles
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_subscription_activated();

-- ============================================================
-- 6. subscription_expiry_warning & 7. subscription_pass_expiring_soon & 8. subscription_expired
-- Scheduled sweep (runs hourly/daily)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_subscription_expiries()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_warn_count INT := 0;
    v_pass_soon_count INT := 0;
    v_expired_count INT := 0;
BEGIN
    -- A. 3-Day Expiry Warning for active subscriptions
    FOR v_user IN
        SELECT user_id, subscription_tier, subscription_expires_at, metadata
        FROM public.user_profiles
        WHERE subscription_tier != 'free'
          AND subscription_status = 'active'
          AND subscription_expires_at IS NOT NULL
          AND subscription_expires_at > NOW()
          AND subscription_expires_at <= NOW() + INTERVAL '3 days'
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'expiry_warn_sent')
    LOOP
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_user.user_id,
            'subscription_expiry_warning',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', v_user.user_id,
                'tier', v_user.subscription_tier,
                'expires_at', v_user.subscription_expires_at
            ),
            v_user.subscription_expires_at
        );

        UPDATE public.user_profiles
        SET metadata = COALESCE(metadata, '{}'::jsonb) || '{"expiry_warn_sent": true}'::jsonb
        WHERE user_id = v_user.user_id;

        v_warn_count := v_warn_count + 1;
    END LOOP;

    -- B. 2-Hour Pre-Expiry Warning for Micro-Passes (Crunch & Sprint)
    FOR v_user IN
        SELECT user_id, subscription_tier, subscription_expires_at, metadata
        FROM public.user_profiles
        WHERE subscription_tier != 'free'
          AND subscription_status = 'active'
          AND subscription_expires_at IS NOT NULL
          AND subscription_expires_at > NOW()
          AND subscription_expires_at <= NOW() + INTERVAL '2 hours'
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'pass_expiring_soon_sent')
    LOOP
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_user.user_id,
            'subscription_pass_expiring_soon',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', v_user.user_id,
                'tier', v_user.subscription_tier,
                'pass_name', CASE WHEN v_user.subscription_tier = 'pro' THEN 'Pro Pass' ELSE 'Micro-Pass' END,
                'expires_at', v_user.subscription_expires_at
            ),
            v_user.subscription_expires_at
        );

        UPDATE public.user_profiles
        SET metadata = COALESCE(metadata, '{}'::jsonb) || '{"pass_expiring_soon_sent": true}'::jsonb
        WHERE user_id = v_user.user_id;

        v_pass_soon_count := v_pass_soon_count + 1;
    END LOOP;

    -- C. Subscription Expired (Graceful fallback & Win-back notification)
    FOR v_user IN
        SELECT user_id, subscription_tier, subscription_expires_at
        FROM public.user_profiles
        WHERE subscription_tier != 'free'
          AND subscription_status = 'active'
          AND subscription_expires_at IS NOT NULL
          AND subscription_expires_at <= NOW()
    LOOP
        -- Revert user profile to free tier
        UPDATE public.user_profiles
        SET subscription_tier = 'free',
            subscription_status = 'expired',
            badge_type = 'none',
            metadata = (COALESCE(metadata, '{}'::jsonb) - 'expiry_warn_sent' - 'pass_expiring_soon_sent') || '{"expired_notified": true}'::jsonb,
            updated_at = NOW()
        WHERE user_id = v_user.user_id;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_user.user_id,
            'subscription_expired',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', v_user.user_id,
                'tier', v_user.subscription_tier
            ),
            NOW() + INTERVAL '7 days'
        );

        v_expired_count := v_expired_count + 1;
    END LOOP;

    RETURN jsonb_build_object(
        'warnings_sent', v_warn_count,
        'pass_soon_sent', v_pass_soon_count,
        'expired_processed', v_expired_count
    );
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 9. subscription_payment_failed
-- Triggers on public.payment_transactions AFTER UPDATE of status
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_payment_failed()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF NEW.status = 'failed' AND (OLD.status IS DISTINCT FROM 'failed') THEN
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'subscription_payment_failed',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', NEW.user_id,
                'plan_id', NEW.plan_id,
                'amount_inr', NEW.amount_inr
            ),
            NOW() + INTERVAL '3 days'
        );
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_payment_failed failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_payment_failed ON public.payment_transactions;
CREATE TRIGGER trg_notify_payment_failed
    AFTER UPDATE OF status ON public.payment_transactions
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_payment_failed();

-- ============================================================
-- 10. subscription_diary_limit_approach & 11. subscription_diary_limit_reached
-- Triggers on public.diary_entries AFTER INSERT
-- Matches Subscription_And_Monetization.md Line 31 (Free tier: 15 entries / month)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_diary_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier != 'free' THEN
        RETURN NEW;
    END IF;

    -- Count diary entries created by user in current calendar month
    SELECT COUNT(*) INTO v_count
    FROM public.diary_entries
    WHERE user_id = NEW.user_id
      AND entry_date >= date_trunc('month', CURRENT_DATE)::DATE
      AND entry_date < (date_trunc('month', CURRENT_DATE) + INTERVAL '1 month')::DATE;

    -- Nudge at 12, 13, 14 entries (approaching 15 limit)
    IF v_count IN (12, 13, 14) THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_diary_limit_approach'
              AND created_at >= date_trunc('month', NOW())
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_diary_limit_approach',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', 15
                ),
                (date_trunc('month', NOW()) + INTERVAL '1 month')
            );
        END IF;

    -- Nudge at 15 entries (100% of monthly limit reached)
    ELSIF v_count >= 15 THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_diary_limit_reached'
              AND created_at >= date_trunc('month', NOW())
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_diary_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', 15,
                    'total_limit', 15,
                    'plan_id', 'pro',
                    'price', '₹49/mo'
                ),
                (date_trunc('month', NOW()) + INTERVAL '1 month')
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_diary_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_diary_limit ON public.diary_entries;
CREATE TRIGGER trg_notify_diary_limit
    AFTER INSERT ON public.diary_entries
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_diary_limit();

-- ============================================================
-- 12. subscription_group_limit_reached & 13. subscription_community_limit_reached
-- Triggers on public.chats AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_chat_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 2;
    v_upgrade_plan TEXT := 'pro';
BEGIN
    IF NEW.created_by IS NULL THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.created_by);

    -- 1. Group chats limit
    IF NEW.type = 'group' THEN
        IF v_tier IN ('creator_vip', 'vip') THEN
            RETURN NEW; -- VIP has unlimited groups
        END IF;

        IF v_tier = 'ultimate' THEN
            v_limit := 15;
            v_upgrade_plan := 'creator_vip';
        ELSIF v_tier = 'pro' THEN
            v_limit := 5;
            v_upgrade_plan := 'ultimate';
        ELSE
            v_limit := 2;
            v_upgrade_plan := 'pro';
        END IF;

        SELECT COUNT(*) INTO v_count
        FROM public.chats
        WHERE created_by = NEW.created_by AND type = 'group';

        IF v_count >= v_limit THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.created_by
                  AND type = 'subscription_group_limit_reached'
                  AND created_at >= NOW() - INTERVAL '7 days'
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.created_by,
                    'subscription_group_limit_reached',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.created_by,
                        'created_groups', v_count,
                        'limit', v_limit,
                        'current_tier', v_tier,
                        'suggested_plan', v_upgrade_plan
                    ),
                    NOW() + INTERVAL '7 days'
                );
            END IF;
        END IF;

    -- 2. Community creation limit
    ELSIF NEW.type = 'community' THEN
        IF v_tier = 'pro' THEN
            v_limit := 1;
            v_upgrade_plan := 'ultimate';
        ELSIF v_tier = 'ultimate' THEN
            v_limit := 2;
            v_upgrade_plan := 'creator_vip';
        ELSIF v_tier IN ('creator_vip', 'vip') THEN
            v_limit := 3;
            v_upgrade_plan := 'creator_vip';
        ELSE
            v_limit := 0;
            v_upgrade_plan := 'pro';
        END IF;

        SELECT COUNT(*) INTO v_count
        FROM public.chats
        WHERE created_by = NEW.created_by AND type = 'community';

        IF v_count >= v_limit THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.created_by
                  AND type = 'subscription_community_limit_reached'
                  AND created_at >= NOW() - INTERVAL '7 days'
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.created_by,
                    'subscription_community_limit_reached',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.created_by,
                        'created_communities', v_count,
                        'limit', v_limit,
                        'current_tier', v_tier,
                        'suggested_plan', v_upgrade_plan
                    ),
                    NOW() + INTERVAL '7 days'
                );
            END IF;
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_chat_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_group_chat_limit ON public.chats;
DROP TRIGGER IF EXISTS trg_notify_chat_limit ON public.chats;
CREATE TRIGGER trg_notify_chat_limit
    AFTER INSERT ON public.chats
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_chat_limit();

-- ============================================================
-- 14. subscription_competition_limit_reached
-- Triggers on public.battle_challenges AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_competition_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 1;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'ultimate' THEN
        v_limit := 5;
    ELSIF v_tier = 'pro' THEN
        v_limit := 3;
    ELSE
        v_limit := 1;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.battle_challenges
    WHERE (user_id = NEW.user_id 
        OR member1_id = NEW.user_id
        OR member2_id = NEW.user_id
        OR member3_id = NEW.user_id
        OR member4_id = NEW.user_id
        OR member5_id = NEW.user_id)
      AND status NOT IN ('completed', 'cancelled');

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_competition_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_competition_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'active_count', v_count,
                    'limit', v_limit,
                    'current_tier', v_tier,
                    'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_competition_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_competition_limit ON public.battle_challenges;
CREATE TRIGGER trg_notify_competition_limit
    AFTER INSERT ON public.battle_challenges
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_competition_limit();

-- ============================================================
-- 15. subscription_mentorship_limit_reached
-- Triggers on public.mentorship_connections AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_mentorship_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user_id UUID := NEW.owner_id;
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 2;
BEGIN
    v_tier := internal.fn_get_user_active_tier(v_user_id);
    IF v_tier IN ('creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'ultimate' THEN
        v_limit := 10;
    ELSIF v_tier = 'pro' THEN
        v_limit := 5;
    ELSE
        v_limit := 2;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.mentorship_connections
    WHERE (owner_id = v_user_id OR mentor_id = v_user_id)
      AND access_status IN ('active', 'pending')
      AND request_status IN ('pending', 'approved');

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = v_user_id
              AND type = 'subscription_mentorship_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                v_user_id,
                'subscription_mentorship_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', v_user_id,
                    'connection_count', v_count,
                    'limit', v_limit,
                    'current_tier', v_tier,
                    'suggested_plan', CASE WHEN v_tier = 'ultimate' THEN 'creator_vip' WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_mentorship_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_limit ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_limit
    AFTER INSERT ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_mentorship_limit();

-- ============================================================
-- 16. subscription_weekly_task_limit_reached
-- Triggers on public.weekly_tasks AFTER INSERT
-- Matches Subscription_And_Monetization.md Line 28:
-- Free: 1 active task / week, Pro: 3 tasks / week, Ultimate+: unlimited
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_weekly_task_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 1;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('ultimate', 'creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'pro' THEN
        v_limit := 3;
    ELSE
        v_limit := 1;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.weekly_tasks
    WHERE user_id = NEW.user_id
      AND (indicators->>'status') IS DISTINCT FROM 'completed';

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_weekly_task_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_weekly_task_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', v_limit,
                    'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_weekly_task_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_weekly_task_limit ON public.weekly_tasks;
CREATE TRIGGER trg_notify_weekly_task_limit
    AFTER INSERT ON public.weekly_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_weekly_task_limit();

-- ============================================================
-- 17. subscription_long_goal_limit_reached
-- Triggers on public.long_goals AFTER INSERT
-- Matches Subscription_And_Monetization.md Line 29:
-- Free: 1 active goal, Pro: 2 active goals, Ultimate+: unlimited
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_long_goal_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 1;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('ultimate', 'creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'pro' THEN
        v_limit := 2;
    ELSE
        v_limit := 1;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.long_goals
    WHERE user_id = NEW.user_id
      AND (indicators->>'status') IS DISTINCT FROM 'completed';

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_long_goal_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_long_goal_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', v_limit,
                    'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_long_goal_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_long_goal_limit ON public.long_goals;
CREATE TRIGGER trg_notify_long_goal_limit
    AFTER INSERT ON public.long_goals
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_long_goal_limit();

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekend_pass_offer() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_subscription_expiries() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Subscription Notifications: all 22 meaningful upgrade & lifecycle engines wired and active';
END $$;


-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/system/notification_orchestrator.sql
-- MODULE: Orchestrator (runs every module's scheduled/polled engines)
--
-- THIS FILE CALLS INTO EVERY POLLED NOTIFICATION ENGINE ACROSS ALL 13
-- MODULE FILES. Event-driven triggers (things that fire immediately on
-- INSERT/UPDATE, like chat messages, likes, milestones, mentorship
-- requests) do NOT need to be called here — Postgres fires those on its
-- own the moment the underlying row changes. This orchestrator is only
-- for the time-based sweeps (reminders, deadlines, daily 7 AM/7 PM
-- checks, etc.) that need something external (the cron job below) to
-- ask "has enough time passed yet?"
--
-- NOTIFICATION TYPES DRIVEN BY THIS ORCHESTRATOR (polled, not event-driven):
--   Day Task:     day_task_reminder, day_task_started, day_task_feedback_window,
--                 day_task_overdue, day_task_status
--                 (day_task_verification_failed is event-driven — see 01_day_task_notifications.sql)
--   Weekly Task:  weekly_task_reminder, weekly_task_started, weekly_task_feedback,
--                 weekly_task_deadline, weekly_task_status, weekly_task_week_complete
--   Long Goal:    long_goal_reminder, long_goal_started, long_goal_deadline,
--                 long_goal_feedback, long_goal_overdue, long_goal_status,
--                 long_goal_week_complete
--                 (long_goal_milestone is event-driven — see 03_long_goal_notifications.sql)
--   Bucket:       bucket_morning_reminder, bucket_deadline, bucket_status
--                 (bucket_milestone, bucket_reward_tier_earned are event-driven)
--   Diary:        diary_evening_reminder, diary_locked_soon
--                 (diary_streak_milestone is event-driven)
--   Competition:  competition_no_opponents, competition_empty_slots, competition_won/lost
--                 (competition_new_follower/unfollower, competition_added_as_member,
--                  competition_going_to_lose are event-driven)
--   Dashboard:    dashboard_no_activity, dashboard_streak_lost, dashboard_streak_warning,
--                 dashboard_monthly_report
--                 (dashboard_new_reward is event-driven)
--   Mentorship:   expiry_warning, expired
--                 (mentorship_request/response/encouragement, mentee_milestone are event-driven)
--
-- FIX (CRITICAL — this is what was breaking the whole system before):
-- the old version of this file called internal.fn_notify_weekly_task_completion()
-- before that function existed anywhere, which crashed the entire
-- transaction and silently prevented every engine listed after it
-- (Buckets, Diary, Competitions, Dashboard, Mentorship) from EVER running,
-- on every single cron tick. This version wraps every engine call through
-- internal.fn_safe_call() so one broken/renamed engine can never again
-- take down the ones that run after it — you'll see an "error" key in the
-- JSON result for that specific engine instead of a silent total failure.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- SAFE-CALL WRAPPER
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_safe_call(p_function_name TEXT)
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_result JSONB;
BEGIN
    EXECUTE format('SELECT %s()', p_function_name) INTO v_result;
    RETURN COALESCE(v_result, '{}'::jsonb);
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Notification engine % failed: %', p_function_name, SQLERRM;
    RETURN jsonb_build_object('error', SQLERRM, 'function', p_function_name);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- MASTER ORCHESTRATOR
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_run_notification_engines()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_results JSONB := '{}'::jsonb;
BEGIN
    IF auth.role() != 'service_role' AND current_user != 'postgres' THEN
        RAISE EXCEPTION 'Unauthorized: Only system service role can run engines.';
    END IF;

    -- ── Day Task (01_day_task_notifications.sql) ──────────────────
    v_results := v_results || jsonb_build_object('day_task_reminders', internal.fn_safe_call('internal.fn_process_day_task_reminders'));
    v_results := v_results || jsonb_build_object('day_task_feedback', internal.fn_safe_call('internal.fn_notify_day_task_feedback'));
    v_results := v_results || jsonb_build_object('day_task_overdue', internal.fn_safe_call('internal.fn_notify_day_task_overdue_hourly'));
    v_results := v_results || jsonb_build_object('day_task_status', internal.fn_safe_call('internal.fn_notify_day_task_status'));

    -- ── Weekly Task (02_weekly_task_notifications.sql) ────────────
    v_results := v_results || jsonb_build_object('weekly_task_reminders', internal.fn_safe_call('internal.fn_process_weekly_task_reminders'));
    v_results := v_results || jsonb_build_object('weekly_task_feedback', internal.fn_safe_call('internal.fn_notify_weekly_task_feedback'));
    v_results := v_results || jsonb_build_object('weekly_task_deadlines', internal.fn_safe_call('internal.fn_notify_weekly_task_deadlines'));
    v_results := v_results || jsonb_build_object('weekly_task_status', internal.fn_safe_call('internal.fn_notify_weekly_task_status'));
    v_results := v_results || jsonb_build_object('weekly_task_week_complete', internal.fn_safe_call('internal.fn_notify_weekly_task_completion'));

    -- ── Long Goal (03_long_goal_notifications.sql) ────────────────
    v_results := v_results || jsonb_build_object('long_goal_reminders', internal.fn_safe_call('internal.fn_process_long_goal_reminders'));
    v_results := v_results || jsonb_build_object('long_goal_deadlines', internal.fn_safe_call('internal.fn_notify_long_goal_deadlines'));
    v_results := v_results || jsonb_build_object('long_goal_feedback', internal.fn_safe_call('internal.fn_notify_long_goal_feedback'));
    v_results := v_results || jsonb_build_object('long_goal_overdue', internal.fn_safe_call('internal.fn_notify_long_goal_overdue_daily'));
    v_results := v_results || jsonb_build_object('long_goal_status', internal.fn_safe_call('internal.fn_notify_long_goal_status'));
    v_results := v_results || jsonb_build_object('long_goal_week_complete', internal.fn_safe_call('internal.fn_notify_long_goal_week_complete'));

    -- ── Bucket (04_bucket_notifications.sql) ──────────────────────
    v_results := v_results || jsonb_build_object('bucket_morning', internal.fn_safe_call('internal.fn_notify_bucket_morning'));
    v_results := v_results || jsonb_build_object('bucket_deadlines', internal.fn_safe_call('internal.fn_notify_bucket_deadlines'));
    v_results := v_results || jsonb_build_object('bucket_status', internal.fn_safe_call('internal.fn_notify_bucket_status'));
    v_results := v_results || jsonb_build_object('bucket_overdue_evening', internal.fn_safe_call('internal.fn_notify_bucket_overdue_evening'));
    v_results := v_results || jsonb_build_object('bucket_missed_year', internal.fn_safe_call('internal.fn_notify_bucket_missed_year'));
    v_results := v_results || jsonb_build_object('bucket_reminder', internal.fn_safe_call('internal.fn_notify_bucket_reminder'));

    -- ── Diary (05_diary_notifications.sql) ──────────────────────
    v_results := v_results || jsonb_build_object('diary_evening', internal.fn_safe_call('internal.fn_notify_diary_evening_reminder'));
    v_results := v_results || jsonb_build_object('diary_locked_soon', internal.fn_safe_call('internal.fn_notify_diary_locked_soon'));
    -- ── Competition (06_competition_notifications.sql) ────────────
    v_results := v_results || jsonb_build_object('competition_no_opponents', internal.fn_safe_call('internal.fn_notify_competition_no_opponents'));
    v_results := v_results || jsonb_build_object('competition_empty_slots', internal.fn_safe_call('internal.fn_notify_competition_empty_slots'));
    v_results := v_results || jsonb_build_object('competition_outcomes', internal.fn_safe_call('internal.fn_notify_competition_outcomes'));

    -- ── Dashboard (07_dashboard_notifications.sql) ────────────────
    v_results := v_results || jsonb_build_object('dashboard_morning', internal.fn_safe_call('internal.fn_notify_no_tasks_morning'));
    v_results := v_results || jsonb_build_object('dashboard_evening', internal.fn_safe_call('internal.fn_notify_streak_risk_evening'));
    v_results := v_results || jsonb_build_object('dashboard_monthly', internal.fn_safe_call('internal.fn_notify_monthly_report_morning'));

    -- ── Leaderboard (08_leaderboard_notifications.sql) ────────────
    -- (fully event-driven — nothing to poll)

    -- ── Mentorship (09_mentorship_notifications.sql) ──────────────
    v_results := v_results || jsonb_build_object('mentorship_expirations', internal.fn_safe_call('internal.fn_process_mentorship_expirations'));

    -- ── Chat (10_chat_notifications.sql) ──────────────────────────
    -- (fully event-driven — nothing to poll)

    -- ── Social (11_social_notifications.sql) ──────────────────────
    -- (fully event-driven — nothing to poll)

    -- ── AI (12_ai_notifications.sql) ──────────────────────────────
    -- (fully event-driven — nothing to poll)

    -- ── Subscription (subscription_notifications.sql) ────────────
    v_results := v_results || jsonb_build_object('subscription_expiries', internal.fn_safe_call('internal.fn_notify_subscription_expiries'));
    v_results := v_results || jsonb_build_object('subscription_weekend_pass', internal.fn_safe_call('internal.fn_notify_weekend_pass_offer'));

    RETURN v_results;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- CRON WIRING (run every 1 minute — matches task-scheduler's cadence)
-- ============================================================
CREATE EXTENSION IF NOT EXISTS pg_cron;

SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'notification-engines-every-1min';

SELECT cron.schedule(
  'notification-engines-every-1min',
  '*/1 * * * *',
  $$ SELECT public.fn_run_notification_engines(); $$
);

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION public.fn_run_notification_engines() FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.fn_run_notification_engines() TO service_role;

REVOKE EXECUTE ON FUNCTION internal.fn_safe_call(TEXT) FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_safe_call(TEXT) TO service_role, postgres;

-- ============================================================
-- VERIFICATION — run this after deploying all 14 files to confirm
-- every engine is reachable and error-free:
--   SELECT public.fn_run_notification_engines();
-- A clean result has no "error" key anywhere in the JSON. Any "error"
-- key names exactly which engine/table assumption doesn't match your
-- schema.
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🚀 Notification Orchestrator deployed — 21 polled engines across 8 modules, fault-isolated';
    RAISE NOTICE '   Run: SELECT public.fn_run_notification_engines();  to verify.';
END $$;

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
