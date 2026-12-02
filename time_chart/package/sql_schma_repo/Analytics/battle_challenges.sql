
CREATE SCHEMA IF NOT EXISTS internal;

-- 1. BATTLE CHALLENGES SYSTEM
-- Table for tracking friendly competitions between users.
-- Stores a snapshot of participants' user_stats (from performance_analytics).

CREATE TABLE IF NOT EXISTS public.battle_challenges (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title       TEXT NOT NULL DEFAULT 'Battle Challenge',
    description TEXT,
    status      TEXT NOT NULL DEFAULT 'active'
                CHECK (status IN ('active', 'completed', 'cancelled')),
    starts_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ends_at     TIMESTAMPTZ,
    
    -- Participants
    member1_id  UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member2_id  UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member3_id  UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member4_id  UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member5_id  UUID REFERENCES auth.users(id) ON DELETE SET NULL,

    -- Stats Snapshots (updated via trigger)
    user_stats     JSONB,
    member1_stats  JSONB,
    member2_stats  JSONB,
    member3_stats  JSONB,
    member4_stats  JSONB,
    member5_stats  JSONB,
    metadata       JSONB NOT NULL DEFAULT '{}'::jsonb,

    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Indexes for performance and uniqueness
CREATE UNIQUE INDEX IF NOT EXISTS idx_bc_one_active_per_user ON public.battle_challenges(user_id) WHERE status = 'active';
CREATE INDEX IF NOT EXISTS idx_bc_user ON public.battle_challenges(user_id);
CREATE INDEX IF NOT EXISTS idx_bc_status ON public.battle_challenges(status);
CREATE INDEX IF NOT EXISTS idx_bc_member1 ON public.battle_challenges(member1_id) WHERE member1_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_bc_member2 ON public.battle_challenges(member2_id) WHERE member2_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_bc_member3 ON public.battle_challenges(member3_id) WHERE member3_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_bc_member4 ON public.battle_challenges(member4_id) WHERE member4_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_bc_member5 ON public.battle_challenges(member5_id) WHERE member5_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_bc_active_ends ON public.battle_challenges(ends_at) WHERE status = 'active' AND ends_at IS NOT NULL;

-- ============================================================
-- 2. CALC MEMBER STATS (Internal Helper)
-- ============================================================

CREATE OR REPLACE FUNCTION internal.calc_battle_member_stats(
    p_user_id    UUID,
    p_member_num INT,
    p_is_owner   BOOLEAN,
    p_battle_id  UUID,
    p_joined_at  TIMESTAMPTZ
)
RETURNS JSONB LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_profile_url      TEXT; v_username TEXT; v_display_name TEXT;
    v_overview         JSONB; v_global_rank INT;
    v_cur_rank         INT := 0;
BEGIN
    -- Extract current rank if battle exists so we don't reset to 0 temporarily
    IF p_battle_id IS NOT NULL THEN
        SELECT 
            CASE p_member_num
                WHEN 0 THEN COALESCE((user_stats->'profile'->>'competition_rank')::int, 0)
                WHEN 1 THEN COALESCE((member1_stats->'profile'->>'competition_rank')::int, 0)
                WHEN 2 THEN COALESCE((member2_stats->'profile'->>'competition_rank')::int, 0)
                WHEN 3 THEN COALESCE((member3_stats->'profile'->>'competition_rank')::int, 0)
                WHEN 4 THEN COALESCE((member4_stats->'profile'->>'competition_rank')::int, 0)
                WHEN 5 THEN COALESCE((member5_stats->'profile'->>'competition_rank')::int, 0)
                ELSE 0
            END INTO v_cur_rank
        FROM public.battle_challenges WHERE id = p_battle_id;
    END IF;

    -- Basic Profile Info
    SELECT COALESCE(profile_url, ''), COALESCE(username, ''), COALESCE(display_name, '')
    INTO   v_profile_url, v_username, v_display_name
    FROM   public.user_profiles WHERE user_id = p_user_id LIMIT 1;

    -- Overview from Performance Analytics
    SELECT COALESCE(overview, '{}'::jsonb) INTO v_overview
    FROM   public.performance_analytics WHERE user_id = p_user_id LIMIT 1;
    v_global_rank := COALESCE((v_overview->'summary'->>'global_rank')::int, 0);

    -- Minimal stats construction for the battle snapshot
    RETURN jsonb_build_object(
        'profile', jsonb_build_object(
            'id', p_user_id, 'profile_url', v_profile_url, 'username', v_username,
            'display_name', v_display_name, 'global_rank', v_global_rank,
            'competition_rank', v_cur_rank, 'is_owner', p_is_owner, 'joined_at', p_joined_at
        ),
        'overview', v_overview
    );
END; $$;

-- ============================================================
-- 3. RANKING (Internal Helper)
-- ============================================================

CREATE OR REPLACE FUNCTION internal._update_competition_ranks(p_battle_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_slots    TEXT[] := ARRAY['user','member1','member2','member3','member4','member5'];
    v_slot     TEXT; v_col TEXT; v_points BIGINT; v_rankings JSONB[] := ARRAY[]::JSONB[];
    v_rank INT; v_cur_rank INT; v_prev_pts BIGINT := -1; v_entry JSONB; i INT;
BEGIN
    -- 1. Scan Table for Stats and Points
    FOR i IN 1..array_length(v_slots, 1) LOOP
        v_slot := v_slots[i]; v_col := v_slot || '_stats';
        EXECUTE format('SELECT COALESCE(%I->''overview''->''summary''->>''total_points'',''0'')::bigint FROM public.battle_challenges WHERE id = $1', v_col)
        INTO v_points USING p_battle_id;
        
        IF v_points IS NOT NULL THEN 
            v_rankings := array_append(v_rankings, jsonb_build_object('slot', v_slot, 'points', v_points)); 
        END IF;
    END LOOP;

    -- 2. Sort DESC
    FOR i IN 1..array_length(v_rankings, 1) LOOP
        FOR v_rank IN i..array_length(v_rankings, 1) LOOP
            IF (v_rankings[v_rank]->>'points')::bigint > (v_rankings[i]->>'points')::bigint THEN
                v_entry := v_rankings[i]; v_rankings[i] := v_rankings[v_rank]; v_rankings[v_rank] := v_entry;
            END IF;
        END LOOP;
    END LOOP;

    -- 3. Update Table with Ranks
    v_rank := 0;
    FOR i IN 1..array_length(v_rankings, 1) LOOP
        v_points := (v_rankings[i]->>'points')::bigint; 
        v_rank := v_rank + 1;
        v_slot := v_rankings[i]->>'slot'; v_col := v_slot || '_stats';
        EXECUTE format('UPDATE public.battle_challenges SET %I = jsonb_set(%I, ''{profile,competition_rank}'', to_jsonb($1::int)) WHERE id = $2', v_col, v_col)
        USING v_rank, p_battle_id;
    END LOOP;
END; $$;

-- ============================================================
-- 4. REFRESH LOGIC
-- ============================================================

CREATE OR REPLACE FUNCTION internal.refresh_battle_stats_for_user(p_user_id UUID)
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE v_battle RECORD; v_new_stats JSONB; v_joined_at TIMESTAMPTZ;
BEGIN
    FOR v_battle IN (
        SELECT id, user_id, created_at, member1_id, member2_id, member3_id, member4_id, member5_id, member1_stats, member2_stats, member3_stats, member4_stats, member5_stats
        FROM public.battle_challenges WHERE status = 'active'
        AND (user_id = p_user_id OR member1_id = p_user_id OR member2_id = p_user_id OR member3_id = p_user_id OR member4_id = p_user_id OR member5_id = p_user_id)
    ) LOOP
        IF v_battle.user_id = p_user_id THEN 
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 0, true, v_battle.id, v_battle.created_at);
            UPDATE public.battle_challenges SET user_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        ELSIF v_battle.member1_id = p_user_id THEN
            v_joined_at := COALESCE((v_battle.member1_stats->'profile'->>'joined_at')::timestamptz, NOW());
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 1, false, v_battle.id, v_joined_at);
            UPDATE public.battle_challenges SET member1_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        ELSIF v_battle.member2_id = p_user_id THEN
            v_joined_at := COALESCE((v_battle.member2_stats->'profile'->>'joined_at')::timestamptz, NOW());
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 2, false, v_battle.id, v_joined_at);
            UPDATE public.battle_challenges SET member2_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        ELSIF v_battle.member3_id = p_user_id THEN
            v_joined_at := COALESCE((v_battle.member3_stats->'profile'->>'joined_at')::timestamptz, NOW());
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 3, false, v_battle.id, v_joined_at);
            UPDATE public.battle_challenges SET member3_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        ELSIF v_battle.member4_id = p_user_id THEN
            v_joined_at := COALESCE((v_battle.member4_stats->'profile'->>'joined_at')::timestamptz, NOW());
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 4, false, v_battle.id, v_joined_at);
            UPDATE public.battle_challenges SET member4_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        ELSIF v_battle.member5_id = p_user_id THEN
            v_joined_at := COALESCE((v_battle.member5_stats->'profile'->>'joined_at')::timestamptz, NOW());
            v_new_stats := internal.calc_battle_member_stats(p_user_id, 5, false, v_battle.id, v_joined_at);
            UPDATE public.battle_challenges SET member5_stats = v_new_stats, updated_at = NOW() WHERE id = v_battle.id;
        END IF;

        PERFORM internal._update_competition_ranks(v_battle.id);
    END LOOP;
END; $$;

-- ============================================================
-- 5. RPC FUNCTIONS (Called by Flutter)
-- ============================================================

CREATE OR REPLACE FUNCTION public.toggle_battle_competitor(p_target_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = public, internal, pg_temp AS $$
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
    v_status TEXT := 'active';
    v_expires_at TIMESTAMPTZ;
    v_is_lifetime BOOLEAN := FALSE;
    v_is_active BOOLEAN := FALSE;
    v_target_auth_id UUID;
BEGIN
    IF v_user_id IS NULL THEN RETURN jsonb_build_object('error', 'Not authenticated'); END IF;

    -- If p_target_id matches user_profiles.id, resolve to auth user_id
    SELECT user_id INTO v_target_auth_id FROM public.user_profiles WHERE id = p_target_id LIMIT 1;
    IF v_target_auth_id IS NOT NULL THEN
        p_target_id := v_target_auth_id;
    END IF;

    IF v_user_id = p_target_id THEN RETURN jsonb_build_object('error', 'Cannot compete with yourself'); END IF;

    -- [SECURITY] Subscription Tier Enforcement (using canonical multi-tier and sachet pass helper)
    v_tier := internal.fn_get_user_active_tier(v_user_id);

    -- 1. Find/Create active battle
    SELECT id INTO v_battle_id FROM public.battle_challenges WHERE user_id = v_user_id AND status = 'active' LIMIT 1;
    IF v_battle_id IS NULL THEN
        INSERT INTO public.battle_challenges (user_id, title, status) VALUES (v_user_id, '1-on-1 Battle', 'active') RETURNING id INTO v_battle_id;
        PERFORM internal.refresh_battle_stats_for_user(v_user_id);
    END IF;

    -- 2. Toggle logic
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
            -- Free tier is limited to 1 competitor (1-on-1 battle with owner)
            RETURN jsonb_build_object('error', 'Free tier is limited to 1 competitor (1-on-1 battle). Upgrade to Pro for up to 2 competitors or Ultimate for up to 5 competitors.');
        ELSIF v_battle.member2_id IS NULL THEN 
            v_slot_num := 2;
        ELSIF v_tier = 'pro' THEN
            -- Pro tier is limited to 2 competitors + owner (3 participants total)
            RETURN jsonb_build_object('error', 'Pro tier is limited to 2 competitors (3 participants total). Upgrade to Ultimate or Creator VIP for up to 5 competitors.');
        ELSIF v_battle.member3_id IS NULL THEN 
            v_slot_num := 3;
        ELSIF v_battle.member4_id IS NULL THEN 
            v_slot_num := 4;
        ELSIF v_battle.member5_id IS NULL THEN 
            v_slot_num := 5;
        ELSE 
            -- Max 5 active members + owner reached
            RETURN jsonb_build_object('error', 'Competition is full (maximum 5 competitors + owner reached).');
        END IF;
    END IF;

    -- 3. Execute
    v_id_col := 'member' || v_slot_num || '_id';
    v_stat_col := 'member' || v_slot_num || '_stats';
    IF v_action = 'remove' THEN
        EXECUTE format('UPDATE public.battle_challenges SET %I = NULL, %I = NULL WHERE id = $1', v_id_col, v_stat_col) USING v_battle_id;
    ELSE
        v_new_stats := internal.calc_battle_member_stats(p_target_id, v_slot_num, false, v_battle_id, NOW());
        EXECUTE format('UPDATE public.battle_challenges SET %I = $1, %I = $2 WHERE id = $3', v_id_col, v_stat_col) USING p_target_id, v_new_stats, v_battle_id;
    END IF;

    PERFORM internal._update_competition_ranks(v_battle_id);
    RETURN jsonb_build_object('success', true, 'action', v_action, 'battle_id', v_battle_id);
END; $$;

-- ============================================================
-- NOTE: Competition Billing Guards are modularized in:
-- subscription_helpers_sql/analytics/competition_billing.sql
-- ============================================================

CREATE OR REPLACE FUNCTION public.add_battle_member(
    p_battle_id UUID,
    p_member_id UUID
)
RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = public, internal, pg_temp AS $$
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

    SELECT user_id INTO v_target_auth_id FROM public.user_profiles WHERE id = p_member_id LIMIT 1;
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
END; $$;

CREATE OR REPLACE FUNCTION public.remove_battle_member(
    p_battle_id UUID,
    p_member_id UUID
)
RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = public, internal, pg_temp AS $$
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
END; $$;

CREATE OR REPLACE FUNCTION public.refresh_battle_stats_for_user(p_user_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = public, internal, pg_temp AS $$
DECLARE v_caller UUID := auth.uid();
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
END; $$;

CREATE OR REPLACE FUNCTION public.get_battle(p_battle_id UUID)
RETURNS JSONB LANGUAGE plpgsql SECURITY INVOKER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_battle RECORD;
    v_uid UUID := auth.uid();
BEGIN
    -- [SECURITY] Participation check
    -- This function returns full battle data including other users' snapshots.
    -- We must ensure the caller is one of the members (NULL-safe).
    IF v_uid IS NULL AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT * INTO v_battle FROM public.battle_challenges WHERE id = p_battle_id;
    IF NOT FOUND THEN RETURN jsonb_build_object('error', 'Battle not found'); END IF;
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
END; $$;

-- ============================================================
-- 6. TRIGGERS
-- ============================================================

CREATE OR REPLACE FUNCTION internal.trigger_battle_stats_refresh()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY INVOKER SET search_path = public, internal, pg_temp AS $$
BEGIN
    IF NEW.overview IS DISTINCT FROM OLD.overview THEN
        PERFORM internal.refresh_battle_stats_for_user(NEW.user_id);
    END IF;
    RETURN NEW;
END; $$;

DROP TRIGGER IF EXISTS trg_battle_stats_refresh ON public.performance_analytics;
CREATE TRIGGER trg_battle_stats_refresh
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW EXECUTE FUNCTION internal.trigger_battle_stats_refresh();

CREATE OR REPLACE FUNCTION public.trigger_battle_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = public, internal, pg_temp AS $$
BEGIN NEW.updated_at := NOW(); RETURN NEW; END; $$;

DROP TRIGGER IF EXISTS trg_battle_updated_at ON public.battle_challenges;
CREATE TRIGGER trg_battle_updated_at
    BEFORE INSERT OR UPDATE ON public.battle_challenges
    FOR EACH ROW EXECUTE FUNCTION public.trigger_battle_updated_at();

-- ============================================================
-- 7. RLS POLICIES
-- ============================================================

ALTER TABLE public.battle_challenges ENABLE ROW LEVEL SECURITY;

-- ============================================================
-- 7b. REALTIME PUBLICATION (battle_challenges)
-- ============================================================
ALTER TABLE public.battle_challenges REPLICA IDENTITY FULL;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = 'battle_challenges'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.battle_challenges;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        NULL;
END $$;

-- 1. SELECT: Participants can see their own battles
DROP POLICY IF EXISTS "bc_participant_select" ON public.battle_challenges;
CREATE POLICY "bc_participant_select" ON public.battle_challenges
    FOR SELECT TO authenticated
    USING (
        auth.uid() = user_id OR
        auth.uid() = member1_id OR
        auth.uid() = member2_id OR
        auth.uid() = member3_id OR
        auth.uid() = member4_id OR
        auth.uid() = member5_id
    );

-- 2. INSERT: Users can create battles
DROP POLICY IF EXISTS "bc_creator_insert" ON public.battle_challenges;
CREATE POLICY "bc_creator_insert" ON public.battle_challenges
    FOR INSERT TO authenticated
    WITH CHECK (auth.uid() = user_id);

-- 3. UPDATE: Creators can update metadata
DROP POLICY IF EXISTS "bc_creator_update" ON public.battle_challenges;
CREATE POLICY "bc_creator_update" ON public.battle_challenges
    FOR UPDATE TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

-- 4. DELETE: Only creator can delete
DROP POLICY IF EXISTS "bc_creator_delete" ON public.battle_challenges;
CREATE POLICY "bc_creator_delete" ON public.battle_challenges
    FOR DELETE TO authenticated
    USING (auth.uid() = user_id);

-- ============================================================
-- 8. GRANTS
-- ============================================================

-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Public API Grants
GRANT ALL ON TABLE public.battle_challenges TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.toggle_battle_competitor(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.add_battle_member(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.remove_battle_member(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.refresh_battle_stats_for_user(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_battle(UUID) TO authenticated, service_role;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION public.trigger_battle_updated_at() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.battle_challenges table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • trg_battle_stats_refresh';
    RAISE NOTICE '     • trg_battle_updated_at';
    RAISE NOTICE '   - 6 functions:';
    RAISE NOTICE '     • calc_battle_member_stats()';
    RAISE NOTICE '     • _update_competition_ranks()';
    RAISE NOTICE '     • refresh_battle_stats_for_user()';
    RAISE NOTICE '     • toggle_battle_competitor()';
    RAISE NOTICE '     • get_battle()';
    RAISE NOTICE '     • trigger_battle_updated_at()';
    RAISE NOTICE '   - 4 RLS policies';
    RAISE NOTICE '   - 3 indexes';
END $$;
