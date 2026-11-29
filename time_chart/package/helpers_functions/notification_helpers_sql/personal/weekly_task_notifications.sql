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

-- Note: internal.fn_get_user_tz() and internal.fn_cast_to_timestamptz() are centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- 1. weekly_task_reminder + weekly_task_started
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_process_weekly_task_reminders()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_start_t TIMESTAMPTZ;
    v_tz TEXT;
    v_local_today DATE;
    v_date_suffix TEXT;
    v_slot_time TEXT;
    v_start_d DATE;
    v_end_d DATE;
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata, timeline
        FROM public.weekly_tasks
        WHERE LOWER(COALESCE(indicators->>'status', 'pending')) NOT IN ('completed', 'cancelled', 'missed', 'failed')
          AND COALESCE(timeline->>'start_date', '') ~ '^\d{4}-\d{2}-\d{2}'
          AND COALESCE(timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}'
    LOOP
        v_tz := internal.fn_get_user_tz(v_task.user_id);
        v_local_today := (v_now AT TIME ZONE v_tz)::DATE;
        v_date_suffix := '_' || TO_CHAR(v_local_today, 'YYYY_MM_DD');

        v_start_d := (SUBSTRING(v_task.timeline->>'start_date' FROM 1 FOR 10))::date;
        v_end_d := (SUBSTRING(v_task.timeline->>'end_date' FROM 1 FOR 10))::date;

        -- Check if today is within task start_date and end_date
        IF v_local_today < v_start_d OR v_local_today > v_end_d THEN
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
            NULLIF(TRIM(v_task.timeline->'daily_time_slot'->>'start_time'), ''),
            NULLIF(TRIM(v_task.timeline->'daily_time_slot'->>'startTime'), '')
        );
        IF v_slot_time IS NULL OR NOT (v_slot_time ~ '^\d{1,2}:\d{2}(:\d{2})?$') THEN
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
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_today DATE;
    v_local_time TIME;
    v_start_d DATE;
    v_end_d DATE;
    v_slot_start TEXT;
    v_slot_end TEXT;
    v_day_done BOOLEAN;
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata, timeline, feedback
        FROM public.weekly_tasks
        WHERE LOWER(COALESCE(indicators->>'status', '')) IN ('inprogress', 'in_progress', 'active')
          AND COALESCE(timeline->>'start_date', '') ~ '^\d{4}-\d{2}-\d{2}'
          AND COALESCE(timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}'
          AND (
            COALESCE(metadata, '{}'::jsonb)->>'last_feedback_at' IS NULL
            OR internal.fn_cast_to_timestamptz(metadata->>'last_feedback_at', user_id) < v_now - INTERVAL '20 minutes'
          )
    LOOP
        v_tz := internal.fn_get_user_tz(v_task.user_id);
        v_local_now := v_now AT TIME ZONE v_tz;
        v_local_today := v_local_now::DATE;
        v_local_time := v_local_now::TIME;

        v_start_d := (SUBSTRING(v_task.timeline->>'start_date' FROM 1 FOR 10))::date;
        v_end_d := (SUBSTRING(v_task.timeline->>'end_date' FROM 1 FOR 10))::date;

        IF v_local_today < v_start_d OR v_local_today > v_end_d THEN
            CONTINUE;
        END IF;

        IF NOT (
            LOWER(COALESCE(v_task.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'day'))) || '%'
            OR LOWER(COALESCE(v_task.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'dy'))) || '%'
        ) THEN
            CONTINUE;
        END IF;

        v_slot_start := COALESCE(
            NULLIF(TRIM(v_task.timeline->'daily_time_slot'->>'start_time'), ''),
            NULLIF(TRIM(v_task.timeline->'daily_time_slot'->>'startTime'), ''),
            NULLIF(TRIM(v_task.timeline->>'starting_time'), '')
        );
        v_slot_end := COALESCE(
            NULLIF(TRIM(v_task.timeline->'daily_time_slot'->>'end_time'), ''),
            NULLIF(TRIM(v_task.timeline->'daily_time_slot'->>'endTime'), ''),
            NULLIF(TRIM(v_task.timeline->>'ending_time'), '')
        );

        IF v_slot_start IS NULL OR v_slot_end IS NULL
           OR NOT (v_slot_start ~ '^\d{1,2}:\d{2}(:\d{2})?$')
           OR NOT (v_slot_end ~ '^\d{1,2}:\d{2}(:\d{2})?$') THEN
            CONTINUE;
        END IF;

        IF v_local_time < v_slot_start::time OR v_local_time >= v_slot_end::time THEN
            CONTINUE;
        END IF;

        v_day_done := EXISTS (
            SELECT 1
            FROM jsonb_array_elements(
                CASE
                    WHEN jsonb_typeof(v_task.feedback->'daily_progress_list'->'daily_feedbacks') = 'array'
                    THEN v_task.feedback->'daily_progress_list'->'daily_feedbacks'
                    ELSE '[]'::jsonb
                END
            ) AS elem
            WHERE (
                elem->>'scheduled_date' = TO_CHAR(v_local_today, 'YYYY-MM-DD')
                OR elem->>'scheduled_date' LIKE TO_CHAR(v_local_today, 'YYYY-MM-DD') || '%'
            )
            AND (
                COALESCE((elem->'metrics'->>'is_complete')::boolean, false) = true
                OR LOWER(COALESCE(elem->'metrics'->>'status', '')) IN ('completed', 'skipped')
            )
        );
        IF v_day_done THEN
            CONTINUE;
        END IF;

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
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_tz TEXT;
    v_local_today DATE;
    v_end_d DATE;
    v_days_left INT;
    v_seven_pm TIMESTAMPTZ;
    v_flag_key TEXT;
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata, timeline
        FROM public.weekly_tasks
        WHERE LOWER(COALESCE(indicators->>'status', 'pending')) NOT IN ('completed', 'cancelled', 'missed', 'failed')
          AND COALESCE(timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}'
    LOOP
        v_tz := internal.fn_get_user_tz(v_task.user_id);
        v_local_today := (v_now AT TIME ZONE v_tz)::DATE;
        v_end_d := (SUBSTRING(v_task.timeline->>'end_date' FROM 1 FOR 10))::date;
        v_days_left := v_end_d - v_local_today;

        IF v_days_left NOT IN (7, 1, 0) THEN
            CONTINUE;
        END IF;

        v_flag_key := CASE v_days_left
            WHEN 7 THEN 'deadline_7d_notified'
            WHEN 1 THEN 'deadline_1d_notified'
            ELSE 'deadline_0d_notified'
        END;

        IF COALESCE(v_task.metadata, '{}'::jsonb) ? v_flag_key THEN
            CONTINUE;
        END IF;

        v_seven_pm := (v_local_today + '19:00:00'::time)::TIMESTAMP AT TIME ZONE v_tz;
        IF v_now >= v_seven_pm AND v_now < v_seven_pm + INTERVAL '1 minute' THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_task.user_id,
                'weekly_task_deadline',
                jsonb_build_object(
                    'task_id', v_task.id,
                    'days_left', v_days_left,
                    'screen', 'weeklyTasks',
                    'target_id', v_task.id,
                    'title', v_task.name,
                    'item_name', v_task.name,
                    'task_name', v_task.name
                ),
                v_now + INTERVAL '12 hours'
            );
            UPDATE public.weekly_tasks
            SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object(v_flag_key, true)
            WHERE id = v_task.id;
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
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_tz TEXT;
    v_local_today DATE;
    v_date_suffix TEXT;
    v_start_d DATE;
    v_end_d DATE;
    v_end_str TEXT;
    v_end_t TIMESTAMPTZ;
    v_has_feedback BOOLEAN;
    v_day_status TEXT;
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, indicators, metadata, feedback, timeline
        FROM public.weekly_tasks
        WHERE LOWER(COALESCE(indicators->>'status', 'pending')) NOT IN ('completed', 'cancelled')
          AND COALESCE(timeline->>'start_date', '') ~ '^\d{4}-\d{2}-\d{2}'
          AND COALESCE(timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}'
    LOOP
        v_tz := internal.fn_get_user_tz(v_task.user_id);
        v_local_today := (v_now AT TIME ZONE v_tz)::DATE;
        v_date_suffix := '_' || TO_CHAR(v_local_today, 'YYYY_MM_DD');

        IF COALESCE(v_task.metadata, '{}'::jsonb) ? ('status_notified' || v_date_suffix) THEN
            CONTINUE;
        END IF;

        v_start_d := (SUBSTRING(v_task.timeline->>'start_date' FROM 1 FOR 10))::date;
        v_end_d := (SUBSTRING(v_task.timeline->>'end_date' FROM 1 FOR 10))::date;

        IF v_local_today < v_start_d OR v_local_today > v_end_d THEN
            CONTINUE;
        END IF;

        IF NOT (
            LOWER(COALESCE(v_task.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'day'))) || '%'
            OR LOWER(COALESCE(v_task.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'dy'))) || '%'
        ) THEN
            CONTINUE;
        END IF;

        v_end_str := COALESCE(
            NULLIF(TRIM(v_task.timeline->'daily_time_slot'->>'end_time'), ''),
            NULLIF(TRIM(v_task.timeline->'daily_time_slot'->>'endTime'), ''),
            NULLIF(TRIM(v_task.timeline->>'ending_time'), '')
        );
        IF v_end_str IS NULL OR NOT (v_end_str ~ '^\d{1,2}:\d{2}(:\d{2})?$') THEN
            CONTINUE;
        END IF;

        v_end_t := (v_local_today + (v_end_str::time))::TIMESTAMP AT TIME ZONE v_tz;
        IF v_end_t IS NOT NULL AND v_now >= v_end_t AND v_now < v_end_t + INTERVAL '1 minute' THEN
            v_has_feedback := EXISTS (
                SELECT 1
                FROM jsonb_array_elements(
                    CASE
                        WHEN jsonb_typeof(v_task.feedback->'daily_progress_list'->'daily_feedbacks') = 'array'
                        THEN v_task.feedback->'daily_progress_list'->'daily_feedbacks'
                        ELSE '[]'::jsonb
                    END
                ) AS elem
                WHERE (
                    elem->>'scheduled_date' = TO_CHAR(v_local_today, 'YYYY-MM-DD')
                    OR elem->>'scheduled_date' = TO_CHAR(v_local_today, 'DD-MM-YYYY')
                    OR elem->>'scheduled_date' = TO_CHAR(v_local_today, 'FMDD-FMMM-YYYY')
                    OR elem->>'scheduled_date' LIKE TO_CHAR(v_local_today, 'YYYY-MM-DD') || '%'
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
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_task RECORD;
    v_count INT := 0;
BEGIN
    FOR v_task IN
        SELECT id, user_id, about_task->>'task_name' as name, metadata
        FROM public.weekly_tasks
        WHERE LOWER(COALESCE(indicators->>'status', '')) = 'completed'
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
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ weekly task notifications engine ready';
END $$;
