-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/competition_notifications.sql
-- MODULE: Competitions (Pure Event-Driven Trigger)
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. competition_added_as_member -- user is added to a battle by another user
--   2. competition_no_opponents    -- reminder when a user has no opponents (7 PM local)
--   3. competition_empty_slots     -- warning when a battle has <5 participants (7 PM local)
--   4. competition_going_to_lose   -- real-time alert when a user's rank drops
--   5. competition_won             -- sent once when the battle ends and user placed #1
--   6. competition_lost            -- sent once when the battle ends and user did not place #1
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

    -- 1. Try public.user_profiles.timezone (primary source updated by app)
    BEGIN
        SELECT NULLIF(TRIM(timezone), '') INTO v_tz
        FROM public.user_profiles
        WHERE user_id = p_user_id;

        IF v_tz IS NOT NULL AND v_tz <> '' AND v_tz <> 'auto' AND v_tz <> 'UTC' THEN
            IF EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = v_tz) THEN
                RETURN v_tz;
            END IF;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    -- 2. Try public.user_settings.localization->>'timezone'
    BEGIN
        SELECT NULLIF(TRIM(localization->>'timezone'), 'auto') INTO v_tz
        FROM public.user_settings
        WHERE user_id = p_user_id;

        IF v_tz IS NOT NULL AND v_tz <> '' AND v_tz <> 'auto' AND v_tz <> 'UTC' THEN
            IF EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = v_tz) THEN
                RETURN v_tz;
            END IF;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    -- Standard application default is Asia/Kolkata
    RETURN 'Asia/Kolkata';
EXCEPTION WHEN OTHERS THEN
    RETURN 'Asia/Kolkata';
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION internal.fn_cast_to_timestamptz(p_time_str TEXT, p_user_id UUID DEFAULT NULL)
RETURNS TIMESTAMPTZ AS $$
DECLARE
    v_tz TEXT;
BEGIN
    IF p_time_str IS NULL OR p_time_str = '' THEN
        RETURN NULL;
    END IF;
    v_tz := internal.fn_get_user_tz(p_user_id);
    IF p_time_str ~ 'Z$' OR p_time_str ~ '[+-]\d{2}(:?\d{2})?$' THEN
        RETURN p_time_str::TIMESTAMPTZ;
    ELSE
        RETURN (p_time_str::TIMESTAMP) AT TIME ZONE v_tz;
    END IF;
EXCEPTION WHEN OTHERS THEN
    RETURN p_time_str::TIMESTAMPTZ;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

-- ============================================================
-- 1. competition_added_as_member
-- ============================================================

-- ============================================================
-- 3. competition_added_as_member
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_competition_added()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_owner_name TEXT;
    v_sender_avatar TEXT;
    v_target_id UUID;
BEGIN
    IF NEW.status != 'active' THEN
        RETURN NEW;
    END IF;

    v_target_id := NULL;
    IF NEW.member1_id IS NOT NULL AND (OLD.member1_id IS NULL OR OLD.member1_id != NEW.member1_id) THEN
        v_target_id := NEW.member1_id;
    ELSIF NEW.member2_id IS NOT NULL AND (OLD.member2_id IS NULL OR OLD.member2_id != NEW.member2_id) THEN
        v_target_id := NEW.member2_id;
    ELSIF NEW.member3_id IS NOT NULL AND (OLD.member3_id IS NULL OR OLD.member3_id != NEW.member3_id) THEN
        v_target_id := NEW.member3_id;
    ELSIF NEW.member4_id IS NOT NULL AND (OLD.member4_id IS NULL OR OLD.member4_id != NEW.member4_id) THEN
        v_target_id := NEW.member4_id;
    ELSIF NEW.member5_id IS NOT NULL AND (OLD.member5_id IS NULL OR OLD.member5_id != NEW.member5_id) THEN
        v_target_id := NEW.member5_id;
    END IF;

    IF v_target_id IS NOT NULL THEN
        SELECT COALESCE(display_name, username, 'Someone'), profile_url INTO v_owner_name, v_sender_avatar
        FROM public.user_profiles WHERE user_id = NEW.user_id;

        INSERT INTO public.notification_queue (user_id, type, data, expires_at)
        VALUES (
            v_target_id,
            'competition_added_as_member',
            jsonb_build_object(
                'battle_id', NEW.id,
                'owner_id', NEW.user_id,
                'screen', 'competitions',
                'sender_avatar', v_sender_avatar,
                'sender_name', v_owner_name,
                'actor_name', v_owner_name,
                'target_id', NEW.id,
                'title', COALESCE(NEW.title, 'a competition')
            ),
            NOW() + INTERVAL '7 days'
        );
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_competition_added ON public.battle_challenges;
CREATE TRIGGER trg_notify_competition_added
    AFTER UPDATE ON public.battle_challenges
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_competition_added();

-- ============================================================
-- 4. competition_no_opponents (7:00 PM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_competition_no_opponents()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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
          AND (metadata->>'last_no_opponents_notified_date' IS NULL OR (metadata->>'last_no_opponents_notified_date')::date < CURRENT_DATE)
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

-- ============================================================
-- 5. competition_empty_slots (7:00 PM local)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_competition_empty_slots()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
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
          AND (metadata->>'last_empty_slots_notified_date' IS NULL OR (metadata->>'last_empty_slots_notified_date')::date < CURRENT_DATE)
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

-- ============================================================
-- 6. competition_going_to_lose (real-time rank drop)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.trg_notify_competition_rank_changed()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_slots TEXT[] := ARRAY['user', 'member1', 'member2', 'member3', 'member4', 'member5'];
    v_slot TEXT;
    v_old_rank INT;
    v_new_rank INT;
    v_member_id UUID;
    i INT;
BEGIN
    IF NEW.status != 'active' THEN
        RETURN NEW;
    END IF;

    FOR i IN 1..array_length(v_slots, 1) LOOP
        v_slot := v_slots[i];

        IF v_slot = 'user' THEN
            v_member_id := NEW.user_id;
            v_old_rank := (OLD.user_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.user_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member1' THEN
            v_member_id := NEW.member1_id;
            v_old_rank := (OLD.member1_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member1_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member2' THEN
            v_member_id := NEW.member2_id;
            v_old_rank := (OLD.member2_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member2_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member3' THEN
            v_member_id := NEW.member3_id;
            v_old_rank := (OLD.member3_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member3_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member4' THEN
            v_member_id := NEW.member4_id;
            v_old_rank := (OLD.member4_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member4_stats->'profile'->>'competition_rank')::int;
        ELSIF v_slot = 'member5' THEN
            v_member_id := NEW.member5_id;
            v_old_rank := (OLD.member5_stats->'profile'->>'competition_rank')::int;
            v_new_rank := (NEW.member5_stats->'profile'->>'competition_rank')::int;
        END IF;

        IF v_member_id IS NOT NULL AND v_old_rank IS NOT NULL AND v_new_rank IS NOT NULL THEN
            IF v_new_rank > v_old_rank AND v_old_rank > 0 THEN
                INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                VALUES (
                    v_member_id,
                    'competition_going_to_lose',
                    jsonb_build_object(
                        'battle_id', NEW.id,
                        'screen', 'competitions',
                        'target_id', NEW.id,
                        'title', NEW.title
                    ),
                    NOW() + INTERVAL '24 hours'
                );
            END IF;
        END IF;
    END LOOP;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_competition_rank_changed ON public.battle_challenges;
CREATE TRIGGER trg_notify_competition_rank_changed
    AFTER UPDATE ON public.battle_challenges
    FOR EACH ROW
    EXECUTE FUNCTION internal.trg_notify_competition_rank_changed();

-- ============================================================
-- 7. competition_won / 8. competition_lost (once at 7:00 PM on ends_at)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_competition_outcomes()
RETURNS JSONB SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_battle RECORD;
    v_count INT := 0;
    v_now TIMESTAMPTZ := NOW();
    v_seven_pm TIMESTAMPTZ;
    v_slots TEXT[] := ARRAY['user', 'member1', 'member2', 'member3', 'member4', 'member5'];
    v_slot TEXT;
    v_member_id UUID;
    v_rank INT;
    i INT;
BEGIN
    FOR v_battle IN
        SELECT * FROM public.battle_challenges
        WHERE status = 'active'
          AND ends_at::date = CURRENT_DATE
          AND NOT (COALESCE(metadata, '{}'::jsonb) ? 'outcome_7pm_notified')
    LOOP
        v_seven_pm := internal.fn_cast_to_timestamptz((CURRENT_DATE + '19:00:00'::time)::text, v_battle.user_id);
        IF v_now >= v_seven_pm THEN
            FOR i IN 1..array_length(v_slots, 1) LOOP
                v_slot := v_slots[i];

                IF v_slot = 'user' THEN
                    v_member_id := v_battle.user_id;
                    v_rank := (v_battle.user_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member1' THEN
                    v_member_id := v_battle.member1_id;
                    v_rank := (v_battle.member1_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member2' THEN
                    v_member_id := v_battle.member2_id;
                    v_rank := (v_battle.member2_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member3' THEN
                    v_member_id := v_battle.member3_id;
                    v_rank := (v_battle.member3_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member4' THEN
                    v_member_id := v_battle.member4_id;
                    v_rank := (v_battle.member4_stats->'profile'->>'competition_rank')::int;
                ELSIF v_slot = 'member5' THEN
                    v_member_id := v_battle.member5_id;
                    v_rank := (v_battle.member5_stats->'profile'->>'competition_rank')::int;
                END IF;

                IF v_member_id IS NOT NULL AND v_rank IS NOT NULL THEN
                    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
                    VALUES (
                        v_member_id,
                        CASE WHEN v_rank = 1 THEN 'competition_won' ELSE 'competition_lost' END,
                        jsonb_build_object(
                            'battle_id', v_battle.id,
                            'rank', v_rank,
                            'screen', 'competitions',
                            'target_id', v_battle.id,
                            'title', v_battle.title
                        ),
                        NOW() + INTERVAL '7 days'
                    );
                END IF;
            END LOOP;

            UPDATE public.battle_challenges
            SET status = 'completed',
                metadata = COALESCE(metadata, '{}'::jsonb) || '{"outcome_7pm_notified": true}'::jsonb
            WHERE id = v_battle.id;

            v_count := v_count + 1;
        END IF;
    END LOOP;
    RETURN jsonb_build_object('outcomes_processed', v_count);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_notify_competition_no_opponents() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_competition_empty_slots() FROM public, anon, authenticated;
REVOKE EXECUTE ON FUNCTION internal.fn_notify_competition_outcomes() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Competition Notifications: pure-event triggers with zero hardcoded copy';
END $$;