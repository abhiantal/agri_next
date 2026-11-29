-- ============================================================================
-- Migration: Personal Module Deep Audit Hardening (Additive / Idempotent)
-- Date: 2026-11-26
-- Purpose:
--   1. Fix weekly_tasks_select_shared RLS policy to exclude revoked recipients.
--   2. Fix diary_entries_shared_read RLS policy to match source_type OR post_type.
--   3. Harden internal.fn_guard_day_task_billing() to use user-local week
--      boundaries via internal.fn_get_user_tz() and restrictive search_path.
--   4. Fix internal.fn_notify_bucket_morning() & fn_notify_bucket_reminder()
--      deduplication to scope NOT EXISTS by bucket_id/target_id per bucket.
--   5. Recreate analytics_on_*_change triggers with AFTER INSERT OR UPDATE OR DELETE
--      so deletions refresh analytics and mentorship snapshots.
--   6. Tighten EXECUTE privileges on internal trigger/billing/notification
--      functions while preserving RLS helper internal.is_shared_in_my_chats.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ----------------------------------------------------------------------------
-- 1. weekly_tasks_select_shared: enforce is_revoked = false for recipients
-- ----------------------------------------------------------------------------
DO $$
BEGIN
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
                      AND COALESCE((recipient->>'is_revoked')::boolean, false) = false
                )
            )
            OR (
                share_info->>'is_share' = 'true'
                AND share_info->'posted'->>'with_id' = auth.uid()::text
            )
        );
END $$;

-- ----------------------------------------------------------------------------
-- 2. diary_entries_shared_read: match source_type OR post_type on public.posts
-- ----------------------------------------------------------------------------
DO $$
BEGIN
    DROP POLICY IF EXISTS "diary_entries_shared_read" ON public.diary_entries;
    CREATE POLICY "diary_entries_shared_read" ON public.diary_entries
        FOR SELECT USING (
            EXISTS (
                SELECT 1 FROM public.posts p
                WHERE p.source_id = diary_entries.id
                  AND (p.source_type = 'diary_entry' OR p.post_type = 'diary_entry')
                  AND COALESCE(p.visibility, 'public') IN ('public', 'followers')
            )
            OR internal.is_shared_in_my_chats(id, 'diary_entry')
        );
END $$;

-- ----------------------------------------------------------------------------
-- 3. Day Task billing guard: timezone-aware week start + hardened search_path
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION internal.fn_guard_day_task_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_tier TEXT;
    v_tz TEXT;
    v_week_start TIMESTAMPTZ;
    v_tasks_this_week INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    -- If this task already exists in the database, this is an upsert/update, not creating a new task
    IF EXISTS (SELECT 1 FROM public.day_tasks WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier = 'free' THEN
        v_tz := COALESCE(NULLIF(internal.fn_get_user_tz(NEW.user_id), ''), 'UTC');
        v_week_start := date_trunc('week', NOW() AT TIME ZONE v_tz) AT TIME ZONE v_tz;

        SELECT COUNT(*) INTO v_tasks_this_week
        FROM public.day_tasks
        WHERE user_id = NEW.user_id
          AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
          AND created_at >= v_week_start;

        IF v_tasks_this_week >= 10 THEN
            RAISE EXCEPTION 'You have reached the Free limit of 10 tasks this week. Upgrade to Pro for unlimited daily task planning.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_day_task_billing() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_guard_day_task_billing() TO postgres, service_role;

-- ----------------------------------------------------------------------------
-- 4. Bucket notifications: per-bucket deduplication by bucket_id / target_id
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_morning()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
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
        WHERE COALESCE(b.metadata->>'status', '') NOT IN ('completed', 'missed', 'cancelled')
          AND NOT EXISTS (
              SELECT 1 FROM public.notification_queue q
              WHERE q.user_id = b.user_id
                AND q.type = 'bucket_morning_reminder'
                AND (q.data->>'bucket_id' = b.id::text OR q.data->>'target_id' = b.id::text)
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
$$;

CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_reminder()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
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
        SELECT b.id, b.user_id, b.title, COALESCE(b.metadata, '{}'::jsonb) AS metadata
        FROM public.bucket_models b
        WHERE COALESCE(b.metadata->>'status', '') NOT IN ('completed', 'missed', 'cancelled')
          AND NOT EXISTS (
              SELECT 1 FROM public.notification_queue q
              WHERE q.user_id = b.user_id
                AND q.type IN ('bucket_reminder', 'bucket_morning_reminder')
                AND (q.data->>'bucket_id' = b.id::text OR q.data->>'target_id' = b.id::text)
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
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_morning() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_notify_bucket_morning() TO postgres, service_role;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_reminder() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_notify_bucket_reminder() TO postgres, service_role;

-- ----------------------------------------------------------------------------
-- 5. Analytics triggers: fire AFTER INSERT OR UPDATE OR DELETE + least privilege
-- ----------------------------------------------------------------------------
ALTER FUNCTION internal.delete_user_media_on_task_delete() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.handle_task_change_analytics() SET search_path = public, internal, pg_temp;

REVOKE EXECUTE ON FUNCTION internal.delete_user_media_on_task_delete() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.delete_user_media_on_task_delete() TO postgres, service_role;

REVOKE EXECUTE ON FUNCTION internal.handle_task_change_analytics() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.handle_task_change_analytics() TO postgres, service_role;

GRANT EXECUTE ON FUNCTION internal.is_shared_in_my_chats(UUID, TEXT) TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS analytics_on_bucket_models_change ON public.bucket_models;
CREATE TRIGGER analytics_on_bucket_models_change
    AFTER INSERT OR UPDATE OR DELETE ON public.bucket_models
    FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();

DROP TRIGGER IF EXISTS analytics_on_day_tasks_change ON public.day_tasks;
CREATE TRIGGER analytics_on_day_tasks_change
    AFTER INSERT OR UPDATE OR DELETE ON public.day_tasks
    FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();

DROP TRIGGER IF EXISTS analytics_on_weekly_tasks_change ON public.weekly_tasks;
CREATE TRIGGER analytics_on_weekly_tasks_change
    AFTER INSERT OR UPDATE OR DELETE ON public.weekly_tasks
    FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();

DROP TRIGGER IF EXISTS analytics_on_long_goals_change ON public.long_goals;
CREATE TRIGGER analytics_on_long_goals_change
    AFTER INSERT OR UPDATE OR DELETE ON public.long_goals
    FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();

DROP TRIGGER IF EXISTS analytics_on_diary_entries_change ON public.diary_entries;
CREATE TRIGGER analytics_on_diary_entries_change
    AFTER INSERT OR UPDATE OR DELETE ON public.diary_entries
    FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();

-- ----------------------------------------------------------------------------
-- 6. Hardened search_path & least-privilege billing / category / diary helpers
-- ----------------------------------------------------------------------------
ALTER FUNCTION public.calculate_diary_metadata() SET search_path = public, internal, pg_temp;
ALTER FUNCTION public.get_categories_for_type(TEXT, UUID) SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_guard_bucket_model_billing() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_guard_diary_entry_billing() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.trg_notify_bucket_milestones() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.trg_notify_bucket_reward_tier() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.trg_notify_bucket_completed() SET search_path = public, internal, pg_temp;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_bucket_model_billing() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_guard_bucket_model_billing() TO postgres, service_role;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_diary_entry_billing() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_guard_diary_entry_billing() TO postgres, service_role;

CREATE OR REPLACE FUNCTION internal.fn_guard_long_goal_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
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
          CASE
              WHEN timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}'
              THEN (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE
              ELSE TRUE
          END
      );

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 active long-term goal. Upgrade to Pro for 2 goals, or Ultimate for unlimited milestones.';
    ELSIF v_tier = 'pro' AND v_active_count >= 2 THEN
        RAISE EXCEPTION 'Pro plan allows up to 2 active long goals. Upgrade to Ultimate for unlimited long-term vision tracking.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_long_goal_billing() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_guard_long_goal_billing() TO postgres, service_role;

CREATE OR REPLACE FUNCTION internal.fn_guard_weekly_task_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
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
          CASE
              WHEN timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}'
              THEN (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE
              ELSE TRUE
          END
      );

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 active weekly task. Upgrade to Pro to run up to 3 weekly sprints, or Ultimate for unlimited.';
    ELSIF v_tier = 'pro' AND v_active_count >= 3 THEN
        RAISE EXCEPTION 'Pro plan allows up to 3 active weekly tasks. Upgrade to Ultimate for unlimited weekly planning.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_weekly_task_billing() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_guard_weekly_task_billing() TO postgres, service_role;

-- ----------------------------------------------------------------------------
-- 7. Regex-guarded bucket due_date casts + search_path across bucket cron jobs
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_deadlines()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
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
        SELECT
            id,
            user_id,
            title,
            CASE
                WHEN COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
                THEN (SUBSTRING(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')) FROM 1 FOR 10))::date
                ELSE NULL
            END AS due_date,
            COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.bucket_models
        WHERE COALESCE(metadata->>'status', '') NOT IN ('completed', 'missed', 'cancelled')
          AND COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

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
                            'due_date', v_bucket.due_date,
                            'screen', 'bucket_detail',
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
$$;

CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_status()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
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
        SELECT
            id,
            user_id,
            title,
            CASE
                WHEN COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
                THEN (SUBSTRING(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')) FROM 1 FOR 10))::date
                ELSE NULL
            END AS due_date,
            checklist,
            COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.bucket_models
        WHERE COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'status_notified')
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        IF v_bucket.due_date = v_local_now::DATE AND v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue nq
                WHERE nq.type = 'bucket_status'
                  AND (nq.data->>'bucket_id' = v_bucket.id::text OR nq.data->>'target_id' = v_bucket.id::text)
                  AND nq.created_at >= NOW() - INTERVAL '1 day'
            ) AND NOT EXISTS (
                SELECT 1 FROM public.notifications n
                WHERE n.type = 'bucket_status'
                  AND (n.notification_info->'data'->>'bucket_id' = v_bucket.id::text OR n.notification_info->'data'->>'target_id' = v_bucket.id::text)
                  AND n.created_at >= NOW() - INTERVAL '1 day'
            ) THEN
                v_completed := (v_bucket.metadata->>'status' = 'completed');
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
                            'completed', v_completed,
                            'screen', 'bucket_detail',
                            'target_id', v_bucket.id,
                            'title', v_bucket.title
                        ),
                        v_expires_at
                    );
                EXCEPTION WHEN OTHERS THEN
                    RAISE WARNING 'fn_notify_bucket_status insert failed: %', SQLERRM;
                END;

                UPDATE public.bucket_models
                SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('status_notified', true)
                WHERE id = v_bucket.id;

                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('status_notified', v_count);
END;
$$;

CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_overdue_evening()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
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
        SELECT
            id,
            user_id,
            title,
            CASE
                WHEN COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
                THEN (SUBSTRING(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')) FROM 1 FOR 10))::date
                ELSE NULL
            END AS due_date,
            COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.bucket_models
        WHERE COALESCE(metadata->>'status', '') NOT IN ('completed', 'missed', 'cancelled')
          AND COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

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
$$;

CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_missed_year()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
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
        SELECT
            id,
            user_id,
            title,
            CASE
                WHEN COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
                THEN (SUBSTRING(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')) FROM 1 FOR 10))::date
                ELSE NULL
            END AS due_date,
            COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.bucket_models
        WHERE COALESCE(metadata->>'status', '') NOT IN ('completed', 'missed', 'cancelled')
          AND COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
    LOOP
        v_tz := internal.fn_get_user_tz(v_bucket.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_current_year := EXTRACT(YEAR FROM v_local_now)::INT;
        v_bucket_year := EXTRACT(YEAR FROM v_bucket.due_date)::INT;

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
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_deadlines() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_notify_bucket_deadlines() TO postgres, service_role;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_status() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_notify_bucket_status() TO postgres, service_role;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_overdue_evening() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_notify_bucket_overdue_evening() TO postgres, service_role;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_missed_year() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_notify_bucket_missed_year() TO postgres, service_role;

-- Harden search_path across day_task / diary / long_goal / weekly_task notification helpers
ALTER FUNCTION internal.fn_process_day_task_reminders() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_day_task_feedback() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_day_task_overdue_hourly() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_day_task_status() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.trg_notify_day_task_verification_failed() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_diary_evening_reminder() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.trg_notify_diary_milestone() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_diary_locked_soon() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_long_goal_deadlines() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.trg_notify_long_goal_milestones() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_process_long_goal_reminders() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_long_goal_feedback() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_long_goal_overdue_daily() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_long_goal_status() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_long_goal_week_complete() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_process_weekly_task_reminders() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_weekly_task_feedback() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_weekly_task_deadlines() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_weekly_task_status() SET search_path = public, internal, pg_temp;
ALTER FUNCTION internal.fn_notify_weekly_task_completion() SET search_path = public, internal, pg_temp;

DO $$
BEGIN
    RAISE NOTICE '✅ Personal module deep audit hardening migration complete.';
END $$;
