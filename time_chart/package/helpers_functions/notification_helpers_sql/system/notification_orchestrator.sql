-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/system/notification_orchestrator.sql
-- MODULE: Orchestrator (runs every module's scheduled/polled engines)
--
-- THIS FILE CALLS INTO EVERY POLLED NOTIFICATION ENGINE ACROSS ALL 13
-- MODULE FILES. Event-driven triggers (things that fire immediately on
-- INSERT/UPDATE, like chat messages, likes, milestones, mentorship
-- requests) do NOT need to be called here — Postgres fires those on its
-- own the moment the underlying row changes. This orchestrator is only
-- for the time-based sweeps (reminders, deadlines, daily 7 AM/7 PM
-- checks, etc.) that need something external (the cron job below) to
-- ask "has enough time passed yet?"
--
-- NOTIFICATION TYPES DRIVEN BY THIS ORCHESTRATOR (polled, not event-driven):
--   Day Task:     day_task_reminder, day_task_started, day_task_feedback_window,
--                 day_task_overdue, day_task_status
--                 (day_task_verification_failed is event-driven — see 01_day_task_notifications.sql)
--   Weekly Task:  weekly_task_reminder, weekly_task_started, weekly_task_feedback,
--                 weekly_task_deadline, weekly_task_status, weekly_task_week_complete
--   Long Goal:    long_goal_reminder, long_goal_started, long_goal_deadline,
--                 long_goal_feedback, long_goal_overdue, long_goal_status,
--                 long_goal_week_complete
--                 (long_goal_milestone is event-driven — see 03_long_goal_notifications.sql)
--   Bucket:       bucket_morning_reminder, bucket_deadline, bucket_status
--                 (bucket_milestone, bucket_reward_tier_earned are event-driven)
--   Diary:        diary_evening_reminder, diary_locked_soon
--                 (diary_streak_milestone is event-driven)
--   Competition:  competition_no_opponents, competition_empty_slots, competition_won/lost
--                 (competition_new_follower/unfollower, competition_added_as_member,
--                  competition_going_to_lose are event-driven)
--   Dashboard:    dashboard_no_activity, dashboard_streak_lost, dashboard_streak_warning,
--                 dashboard_monthly_report
--                 (dashboard_new_reward is event-driven)
--   Mentorship:   expiry_warning, expired
--                 (mentorship_request/response/encouragement, mentee_milestone are event-driven)
--
-- FIX (CRITICAL — this is what was breaking the whole system before):
-- the old version of this file called internal.fn_notify_weekly_task_completion()
-- before that function existed anywhere, which crashed the entire
-- transaction and silently prevented every engine listed after it
-- (Buckets, Diary, Competitions, Dashboard, Mentorship) from EVER running,
-- on every single cron tick. This version wraps every engine call through
-- internal.fn_safe_call() so one broken/renamed engine can never again
-- take down the ones that run after it — you'll see an "error" key in the
-- JSON result for that specific engine instead of a silent total failure.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- SAFE-CALL WRAPPER
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_safe_call(p_function_name TEXT)
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_result JSONB;
BEGIN
    EXECUTE format('SELECT %s()', p_function_name) INTO v_result;
    RETURN COALESCE(v_result, '{}'::jsonb);
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Notification engine % failed: %', p_function_name, SQLERRM;
    RETURN jsonb_build_object('error', SQLERRM, 'function', p_function_name);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- MASTER ORCHESTRATOR
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_run_notification_engines()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_results JSONB := '{}'::jsonb;
BEGIN
    IF auth.role() != 'service_role' AND current_user != 'postgres' THEN
        RAISE EXCEPTION 'Unauthorized: Only system service role can run engines.';
    END IF;

    -- ── Day Task (01_day_task_notifications.sql) ──────────────────
    v_results := v_results || jsonb_build_object('day_task_reminders', internal.fn_safe_call('internal.fn_process_day_task_reminders'));
    v_results := v_results || jsonb_build_object('day_task_feedback', internal.fn_safe_call('internal.fn_notify_day_task_feedback'));
    v_results := v_results || jsonb_build_object('day_task_overdue', internal.fn_safe_call('internal.fn_notify_day_task_overdue_hourly'));
    v_results := v_results || jsonb_build_object('day_task_status', internal.fn_safe_call('internal.fn_notify_day_task_status'));

    -- ── Weekly Task (02_weekly_task_notifications.sql) ────────────
    v_results := v_results || jsonb_build_object('weekly_task_reminders', internal.fn_safe_call('internal.fn_process_weekly_task_reminders'));
    v_results := v_results || jsonb_build_object('weekly_task_feedback', internal.fn_safe_call('internal.fn_notify_weekly_task_feedback'));
    v_results := v_results || jsonb_build_object('weekly_task_deadlines', internal.fn_safe_call('internal.fn_notify_weekly_task_deadlines'));
    v_results := v_results || jsonb_build_object('weekly_task_status', internal.fn_safe_call('internal.fn_notify_weekly_task_status'));
    v_results := v_results || jsonb_build_object('weekly_task_week_complete', internal.fn_safe_call('internal.fn_notify_weekly_task_completion'));

    -- ── Long Goal (03_long_goal_notifications.sql) ────────────────
    v_results := v_results || jsonb_build_object('long_goal_reminders', internal.fn_safe_call('internal.fn_process_long_goal_reminders'));
    v_results := v_results || jsonb_build_object('long_goal_deadlines', internal.fn_safe_call('internal.fn_notify_long_goal_deadlines'));
    v_results := v_results || jsonb_build_object('long_goal_feedback', internal.fn_safe_call('internal.fn_notify_long_goal_feedback'));
    v_results := v_results || jsonb_build_object('long_goal_overdue', internal.fn_safe_call('internal.fn_notify_long_goal_overdue_daily'));
    v_results := v_results || jsonb_build_object('long_goal_status', internal.fn_safe_call('internal.fn_notify_long_goal_status'));
    v_results := v_results || jsonb_build_object('long_goal_week_complete', internal.fn_safe_call('internal.fn_notify_long_goal_week_complete'));

    -- ── Bucket (04_bucket_notifications.sql) ──────────────────────
    v_results := v_results || jsonb_build_object('bucket_morning', internal.fn_safe_call('internal.fn_notify_bucket_morning'));
    v_results := v_results || jsonb_build_object('bucket_deadlines', internal.fn_safe_call('internal.fn_notify_bucket_deadlines'));
    v_results := v_results || jsonb_build_object('bucket_status', internal.fn_safe_call('internal.fn_notify_bucket_status'));
    v_results := v_results || jsonb_build_object('bucket_overdue_evening', internal.fn_safe_call('internal.fn_notify_bucket_overdue_evening'));
    v_results := v_results || jsonb_build_object('bucket_missed_year', internal.fn_safe_call('internal.fn_notify_bucket_missed_year'));
    v_results := v_results || jsonb_build_object('bucket_reminder', internal.fn_safe_call('internal.fn_notify_bucket_reminder'));

    -- ── Diary (05_diary_notifications.sql) ──────────────────────
    v_results := v_results || jsonb_build_object('diary_evening', internal.fn_safe_call('internal.fn_notify_diary_evening_reminder'));
    v_results := v_results || jsonb_build_object('diary_locked_soon', internal.fn_safe_call('internal.fn_notify_diary_locked_soon'));
    -- ── Competition (06_competition_notifications.sql) ────────────
    v_results := v_results || jsonb_build_object('competition_no_opponents', internal.fn_safe_call('internal.fn_notify_competition_no_opponents'));
    v_results := v_results || jsonb_build_object('competition_empty_slots', internal.fn_safe_call('internal.fn_notify_competition_empty_slots'));
    v_results := v_results || jsonb_build_object('competition_outcomes', internal.fn_safe_call('internal.fn_notify_competition_outcomes'));

    -- ── Dashboard (07_dashboard_notifications.sql) ────────────────
    v_results := v_results || jsonb_build_object('dashboard_morning', internal.fn_safe_call('internal.fn_notify_no_tasks_morning'));
    v_results := v_results || jsonb_build_object('dashboard_evening', internal.fn_safe_call('internal.fn_notify_streak_risk_evening'));
    v_results := v_results || jsonb_build_object('dashboard_monthly', internal.fn_safe_call('internal.fn_notify_monthly_report_morning'));

    -- ── Leaderboard (08_leaderboard_notifications.sql) ────────────
    -- (fully event-driven — nothing to poll)

    -- ── Mentorship (09_mentorship_notifications.sql) ──────────────
    v_results := v_results || jsonb_build_object('mentorship_expirations', internal.fn_safe_call('internal.fn_process_mentorship_expirations'));

    -- ── Chat (10_chat_notifications.sql) ──────────────────────────
    -- (fully event-driven — nothing to poll)

    -- ── Social (11_social_notifications.sql) ──────────────────────
    -- (fully event-driven — nothing to poll)

    -- ── AI (12_ai_notifications.sql) ──────────────────────────────
    -- (fully event-driven — nothing to poll)

    -- ── Subscription (subscription_notifications.sql) ────────────
    v_results := v_results || jsonb_build_object('subscription_expiries', internal.fn_safe_call('internal.fn_notify_subscription_expiries'));
    v_results := v_results || jsonb_build_object('subscription_weekend_pass', internal.fn_safe_call('internal.fn_notify_weekend_pass_offer'));

    RETURN v_results;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- CRON WIRING (run every 1 minute — matches task-scheduler's cadence)
-- ============================================================
CREATE EXTENSION IF NOT EXISTS pg_cron;

SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'notification-engines-every-1min';

SELECT cron.schedule(
  'notification-engines-every-1min',
  '*/1 * * * *',
  $$ SELECT public.fn_run_notification_engines(); $$
);

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION public.fn_run_notification_engines() FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.fn_run_notification_engines() TO service_role;

REVOKE EXECUTE ON FUNCTION internal.fn_safe_call(TEXT) FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.fn_safe_call(TEXT) TO service_role, postgres;

-- ============================================================
-- VERIFICATION — run this after deploying all 14 files to confirm
-- every engine is reachable and error-free:
--   SELECT public.fn_run_notification_engines();
-- A clean result has no "error" key anywhere in the JSON. Any "error"
-- key names exactly which engine/table assumption doesn't match your
-- schema.
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🚀 Notification Orchestrator deployed — 21 polled engines across 8 modules, fault-isolated';
    RAISE NOTICE '   Run: SELECT public.fn_run_notification_engines();  to verify.';
END $$;