-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/dashboard_notifications.sql
-- MODULE: Dashboard / Analytics (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. dashboard_new_reward     -- when a user earns any new reward
--   2. dashboard_streak_lost    -- 7 AM local, when a streak is officially broken
--   3. dashboard_no_activity    -- 7 AM, 12 PM, 3 PM, 5 PM local, if no tasks scheduled today
--   4. dashboard_streak_warning -- 7 PM local, if streak is at risk
--   5. dashboard_streak_status  -- positive streak status update confirming consistency
--   6. dashboard_monthly_report -- monthly at 7 AM, based on signup anniversary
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

    -- 1. Try public.user_profiles.timezone (primary source updated by app / LocationTimezoneService)
    BEGIN
        SELECT timezone INTO v_tz
        FROM public.user_profiles
        WHERE user_id = p_user_id;

        IF v_tz IS NOT NULL AND v_tz <> '' AND v_tz <> 'auto' AND v_tz <> 'UTC' THEN
            RETURN v_tz;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    -- 2. Try public.user_settings.localization->>'timezone'
    BEGIN
        SELECT NULLIF(localization->>'timezone', 'auto') INTO v_tz
        FROM public.user_settings
        WHERE user_id = p_user_id;

        IF v_tz IS NOT NULL AND v_tz <> '' AND v_tz <> 'auto' AND v_tz <> 'UTC' THEN
            RETURN v_tz;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    -- 3. If explicit timezone was 'UTC' and user specifically selected it, return UTC, else Asia/Kolkata default
    IF v_tz = 'UTC' THEN
        RETURN 'UTC';
    END IF;

    RETURN 'Asia/Kolkata';
EXCEPTION WHEN OTHERS THEN
    RETURN 'Asia/Kolkata';
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

-- ============================================================
-- 1. dashboard_new_reward (event-driven trigger)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_reward_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old_count INT := 0;
    v_new_count INT := 0;
    v_reward_msg TEXT;
BEGIN
    v_old_count := COALESCE((OLD.rewards->'summary'->>'total_rewards_earned')::int, 0);
    v_new_count := COALESCE((NEW.rewards->'summary'->>'total_rewards_earned')::int, 0);

    IF v_new_count > v_old_count THEN
        SELECT message INTO v_reward_msg
        FROM jsonb_to_recordset(NEW.recent_activity) AS x(action TEXT, message TEXT)
        WHERE action = 'reward_earned'
        ORDER BY message DESC
        LIMIT 1;

        -- Prevent duplicate notification if a specific reward notification was already queued within 15 seconds
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type IN ('bucket_reward_tier_earned', 'subscription_streak_reward_unlocked')
              AND created_at >= NOW() - INTERVAL '15 seconds'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'dashboard_new_reward',
                jsonb_build_object(
                    'screen', '/dashboard',
                    'target_id', NEW.user_id,
                    'reward', COALESCE(v_reward_msg, 'Reward')
                ),
                NOW() + INTERVAL '3 days'
            );
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_pa_reward_notification ON public.performance_analytics;
CREATE TRIGGER trg_pa_reward_notification
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    WHEN (OLD.rewards IS DISTINCT FROM NEW.rewards)
    EXECUTE FUNCTION internal.handle_reward_notification();

-- ============================================================
-- 2. dashboard_streak_lost (7 AM) + 3. dashboard_no_activity (7 AM, 12 PM, 3 PM, 5 PM local)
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
            COALESCE(a.streaks, '{}'::jsonb) AS streaks,
            COALESCE(a.metadata, '{}'::jsonb) AS metadata
        FROM public.user_profiles p
        LEFT JOIN public.performance_analytics a ON p.user_id = a.user_id
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;

        -- Check if user actually has any scheduled day tasks, targeted buckets, or diary for today
        -- Note: Excludes long_goals and weekly_tasks containers spanning months/years
        v_has_tasks_today := EXISTS (
            -- Day tasks scheduled for today
            SELECT 1 FROM public.day_tasks
            WHERE user_id = v_user.user_id
              AND (timeline->>'task_date')::date = v_local_now::DATE
              AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'deleted', 'archived')
            UNION ALL
            -- Bucket models targeting today
            SELECT 1 FROM public.bucket_models
            WHERE user_id = v_user.user_id
              AND (timeline->>'target_date')::date = v_local_now::DATE
              AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'deleted', 'archived')
            UNION ALL
            -- Diary entries written today
            SELECT 1 FROM public.diary_entries
            WHERE user_id = v_user.user_id
              AND entry_date = v_local_now::DATE
        );

        -- -----------------------------------------------------------------
        -- A. 7:00 AM WINDOW (07:00 to 11:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 7 AND v_local_hour < 12 THEN
            IF (v_user.metadata->>'last_no_activity_7am_date' IS NULL OR 
                (v_user.metadata->>'last_no_activity_7am_date')::date < v_local_now::DATE) AND
               (v_user.metadata->>'last_dashboard_morning_notified_date' IS NULL OR 
                (v_user.metadata->>'last_dashboard_morning_notified_date')::date < v_local_now::DATE) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '12 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '7am'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;

                -- Check if streak was lost yesterday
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
                            user_id,
                            type,
                            data,
                            expires_at
                        ) VALUES (
                            v_user.user_id,
                            'dashboard_streak_lost',
                            jsonb_build_object(
                                'screen', '/dashboard',
                                'target_id', v_user.user_id
                            ),
                            v_expires_at
                        );
                        v_count := v_count + 1;
                    END IF;
                END IF;

                -- Mark 7am notification as dispatched today
                INSERT INTO public.performance_analytics (user_id, metadata)
                VALUES (v_user.user_id, jsonb_build_object('last_no_activity_7am_date', v_local_now::DATE, 'last_dashboard_morning_notified_date', v_local_now::DATE))
                ON CONFLICT (user_id) DO UPDATE
                SET metadata = COALESCE(public.performance_analytics.metadata, '{}'::jsonb) || jsonb_build_object('last_no_activity_7am_date', v_local_now::DATE, 'last_dashboard_morning_notified_date', v_local_now::DATE);
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- B. 12:00 PM WINDOW (12:00 to 14:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 12 AND v_local_hour < 15 THEN
            IF (v_user.metadata->>'last_no_activity_12pm_date' IS NULL OR 
                (v_user.metadata->>'last_no_activity_12pm_date')::date < v_local_now::DATE) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '15 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '12pm'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;

                -- Mark 12pm notification as dispatched today
                INSERT INTO public.performance_analytics (user_id, metadata)
                VALUES (v_user.user_id, jsonb_build_object('last_no_activity_12pm_date', v_local_now::DATE))
                ON CONFLICT (user_id) DO UPDATE
                SET metadata = COALESCE(public.performance_analytics.metadata, '{}'::jsonb) || jsonb_build_object('last_no_activity_12pm_date', v_local_now::DATE);
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- C. 3:00 PM WINDOW (15:00 to 16:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 15 AND v_local_hour < 17 THEN
            IF (v_user.metadata->>'last_no_activity_3pm_date' IS NULL OR 
                (v_user.metadata->>'last_no_activity_3pm_date')::date < v_local_now::DATE) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '17 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '3pm'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;

                -- Mark 3pm notification as dispatched today
                INSERT INTO public.performance_analytics (user_id, metadata)
                VALUES (v_user.user_id, jsonb_build_object('last_no_activity_3pm_date', v_local_now::DATE, 'last_dashboard_afternoon_notified_date', v_local_now::DATE))
                ON CONFLICT (user_id) DO UPDATE
                SET metadata = COALESCE(public.performance_analytics.metadata, '{}'::jsonb) || jsonb_build_object('last_no_activity_3pm_date', v_local_now::DATE, 'last_dashboard_afternoon_notified_date', v_local_now::DATE);
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- D. 5:00 PM WINDOW (17:00 to 20:59 local)
        -- -----------------------------------------------------------------
        IF v_local_hour >= 17 AND v_local_hour < 21 THEN
            IF (v_user.metadata->>'last_no_activity_5pm_date' IS NULL OR 
                (v_user.metadata->>'last_no_activity_5pm_date')::date < v_local_now::DATE) THEN

                v_expires_at := (v_local_now::DATE + INTERVAL '21 hours')::TIMESTAMP AT TIME ZONE v_tz;

                IF NOT v_has_tasks_today THEN
                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_no_activity',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'time_of_day', '5pm'
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;

                -- Mark 5pm notification as dispatched today
                INSERT INTO public.performance_analytics (user_id, metadata)
                VALUES (v_user.user_id, jsonb_build_object('last_no_activity_5pm_date', v_local_now::DATE))
                ON CONFLICT (user_id) DO UPDATE
                SET metadata = COALESCE(public.performance_analytics.metadata, '{}'::jsonb) || jsonb_build_object('last_no_activity_5pm_date', v_local_now::DATE);
            END IF;
        END IF;

    END LOOP;

    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 4. dashboard_streak_warning (7:00 PM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_streak_risk_evening()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_has_streak BOOLEAN;
    v_activity_today BOOLEAN;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT user_id, today, streaks, metadata
        FROM public.performance_analytics
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 PM local window (19:00 - 19:14)
        IF v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
            IF (v_user.metadata->>'last_dashboard_evening_notified_date' IS NULL OR 
                (v_user.metadata->>'last_dashboard_evening_notified_date')::date < v_local_now::DATE) THEN

                v_has_streak := COALESCE((v_user.streaks->'current'->>'days')::int, 0) > 0;

                v_activity_today := EXISTS (
                    SELECT 1 FROM public.day_tasks
                    WHERE user_id = v_user.user_id
                      AND (timeline->>'task_date')::date = v_local_now::DATE
                      AND (metadata->>'is_complete')::boolean = true
                    UNION ALL
                    SELECT 1 FROM public.diary_entries
                    WHERE user_id = v_user.user_id
                      AND entry_date = v_local_now::DATE
                );

                IF v_has_streak AND NOT v_activity_today THEN
                    -- EXPIRES AT MIDNIGHT (user local time)
                    v_expires_at := (v_local_now::DATE + INTERVAL '1 day')::TIMESTAMP AT TIME ZONE v_tz;

                    INSERT INTO public.notification_queue (
                        user_id,
                        type,
                        data,
                        expires_at
                    ) VALUES (
                        v_user.user_id,
                        'dashboard_streak_warning',
                        jsonb_build_object(
                            'screen', '/dashboard',
                            'target_id', v_user.user_id,
                            'is_free_tier', (internal.fn_get_user_active_tier(v_user.user_id) = 'free')
                        ),
                        v_expires_at
                    );
                    v_count := v_count + 1;
                END IF;

                UPDATE public.performance_analytics
                SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_dashboard_evening_notified_date', v_local_now::DATE)
                WHERE user_id = v_user.user_id;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. dashboard_monthly_report (anniversary based, 7:00 AM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_monthly_report_morning()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_local_min INT;
    v_months_notified INT;
    v_target_date DATE;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT p.user_id, p.metadata, u.created_at
        FROM public.performance_analytics p
        JOIN public.user_profiles u ON p.user_id = u.user_id
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
        v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

        -- 7:00 AM local window (07:00 - 07:14)
        IF v_local_hour = 7 AND v_local_min BETWEEN 0 AND 14 THEN
            v_months_notified := COALESCE((v_user.metadata->>'monthly_report_count')::int, 0);
            v_target_date := (v_user.created_at + ((v_months_notified + 1) || ' month')::interval)::date;

            IF v_local_now::DATE >= v_target_date THEN
                v_expires_at := (v_local_now::DATE + INTERVAL '2 days')::TIMESTAMP AT TIME ZONE v_tz;

                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    v_user.user_id,
                    'dashboard_monthly_report',
                    jsonb_build_object(
                        'screen', '/modulesSettingsScreen',
                        'target_id', v_user.user_id
                    ),
                    v_expires_at
                );

                UPDATE public.performance_analytics
                SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('monthly_report_count', v_months_notified + 1)
                WHERE user_id = v_user.user_id;

                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 6. dashboard_streak_status (Event-driven when streak is maintained/increased)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_streak_status_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old_days INT := 0;
    v_new_days INT := 0;
BEGIN
    v_old_days := COALESCE((OLD.streaks->'current'->>'days')::int, 0);
    v_new_days := COALESCE((NEW.streaks->'current'->>'days')::int, 0);

    -- Fire when current streak increases and is at least 2 days
    IF v_new_days > v_old_days AND v_new_days >= 2 THEN
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'dashboard_streak_status',
            jsonb_build_object(
                'screen', '/dashboard',
                'target_id', NEW.user_id,
                'streak_days', v_new_days
            ),
            NOW() + INTERVAL '1 day'
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_pa_streak_status ON public.performance_analytics;
CREATE TRIGGER trg_pa_streak_status
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    WHEN (OLD.streaks IS DISTINCT FROM NEW.streaks)
    EXECUTE FUNCTION internal.handle_streak_status_notification();

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_no_tasks_morning() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_streak_risk_evening() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_monthly_report_morning() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Dashboard Notifications: pure-event triggers with zero hardcoded copy';
END $$;