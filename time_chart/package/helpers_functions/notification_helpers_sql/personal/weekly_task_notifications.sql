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
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'weekly_task_reminder'
                  AND (nq.data->>'task_id' = v_task.id::text OR nq.data->>'target_id' = v_task.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'weekly_task_reminder'
                  AND (n.notification_info->'data'->>'task_id' = v_task.id::text OR n.notification_info->'data'->>'target_id' = v_task.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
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
                v_count := v_count + 1;
            END IF;
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('remind_10m' || v_date_suffix, true) WHERE id = v_task.id;

        ELSIF v_start_t <= v_now AND v_start_t > v_now - INTERVAL '10 minutes' AND NOT (COALESCE(v_task.metadata, '{}'::jsonb) ? ('started_notified' || v_date_suffix)) THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'weekly_task_started'
                  AND (nq.data->>'task_id' = v_task.id::text OR nq.data->>'target_id' = v_task.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'weekly_task_started'
                  AND (n.notification_info->'data'->>'task_id' = v_task.id::text OR n.notification_info->'data'->>'target_id' = v_task.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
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
                v_count := v_count + 1;
            END IF;
            UPDATE public.weekly_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('started_notified' || v_date_suffix, true) WHERE id = v_task.id;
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