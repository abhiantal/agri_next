-- ============================================================
-- Migration: Long Goal Audit & Hardening (Safe, Idempotent, Additive)
-- Date: 2026-11-25
-- Purpose:
--   1. Tighten public.long_goals RLS policies unconditionally (`DROP POLICY IF EXISTS`
--      + `CREATE POLICY`) so `long_goals_shared_read` verifies `source_type = 'long_goal'`
--      and non-private visibility, and `long_goals_select_shared` supports both Dart
--      `share_analytics.shared_with_users` (non-revoked recipients) and legacy
--      `shared_with` / `is_share` payloads.
--   2. Guard `storage_long_goals_media_read` on `storage.objects` with `array_length >= 2`.
--   3. Harden active goal index, `internal.fn_guard_long_goal_billing()` (`BEFORE INSERT
--      OR UPDATE`, excluding `'completed', 'cancelled', 'missed', 'failed'` and past
--      expired `timeline.end_date`), plus `internal.trg_notify_long_goal_limit()`.
--   4. Repair `long_goal_notifications.sql` engines:
--      - Replace non-existent `analysis` & `goal_log` columns with canonical `metadata`
--        and `feedback` (`feedback->'weekly_logs'` -> `daily_feedbacks`).
--      - Fix milestone trigger to read `metadata->'overall_stats'->>'total_progress'` and
--        fire `BEFORE UPDATE OF indicators, metadata`.
--      - Support canonical `'in_progress'` alongside `'inprogress'`/`'active'`, add
--        per-user timezone, regex date/time guards, and queue+notifications dedup.
--      - Remove impossible `CURRENT_DATE > v_week_start + 6` bug in week-complete check.
--   5. Align `internal.calc_overview`, `internal.calc_today`, `internal.calc_active_items`,
--      and `public.fn_check_streak_progress` with canonical Dart `long_goals` JSONB paths
--      via backward-compatible fallbacks.
-- Notes:
--   - Zero tables, columns, or functions dropped; zero user data modified.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. Index, RLS & Storage Policies for public.long_goals
-- ============================================================
ALTER TABLE public.long_goals ENABLE ROW LEVEL SECURITY;

CREATE INDEX IF NOT EXISTS idx_long_goals_is_shared
    ON public.long_goals((share_info->>'is_shared'));

DO $$
BEGIN
    DROP POLICY IF EXISTS "long_goals_select_own" ON public.long_goals;
    CREATE POLICY "long_goals_select_own" ON public.long_goals
        FOR SELECT USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "long_goals_insert_own" ON public.long_goals;
    CREATE POLICY "long_goals_insert_own" ON public.long_goals
        FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "long_goals_update_own" ON public.long_goals;
    CREATE POLICY "long_goals_update_own" ON public.long_goals
        FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "long_goals_delete_own" ON public.long_goals;
    CREATE POLICY "long_goals_delete_own" ON public.long_goals
        FOR DELETE USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "long_goals_shared_read" ON public.long_goals;
    CREATE POLICY "long_goals_shared_read" ON public.long_goals
        FOR SELECT USING (
            EXISTS (
                SELECT 1
                FROM public.posts p
                WHERE p.source_id = long_goals.id
                  AND p.source_type = 'long_goal'
                  AND COALESCE(p.visibility, 'public') IN ('public', 'followers')
            )
            OR internal.is_shared_in_my_chats(id, 'long_goal')
        );

    DROP POLICY IF EXISTS "long_goals_select_shared" ON public.long_goals;
    CREATE POLICY "long_goals_select_shared" ON public.long_goals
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

DO $$
BEGIN
    DROP POLICY IF EXISTS "storage_long_goals_media_read" ON storage.objects;
    CREATE POLICY "storage_long_goals_media_read"
    ON storage.objects
    FOR SELECT
    TO authenticated
    USING (
        bucket_id = 'long-goals-media'
        AND (
            (string_to_array(name, '/'))[1] = auth.uid()::text
            OR owner = auth.uid()
            OR (
                array_length(string_to_array(name, '/'), 1) >= 2
                AND EXISTS (
                    SELECT 1 FROM public.long_goals
                    WHERE id::text = (string_to_array(name, '/'))[2]
                )
            )
        )
    );
EXCEPTION WHEN undefined_table OR insufficient_privilege THEN
    NULL;
END $$;

-- ============================================================
-- 2. Harden Long Goal Billing Guard & Limit Notification Trigger
-- ============================================================
DROP INDEX IF EXISTS public.idx_long_goals_user_active;
CREATE INDEX IF NOT EXISTS idx_long_goals_user_active
    ON public.long_goals(user_id)
    WHERE (indicators->>'status' NOT IN ('completed', 'cancelled', 'missed', 'failed') OR indicators->>'status' IS NULL);

CREATE OR REPLACE FUNCTION internal.fn_guard_long_goal_billing()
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
    FROM public.long_goals
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'missed', 'failed')
      AND (
          timeline->>'end_date' IS NULL
          OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}')
          OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE
      );

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 active long-term goal. Upgrade to Pro for 2 goals, or Ultimate for unlimited milestones.';
    ELSIF v_tier = 'pro' AND v_active_count >= 2 THEN
        RAISE EXCEPTION 'Pro plan allows up to 2 active long goals. Upgrade to Ultimate for unlimited long-term vision tracking.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_long_goal_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_long_goal_billing() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_guard_long_goal_billing ON public.long_goals;
CREATE TRIGGER trg_guard_long_goal_billing
    BEFORE INSERT OR UPDATE ON public.long_goals
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_long_goal_billing();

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
      AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'missed', 'failed')
      AND (
          timeline->>'end_date' IS NULL
          OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}')
          OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE
      );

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
-- 3. Hardened Long Goal Notification Engines
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_deadlines()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

CREATE OR REPLACE FUNCTION internal.trg_notify_long_goal_milestones()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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

CREATE OR REPLACE FUNCTION internal.fn_process_long_goal_reminders()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_feedback()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_overdue_daily()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_status()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

CREATE OR REPLACE FUNCTION internal.fn_notify_long_goal_week_complete()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_deadlines() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_process_long_goal_reminders() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_feedback() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_overdue_daily() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_status() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_long_goal_week_complete() FROM public, anon, authenticated;

-- ============================================================
-- 4. Analytics & Streak JSONB Path Alignment (Preserves Prior Audits)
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
              COALESCE(jsonb_array_length(CASE WHEN jsonb_typeof(weekly_info->'weeks') = 'array' THEN weekly_info->'weeks' ELSE '[]'::jsonb END), 0) >= 3
              OR COALESCE(jsonb_array_length(CASE WHEN jsonb_typeof(weekly_info->'checklist') = 'array' THEN weekly_info->'checklist' ELSE '[]'::jsonb END), 0) >= 3
              OR COALESCE(jsonb_array_length(CASE WHEN jsonb_typeof(metadata->'checklist') = 'array' THEN metadata->'checklist' ELSE '[]'::jsonb END), 0) >= 3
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

CREATE OR REPLACE FUNCTION internal.calc_overview(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_total_points      INT    := 0;
    v_points_today      INT    := 0;
    v_points_week       INT    := 0;
    v_total_rewards     INT    := 0;
    v_avg_rating        FLOAT  := 0;
    v_avg_progress      INT    := 0;
    v_best_tier         TEXT   := 'none';
    v_rank              INT    := 1;
    v_total_users       INT    := 1;
    v_rate_all          FLOAT  := 0;
    v_rate_week         FLOAT  := 0;
    v_rate_today        FLOAT  := 0;
    v_total_tasks       INT    := 0;
    v_completed_tasks   INT    := 0;
    v_week_start        DATE;
    v_cur_streak        INT    := 0;
    v_long_streak       INT    := 0;
    v_streak_broken     BOOLEAN := FALSE;
    v_streak_temp       INT    := 0;
    v_streak_date       DATE;
    v_streak_active     BOOLEAN;
    i                   INT;
    v_dt_total          INT    := 0;
    v_dt_completed      INT    := 0;
    v_dt_rate           FLOAT  := 0;
    v_dt_rating         FLOAT  := 0;
    v_dt_progress       INT    := 0;
    v_dt_points         INT    := 0;
    v_wt_total          INT    := 0;
    v_wt_completed      INT    := 0;
    v_wt_rate           FLOAT  := 0;
    v_wt_rating         FLOAT  := 0;
    v_wt_progress       INT    := 0;
    v_wt_points         INT    := 0;
    v_lg_total          INT    := 0;
    v_lg_active         INT    := 0;
    v_lg_completed      INT    := 0;
    v_lg_not_started    INT    := 0;
    v_lg_rate           FLOAT  := 0;
    v_lg_avg_progress   FLOAT  := 0;
    v_lg_rating         FLOAT  := 0;
    v_lg_points         INT    := 0;
    v_bk_total          INT    := 0;
    v_bk_completed      INT    := 0;
    v_bk_in_progress    INT    := 0;
    v_bk_not_started    INT    := 0;
    v_bk_rate           FLOAT  := 0;
    v_bk_avg_progress   FLOAT  := 0;
    v_bk_rating         FLOAT  := 0;
    v_bk_points         INT    := 0;
BEGIN
    v_week_start   := DATE_TRUNC('week', CURRENT_DATE)::date;
    v_total_points := internal.calc_total_points(p_user_id);

    SELECT
        COALESCE((
            SELECT SUM(COALESCE((metadata->>'points_earned')::numeric::int, 0))
            FROM public.day_tasks
            WHERE user_id = p_user_id
              AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
              AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date = CURRENT_DATE
        ), 0) +
        COALESCE((
            SELECT SUM(COALESCE((cl_item->>'points')::numeric::int, 0))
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
        ), 0)
    INTO v_points_today;

    SELECT
        COALESCE((
            SELECT SUM(COALESCE((metadata->>'points_earned')::numeric::int, 0))
            FROM public.day_tasks
            WHERE user_id = p_user_id
              AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
              AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date >= v_week_start
        ), 0) +
        COALESCE((
            SELECT SUM(COALESCE((cl_item->>'points')::numeric::int, 0))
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
              AND (cl_item->>'date')::date >= v_week_start
        ), 0) +
        COALESCE((
            SELECT SUM(COALESCE((metadata->>'points_earned')::numeric::int, 0))
            FROM public.weekly_tasks
            WHERE user_id = p_user_id
              AND (timeline->>'starting_time') IS NOT NULL
              AND (timeline->>'ending_time') IS NOT NULL
              AND (timeline->>'starting_time')::date <= CURRENT_DATE
              AND (timeline->>'ending_time')::date >= v_week_start
        ), 0)
    INTO v_points_week;

    SELECT COUNT(*),
           COUNT(*) FILTER (WHERE (metadata->>'is_complete')::boolean = true)
    INTO v_total_tasks, v_completed_tasks
    FROM public.day_tasks WHERE user_id = p_user_id;

    IF v_total_tasks > 0 THEN
        v_rate_all := ROUND((v_completed_tasks::float / v_total_tasks * 100)::numeric, 1);
    END IF;

    SELECT CASE WHEN COUNT(*) > 0
           THEN ROUND((COUNT(*) FILTER (WHERE (metadata->>'is_complete')::boolean)::float / COUNT(*) * 100)::numeric, 1)
           ELSE 0 END
    INTO v_rate_week FROM public.day_tasks
    WHERE user_id = p_user_id
      AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
      AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date >= v_week_start;

    SELECT CASE WHEN COUNT(*) > 0
           THEN ROUND((COUNT(*) FILTER (WHERE (metadata->>'is_complete')::boolean)::float / COUNT(*) * 100)::numeric, 1)
           ELSE 0 END
    INTO v_rate_today FROM public.day_tasks
    WHERE user_id = p_user_id
      AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
      AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date = CURRENT_DATE;

    FOR i IN 0..59 LOOP
        v_streak_date := CURRENT_DATE - i;
        v_streak_active := EXISTS (
            SELECT 1 FROM public.day_tasks
            WHERE user_id = p_user_id
              AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
              AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date = v_streak_date
              AND (metadata->>'is_complete')::boolean = true
            UNION ALL
            SELECT 1 FROM public.diary_entries
            WHERE user_id = p_user_id
              AND entry_date = v_streak_date
            UNION ALL
            SELECT 1 FROM public.bucket_models bm,
                 jsonb_array_elements(
                    CASE
                        WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                        WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                        ELSE '[]'::jsonb
                    END
                 ) AS cl_item
            WHERE bm.user_id = p_user_id
              AND (cl_item->>'done')::boolean = true
              AND (cl_item->>'date')::date = v_streak_date
        );

        IF NOT v_streak_broken THEN
            IF v_streak_active THEN v_cur_streak := v_cur_streak + 1;
            ELSIF i > 0 THEN v_streak_broken := TRUE;
            END IF;
        END IF;

        IF v_streak_active THEN
            v_streak_temp := v_streak_temp + 1;
            IF v_streak_temp > v_long_streak THEN v_long_streak := v_streak_temp; END IF;
        ELSE
            v_streak_temp := 0;
        END IF;
    END LOOP;
    v_long_streak := GREATEST(v_long_streak, v_cur_streak);

    SELECT COALESCE(ranked.user_rank, 1), COALESCE(total.cnt, 1)
    INTO v_rank, v_total_users
    FROM (
        SELECT up.user_id,
            ROW_NUMBER() OVER (
                ORDER BY (
                    COALESCE((SELECT SUM(COALESCE((dt.metadata->>'points_earned')::numeric::int, 0)) FROM public.day_tasks dt WHERE dt.user_id = up.user_id), 0)
                    + COALESCE((SELECT SUM(COALESCE((wt.metadata->>'points_earned')::numeric::int, 0)) FROM public.weekly_tasks wt WHERE wt.user_id = up.user_id), 0)
                    + COALESCE((SELECT SUM(COALESCE((lg.metadata->'overall_stats'->>'total_points_earned')::numeric::int, 0)) FROM public.long_goals lg WHERE lg.user_id = up.user_id), 0)
                    + COALESCE((SELECT SUM(COALESCE((bm.metadata->>'points_earned')::numeric, (bm.metadata->>'net_total_points')::numeric, (bm.metadata->>'total_points_earned')::numeric, 0)::int) FROM public.bucket_models bm WHERE bm.user_id = up.user_id), 0)
                ) DESC,
                COALESCE((pa.overview->'summary'->>'average_rating')::numeric, 0) DESC,
                CASE (pa.overview->'summary'->>'best_tier_achieved')
                    WHEN 'nova' THEN 8 WHEN 'radiant' THEN 7 WHEN 'prism' THEN 6 WHEN 'crystal' THEN 5
                    WHEN 'blaze' THEN 4 WHEN 'ember' THEN 3 WHEN 'flame' THEN 2 WHEN 'spark' THEN 1 ELSE 0
                END DESC,
                COALESCE((pa.overview->'summary'->>'average_progress')::numeric, 0) DESC,
                up.created_at ASC
            ) AS user_rank
        FROM public.user_profiles up
        LEFT JOIN public.performance_analytics pa ON pa.user_id = up.user_id
    ) ranked
    CROSS JOIN (SELECT COUNT(*) AS cnt FROM public.user_profiles) total
    WHERE ranked.user_id = p_user_id;

    IF v_rank IS NULL THEN v_rank := 1; END IF;
    IF v_total_users IS NULL OR v_total_users = 0 THEN v_total_users := 1; END IF;

    SELECT COALESCE(AVG((metadata->>'rating')::float), 0)
    INTO v_avg_rating FROM public.day_tasks
    WHERE user_id = p_user_id AND (metadata->>'rating') IS NOT NULL;

    SELECT COALESCE(AVG((metadata->>'progress')::numeric), 0)::int
    INTO v_avg_progress FROM public.day_tasks
    WHERE user_id = p_user_id AND (metadata->>'progress') IS NOT NULL;

    v_best_tier := COALESCE((
        SELECT tier FROM (
            SELECT COALESCE(metadata->'reward_package'->>'tier', metadata->'weekly_reward'->>'tier') AS tier FROM public.day_tasks
            WHERE user_id = p_user_id AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
            UNION ALL
            SELECT COALESCE(metadata->'reward_package'->>'tier', metadata->'weekly_reward'->>'tier') FROM public.weekly_tasks
            WHERE user_id = p_user_id AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
            UNION ALL
            SELECT COALESCE(metadata->'rewards_summary'->'reward_package'->>'tier', metadata->'reward_package'->>'tier') FROM public.long_goals
            WHERE user_id = p_user_id AND (COALESCE(metadata->'rewards_summary'->'reward_package'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
            UNION ALL
            SELECT COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier') FROM public.bucket_models
            WHERE user_id = p_user_id AND (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
        ) all_tiers
        WHERE tier IS NOT NULL AND tier <> ''
        ORDER BY CASE tier
            WHEN 'nova' THEN 8 WHEN 'radiant' THEN 7 WHEN 'prism' THEN 6 WHEN 'crystal' THEN 5
            WHEN 'blaze' THEN 4 WHEN 'ember' THEN 3 WHEN 'flame' THEN 2 WHEN 'spark' THEN 1 ELSE 0
        END DESC
        LIMIT 1
    ), 'none');

    v_total_rewards := (
        SELECT COUNT(*) FROM public.day_tasks
        WHERE user_id = p_user_id AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
    ) + (
        SELECT COUNT(*) FROM public.weekly_tasks
        WHERE user_id = p_user_id AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
    ) + (
        SELECT COUNT(*) FROM public.long_goals
        WHERE user_id = p_user_id AND (COALESCE(metadata->'rewards_summary'->'reward_package'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
    ) + (
        SELECT COUNT(*) FROM public.bucket_models
        WHERE user_id = p_user_id AND (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
    );

    SELECT COUNT(*), COUNT(*) FILTER (WHERE (metadata->>'is_complete')::boolean = true),
           COALESCE(SUM((metadata->>'points_earned')::numeric::int), 0), COALESCE(AVG((metadata->>'rating')::float), 0),
           COALESCE(AVG((metadata->>'progress')::numeric), 0)::int
    INTO v_dt_total, v_dt_completed, v_dt_points, v_dt_rating, v_dt_progress
    FROM public.day_tasks WHERE user_id = p_user_id;
    v_dt_rate := CASE WHEN v_dt_total > 0 THEN ROUND((v_dt_completed::float / v_dt_total * 100)::numeric, 1) ELSE 0 END;

    SELECT COUNT(*), COUNT(*) FILTER (WHERE indicators->>'status' = 'completed'),
           COALESCE(SUM((metadata->>'points_earned')::numeric::int), 0), COALESCE(AVG((metadata->>'rating')::float), 0),
           COALESCE(AVG((metadata->>'progress')::numeric), 0)::int
    INTO v_wt_total, v_wt_completed, v_wt_points, v_wt_rating, v_wt_progress
    FROM public.weekly_tasks WHERE user_id = p_user_id;
    v_wt_rate := CASE WHEN v_wt_total > 0 THEN ROUND((v_wt_completed::float / v_wt_total * 100)::numeric, 1) ELSE 0 END;

    SELECT COUNT(*),
           COUNT(*) FILTER (WHERE LOWER(COALESCE(indicators->>'status', '')) IN ('inprogress', 'in_progress', 'pending', 'upcoming')),
           COUNT(*) FILTER (WHERE LOWER(COALESCE(indicators->>'status', '')) = 'completed'),
           COUNT(*) FILTER (WHERE LOWER(COALESCE(indicators->>'status', '')) IN ('pending', 'upcoming') OR indicators->>'status' IS NULL),
           COALESCE(SUM((metadata->'overall_stats'->>'total_points_earned')::numeric::int), 0),
           COALESCE(AVG((metadata->'overall_stats'->>'average_rating')::float), 0),
           COALESCE(AVG((metadata->'overall_stats'->>'total_progress')::numeric), 0)
    INTO v_lg_total, v_lg_active, v_lg_completed, v_lg_not_started, v_lg_points, v_lg_rating, v_lg_avg_progress
    FROM public.long_goals WHERE user_id = p_user_id;
    v_lg_rate := CASE WHEN v_lg_total > 0 THEN ROUND((v_lg_completed::float / v_lg_total * 100)::numeric, 1) ELSE 0 END;

    SELECT COUNT(*),
           COUNT(*) FILTER (WHERE (timeline->>'complete_date') IS NOT NULL),
           COUNT(*) FILTER (WHERE (timeline->>'complete_date') IS NULL AND COALESCE((metadata->>'progress')::numeric, (metadata->>'average_progress')::numeric, 0) > 0),
           COUNT(*) FILTER (WHERE (timeline->>'complete_date') IS NULL AND COALESCE((metadata->>'progress')::numeric, (metadata->>'average_progress')::numeric, 0) = 0),
           COALESCE(SUM(COALESCE((metadata->>'points_earned')::numeric, (metadata->>'net_total_points')::numeric, (metadata->>'total_points_earned')::numeric, 0)::int), 0),
           COALESCE(AVG(COALESCE((metadata->>'rating')::float, (metadata->>'average_rating')::float)), 0),
           COALESCE(AVG(COALESCE((metadata->>'progress')::numeric, (metadata->>'average_progress')::numeric)), 0)
    INTO v_bk_total, v_bk_completed, v_bk_in_progress, v_bk_not_started, v_bk_points, v_bk_rating, v_bk_avg_progress
    FROM public.bucket_models WHERE user_id = p_user_id;
    v_bk_rate := CASE WHEN v_bk_total > 0 THEN ROUND((v_bk_completed::float / v_bk_total * 100)::numeric, 1) ELSE 0 END;

    RETURN jsonb_build_object(
        'summary', jsonb_build_object(
            'global_rank', v_rank, 'total_users', v_total_users, 'points_today', v_points_today,
            'total_points', v_total_points, 'total_rewards', v_total_rewards,
            'average_rating', ROUND(v_avg_rating::numeric, 1), 'current_streak', v_cur_streak,
            'longest_streak', v_long_streak, 'average_progress', v_avg_progress,
            'points_this_week', v_points_week, 'best_tier_achieved', v_best_tier,
            'completion_rate_all', v_rate_all, 'completion_rate_week', v_rate_week,
            'completion_rate_today', v_rate_today, 'daily_tasks_points', v_dt_points,
            'weekly_tasks_points', v_wt_points, 'long_goals_points', v_lg_points,
            'bucket_list_points', v_bk_points
        ),
        'daily_tasks_stats', jsonb_build_object(
            'total_day_tasks', v_dt_total, 'day_tasks_completed', v_dt_completed,
            'day_tasks_not_completed', GREATEST(v_dt_total - v_dt_completed, 0),
            'day_tasks_completion_rate', v_dt_rate, 'day_tasks_completion_rating', ROUND(v_dt_rating::numeric, 1),
            'total_day_tasks_progress', v_dt_progress, 'total_day_tasks_points', v_dt_points,
            'completion_rate_today', v_rate_today
        ),
        'weekly_tasks_stats', jsonb_build_object(
            'total_week_tasks', v_wt_total, 'week_tasks_completed', v_wt_completed,
            'week_tasks_not_completed', GREATEST(v_wt_total - v_wt_completed, 0),
            'week_tasks_completion_rate', v_wt_rate, 'week_tasks_completion_rating', ROUND(v_wt_rating::numeric, 1),
            'total_week_tasks_progress', v_wt_progress, 'total_week_tasks_points', v_wt_points
        ),
        'long_goals_stats', jsonb_build_object(
            'total_long_goals', v_lg_total, 'long_goals_active', v_lg_active,
            'long_goals_completed', v_lg_completed, 'long_goals_not_started', v_lg_not_started,
            'long_goals_completion_rate', v_lg_rate, 'long_goals_average_progress', ROUND(v_lg_avg_progress::numeric, 1),
            'long_goals_completion_rating', ROUND(v_lg_rating::numeric, 1),
            'total_long_goals_progress', ROUND(v_lg_avg_progress::numeric, 1), 'total_long_goals_points', v_lg_points
        ),
        'bucket_list_stats', jsonb_build_object(
            'total_bucket_items', v_bk_total, 'bucket_items_completed', v_bk_completed,
            'bucket_items_in_progress', v_bk_in_progress, 'bucket_items_not_started', v_bk_not_started,
            'bucket_completion_rate', v_bk_rate, 'bucket_average_progress', ROUND(v_bk_avg_progress::numeric, 1),
            'bucket_completion_rating', ROUND(v_bk_rating::numeric, 1),
            'total_bucket_progress', ROUND(v_bk_avg_progress::numeric, 1), 'total_bucket_points', v_bk_points
        )
    );
END;
$$;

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
            'has_entry', true, 'id', MAX(id::TEXT), 'title', MAX(title), 'created_at', MAX(created_at::TEXT),
            'mood_label', MAX(mood->>'label'), 'word_count', MAX(COALESCE((metadata->>'word_count')::int, 0)),
            'mood_rating', MAX(COALESCE((mood->>'rating')::int, 0)), 'points_earned', MAX(COALESCE((metadata->>'points_earned')::int, 0))
        )
    ELSE
        jsonb_build_object(
            'has_entry', false, 'id', null, 'title', null, 'created_at', null,
            'mood_label', '', 'word_count', 0, 'mood_rating', 0
        )
    END
    INTO v_diary FROM public.diary_entries
    WHERE user_id = p_user_id AND entry_date = CURRENT_DATE;

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', bm.id, 'title', bm.title, 'checklist_task', cl_item->>'task',
        'status', CASE WHEN (bm.timeline->>'complete_date') IS NOT NULL THEN 'completed' ELSE 'inProgress' END,
        'priority', COALESCE(bm.metadata->>'priority', 'medium'),
        'points', COALESCE((cl_item->>'points')::int, 0),
        'progress', COALESCE((bm.metadata->>'progress')::numeric::int, (bm.metadata->>'average_progress')::numeric::int, 0),
        'reward', CASE
                    WHEN (COALESCE(bm.metadata->'weekly_reward'->>'earned', bm.metadata->'reward_package'->>'earned'))::boolean = true
                    THEN COALESCE(bm.metadata->'weekly_reward'->>'tagName', bm.metadata->'weekly_reward'->>'tag_name',
                                  bm.metadata->'reward_package'->>'tagName', bm.metadata->'reward_package'->>'tag_name')
                    ELSE NULL END,
        'done_time', cl_item->>'date'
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
        'id', id, 'title', about_task->>'task_name', 'priority', COALESCE(indicators->>'priority', 'medium'),
        'status', COALESCE(indicators->>'status', 'pending'), 'category_type', COALESCE(category_type, ''),
        'points', COALESCE((metadata->>'points_earned')::int, 0), 'progress', COALESCE((metadata->>'progress')::int, 0),
        'penalty', CASE
                      WHEN jsonb_typeof(metadata->'penalty') = 'object' AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                      THEN jsonb_build_object('penalty_points', (metadata->'penalty'->>'penalty_points')::int, 'reason', COALESCE(metadata->'penalty'->>'reason', 'Penalty applied'))
                      WHEN jsonb_typeof(metadata->'penalty') = 'number' AND (metadata->>'penalty')::numeric > 0
                      THEN jsonb_build_object('penalty_points', (metadata->>'penalty')::int, 'reason', COALESCE(metadata->>'penalty_reason', 'Penalty applied'))
                      ELSE NULL END,
        'reward', CASE WHEN (metadata->'reward_package'->>'earned')::boolean = true
                       THEN COALESCE(metadata->'reward_package'->>'tagName', metadata->'reward_package'->>'tag_name') ELSE NULL END,
        'is_complete', COALESCE((metadata->>'is_complete')::boolean, false),
        'time_start', timeline->>'starting_time', 'time_end', timeline->>'ending_time'
    ) ORDER BY timeline->>'starting_time'), '[]'::jsonb)
    INTO v_day_tasks FROM public.day_tasks
    WHERE user_id = p_user_id
      AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
      AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date = CURRENT_DATE;

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', id, 'title', about_task->>'task_name', 'priority', COALESCE(indicators->>'priority', 'medium'),
        'status', COALESCE(indicators->>'status', 'pending'), 'category_type', COALESCE(category_type, ''),
        'points', COALESCE((metadata->>'points_earned')::int, 0), 'progress', COALESCE((metadata->>'progress')::int, 0),
        'penalty', CASE
                      WHEN jsonb_typeof(metadata->'penalty') = 'object' AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                      THEN jsonb_build_object('penalty_points', (metadata->'penalty'->>'penalty_points')::int, 'reason', COALESCE(metadata->'penalty'->>'reason', 'Weekly task penalty'))
                      WHEN COALESCE((metadata->>'penalty_points')::numeric, 0) > 0
                      THEN jsonb_build_object('penalty_points', (metadata->>'penalty_points')::numeric::int, 'reason', 'Weekly task penalty')
                      ELSE NULL END,
        'reward', CASE WHEN (metadata->'reward_package'->>'earned')::boolean = true
                       THEN COALESCE(metadata->'reward_package'->>'tagName', metadata->'reward_package'->>'tag_name') ELSE NULL END,
        'is_complete', (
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
                AND (COALESCE((f->'metrics'->>'is_complete')::boolean, false) = true OR COALESCE((f->'daily_progress'->>'is_complete')::boolean, false) = true)
            )
        ),
        'time_start', COALESCE(timeline->'daily_time_slot'->>'start_time', timeline->'daily_time_slot'->>'startTime', timeline->>'starting_time'),
        'time_end', COALESCE(timeline->'daily_time_slot'->>'end_time', timeline->'daily_time_slot'->>'endTime', timeline->>'ending_time')
    )), '[]'::jsonb)
    INTO v_week_tasks FROM public.weekly_tasks
    WHERE user_id = p_user_id
      AND (LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || v_today_name_short || '%'
           OR LOWER(COALESCE(timeline->>'task_days', '')) LIKE '%' || v_today_name_short || '%')
      AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'onHold')
      AND (COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) IS NULL
           OR NOT (COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) ~ '^\d{4}-\d{2}-\d{2}')
           OR (SUBSTRING(COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) FROM 1 FOR 10))::date >= CURRENT_DATE);

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', id, 'title', title, 'priority', COALESCE(indicators->>'priority', 'medium'),
        'status', COALESCE(indicators->>'status', 'pending'), 'category_type', COALESCE(category_type, ''),
        'points', COALESCE((metadata->'overall_stats'->>'total_points_earned')::int, 0),
        'progress', COALESCE((metadata->'overall_stats'->>'total_progress')::numeric::int, 0),
        'penalty', CASE
                      WHEN jsonb_typeof(metadata->'overall_stats'->'total_penalty_points') = 'object'
                           AND COALESCE((metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::numeric, 0) > 0
                      THEN jsonb_build_object('penalty_points', (metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::int,
                                              'reason', COALESCE(metadata->'overall_stats'->'total_penalty_points'->>'reason', 'Long goal penalty'))
                      ELSE NULL END,
        'reward', CASE WHEN (metadata->'rewards_summary'->'reward_package'->>'earned')::boolean = true
                       THEN COALESCE(metadata->'rewards_summary'->'reward_package'->>'tagName', metadata->'rewards_summary'->'reward_package'->>'tag_name')
                       ELSE NULL END,
        'is_complete', (
            LOWER(COALESCE(indicators->>'status', '')) = 'completed'
            OR EXISTS (
                SELECT 1
                FROM jsonb_array_elements(
                    CASE
                        WHEN jsonb_typeof(feedback->'weekly_logs') = 'array' THEN feedback->'weekly_logs'
                        WHEN jsonb_typeof(weekly_info) = 'object' AND weekly_info ? 'weekly_logs' THEN weekly_info->'weekly_logs'->'items'
                        WHEN jsonb_typeof(weekly_info) = 'array' THEN weekly_info
                        ELSE '[]'::jsonb
                    END
                ) week_log
                CROSS JOIN jsonb_array_elements(
                    CASE
                        WHEN jsonb_typeof(week_log->'daily_feedbacks') = 'array' THEN week_log->'daily_feedbacks'
                        WHEN jsonb_typeof(week_log->'daily_feedback') = 'object' AND week_log->'daily_feedback' ? 'items' THEN week_log->'daily_feedback'->'items'
                        WHEN jsonb_typeof(week_log->'daily_feedback') = 'array' THEN week_log->'daily_feedback'
                        ELSE '[]'::jsonb
                    END
                ) df
                WHERE COALESCE(NULLIF(df->>'feedback_date', ''), NULLIF(df->>'scheduled_date', ''), NULLIF(df->>'feedback_day', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
                  AND (SUBSTRING(COALESCE(NULLIF(df->>'feedback_date', ''), NULLIF(df->>'scheduled_date', ''), NULLIF(df->>'feedback_day', '')) FROM 1 FOR 10))::date = CURRENT_DATE
                  AND (COALESCE((df->'metrics'->>'is_complete')::boolean, false) = true OR COALESCE((df->'daily_progress'->>'is_complete')::boolean, false) = true)
            )
        ),
        'time_start', COALESCE(timeline->'daily_time_slot'->>'start_time', timeline->'daily_time_slot'->>'startTime', timeline->'work_schedule'->'preferred_time_slot'->>'starting_time'),
        'time_end', COALESCE(timeline->'daily_time_slot'->>'end_time', timeline->'daily_time_slot'->>'endTime', timeline->'work_schedule'->'preferred_time_slot'->>'ending_time')
    )), '[]'::jsonb)
    INTO v_long_goals FROM public.long_goals
    WHERE user_id = p_user_id
      AND LOWER(COALESCE(indicators->>'status', '')) NOT IN ('cancelled', 'onhold', 'completed', 'missed', 'failed')
      AND (timeline->>'end_date' IS NULL OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}') OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE)
      AND (LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || v_today_name_short || '%'
           OR LOWER(COALESCE(timeline->'work_schedule'->>'work_days', '')) LIKE '%' || v_today_name_short || '%'
           OR LOWER(COALESCE(timeline->'work_schedule'->>'days', '')) LIKE '%' || v_today_name_short || '%');

    SELECT COUNT(*), COUNT(*) FILTER (WHERE LOWER(status_val) = 'completed'),
           COUNT(*) FILTER (WHERE LOWER(status_val) IN ('inprogress', 'in_progress')),
           COALESCE(SUM(pts_val), 0), COALESCE(AVG(rating_val), 0)
    INTO v_total_scheduled, v_completed, v_in_progress, v_points_earned, v_day_rating
    FROM (
        SELECT COALESCE(indicators->>'status', 'pending') AS status_val,
               COALESCE((metadata->>'points_earned')::numeric, 0) AS pts_val,
               COALESCE((metadata->>'rating')::float, 0) AS rating_val
        FROM public.day_tasks
        WHERE user_id = p_user_id
          AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
          AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date = CURRENT_DATE
        UNION ALL
        SELECT
            CASE WHEN (indicators->>'status') = 'completed' THEN 'completed'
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
                       AND (COALESCE((f->'metrics'->>'is_complete')::boolean, false) = true OR COALESCE((f->'daily_progress'->>'is_complete')::boolean, false) = true)
                 ) THEN 'completed'
                 ELSE COALESCE(indicators->>'status', 'pending')
            END AS status_val,
            COALESCE((metadata->>'points_earned')::numeric, 0) AS pts_val,
            COALESCE((metadata->>'rating')::float, 0) AS rating_val
        FROM public.weekly_tasks
        WHERE user_id = p_user_id
          AND (LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || v_today_name_short || '%'
               OR LOWER(COALESCE(timeline->>'task_days', '')) LIKE '%' || v_today_name_short || '%')
          AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'onHold')
          AND (COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) IS NULL
               OR NOT (COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) ~ '^\d{4}-\d{2}-\d{2}')
               OR (SUBSTRING(COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) FROM 1 FOR 10))::date >= CURRENT_DATE)
        UNION ALL
        SELECT
            CASE WHEN LOWER(COALESCE(indicators->>'status', '')) = 'completed' THEN 'completed'
                 WHEN EXISTS (
                     SELECT 1
                     FROM jsonb_array_elements(
                         CASE
                             WHEN jsonb_typeof(feedback->'weekly_logs') = 'array' THEN feedback->'weekly_logs'
                             WHEN jsonb_typeof(weekly_info) = 'object' AND weekly_info ? 'weekly_logs' THEN weekly_info->'weekly_logs'->'items'
                             WHEN jsonb_typeof(weekly_info) = 'array' THEN weekly_info
                             ELSE '[]'::jsonb
                         END
                     ) week_log
                     CROSS JOIN jsonb_array_elements(
                         CASE
                             WHEN jsonb_typeof(week_log->'daily_feedbacks') = 'array' THEN week_log->'daily_feedbacks'
                             WHEN jsonb_typeof(week_log->'daily_feedback') = 'object' AND week_log->'daily_feedback' ? 'items' THEN week_log->'daily_feedback'->'items'
                             WHEN jsonb_typeof(week_log->'daily_feedback') = 'array' THEN week_log->'daily_feedback'
                             ELSE '[]'::jsonb
                         END
                     ) df
                     WHERE COALESCE(NULLIF(df->>'feedback_date', ''), NULLIF(df->>'scheduled_date', ''), NULLIF(df->>'feedback_day', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
                       AND (SUBSTRING(COALESCE(NULLIF(df->>'feedback_date', ''), NULLIF(df->>'scheduled_date', ''), NULLIF(df->>'feedback_day', '')) FROM 1 FOR 10))::date = CURRENT_DATE
                       AND (COALESCE((df->'metrics'->>'is_complete')::boolean, false) = true OR COALESCE((df->'daily_progress'->>'is_complete')::boolean, false) = true)
                 ) THEN 'completed'
                 ELSE COALESCE(indicators->>'status', 'pending')
            END AS status_val,
            COALESCE((metadata->'overall_stats'->>'total_points_earned')::numeric, 0) AS pts_val,
            COALESCE((metadata->'overall_stats'->>'average_rating')::float, 0) AS rating_val
        FROM public.long_goals
        WHERE user_id = p_user_id
          AND LOWER(COALESCE(indicators->>'status', '')) NOT IN ('cancelled', 'onhold', 'completed', 'missed', 'failed')
          AND (timeline->>'end_date' IS NULL OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}') OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE)
          AND (LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || v_today_name_short || '%'
               OR LOWER(COALESCE(timeline->'work_schedule'->>'work_days', '')) LIKE '%' || v_today_name_short || '%'
               OR LOWER(COALESCE(timeline->'work_schedule'->>'days', '')) LIKE '%' || v_today_name_short || '%')
        UNION ALL
        SELECT 'completed' AS status_val,
               COALESCE((cl_item->>'points')::numeric, 0) AS pts_val,
               COALESCE((bm.metadata->>'rating')::float, (bm.metadata->>'average_rating')::float, 0) AS rating_val
        FROM public.bucket_models bm,
             jsonb_array_elements(
                CASE WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                     WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist ELSE '[]'::jsonb END
             ) AS cl_item
        WHERE bm.user_id = p_user_id AND (cl_item->>'done')::boolean = true AND (cl_item->>'date')::date = CURRENT_DATE
    ) today_all;

    v_not_completed := GREATEST(v_total_scheduled - v_completed, 0);

    RETURN jsonb_build_object(
        'date', CURRENT_DATE, 'day_name', INITCAP(v_today_name),
        'diary_entry', COALESCE(v_diary, jsonb_build_object('has_entry', false, 'mood_label', '', 'word_count', 0, 'mood_rating', 0)),
        'buckets_entry', COALESCE(v_buckets, '[]'::jsonb), 'day_tasks', COALESCE(v_day_tasks, '[]'::jsonb),
        'week_tasks_due_today', COALESCE(v_week_tasks, '[]'::jsonb), 'long_goals_due_today', COALESCE(v_long_goals, '[]'::jsonb),
        'summary', jsonb_build_object(
            'total_scheduled_task', v_total_scheduled, 'not_completed', v_not_completed,
            'completed', v_completed, 'in_progress', v_in_progress,
            'points_earned', v_points_earned, 'day_rating', ROUND(v_day_rating::numeric, 1)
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
        'id', id, 'title', about_task->>'task_name', 'status', COALESCE(indicators->>'status', 'pending'),
        'priority', COALESCE(indicators->>'priority', 'medium'), 'points', COALESCE((metadata->>'points_earned')::int, 0),
        'progress', COALESCE((metadata->>'progress')::int, 0),
        'penalty', CASE
                      WHEN jsonb_typeof(metadata->'penalty') = 'object' AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                      THEN jsonb_build_object('penalty_points', (metadata->'penalty'->>'penalty_points')::int, 'reason', COALESCE(metadata->'penalty'->>'reason', 'Penalty applied'))
                      WHEN jsonb_typeof(metadata->'penalty') = 'number' AND (metadata->>'penalty')::numeric > 0
                      THEN jsonb_build_object('penalty_points', (metadata->>'penalty')::int, 'reason', COALESCE(metadata->>'penalty_reason', 'Penalty applied'))
                      ELSE NULL END,
        'reward', CASE WHEN (metadata->'reward_package'->>'earned')::boolean = true
                       THEN COALESCE(metadata->'reward_package'->>'tagName', metadata->'reward_package'->>'tag_name') ELSE NULL END,
        'time_start', timeline->>'starting_time', 'time_end', timeline->>'ending_time', 'is_complete', false
    ) ORDER BY CASE WHEN COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}' THEN (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date ELSE NULL END ASC NULLS LAST,
               timeline->>'starting_time' ASC), '[]'::jsonb)
    INTO v_day_tasks FROM public.day_tasks
    WHERE user_id = p_user_id
      AND COALESCE((metadata->>'is_complete')::boolean, false) = false
      AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'skipped');

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', id, 'title', title, 'status', 'inProgress', 'priority', COALESCE(metadata->>'priority', 'medium'),
        'points', COALESCE((metadata->>'points_earned')::numeric::int, (metadata->>'net_total_points')::numeric::int, (metadata->>'total_points_earned')::numeric::int, 0),
        'progress', COALESCE((metadata->>'progress')::numeric::int, (metadata->>'average_progress')::numeric::int, 0),
        'penalty', NULL,
        'reward', CASE WHEN (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
                       THEN COALESCE(metadata->'weekly_reward'->>'tagName', metadata->'weekly_reward'->>'tag_name',
                                     metadata->'reward_package'->>'tagName', metadata->'reward_package'->>'tag_name') ELSE NULL END,
        'statinge_date', timeline->>'start_date', 'endinge_date', timeline->>'due_date',
        'is_overdue', CASE WHEN (timeline->>'due_date') IS NOT NULL AND LENGTH(timeline->>'due_date') > 0 AND (timeline->>'due_date')::timestamptz < NOW() THEN true ELSE false END
    )), '[]'::jsonb)
    INTO v_buckets FROM public.bucket_models
    WHERE user_id = p_user_id AND (timeline->>'complete_date') IS NULL;

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', id, 'title', title, 'status', COALESCE(indicators->>'status', 'pending'), 'priority', COALESCE(indicators->>'priority', 'medium'),
        'points', COALESCE((metadata->'overall_stats'->>'total_points_earned')::int, 0),
        'progress', COALESCE((metadata->'overall_stats'->>'total_progress')::numeric::int, 0),
        'penalty', CASE
                      WHEN jsonb_typeof(metadata->'overall_stats'->'total_penalty_points') = 'object'
                           AND COALESCE((metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::numeric, 0) > 0
                      THEN jsonb_build_object('penalty_points', (metadata->'overall_stats'->'total_penalty_points'->>'penalty_points')::int,
                                              'reason', COALESCE(metadata->'overall_stats'->'total_penalty_points'->>'reason', 'Long goal penalty'))
                      WHEN jsonb_typeof(metadata->'overall_stats'->'total_penalty_points') = 'number'
                           AND (metadata->'overall_stats'->>'total_penalty_points')::numeric > 0
                      THEN jsonb_build_object('penalty_points', (metadata->'overall_stats'->>'total_penalty_points')::int, 'reason', 'Long goal penalty')
                      ELSE NULL END,
        'reward', CASE WHEN (metadata->'rewards_summary'->'reward_package'->>'earned')::boolean = true
                       THEN COALESCE(metadata->'rewards_summary'->'reward_package'->>'tagName', metadata->'rewards_summary'->'reward_package'->>'tag_name')
                       ELSE NULL END,
        'statinge_date', timeline->>'start_date', 'endinge_date', timeline->>'end_date',
        'is_overdue', CASE WHEN COALESCE(timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}'
                            AND (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date < CURRENT_DATE
                            AND LOWER(COALESCE(indicators->>'status','')) != 'completed'
                           THEN true ELSE false END
    )), '[]'::jsonb)
    INTO v_long_goals FROM public.long_goals
    WHERE user_id = p_user_id
      AND LOWER(COALESCE(indicators->>'status', '')) IN ('inprogress', 'in_progress', 'pending', 'upcoming')
      AND ((timeline->>'end_date') IS NULL OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}')
           OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::timestamptz >= NOW() - INTERVAL '7 days');

    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', id, 'title', about_task->>'task_name', 'status', COALESCE(indicators->>'status', 'pending'),
        'priority', COALESCE(indicators->>'priority', 'medium'), 'points', COALESCE((metadata->>'points_earned')::int, 0),
        'progress', COALESCE((metadata->>'progress')::int, 0),
        'penalty', CASE
                      WHEN jsonb_typeof(metadata->'penalty') = 'object' AND COALESCE((metadata->'penalty'->>'penalty_points')::numeric, 0) > 0
                      THEN jsonb_build_object('penalty_points', (metadata->'penalty'->>'penalty_points')::int, 'reason', COALESCE(metadata->'penalty'->>'reason', 'Weekly task penalty'))
                      WHEN COALESCE((metadata->>'penalty_points')::numeric, 0) > 0
                      THEN jsonb_build_object('penalty_points', (metadata->>'penalty_points')::numeric::int, 'reason', 'Weekly task penalty')
                      ELSE NULL END,
        'reward', CASE WHEN (metadata->'reward_package'->>'earned')::boolean = true
                       THEN COALESCE(metadata->'reward_package'->>'tagName', metadata->'reward_package'->>'tag_name') ELSE NULL END,
        'statinge_date', COALESCE(timeline->'daily_time_slot'->>'start_time', timeline->'daily_time_slot'->>'startTime', timeline->>'starting_time'),
        'endinge_date', COALESCE(timeline->'daily_time_slot'->>'end_time', timeline->'daily_time_slot'->>'endTime', timeline->>'ending_time'),
        'is_overdue', false
    )), '[]'::jsonb)
    INTO v_week_tasks FROM public.weekly_tasks
    WHERE user_id = p_user_id
      AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'onHold')
      AND (COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) IS NULL
           OR NOT (COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) ~ '^\d{4}-\d{2}-\d{2}')
           OR (SUBSTRING(COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) FROM 1 FOR 10))::date >= CURRENT_DATE);

    RETURN jsonb_build_object(
        'active_day_tasks', COALESCE(v_day_tasks, '[]'::jsonb),
        'active_buckets', COALESCE(v_buckets, '[]'::jsonb),
        'active_long_goals', COALESCE(v_long_goals, '[]'::jsonb),
        'active_week_tasks', COALESCE(v_week_tasks, '[]'::jsonb)
    );
END;
$$;

DO $$
BEGIN
    RAISE NOTICE '✅ Long Goal audit hardening migration complete.';
END $$;
