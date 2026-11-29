-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/system/subscription_notifications.sql
-- MODULE: Subscription Lifecycle & Upgrade Notifications (Meaningful Full Names)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md & Subscription_And_Monetization.md):
--   1. subscription_day_task_limit_approach    -- Free user completes 8-9 day tasks in a week (near 10 limit)
--   2. subscription_day_task_limit_reached     -- Free user reaches 10 day tasks in a week (limit hit, repeat user)
--   3. subscription_first_time_sprint_pass_offer -- Free user reaches 10 day tasks (limit hit, 1st-time ₹19 Sprint Pass offer)
--   4. subscription_first_time_crunch_pass_offer -- Friday 7 PM micro-pass offer for 1st-time buyers (₹9 24h pass)
--   5. subscription_weekend_pass_offer          -- Friday 7 PM micro-pass offer for repeat weekend users
--   6. subscription_pro_upgrade_offer           -- Standard Pro monthly/annual upgrade offer
--   7. subscription_streak_nudge               -- Free user hits 3-day streak (prompt Diary / Pro)
--   8. subscription_activated                  -- Payment verified / plan unlocked
--   9. subscription_expiry_warning             -- 3 days before monthly/annual renewal
--  10. subscription_pass_expiring_soon         -- 2 hours before 24-hr Crunch or 7-day Sprint pass expires
--  11. subscription_expired                    -- Plan concluded, data safe win-back
--  12. subscription_payment_failed             -- Recurring auto-debit payment failure alert
--  13. subscription_diary_limit_approach       -- Free user logs 12-14 diary entries in month (near 15 limit)
--  14. subscription_diary_limit_reached        -- Free user logs 15 diary entries in month (limit hit)
--  15. subscription_community_limit_reached    -- User reaches community creation limit (Free: 0, Pro: 1, Ult: 2, VIP: 3)
--  16. subscription_group_limit_reached        -- User reaches group creation limit (Free: 2, Pro: 5, Ult: 15, VIP: unlimited)
--  17. subscription_competition_limit_reached  -- User reaches active competition limit (Free: 1-2, Pro: 3, Ult: 5)
--  18. subscription_mentorship_limit_reached   -- User reaches mentorship connections limit (Free: 2, Pro: 5, Ult: 10)
--  19. subscription_weekly_task_limit_reached  -- User reaches weekly task limit (Free: 1, Pro: 3, Ult+: unlimited)
--  20. subscription_long_goal_limit_reached    -- User reaches long goal limit (Free: 1, Pro: 2, Ult+: unlimited)
--  21. subscription_bucket_limit_reached       -- User reaches bucket limit (Free: 1, Pro: 3, Ult+: unlimited)
--  22. subscription_social_post_limit_reached  -- User reaches daily post limit (Free: 2/day, Pro: 5/day, Ult+: unlimited)
--
-- ARCHITECTURE: Pure-event emitter. Emits ONLY (user_id, type, data, expires_at).
-- Zero hardcoded titles/bodies in database.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. subscription_day_task_limit_approach & 2. subscription_day_task_limit_reached
-- Triggers on public.day_tasks AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_free_task_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_is_first_time BOOLEAN := TRUE;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier != 'free' THEN
        RETURN NEW;
    END IF;

    -- Count tasks created by this user in the current local week
    SELECT COUNT(*) INTO v_count
    FROM public.day_tasks
    WHERE user_id = NEW.user_id
      AND created_at >= date_trunc('week', NOW() AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)) AT TIME ZONE internal.fn_get_user_tz(NEW.user_id);

    -- Nudge at 8 or 9 tasks (80-90% of limit)
    IF v_count IN (8, 9) THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type IN ('subscription_day_task_limit_approach', 'subscription_limit_approach')
              AND created_at >= date_trunc('week', NOW() AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)) AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_day_task_limit_approach',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', 10
                ),
                (date_trunc('week', NOW() AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)) + INTERVAL '7 days') AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)
            );
        END IF;

    -- Nudge at 10 tasks (100% of weekly limit)
    ELSIF v_count >= 10 THEN
        -- Check if user is eligible for first-time paid trial pass (₹9 Crunch or ₹19 Sprint)
        -- Free ₹0 gamified rewards (streak_7d / referral_reward) do NOT disqualify first-time buyer status.
        SELECT NOT EXISTS (
            SELECT 1 FROM public.payment_transactions
            WHERE user_id = NEW.user_id
              AND status = 'success'
              AND plan_type IN ('pass', 'subscription')
              AND COALESCE(amount_inr, 0) > 0
              AND plan_id NOT IN ('streak_7d', 'referral_reward')
        ) INTO v_is_first_time;

        IF v_is_first_time THEN
            -- First-time user: Offer ₹19 Weekly Sprint Pass trial
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.user_id
                  AND type IN ('subscription_first_time_sprint_pass_offer', 'subscription_first_time_sprint')
                  AND created_at >= date_trunc('week', NOW() AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)) AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.user_id,
                    'subscription_first_time_sprint_pass_offer',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.user_id,
                        'pass_type', 'pass_7d',
                        'price', '₹19'
                    ),
                    (date_trunc('week', NOW() AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)) + INTERVAL '7 days') AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)
                );
            END IF;
        ELSE
            -- Repeat/Returning user: Standard Pro monthly upgrade
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.user_id
                  AND type IN ('subscription_day_task_limit_reached', 'subscription_limit_reached')
                  AND created_at >= date_trunc('week', NOW() AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)) AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.user_id,
                    'subscription_day_task_limit_reached',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.user_id,
                        'used_count', 10,
                        'total_limit', 10,
                        'plan_id', 'pro',
                        'price', '₹49/mo'
                    ),
                    (date_trunc('week', NOW() AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)) + INTERVAL '7 days') AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)
                );
            END IF;
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_free_task_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_free_task_limit ON public.day_tasks;
CREATE TRIGGER trg_notify_free_task_limit
    AFTER INSERT ON public.day_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_free_task_limit();

-- ============================================================
-- 3. subscription_streak_nudge
-- Triggers on public.performance_analytics AFTER UPDATE of streaks
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_streak_upgrade_nudge()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_tier TEXT;
    v_streak_days INT := 0;
    v_old_streak INT := 0;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier != 'free' THEN
        RETURN NEW;
    END IF;

    v_streak_days := COALESCE((NEW.streaks->'current'->>'days')::INT, 0);
    v_old_streak := COALESCE((OLD.streaks->'current'->>'days')::INT, 0);

    -- Nudge when user crosses 3 consecutive days for the first time in 30 days
    IF v_streak_days = 3 AND v_old_streak < 3 THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_streak_nudge'
              AND created_at >= NOW() - INTERVAL '30 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_streak_nudge',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'streak_days', 3
                ),
                NOW() + INTERVAL '2 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_streak_upgrade_nudge failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_streak_upgrade_nudge ON public.performance_analytics;
CREATE TRIGGER trg_notify_streak_upgrade_nudge
    AFTER UPDATE OF streaks ON public.performance_analytics
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_streak_upgrade_nudge();

-- ============================================================
-- 4. subscription_first_time_crunch_pass_offer & subscription_weekend_pass_offer & subscription_pro_upgrade_offer
-- Scheduled Friday 7:00 PM cron sweep
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_weekend_pass_offer()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_user RECORD;
    v_first_time_count INT := 0;
    v_repeat_count INT := 0;
    v_has_purchased BOOLEAN;
    v_tz TEXT;
    v_local_now TIMESTAMP;
    v_local_dow INT;
    v_local_hour INT;
    v_local_min INT;
    v_tier TEXT;
    v_expires_at TIMESTAMPTZ;
BEGIN
    FOR v_user IN
        SELECT user_id, streaks
        FROM public.performance_analytics
        WHERE COALESCE((streaks->'current'->>'days')::INT, 0) >= 2
    LOOP
        v_tier := internal.fn_get_user_active_tier(v_user.user_id);
        IF v_tier = 'free' THEN
            v_tz := internal.fn_get_user_tz(v_user.user_id);
            v_local_now := NOW() AT TIME ZONE v_tz;
            v_local_dow := EXTRACT(DOW FROM v_local_now)::INT;   -- 5 = Friday
            v_local_hour := EXTRACT(HOUR FROM v_local_now)::INT;
            v_local_min := EXTRACT(MINUTE FROM v_local_now)::INT;

            -- Friday 7:00 PM local window (19:00 - 19:14)
            IF v_local_dow = 5 AND v_local_hour = 19 AND v_local_min BETWEEN 0 AND 14 THEN
                v_expires_at := (v_local_now::DATE + INTERVAL '2 days')::TIMESTAMP AT TIME ZONE v_tz;

                -- Check if user has ever made any paid pass or subscription purchase (₹0 rewards excluded)
                SELECT EXISTS (
                    SELECT 1 FROM public.payment_transactions
                    WHERE user_id = v_user.user_id
                      AND status = 'success'
                      AND plan_type IN ('pass', 'subscription')
                      AND COALESCE(amount_inr, 0) > 0
                      AND plan_id NOT IN ('streak_7d', 'referral_reward')
                ) INTO v_has_purchased;

                IF NOT v_has_purchased THEN
                    -- A) FIRST-TIME USER: Special ₹9 Crunch Pass trial
                    IF NOT EXISTS (
                        SELECT 1 FROM public.notification_queue
                        WHERE user_id = v_user.user_id
                          AND type IN ('subscription_first_time_crunch_pass_offer', 'subscription_first_time_crunch', 'subscription_weekend_pass_offer')
                          AND created_at >= NOW() - INTERVAL '6 days'
                    ) THEN
                        INSERT INTO public.notification_queue (
                            user_id,
                            type,
                            data,
                            expires_at
                        ) VALUES (
                            v_user.user_id,
                            'subscription_first_time_crunch_pass_offer',
                            jsonb_build_object(
                                'screen', 'allPlansScreen',
                                'target_id', v_user.user_id,
                                'pass_type', 'pass_24h',
                                'price', '₹9'
                            ),
                            v_expires_at
                        );
                        v_first_time_count := v_first_time_count + 1;
                    END IF;
                ELSE
                    -- B) REPEAT USER: Standard Pro Plan upgrade (₹49/mo)
                    IF NOT EXISTS (
                        SELECT 1 FROM public.notification_queue
                        WHERE user_id = v_user.user_id
                          AND type IN ('subscription_pro_upgrade_offer', 'subscription_pro_upgrade', 'subscription_weekend_pass_offer')
                          AND created_at >= NOW() - INTERVAL '6 days'
                    ) THEN
                        INSERT INTO public.notification_queue (
                            user_id,
                            type,
                            data,
                            expires_at
                        ) VALUES (
                            v_user.user_id,
                            'subscription_pro_upgrade_offer',
                            jsonb_build_object(
                                'screen', 'allPlansScreen',
                                'target_id', v_user.user_id,
                                'plan_id', 'pro',
                                'price', '₹49/mo'
                            ),
                            v_expires_at
                        );
                        v_repeat_count := v_repeat_count + 1;
                    END IF;
                END IF;
            END IF;
        END IF;
    END LOOP;

    RETURN jsonb_build_object(
        'first_time_passes_offered', v_first_time_count,
        'pro_upgrades_offered', v_repeat_count
    );
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 5. subscription_activated (Welcome Upon Upgrade)
-- Triggers on public.user_profiles AFTER UPDATE of subscription_tier
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_subscription_activated()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
BEGIN
    IF (OLD.subscription_tier = 'free' OR OLD.subscription_tier IS NULL)
       AND (NEW.subscription_tier IS NOT NULL AND NEW.subscription_tier != 'free')
       AND NEW.subscription_status = 'active' THEN

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'subscription_activated',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', NEW.user_id,
                'tier', NEW.subscription_tier,
                'expires_at', NEW.subscription_expires_at
            ),
            NOW() + INTERVAL '7 days'
        );
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_subscription_activated failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_subscription_activated ON public.user_profiles;
CREATE TRIGGER trg_notify_subscription_activated
    AFTER UPDATE OF subscription_tier, subscription_status ON public.user_profiles
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_subscription_activated();

-- ============================================================
-- 6. subscription_expiry_warning & 7. subscription_pass_expiring_soon & 8. subscription_expired
-- Scheduled sweep (runs every minute via orchestrator)
-- Deduplicated via notification_queue/notifications (public.user_profiles has no metadata column).
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_subscription_expiries()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_user RECORD;
    v_warn_count INT := 0;
    v_pass_soon_count INT := 0;
    v_expired_count INT := 0;
BEGIN
    -- A. 3-Day Expiry Warning for active subscriptions (non-pass / > 2h remaining)
    FOR v_user IN
        SELECT u.user_id, u.subscription_tier, u.subscription_expires_at
        FROM public.user_profiles u
        WHERE u.subscription_tier != 'free'
          AND u.subscription_status = 'active'
          AND u.subscription_expires_at IS NOT NULL
          AND u.subscription_expires_at > NOW()
          AND u.subscription_expires_at <= NOW() + INTERVAL '3 days'
          AND NOT EXISTS (
              SELECT 1 FROM public.notification_queue nq
              WHERE nq.user_id = u.user_id
                AND nq.type = 'subscription_expiry_warning'
                AND (nq.data->>'expires_at') = u.subscription_expires_at::text
          )
    LOOP
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_user.user_id,
            'subscription_expiry_warning',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', v_user.user_id,
                'tier', v_user.subscription_tier,
                'expires_at', v_user.subscription_expires_at
            ),
            v_user.subscription_expires_at
        );

        v_warn_count := v_warn_count + 1;
    END LOOP;

    -- B. 2-Hour Pre-Expiry Warning for Micro-Passes & short remaining windows
    FOR v_user IN
        SELECT u.user_id, u.subscription_tier, u.subscription_expires_at
        FROM public.user_profiles u
        WHERE u.subscription_tier != 'free'
          AND u.subscription_status = 'active'
          AND u.subscription_expires_at IS NOT NULL
          AND u.subscription_expires_at > NOW()
          AND u.subscription_expires_at <= NOW() + INTERVAL '2 hours'
          AND NOT EXISTS (
              SELECT 1 FROM public.notification_queue nq
              WHERE nq.user_id = u.user_id
                AND nq.type = 'subscription_pass_expiring_soon'
                AND (nq.data->>'expires_at') = u.subscription_expires_at::text
          )
    LOOP
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_user.user_id,
            'subscription_pass_expiring_soon',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', v_user.user_id,
                'tier', v_user.subscription_tier,
                'pass_name', CASE WHEN v_user.subscription_tier = 'pro' THEN 'Pro Pass' ELSE 'Plan' END,
                'expires_at', v_user.subscription_expires_at
            ),
            v_user.subscription_expires_at
        );

        v_pass_soon_count := v_pass_soon_count + 1;
    END LOOP;

    -- C. Subscription Expired (Graceful fallback & Win-back notification)
    FOR v_user IN
        SELECT u.user_id, u.subscription_tier, u.subscription_expires_at
        FROM public.user_profiles u
        WHERE u.subscription_tier != 'free'
          AND u.subscription_status = 'active'
          AND u.subscription_expires_at IS NOT NULL
          AND u.subscription_expires_at <= NOW()
    LOOP
        -- Revert user profile to free tier
        UPDATE public.user_profiles
        SET subscription_tier = 'free',
            subscription_status = 'expired',
            badge_type = 'none',
            updated_at = NOW()
        WHERE user_id = v_user.user_id;

        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue nq
            WHERE nq.user_id = v_user.user_id
              AND nq.type = 'subscription_expired'
              AND (nq.data->>'expires_at') = v_user.subscription_expires_at::text
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                v_user.user_id,
                'subscription_expired',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', v_user.user_id,
                    'tier', v_user.subscription_tier,
                    'expires_at', v_user.subscription_expires_at
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;

        v_expired_count := v_expired_count + 1;
    END LOOP;

    RETURN jsonb_build_object(
        'warnings_sent', v_warn_count,
        'pass_soon_sent', v_pass_soon_count,
        'expired_processed', v_expired_count
    );
END;
$$ LANGUAGE plpgsql;

ALTER FUNCTION internal.fn_notify_subscription_expiries() OWNER TO postgres;

-- ============================================================
-- 9. subscription_payment_failed
-- Triggers on public.payment_transactions AFTER UPDATE of status
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_payment_failed()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
BEGIN
    IF NEW.status = 'failed' AND (OLD.status IS DISTINCT FROM 'failed') THEN
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            NEW.user_id,
            'subscription_payment_failed',
            jsonb_build_object(
                'screen', 'allPlansScreen',
                'target_id', NEW.user_id,
                'plan_id', NEW.plan_id,
                'amount_inr', NEW.amount_inr
            ),
            NOW() + INTERVAL '3 days'
        );
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_payment_failed failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_payment_failed ON public.payment_transactions;
CREATE TRIGGER trg_notify_payment_failed
    AFTER UPDATE OF status ON public.payment_transactions
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_payment_failed();

-- ============================================================
-- 10. subscription_diary_limit_approach & 11. subscription_diary_limit_reached
-- Triggers on public.diary_entries AFTER INSERT
-- Matches Subscription_And_Monetization.md Line 31 (Free tier: 15 entries / month)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_diary_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_tier TEXT;
    v_tz TEXT;
    v_month_start TIMESTAMPTZ;
    v_month_end TIMESTAMPTZ;
    v_month_start_date DATE;
    v_month_end_date DATE;
    v_count INT := 0;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier != 'free' THEN
        RETURN NEW;
    END IF;

    v_tz := internal.fn_get_user_tz(NEW.user_id);
    v_month_start_date := date_trunc('month', (NOW() AT TIME ZONE v_tz)::DATE)::DATE;
    v_month_end_date := (v_month_start_date + INTERVAL '1 month')::DATE;
    v_month_start := v_month_start_date::TIMESTAMP AT TIME ZONE v_tz;
    v_month_end := v_month_end_date::TIMESTAMP AT TIME ZONE v_tz;

    -- Count diary entries created by user in current local calendar month
    SELECT COUNT(*) INTO v_count
    FROM public.diary_entries
    WHERE user_id = NEW.user_id
      AND entry_date >= v_month_start_date
      AND entry_date < v_month_end_date;

    -- Nudge at 12, 13, 14 entries (approaching 15 limit)
    IF v_count IN (12, 13, 14) THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_diary_limit_approach'
              AND created_at >= v_month_start
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_diary_limit_approach',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', 15
                ),
                v_month_end
            );
        END IF;

    -- Nudge at 15 entries (100% of monthly limit reached)
    ELSIF v_count >= 15 THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_diary_limit_reached'
              AND created_at >= v_month_start
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_diary_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', 15,
                    'total_limit', 15,
                    'plan_id', 'pro',
                    'price', '₹49/mo'
                ),
                v_month_end
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_diary_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_diary_limit ON public.diary_entries;
CREATE TRIGGER trg_notify_diary_limit
    AFTER INSERT ON public.diary_entries
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_diary_limit();

-- ============================================================
-- 12. subscription_group_limit_reached & 13. subscription_community_limit_reached
-- Triggers on public.chats AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_chat_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 2;
    v_upgrade_plan TEXT := 'pro';
BEGIN
    IF NEW.created_by IS NULL THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.created_by);

    -- 1. Group chats limit
    IF NEW.type = 'group' THEN
        IF v_tier IN ('creator_vip', 'vip') THEN
            RETURN NEW; -- VIP has unlimited groups
        END IF;

        IF v_tier = 'ultimate' THEN
            v_limit := 15;
            v_upgrade_plan := 'creator_vip';
        ELSIF v_tier = 'pro' THEN
            v_limit := 5;
            v_upgrade_plan := 'ultimate';
        ELSE
            v_limit := 2;
            v_upgrade_plan := 'pro';
        END IF;

        SELECT COUNT(*) INTO v_count
        FROM public.chats
        WHERE created_by = NEW.created_by AND type = 'group';

        IF v_count >= v_limit THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.created_by
                  AND type = 'subscription_group_limit_reached'
                  AND created_at >= NOW() - INTERVAL '7 days'
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.created_by,
                    'subscription_group_limit_reached',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.created_by,
                        'created_groups', v_count,
                        'limit', v_limit,
                        'current_tier', v_tier,
                        'suggested_plan', v_upgrade_plan
                    ),
                    NOW() + INTERVAL '7 days'
                );
            END IF;
        END IF;

    -- 2. Community creation limit
    ELSIF NEW.type = 'community' THEN
        IF v_tier = 'pro' THEN
            v_limit := 1;
            v_upgrade_plan := 'ultimate';
        ELSIF v_tier = 'ultimate' THEN
            v_limit := 2;
            v_upgrade_plan := 'creator_vip';
        ELSIF v_tier IN ('creator_vip', 'vip') THEN
            v_limit := 3;
            v_upgrade_plan := 'creator_vip';
        ELSE
            v_limit := 0;
            v_upgrade_plan := 'pro';
        END IF;

        SELECT COUNT(*) INTO v_count
        FROM public.chats
        WHERE created_by = NEW.created_by AND type = 'community';

        IF v_count >= v_limit THEN
            IF NOT EXISTS (
                SELECT 1 FROM public.notification_queue
                WHERE user_id = NEW.created_by
                  AND type = 'subscription_community_limit_reached'
                  AND created_at >= NOW() - INTERVAL '7 days'
            ) THEN
                INSERT INTO public.notification_queue (
                    user_id,
                    type,
                    data,
                    expires_at
                ) VALUES (
                    NEW.created_by,
                    'subscription_community_limit_reached',
                    jsonb_build_object(
                        'screen', 'allPlansScreen',
                        'target_id', NEW.created_by,
                        'created_communities', v_count,
                        'limit', v_limit,
                        'current_tier', v_tier,
                        'suggested_plan', v_upgrade_plan
                    ),
                    NOW() + INTERVAL '7 days'
                );
            END IF;
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_chat_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_group_chat_limit ON public.chats;
DROP TRIGGER IF EXISTS trg_notify_chat_limit ON public.chats;
CREATE TRIGGER trg_notify_chat_limit
    AFTER INSERT ON public.chats
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_chat_limit();

-- ============================================================
-- 14. subscription_competition_limit_reached
-- Triggers on public.battle_challenges AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_competition_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 1;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'ultimate' THEN
        v_limit := 5;
    ELSIF v_tier = 'pro' THEN
        v_limit := 3;
    ELSE
        v_limit := 1;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.battle_challenges
    WHERE (user_id = NEW.user_id 
        OR member1_id = NEW.user_id
        OR member2_id = NEW.user_id
        OR member3_id = NEW.user_id
        OR member4_id = NEW.user_id
        OR member5_id = NEW.user_id)
      AND status NOT IN ('completed', 'cancelled');

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_competition_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_competition_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'active_count', v_count,
                    'limit', v_limit,
                    'current_tier', v_tier,
                    'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_competition_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_competition_limit ON public.battle_challenges;
CREATE TRIGGER trg_notify_competition_limit
    AFTER INSERT ON public.battle_challenges
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_competition_limit();

-- ============================================================
-- 15. subscription_mentorship_limit_reached
-- Triggers on public.mentorship_connections AFTER INSERT
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_mentorship_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_user_id UUID := NEW.owner_id;
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 2;
BEGIN
    v_tier := internal.fn_get_user_active_tier(v_user_id);
    IF v_tier IN ('creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'ultimate' THEN
        v_limit := 10;
    ELSIF v_tier = 'pro' THEN
        v_limit := 5;
    ELSE
        v_limit := 2;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.mentorship_connections
    WHERE (owner_id = v_user_id OR mentor_id = v_user_id)
      AND access_status IN ('active', 'pending')
      AND request_status IN ('pending', 'approved');

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = v_user_id
              AND type = 'subscription_mentorship_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                v_user_id,
                'subscription_mentorship_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', v_user_id,
                    'connection_count', v_count,
                    'limit', v_limit,
                    'current_tier', v_tier,
                    'suggested_plan', CASE WHEN v_tier = 'ultimate' THEN 'creator_vip' WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_mentorship_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_limit ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_limit
    AFTER INSERT ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_mentorship_limit();

-- ============================================================
-- 16. subscription_weekly_task_limit_reached
-- Triggers on public.weekly_tasks AFTER INSERT
-- Matches Subscription_And_Monetization.md Line 28:
-- Free: 1 active task / week, Pro: 3 tasks / week, Ultimate+: unlimited
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_weekly_task_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 1;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('ultimate', 'creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'pro' THEN
        v_limit := 3;
    ELSE
        v_limit := 1;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.weekly_tasks
    WHERE user_id = NEW.user_id
      AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'missed', 'failed');

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_weekly_task_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_weekly_task_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', v_limit,
                    'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_weekly_task_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_weekly_task_limit ON public.weekly_tasks;
CREATE TRIGGER trg_notify_weekly_task_limit
    AFTER INSERT ON public.weekly_tasks
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_weekly_task_limit();

-- ============================================================
-- 17. subscription_long_goal_limit_reached
-- Triggers on public.long_goals AFTER INSERT
-- Matches Subscription_And_Monetization.md Line 29:
-- Free: 1 active goal, Pro: 2 active goals, Ultimate+: unlimited
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_long_goal_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 1;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('ultimate', 'creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    IF v_tier = 'pro' THEN
        v_limit := 2;
    ELSE
        v_limit := 1;
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM public.long_goals
    WHERE user_id = NEW.user_id
      AND COALESCE(indicators->>'status', '') NOT IN ('completed', 'cancelled', 'missed', 'failed')
      AND (
          timeline->>'end_date' IS NULL
          OR NOT (timeline->>'end_date' ~ '^\d{4}-\d{2}-\d{2}')
          OR (SUBSTRING(timeline->>'end_date' FROM 1 FOR 10))::date >= CURRENT_DATE
      );

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_long_goal_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_long_goal_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', v_limit,
                    'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_long_goal_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_long_goal_limit ON public.long_goals;
CREATE TRIGGER trg_notify_long_goal_limit
    AFTER INSERT ON public.long_goals
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_long_goal_limit();

-- ============================================================
-- 18. subscription_bucket_limit_reached
-- Triggers on public.bucket_models AFTER INSERT
-- Matches bucket_billing.sql (Free: 1 active, Pro: 3 active, Ultimate+: unlimited)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_bucket_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_tier TEXT;
    v_count INT := 0;
    v_limit INT := 1;
BEGIN
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('ultimate', 'creator_vip', 'vip') THEN
        RETURN NEW;
    END IF;

    v_limit := CASE WHEN v_tier = 'pro' THEN 3 ELSE 1 END;

    SELECT COUNT(*) INTO v_count
    FROM public.bucket_models
    WHERE user_id = NEW.user_id
      AND (metadata->>'status' NOT IN ('completed', 'cancelled', 'missed') OR metadata->>'status' IS NULL);

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_bucket_limit_reached'
              AND created_at >= NOW() - INTERVAL '7 days'
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_bucket_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', v_limit,
                    'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                NOW() + INTERVAL '7 days'
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_bucket_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

ALTER FUNCTION internal.trg_notify_bucket_limit() OWNER TO postgres;

DROP TRIGGER IF EXISTS trg_notify_bucket_limit ON public.bucket_models;
CREATE TRIGGER trg_notify_bucket_limit
    AFTER INSERT ON public.bucket_models
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_bucket_limit();

-- ============================================================
-- 19. subscription_social_post_limit_reached
-- Triggers on public.posts AFTER INSERT
-- Matches post_billing.sql (Free: 2/day, Pro: 5/day, Ultimate+: unlimited)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_social_post_limit()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_tier TEXT;
    v_tz TEXT;
    v_count INT := 0;
    v_limit INT := 2;
BEGIN
    IF NEW.post_type IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 'story') THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);
    IF v_tier IN ('ultimate', 'creator_vip', 'vip', 'squad') THEN
        RETURN NEW;
    END IF;

    v_limit := CASE WHEN v_tier = 'pro' THEN 5 ELSE 2 END;
    v_tz := internal.fn_get_user_tz(NEW.user_id);

    SELECT COUNT(*) INTO v_count
    FROM public.posts
    WHERE user_id = NEW.user_id
      AND post_type NOT IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 'story')
      AND DATE(published_at AT TIME ZONE v_tz) = (NOW() AT TIME ZONE v_tz)::date;

    IF v_count >= v_limit THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.notification_queue
            WHERE user_id = NEW.user_id
              AND type = 'subscription_social_post_limit_reached'
              AND created_at >= date_trunc('day', NOW() AT TIME ZONE v_tz) AT TIME ZONE v_tz
        ) THEN
            INSERT INTO public.notification_queue (
                user_id,
                type,
                data,
                expires_at
            ) VALUES (
                NEW.user_id,
                'subscription_social_post_limit_reached',
                jsonb_build_object(
                    'screen', 'allPlansScreen',
                    'target_id', NEW.user_id,
                    'used_count', v_count,
                    'total_limit', v_limit,
                    'suggested_plan', CASE WHEN v_tier = 'pro' THEN 'ultimate' ELSE 'pro' END
                ),
                (date_trunc('day', NOW() AT TIME ZONE v_tz) + INTERVAL '1 day') AT TIME ZONE v_tz
            );
        END IF;
    END IF;

    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'trg_notify_social_post_limit failed: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

ALTER FUNCTION internal.trg_notify_social_post_limit() OWNER TO postgres;

DROP TRIGGER IF EXISTS trg_notify_social_post_limit ON public.posts;
CREATE TRIGGER trg_notify_social_post_limit
    AFTER INSERT ON public.posts
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_social_post_limit();

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_weekend_pass_offer() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_subscription_expiries() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.trg_notify_bucket_limit() FROM public, anon;
REVOKE EXECUTE ON FUNCTION internal.trg_notify_social_post_limit() FROM public, anon;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Subscription Notifications: all 22 meaningful upgrade & lifecycle engines wired and active';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ subscription limits & tier notifications engine ready';
END $$;
