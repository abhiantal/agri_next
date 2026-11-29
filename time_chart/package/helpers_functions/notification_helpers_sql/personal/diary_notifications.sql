-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/personal/diary_notifications.sql
-- MODULE: Diary (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. diary_evening_reminder -- one reminder at 7:00 PM if today's entry is missing
--   2. diary_streak_milestone -- on streak milestones (7, 30, 100, 365 days)
--   3. diary_locked_soon      -- ~30 min before midnight (23:30), only if today's entry is missing
--
-- ZERO DUPLICATION: SQL emits raw event data only. All copy, emojis,
-- localization, and Nova TTS are rendered client-side by Dart.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- Note: internal.fn_get_user_tz() is centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- 1. diary_evening_reminder (Single reminder at 7:00 PM local time)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_diary_evening_reminder()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT DISTINCT u.user_id
        FROM public.user_settings u
        WHERE (
            internal.fn_get_user_active_tier(u.user_id) != 'free'
            OR (
                SELECT COUNT(*) FROM public.diary_entries de
                WHERE de.user_id = u.user_id
                  AND de.entry_date >= date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE)::DATE
                  AND de.entry_date < (date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE) + INTERVAL '1 month')::DATE
            ) < 15
        )
          AND NOT EXISTS (
            SELECT 1 FROM public.notification_queue q
            WHERE q.user_id = u.user_id
              AND q.type = 'diary_evening_reminder'
              AND q.created_at >= (NOW() - INTERVAL '12 hours')
        )
          AND NOT EXISTS (
            SELECT 1 FROM public.notifications n
            WHERE n.user_id = u.user_id
              AND n.notification_info->>'type' = 'diary_evening_reminder'
              AND n.created_at >= (NOW() - INTERVAL '12 hours')
        )
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 PM local window (19:00 - 19:14)
        IF v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
            -- Check if today's entry is missing in user's local date
            IF NOT EXISTS (
                SELECT 1 FROM public.diary_entries d
                WHERE d.user_id = v_user.user_id
                  AND d.entry_date = v_local_now::DATE
            ) THEN
                v_expires_at := (v_local_now::DATE + INTERVAL '23 hours 59 minutes')::TIMESTAMP AT TIME ZONE v_tz;

                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_user.user_id,
                    'diary_evening_reminder',
                    jsonb_build_object(
                        'screen', 'diary_dashboard',
                        'target_id', v_user.user_id,
                        'entry_date', v_local_now::DATE,
                        'title', 'Diary',
                        'item_name', 'Diary',
                        'task_name', 'Diary'
                    ),
                    v_expires_at
                );
                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('reminders_sent', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. diary_streak_milestone (7 / 30 / 100 / 365 days)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_diary_milestone()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_days_text TEXT;
    v_streak_days INT := 0;
BEGIN
    SELECT streaks->'current'->>'days' INTO v_days_text
    FROM public.performance_analytics
    WHERE user_id = NEW.user_id;

    IF v_days_text IS NOT NULL AND v_days_text ~ '^\d+$' THEN
        v_streak_days := v_days_text::int;
    END IF;

    IF v_streak_days IN (7, 30, 100, 365) THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue q
            WHERE q.user_id = NEW.user_id
              AND q.type = 'diary_streak_milestone'
              AND (q.data->>'days') ~ '^\d+$'
              AND (q.data->>'days')::int = v_streak_days
              AND q.created_at >= CURRENT_DATE
        ) AND NOT EXISTS (
            SELECT 1 FROM public.notifications n
            WHERE n.user_id = NEW.user_id
              AND n.notification_info->>'type' = 'diary_streak_milestone'
              AND (n.notification_info->'data'->>'days') ~ '^\d+$'
              AND (n.notification_info->'data'->>'days')::int = v_streak_days
              AND n.created_at >= CURRENT_DATE
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'diary_streak_milestone',
                jsonb_build_object(
                    'screen', 'diary_dashboard',
                    'target_id', NEW.user_id,
                    'days', v_streak_days
                ),
                NOW() + INTERVAL '2 days'
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_diary_milestone ON public.diary_entries;
CREATE TRIGGER trg_notify_diary_milestone
    AFTER INSERT ON public.diary_entries
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_diary_milestone();

-- ============================================================
-- 3. diary_locked_soon (~30 min before midnight, only if missing)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_diary_locked_soon()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT DISTINCT u.user_id
        FROM public.user_settings u
        WHERE (
            internal.fn_get_user_active_tier(u.user_id) != 'free'
            OR (
                SELECT COUNT(*) FROM public.diary_entries de
                WHERE de.user_id = u.user_id
                  AND de.entry_date >= date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE)::DATE
                  AND de.entry_date < (date_trunc('month', (NOW() AT TIME ZONE internal.fn_get_user_tz(u.user_id))::DATE) + INTERVAL '1 month')::DATE
            ) < 15
        )
          AND NOT EXISTS (
            SELECT 1 FROM public.notification_queue q
            WHERE q.user_id = u.user_id
              AND q.type = 'diary_locked_soon'
              AND q.created_at >= (NOW() - INTERVAL '12 hours')
        )
          AND NOT EXISTS (
            SELECT 1 FROM public.notifications n
            WHERE n.user_id = u.user_id
              AND n.notification_info->>'type' = 'diary_locked_soon'
              AND n.created_at >= (NOW() - INTERVAL '12 hours')
        )
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 11:30 PM local window (23:30 - 23:59)
        IF v_local_hour = 23 AND v_local_min >= 30 THEN
            -- Check if today's entry is missing in user's local date
            IF NOT EXISTS (
                SELECT 1 FROM public.diary_entries d 
                WHERE d.user_id = v_user.user_id 
                  AND d.entry_date = v_local_now::DATE
            ) THEN
                -- EXPIRES AT MIDNIGHT EXACTLY: (today + 1 day at 00:00:00 local time)
                v_expires_at := (v_local_now::DATE + INTERVAL '1 day')::TIMESTAMP AT TIME ZONE v_tz;

                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_user.user_id,
                    'diary_locked_soon',
                    jsonb_build_object(
                        'screen', 'diaryCreate',
                        'target_id', v_user.user_id,
                        'entry_date', v_local_now::DATE,
                        'title', 'Diary',
                        'item_name', 'Diary',
                        'task_name', 'Diary'
                    ),
                    v_expires_at
                );
                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('locked_soon_notified', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_diary_evening_reminder() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_diary_locked_soon() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Diary Notifications: pure-event triggers with zero hardcoded copy';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ diary notifications engine ready';
END $$;
