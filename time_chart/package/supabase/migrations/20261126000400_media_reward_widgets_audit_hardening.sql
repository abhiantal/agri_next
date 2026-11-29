-- ============================================================================
-- MIGRATION: 20261126000400_media_reward_widgets_audit_hardening.sql
-- Purpose  : Idempotent, non-destructive backend hardening from the
--            media_utility / reward_tags / widgets deep audit:
--              1. Convert public.fn_get_referral_info() and
--                 public.fn_check_streak_progress() from SECURITY INVOKER to
--                 SECURITY DEFINER with locked search_path = public, pg_temp.
--                 Because direct INSERT/UPDATE RLS policies on
--                 public.user_gamified_rewards are disabled (client tampering
--                 lockdown), SECURITY INVOKER caused 42501 RLS errors when
--                 initializing/updating a user's own reward row.
--                 Strict v_user_id := auth.uid() IS NULL guards remain enforced.
--              2. Persist repaired referral codes in fn_get_referral_info() when
--                 legacy rows had missing/invalid referral codes so
--                 fn_apply_referral_code() lookups always succeed.
-- Notes    : Zero tables, columns, or existing user data dropped/altered.
-- ============================================================================

-- ============================================================================
-- 1. public.fn_get_referral_info() — SECURITY DEFINER + Locked search_path
-- ============================================================================
CREATE OR REPLACE FUNCTION public.fn_get_referral_info()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_username TEXT;
    v_display_name TEXT;
    v_referral_code TEXT;
    v_referral_link TEXT;
    v_row RECORD;
    v_meta JSONB;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Authentication required');
    END IF;

    -- Fetch user profile info
    SELECT username, display_name
    INTO v_username, v_display_name
    FROM public.user_profiles
    WHERE user_id = v_user_id
    LIMIT 1;

    -- Check if record already exists in user_gamified_rewards
    SELECT * INTO v_row
    FROM public.user_gamified_rewards
    WHERE user_id = v_user_id AND pro_type = 'Referral Reward'
    LIMIT 1;

    -- Extract existing 6-character referral code if already assigned
    IF v_row.id IS NOT NULL AND v_row.metadata ? 'referral_code' THEN
        v_referral_code := v_row.metadata->>'referral_code';
    END IF;

    -- If missing, or previously set to username/display name, generate a random 6-character code
    -- containing uppercase capital letters and numbers (e.g. K7M2X9)
    IF v_referral_code IS NULL
       OR LENGTH(v_referral_code) != 6
       OR (v_username IS NOT NULL AND LOWER(v_referral_code) = LOWER(v_username))
       OR (v_display_name IS NOT NULL AND LOWER(v_referral_code) = LOWER(v_display_name))
       OR v_referral_code ~* '^[a-z_]+$' THEN
        SELECT string_agg(substr('23456789ABCDEFGHJKLMNPQRSTUVWXYZ', ceil(random() * 32)::integer, 1), '')
        INTO v_referral_code
        FROM generate_series(1, 6);
    END IF;

    v_referral_link := 'https://abhiantal.github.io/timechart-web/?ref=' || UPPER(v_referral_code);

    IF v_row.id IS NOT NULL THEN
        v_meta := COALESCE(v_row.metadata, '{}'::jsonb);
        v_meta := jsonb_set(v_meta, '{success}', 'true'::jsonb);
        v_meta := jsonb_set(v_meta, '{username}', to_jsonb(COALESCE(v_username, 'user')));
        v_meta := jsonb_set(v_meta, '{display_name}', to_jsonb(COALESCE(v_display_name, 'Time Chart User')));
        v_meta := jsonb_set(v_meta, '{referral_code}', to_jsonb(v_referral_code));
        v_meta := jsonb_set(v_meta, '{referral_link}', to_jsonb(v_referral_link));

        IF v_row.metadata IS DISTINCT FROM v_meta THEN
            UPDATE public.user_gamified_rewards
            SET metadata = v_meta,
                updated_at = NOW()
            WHERE id = v_row.id;
        END IF;

        RETURN v_meta;
    END IF;

    -- Initialize default row if not yet present
    v_meta := jsonb_build_object(
        'success', true,
        'user_id', v_user_id,
        'username', COALESCE(v_username, 'user'),
        'display_name', COALESCE(v_display_name, 'Time Chart User'),
        'referral_code', v_referral_code,
        'referral_link', v_referral_link,
        'total_referrals', 0,
        'friends_needed_for_next', 3,
        'rewards_unlocked_count', 0,
        'referred_users', '[]'::jsonb
    );

    INSERT INTO public.user_gamified_rewards (
        user_id,
        pro_type,
        pro_status,
        reward_duration_days,
        metadata
    ) VALUES (
        v_user_id,
        'Referral Reward',
        'pending',
        30,
        v_meta
    )
    ON CONFLICT (user_id, pro_type) DO NOTHING;

    RETURN v_meta;
END;
$$;

REVOKE ALL ON FUNCTION public.fn_get_referral_info() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_get_referral_info() TO authenticated, service_role;

-- ============================================================================
-- 2. public.fn_check_streak_progress() — SECURITY DEFINER + Locked search_path
-- ============================================================================
CREATE OR REPLACE FUNCTION public.fn_check_streak_progress()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_username TEXT;
    v_display_name TEXT;
    v_day_tasks_count INT := 0;
    v_weekly_days_count INT := 0;
    v_goals_count INT := 0;
    v_is_eligible BOOLEAN := FALSE;
    v_already_claimed BOOLEAN := FALSE;
    v_claimed_count INT := 0;
    v_last_claimed_at TIMESTAMPTZ;
    v_streak_row RECORD;
    v_streak_start TIMESTAMPTZ := NOW() - INTERVAL '7 days';
    v_streak_end TIMESTAMPTZ := NOW();
    v_meta JSONB;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('success', false, 'error', 'Authentication required');
    END IF;

    SELECT username, display_name INTO v_username, v_display_name
    FROM public.user_profiles WHERE user_id = v_user_id LIMIT 1;

    SELECT * INTO v_streak_row
    FROM public.user_gamified_rewards WHERE user_id = v_user_id AND pro_type = '7-Day Streak Reward';

    IF v_streak_row.id IS NOT NULL THEN
        v_claimed_count := COALESCE((v_streak_row.metadata->>'claimed_count')::int, 0);
    END IF;

    SELECT created_at INTO v_last_claimed_at
    FROM public.payment_transactions
    WHERE user_id = v_user_id AND plan_id = 'streak_7d' AND status = 'success'
    ORDER BY created_at DESC LIMIT 1;

    IF v_last_claimed_at IS NOT NULL AND v_last_claimed_at > (NOW() - INTERVAL '15 days') THEN
        v_already_claimed := TRUE;
    END IF;

    SELECT COUNT(*) INTO v_day_tasks_count
    FROM public.day_tasks
    WHERE user_id = v_user_id
      AND (COALESCE(indicators->>'status', '') = 'completed' OR COALESCE((metadata->>'is_complete')::boolean, false) = TRUE)
      AND (
          COALESCE((metadata->>'ai_verified')::boolean, false) = TRUE
          OR metadata->'ai_proof' IS NOT NULL
          OR metadata->'insights' IS NOT NULL
          OR metadata->'task_insights' IS NOT NULL
          OR metadata->'breakdown' IS NOT NULL
      )
      AND created_at >= (NOW() - INTERVAL '7 days');

    SELECT COALESCE(MAX(task_days), 0) INTO v_weekly_days_count
    FROM (
        SELECT wt.id,
               GREATEST(
                   (
                       SELECT COUNT(*)
                       FROM jsonb_array_elements(
                           CASE
                               WHEN jsonb_typeof(wt.feedback->'daily_progress_list'->'daily_feedbacks') = 'array'
                               THEN wt.feedback->'daily_progress_list'->'daily_feedbacks'
                               ELSE '[]'::jsonb
                           END
                       ) df
                       WHERE (
                           COALESCE((df->'metrics'->>'is_complete')::boolean, false) = TRUE
                           OR LOWER(COALESCE(df->'metrics'->>'status', '')) = 'completed'
                       )
                       AND COALESCE(df->'metrics'->>'submission_quality', '') NOT IN ('insufficient', 'verified:fail')
                   ),
                   COALESCE((wt.metadata->>'completed_days')::int, NULLIF(wt.weekly_info->>'completed_days', '')::int, 0),
                   CASE WHEN LOWER(COALESCE(wt.indicators->>'status', '')) = 'completed' THEN 5 ELSE 0 END
               ) AS task_days
        FROM public.weekly_tasks wt
        WHERE wt.user_id = v_user_id AND wt.updated_at >= (NOW() - INTERVAL '7 days')
    ) weekly_eval;

    IF v_weekly_days_count > 5 THEN v_weekly_days_count := 5; END IF;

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

    IF v_goals_count > 1 THEN v_goals_count := 1; END IF;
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

    INSERT INTO public.user_gamified_rewards (user_id, pro_type, pro_status, reward_duration_days, metadata)
    VALUES (v_user_id, '7-Day Streak Reward', CASE WHEN v_is_eligible THEN 'completed' ELSE 'pending' END, 15, v_meta)
    ON CONFLICT (user_id, pro_type)
    DO UPDATE SET pro_status = CASE WHEN v_is_eligible THEN 'completed' ELSE 'pending' END, metadata = v_meta, updated_at = NOW();

    RETURN v_meta;
END;
$$;

REVOKE ALL ON FUNCTION public.fn_check_streak_progress() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fn_check_streak_progress() TO authenticated, service_role;

-- ============================================================================
-- VERIFICATION
-- ============================================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Migration 20261126000400_media_reward_widgets_audit_hardening applied successfully';
END $$;
