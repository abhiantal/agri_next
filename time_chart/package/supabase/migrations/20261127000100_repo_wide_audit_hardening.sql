-- ============================================================================
-- Migration: Repository-Wide Deep Audit Hardening (Additive / Idempotent)
-- Date: 2026-11-27
-- Purpose:
--   1. Dynamically upgrade all SECURITY DEFINER functions in public/internal
--      whose search_path omits pg_temp (e.g. bare search_path=public) to
--      SET search_path = public, internal, pg_temp.
--   2. Re-apply date-safe JSONB parsing (COALESCE + YYYY-MM-DD regex + CASE)
--      across dashboard_notifications, competition_notifications, and
--      performance_analytics checklist/timeline casts to prevent SQLSTATE 22007.
--   3. Lock least-privilege EXECUTE grants on replaced internal helpers.
--   4. Verify vault secret presence without literal credentials.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ----------------------------------------------------------------------------
-- 1. Harden SECURITY DEFINER search_path across public & internal schemas
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    r RECORD;
    v_has_pg_temp BOOLEAN;
    v_is_bare BOOLEAN;
BEGIN
    FOR r IN
        SELECT p.oid,
               n.nspname,
               p.proname,
               pg_get_function_identity_arguments(p.oid) AS args,
               p.proconfig
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname IN ('public', 'internal')
          AND p.prosecdef = TRUE
          AND NOT EXISTS (
              SELECT 1 FROM pg_depend d
              WHERE d.objid = p.oid AND d.deptype = 'e'
          )
    LOOP
        v_has_pg_temp := FALSE;
        v_is_bare := FALSE;

        IF r.proconfig IS NOT NULL THEN
            SELECT EXISTS (
                SELECT 1 FROM unnest(r.proconfig) AS cfg
                WHERE cfg LIKE 'search_path=%pg_temp%'
            ) INTO v_has_pg_temp;

            SELECT EXISTS (
                SELECT 1 FROM unnest(r.proconfig) AS cfg
                WHERE cfg ~ '^search_path=(public|internal)$'
            ) INTO v_is_bare;
        END IF;

        IF r.proconfig IS NULL OR NOT v_has_pg_temp OR v_is_bare THEN
            BEGIN
                EXECUTE format(
                    'ALTER FUNCTION %I.%I(%s) SET search_path = public, internal, pg_temp',
                    r.nspname, r.proname, r.args
                );
            EXCEPTION WHEN insufficient_privilege THEN
                NULL;
            END;
        END IF;
    END LOOP;
END $$;

-- ----------------------------------------------------------------------------
-- 2. Date-safe notification engines (dashboard & competition)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION internal.fn_notify_no_tasks_morning()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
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

        -- Check if user actually has any scheduled day tasks, targeted buckets, or diary for today
        -- Note: Excludes long_goals and weekly_tasks containers spanning months/years
        v_has_tasks_today := EXISTS (
            -- Day tasks scheduled for today
            SELECT 1 FROM public.day_tasks
            WHERE user_id = v_user.user_id
              AND CASE
                    WHEN COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date
                    ELSE NULL
                  END = v_local_now::DATE
              AND COALESCE(indicators->>'status', '') NOT IN ('cancelled', 'deleted', 'archived')
            UNION ALL
            -- Bucket models targeting today
            SELECT 1 FROM public.bucket_models
            WHERE user_id = v_user.user_id
              AND CASE
                    WHEN COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), NULLIF(timeline->>'target_date', ''), '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(COALESCE(NULLIF(timeline->>'due_date', ''), NULLIF(timeline->>'dueDate', ''), NULLIF(timeline->>'target_date', '')) FROM 1 FOR 10))::date
                    ELSE NULL
                  END = v_local_now::DATE
              AND COALESCE(metadata->>'status', '') NOT IN ('cancelled', 'deleted', 'archived')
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

                -- Check if streak was lost yesterday (at 7 AM window)
                IF NOT EXISTS (
                    SELECT 1 FROM public.notification_queue
                    WHERE user_id = v_user.user_id
                      AND type = 'dashboard_streak_lost'
                      AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
                ) THEN
                    v_yesterday_active := EXISTS (
                        SELECT 1 FROM public.day_tasks
                        WHERE user_id = v_user.user_id
                          AND CASE
                                WHEN COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
                                THEN (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date
                                ELSE NULL
                              END = (v_local_now::DATE - INTERVAL '1 day')::date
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
                END IF;
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- B. 12:00 PM WINDOW (12:00 to 14:59 local)
        -- -----------------------------------------------------------------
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
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- C. 3:00 PM WINDOW (15:00 to 16:59 local)
        -- -----------------------------------------------------------------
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
            END IF;
        END IF;

        -- -----------------------------------------------------------------
        -- D. 5:00 PM WINDOW (17:00 to 20:59 local)
        -- -----------------------------------------------------------------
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
            END IF;
        END IF;

    END LOOP;

    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.fn_notify_streak_risk_evening()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_user RECORD;
    v_count INT := 0;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_hour INT;
    v_has_streak BOOLEAN;
    v_activity_today BOOLEAN;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT p.user_id, COALESCE(a.today, '{}'::jsonb) AS today, COALESCE(a.streaks, '{}'::jsonb) AS streaks
        FROM public.user_profiles p
        JOIN public.performance_analytics a ON p.user_id = a.user_id
    LOOP
        v_tz := internal.fn_get_user_tz(v_user.user_id);
        v_local_now := NOW() AT TIME ZONE v_tz;
        v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;

        -- 7:00 PM to midnight local window (19:00 - 23:59)
        IF v_local_hour >= 19 AND v_local_hour < 24 THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = v_user.user_id
                  AND type = 'dashboard_streak_warning'
                  AND created_at >= (v_local_now::DATE)::TIMESTAMP AT TIME ZONE v_tz
            ) THEN

                v_has_streak := COALESCE((v_user.streaks->'current'->>'days')::int, 0) > 0;

                v_activity_today := EXISTS (
                    SELECT 1 FROM public.day_tasks
                    WHERE user_id = v_user.user_id
                      AND CASE
                            WHEN COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
                            THEN (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date
                            ELSE NULL
                          END = v_local_now::DATE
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
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.fn_notify_competition_no_opponents()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_battle RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
BEGIN
    FOR v_battle IN
        SELECT id, user_id, title FROM public.battle_challenges
        WHERE status = 'active'
          AND member1_id IS NULL AND member2_id IS NULL
          AND member3_id IS NULL AND member4_id IS NULL
          AND member5_id IS NULL
          AND (
              metadata->>'last_no_opponents_notified_date' IS NULL
              OR CASE
                   WHEN COALESCE(metadata->>'last_no_opponents_notified_date', '') ~ '^\d{4}-\d{2}-\d{2}'
                   THEN (SUBSTRING(metadata->>'last_no_opponents_notified_date' FROM 1 FOR 10))::date
                   ELSE NULL
                 END < CURRENT_DATE
          )
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_battle.user_id);
        IF v_now >= v_seven_pm THEN
            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_battle.user_id,
                'competition_no_opponents',
                jsonb_build_object(
                    'battle_id', v_battle.id,
                    'screen', 'competitions',
                    'target_id', v_battle.id,
                    'title', v_battle.title
                ),
                v_now + INTERVAL '12 hours'
            );
            UPDATE public.battle_challenges SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_no_opponents_notified_date', CURRENT_DATE) WHERE id = v_battle.id;
            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION internal.fn_notify_competition_empty_slots()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_battle RECORD;
    v_count INT := 0;
    v_members_count INT;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
BEGIN
    FOR v_battle IN
        SELECT * FROM public.battle_challenges
        WHERE status = 'active'
          AND internal.fn_get_user_active_tier(user_id) IN ('ultimate', 'creator_vip', 'vip')
          AND (
              metadata->>'last_empty_slots_notified_date' IS NULL
              OR CASE
                   WHEN COALESCE(metadata->>'last_empty_slots_notified_date', '') ~ '^\d{4}-\d{2}-\d{2}'
                   THEN (SUBSTRING(metadata->>'last_empty_slots_notified_date' FROM 1 FOR 10))::date
                   ELSE NULL
                 END < CURRENT_DATE
          )
    LOOP
        v_members_count := 0;
        IF v_battle.member1_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member2_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member3_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member4_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;
        IF v_battle.member5_id IS NOT NULL THEN v_members_count := v_members_count + 1; END IF;

        IF v_members_count > 0 AND v_members_count < 5 THEN
            v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_battle.user_id);
            IF v_now >= v_seven_pm THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_battle.user_id,
                    'competition_empty_slots',
                    jsonb_build_object(
                        'battle_id', v_battle.id,
                        'screen', 'competitions',
                        'target_id', v_battle.id,
                        'title', v_battle.title
                    ),
                    v_now + INTERVAL '12 hours'
                );
                UPDATE public.battle_challenges SET metadata = COALESCE(metadata, '{}'::jsonb) || jsonb_build_object('last_empty_slots_notified_date', CURRENT_DATE) WHERE id = v_battle.id;
                v_count := v_count + 1;
            END IF;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('success', true, 'notified_count', v_count);
END;
$$ LANGUAGE plpgsql;

-- ----------------------------------------------------------------------------
-- 3. Date-safe performance analytics bucket checklist & timeline calculations
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION internal.calc_overview(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    -- Summary metrics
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

    -- Streak (inlined to avoid cross-function SECURITY DEFINER issues)
    v_cur_streak        INT    := 0;
    v_long_streak       INT    := 0;
    v_streak_broken     BOOLEAN := FALSE;
    v_streak_temp       INT    := 0;
    v_streak_date       DATE;
    v_streak_active     BOOLEAN;
    i                   INT;

    -- day_tasks stats
    v_dt_total          INT    := 0;
    v_dt_completed      INT    := 0;
    v_dt_rate           FLOAT  := 0;
    v_dt_rating         FLOAT  := 0;
    v_dt_progress       INT    := 0;
    v_dt_points         INT    := 0;

    -- weekly_tasks stats
    v_wt_total          INT    := 0;
    v_wt_completed      INT    := 0;
    v_wt_rate           FLOAT  := 0;
    v_wt_rating         FLOAT  := 0;
    v_wt_progress       INT    := 0;
    v_wt_points         INT    := 0;

    -- long_goals stats
    v_lg_total          INT    := 0;
    v_lg_active         INT    := 0;
    v_lg_completed      INT    := 0;
    v_lg_not_started    INT    := 0;
    v_lg_rate           FLOAT  := 0;
    v_lg_avg_progress   FLOAT  := 0;
    v_lg_rating         FLOAT  := 0;
    v_lg_points         INT    := 0;

    -- bucket_models stats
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

    -- ── Points today (day_tasks + bucket checklist items completed today) ──────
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
              AND CASE
                    WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
                    ELSE NULL
                  END = CURRENT_DATE
        ), 0)
    INTO v_points_today;

    -- ── Points this week (day_tasks + bucket checklist items + weekly tasks this week) ─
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
              AND CASE
                    WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
                    ELSE NULL
                  END >= v_week_start
        ), 0) +
        COALESCE((
            SELECT SUM(COALESCE((metadata->>'points_earned')::numeric::int, 0))
            FROM public.weekly_tasks
            WHERE user_id = p_user_id
              AND CASE
                    WHEN COALESCE(timeline->>'starting_time', '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(timeline->>'starting_time' FROM 1 FOR 10))::date
                    ELSE NULL
                  END <= CURRENT_DATE
              AND CASE
                    WHEN COALESCE(timeline->>'ending_time', '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(timeline->>'ending_time' FROM 1 FOR 10))::date
                    ELSE NULL
                  END >= v_week_start
        ), 0)
    INTO v_points_week;

    -- ── Completion rate ALL TIME (day_tasks) ──────────────────
    SELECT COUNT(*),
           COUNT(*) FILTER (WHERE (metadata->>'is_complete')::boolean = true)
    INTO v_total_tasks, v_completed_tasks
    FROM public.day_tasks WHERE user_id = p_user_id;

    IF v_total_tasks > 0 THEN
        v_rate_all := ROUND((v_completed_tasks::float
                            / v_total_tasks * 100)::numeric, 1);
    END IF;

    -- ── Completion rate THIS WEEK (day_tasks) ─────────────────
    SELECT CASE WHEN COUNT(*) > 0
           THEN ROUND((COUNT(*) FILTER (
               WHERE (metadata->>'is_complete')::boolean)::float
               / COUNT(*) * 100)::numeric, 1)
           ELSE 0 END
    INTO v_rate_week FROM public.day_tasks
    WHERE user_id = p_user_id
      AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
      AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date >= v_week_start;

    -- ── Completion rate TODAY (day_tasks) ─────────────────────
    SELECT CASE WHEN COUNT(*) > 0
           THEN ROUND((COUNT(*) FILTER (
               WHERE (metadata->>'is_complete')::boolean)::float
               / COUNT(*) * 100)::numeric, 1)
           ELSE 0 END
    INTO v_rate_today FROM public.day_tasks
    WHERE user_id = p_user_id
      AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
      AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date = CURRENT_DATE;

    -- ── Inline streak calculation (60-day lookback) ───────────
    -- REASON: Calling calc_streaks() from here fails silently in
    -- Supabase SECURITY DEFINER context. Inlined is proven safe.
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
              AND CASE
                    WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
                    ELSE NULL
                  END = v_streak_date
        );

        -- Current streak: count consecutive days back from today
        IF NOT v_streak_broken THEN
            IF v_streak_active     THEN v_cur_streak  := v_cur_streak + 1;
            ELSIF i > 0            THEN v_streak_broken := TRUE;
            END IF;
        END IF;

        -- Longest streak: rolling max
        IF v_streak_active THEN
            v_streak_temp := v_streak_temp + 1;
            IF v_streak_temp > v_long_streak THEN
                v_long_streak := v_streak_temp;
            END IF;
        ELSE
            v_streak_temp := 0;
        END IF;
    END LOOP;
    v_long_streak := GREATEST(v_long_streak, v_cur_streak);

    -- ── Global rank (ROW_NUMBER ensures no ties ever) ─────────
    -- Falls back to performance_analytics for tie breakers
    SELECT
        COALESCE(ranked.user_rank, 1),
        COALESCE(total.cnt, 1)
    INTO v_rank, v_total_users
    FROM (
        SELECT
            up.user_id,
            ROW_NUMBER() OVER (
                ORDER BY (
                    COALESCE((
                        SELECT SUM(COALESCE((dt.metadata->>'points_earned')::numeric::int, 0))
                        FROM public.day_tasks dt WHERE dt.user_id = up.user_id
                    ), 0)
                    + COALESCE((
                        SELECT SUM(COALESCE((wt.metadata->>'points_earned')::numeric::int, 0))
                        FROM public.weekly_tasks wt WHERE wt.user_id = up.user_id
                    ), 0)
                    + COALESCE((
                        SELECT SUM(COALESCE((lg.metadata->'overall_stats'->>'total_points_earned')::numeric::int, 0))
                        FROM public.long_goals lg WHERE lg.user_id = up.user_id
                    ), 0)
                    + COALESCE((
                        SELECT SUM(COALESCE(
                            (bm.metadata->>'points_earned')::numeric,
                            (bm.metadata->>'net_total_points')::numeric,
                            (bm.metadata->>'total_points_earned')::numeric, 0)::int)
                        FROM public.bucket_models bm WHERE bm.user_id = up.user_id
                    ), 0)
                ) DESC,
                COALESCE((pa.overview->'summary'->>'average_rating')::numeric, 0) DESC,
                CASE (pa.overview->'summary'->>'best_tier_achieved')
                    WHEN 'nova'    THEN 8 
                    WHEN 'radiant' THEN 7
                    WHEN 'prism'   THEN 6 
                    WHEN 'crystal' THEN 5
                    WHEN 'blaze'   THEN 4 
                    WHEN 'ember'   THEN 3
                    WHEN 'flame'   THEN 2 
                    WHEN 'spark'   THEN 1
                    ELSE 0 
                END DESC,
                COALESCE((pa.overview->'summary'->>'average_progress')::numeric, 0) DESC,
                up.created_at ASC
            ) AS user_rank
        FROM public.user_profiles up
        LEFT JOIN public.performance_analytics pa ON pa.user_id = up.user_id
    ) ranked
    CROSS JOIN (
        SELECT COUNT(*) AS cnt FROM public.user_profiles
    ) total
    WHERE ranked.user_id = p_user_id;

    -- Fallback if user has no profile row
    IF v_rank IS NULL THEN v_rank := 1; END IF;
    IF v_total_users IS NULL OR v_total_users = 0 THEN v_total_users := 1; END IF;

    -- ── Average rating (day_tasks) ────────────────────────────
    SELECT COALESCE(AVG((metadata->>'rating')::float), 0)
    INTO v_avg_rating FROM public.day_tasks
    WHERE user_id = p_user_id AND (metadata->>'rating') IS NOT NULL;

    -- ── Average progress (day_tasks) ──────────────────────────
    SELECT COALESCE(AVG((metadata->>'progress')::numeric), 0)::int
    INTO v_avg_progress FROM public.day_tasks
    WHERE user_id = p_user_id AND (metadata->>'progress') IS NOT NULL;

    -- ── Best tier achieved (across ALL task types) ────────────
    -- Checks day_tasks, weekly_tasks, long_goals, bucket_models
    -- and picks the highest tier level ever earned
    v_best_tier := COALESCE((
        SELECT tier FROM (
            SELECT COALESCE(metadata->'reward_package'->>'tier', metadata->'weekly_reward'->>'tier') AS tier
            FROM public.day_tasks
            WHERE user_id = p_user_id
              AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
            UNION ALL
            SELECT COALESCE(metadata->'reward_package'->>'tier', metadata->'weekly_reward'->>'tier')
            FROM public.weekly_tasks
            WHERE user_id = p_user_id
              AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
            UNION ALL
            SELECT COALESCE(metadata->'rewards_summary'->'reward_package'->>'tier', metadata->'reward_package'->>'tier')
            FROM public.long_goals
            WHERE user_id = p_user_id
              AND (COALESCE(metadata->'rewards_summary'->'reward_package'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
            UNION ALL
            SELECT COALESCE(metadata->'weekly_reward'->>'tier', metadata->'reward_package'->>'tier')
            FROM public.bucket_models
            WHERE user_id = p_user_id
              AND (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
        ) all_tiers
        WHERE tier IS NOT NULL AND tier <> ''
        ORDER BY CASE tier
            WHEN 'nova'    THEN 8 WHEN 'radiant' THEN 7
            WHEN 'prism'   THEN 6 WHEN 'crystal' THEN 5
            WHEN 'blaze'   THEN 4 WHEN 'ember'   THEN 3
            WHEN 'flame'   THEN 2 WHEN 'spark'   THEN 1
            ELSE 0 END DESC
        LIMIT 1
    ), 'none');

    -- ── Total rewards (all task types) ────────────────────────
    v_total_rewards := (
        SELECT COUNT(*) FROM public.day_tasks
        WHERE user_id = p_user_id
          AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
    ) + (
        SELECT COUNT(*) FROM public.weekly_tasks
        WHERE user_id = p_user_id
          AND (COALESCE(metadata->'reward_package'->>'earned', metadata->'weekly_reward'->>'earned'))::boolean = true
    ) + (
        SELECT COUNT(*) FROM public.long_goals
        WHERE user_id = p_user_id
          AND (COALESCE(metadata->'rewards_summary'->'reward_package'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
    ) + (
        SELECT COUNT(*) FROM public.bucket_models
        WHERE user_id = p_user_id
          AND (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
    );

    -- ── daily_tasks_stats ─────────────────────────────────────
    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE (metadata->>'is_complete')::boolean = true),
        COALESCE(SUM((metadata->>'points_earned')::numeric::int),  0),
        COALESCE(AVG((metadata->>'rating')::float),                0),
        COALESCE(AVG((metadata->>'progress')::numeric),            0)::int
    INTO v_dt_total, v_dt_completed, v_dt_points, v_dt_rating, v_dt_progress
    FROM public.day_tasks WHERE user_id = p_user_id;

    v_dt_rate := CASE WHEN v_dt_total > 0
        THEN ROUND((v_dt_completed::float / v_dt_total * 100)::numeric, 1)
        ELSE 0 END;

    -- ── weekly_tasks_stats ────────────────────────────────────
    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE indicators->>'status' = 'completed'),
        COALESCE(SUM((metadata->>'points_earned')::numeric::int), 0),
        COALESCE(AVG((metadata->>'rating')::float),              0),
        COALESCE(AVG((metadata->>'progress')::numeric),           0)::int
    INTO v_wt_total, v_wt_completed, v_wt_points, v_wt_rating, v_wt_progress
    FROM public.weekly_tasks WHERE user_id = p_user_id;

    v_wt_rate := CASE WHEN v_wt_total > 0
        THEN ROUND((v_wt_completed::float / v_wt_total * 100)::numeric, 1)
        ELSE 0 END;

    -- ── long_goals_stats ──────────────────────────────────────
    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE LOWER(COALESCE(indicators->>'status', '')) IN ('inprogress', 'in_progress', 'pending', 'upcoming')),
        COUNT(*) FILTER (WHERE LOWER(COALESCE(indicators->>'status', '')) = 'completed'),
        COUNT(*) FILTER (WHERE LOWER(COALESCE(indicators->>'status', '')) IN ('pending', 'upcoming')
                            OR indicators->>'status' IS NULL),
        COALESCE(SUM((metadata->'overall_stats'->>'total_points_earned')::numeric::int),    0),
        COALESCE(AVG((metadata->'overall_stats'->>'average_rating')::float),          0),
        COALESCE(AVG((metadata->'overall_stats'->>'total_progress')::numeric),      0)
    INTO v_lg_total, v_lg_active, v_lg_completed, v_lg_not_started,
         v_lg_points, v_lg_rating, v_lg_avg_progress
    FROM public.long_goals WHERE user_id = p_user_id;

    v_lg_rate := CASE WHEN v_lg_total > 0
        THEN ROUND((v_lg_completed::float / v_lg_total * 100)::numeric, 1)
        ELSE 0 END;

    -- ── bucket_list_stats ─────────────────────────────────────
    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE (timeline->>'complete_date') IS NOT NULL),
        COUNT(*) FILTER (WHERE (timeline->>'complete_date') IS NULL
                           AND COALESCE((metadata->>'progress')::numeric, (metadata->>'average_progress')::numeric, 0) > 0),
        COUNT(*) FILTER (WHERE (timeline->>'complete_date') IS NULL
                           AND COALESCE((metadata->>'progress')::numeric, (metadata->>'average_progress')::numeric, 0) = 0),
        COALESCE(SUM(COALESCE(
            (metadata->>'points_earned')::numeric,
            (metadata->>'net_total_points')::numeric,
            (metadata->>'total_points_earned')::numeric, 0)::int), 0),
        COALESCE(AVG(COALESCE((metadata->>'rating')::float, (metadata->>'average_rating')::float)), 0),
        COALESCE(AVG(COALESCE((metadata->>'progress')::numeric, (metadata->>'average_progress')::numeric)), 0)
    INTO v_bk_total, v_bk_completed, v_bk_in_progress, v_bk_not_started,
         v_bk_points, v_bk_rating, v_bk_avg_progress
    FROM public.bucket_models WHERE user_id = p_user_id;

    v_bk_rate := CASE WHEN v_bk_total > 0
        THEN ROUND((v_bk_completed::float / v_bk_total * 100)::numeric, 1)
        ELSE 0 END;

    -- ── Assemble and return ───────────────────────────────────
    RETURN jsonb_build_object(
        'summary', jsonb_build_object(
            'global_rank',           v_rank,
            'total_users',           v_total_users,
            'points_today',          v_points_today,
            'total_points',          v_total_points,
            'total_rewards',         v_total_rewards,
            'average_rating',        ROUND(v_avg_rating::numeric, 1),
            'current_streak',        v_cur_streak,
            'longest_streak',        v_long_streak,
            'average_progress',      v_avg_progress,
            'points_this_week',      v_points_week,
            'best_tier_achieved',    v_best_tier,
            'completion_rate_all',   v_rate_all,
            'completion_rate_week',  v_rate_week,
            'completion_rate_today', v_rate_today,
            'daily_tasks_points',   v_dt_points,
            'weekly_tasks_points',  v_wt_points,
            'long_goals_points',    v_lg_points,
            'bucket_list_points',   v_bk_points
        ),
        'daily_tasks_stats', jsonb_build_object(
            'total_day_tasks',             v_dt_total,
            'day_tasks_completed',         v_dt_completed,
            'day_tasks_not_completed',     GREATEST(v_dt_total - v_dt_completed, 0),
            'day_tasks_completion_rate',   v_dt_rate,
            'day_tasks_completion_rating', ROUND(v_dt_rating::numeric, 1),
            'total_day_tasks_progress',    v_dt_progress,
            'total_day_tasks_points',      v_dt_points,
            'completion_rate_today',       v_rate_today
        ),
        'weekly_tasks_stats', jsonb_build_object(
            'total_week_tasks',             v_wt_total,
            'week_tasks_completed',         v_wt_completed,
            'week_tasks_not_completed',     GREATEST(v_wt_total - v_wt_completed, 0),
            'week_tasks_completion_rate',   v_wt_rate,
            'week_tasks_completion_rating', ROUND(v_wt_rating::numeric, 1),
            'total_week_tasks_progress',    v_wt_progress,
            'total_week_tasks_points',      v_wt_points
        ),
        'long_goals_stats', jsonb_build_object(
            'total_long_goals',             v_lg_total,
            'long_goals_active',            v_lg_active,
            'long_goals_completed',         v_lg_completed,
            'long_goals_not_started',       v_lg_not_started,
            'long_goals_completion_rate',   v_lg_rate,
            'long_goals_average_progress',  ROUND(v_lg_avg_progress::numeric, 1),
            'long_goals_completion_rating', ROUND(v_lg_rating::numeric, 1),
            'total_long_goals_progress',    ROUND(v_lg_avg_progress::numeric, 1),
            'total_long_goals_points',      v_lg_points
        ),
        'bucket_list_stats', jsonb_build_object(
            'total_bucket_items',        v_bk_total,
            'bucket_items_completed',    v_bk_completed,
            'bucket_items_in_progress',  v_bk_in_progress,
            'bucket_items_not_started',  v_bk_not_started,
            'bucket_completion_rate',    v_bk_rate,
            'bucket_average_progress',   ROUND(v_bk_avg_progress::numeric, 1),
            'bucket_completion_rating',  ROUND(v_bk_rating::numeric, 1),
            'total_bucket_progress',     ROUND(v_bk_avg_progress::numeric, 1),
            'total_bucket_points',       v_bk_points
        )
    );
END;
$$;

CREATE OR REPLACE FUNCTION internal.calc_today(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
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
    -- [SECURITY] Ownership/Mentorship check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid() AND owner_id = p_user_id AND access_status = 'active'
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Today's day name (e.g. "thursday") and short form (e.g. "thu")
    v_today_name       := TRIM(LOWER(TO_CHAR(CURRENT_DATE, 'Day')));
    v_today_name_short := LEFT(v_today_name, 3);

    -- ── diary_entry ───────────────────────────────────────────
    -- Check if user wrote a diary entry today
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

    -- ── buckets_entry ─────────────────────────────────────────
    -- Bucket checklist items that were marked done today.
    -- done_time comes from checklist item's date field.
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
      AND CASE
            WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
            THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
            ELSE NULL
          END = CURRENT_DATE;

    -- ── day_tasks ─────────────────────────────────────────────
    -- All day tasks scheduled for today
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id',            id,
        'title',         about_task->>'task_name',
        'priority',      COALESCE(indicators->>'priority', 'medium'),
        'status',        COALESCE(indicators->>'status', 'pending'),
        'category_type', COALESCE(category_type, ''),
        'points',        COALESCE((metadata->>'points_earned')::int, 0),
        'progress',      COALESCE((metadata->>'progress')::int, 0),
        -- penalty: null if no penalty, object if penalty exists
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
        -- reward: null if not earned, tagName string if earned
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
      AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
      AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date = CURRENT_DATE;

    -- ── week_tasks_due_today ──────────────────────────────────
    -- Weekly tasks whose scheduled days include today
    -- Excludes weekly tasks that have reached their expected ending date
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

    -- ── long_goals_due_today ──────────────────────────────────
    -- Long goals that have today as a scheduled work day
    -- work_schedule days stored in timeline->'work_schedule'->'days'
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
                                  AND (
                                      COALESCE((df->'metrics'->>'is_complete')::boolean, false) = true
                                      OR COALESCE((df->'daily_progress'->>'is_complete')::boolean, false) = true
                                  )
                            )
                         ),
        'time_start',    COALESCE(
                            timeline->'daily_time_slot'->>'start_time',
                            timeline->'daily_time_slot'->>'startTime',
                            timeline->'work_schedule'->'preferred_time_slot'->>'starting_time'
                         ),
        'time_end',      COALESCE(
                            timeline->'daily_time_slot'->>'end_time',
                            timeline->'daily_time_slot'->>'endTime',
                            timeline->'work_schedule'->'preferred_time_slot'->>'ending_time'
                         )
    )), '[]'::jsonb)
    INTO v_long_goals FROM public.long_goals
    WHERE user_id = p_user_id
      AND LOWER(COALESCE(indicators->>'status', '')) NOT IN ('cancelled', 'onhold', 'completed', 'missed', 'failed')
      AND (
          timeline->>'end_date' IS NULL
          OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}')
          OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE
      )
      AND (
          LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || v_today_name_short || '%'
          OR LOWER(COALESCE(timeline->'work_schedule'->>'work_days', '')) LIKE '%' || v_today_name_short || '%'
          OR LOWER(COALESCE(timeline->'work_schedule'->>'days', '')) LIKE '%' || v_today_name_short || '%'
      );

    -- ── summary ───────────────────────────────────────────────
    -- Aggregate all today items for the summary card
    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE status_val IN ('completed')),
        COUNT(*) FILTER (WHERE status_val = 'inProgress'),
        COALESCE(SUM(pts_val), 0),
        COALESCE(AVG(rating_val), 0)
    INTO v_total_scheduled, v_completed, v_in_progress, v_points_earned, v_day_rating
    FROM (
        -- Day tasks
        SELECT
            COALESCE(indicators->>'status', 'pending') AS status_val,
            COALESCE((metadata->>'points_earned')::numeric, 0) AS pts_val,
            COALESCE((metadata->>'rating')::float, 0) AS rating_val
        FROM public.day_tasks
        WHERE user_id = p_user_id
          AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
          AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date = CURRENT_DATE

        UNION ALL

        -- Weekly tasks due today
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
          AND COALESCE(indicators->>'status', '')
              NOT IN ('cancelled', 'onHold')
          AND (
              COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) IS NULL
              OR NOT (COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) ~ '^\d{4}-\d{2}-\d{2}')
              OR (SUBSTRING(COALESCE(NULLIF(timeline->>'end_date', ''), NULLIF(timeline->>'expected_ending_date', '')) FROM 1 FOR 10))::date >= CURRENT_DATE
          )

        UNION ALL

        -- Long goals due today
        SELECT
            CASE 
                WHEN LOWER(COALESCE(indicators->>'status', '')) = 'completed' THEN 'completed'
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
                      AND (
                          COALESCE((df->'metrics'->>'is_complete')::boolean, false) = true
                          OR COALESCE((df->'daily_progress'->>'is_complete')::boolean, false) = true
                      )
                ) THEN 'completed'
                ELSE COALESCE(indicators->>'status', 'pending')
            END AS status_val,
            COALESCE((metadata->'overall_stats'->>'total_points_earned')::numeric, 0) AS pts_val,
            COALESCE((metadata->'overall_stats'->>'average_rating')::float, 0) AS rating_val
        FROM public.long_goals
        WHERE user_id = p_user_id
          AND LOWER(COALESCE(indicators->>'status', '')) NOT IN ('cancelled', 'onhold', 'completed', 'missed', 'failed')
          AND (
              timeline->>'end_date' IS NULL
              OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}')
              OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE
          )
          AND (
              LOWER(COALESCE(timeline->>'working_days', '')) LIKE '%' || v_today_name_short || '%'
              OR LOWER(COALESCE(timeline->'work_schedule'->>'work_days', '')) LIKE '%' || v_today_name_short || '%'
              OR LOWER(COALESCE(timeline->'work_schedule'->>'days', '')) LIKE '%' || v_today_name_short || '%'
          )

        UNION ALL

        -- Buckets completed today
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
          AND CASE
                WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
                THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
                ELSE NULL
              END = CURRENT_DATE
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
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_day_tasks  JSONB;
    v_buckets    JSONB;
    v_long_goals JSONB;
    v_week_tasks JSONB;
BEGIN
    -- ── active_day_tasks ──────────────────────────────────────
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
    ) ORDER BY CASE WHEN COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}' THEN (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date ELSE NULL END ASC NULLS LAST,
               timeline->>'starting_time' ASC), '[]'::jsonb)
    INTO v_day_tasks FROM public.day_tasks
    WHERE user_id = p_user_id
      AND COALESCE((metadata->>'is_complete')::boolean, false) = false
      AND COALESCE(indicators->>'status', '')
          NOT IN ('completed', 'cancelled', 'skipped');

    -- ── active_buckets ────────────────────────────────────────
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

    -- ── active_long_goals ─────────────────────────────────────
    -- Only goals where end_date is in the future OR completed within last 7 days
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
                            WHEN COALESCE(timeline->>'end_date', '') ~ '^\d{4}-\d{2}-\d{2}'
                             AND (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date < CURRENT_DATE
                             AND LOWER(COALESCE(indicators->>'status','')) != 'completed'
                            THEN true ELSE false END
    )), '[]'::jsonb)
    INTO v_long_goals FROM public.long_goals
    WHERE user_id = p_user_id
      AND LOWER(COALESCE(indicators->>'status', '')) IN ('inprogress', 'in_progress', 'pending', 'upcoming')
      AND (
          (timeline->>'end_date') IS NULL
          OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}')
          OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::timestamptz >= NOW() - INTERVAL '7 days'
      );

    -- ── active_week_tasks ─────────────────────────────────────
    -- Excludes weekly tasks whose expected ending date has passed
    -- hardcodes is_overdue to false per user specification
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
        'is_overdue',    false  -- weekly tasks don't have overdue concept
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

CREATE OR REPLACE FUNCTION internal.calc_progress_history(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_daily_stats   JSONB;
    v_trend         TEXT := 'stable';
    v_avg_progress  FLOAT := 0;
    v_best_pts      INT := -1;
    v_best_date     DATE;
    v_worst_pts     INT := 2147483647;
    v_worst_date    DATE;
    v_first_half    INT := 0;
    v_second_half   INT := 0;
BEGIN
    -- [SECURITY] Ownership check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid() AND owner_id = p_user_id AND access_status = 'active'
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- CTE query to calculate the daily statistics
    WITH daily AS (
      SELECT
        gs.day_date::date AS day_date,
        (
          COALESCE((
            SELECT SUM(COALESCE((dt.metadata->>'points_earned')::numeric::int, 0))
            FROM public.day_tasks dt
            WHERE dt.user_id = p_user_id
              AND COALESCE(dt.timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
              AND (SUBSTRING(dt.timeline->>'task_date' FROM 1 FOR 10))::date = gs.day_date::date
          ), 0)
          +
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
              AND CASE
                    WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
                    ELSE NULL
                  END = gs.day_date::date
          ), 0)
        ) AS points,
        (
          COALESCE((
            SELECT COUNT(*)
            FROM public.day_tasks dt
            WHERE dt.user_id = p_user_id
              AND COALESCE(dt.timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
              AND (SUBSTRING(dt.timeline->>'task_date' FROM 1 FOR 10))::date = gs.day_date::date
          ), 0)
          +
          COALESCE((
            SELECT COUNT(*)
            FROM public.bucket_models bm,
                 jsonb_array_elements(
                    CASE 
                        WHEN jsonb_typeof(bm.checklist) = 'object' AND bm.checklist ? 'items' THEN bm.checklist->'items'
                        WHEN jsonb_typeof(bm.checklist) = 'array' THEN bm.checklist
                        ELSE '[]'::jsonb
                    END
                 ) AS cl_item
            WHERE bm.user_id = p_user_id
              AND CASE
                    WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
                    ELSE NULL
                  END = gs.day_date::date
          ), 0)
        ) AS total,
        (
          COALESCE((
            SELECT COUNT(*) FILTER (WHERE (dt.metadata->>'is_complete')::boolean = true)
            FROM public.day_tasks dt
            WHERE dt.user_id = p_user_id
              AND COALESCE(dt.timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
              AND (SUBSTRING(dt.timeline->>'task_date' FROM 1 FOR 10))::date = gs.day_date::date
          ), 0)
          +
          COALESCE((
            SELECT COUNT(*)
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
              AND CASE
                    WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
                    ELSE NULL
                  END = gs.day_date::date
          ), 0)
        ) AS completed
      FROM generate_series(
        CURRENT_DATE - 29, CURRENT_DATE, '1 day'::interval
      ) AS gs(day_date)
    ),
    with_streaks AS (
      SELECT
        day_date,
        points,
        total,
        completed,
        ROUND((completed::numeric / NULLIF(total,0) * 100), 1) AS completion_rate,
        SUM(CASE WHEN completed > 0 OR EXISTS (
              SELECT 1 FROM public.diary_entries de2
              WHERE de2.user_id = p_user_id
                AND de2.entry_date = daily.day_date
            ) THEN 1 ELSE 0 END)
          OVER (ORDER BY day_date
                ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS streak_running
      FROM daily
    ),
    with_extremes AS (
      SELECT
        *,
        MAX(points) OVER () AS max_points,
        MIN(CASE WHEN points > 0 THEN points ELSE NULL END) OVER () AS min_points
      FROM with_streaks
    )
    SELECT 
      jsonb_agg(
        jsonb_build_object(
          'date',            day_date,
          'points',          points,
          'tasks_completed', completed,
          'streaks',         streak_running,
          'completion_rate', COALESCE(completion_rate, 0)
        ) ORDER BY day_date ASC
      ),
      COALESCE(SUM(points) FILTER (WHERE day_date >= CURRENT_DATE - 9), 0),
      COALESCE(SUM(points) FILTER (WHERE day_date BETWEEN CURRENT_DATE - 19 AND CURRENT_DATE - 10), 0),
      COALESCE(AVG(COALESCE(completion_rate, 0)), 0),
      -- Best day (highest points)
      MAX(day_date) FILTER (WHERE points = max_points),
      MAX(points)   FILTER (WHERE points = max_points),
      -- Worst day (lowest non-zero points)
      MIN(day_date) FILTER (WHERE points > 0 AND points = min_points),
      MIN(points)   FILTER (WHERE points > 0 AND points = min_points)
    INTO
      v_daily_stats,
      v_second_half,
      v_first_half,
      v_avg_progress,
      v_best_date,
      v_best_pts,
      v_worst_date,
      v_worst_pts
    FROM with_extremes;

    IF v_second_half > v_first_half * 1.1 THEN v_trend := 'improving'; END IF;
    IF v_second_half < v_first_half * 0.9 THEN v_trend := 'declining'; END IF;

    RETURN jsonb_build_object(
        'trend',            v_trend,
        'average_progress', ROUND(v_avg_progress::numeric, 1),
        'best_day',         CASE WHEN v_best_pts IS NOT NULL AND v_best_pts >= 0 THEN jsonb_build_object('date', v_best_date, 'value', v_best_pts) ELSE NULL END,
        'worst_day',        CASE WHEN v_worst_pts IS NOT NULL AND v_worst_pts < 2147483647 THEN jsonb_build_object('date', v_worst_date, 'value', v_worst_pts) ELSE NULL END,
        'daily_stats',      COALESCE(v_daily_stats, '[]'::jsonb)
    );
END;
$$;

CREATE OR REPLACE FUNCTION internal.calc_weekly_history(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_weekly_stats  JSONB;
    v_sum           NUMERIC := 0;
    v_cur_pts       INT     := 0;
    v_last_pts      INT     := 0;
    v_best_pts      INT     := -1;
    v_best_start    DATE;
    v_best_wnum     INT;
    v_worst_pts     INT     := 2147483647;
    v_worst_start   DATE;
    v_worst_wnum    INT;
    v_wow           NUMERIC := 0;
BEGIN
    -- [SECURITY] Ownership check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid() AND owner_id = p_user_id AND access_status = 'active'
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Single query: compute weekly_stats + all aggregates in one CTE pass
    -- (CTEs cannot be referenced across multiple standalone SELECTs in PL/pgSQL)
    WITH weeks AS (
      SELECT
        DATE_TRUNC('week', CURRENT_DATE - (n * 7))::date AS week_start,
        (DATE_TRUNC('week', CURRENT_DATE - (n * 7)) + INTERVAL '6 days')::date AS week_end,
        EXTRACT(week FROM DATE_TRUNC('week', CURRENT_DATE - (n * 7)))::int AS week_number,
        n AS weeks_ago
      FROM generate_series(0, 11) AS n
    ),
    week_stats AS (
      SELECT
        w.week_start,
        w.week_end,
        w.week_number,
        w.weeks_ago,
        COALESCE((
          SELECT COALESCE(SUM(COALESCE((dt.metadata->>'points_earned')::numeric::int, 0)), 0)
          FROM public.day_tasks dt
          WHERE dt.user_id = p_user_id
            AND COALESCE(dt.timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
            AND (SUBSTRING(dt.timeline->>'task_date' FROM 1 FOR 10))::date BETWEEN w.week_start AND w.week_end
        ), 0) AS dt_points,
        COALESCE((
          SELECT COUNT(*)
          FROM public.day_tasks dt
          WHERE dt.user_id = p_user_id
            AND COALESCE(dt.timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
            AND (SUBSTRING(dt.timeline->>'task_date' FROM 1 FOR 10))::date BETWEEN w.week_start AND w.week_end
        ), 0) AS total,
        COALESCE((
          SELECT COUNT(*) FILTER (WHERE (dt.metadata->>'is_complete')::boolean = true)
          FROM public.day_tasks dt
          WHERE dt.user_id = p_user_id
            AND COALESCE(dt.timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
            AND (SUBSTRING(dt.timeline->>'task_date' FROM 1 FOR 10))::date BETWEEN w.week_start AND w.week_end
        ), 0) AS completed,
        COALESCE((
          SELECT COALESCE(SUM(COALESCE((wt.metadata->>'points_earned')::numeric::int, 0)), 0)
          FROM public.weekly_tasks wt
          WHERE wt.user_id = p_user_id
            AND COALESCE(NULLIF(wt.timeline->>'start_date', ''), NULLIF(wt.timeline->>'starting_time', '')) ~ '^\d{4}-\d{2}-\d{2}'
            AND COALESCE(NULLIF(wt.timeline->>'end_date', ''), NULLIF(wt.timeline->>'ending_time', '')) ~ '^\d{4}-\d{2}-\d{2}'
            AND (SUBSTRING(COALESCE(NULLIF(wt.timeline->>'start_date', ''), NULLIF(wt.timeline->>'starting_time', '')) FROM 1 FOR 10))::date <= w.week_end
            AND (SUBSTRING(COALESCE(NULLIF(wt.timeline->>'end_date', ''), NULLIF(wt.timeline->>'ending_time', '')) FROM 1 FOR 10))::date >= w.week_start
        ), 0) AS wt_points,
        COALESCE((
          SELECT COALESCE(SUM(COALESCE((cl_item->>'points')::numeric::int, 0)), 0)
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
            AND CASE
                  WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
                  THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
                  ELSE NULL
                END BETWEEN w.week_start AND w.week_end
        ), 0) AS bk_points,
        COALESCE((
          SELECT COUNT(*)
          FROM public.long_goals lg
          WHERE lg.user_id = p_user_id
            AND lg.indicators->>'status' = 'completed'
            AND lg.updated_at::date BETWEEN w.week_start AND w.week_end
        ), 0) AS goals_completed
      FROM weeks w
    ),
    calculated AS (
      SELECT
        week_start, week_end, week_number, weeks_ago,
        (dt_points + wt_points + bk_points)                        AS points,
        total, completed, goals_completed,
        ROUND((completed::numeric / NULLIF(total, 0) * 100), 1)    AS completion_rate
      FROM week_stats
    ),
    with_extremes AS (
      SELECT
        *,
        MAX(points) OVER () AS max_points,
        MIN(CASE WHEN points > 0 THEN points ELSE NULL END) OVER () AS min_points
      FROM calculated
    )
    SELECT
      -- weekly_stats JSON array
      jsonb_agg(
        jsonb_build_object(
          'week_number',      week_number,
          'week_start',       week_start,
          'points',           points,
          'tasks_completed',  completed,
          'goals_completed',  goals_completed,
          'completion_rate',  COALESCE(completion_rate, 0)
        ) ORDER BY week_start ASC
      ),
      -- Scalars via conditional MAX
      COALESCE(MAX(points) FILTER (WHERE weeks_ago = 0), 0),
      COALESCE(MAX(points) FILTER (WHERE weeks_ago = 1), 0),
      COALESCE(AVG(points), 0),
      -- Best week
      MAX(week_start)  FILTER (WHERE points = max_points),
      MAX(week_number) FILTER (WHERE points = max_points),
      MAX(points)      FILTER (WHERE points = max_points),
      -- Worst week (non-zero)
      MIN(week_start)  FILTER (WHERE points > 0 AND points = min_points),
      MIN(week_number) FILTER (WHERE points > 0 AND points = min_points),
      MIN(points)      FILTER (WHERE points > 0)
    INTO
      v_weekly_stats,
      v_cur_pts, v_last_pts, v_sum,
      v_best_start, v_best_wnum, v_best_pts,
      v_worst_start, v_worst_wnum, v_worst_pts
    FROM with_extremes;

    -- Week-over-week % change
    IF v_last_pts > 0 THEN
        v_wow := ROUND(((v_cur_pts - v_last_pts)::numeric / v_last_pts * 100), 1);
    END IF;

    RETURN jsonb_build_object(
        'last_week_points',      v_last_pts,
        'current_week_points',   v_cur_pts,
        'average_weekly_points', ROUND(COALESCE(v_sum, 0) / 12, 1),
        'week_over_week_change', v_wow,
        'best_week',             CASE WHEN v_best_pts >= 0 THEN jsonb_build_object('points', v_best_pts, 'week_start', v_best_start, 'week_number', v_best_wnum) ELSE NULL END,
        'worst_week',            CASE WHEN v_worst_pts IS NOT NULL AND v_worst_pts < 2147483647 THEN jsonb_build_object('points', v_worst_pts, 'week_start', v_worst_start, 'week_number', v_worst_wnum) ELSE NULL END,
        'weekly_stats',          COALESCE(v_weekly_stats, '[]'::jsonb)
    );
END;
$$;

CREATE OR REPLACE FUNCTION internal.calc_streaks(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    -- Current streak
    v_cur_days          INT       := 0;
    v_cur_broken        BOOLEAN   := FALSE;
    v_cur_start         DATE      := NULL;
    v_last_active       DATE      := NULL;

    -- Longest streak
    v_long_days         INT       := 0;
    v_long_temp         INT       := 0;
    v_long_start        DATE      := NULL;
    v_long_end          DATE      := NULL;
    v_long_cur_end      DATE      := NULL;

    -- Milestone
    v_milestones        INT[]     := ARRAY[3,7,14,21,30,60,90,180,365];
    v_next_target       INT       := NULL;
    v_days_remaining    INT       := 0;
    v_milestone_pct     FLOAT     := 0;
    v_ms                INT;

    -- Risk
    v_is_at_risk        BOOLEAN   := FALSE;
    v_hours_until_break INT       := NULL;

    -- History: 30-day calendar
    v_calendar          JSONB     := '{}'::jsonb;

    -- History: break detection (90 days)
    v_breaks_arr        TEXT      := '';
    v_prev_active       BOOLEAN   := NULL;

    -- Stats
    v_total_active_days INT       := 0;
    v_break_count       INT       := 0;
    v_break_days_arr    TEXT[]    := ARRAY[]::TEXT[];
    v_break_dow         TEXT;
    v_most_common_break TEXT      := '';

    -- Loop helpers
    v_date              DATE;
    v_active            BOOLEAN;
    i                   INT;
BEGIN
    -- [SECURITY] Ownership check (skip when called server-side: auth.uid() IS NULL)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid() AND owner_id = p_user_id AND access_status = 'active'
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- ── 90-day loop (covers all streak calculations) ──────────
    FOR i IN 0..89 LOOP
        v_date := CURRENT_DATE - i;

        -- A day is active if: completed day_task OR diary entry exists OR bucket checklist completed
        SELECT EXISTS (
            SELECT 1 FROM public.day_tasks
            WHERE user_id = p_user_id
              AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
              AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date = v_date
              AND (metadata->>'is_complete')::boolean = true
            UNION ALL
            SELECT 1 FROM public.diary_entries
            WHERE user_id = p_user_id
              AND entry_date = v_date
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
              AND CASE
                    WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
                    ELSE NULL
                  END = v_date
        ) INTO v_active;

        -- ── Current streak (consecutive days back from today) ──
        IF NOT v_cur_broken THEN
            IF v_active THEN
                v_cur_days := v_cur_days + 1;
                v_cur_start := v_date;         -- keeps getting set = oldest date
                IF v_last_active IS NULL THEN v_last_active := v_date; END IF;
            ELSIF i > 0 THEN
                v_cur_broken := TRUE;
            END IF;
        END IF;

        -- ── Longest streak (rolling window) ───────────────────
        IF v_active THEN
            v_long_temp := v_long_temp + 1;
            IF v_long_temp = 1 THEN v_long_cur_end := v_date; END IF; -- newest date in segment
            IF v_long_temp > v_long_days THEN
                v_long_days  := v_long_temp;
                v_long_start := v_date;        -- oldest date (current position in loop)
                v_long_end   := v_long_cur_end; -- newest date (when streak started)
            END IF;
        ELSE
            v_long_temp      := 0;
            v_long_cur_end   := NULL;
        END IF;

        -- ── Total active days all time ─────────────────────────
        IF v_active THEN v_total_active_days := v_total_active_days + 1; END IF;

        -- ── 30-day calendar ────────────────────────────────────
        IF i < 30 THEN
            v_calendar := v_calendar ||
                jsonb_build_object(v_date::text, v_active);
        END IF;

        -- ── Break detection (90 days) ──────────────────────────
        -- A break = day that is NOT active AND previous day WAS active
        IF v_prev_active IS NOT NULL AND
           NOT v_active AND v_prev_active THEN
            v_break_count := v_break_count + 1;
            -- Record day-of-week for most_common_break_day
            v_break_dow := TO_CHAR(v_date + INTERVAL '1 day', 'Day'); -- +1 day because break is "after" active day
            v_break_days_arr := v_break_days_arr || TRIM(v_break_dow);

            IF v_breaks_arr <> '' THEN v_breaks_arr := v_breaks_arr || ','; END IF;
            v_breaks_arr := v_breaks_arr ||
                '{"date":"' || v_date || '","reason":"no_activity"}';
        END IF;
        v_prev_active := v_active;
    END LOOP;

    -- Longest streak must be at least as long as current streak
    IF v_cur_days > v_long_days THEN
        v_long_days  := v_cur_days;
        v_long_start := v_cur_start;
        v_long_end   := v_last_active;
    END IF;

    -- ── Next milestone ────────────────────────────────────────
    FOR i IN 1..array_upper(v_milestones, 1) LOOP
        v_ms := v_milestones[i];
        IF v_ms > v_cur_days THEN
            v_next_target    := v_ms;
            v_days_remaining := v_ms - v_cur_days;
            v_milestone_pct  := ROUND((v_cur_days::float / v_ms * 100)::numeric, 1);
            EXIT; -- take the first milestone greater than current
        END IF;
    END LOOP;

    -- ── Streak at risk ────────────────────────────────────────
    -- At risk if: streak > 0 AND past noon AND no activity today
    DECLARE v_today_active BOOLEAN;
    BEGIN
        SELECT EXISTS (
            SELECT 1 FROM public.day_tasks
            WHERE user_id = p_user_id
              AND COALESCE(timeline->>'task_date', '') ~ '^\d{4}-\d{2}-\d{2}'
              AND (SUBSTRING(timeline->>'task_date' FROM 1 FOR 10))::date = CURRENT_DATE
              AND (metadata->>'is_complete')::boolean = true
            UNION ALL
            SELECT 1 FROM public.diary_entries
            WHERE user_id = p_user_id
              AND entry_date = CURRENT_DATE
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
              AND CASE
                    WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
                    THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
                    ELSE NULL
                  END = CURRENT_DATE
        ) INTO v_today_active;

        IF v_cur_days > 0 AND NOT v_today_active AND
           EXTRACT(hour FROM NOW()) >= 12 THEN
            v_is_at_risk        := TRUE;
            -- Hours left in the day before midnight breaks the streak
            v_hours_until_break := 24 - EXTRACT(hour FROM NOW())::int;
        END IF;
    END;

    -- ── Most common break day ─────────────────────────────────
    IF array_length(v_break_days_arr, 1) > 0 THEN
        SELECT day_name INTO v_most_common_break
        FROM (
            SELECT unnest(v_break_days_arr) AS day_name
        ) s
        GROUP BY day_name
        ORDER BY COUNT(*) DESC
        LIMIT 1;
    END IF;

    RETURN jsonb_build_object(
        'current', jsonb_build_object(
            'days',             v_cur_days,
            'is_active',        v_cur_days > 0 AND NOT v_cur_broken,
            'started_date',     v_cur_start,
            'last_active_date', v_last_active
        ),
        'longest', jsonb_build_object(
            'days',         v_long_days,
            'started_date', v_long_start,
            'ended_date',   v_long_end
        ),
        'next_milestone', jsonb_build_object(
            'target',           COALESCE(v_next_target, 0),
            'days_remaining',   v_days_remaining,
            'progress_percent', v_milestone_pct
        ),
        'risk', jsonb_build_object(
            'is_at_risk',          v_is_at_risk,
            'hours_until_break',   CASE WHEN v_is_at_risk THEN v_hours_until_break ELSE NULL END,
            'last_activity_date',  v_last_active
        ),
        'history', jsonb_build_object(
            'calendar_30_days',       v_calendar,
            'breaks_in_last_90_days', ('[' || COALESCE(v_breaks_arr, '') || ']')::jsonb
        ),
        'stats', jsonb_build_object(
            'total_active_days_all_time', v_total_active_days,
            'average_streak', CASE WHEN v_break_count > 0
                THEN ROUND((v_total_active_days::float / (v_break_count + 1))::numeric, 1)
                ELSE v_total_active_days::float END,
            'most_common_break_day', COALESCE(v_most_common_break, '')
        ),
        'milestones', to_jsonb(v_milestones)
    );
END;
$$;

CREATE OR REPLACE FUNCTION internal.calc_recent_activity(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE v_activities JSONB;
BEGIN
    SELECT COALESCE(
        jsonb_agg(activity ORDER BY created_at DESC), '[]'::jsonb)
    INTO v_activities
    FROM (
        -- ── Day tasks: completed ──────────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'day task',
            'action',       'task_completed',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Completed: ' || COALESCE(about_task->>'task_name', 'Task'),
            'points',       COALESCE((metadata->>'points_earned')::int, 0),
            'is_milestone', false,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.day_tasks
        WHERE user_id = p_user_id
          AND (metadata->>'is_complete')::boolean = true
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Day tasks: reward earned ──────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'day task',
            'action',       'reward_earned',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Earned ' ||
                            INITCAP(COALESCE(
                                metadata->'reward_package'->>'tier', '')) ||
                            ' reward: ' ||
                            COALESCE(
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name', ''),
            'points',       COALESCE((metadata->>'points_earned')::int, 0),
            'is_milestone', true,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.day_tasks
        WHERE user_id = p_user_id
          AND (metadata->'reward_package'->>'earned')::boolean = true
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Weekly tasks: completed ───────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'weekly task',
            'action',       'task_completed',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Completed weekly task: ' ||
                            COALESCE(about_task->>'task_name', 'Task'),
            'points',       COALESCE((metadata->>'total_points_earned')::int, (metadata->>'points_earned')::int, (metadata->>'net_total_points')::int, 0),
            'is_milestone', false,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.weekly_tasks
        WHERE user_id = p_user_id
          AND indicators->>'status' = 'completed'
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Weekly tasks: reward earned ───────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'weekly task',
            'action',       'reward_earned',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Earned ' ||
                            INITCAP(COALESCE(
                                metadata->'reward_package'->>'tier', '')) ||
                            ' reward: ' ||
                            COALESCE(
                                metadata->'reward_package'->>'tagName',
                                metadata->'reward_package'->>'tag_name', ''),
            'points',       COALESCE((metadata->>'total_points_earned')::int, (metadata->>'points_earned')::int, (metadata->>'net_total_points')::int, 0),
            'is_milestone', true,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.weekly_tasks
        WHERE user_id = p_user_id
          AND (metadata->'reward_package'->>'earned')::boolean = true
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Long goals: created ───────────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'long goal',
            'action',       'goal_created',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Started new goal: ' || COALESCE(title, 'Goal'),
            'points',       0,
            'is_milestone', false,
            'created_at',   created_at
        ) AS activity, created_at
        FROM public.long_goals
        WHERE user_id = p_user_id
          AND created_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Long goals: completed ─────────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'long goal',
            'action',       'goal_completed',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Completed goal: ' || COALESCE(title, 'Goal'),
            'points',       COALESCE((metadata->'overall_stats'->>'total_points_earned')::int, 0),
            'is_milestone', true,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.long_goals
        WHERE user_id = p_user_id
          AND indicators->>'status' = 'completed'
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Long goals: reward earned ─────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'long goal',
            'action',       'reward_earned',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Earned ' ||
                            INITCAP(COALESCE(
                                metadata->'rewards_summary'->'reward_package'->>'tier', '')) ||
                            ' reward on goal: ' || COALESCE(title, 'Goal'),
            'points',       COALESCE((metadata->'overall_stats'->>'total_points_earned')::int, 0),
            'is_milestone', true,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.long_goals
        WHERE user_id = p_user_id
          AND (metadata->'rewards_summary'->'reward_package'->>'earned')::boolean = true
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Bucket: checklist item completed today ────────────
        SELECT jsonb_build_object(
            'id',           bm.id,
            'type',         'bucket',
            'action',       'task_completed',
            'category',     COALESCE(bm.category_type, ''),
            'sub_types',    bm.sub_types,
            'message',      'Completed bucket item: ' ||
                            COALESCE(cl_item->>'task', 'Item') ||
                            ' in "' || COALESCE(bm.title, 'Bucket') || '"',
            'points',       CASE WHEN COALESCE(cl_item->>'points', '') ~ '^-?\d+$' THEN (cl_item->>'points')::int ELSE 0 END,
            'is_milestone', false,
            'created_at',   CASE WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}' THEN (cl_item->>'date')::timestamptz ELSE NOW() END
        ) AS activity,
        CASE WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}' THEN (cl_item->>'date')::timestamptz ELSE NOW() END AS created_at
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
          AND CASE
                WHEN COALESCE(cl_item->>'date', '') ~ '^\d{4}-\d{2}-\d{2}'
                THEN (SUBSTRING(cl_item->>'date' FROM 1 FOR 10))::date
                ELSE NULL
              END >= CURRENT_DATE - 15

        UNION ALL

        -- ── Bucket: reward earned ─────────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'bucket',
            'action',       'reward_earned',
            'category',     COALESCE(category_type, ''),
            'sub_types',    sub_types,
            'message',      'Earned ' ||
                            INITCAP(COALESCE(
                                metadata->'weekly_reward'->>'tier',
                                metadata->'reward_package'->>'tier', '')) ||
                            ' reward on bucket: ' || COALESCE(title, 'Bucket'),
            'points',       COALESCE((metadata->'weekly_reward'->>'points')::int, (metadata->>'points_earned')::int, (metadata->>'total_points_earned')::int, 0),
            'is_milestone', true,
            'created_at',   updated_at
        ) AS activity, updated_at AS created_at
        FROM public.bucket_models
        WHERE user_id = p_user_id
          AND (COALESCE(metadata->'weekly_reward'->>'earned', metadata->'reward_package'->>'earned'))::boolean = true
          AND updated_at >= NOW() - INTERVAL '15 days'

        UNION ALL

        -- ── Diary: entry created ──────────────────────────────
        SELECT jsonb_build_object(
            'id',           id,
            'type',         'diary',
            'action',       'diary_created',
            'category',     'diary',
            'sub_types',    NULL,
            'message',      CASE
                                WHEN mood->>'label' IS NOT NULL
                                THEN 'Added diary entry - ' || (mood->>'label')
                                ELSE 'Added diary entry'
                            END,
            'points',       10,  -- diary always gives 10 activity points
            'is_milestone', false,
            'created_at',   created_at
        ) AS activity, created_at
        FROM public.diary_entries
        WHERE user_id = p_user_id
          AND created_at >= NOW() - INTERVAL '15 days'

        ORDER BY created_at DESC
        LIMIT 50
    ) sub;

    RETURN COALESCE(v_activities, '[]'::jsonb);
END;
$$;

-- ----------------------------------------------------------------------------
-- 4. Least-privilege grants on replaced internal helpers & vault sanity check
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    fn_sig TEXT;
BEGIN
    FOREACH fn_sig IN ARRAY ARRAY[
        'internal.fn_notify_no_tasks_morning()',
        'internal.fn_notify_streak_risk_evening()',
        'internal.fn_notify_competition_no_opponents()',
        'internal.fn_notify_competition_empty_slots()',
        'internal.calc_overview(uuid)',
        'internal.calc_today(uuid)',
        'internal.calc_active_items(uuid)',
        'internal.calc_progress_history(uuid)',
        'internal.calc_weekly_history(uuid)',
        'internal.calc_streaks(uuid)',
        'internal.calc_recent_activity(uuid)'
    ]
    LOOP
        BEGIN
            EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', fn_sig);
            EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', fn_sig);
        EXCEPTION WHEN undefined_function THEN NULL;
        END;
    END LOOP;

    IF EXISTS (SELECT 1 FROM pg_namespace WHERE nspname = 'vault') THEN
        IF NOT EXISTS (
            SELECT 1 FROM vault.decrypted_secrets WHERE name = 'supabase_service_role_jwt'
        ) THEN
            RAISE WARNING 'Missing vault secret supabase_service_role_jwt - provision manually via Supabase Vault SQL.';
        END IF;
    END IF;
END $$;
