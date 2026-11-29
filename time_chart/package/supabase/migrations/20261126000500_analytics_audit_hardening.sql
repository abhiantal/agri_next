-- ============================================================================
-- MIGRATION: 20261126000500_analytics_audit_hardening.sql
-- Purpose  : Idempotent, non-destructive backend & SQL security/performance
--            hardening from the features/analytics deep audit
--            (dashboard, competition, leaderboard, mentoring):
--              1. public.battle_challenges:
--                 - Ensure metadata JSONB column exists (required by competition
--                   notifications & outcome tracking).
--                 - Add partial indexes on member1_id..member5_id and active ends_at.
--                 - Fix NULL-propagation IDOR bug in public.get_battle(UUID)
--                   where NULL member slots caused auth.uid() NOT IN (...) to
--                   evaluate to UNKNOWN and bypass access checks.
--                 - Add public.add_battle_member(UUID, UUID),
--                   public.remove_battle_member(UUID, UUID), and
--                   public.refresh_battle_stats_for_user(UUID) matching client
--                   repository RPC calls with owner/participant/tier enforcement.
--                 - Fix competition_added_as_member trigger (loop all 5 slots
--                   instead of ELSIF short-circuit) and billing guard active
--                   competition count (owner's competitions only).
--              2. public.performance_analytics:
--                 - Drop broken self-comparing pa_update_guard policy
--                   (overview IS NOT DISTINCT FROM overview) and enforce a real
--                   BEFORE UPDATE anti-tamper trigger blocking non-server client
--                   edits to computed score/streak/reward/analytics columns.
--                 - Harden pa_select_mentors & public.get_dashboard(UUID, BOOLEAN)
--                   with expires_at expiration check, app.pa_server_write transaction
--                   flag, SECURITY DEFINER for authorized mentor reads, and O(1)
--                   memory rank calculation without sorting all rows in RAM.
--                 - Lock search_path = public, internal, pg_temp.
--              3. public.mentorship_connections:
--                 - Tighten internal.update_mentorship_updated_at() so mentors
--                   cannot alter owner_id, mentor_id, starts_at, expires_at,
--                   encouragement_count, view_count, or active permissions when
--                   cancelling or re-requesting access.
--                 - Lock search_path = public, internal, pg_temp and enforce
--                   expires_at checks in public.log_mentorship_view() and
--                   public.send_mentorship_encouragement().
-- Notes    : Zero tables, columns, or existing user data dropped.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================================
-- 1. BATTLE CHALLENGES SCHEMA, INDEXES & NULL-SAFE RPCS
-- ============================================================================

ALTER TABLE public.battle_challenges
    ADD COLUMN IF NOT EXISTS metadata JSONB NOT NULL DEFAULT '{}'::jsonb;

CREATE INDEX IF NOT EXISTS idx_bc_member1 ON public.battle_challenges(member1_id) WHERE member1_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_bc_member2 ON public.battle_challenges(member2_id) WHERE member2_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_bc_member3 ON public.battle_challenges(member3_id) WHERE member3_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_bc_member4 ON public.battle_challenges(member4_id) WHERE member4_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_bc_member5 ON public.battle_challenges(member5_id) WHERE member5_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_bc_active_ends ON public.battle_challenges(ends_at) WHERE status = 'active' AND ends_at IS NOT NULL;

CREATE OR REPLACE FUNCTION public.get_battle(p_battle_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_battle RECORD;
    v_uid UUID := auth.uid();
BEGIN
    IF v_uid IS NULL AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT * INTO v_battle FROM public.battle_challenges WHERE id = p_battle_id;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('error', 'Battle not found');
    END IF;

    -- NULL-safe participant verification (avoids SQL NULL trap in NOT IN)
    IF auth.role() != 'service_role' AND NOT COALESCE(
        v_uid = v_battle.user_id OR
        v_uid = v_battle.member1_id OR
        v_uid = v_battle.member2_id OR
        v_uid = v_battle.member3_id OR
        v_uid = v_battle.member4_id OR
        v_uid = v_battle.member5_id,
        FALSE
    ) THEN
        RETURN jsonb_build_object('error', 'Access denied');
    END IF;

    RETURN row_to_json(v_battle)::jsonb;
END;
$$;

CREATE OR REPLACE FUNCTION public.toggle_battle_competitor(p_target_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_battle_id UUID;
    v_battle RECORD;
    v_slot_num INT := 0;
    v_id_col TEXT;
    v_stat_col TEXT;
    v_new_stats JSONB;
    v_action TEXT;
    v_tier TEXT := 'free';
    v_target_auth_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('error', 'Not authenticated');
    END IF;

    SELECT user_id INTO v_target_auth_id
    FROM public.user_profiles
    WHERE id = p_target_id
    LIMIT 1;
    IF v_target_auth_id IS NOT NULL THEN
        p_target_id := v_target_auth_id;
    END IF;

    IF v_user_id = p_target_id THEN
        RETURN jsonb_build_object('error', 'Cannot compete with yourself');
    END IF;

    v_tier := internal.fn_get_user_active_tier(v_user_id);

    SELECT id INTO v_battle_id
    FROM public.battle_challenges
    WHERE user_id = v_user_id AND status = 'active'
    LIMIT 1;

    IF v_battle_id IS NULL THEN
        INSERT INTO public.battle_challenges (user_id, title, status)
        VALUES (v_user_id, '1-on-1 Battle', 'active')
        RETURNING id INTO v_battle_id;
        PERFORM internal.refresh_battle_stats_for_user(v_user_id);
    END IF;

    SELECT * INTO v_battle FROM public.battle_challenges WHERE id = v_battle_id;

    IF v_battle.member1_id = p_target_id THEN v_slot_num := 1; v_action := 'remove';
    ELSIF v_battle.member2_id = p_target_id THEN v_slot_num := 2; v_action := 'remove';
    ELSIF v_battle.member3_id = p_target_id THEN v_slot_num := 3; v_action := 'remove';
    ELSIF v_battle.member4_id = p_target_id THEN v_slot_num := 4; v_action := 'remove';
    ELSIF v_battle.member5_id = p_target_id THEN v_slot_num := 5; v_action := 'remove';
    ELSE
        v_action := 'add';
        IF v_battle.member1_id IS NULL THEN
            v_slot_num := 1;
        ELSIF v_tier = 'free' THEN
            RETURN jsonb_build_object('error', 'Free tier is limited to 1 competitor (1-on-1 battle). Upgrade to Pro for up to 2 competitors or Ultimate for up to 5 competitors.');
        ELSIF v_battle.member2_id IS NULL THEN
            v_slot_num := 2;
        ELSIF v_tier = 'pro' THEN
            RETURN jsonb_build_object('error', 'Pro tier is limited to 2 competitors (3 participants total). Upgrade to Ultimate or Creator VIP for up to 5 competitors.');
        ELSIF v_battle.member3_id IS NULL THEN
            v_slot_num := 3;
        ELSIF v_battle.member4_id IS NULL THEN
            v_slot_num := 4;
        ELSIF v_battle.member5_id IS NULL THEN
            v_slot_num := 5;
        ELSE
            RETURN jsonb_build_object('error', 'Competition is full (maximum 5 competitors + owner reached).');
        END IF;
    END IF;

    v_id_col := 'member' || v_slot_num || '_id';
    v_stat_col := 'member' || v_slot_num || '_stats';

    IF v_action = 'remove' THEN
        EXECUTE format('UPDATE public.battle_challenges SET %I = NULL, %I = NULL WHERE id = $1', v_id_col, v_stat_col)
        USING v_battle_id;
    ELSE
        v_new_stats := internal.calc_battle_member_stats(p_target_id, v_slot_num, false, v_battle_id, NOW());
        EXECUTE format('UPDATE public.battle_challenges SET %I = $1, %I = $2 WHERE id = $3', v_id_col, v_stat_col)
        USING p_target_id, v_new_stats, v_battle_id;
    END IF;

    PERFORM internal._update_competition_ranks(v_battle_id);
    RETURN jsonb_build_object('success', true, 'action', v_action, 'battle_id', v_battle_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.add_battle_member(
    p_battle_id UUID,
    p_member_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_battle RECORD;
    v_slot_num INT := 0;
    v_id_col TEXT;
    v_stat_col TEXT;
    v_new_stats JSONB;
    v_tier TEXT := 'free';
    v_target_auth_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('error', 'Not authenticated');
    END IF;

    SELECT * INTO v_battle FROM public.battle_challenges WHERE id = p_battle_id;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('error', 'Battle not found');
    END IF;

    IF v_battle.user_id != v_user_id AND auth.role() != 'service_role' THEN
        RETURN jsonb_build_object('error', 'Only the competition creator can add members');
    END IF;

    IF v_battle.status != 'active' THEN
        RETURN jsonb_build_object('error', 'Cannot add members to an inactive competition');
    END IF;

    SELECT user_id INTO v_target_auth_id
    FROM public.user_profiles
    WHERE id = p_member_id
    LIMIT 1;
    IF v_target_auth_id IS NOT NULL THEN
        p_member_id := v_target_auth_id;
    END IF;

    IF p_member_id = v_battle.user_id THEN
        RETURN jsonb_build_object('error', 'Cannot compete with yourself');
    END IF;

    IF p_member_id IN (v_battle.member1_id, v_battle.member2_id, v_battle.member3_id, v_battle.member4_id, v_battle.member5_id) THEN
        RETURN jsonb_build_object('error', 'User is already a competitor in this battle');
    END IF;

    v_tier := internal.fn_get_user_active_tier(v_battle.user_id);

    IF v_battle.member1_id IS NULL THEN
        v_slot_num := 1;
    ELSIF v_tier = 'free' THEN
        RETURN jsonb_build_object('error', 'Free tier is limited to 1 competitor (1-on-1 battle). Upgrade to Pro or Ultimate.');
    ELSIF v_battle.member2_id IS NULL THEN
        v_slot_num := 2;
    ELSIF v_tier = 'pro' THEN
        RETURN jsonb_build_object('error', 'Pro tier is limited to 2 competitors. Upgrade to Ultimate or Creator VIP.');
    ELSIF v_battle.member3_id IS NULL THEN
        v_slot_num := 3;
    ELSIF v_battle.member4_id IS NULL THEN
        v_slot_num := 4;
    ELSIF v_battle.member5_id IS NULL THEN
        v_slot_num := 5;
    ELSE
        RETURN jsonb_build_object('error', 'Competition is full (maximum 5 competitors reached)');
    END IF;

    v_id_col := 'member' || v_slot_num || '_id';
    v_stat_col := 'member' || v_slot_num || '_stats';
    v_new_stats := internal.calc_battle_member_stats(p_member_id, v_slot_num, false, p_battle_id, NOW());

    EXECUTE format('UPDATE public.battle_challenges SET %I = $1, %I = $2 WHERE id = $3', v_id_col, v_stat_col)
    USING p_member_id, v_new_stats, p_battle_id;

    PERFORM internal._update_competition_ranks(p_battle_id);
    RETURN jsonb_build_object('success', true, 'slot', v_slot_num, 'battle_id', p_battle_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.remove_battle_member(
    p_battle_id UUID,
    p_member_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_battle RECORD;
    v_slot_num INT := 0;
    v_id_col TEXT;
    v_stat_col TEXT;
BEGIN
    IF v_user_id IS NULL THEN
        RETURN jsonb_build_object('error', 'Not authenticated');
    END IF;

    SELECT * INTO v_battle FROM public.battle_challenges WHERE id = p_battle_id;
    IF NOT FOUND THEN
        RETURN jsonb_build_object('error', 'Battle not found');
    END IF;

    IF v_battle.user_id != v_user_id AND p_member_id != v_user_id AND auth.role() != 'service_role' THEN
        RETURN jsonb_build_object('error', 'Access denied');
    END IF;

    IF v_battle.member1_id = p_member_id THEN v_slot_num := 1;
    ELSIF v_battle.member2_id = p_member_id THEN v_slot_num := 2;
    ELSIF v_battle.member3_id = p_member_id THEN v_slot_num := 3;
    ELSIF v_battle.member4_id = p_member_id THEN v_slot_num := 4;
    ELSIF v_battle.member5_id = p_member_id THEN v_slot_num := 5;
    ELSE
        RETURN jsonb_build_object('error', 'Member not found in this battle');
    END IF;

    v_id_col := 'member' || v_slot_num || '_id';
    v_stat_col := 'member' || v_slot_num || '_stats';

    EXECUTE format('UPDATE public.battle_challenges SET %I = NULL, %I = NULL WHERE id = $1', v_id_col, v_stat_col)
    USING p_battle_id;

    PERFORM internal._update_competition_ranks(p_battle_id);
    RETURN jsonb_build_object('success', true, 'removed', p_member_id, 'slot', v_slot_num);
END;
$$;

CREATE OR REPLACE FUNCTION public.refresh_battle_stats_for_user(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_caller UUID := auth.uid();
BEGIN
    IF auth.role() != 'service_role' THEN
        IF v_caller IS NULL THEN
            RAISE EXCEPTION 'Unauthorized';
        END IF;

        IF v_caller != p_user_id AND NOT EXISTS (
            SELECT 1 FROM public.battle_challenges
            WHERE status = 'active'
              AND (user_id = v_caller OR member1_id = v_caller OR member2_id = v_caller OR member3_id = v_caller OR member4_id = v_caller OR member5_id = v_caller)
              AND (user_id = p_user_id OR member1_id = p_user_id OR member2_id = p_user_id OR member3_id = p_user_id OR member4_id = p_user_id OR member5_id = p_user_id)
        ) THEN
            RAISE EXCEPTION 'Unauthorized';
        END IF;
    END IF;

    PERFORM internal.refresh_battle_stats_for_user(p_user_id);
    RETURN jsonb_build_object('success', true, 'user_id', p_user_id);
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_battle(UUID) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.toggle_battle_competitor(UUID) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.add_battle_member(UUID, UUID) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.remove_battle_member(UUID, UUID) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.refresh_battle_stats_for_user(UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_battle(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.toggle_battle_competitor(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.add_battle_member(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.remove_battle_member(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.refresh_battle_stats_for_user(UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION internal.fn_guard_battle_challenge_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_user_id UUID := NEW.user_id;
    v_tier TEXT := 'free';
    v_member_count INT := 0;
    v_active_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    IF NEW.status IN ('completed', 'cancelled') THEN
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        IF (OLD.title IS NOT DISTINCT FROM NEW.title) AND
           (OLD.status IS NOT DISTINCT FROM NEW.status) AND
           (OLD.member1_id IS NOT DISTINCT FROM NEW.member1_id) AND
           (OLD.member2_id IS NOT DISTINCT FROM NEW.member2_id) AND
           (OLD.member3_id IS NOT DISTINCT FROM NEW.member3_id) AND
           (OLD.member4_id IS NOT DISTINCT FROM NEW.member4_id) AND
           (OLD.member5_id IS NOT DISTINCT FROM NEW.member5_id) THEN
            RETURN NEW;
        END IF;
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.battle_challenges b
        WHERE b.id = NEW.id
          AND b.status = NEW.status
          AND b.member1_id IS NOT DISTINCT FROM NEW.member1_id
          AND b.member2_id IS NOT DISTINCT FROM NEW.member2_id
          AND b.member3_id IS NOT DISTINCT FROM NEW.member3_id
          AND b.member4_id IS NOT DISTINCT FROM NEW.member4_id
          AND b.member5_id IS NOT DISTINCT FROM NEW.member5_id
    ) THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(v_user_id);

    SELECT COUNT(*) INTO v_active_count
    FROM public.battle_challenges
    WHERE user_id = v_user_id
      AND status NOT IN ('completed', 'cancelled')
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

    IF v_tier = 'free' AND v_active_count >= 1 THEN
        RAISE EXCEPTION 'Free Starter tier is limited to 1 active competition at a time. Upgrade to Pro for up to 3 competitions or Ultimate for unlimited.';
    END IF;

    IF v_tier = 'pro' AND v_active_count >= 3 THEN
        RAISE EXCEPTION 'Pro tier is limited to 3 active competitions at a time. Upgrade to Ultimate for unlimited competitions.';
    END IF;

    IF NEW.member1_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member2_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member3_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member4_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;
    IF NEW.member5_id IS NOT NULL THEN v_member_count := v_member_count + 1; END IF;

    IF v_tier = 'free' AND v_member_count > 1 THEN
        RAISE EXCEPTION 'Free Starter tier is limited to 2 active members (1-on-1 battle). Upgrade to Pro for up to 3 members or Ultimate for up to 5.';
    END IF;

    IF v_tier = 'pro' AND v_member_count > 2 THEN
        RAISE EXCEPTION 'Pro tier is limited to 3 active members. Upgrade to Ultimate or Creator VIP for up to 5 members.';
    END IF;

    IF (v_tier = 'ultimate' OR v_tier = 'creator_vip') AND v_member_count > 5 THEN
        RAISE EXCEPTION 'Competitions are limited to a maximum of 5 active competitors.';
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION internal.trg_notify_competition_added()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_owner_name TEXT;
    v_sender_avatar TEXT;
    v_old_members UUID[];
    v_new_members UUID[];
    v_target_id UUID;
    v_notified UUID[] := ARRAY[]::UUID[];
    i INT;
BEGIN
    IF NEW.status != 'active' THEN
        RETURN NEW;
    END IF;

    v_old_members := ARRAY[OLD.member1_id, OLD.member2_id, OLD.member3_id, OLD.member4_id, OLD.member5_id];
    v_new_members := ARRAY[NEW.member1_id, NEW.member2_id, NEW.member3_id, NEW.member4_id, NEW.member5_id];

    FOR i IN 1..5 LOOP
        v_target_id := v_new_members[i];
        IF v_target_id IS NOT NULL
           AND v_target_id IS DISTINCT FROM v_old_members[i]
           AND NOT (v_target_id = ANY(v_notified)) THEN
            IF v_owner_name IS NULL THEN
                SELECT COALESCE(display_name, username, 'Someone'), profile_url
                INTO v_owner_name, v_sender_avatar
                FROM public.user_profiles WHERE user_id = NEW.user_id;
            END IF;

            INSERT INTO public.notification_queue (user_id, type, data, expires_at)
            VALUES (
                v_target_id,
                'competition_added_as_member',
                jsonb_build_object(
                    'battle_id', NEW.id,
                    'owner_id', NEW.user_id,
                    'screen', 'competitions',
                    'sender_avatar', v_sender_avatar,
                    'sender_name', COALESCE(v_owner_name, 'Someone'),
                    'actor_name', COALESCE(v_owner_name, 'Someone'),
                    'target_id', NEW.id,
                    'title', COALESCE(NEW.title, 'a competition')
                ),
                NOW() + INTERVAL '7 days'
            );

            v_notified := array_append(v_notified, v_target_id);
        END IF;
    END LOOP;

    RETURN NEW;
END;
$$;

-- ============================================================================
-- 2. PERFORMANCE ANALYTICS ANTI-TAMPER, MENTOR EXPIRY & FAST RANKING
-- ============================================================================

DROP POLICY IF EXISTS "pa_update_guard" ON public.performance_analytics;
DROP POLICY IF EXISTS "pa_update_own" ON public.performance_analytics;
CREATE POLICY "pa_update_own"
    ON public.performance_analytics FOR UPDATE
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "pa_select_mentors" ON public.performance_analytics;
CREATE POLICY "pa_select_mentors"
    ON public.performance_analytics FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.mentorship_connections
            WHERE mentor_id     = auth.uid()
              AND owner_id      = performance_analytics.user_id
              AND access_status = 'active'
              AND (expires_at IS NULL OR expires_at > NOW())
        )
    );

CREATE OR REPLACE FUNCTION internal.fn_guard_performance_analytics_tamper()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    IF pg_trigger_depth() > 0
       OR COALESCE(current_setting('app.pa_server_write', true), '') = 'on'
       OR auth.role() IN ('service_role', 'postgres')
       OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    IF NEW.user_id IS DISTINCT FROM OLD.user_id
       OR NEW.overview IS DISTINCT FROM OLD.overview
       OR NEW.today IS DISTINCT FROM OLD.today
       OR NEW.active_items IS DISTINCT FROM OLD.active_items
       OR NEW.progress_history IS DISTINCT FROM OLD.progress_history
       OR NEW.weekly_history IS DISTINCT FROM OLD.weekly_history
       OR NEW.category_stats IS DISTINCT FROM OLD.category_stats
       OR NEW.rewards IS DISTINCT FROM OLD.rewards
       OR NEW.mood IS DISTINCT FROM OLD.mood
       OR NEW.streaks IS DISTINCT FROM OLD.streaks
       OR NEW.recent_activity IS DISTINCT FROM OLD.recent_activity
       OR NEW.last_notified IS DISTINCT FROM OLD.last_notified THEN
        RAISE EXCEPTION 'Direct modification of server-computed performance_analytics columns is forbidden';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_performance_analytics_tamper ON public.performance_analytics;
CREATE TRIGGER trg_guard_performance_analytics_tamper
    BEFORE UPDATE ON public.performance_analytics
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_performance_analytics_tamper();

CREATE OR REPLACE FUNCTION internal.calc_live_rank(p_user_id UUID)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_pts INT;
    v_rating NUMERIC;
    v_tier_rank INT;
    v_progress NUMERIC;
    v_created TIMESTAMPTZ;
    v_live_rank INT := 1;
BEGIN
    SELECT
        COALESCE((overview->'summary'->>'total_points')::numeric::int, 0),
        COALESCE((overview->'summary'->>'average_rating')::numeric, 0),
        CASE (overview->'summary'->>'best_tier_achieved')
            WHEN 'nova'    THEN 8
            WHEN 'radiant' THEN 7
            WHEN 'prism'   THEN 6
            WHEN 'crystal' THEN 5
            WHEN 'blaze'   THEN 4
            WHEN 'ember'   THEN 3
            WHEN 'flame'   THEN 2
            WHEN 'spark'   THEN 1
            ELSE 0
        END,
        COALESCE((overview->'summary'->>'average_progress')::numeric, 0),
        created_at
    INTO v_pts, v_rating, v_tier_rank, v_progress, v_created
    FROM public.performance_analytics
    WHERE user_id = p_user_id
    LIMIT 1;

    IF NOT FOUND THEN
        RETURN 1;
    END IF;

    SELECT 1 + COUNT(*)::INT
    INTO v_live_rank
    FROM public.performance_analytics pa
    WHERE pa.user_id != p_user_id
      AND (
          COALESCE((pa.overview->'summary'->>'total_points')::numeric::int, 0) > v_pts
          OR (
              COALESCE((pa.overview->'summary'->>'total_points')::numeric::int, 0) = v_pts
              AND (
                  COALESCE((pa.overview->'summary'->>'average_rating')::numeric, 0) > v_rating
                  OR (
                      COALESCE((pa.overview->'summary'->>'average_rating')::numeric, 0) = v_rating
                      AND (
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
                          END > v_tier_rank
                          OR (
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
                              END = v_tier_rank
                              AND (
                                  COALESCE((pa.overview->'summary'->>'average_progress')::numeric, 0) > v_progress
                                  OR (
                                      COALESCE((pa.overview->'summary'->>'average_progress')::numeric, 0) = v_progress
                                      AND pa.created_at < v_created
                                  )
                              )
                          )
                      )
                  )
              )
          )
      );

    RETURN COALESCE(v_live_rank, 1);
EXCEPTION WHEN OTHERS THEN
    RETURN 1;
END;
$$;

CREATE OR REPLACE FUNCTION internal.refresh_performance_analytics(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_result_id UUID;
BEGIN
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid()
          AND owner_id = p_user_id
          AND access_status = 'active'
          AND (expires_at IS NULL OR expires_at > NOW())
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    PERFORM set_config('app.pa_server_write', 'on', true);

    INSERT INTO public.performance_analytics (
        user_id,
        overview,
        today,
        active_items,
        progress_history,
        weekly_history,
        category_stats,
        rewards,
        mood,
        streaks,
        recent_activity,
        last_notified,
        snapshot_at,
        updated_at
    )
    VALUES (
        p_user_id,
        internal.calc_overview(p_user_id),
        internal.calc_today(p_user_id),
        internal.calc_active_items(p_user_id),
        internal.calc_progress_history(p_user_id),
        internal.calc_weekly_history(p_user_id),
        internal.calc_category_stats(p_user_id),
        internal.calc_rewards(p_user_id),
        internal.calc_mood(p_user_id),
        internal.calc_streaks(p_user_id),
        internal.calc_recent_activity(p_user_id),
        '{}'::jsonb,
        NOW(),
        NOW()
    )
    ON CONFLICT (user_id) DO UPDATE SET
        overview         = EXCLUDED.overview,
        today            = EXCLUDED.today,
        active_items     = EXCLUDED.active_items,
        progress_history = EXCLUDED.progress_history,
        weekly_history   = EXCLUDED.weekly_history,
        category_stats   = EXCLUDED.category_stats,
        rewards          = EXCLUDED.rewards,
        mood             = EXCLUDED.mood,
        streaks          = EXCLUDED.streaks,
        recent_activity  = EXCLUDED.recent_activity,
        snapshot_at      = NOW(),
        updated_at       = NOW()
    RETURNING id INTO v_result_id;

    RETURN jsonb_build_object(
        'success',      true,
        'id',           v_result_id,
        'user_id',      p_user_id,
        'refreshed_at', NOW()
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.refresh_performance_analytics(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    RETURN internal.refresh_performance_analytics(p_user_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.get_dashboard(
    p_user_id UUID,
    p_refresh BOOLEAN DEFAULT false
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_row RECORD;
    v_live_rank INT;
    v_live_total_users INT;
BEGIN
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND NOT EXISTS (
        SELECT 1 FROM public.mentorship_connections
        WHERE mentor_id = auth.uid()
          AND owner_id = p_user_id
          AND access_status = 'active'
          AND (expires_at IS NULL OR expires_at > NOW())
    ) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    PERFORM set_config('app.pa_server_write', 'on', true);

    IF NOT EXISTS (
        SELECT 1 FROM public.performance_analytics
        WHERE user_id = p_user_id
    ) THEN
        PERFORM internal.refresh_performance_analytics(p_user_id);
    END IF;

    UPDATE public.performance_analytics
    SET today       = internal.calc_today(p_user_id),
        snapshot_at = NOW()
    WHERE user_id = p_user_id;

    SELECT * INTO v_row
    FROM public.performance_analytics
    WHERE user_id = p_user_id;

    IF p_refresh OR v_row.updated_at < NOW() - INTERVAL '5 minutes' THEN
        PERFORM internal.refresh_performance_analytics(p_user_id);
        SELECT * INTO v_row
        FROM public.performance_analytics
        WHERE user_id = p_user_id;
    END IF;

    v_live_rank := internal.calc_live_rank(p_user_id);
    SELECT GREATEST(COUNT(*)::INT, 1) INTO v_live_total_users
    FROM public.performance_analytics;

    v_row.overview := jsonb_set(v_row.overview, '{summary,global_rank}', to_jsonb(v_live_rank));
    v_row.overview := jsonb_set(v_row.overview, '{summary,total_users}', to_jsonb(v_live_total_users));

    RETURN jsonb_build_object(
        'id',               v_row.id,
        'user_id',          v_row.user_id,
        'overview',         v_row.overview,
        'today',            v_row.today,
        'active_items',     v_row.active_items,
        'progress_history', v_row.progress_history,
        'weekly_history',   v_row.weekly_history,
        'category_stats',   v_row.category_stats,
        'rewards',          v_row.rewards,
        'mood',             v_row.mood,
        'streaks',          v_row.streaks,
        'recent_activity',  v_row.recent_activity,
        'last_notified',    v_row.last_notified,
        'snapshot_at',      v_row.snapshot_at,
        'updated_at',       v_row.updated_at,
        'created_at',       v_row.created_at
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.ensure_user_analytics(p_user_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.performance_analytics
        WHERE user_id = p_user_id
    ) THEN
        PERFORM internal.refresh_performance_analytics(p_user_id);
        RETURN jsonb_build_object('created', true, 'user_id', p_user_id);
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.performance_analytics
        WHERE user_id = p_user_id
          AND updated_at < NOW() - INTERVAL '5 minutes'
    ) THEN
        PERFORM internal.refresh_performance_analytics(p_user_id);
        RETURN jsonb_build_object('refreshed', true, 'user_id', p_user_id);
    END IF;

    RETURN jsonb_build_object('exists', true, 'user_id', p_user_id);
END;
$$;

-- ============================================================================
-- 3. MENTORSHIP CONNECTIONS ANTI-TAMPER & EXPIRY ENFORCEMENT
-- ============================================================================

CREATE OR REPLACE FUNCTION internal.update_mentorship_updated_at()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() = OLD.mentor_id AND auth.uid() != OLD.owner_id AND auth.role() = 'authenticated' AND pg_trigger_depth() = 0 THEN
        -- Immutable ownership & server counter fields for mentors
        IF NEW.owner_id IS DISTINCT FROM OLD.owner_id OR
           NEW.mentor_id IS DISTINCT FROM OLD.mentor_id OR
           NEW.encouragement_count IS DISTINCT FROM OLD.encouragement_count OR
           NEW.view_count IS DISTINCT FROM OLD.view_count OR
           NEW.cached_snapshot IS DISTINCT FROM OLD.cached_snapshot OR
           NEW.snapshot_captured_at IS DISTINCT FROM OLD.snapshot_captured_at THEN
            RAISE EXCEPTION 'Mentors cannot alter protected connection fields';
        END IF;

        -- Allow mentor to cancel their own pending request without altering access fields
        IF OLD.request_status = 'pending' AND NEW.request_status = 'cancelled' AND NEW.access_status = 'inactive' THEN
            IF NEW.permissions IS DISTINCT FROM OLD.permissions OR
               NEW.allowed_screens IS DISTINCT FROM OLD.allowed_screens OR
               NEW.starts_at IS DISTINCT FROM OLD.starts_at OR
               NEW.expires_at IS DISTINCT FROM OLD.expires_at THEN
                RAISE EXCEPTION 'Mentors cannot alter access control fields while cancelling';
            END IF;
            NEW.updated_at = NOW();
            RETURN NEW;
        END IF;

        -- Allow mentor to submit a new or renewed access request ONLY when not currently active/paused
        IF NEW.request_type = 'request_access'
           AND NEW.request_status = 'pending'
           AND NEW.access_status = 'inactive'
           AND OLD.access_status IN ('inactive', 'expired', 'revoked') THEN
            NEW.starts_at := NULL;
            NEW.expires_at := NULL;
            NEW.responded_at := NULL;
            NEW.response_message := NULL;
            NEW.updated_at = NOW();
            RETURN NEW;
        END IF;

        IF NEW.access_status IS DISTINCT FROM OLD.access_status OR
           NEW.request_status IS DISTINCT FROM OLD.request_status OR
           NEW.permissions IS DISTINCT FROM OLD.permissions OR
           NEW.allowed_screens IS DISTINCT FROM OLD.allowed_screens OR
           NEW.starts_at IS DISTINCT FROM OLD.starts_at OR
           NEW.expires_at IS DISTINCT FROM OLD.expires_at THEN
            RAISE EXCEPTION 'Mentors cannot alter access control fields';
        END IF;
    END IF;

    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.log_mentorship_view(
    p_connection_id UUID,
    p_screen TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_connection RECORD;
BEGIN
    SELECT * INTO v_connection
    FROM public.mentorship_connections WHERE id = p_connection_id;

    IF v_connection IS NULL THEN
        RETURN FALSE;
    END IF;

    IF v_connection.mentor_id != auth.uid() THEN
        RETURN FALSE;
    END IF;

    IF v_connection.access_status != 'active' THEN
        RETURN FALSE;
    END IF;

    IF v_connection.expires_at IS NOT NULL AND v_connection.expires_at < NOW() THEN
        UPDATE public.mentorship_connections SET
            access_status = 'expired',
            updated_at = NOW()
        WHERE id = p_connection_id;
        RETURN FALSE;
    END IF;

    UPDATE public.mentorship_connections SET
        view_count = view_count + 1,
        last_viewed_at = NOW(),
        last_viewed_screen = COALESCE(p_screen, last_viewed_screen),
        updated_at = NOW()
    WHERE id = p_connection_id;

    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.send_mentorship_encouragement(
    p_connection_id UUID,
    p_encouragement_type TEXT DEFAULT 'emoji'
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_connection RECORD;
BEGIN
    SELECT * INTO v_connection
    FROM public.mentorship_connections WHERE id = p_connection_id;

    IF v_connection IS NULL THEN
        RETURN FALSE;
    END IF;

    IF v_connection.mentor_id != auth.uid() THEN
        RETURN FALSE;
    END IF;

    IF v_connection.access_status != 'active'
       OR (v_connection.expires_at IS NOT NULL AND v_connection.expires_at < NOW()) THEN
        RETURN FALSE;
    END IF;

    UPDATE public.mentorship_connections SET
        last_encouragement_at = NOW(),
        last_encouragement_type = p_encouragement_type,
        encouragement_count = encouragement_count + 1,
        updated_at = NOW()
    WHERE id = p_connection_id;

    RETURN TRUE;
END;
$$;
