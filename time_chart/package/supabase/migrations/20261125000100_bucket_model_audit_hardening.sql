-- ============================================================
-- Migration: Bucket Model Audit & Hardening (Safe, Idempotent, Additive)
-- Date: 2026-11-25
-- Purpose:
--   1. Align SQL notification queries with Dart snake_case `timeline->>'due_date'`
--      while preserving backward-compatible fallback to `timeline->>'dueDate'`.
--   2. Fix `COALESCE(metadata->>'status', '')` NULL-handling in NOT IN filters.
--   3. Guard JSONB array typing on `checklist` in milestone/status functions &
--      `gamified_rewards` (supports both JSON array `[...]` and `{"items": [...]}`).
--   4. Fix `dashboard_notifications` bucket check (replace nonexistent `indicators`
--      column with `metadata->>'status'` and `due_date`/`dueDate`/`target_date`).
--   5. Tighten `bucket_models_shared_read` RLS to require matching `source_type`
--      and non-private post visibility, plus existing chat-share helper.
--   6. Extend `trg_guard_bucket_model_billing` to `BEFORE INSERT OR UPDATE` and
--      exclude `'missed'` buckets from active quota counts.
-- Notes:
--   - Zero tables, columns, or functions dropped; zero user data modified.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. Tighten shared read RLS on public.bucket_models
-- ============================================================
DROP POLICY IF EXISTS "bucket_models_shared_read" ON public.bucket_models;
CREATE POLICY "bucket_models_shared_read" ON public.bucket_models
    FOR SELECT USING (
        EXISTS (
            SELECT 1
            FROM public.posts p
            WHERE p.source_id = bucket_models.id
              AND p.source_type = 'bucket_model'
              AND COALESCE(p.visibility, 'public') IN ('public', 'followers')
        )
        OR internal.is_shared_in_my_chats(id, 'bucket_model')
    );

-- ============================================================
-- 2. Harden active bucket partial index & billing quota trigger (INSERT + UPDATE)
-- ============================================================
DROP INDEX IF EXISTS public.idx_bucket_models_user_active;
CREATE INDEX IF NOT EXISTS idx_bucket_models_user_active
    ON public.bucket_models(user_id)
    WHERE (metadata->>'status' NOT IN ('completed', 'cancelled', 'missed') OR metadata->>'status' IS NULL);

CREATE OR REPLACE FUNCTION internal.fn_guard_bucket_model_billing()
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

    IF COALESCE(NEW.metadata->>'status', '') IN ('completed', 'cancelled', 'missed') THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE'
       AND COALESCE(OLD.metadata->>'status', '') NOT IN ('completed', 'cancelled', 'missed')
       AND OLD.user_id IS NOT DISTINCT FROM NEW.user_id THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    SELECT COUNT(*) INTO v_active_count
    FROM public.bucket_models
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND (metadata->>'status' NOT IN ('completed', 'cancelled', 'missed') OR metadata->>'status' IS NULL);

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 active bucket list. Upgrade to Pro for 3, or Ultimate for unlimited lifetime ambitions.';
    ELSIF v_tier = 'pro' AND v_active_count >= 3 THEN
        RAISE EXCEPTION 'Pro plan allows up to 3 active bucket lists. Upgrade to Ultimate for unlimited lifetime bucket lists.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_bucket_model_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_bucket_model_billing() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_guard_bucket_model_billing ON public.bucket_models;
CREATE TRIGGER trg_guard_bucket_model_billing
    BEFORE INSERT OR UPDATE ON public.bucket_models
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_bucket_model_billing();

-- ============================================================
-- 3. Hardened Bucket Notification Functions & Triggers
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
        WHERE COALESCE(b.metadata->>'status', '') NOT IN ('completed', 'missed', 'cancelled')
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
        SELECT
            id,
            user_id,
            title,
            NULLIF(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')), '')::date AS due_date,
            COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.bucket_models
        WHERE COALESCE(metadata->>'status', '') NOT IN ('completed', 'missed', 'cancelled')
          AND NULLIF(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')), '') IS NOT NULL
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

CREATE OR REPLACE FUNCTION internal.trg_notify_bucket_milestones()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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
        SELECT
            id,
            user_id,
            title,
            NULLIF(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')), '')::date AS due_date,
            checklist,
            COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.bucket_models
        WHERE NULLIF(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')), '') IS NOT NULL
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

CREATE OR REPLACE FUNCTION internal.trg_notify_bucket_reward_tier()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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
        SELECT
            id,
            user_id,
            title,
            NULLIF(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')), '')::date AS due_date,
            COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.bucket_models
        WHERE COALESCE(metadata->>'status', '') NOT IN ('completed', 'missed', 'cancelled')
          AND NULLIF(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')), '') IS NOT NULL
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
        SELECT
            id,
            user_id,
            title,
            NULLIF(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')), '')::date AS due_date,
            COALESCE(metadata, '{}'::jsonb) AS metadata
        FROM public.bucket_models
        WHERE COALESCE(metadata->>'status', '') NOT IN ('completed', 'missed', 'cancelled')
          AND NULLIF(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', '')), '') IS NOT NULL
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
        SELECT b.id, b.user_id, b.title, COALESCE(b.metadata, '{}'::jsonb) AS metadata
        FROM public.bucket_models b
        WHERE COALESCE(b.metadata->>'status', '') NOT IN ('completed', 'missed', 'cancelled')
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

REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_morning() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_deadlines() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_status() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_overdue_evening() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_missed_year() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_reminder() FROM public, anon, authenticated;

-- ============================================================
-- 4. Hardened Dashboard Morning Activity Check (bucket_models schema fix)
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

        v_has_tasks_today := EXISTS (
            SELECT 1 FROM public.day_tasks
            WHERE user_id = v_user.user_id
              AND (timeline->>'task_date')::date = v_local_now::DATE
              AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'deleted', 'archived')
            UNION ALL
            SELECT 1 FROM public.bucket_models
            WHERE user_id = v_user.user_id
              AND NULLIF(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), NULLIF(timeline->>'target_date', '')), '')::date = v_local_now::DATE
              AND COALESCE(metadata->>'status', '') NOT IN ('cancelled', 'deleted', 'archived')
            UNION ALL
            SELECT 1 FROM public.diary_entries
            WHERE user_id = v_user.user_id
              AND entry_date = v_local_now::DATE
        );

        -- A. 7:00 AM WINDOW (07:00 to 11:59 local)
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
                        user_id, type, data, expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object('screen', '/dashboard', 'target_id', v_user.user_id, 'time_of_day', '7am'),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;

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
                                user_id, type, data, expires_at
                            ) VALUES (
                                v_user.user_id,
                                'dashboard_streak_lost',
                                jsonb_build_object('screen', '/dashboard', 'target_id', v_user.user_id),
                                v_expires_at
                            );
                            v_count := v_count + 1;
                        END IF;
                    END IF;
                END IF;
            END IF;
        END IF;

        -- B. 12:00 PM WINDOW (12:00 to 14:59 local)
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
                        user_id, type, data, expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object('screen', '/dashboard', 'target_id', v_user.user_id, 'time_of_day', '12pm'),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;

        -- C. 3:00 PM WINDOW (15:00 to 16:59 local)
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
                        user_id, type, data, expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object('screen', '/dashboard', 'target_id', v_user.user_id, 'time_of_day', '3pm'),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;
            END IF;
        END IF;

        -- D. 5:00 PM WINDOW (17:00 to 20:59 local)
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
                        user_id, type, data, expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object('screen', '/dashboard', 'target_id', v_user.user_id, 'time_of_day', '5pm'),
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

REVOKE EXECUTE ON FUNCTION internal.fn_notify_no_tasks_morning() FROM public, anon, authenticated;

-- ============================================================
-- 5. Hardened Streak Progress Check (JSON array + items checklist support)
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
          COALESCE(indicators->>'status', '') = 'completed'
          OR COALESCE(weekly_info->>'completed_days', '0')::int >= 5
          OR COALESCE(jsonb_array_length(weekly_info->'days'), 0) >= 5
      )
      AND (
          COALESCE((metadata->>'ai_verified')::boolean, false) = TRUE
          OR metadata->'insights' IS NOT NULL
          OR weekly_info IS NOT NULL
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
