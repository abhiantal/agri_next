-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/long_goal_notifications.sql
-- MODULE: Long Goals (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE:
--   1. long_goal_deadline      -- 7d/3d/1d before endDate
--   2. long_goal_milestone     -- 25/50/75/100% progress
--   3. long_goal_reminder      -- 10m before dailyTimeSlot.startTime
--   4. long_goal_started       -- at dailyTimeSlot.startTime
--   5. long_goal_feedback      -- every 20 minutes during active work
--   6. long_goal_overdue       -- daily sweep for missed scheduled days
--   7. long_goal_status        -- final status at 7 PM on endDate
--   8. long_goal_week_complete -- when every scheduled day in the current week is completed
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side / Edge-side.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. long_goal_deadline (7d/3d/1d before timeline.end_date)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_deadlines()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_days_left INT;
    v_label TEXT;
    v_tz TEXT;
    v_local_today DATE;
    v_end_d DATE;
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, timeline, COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.long_goals
        WHERE LOWER(COALESCE(indicators->>'status', '')) NOT IN ('completed', 'cancelled', 'missed', 'failed')
          AND COALESCE(timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}'
    LOOP
        v_tz := internal.fn_get_user_tz(v_goal.user_id);
        v_local_today := (NOW() AT TIME ZONE v_tz)::DATE;
        v_end_d := (SUBSTRING(v_goal.timeline->>'end_date' FROM 1 FOR 10))::DATE;
        v_days_left := v_end_d - v_local_today;

        IF v_days_left IN (7, 3, 1) THEN
            v_label := 'deadline_' || v_days_left || 'd';
            IF NOT (v_goal.metadata ? v_label) THEN
                IF NOT EXISTS (
                    SELECT 1 FROM public.notification_queue nq
                    WHERE nq.type = 'long_goal_deadline'
                      AND (nq.data->>'goal_id' = v_goal.id::text OR nq.data->>'target_id' = v_goal.id::text)
                      AND COALESCE((nq.data->>'days_left')::int, -1) = v_days_left
                      AND nq.created_at >= NOW() - INTERVAL '2 days'
                ) AND NOT EXISTS (
                    SELECT 1 FROM public.notifications n
                    WHERE n.type = 'long_goal_deadline'
                      AND (n.notification_info->'data'->>'goal_id' = v_goal.id::text OR n.notification_info->'data'->>'target_id' = v_goal.id::text)
                      AND COALESCE((n.notification_info->'data'->>'days_left')::int, -1) = v_days_left
                      AND n.created_at >= NOW() - INTERVAL '2 days'
                ) THEN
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
                    v_count := v_count + 1;
                END IF;

                UPDATE public.long_goals
                SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object(v_label, true)
                WHERE id = v_goal.id;
            END IF;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('deadline_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. long_goal_milestone (25/50/75/100% progress)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_long_goal_milestones()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_progress_raw TEXT;
    v_progress INT;
    v_milestone INT;
    v_label TEXT;
    v_meta JSONB;
BEGIN
    v_progress_raw := COALESCE(
        NULLIF(TRIM(NEW.metadata->'overall_stats'->>'total_progress'), ''),
        NULLIF(TRIM(NEW.indicators->>'progress_percentage'), ''),
        '0'
    );

    IF NOT (v_progress_raw ~ '^-?\d+(\.\d+)?$') THEN
        RETURN NEW;
    END IF;

    v_progress := ROUND(v_progress_raw::NUMERIC)::INT;

    IF v_progress >= 100 THEN v_milestone := 100;
    ELSIF v_progress >= 75 THEN v_milestone := 75;
    ELSIF v_progress >= 50 THEN v_milestone := 50;
    ELSIF v_progress >= 25 THEN v_milestone := 25;
    ELSE RETURN NEW;
    END IF;

    v_label := 'milestone_' || v_milestone;
    v_meta := COALESCE(OLD.metadata, '{}'::jsonb) || COALESCE(NEW.metadata, '{}'::jsonb);

    IF NOT (COALESCE(OLD.metadata, '{}'::jsonb) ? v_label)
       AND NOT (COALESCE(NEW.metadata, '{}'::jsonb) ? v_label)
       AND NOT EXISTS (
           SELECT 1 FROM public.notification_queue nq
           WHERE nq.type = 'long_goal_milestone'
             AND (nq.data->>'goal_id' = NEW.id::text OR nq.data->>'target_id' = NEW.id::text)
             AND COALESCE((nq.data->>'percentage')::int, 0) = v_milestone
       )
       AND NOT EXISTS (
           SELECT 1 FROM public.notifications n
           WHERE n.type = 'long_goal_milestone'
             AND (n.notification_info->'data'->>'goal_id' = NEW.id::text OR n.notification_info->'data'->>'target_id' = NEW.id::text)
             AND COALESCE((n.notification_info->'data'->>'percentage')::int, 0) = v_milestone
       ) THEN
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

        v_meta := v_meta || jsonb_build_object(v_label, true);

        IF v_milestone = 100 AND LOWER(COALESCE(NEW.indicators->>'status', '')) != 'completed' THEN
            NEW.indicators := COALESCE(NEW.indicators, '{}'::jsonb) || '{"status": "completed"}'::jsonb;
        END IF;
    END IF;

    NEW.metadata := v_meta;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_long_goal_milestones ON public.long_goals;
CREATE TRIGGER trg_notify_long_goal_milestones
    BEFORE UPDATE OF indicators, metadata ON public.long_goals
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_long_goal_milestones();

-- ============================================================
-- 3. long_goal_reminder + 4. long_goal_started
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_process_long_goal_reminders()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_goal RECORD;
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
    FOR v_goal IN
        SELECT id, user_id, title, timeline, COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.long_goals
        WHERE LOWER(COALESCE(indicators->>'status', '')) IN ('active', 'inprogress', 'in_progress')
          AND timeline->'daily_time_slot' IS NOT NULL
    LOOP
        v_tz := internal.fn_get_user_tz(v_goal.user_id);
        v_local_today := (v_now AT TIME ZONE v_tz)::DATE;
        v_date_suffix := '_' || TO_CHAR(v_local_today, 'YYYY_MM_DD');

        -- Bound check to active timeline window
        IF COALESCE(v_goal.timeline->>'start_date', '') ~ '^\d{4}-\d{2}-\d{2}' THEN
            v_start_d := (SUBSTRING(v_goal.timeline->>'start_date' FROM 1 FOR 10))::DATE;
            IF v_local_today < v_start_d THEN CONTINUE; END IF;
        END IF;
        IF COALESCE(v_goal.timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}' THEN
            v_end_d := (SUBSTRING(v_goal.timeline->>'end_date' FROM 1 FOR 10))::DATE;
            IF v_local_today > v_end_d THEN CONTINUE; END IF;
        END IF;

        -- Match working days (e.g., ["Monday","Wednesday"] or "mon,wed")
        IF NOT (
            LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'dy'))) || '%'
            OR LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'day'))) || '%'
        ) THEN
            CONTINUE;
        END IF;

        v_slot_time := COALESCE(
            NULLIF(TRIM(v_goal.timeline->'daily_time_slot'->>'start_time'), ''),
            NULLIF(TRIM(v_goal.timeline->'daily_time_slot'->>'startTime'), '')
        );
        IF v_slot_time IS NULL OR NOT (v_slot_time ~ '^\d{1,2}:\d{2}(:\d{2})?$') THEN
            CONTINUE;
        END IF;

        v_start_t := (v_local_today + (v_slot_time::time))::TIMESTAMP AT TIME ZONE v_tz;
        IF v_start_t IS NULL THEN CONTINUE; END IF;

        IF v_start_t <= v_now + INTERVAL '10 minutes'
           AND v_start_t > v_now + INTERVAL '2 minutes'
           AND NOT (v_goal.metadata ? ('remind_10m' || v_date_suffix)) THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'long_goal_reminder'
                  AND (nq.data->>'goal_id' = v_goal.id::text OR nq.data->>'target_id' = v_goal.id::text)
                  AND nq.created_at >= v_now - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'long_goal_reminder'
                  AND (n.notification_info->'data'->>'goal_id' = v_goal.id::text OR n.notification_info->'data'->>'target_id' = v_goal.id::text)
                  AND n.created_at >= v_now - INTERVAL '1 day'
            ) THEN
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
                v_count := v_count + 1;
            END IF;

            UPDATE public.long_goals
            SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('remind_10m' || v_date_suffix, true)
            WHERE id = v_goal.id;
        END IF;

        IF v_start_t <= v_now
           AND v_start_t > v_now - INTERVAL '10 minutes'
           AND NOT (v_goal.metadata ? ('session_started' || v_date_suffix)) THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'long_goal_started'
                  AND (nq.data->>'goal_id' = v_goal.id::text OR nq.data->>'target_id' = v_goal.id::text)
                  AND nq.created_at >= v_now - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'long_goal_started'
                  AND (n.notification_info->'data'->>'goal_id' = v_goal.id::text OR n.notification_info->'data'->>'target_id' = v_goal.id::text)
                  AND n.created_at >= v_now - INTERVAL '1 day'
            ) THEN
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
                v_count := v_count + 1;
            END IF;

            UPDATE public.long_goals
            SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('session_started' || v_date_suffix, true)
            WHERE id = v_goal.id;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('reminders_processed', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. long_goal_feedback (every 20m during scheduled daily slot)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_feedback()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_tz TEXT;
    v_local_today DATE;
    v_start_d DATE;
    v_end_d DATE;
    v_slot_start TEXT;
    v_slot_end TEXT;
    v_start_t TIMESTAMPTZ;
    v_end_t TIMESTAMPTZ;
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, timeline, COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.long_goals
        WHERE LOWER(COALESCE(indicators->>'status', '')) IN ('active', 'inprogress', 'in_progress')
          AND (
              COALESCE(metadata, '{}'::jsonb)->>'last_feedback_at' IS NULL
              OR internal.fn_cast_to_timestamptz(metadata->>'last_feedback_at', user_id) < v_now - INTERVAL '20 minutes'
          )
    LOOP
        v_tz := internal.fn_get_user_tz(v_goal.user_id);
        v_local_today := (v_now AT TIME ZONE v_tz)::DATE;

        IF COALESCE(v_goal.timeline->>'start_date', '') ~ '^\d{4}-\d{2}-\d{2}' THEN
            v_start_d := (SUBSTRING(v_goal.timeline->>'start_date' FROM 1 FOR 10))::DATE;
            IF v_local_today < v_start_d THEN CONTINUE; END IF;
        END IF;
        IF COALESCE(v_goal.timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}' THEN
            v_end_d := (SUBSTRING(v_goal.timeline->>'end_date' FROM 1 FOR 10))::DATE;
            IF v_local_today > v_end_d THEN CONTINUE; END IF;
        END IF;

        IF NOT (
            LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'dy'))) || '%'
            OR LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_local_today, 'day'))) || '%'
        ) THEN
            CONTINUE;
        END IF;

        -- Restrict to active daily_time_slot if configured
        v_slot_start := COALESCE(
            NULLIF(TRIM(v_goal.timeline->'daily_time_slot'->>'start_time'), ''),
            NULLIF(TRIM(v_goal.timeline->'daily_time_slot'->>'startTime'), '')
        );
        v_slot_end := COALESCE(
            NULLIF(TRIM(v_goal.timeline->'daily_time_slot'->>'end_time'), ''),
            NULLIF(TRIM(v_goal.timeline->'daily_time_slot'->>'endTime'), '')
        );

        IF v_slot_start IS NOT NULL AND v_slot_start ~ '^\d{1,2}:\d{2}(:\d{2})?$' THEN
            v_start_t := (v_local_today + (v_slot_start::time))::TIMESTAMP AT TIME ZONE v_tz;
            IF v_now < v_start_t THEN CONTINUE; END IF;
            IF v_slot_end IS NOT NULL AND v_slot_end ~ '^\d{1,2}:\d{2}(:\d{2})?$' THEN
                v_end_t := (v_local_today + (v_slot_end::time))::TIMESTAMP AT TIME ZONE v_tz;
                IF v_end_t <= v_start_t THEN
                    v_end_t := v_end_t + INTERVAL '1 day';
                END IF;
                IF v_now > v_end_t THEN CONTINUE; END IF;
            END IF;
        END IF;

        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue nq
            WHERE nq.type = 'long_goal_feedback'
              AND (nq.data->>'goal_id' = v_goal.id::text OR nq.data->>'target_id' = v_goal.id::text)
              AND nq.created_at >= v_now - INTERVAL '20 minutes'
        ) AND NOT EXISTS (
            SELECT 1 FROM public.notifications n
            WHERE n.type = 'long_goal_feedback'
              AND (n.notification_info->'data'->>'goal_id' = v_goal.id::text OR n.notification_info->'data'->>'target_id' = v_goal.id::text)
              AND n.created_at >= v_now - INTERVAL '20 minutes'
        ) THEN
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
            v_count := v_count + 1;
        END IF;

        UPDATE public.long_goals
        SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_feedback_at', v_now)
        WHERE id = v_goal.id;
    END LOOP;
    RETURN jsonb_build_object('feedback_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 6. long_goal_overdue (daily sweep at 7 AM user local time for missed prior scheduled day)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_overdue_daily()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_tz TEXT;
    v_local_today DATE;
    v_start_d DATE;
    v_end_d DATE;
    v_seven_am TIMESTAMPTZ;
    v_last_sched_date DATE;
    v_test_date DATE;
    v_completed BOOLEAN;
    v_overdue_key TEXT;
    i INT;
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, timeline, indicators, feedback, COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.long_goals
        WHERE LOWER(COALESCE(indicators->>'status', '')) IN ('active', 'inprogress', 'in_progress')
          AND COALESCE(timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}'
    LOOP
        v_tz := internal.fn_get_user_tz(v_goal.user_id);
        v_local_today := (v_now AT TIME ZONE v_tz)::DATE;
        v_end_d := (SUBSTRING(v_goal.timeline->>'end_date' FROM 1 FOR 10))::DATE;
        IF v_end_d < v_local_today THEN CONTINUE; END IF;

        v_start_d := CASE
            WHEN COALESCE(v_goal.timeline->>'start_date', '') ~ '^\d{4}-\d{2}-\d{2}'
            THEN (SUBSTRING(v_goal.timeline->>'start_date' FROM 1 FOR 10))::DATE
            ELSE NULL
        END;

        v_seven_am := (v_local_today + '07:00:00'::time)::TIMESTAMP AT TIME ZONE v_tz;
        IF v_seven_am IS NOT NULL AND v_now >= v_seven_am AND v_now < v_seven_am + INTERVAL '15 minutes' THEN
            v_last_sched_date := NULL;
            FOR i IN 1..7 LOOP
                v_test_date := v_local_today - i;
                IF v_start_d IS NOT NULL AND v_test_date < v_start_d THEN
                    EXIT;
                END IF;
                IF LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_test_date, 'dy'))) || '%'
                   OR LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_test_date, 'day'))) || '%' THEN
                    v_last_sched_date := v_test_date;
                    EXIT;
                END IF;
            END LOOP;

            IF v_last_sched_date IS NOT NULL THEN
                v_completed := EXISTS (
                    SELECT 1
                    FROM jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(v_goal.feedback->'weekly_logs') = 'array' THEN v_goal.feedback->'weekly_logs'
                            WHEN jsonb_typeof(v_goal.feedback) = 'object' AND jsonb_typeof(v_goal.feedback->'weekly_logs'->'items') = 'array' THEN v_goal.feedback->'weekly_logs'->'items'
                            WHEN jsonb_typeof(v_goal.feedback) = 'array' THEN v_goal.feedback
                            ELSE '[]'::jsonb
                        END
                    ) week_log
                    CROSS JOIN jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(week_log->'daily_feedbacks') = 'array' THEN week_log->'daily_feedbacks'
                            WHEN jsonb_typeof(week_log->'daily_feedback') = 'object' AND jsonb_typeof(week_log->'daily_feedback'->'items') = 'array' THEN week_log->'daily_feedback'->'items'
                            WHEN jsonb_typeof(week_log->'daily_feedback') = 'array' THEN week_log->'daily_feedback'
                            ELSE '[]'::jsonb
                        END
                    ) df
                    WHERE COALESCE(NULLIF(df->>'feedback_date', ''), NULLIF(df->>'scheduled_date', ''), NULLIF(df->>'feedback_day', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
                      AND (SUBSTRING(COALESCE(NULLIF(df->>'feedback_date', ''), NULLIF(df->>'scheduled_date', ''), NULLIF(df->>'feedback_day', '')) FROM 1 FOR 10))::DATE = v_last_sched_date
                      AND (
                          COALESCE((df->'metrics'->>'is_complete')::boolean, false) = true
                          OR COALESCE((df->'daily_progress'->>'is_complete')::boolean, false) = true
                      )
                );

                v_overdue_key := 'overdue_' || TO_CHAR(v_last_sched_date, 'YYYY_MM_DD');
                IF NOT v_completed AND NOT (v_goal.metadata ? v_overdue_key) THEN
                    IF NOT EXISTS (
                        SELECT 1 FROM public.notification_queue nq
                        WHERE nq.type = 'long_goal_overdue'
                          AND (nq.data->>'goal_id' = v_goal.id::text OR nq.data->>'target_id' = v_goal.id::text)
                          AND nq.created_at >= v_now - INTERVAL '18 hours'
                    ) AND NOT EXISTS (
                        SELECT 1 FROM public.notifications n
                        WHERE n.type = 'long_goal_overdue'
                          AND (n.notification_info->'data'->>'goal_id' = v_goal.id::text OR n.notification_info->'data'->>'target_id' = v_goal.id::text)
                          AND n.created_at >= v_now - INTERVAL '18 hours'
                    ) THEN
                        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                        VALUES (
                            v_goal.user_id,
                            'long_goal_overdue',
                            jsonb_build_object(
                                'goal_id', v_goal.id,
                                'missed_date', v_last_sched_date,
                                'screen', 'longGoals',
                                'target_id', v_goal.id,
                                'title', v_goal.title
                            ),
                            NOW() + INTERVAL '12 hours'
                        );
                        v_count := v_count + 1;
                    END IF;

                    UPDATE public.long_goals
                    SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object(v_overdue_key, true)
                    WHERE id = v_goal.id;
                END IF;
            END IF;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('overdue_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 7. long_goal_status (final, at 7:00 PM user local time on endDate)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_status()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_tz TEXT;
    v_local_today DATE;
    v_end_d DATE;
    v_seven_pm TIMESTAMPTZ;
    v_final_calc JSONB;
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, timeline, indicators, COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.long_goals
        WHERE COALESCE(timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}'
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'status_7pm_notified')
    LOOP
        v_tz := internal.fn_get_user_tz(v_goal.user_id);
        v_local_today := (v_now AT TIME ZONE v_tz)::DATE;
        v_end_d := (SUBSTRING(v_goal.timeline->>'end_date' FROM 1 FOR 10))::DATE;
        IF v_end_d != v_local_today THEN CONTINUE; END IF;

        v_seven_pm := (v_local_today + '19:00:00'::time)::TIMESTAMP AT TIME ZONE v_tz;
        IF v_seven_pm IS NOT NULL AND v_now >= v_seven_pm AND v_now < v_seven_pm + INTERVAL '15 minutes' THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'long_goal_status'
                  AND (nq.data->>'goal_id' = v_goal.id::text OR nq.data->>'target_id' = v_goal.id::text)
                  AND nq.created_at >= v_now - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'long_goal_status'
                  AND (n.notification_info->'data'->>'goal_id' = v_goal.id::text OR n.notification_info->'data'->>'target_id' = v_goal.id::text)
                  AND n.created_at >= v_now - INTERVAL '1 day'
            ) THEN
                v_final_calc := jsonb_build_object(
                    'final_progress', COALESCE(
                        NULLIF(TRIM(v_goal.metadata->'overall_stats'->>'total_progress'), ''),
                        NULLIF(TRIM(v_goal.indicators->>'progress_percentage'), ''),
                        '0'
                    ),
                    'time_taken', COALESCE(
                        NULLIF(TRIM(v_goal.metadata->'overall_stats'->>'total_hours_spent'), ''),
                        NULLIF(TRIM(v_goal.timeline->>'total_time_spent'), ''),
                        '0'
                    )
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
                v_count := v_count + 1;
            END IF;

            UPDATE public.long_goals
            SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('status_7pm_notified', true)
            WHERE id = v_goal.id;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('status_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 8. long_goal_week_complete (when every scheduled day in the current week is completed)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_week_complete()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_goal RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_tz TEXT;
    v_local_today DATE;
    v_week_start DATE;
    v_week_label TEXT;
    v_scheduled_days INT := 0;
    v_completed_days INT := 0;
    v_day DATE;
    v_start_d DATE;
    v_end_d DATE;
BEGIN
    FOR v_goal IN
        SELECT id, user_id, title, timeline, feedback, COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.long_goals
        WHERE LOWER(COALESCE(indicators->>'status', '')) IN ('active', 'inprogress', 'in_progress')
    LOOP
        v_tz := internal.fn_get_user_tz(v_goal.user_id);
        v_local_today := (v_now AT TIME ZONE v_tz)::DATE;
        v_week_start := v_local_today - (EXTRACT(ISODOW FROM v_local_today)::INT - 1);
        v_week_label := 'week_complete_' || TO_CHAR(v_week_start, 'YYYY_MM_DD');

        IF v_goal.metadata ? v_week_label THEN
            CONTINUE;
        END IF;

        v_start_d := CASE
            WHEN COALESCE(v_goal.timeline->>'start_date', '') ~ '^\d{4}-\d{2}-\d{2}'
            THEN (SUBSTRING(v_goal.timeline->>'start_date' FROM 1 FOR 10))::DATE
            ELSE v_week_start
        END;
        v_end_d := CASE
            WHEN COALESCE(v_goal.timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}'
            THEN (SUBSTRING(v_goal.timeline->>'end_date' FROM 1 FOR 10))::DATE
            ELSE v_week_start + 6
        END;

        v_scheduled_days := 0;
        v_completed_days := 0;

        FOR v_day IN SELECT generate_series(GREATEST(v_week_start, v_start_d), LEAST(v_week_start + 6, v_end_d), '1 day'::interval)::DATE
        LOOP
            IF LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_day, 'dy'))) || '%'
               OR LOWER(COALESCE(v_goal.timeline->>'working_days', '')) LIKE '%' || TRIM(LOWER(TO_CHAR(v_day, 'day'))) || '%' THEN
                v_scheduled_days := v_scheduled_days + 1;

                IF v_day <= v_local_today AND EXISTS (
                    SELECT 1
                    FROM jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(v_goal.feedback->'weekly_logs') = 'array' THEN v_goal.feedback->'weekly_logs'
                            WHEN jsonb_typeof(v_goal.feedback) = 'object' AND jsonb_typeof(v_goal.feedback->'weekly_logs'->'items') = 'array' THEN v_goal.feedback->'weekly_logs'->'items'
                            WHEN jsonb_typeof(v_goal.feedback) = 'array' THEN v_goal.feedback
                            ELSE '[]'::jsonb
                        END
                    ) week_log
                    CROSS JOIN jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(week_log->'daily_feedbacks') = 'array' THEN week_log->'daily_feedbacks'
                            WHEN jsonb_typeof(week_log->'daily_feedback') = 'object' AND jsonb_typeof(week_log->'daily_feedback'->'items') = 'array' THEN week_log->'daily_feedback'->'items'
                            WHEN jsonb_typeof(week_log->'daily_feedback') = 'array' THEN week_log->'daily_feedback'
                            ELSE '[]'::jsonb
                        END
                    ) df
                    WHERE COALESCE(NULLIF(df->>'feedback_date', ''), NULLIF(df->>'scheduled_date', ''), NULLIF(df->>'feedback_day', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
                      AND (SUBSTRING(COALESCE(NULLIF(df->>'feedback_date', ''), NULLIF(df->>'scheduled_date', ''), NULLIF(df->>'feedback_day', '')) FROM 1 FOR 10))::DATE = v_day
                      AND (
                          COALESCE((df->'metrics'->>'is_complete')::boolean, false) = true
                          OR COALESCE((df->'daily_progress'->>'is_complete')::boolean, false) = true
                      )
                ) THEN
                    v_completed_days := v_completed_days + 1;
                END IF;
            END IF;
        END LOOP;

        IF v_scheduled_days > 0 AND v_completed_days = v_scheduled_days THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'long_goal_week_complete'
                  AND (nq.data->>'goal_id' = v_goal.id::text OR nq.data->>'target_id' = v_goal.id::text)
                  AND nq.data->>'week_start' = v_week_start::text
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'long_goal_week_complete'
                  AND (n.notification_info->'data'->>'goal_id' = v_goal.id::text OR n.notification_info->'data'->>'target_id' = v_goal.id::text)
                  AND n.notification_info->'data'->>'week_start' = v_week_start::text
            ) THEN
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
                v_count := v_count + 1;
            END IF;

            UPDATE public.long_goals
            SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object(v_week_label, true)
            WHERE id = v_goal.id;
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
    RAISE NOTICE '🛡️ Long Goal Notifications: pure-event triggers with canonical JSONB paths and queue+inbox dedup';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ long goal notifications engine ready';
END $$;
