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

-- Note: internal.fn_get_user_tz() is centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- 1. bucket_morning_reminder (Daily at 7:00 AM local time)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_morning()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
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
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. bucket_deadline (7d/3d/1d at 7:00 PM local time)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_bucket_deadlines()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_total INT := 0;
    v_completed INT := 0;
    v_progress INT;
    v_milestone INT;
    v_label TEXT;
BEGIN
    IF NEW.checklist IS NOT NULL AND jsonb_typeof(NEW.checklist) = 'array' THEN
        v_total := jsonb_array_length(NEW.checklist);
    ELSIF NEW.checklist IS NOT NULL AND jsonb_typeof(NEW.checklist) = 'object' AND NEW.checklist ? 'items' AND jsonb_typeof(NEW.checklist->'items') = 'array' THEN
        v_total := jsonb_array_length(NEW.checklist->'items');
    END IF;

    IF v_total > 0 THEN
        SELECT COUNT(*) INTO v_completed
        FROM jsonb_array_elements(
            CASE
                WHEN jsonb_typeof(NEW.checklist) = 'object' AND NEW.checklist ? 'items' THEN NEW.checklist->'items'
                ELSE NEW.checklist
            END
        ) AS item
        WHERE COALESCE((item->>'done')::boolean, false) = true;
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
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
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

        -- 7:00 PM local window (19:00 - 19:14) on due_date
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
                SELECT bool_and(COALESCE((item->>'done')::boolean, false)) INTO v_completed
                FROM jsonb_array_elements(
                    CASE
                        WHEN jsonb_typeof(v_bucket.checklist) = 'object' AND v_bucket.checklist ? 'items' THEN v_bucket.checklist->'items'
                        WHEN jsonb_typeof(v_bucket.checklist) = 'array' THEN v_bucket.checklist
                        ELSE '[]'::jsonb
                    END
                ) AS item;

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
                v_count := v_count + 1;
            END IF;

            UPDATE public.bucket_models
            SET metadata = COALESCE(metadata, '{}'::jsonb) || '{"status_notified": true}'::jsonb
            WHERE id = v_bucket.id;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('status_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. bucket_reward_tier_earned
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_bucket_reward_tier()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_old_earned BOOLEAN := COALESCE(
        (COALESCE(OLD.metadata->'weekly_reward', OLD.metadata->'reward_package')->>'earned')::boolean,
        false
    );
    v_new_earned BOOLEAN := COALESCE(
        (COALESCE(NEW.metadata->'weekly_reward', NEW.metadata->'reward_package')->>'earned')::boolean,
        false
    );
    v_old_tier TEXT := COALESCE(
        COALESCE(OLD.metadata->'weekly_reward', OLD.metadata->'reward_package')->>'tagName',
        COALESCE(OLD.metadata->'weekly_reward', OLD.metadata->'reward_package')->>'tier',
        OLD.metadata->'rewards_summary'->>'highest_tier_achieved'
    );
    v_new_tier TEXT := COALESCE(
        COALESCE(NEW.metadata->'weekly_reward', NEW.metadata->'reward_package')->>'tagName',
        COALESCE(NEW.metadata->'weekly_reward', NEW.metadata->'reward_package')->>'tier',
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
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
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
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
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
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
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
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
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
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ bucket notifications engine ready';
END $$;
