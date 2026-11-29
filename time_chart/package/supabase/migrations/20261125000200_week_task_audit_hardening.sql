-- ============================================================
-- Migration: Week Task Audit & Hardening (Safe, Idempotent, Additive)
-- Date: 2026-11-25
-- Purpose:
--   1. Tighten `weekly_tasks_shared_read` RLS to require matching `source_type = 'weekly_task'`
--      and non-private visibility, plus update `weekly_tasks_select_shared` for
--      `is_shared` + `share_analytics.shared_with_users` (preserving legacy `is_share`/`posted`).
--   2. Harden active weekly sprint index & billing guard (`BEFORE INSERT OR UPDATE`,
--      excluding `'completed', 'cancelled', 'missed', 'failed'`), plus sync
--      `internal.trg_notify_weekly_task_limit()`.
--   3. Fix `weekly_task_notifications.sql` engines:
--      - Case-insensitive `'inProgress'`/`'active'` in `fn_notify_weekly_task_feedback()`
--        with user-timezone, date-range, working-days, daily slot window & completion guards.
--      - Snake_case `'end_time'` + camelCase `'endTime'` + user-timezone in `fn_notify_weekly_task_status()`.
--      - User-timezone + safe regex date/time parsing across reminders & deadlines.
--   4. Align `internal.calc_today`, `internal.calc_active_items`, and
--      `public.fn_check_streak_progress` with canonical Dart `weekly_tasks` JSONB paths
--      via backward-compatible COALESCE fallbacks.
-- Notes:
--   - Zero tables, columns, or functions dropped; zero user data modified.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. Index & Hardened RLS Policies on public.weekly_tasks
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_is_shared
    ON public.weekly_tasks((share_info->>'is_shared'));

DO $$
BEGIN
    DROP POLICY IF EXISTS "weekly_tasks_select_own" ON public.weekly_tasks;
    CREATE POLICY "weekly_tasks_select_own" ON public.weekly_tasks
        FOR SELECT USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "weekly_tasks_insert_own" ON public.weekly_tasks;
    CREATE POLICY "weekly_tasks_insert_own" ON public.weekly_tasks
        FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "weekly_tasks_update_own" ON public.weekly_tasks;
    CREATE POLICY "weekly_tasks_update_own" ON public.weekly_tasks
        FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "weekly_tasks_delete_own" ON public.weekly_tasks;
    CREATE POLICY "weekly_tasks_delete_own" ON public.weekly_tasks
        FOR DELETE USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "weekly_tasks_shared_read" ON public.weekly_tasks;
    CREATE POLICY "weekly_tasks_shared_read" ON public.weekly_tasks
        FOR SELECT USING (
            EXISTS (
                SELECT 1
                FROM public.posts p
                WHERE p.source_id = weekly_tasks.id
                  AND p.source_type = 'weekly_task'
                  AND COALESCE(p.visibility, 'public') IN ('public', 'followers')
            )
            OR internal.is_shared_in_my_chats(id, 'weekly_task')
        );

    DROP POLICY IF EXISTS "weekly_tasks_select_shared" ON public.weekly_tasks;
    CREATE POLICY "weekly_tasks_select_shared" ON public.weekly_tasks
        FOR SELECT USING (
            (
                share_info->>'is_shared' = 'true'
                AND EXISTS (
                    SELECT 1
                    FROM jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(share_info->'share_analytics'->'shared_with_users') = 'array'
                            THEN share_info->'share_analytics'->'shared_with_users'
                            ELSE '[]'::jsonb
                        END
                    ) AS recipient
                    WHERE recipient->>'user_id' = auth.uid()::text
                )
            )
            OR (
                share_info->>'is_share' = 'true'
                AND share_info->'posted'->>'with_id' = auth.uid()::text
            )
        );
END $$;

-- ============================================================
-- 2. Harden Weekly Task Billing Guard (INSERT + Reactivation UPDATE)
-- ============================================================
DROP INDEX IF EXISTS public.idx_weekly_tasks_user_active;
CREATE INDEX IF NOT EXISTS idx_weekly_tasks_user_active
    ON public.weekly_tasks(user_id)
    WHERE (indicators->>'status' NOT IN ('completed', 'cancelled', 'missed', 'failed') OR indicators->>'status' IS NULL);

CREATE OR REPLACE FUNCTION internal.fn_guard_weekly_task_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT;
    v_active_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    IF COALESCE(NEW.indicators->>'status', '') IN ('completed', 'cancelled', 'missed', 'failed') THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE'
       AND COALESCE(OLD.indicators->>'status', '') NOT IN ('completed', 'cancelled', 'missed', 'failed')
       AND OLD.user_id IS NOT DISTINCT FROM NEW.user_id THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    SELECT COUNT(*) INTO v_active_count
    FROM public.weekly_tasks
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'missed', 'failed')
      AND (
          timeline->>'end_date' IS NULL
          OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}')
          OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE
      );

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 active weekly task. Upgrade to Pro to run up to 3 weekly sprints, or Ultimate for unlimited.';
    ELSIF v_tier = 'pro' AND v_active_count >= 3 THEN
        RAISE EXCEPTION 'Pro plan allows up to 3 active weekly tasks. Upgrade to Ultimate for unlimited weekly planning.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_weekly_task_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_weekly_task_billing() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_guard_weekly_task_billing ON public.weekly_tasks;
CREATE TRIGGER trg_guard_weekly_task_billing
    BEFORE INSERT OR UPDATE ON public.weekly_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_weekly_task_billing();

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
      AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'missed', 'failed');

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

-- ============================================================
-- 3. Harden Weekly Task Notification Engines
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

        IF v_local_today < v_start_d OR v_local_today > v_end_d THEN
            CONTINUE;
        END IF;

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

CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_feedback()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_deadlines()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_status()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

CREATE OR REPLACE FUNCTION internal.fn_notify_weekly_task_completion()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

REVOKE EXECUTE ON FUNCTION internal.fn_process_weekly_task_reminders() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_feedback() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_deadlines() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_status() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekly_task_completion() FROM public, anon, authenticated;

-- ============================================================
-- 4. Analytics & Streak Progress Alignment for weekly_tasks
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_check_streak_progress()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_username TEXT;
    v_display_name TEXT;
    v_day_tasks_count INT := 0;
    v_weekly_days_count INT := 0;
    v_goals_count INT := 0;
    v_already_claimed BOOLEAN := FALSE;
    v_last_claimed_at TIMESTAMPTZ;
    v_is_eligible BOOLEAN := FALSE;
    v_claimed_count INT := 0;
    v_streak_start TIMESTAMPTZ := NOW() - INTERVAL '7 days';
    v_streak_end TIMESTAMPTZ := NOW();
    v_streak_row RECORD;
    v_meta JSONB;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Authentication required');
    END IF;

    SELECT username, display_name
    INTO v_username, v_display_name
    FROM public.user_profiles
    WHERE user_id = v_user_id
    LIMIT 1;

    SELECT * INTO v_streak_row
    FROM public.user_gamified_rewards
    WHERE user_id = v_user_id AND pro_type = '7-Day Streak Reward';

    IF v_streak_row.id IS NOT NULL THEN
        v_claimed_count := COALESCE((v_streak_row.metadata->>'claimed_count')::int, 0);
    END IF;

    SELECT created_at INTO v_last_claimed_at
    FROM public.payment_transactions
    WHERE user_id = v_user_id
      AND plan_id = 'streak_7d'
      AND status = 'success'
    ORDER BY created_at DESC
    LIMIT 1;

    IF v_last_claimed_at IS NOT NULL AND v_last_claimed_at > (NOW() - INTERVAL '15 days') THEN
        v_already_claimed := TRUE;
    END IF;

    SELECT COUNT(*) INTO v_day_tasks_count
    FROM public.day_tasks
    WHERE user_id = v_user_id
      AND (
          COALESCE(indicators->>'status', '') = 'completed'
          OR COALESCE((metadata->>'is_complete')::boolean, false) = TRUE
      )
      AND (
          COALESCE((metadata->>'ai_verified')::boolean, false) = TRUE
          OR metadata->'ai_proof' IS NOT NULL
          OR metadata->'insights' IS NOT NULL
          OR metadata->'breakdown' IS NOT NULL
      )
      AND created_at >= (NOW() - INTERVAL '7 days');

    IF v_day_tasks_count > 7 THEN
        v_day_tasks_count := 7;
    END IF;

    SELECT COUNT(*) INTO v_weekly_days_count
    FROM public.weekly_tasks
    WHERE user_id = v_user_id
      AND (
          LOWER(COALESCE(indicators->>'status', '')) = 'completed'
          OR COALESCE((metadata->>'completed_days')::int, NULLIF(weekly_info->>'completed_days', '')::int, 0) >= 5
          OR (jsonb_typeof(weekly_info->'days') = 'array' AND jsonb_array_length(weekly_info->'days') >= 5)
      )
      AND (
          COALESCE((metadata->>'ai_verified')::boolean, false) = TRUE
          OR metadata->'task_insights' IS NOT NULL
          OR metadata->'insights' IS NOT NULL
          OR EXISTS (
              SELECT 1
              FROM jsonb_array_elements(
                  CASE
                      WHEN jsonb_typeof(feedback->'daily_progress_list'->'daily_feedbacks') = 'array'
                      THEN feedback->'daily_progress_list'->'daily_feedbacks'
                      ELSE '[]'::jsonb
                  END
              ) df
              WHERE COALESCE(df->'metrics'->>'submission_quality', '') NOT IN ('', 'insufficient', 'verified:fail')
          )
      )
      AND updated_at >= (NOW() - INTERVAL '7 days');

    IF v_weekly_days_count > 5 THEN
        v_weekly_days_count := 5;
    END IF;

    SELECT COUNT(*) INTO v_goals_count
    FROM (
        SELECT id FROM public.long_goals
        WHERE user_id = v_user_id
          AND (
              COALESCE(jsonb_array_length(weekly_info->'checklist'), 0) >= 3
              OR COALESCE(jsonb_array_length(metadata->'checklist'), 0) >= 3
              OR COALESCE((indicators->>'status'), '') = 'completed'
          )
        UNION
        SELECT id FROM public.bucket_models
        WHERE user_id = v_user_id
          AND jsonb_array_length(
              CASE
                  WHEN jsonb_typeof(checklist) = 'object' AND checklist ? 'items' THEN checklist->'items'
                  WHEN jsonb_typeof(checklist) = 'array' THEN checklist
                  ELSE '[]'::jsonb
              END
          ) >= 3
          AND EXISTS (
              SELECT 1
              FROM jsonb_array_elements(
                  CASE
                      WHEN jsonb_typeof(checklist) = 'object' AND checklist ? 'items' THEN checklist->'items'
                      WHEN jsonb_typeof(checklist) = 'array' THEN checklist
                      ELSE '[]'::jsonb
                  END
              ) elem
              WHERE COALESCE((elem->>'done')::boolean, false) = TRUE
                 OR COALESCE((elem->>'is_completed')::boolean, false) = TRUE
                 OR COALESCE((elem->>'ai_verified')::boolean, false) = TRUE
          )
    ) active_goals;

    IF v_goals_count > 1 THEN
        v_goals_count := 1;
    END IF;

    IF v_day_tasks_count >= 7 AND v_weekly_days_count >= 5 AND v_goals_count >= 1 AND NOT v_already_claimed THEN
        v_is_eligible := TRUE;
    END IF;

    v_meta := jsonb_build_object(
        'success', true,
        'user_id', v_user_id,
        'username', COALESCE(v_username, 'user'),
        'display_name', COALESCE(v_display_name, 'Time Chart User'),
        'day_tasks_completed', v_day_tasks_count,
        'day_tasks_target', 7,
        'weekly_days_completed', v_weekly_days_count,
        'weekly_days_target', 5,
        'goals_completed', v_goals_count,
        'goals_target', 1,
        'is_eligible', v_is_eligible,
        'streak_start', v_streak_start,
        'streak_end', v_streak_end,
        'claimed_count', v_claimed_count,
        'already_claimed', v_already_claimed,
        'last_claimed_at', v_last_claimed_at
    );

    INSERT INTO public.user_gamified_rewards (
        user_id,
        pro_type,
        pro_status,
        reward_duration_days,
        metadata
    ) VALUES (
        v_user_id,
        '7-Day Streak Reward',
        CASE WHEN v_is_eligible THEN 'completed' ELSE 'pending' END,
        15,
        v_meta
    )
    ON CONFLICT (user_id, pro_type)
    DO UPDATE SET
        pro_status = CASE WHEN v_is_eligible THEN 'completed' ELSE 'pending' END,
        metadata = v_meta,
        updated_at = NOW();

    RETURN v_meta;
END;
$$;

REVOKE ALL ON FUNCTION public.fn_check_streak_progress() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_check_streak_progress() TO authenticated;

CREATE OR REPLACE FUNCTION internal.calc_today(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_today_name        TEXT;
    v_today_name_short  TEXT;
    v_diary             JSONB;
    v_buckets           JSONB;
    v_day_tasks         JSONB;
    v_week_tasks        JSONB;
    v_long_goals        JSONB;
    v_summary           JSONB;
    v_total_scheduled   INT   := 0;
    v_completed         INT   := 0;
    v_in_progress       INT   := 0;
    v_not_completed     INT   := 0;
    v_points_earned     INT   := 0;
    v_day_rating        FLOAT := 0;
BEGIN
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid() AND owner_id = p_user_id AND access_status = 'active'
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    v_today_name       := TRIM(LOWER(TO_CHAR(CURRENT_DATE, 'Day')));
    v_today_name_short := LEFT(v_today_name, 3);

    SELECT CASE WHEN COUNT(*) > 0 THEN
        jsonb_build_object(
            'has_entry',   true,
            'id',          MAX(id::TEXT),
            'title',       MAX(title),
            'created_at',  MAX(created_at::TEXT),
            'mood_label',  MAX(mood->>'label'),
            'word_count',  MAX(COALESCE((metadata->>'word_count')::int, 0)),
            'mood_rating', MAX(COALESCE((mood->>'rating')::int, 0)),
            'points_earned', MAX(COALESCE((metadata->>'points_earned')::int, 0))
        )
    ELSE
        jsonb_build_object(
            'has_entry',   false,
            'id',          null,
            'title',       null,
            'created_at',  null,
            'mood_label',  '',
            'word_count',  0,
            'mood_rating', 0
        )
    END
    INTO v_diary FROM public.diary_entries
    WHERE user_id = p_user_id AND entry_date = CURRENT_DATE;

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            bm.id,
        'title',         bm.title,
        'checklist_task', cl_item->>'task',
        'status',        CASE WHEN (bm.timeline->>'complete_date') IS NOT NULL
                              THEN 'completed' ELSE 'inProgress' END,
        'priority',      COALESCE(bm.metadata->>'priority', 'medium'),
        'points',        COALESCE((cl_item->>'points')::int, 0),
        'progress',      COALESCE((bm.metadata->>'progress')::numeric::int, (bm.metadata->>'average_progress')::numeric::int, 0),
        'reward',        CASE
                            WHEN (COALESCE(bm.metadata->'weekly_reward'->>'earned', bm.metadata->'reward_package'->>'earned'))::boolean = true
                            THEN COALESCE(
                                bm.metadata->'weekly_reward'->>'tagName',
                                bm.metadata->'weekly_reward'->>'tag_name',
                                bm.metadata->'reward_package'->>'tagName',
                                bm.metadata->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'done_time',     cl_item->>'date'
    )), '[]'::jsonb)
    INTO v_buckets
    FROM public.bucket_models bm,
         jsonb_array_elements(
            CASE
                WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                ELSE '[]'::jsonb
            END
         ) AS cl_item
    WHERE bm.user_id = p_user_id
      AND (cl_item->>'done')::boolean = true
      AND (cl_item->>'date')::date = CURRENT_DATE;

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         about_task->>'task_name',
        'priority',      COALESCE(indicators->>'priority', 'medium'),
        'status',        COALESCE(indicators->>'status', 'pending'),
        'category_type', COALESCE(category_type, ''),
        'points',        COALESCE((metadata->>'points_earned')::int, 0),
        'progress',      COALESCE((metadata->>'progress')::int, 0),
        'penalty',       CASE
                            WHEN jsonb_typeof(metadata->'penalty') = 'object'
                                 AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'penalty'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'penalty'->>'reason', 'Penalty applied'))
                            WHEN jsonb_typeof(metadata->'penalty') = 'number'
                                 AND (metadata->>'penalty')::numeric > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->>'penalty')::int,
                                'reason', COALESCE(metadata->>'penalty_reason', 'Penalty applied'))
                            ELSE NULL END,
        'reward',        CASE
                            WHEN (metadata->'reward_package'->>'earned')::boolean = true
                            THEN COALESCE(
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'is_complete',   COALESCE((metadata->>'is_complete')::boolean, false),
        'time_start',    timeline->>'starting_time',
        'time_end',      timeline->>'ending_time'
    ) ORDER BY timeline->>'starting_time'), '[]'::jsonb)
    INTO v_day_tasks FROM public.day_tasks
    WHERE user_id = p_user_id
      AND (timeline->>'task_date')::date = CURRENT_DATE;

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         about_task->>'task_name',
        'priority',      COALESCE(indicators->>'priority', 'medium'),
        'status',        COALESCE(indicators->>'status', 'pending'),
        'category_type', COALESCE(category_type, ''),
        'points',        COALESCE((metadata->>'points_earned')::int, 0),
        'progress',      COALESCE((metadata->>'progress')::int, 0),
        'penalty',       CASE
                            WHEN jsonb_typeof(metadata->'penalty') = 'object'
                                 AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'penalty'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'penalty'->>'reason', 'Weekly task penalty'))
                            WHEN COALESCE((metadata->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->>'penalty_points')::numeric::int,
                                'reason', 'Weekly task penalty')
                            ELSE NULL END,
        'reward',        CASE
                            WHEN (metadata->'reward_package'->>'earned')::boolean = true
                            THEN COALESCE(
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'is_complete',   (
                            COALESCE(indicators->>'status', '') = 'completed'
                            OR EXISTS (
                                SELECT 1 FROM jsonb_array_elements(
                                    CASE
                                        WHEN jsonb_typeof(feedback->'daily_progress_list'->'daily_feedbacks') = 'array' THEN feedback->'daily_progress_list'->'daily_feedbacks'
                                        WHEN jsonb_typeof(feedback->'daily_progress_list'->'items') = 'array' THEN feedback->'daily_progress_list'->'items'
                                        WHEN jsonb_typeof(feedback) = 'array' THEN feedback
                                        ELSE '[]'::jsonb
                                    END
                                ) f
                                WHERE LOWER(COALESCE(f->>'day_of_week', f->>'day_name', '')) = LOWER(v_today_name)
                                AND (
                                    COALESCE((f->'metrics'->>'is_complete')::boolean, false) = true
                                    OR COALESCE((f->'daily_progress'->>'is_complete')::boolean, false) = true
                                )
                            )
                         ),
        'time_start',    COALESCE(timeline->'daily_time_slot'->>'start_time', timeline->'daily_time_slot'->>'startTime', timeline->>'starting_time'),
        'time_end',      COALESCE(timeline->'daily_time_slot'->>'end_time', timeline->'daily_time_slot'->>'endTime', timeline->>'ending_time')
    )), '[]'::jsonb)
    INTO v_week_tasks FROM public.weekly_tasks
    WHERE user_id = p_user_id
      AND (
          LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || v_today_name_short || '%'
          OR LOWER(COALESCE(timeline->>'task_days', '')) LIKE '%' || v_today_name_short || '%'
      )
      AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'onHold')
      AND (
          COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) IS NULL
          OR NOT (COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) ~ '^\d{4}-\d{2}-\d{2}')
          OR (SUBSTRING(COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) FROM 1 FOR 10))::date >= CURRENT_DATE
      );

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         title,
        'priority',      COALESCE(indicators->>'priority', 'medium'),
        'status',        COALESCE(indicators->>'status', 'pending'),
        'category_type', COALESCE(category_type, ''),
        'points',        COALESCE((metadata->'overall_stats'->>'total_points_earned')::int, 0),
        'progress',      COALESCE((metadata->'overall_stats'->>'total_progress')::numeric::int, 0),
        'penalty',       CASE
                            WHEN jsonb_typeof(metadata->'overall_stats'->'total_penalty_points') = 'object'
                                 AND COALESCE((metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'overall_stats'->'total_penalty_points'->>'reason', 'Long goal penalty'))
                            ELSE NULL END,
        'reward',        CASE
                            WHEN (metadata->'rewards_summary'->'reward_package'->>'earned')::boolean = true
                            THEN COALESCE(
                                metadata->'rewards_summary'->'reward_package'->>'tagName',
                                metadata->'rewards_summary'->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'is_complete',   (
                            COALESCE(indicators->>'status', '') = 'completed'
                            OR EXISTS (
                                SELECT 1
                                FROM jsonb_array_elements(
                                    CASE
                                        WHEN jsonb_typeof(weekly_info) = 'object' AND weekly_info ? 'weekly_logs' THEN weekly_info->'weekly_logs'->'items'
                                        WHEN jsonb_typeof(weekly_info) = 'array' THEN weekly_info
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
                                WHERE (df->>'feedback_day')::date = CURRENT_DATE
                                  AND (df->'daily_progress'->>'is_complete')::boolean = true
                            )
                         ),
        'time_start',    timeline->'work_schedule'->'preferred_time_slot'->>'starting_time',
        'time_end',      timeline->'work_schedule'->'preferred_time_slot'->>'ending_time'
    )), '[]'::jsonb)
    INTO v_long_goals FROM public.long_goals
    WHERE user_id = p_user_id
      AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'onHold')
      AND (
          LOWER(timeline->'work_schedule'->>'work_days') LIKE '%' || v_today_name_short || '%'
          OR LOWER(COALESCE(timeline->'work_schedule'->>'days', '')) LIKE '%' || v_today_name_short || '%'
      );

    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE status_val IN ('completed')),
        COUNT(*) FILTER (WHERE status_val = 'inProgress'),
        COALESCE(SUM(pts_val), 0),
        COALESCE(AVG(rating_val), 0)
    INTO v_total_scheduled, v_completed, v_in_progress, v_points_earned, v_day_rating
    FROM (
        SELECT
            COALESCE(indicators->>'status', 'pending') AS status_val,
            COALESCE((metadata->>'points_earned')::numeric, 0) AS pts_val,
            COALESCE((metadata->>'rating')::float, 0) AS rating_val
        FROM public.day_tasks
        WHERE user_id = p_user_id
          AND (timeline->>'task_date')::date = CURRENT_DATE

        UNION ALL

        SELECT
            CASE
                WHEN (indicators->>'status') = 'completed' THEN 'completed'
                WHEN EXISTS (
                    SELECT 1 FROM jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(feedback->'daily_progress_list'->'daily_feedbacks') = 'array' THEN feedback->'daily_progress_list'->'daily_feedbacks'
                            WHEN jsonb_typeof(feedback->'daily_progress_list'->'items') = 'array' THEN feedback->'daily_progress_list'->'items'
                            WHEN jsonb_typeof(feedback) = 'array' THEN feedback
                            ELSE '[]'::jsonb
                        END
                    ) f
                    WHERE LOWER(COALESCE(f->>'day_of_week', f->>'day_name', '')) = LOWER(v_today_name)
                    AND (
                        COALESCE((f->'metrics'->>'is_complete')::boolean, false) = true
                        OR COALESCE((f->'daily_progress'->>'is_complete')::boolean, false) = true
                    )
                ) THEN 'completed'
                ELSE COALESCE(indicators->>'status', 'pending')
            END AS status_val,
            COALESCE((metadata->>'points_earned')::numeric, 0) AS pts_val,
            COALESCE((metadata->>'rating')::float, 0) AS rating_val
        FROM public.weekly_tasks
        WHERE user_id = p_user_id
          AND (
              LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || v_today_name_short || '%'
              OR LOWER(COALESCE(timeline->>'task_days', '')) LIKE '%' || v_today_name_short || '%'
          )
          AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'onHold')
          AND (
              COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) IS NULL
              OR NOT (COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) ~ '^\d{4}-\d{2}-\d{2}')
              OR (SUBSTRING(COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) FROM 1 FOR 10))::date >= CURRENT_DATE
          )

        UNION ALL

        SELECT
            CASE
                WHEN (indicators->>'status') = 'completed' THEN 'completed'
                WHEN EXISTS (
                    SELECT 1
                    FROM jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(weekly_info) = 'object' AND weekly_info ? 'weekly_logs' THEN weekly_info->'weekly_logs'->'items'
                            WHEN jsonb_typeof(weekly_info) = 'array' THEN weekly_info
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
                    WHERE (df->>'feedback_day')::date = CURRENT_DATE
                      AND (df->'daily_progress'->>'is_complete')::boolean = true
                ) THEN 'completed'
                ELSE COALESCE(indicators->>'status', 'pending')
            END AS status_val,
            COALESCE((metadata->'overall_stats'->>'total_points_earned')::numeric, 0) AS pts_val,
            COALESCE((metadata->'overall_stats'->>'average_rating')::float, 0) AS rating_val
        FROM public.long_goals
        WHERE user_id = p_user_id
          AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'onHold')
          AND (
              LOWER(timeline->'work_schedule'->>'work_days') LIKE '%' || v_today_name_short || '%'
              OR LOWER(COALESCE(timeline->'work_schedule'->>'days', '')) LIKE '%' || v_today_name_short || '%'
          )

        UNION ALL

        SELECT
            'completed' AS status_val,
            COALESCE((cl_item->>'points')::numeric, 0) AS pts_val,
            COALESCE((bm.metadata->>'rating')::float, (bm.metadata->>'average_rating')::float, 0) AS rating_val
        FROM public.bucket_models bm,
             jsonb_array_elements(
                CASE
                    WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                    WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                    ELSE '[]'::jsonb
                END
             ) AS cl_item
        WHERE bm.user_id = p_user_id
          AND (cl_item->>'done')::boolean = true
          AND (cl_item->>'date')::date = CURRENT_DATE
    ) today_all;

    v_not_completed := GREATEST(v_total_scheduled - v_completed, 0);

    RETURN jsonb_build_object(
        'date',                 CURRENT_DATE,
        'day_name',             INITCAP(v_today_name),
        'diary_entry',          COALESCE(v_diary, jsonb_build_object(
                                    'has_entry', false, 'mood_label', '',
                                    'word_count', 0,   'mood_rating', 0)),
        'buckets_entry',        COALESCE(v_buckets,    '[]'::jsonb),
        'day_tasks',            COALESCE(v_day_tasks,  '[]'::jsonb),
        'week_tasks_due_today', COALESCE(v_week_tasks, '[]'::jsonb),
        'long_goals_due_today', COALESCE(v_long_goals, '[]'::jsonb),
        'summary', jsonb_build_object(
            'total_scheduled_task', v_total_scheduled,
            'not_completed',        v_not_completed,
            'completed',            v_completed,
            'in_progress',          v_in_progress,
            'points_earned',        v_points_earned,
            'day_rating',           ROUND(v_day_rating::numeric, 1)
        )
    );
END;
$$;

CREATE OR REPLACE FUNCTION internal.calc_active_items(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_day_tasks  JSONB;
    v_buckets    JSONB;
    v_long_goals JSONB;
    v_week_tasks JSONB;
BEGIN
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',          id,
        'title',       about_task->>'task_name',
        'status',      COALESCE(indicators->>'status', 'pending'),
        'priority',    COALESCE(indicators->>'priority', 'medium'),
        'points',      COALESCE((metadata->>'points_earned')::int, 0),
        'progress',    COALESCE((metadata->>'progress')::int, 0),
        'penalty',     CASE
                          WHEN jsonb_typeof(metadata->'penalty') = 'object'
                               AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                          THEN jsonb_build_object(
                              'penalty_points', (metadata->'penalty'->>'penalty_points')::int,
                              'reason', COALESCE(metadata->'penalty'->>'reason', 'Penalty applied'))
                          WHEN jsonb_typeof(metadata->'penalty') = 'number'
                               AND (metadata->>'penalty')::numeric > 0
                          THEN jsonb_build_object(
                              'penalty_points', (metadata->>'penalty')::int,
                              'reason', COALESCE(metadata->>'penalty_reason', 'Penalty applied'))
                          ELSE NULL END,
        'reward',      CASE
                          WHEN (metadata->'reward_package'->>'earned')::boolean = true
                          THEN COALESCE(
                              metadata->'reward_package'->>'tagName',
                              metadata->'reward_package'->>'tag_name')
                          ELSE NULL END,
        'time_start',  timeline->>'starting_time',
        'time_end',    timeline->>'ending_time',
        'is_complete', false
    ) ORDER BY NULLIF(timeline->>'task_date','')::date ASC,
               timeline->>'starting_time' ASC), '[]'::jsonb)
    INTO v_day_tasks FROM public.day_tasks
    WHERE user_id = p_user_id
      AND COALESCE((metadata->>'is_complete')::boolean, false) = false
      AND COALESCE(indicators->>'status', '')
          NOT IN ('completed', 'cancelled', 'skipped');

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         title,
        'status',        'inProgress',
        'priority',      COALESCE(metadata->>'priority', 'medium'),
        'points',        COALESCE((metadata->>'points_earned')::numeric::int, (metadata->>'net_total_points')::numeric::int, (metadata->>'total_points_earned')::numeric::int, 0),
        'progress',      COALESCE((metadata->>'progress')::numeric::int, (metadata->>'average_progress')::numeric::int, 0),
        'penalty',       NULL,
        'reward',        CASE
                            WHEN (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
                            THEN COALESCE(
                                metadata->'weekly_reward'->>'tagName',
                                metadata->'weekly_reward'->>'tag_name',
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'statinge_date', timeline->>'start_date',
        'endinge_date',  timeline->>'due_date',
        'is_overdue',    CASE
                            WHEN (timeline->>'due_date') IS NOT NULL
                             AND LENGTH(timeline->>'due_date') > 0
                             AND (timeline->>'due_date')::timestamptz < NOW()
                            THEN true ELSE false END
    )), '[]'::jsonb)
    INTO v_buckets FROM public.bucket_models
    WHERE user_id = p_user_id
      AND (timeline->>'complete_date') IS NULL;

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         title,
        'status',        COALESCE(indicators->>'status', 'pending'),
        'priority',      COALESCE(indicators->>'priority', 'medium'),
        'points',        COALESCE((metadata->'overall_stats'->>'total_points_earned')::int, 0),
        'progress',      COALESCE((metadata->'overall_stats'->>'total_progress')::numeric::int, 0),
        'penalty',       CASE
                            WHEN jsonb_typeof(metadata->'overall_stats'->'total_penalty_points') = 'object'
                                 AND COALESCE((metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'overall_stats'->'total_penalty_points'->>'reason', 'Long goal penalty'))
                            WHEN jsonb_typeof(metadata->'overall_stats'->'total_penalty_points') = 'number'
                                 AND (metadata->'overall_stats'->>'total_penalty_points')::numeric > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'overall_stats'->>'total_penalty_points')::int,
                                'reason', 'Long goal penalty')
                            ELSE NULL END,
        'reward',        CASE
                            WHEN (metadata->'rewards_summary'->'reward_package'->>'earned')::boolean = true
                            THEN COALESCE(
                                metadata->'rewards_summary'->'reward_package'->>'tagName',
                                metadata->'rewards_summary'->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'statinge_date', timeline->>'start_date',
        'endinge_date',  timeline->>'end_date',
        'is_overdue',    CASE
                            WHEN (timeline->>'end_date') IS NOT NULL
                             AND LENGTH(timeline->>'end_date') > 0
                             AND (timeline->>'end_date')::timestamptz < NOW()
                             AND COALESCE(indicators->>'status','') != 'completed'
                            THEN true ELSE false END
    )), '[]'::jsonb)
    INTO v_long_goals FROM public.long_goals
    WHERE user_id = p_user_id
      AND COALESCE(indicators->>'status', '') IN ('inProgress', 'pending', 'upcoming')
      AND (
          (timeline->>'end_date') IS NULL
          OR (timeline->>'end_date')::timestamptz >= NOW() - INTERVAL '7 days'
      );

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         about_task->>'task_name',
        'status',        COALESCE(indicators->>'status', 'pending'),
        'priority',      COALESCE(indicators->>'priority', 'medium'),
        'points',        COALESCE((metadata->>'points_earned')::int, 0),
        'progress',      COALESCE((metadata->>'progress')::int, 0),
        'penalty',       CASE
                            WHEN jsonb_typeof(metadata->'penalty') = 'object'
                                 AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->'penalty'->>'penalty_points')::int,
                                'reason', COALESCE(metadata->'penalty'->>'reason', 'Weekly task penalty'))
                            WHEN COALESCE((metadata->>'penalty_points')::numeric, 0) > 0
                            THEN jsonb_build_object(
                                'penalty_points', (metadata->>'penalty_points')::numeric::int,
                                'reason', 'Weekly task penalty')
                            ELSE NULL END,
        'reward',        CASE
                            WHEN (metadata->'reward_package'->>'earned')::boolean = true
                            THEN COALESCE(
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name')
                            ELSE NULL END,
        'statinge_date', COALESCE(timeline->'daily_time_slot'->>'start_time', timeline->'daily_time_slot'->>'startTime', timeline->>'starting_time'),
        'endinge_date',  COALESCE(timeline->'daily_time_slot'->>'end_time', timeline->'daily_time_slot'->>'endTime', timeline->>'ending_time'),
        'is_overdue',    false
    )), '[]'::jsonb)
    INTO v_week_tasks FROM public.weekly_tasks
    WHERE user_id = p_user_id
      AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'onHold')
      AND (
          COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) IS NULL
          OR NOT (COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) ~ '^\d{4}-\d{2}-\d{2}')
          OR (SUBSTRING(COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) FROM 1 FOR 10))::date >= CURRENT_DATE
      );

    RETURN jsonb_build_object(
        'active_day_tasks',  COALESCE(v_day_tasks,  '[]'::jsonb),
        'active_buckets',    COALESCE(v_buckets,    '[]'::jsonb),
        'active_long_goals', COALESCE(v_long_goals, '[]'::jsonb),
        'active_week_tasks', COALESCE(v_week_tasks, '[]'::jsonb)
    );
END;
$$;
