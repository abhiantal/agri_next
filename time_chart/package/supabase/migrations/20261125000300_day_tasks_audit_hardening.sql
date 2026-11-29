-- ============================================================
-- Migration: Day Tasks Audit & Hardening (Safe, Idempotent, Additive)
-- Date: 2026-11-25
-- Purpose:
--   1. Tighten public.day_tasks RLS policies unconditionally (`DROP POLICY IF EXISTS`
--      + `CREATE POLICY`) so `day_tasks_shared_read` verifies `source_type = 'day_task'`
--      and non-private visibility, and `day_tasks_select_shared` supports both Dart
--      `share_analytics.shared_with_users` (non-revoked recipients) and legacy
--      `shared_with` / `is_share` payloads without unsafe boolean casts.
--   2. Harden `day_task_notifications.sql`:
--      - Add queue/inbox idempotency checks and 10-minute window in `fn_notify_day_task_feedback`.
--      - Guard `timeline->>'task_date'` regex in `fn_notify_day_task_overdue_hourly` and
--        align overdue penalty calculation (`v_hours_overdue * 5`) with Dart/docs.
--      - Align `fn_notify_day_task_status` completion check with status/feedback.
--      - Fix `trg_notify_day_task_verification_failed` to read `metadata->'penalty'->>'ai_penalty_applied'`.
--   3. Update `public.fn_check_streak_progress` to recognize `metadata->'task_insights'`.
-- Notes:
--   - Zero tables, columns, or functions dropped; zero user data modified.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. Hardened RLS Policies on public.day_tasks
-- ============================================================
ALTER TABLE public.day_tasks ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    DROP POLICY IF EXISTS "day_tasks_select_own" ON public.day_tasks;
    CREATE POLICY "day_tasks_select_own" ON public.day_tasks
        FOR SELECT USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "day_tasks_insert_own" ON public.day_tasks;
    CREATE POLICY "day_tasks_insert_own" ON public.day_tasks
        FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "day_tasks_update_own" ON public.day_tasks;
    CREATE POLICY "day_tasks_update_own" ON public.day_tasks
        FOR UPDATE
        USING (auth.uid() = user_id)
        WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "day_tasks_delete_own" ON public.day_tasks;
    CREATE POLICY "day_tasks_delete_own" ON public.day_tasks
        FOR DELETE USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "day_tasks_shared_read" ON public.day_tasks;
    CREATE POLICY "day_tasks_shared_read" ON public.day_tasks
        FOR SELECT USING (
            EXISTS (
                SELECT 1
                FROM public.posts p
                WHERE p.source_id = day_tasks.id
                  AND p.source_type = 'day_task'
                  AND COALESCE(p.visibility, 'public') IN ('public', 'followers')
            )
            OR internal.is_shared_in_my_chats(id, 'day_task')
        );

    DROP POLICY IF EXISTS "day_tasks_select_shared" ON public.day_tasks;
    CREATE POLICY "day_tasks_select_shared" ON public.day_tasks
        FOR SELECT USING (
            (
                share_info->>'is_shared' = 'true'
                AND (
                    EXISTS (
                        SELECT 1
                        FROM jsonb_array_elements(
                            CASE
                                WHEN jsonb_typeof(share_info->'share_analytics'->'shared_with_users') = 'array'
                                THEN share_info->'share_analytics'->'shared_with_users'
                                ELSE '[]'::jsonb
                            END
                        ) AS recipient
                        WHERE recipient->>'user_id' = auth.uid()::text
                          AND COALESCE((recipient->>'is_revoked')::boolean, false) = false
                    )
                    OR (
                        jsonb_typeof(share_info->'shared_with') = 'array'
                        AND share_info->'shared_with' @> to_jsonb(auth.uid()::text)
                    )
                )
            )
            OR (
                share_info->>'is_share' = 'true'
                AND share_info->'posted'->>'with_id' = auth.uid()::text
            )
        );
END $$;

-- ============================================================
-- 2. Harden Day Task Notification Engines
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
            IF v_midpoint <= v_now AND v_midpoint > v_now - INTERVAL '10 minutes' THEN
                IF NOT EXISTS (
                    SELECT 1 FROM public.notification_queue nq
                    WHERE nq.type = 'day_task_feedback_window'
                      AND (nq.data->>'task_id' = v_task.id::text OR nq.data->>'target_id' = v_task.id::text)
                      AND nq.created_at >= NOW() - INTERVAL '1 day'
                ) AND NOT EXISTS (
                    SELECT 1 FROM public.notifications n
                    WHERE n.type = 'day_task_feedback_window'
                      AND (n.notification_info->'data'->>'task_id' = v_task.id::text OR n.notification_info->'data'->>'target_id' = v_task.id::text)
                      AND n.created_at >= NOW() - INTERVAL '1 day'
                ) THEN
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
                    v_count := v_count + 1;
                END IF;

                UPDATE public.day_tasks SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('feedback_window_notified', true) WHERE id = v_task.id;
            END IF;
        END;
    END LOOP;
    RETURN jsonb_build_object('notified', v_count);
END;
$$ LANGUAGE plpgsql;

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
               CASE
                   WHEN COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
                   THEN (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date
                   WHEN COALESCE(timeline->>'task_date', '') ~ '^\d{2}[-/]\d{2}[-/]\d{4}'
                   THEN TO_DATE(REPLACE(SUBSTRING(timeline->>'task_date' FROM 1 FOR 10), '/', '-'), 'DD-MM-YYYY')
                   ELSE NULL
               END as t_date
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

                IF v_task.t_date != v_user_today THEN
                    CONTINUE;
                END IF;

                IF v_now >= v_end_of_day THEN
                    CONTINUE;
                END IF;

                v_hours_overdue := GREATEST(1, EXTRACT(EPOCH FROM (v_now - v_task.end_t))::INT / 3600);
                v_current_penalty := v_hours_overdue * 5;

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
               (
                   COALESCE((metadata->>'is_complete')::boolean, false)
                   OR LOWER(COALESCE(indicators->>'status', '')) = 'completed'
                   OR jsonb_array_length(COALESCE(feedback->'comments'->'items', '[]'::jsonb)) > 0
               ) as is_comp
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

CREATE OR REPLACE FUNCTION internal.trg_notify_day_task_verification_failed()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old_flag BOOLEAN := COALESCE(
        (OLD.metadata->'penalty'->>'ai_penalty_applied')::boolean,
        (OLD.metadata->>'ai_penalty_applied')::boolean,
        false
    );
    v_new_flag BOOLEAN := COALESCE(
        (NEW.metadata->'penalty'->>'ai_penalty_applied')::boolean,
        (NEW.metadata->>'ai_penalty_applied')::boolean,
        false
    );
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

REVOKE EXECUTE ON FUNCTION internal.fn_notify_day_task_feedback() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_day_task_overdue_hourly() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_day_task_status() FROM public, anon, authenticated;

-- ============================================================
-- 3. Sync public.fn_check_streak_progress for Day Task AI Insights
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
          OR metadata->'task_insights' IS NOT NULL
          OR metadata->'breakdown' IS NOT NULL
      )
      AND created_at >= (NOW() - INTERVAL '7 days');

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
