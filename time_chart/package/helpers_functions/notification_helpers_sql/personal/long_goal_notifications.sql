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
        IF v_now >= v_seven_pm AND v_now < v_seven_pm + INTERVAL '10 minutes' THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'long_goal_status'
                  AND (nq.data->>'goal_id' = v_goal.id::text OR nq.data->>'target_id' = v_goal.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'long_goal_status'
                  AND (n.notification_info->'data'->>'goal_id' = v_goal.id::text OR n.notification_info->'data'->>'target_id' = v_goal.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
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
                v_count := v_count + 1;
            END IF;

            UPDATE public.long_goals SET analysis = COALESCE(analysis, '{}'::jsonb) || jsonb_build_object('status_7pm_notified', true) WHERE id = v_goal.id;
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