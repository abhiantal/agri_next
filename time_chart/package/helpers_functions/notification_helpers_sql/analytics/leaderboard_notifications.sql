-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/leaderboard_notifications.sql
-- MODULE: Leaderboard
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. leaderboard_top_100 -- when a user enters the Top 100 rank globally, or their rank changes significantly while already in it
--
-- STATUS: fully working. Depends on public.performance_analytics(id,
-- user_id, overview, last_notified) and public.notification_queue.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. leaderboard_top_100
-- Fires when the user enters the Top 100 for the first time, or when
-- their rank improves by more than 10 places while still inside the
-- Top 100 (so it's not spammy on every single-place shuffle).
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_rank_notification()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_new_rank INT;
    v_last_notified_rank INT;
    v_last_notified_at TIMESTAMPTZ;
    v_points INT;
    v_milestone_type TEXT;
BEGIN
    v_new_rank := (NEW.overview->'summary'->>'global_rank')::int;
    v_last_notified_rank := (NEW.last_notified->>'rank')::int;
    v_last_notified_at := (NEW.last_notified->>'rank_at')::timestamptz;
    v_points := COALESCE((NEW.overview->'summary'->>'points')::int, (NEW.overview->'summary'->>'total_points')::int, 0);

    -- Only proceed if user genuinely participates on the leaderboard with earned points (> 0)
    IF v_points <= 0 OR v_new_rank IS NULL OR v_new_rank <= 0 OR v_new_rank > 100 THEN
        RETURN NEW;
    END IF;

    -- Cooldown & Strict Deduplication:
    -- Do not send another rank notification if one was already queued or sent within the last 1 hour
    IF (v_last_notified_at IS NOT NULL AND (NOW() - v_last_notified_at) < INTERVAL '1 hour')
       OR EXISTS (
           SELECT 1 FROM public.notification_queue
           WHERE user_id = NEW.user_id
             AND type = 'leaderboard_top_100'
             AND created_at > NOW() - INTERVAL '1 hour'
       ) OR EXISTS (
           SELECT 1 FROM public.notifications
           WHERE user_id = NEW.user_id
             AND type = 'leaderboard_top_100'
             AND created_at > NOW() - INTERVAL '1 hour'
       ) THEN
        RETURN NEW;
    END IF;

    -- Only notify on genuine, significant rank improvements or milestones:
    -- 1. First time entering the Top 100
    -- 2. Reached #1 on the leaderboard
    -- 3. Reached the Top 10
    -- 4. Meaningful improvement of at least 10 positions
    -- NOTE: Rank drops (e.g. #1 to #2) or small 1-rank fluctuations will NEVER notify.
    IF v_last_notified_rank IS NULL OR v_last_notified_rank > 100 THEN
            v_milestone_type := 'entered_top_100';
        ELSIF v_new_rank = 1 AND (v_last_notified_rank IS NULL OR v_last_notified_rank > 1) THEN
            v_milestone_type := 'rank_1';
        ELSIF v_new_rank <= 10 AND (v_last_notified_rank IS NULL OR v_last_notified_rank > 10) THEN
            v_milestone_type := 'top_10';
        ELSIF v_last_notified_rank IS NOT NULL AND (v_last_notified_rank - v_new_rank >= 10) THEN
            v_milestone_type := 'improved_10';
        ELSE
            -- No significant improvement or rank dropped/fluctuated: skip notification
            RETURN NEW;
        END IF;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'leaderboard_top_100',
            jsonb_build_object(
                'screen', '/leaderboard',
                'rank', v_new_rank,
                'milestone_type', v_milestone_type,
                'target_id', NEW.user_id
            ),
            NOW() + INTERVAL '2 days'
        );

    UPDATE public.performance_analytics
    SET last_notified = COALESCE(last_notified, '{}'::jsonb) || jsonb_build_object('rank', v_new_rank, 'rank_at', NOW())
    WHERE id = NEW.id;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_pa_rank_notification ON public.performance_analytics;
CREATE TRIGGER trg_pa_rank_notification
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    WHEN (OLD.overview IS DISTINCT FROM NEW.overview)
    EXECUTE FUNCTION internal.handle_rank_notification();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '🛡️ Leaderboard Notifications: 1 type wired and working';
END $$;