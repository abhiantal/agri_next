-- ============================================================
-- Migration: Diary Entries Audit & Hardening (Safe, Idempotent, Additive)
-- Date: 2026-11-25
-- Purpose:
--   1. Tighten public.diary_entries RLS policies unconditionally (`DROP POLICY IF EXISTS`
--      + `CREATE POLICY`) so:
--      - `diary_entries_shared_read` verifies `post_type = 'diary_entry'` and
--        `COALESCE(p.visibility, 'public') IN ('public', 'followers')` when accessed via posts.
--      - `diary_entries_select_shared` supports both legacy `shared_with` array and
--        Dart `share_analytics.shared_with_users` (non-revoked recipients).
--   2. Harden `public.calculate_diary_metadata()` so empty content returns `word_count = 0`
--      instead of 1 from `regexp_split_to_array('', '\s+')`.
--   3. Harden `diary_notifications.sql`:
--      - Deduplicate `fn_notify_diary_evening_reminder` and `fn_notify_diary_locked_soon`
--        against both `public.notification_queue` and `public.notifications`.
--      - Guard regex `'^\d+$'` before `::int` casts on `streaks->'current'->>'days'` and
--        `data->>'days'` in `internal.trg_notify_diary_milestone()`.
--   4. Align `internal.fn_guard_diary_entry_billing()` monthly quota window with the user's
--      local timezone via `internal.fn_get_user_tz(NEW.user_id)`.
--   5. Guard `storage_diary_media_read` path segment length before indexing `[2]`.
-- Notes:
--   - Zero tables, columns, or functions dropped; zero user data modified.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. Hardened RLS Policies on public.diary_entries
-- ============================================================
ALTER TABLE public.diary_entries ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    DROP POLICY IF EXISTS "diary_entries_select_own" ON public.diary_entries;
    CREATE POLICY "diary_entries_select_own" ON public.diary_entries
        FOR SELECT USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "diary_entries_insert_own" ON public.diary_entries;
    CREATE POLICY "diary_entries_insert_own" ON public.diary_entries
        FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "diary_entries_update_own" ON public.diary_entries;
    CREATE POLICY "diary_entries_update_own" ON public.diary_entries
        FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "diary_entries_delete_own" ON public.diary_entries;
    CREATE POLICY "diary_entries_delete_own" ON public.diary_entries
        FOR DELETE USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "diary_entries_select_shared" ON public.diary_entries;
    CREATE POLICY "diary_entries_select_shared" ON public.diary_entries
        FOR SELECT USING (
            share_info->>'is_shared' = 'true'
            AND (
                (
                    jsonb_typeof(share_info->'shared_with') = 'array'
                    AND share_info->'shared_with' @> to_jsonb(auth.uid()::text)
                )
                OR EXISTS (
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
        );

    DROP POLICY IF EXISTS "diary_entries_shared_read" ON public.diary_entries;
    CREATE POLICY "diary_entries_shared_read" ON public.diary_entries
        FOR SELECT USING (
            EXISTS (
                SELECT 1 FROM public.posts p
                WHERE p.source_id = diary_entries.id
                  AND p.post_type = 'diary_entry'
                  AND COALESCE(p.visibility, 'public') IN ('public', 'followers')
            )
            OR internal.is_shared_in_my_chats(id, 'diary_entry')
        );
END $$;

-- ============================================================
-- 2. Harden public.calculate_diary_metadata()
-- ============================================================
CREATE OR REPLACE FUNCTION public.calculate_diary_metadata()
RETURNS TRIGGER
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_trimmed_text TEXT;
    word_count INTEGER;
    has_attachments BOOLEAN;
BEGIN
    v_trimmed_text := trim(COALESCE(NEW.content->>'feedback_text', NEW.content::text, ''));

    IF v_trimmed_text = '' OR NEW.content IS NULL THEN
        word_count := 0;
    ELSE
        word_count := COALESCE(
            array_length(
                regexp_split_to_array(v_trimmed_text, '\s+'),
                1
            ),
            0
        );
    END IF;

    has_attachments := jsonb_typeof(NEW.attachments) = 'array' AND jsonb_array_length(NEW.attachments) > 0;

    NEW.metadata := COALESCE(NEW.metadata, '{}'::jsonb);
    NEW.metadata := jsonb_set(NEW.metadata, '{word_count}', to_jsonb(word_count));
    NEW.metadata := jsonb_set(NEW.metadata, '{has_attachments}', to_jsonb(has_attachments));

    RETURN NEW;
END;
$$;

-- ============================================================
-- 3. Harden Diary Notifications Engine
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_diary_evening_reminder()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

        IF v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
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

CREATE OR REPLACE FUNCTION internal.trg_notify_diary_milestone()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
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

CREATE OR REPLACE FUNCTION internal.fn_notify_diary_locked_soon()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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

        IF v_local_hour = 23 AND v_local_min >= 30 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.diary_entries d
                WHERE d.user_id = v_user.user_id
                  AND d.entry_date = v_local_now::DATE
            ) THEN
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

REVOKE EXECUTE ON FUNCTION internal.fn_notify_diary_evening_reminder() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_diary_locked_soon() FROM public, anon, authenticated;

-- ============================================================
-- 4. Harden Diary Billing Guard (User-Timezone Month Boundary)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_diary_entry_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_tier TEXT;
    v_entry_count INT := 0;
    v_tz TEXT;
    v_local_today DATE;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    IF EXISTS (SELECT 1 FROM public.diary_entries WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('pro', 'ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    v_tz := COALESCE(internal.fn_get_user_tz(NEW.user_id), 'UTC');
    v_local_today := (NOW() AT TIME ZONE v_tz)::DATE;

    SELECT COUNT(*) INTO v_entry_count
    FROM public.diary_entries
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND entry_date >= date_trunc('month', v_local_today)::DATE
      AND entry_date < (date_trunc('month', v_local_today) + INTERVAL '1 month')::DATE;

    IF v_tier = 'free' AND v_entry_count >= 15 THEN
        RAISE EXCEPTION 'Personal Diary limit reached: Free Starter accounts allow up to 15 diary entries per month. Upgrade to Pro for unlimited journaling.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_diary_entry_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_diary_entry_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- 5. Harden storage_diary_media_read path segment check
-- ============================================================
DROP POLICY IF EXISTS "storage_diary_media_read" ON storage.objects;
CREATE POLICY "storage_diary_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'diary-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
        OR (
            array_length(string_to_array(name, '/'), 1) >= 2
            AND EXISTS (
                SELECT 1 FROM public.diary_entries
                WHERE id::text = (string_to_array(name, '/'))[2]
            )
        )
    )
);
