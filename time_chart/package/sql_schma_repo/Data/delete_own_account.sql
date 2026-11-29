-- ============================================================
-- Ensure internal schema exists
-- ============================================================
CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. FOREIGN KEY CASCADE & STORAGE CLEANUP REFERENCES
-- Note: Cascading foreign keys are directly defined on table creation (user_profiles, user_settings).
-- Note: Avatar storage cleanup trigger is canonically defined in Data/selective_storage_cleanup.sql.
-- ============================================================

-- ============================================================
-- 2. FUNCTION: Cleanup on user deletion
-- Trigger function that wipes all related application data
-- when a user is deleted from auth.users (via dashboard, RPC, or API).
-- ============================================================
CREATE OR REPLACE FUNCTION internal.cleanup_on_user_deletion()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. Delete Social Interaction Data
    DELETE FROM public.notifications WHERE user_id = OLD.id;
    DELETE FROM public.notification_queue WHERE user_id = OLD.id;
    DELETE FROM public.post_views WHERE user_id = OLD.id;
    DELETE FROM public.saves WHERE user_id = OLD.id;
    IF to_regclass('public.post_reposts') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.post_reposts WHERE user_id = $1' USING OLD.id;
    END IF;
    DELETE FROM public.follows WHERE follower_id = OLD.id OR following_id = OLD.id;
    DELETE FROM public.comments WHERE user_id = OLD.id;
    DELETE FROM public.reactions WHERE user_id = OLD.id;
    
    -- 1.5 Delete orphaned reactions on user's posts and comments
    DELETE FROM public.reactions 
    WHERE target_type = 'comment' 
      AND target_id IN (
          SELECT id FROM public.comments 
          WHERE post_id IN (SELECT id FROM public.posts WHERE user_id = OLD.id)
      );
      
    DELETE FROM public.reactions 
    WHERE target_type = 'post' 
      AND target_id IN (SELECT id FROM public.posts WHERE user_id = OLD.id);
    
    -- 2. Delete Content Data (Posts, Tasks, Goals, Diary, Categories)
    DELETE FROM public.posts WHERE user_id = OLD.id;
    DELETE FROM public.day_tasks WHERE user_id = OLD.id;
    DELETE FROM public.weekly_tasks WHERE user_id = OLD.id;
    DELETE FROM public.long_goals WHERE user_id = OLD.id;
    DELETE FROM public.bucket_models WHERE user_id = OLD.id;
    DELETE FROM public.diary_entries WHERE user_id = OLD.id;
    DELETE FROM public.categories WHERE user_id = OLD.id;
    IF to_regclass('public.study_notes') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.study_notes WHERE user_id = $1' USING OLD.id;
    END IF;
    IF to_regclass('public.study_subjects') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.study_subjects WHERE user_id = $1' USING OLD.id;
    END IF;
    
    -- 3. Delete Chat, Calls & Reports Data
    IF to_regclass('public.call_signals') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.call_signals WHERE from_user = $1 OR to_user = $1' USING OLD.id;
    END IF;
    IF to_regclass('public.call_sessions') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.call_sessions WHERE caller_id = $1 OR receiver_id = $1' USING OLD.id;
    END IF;
    IF to_regclass('public.chat_message_attachments') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.chat_message_attachments WHERE message_id IN (SELECT id FROM public.chat_messages WHERE sender_id = $1)' USING OLD.id;
    END IF;
    IF to_regclass('public.community_reports') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.community_reports WHERE reporter_id = $1 OR reported_id = $1' USING OLD.id;
    END IF;
    DELETE FROM public.chat_invites WHERE created_by = OLD.id;
    DELETE FROM public.chat_messages WHERE sender_id = OLD.id;
    DELETE FROM public.chat_members WHERE user_id = OLD.id;
    DELETE FROM public.chats WHERE created_by = OLD.id;
    
    -- 4. Delete Configuration, Settings & Profile
    DELETE FROM public.user_settings WHERE user_id = OLD.id;
    DELETE FROM public.user_profiles WHERE user_id = OLD.id;
    
    -- 5. Delete analytics, feedback, tokens, and AI history
    DELETE FROM public.performance_analytics WHERE user_id = OLD.id;
    IF to_regclass('public.app_feedback') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.app_feedback WHERE user_id = $1' USING OLD.id;
    END IF;
    IF to_regclass('public.ai_history') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.ai_history WHERE user_id = $1' USING OLD.id;
    END IF;
    DELETE FROM public.fcm_tokens WHERE user_id = OLD.id;

    -- 6. Delete mentorship connections and clear battle member slots
    DELETE FROM public.mentorship_connections WHERE owner_id = OLD.id OR mentor_id = OLD.id;
    
    UPDATE public.battle_challenges
    SET member1_id = NULL, member1_stats = NULL WHERE member1_id = OLD.id;
    UPDATE public.battle_challenges
    SET member2_id = NULL, member2_stats = NULL WHERE member2_id = OLD.id;
    UPDATE public.battle_challenges
    SET member3_id = NULL, member3_stats = NULL WHERE member3_id = OLD.id;
    UPDATE public.battle_challenges
    SET member4_id = NULL, member4_stats = NULL WHERE member4_id = OLD.id;
    UPDATE public.battle_challenges
    SET member5_id = NULL, member5_stats = NULL WHERE member5_id = OLD.id;

    RETURN OLD;
END;
$$;

-- ============================================================
-- 3. TRIGGER: Cleanup on user deletion (auth.users)
-- ============================================================
DROP TRIGGER IF EXISTS cleanup_user_data_on_deletion ON auth.users;
CREATE TRIGGER cleanup_user_data_on_deletion
    AFTER DELETE ON auth.users
    FOR EACH ROW EXECUTE FUNCTION internal.cleanup_on_user_deletion();

-- ============================================================
-- 4. FUNCTION: purge_orphaned_profiles
-- Standalone maintenance RPC to clean up any orphaned profiles
-- that have no corresponding auth.users record.
-- ============================================================
CREATE OR REPLACE FUNCTION public.purge_orphaned_profiles()
RETURNS INTEGER
SECURITY DEFINER
SET search_path = public, auth, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_deleted_count INTEGER := 0;
BEGIN
    -- Security assertion: service_role only
    IF auth.role() IS DISTINCT FROM 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: only service_role can trigger profile purges';
    END IF;

    DELETE FROM public.user_profiles
    WHERE user_id NOT IN (SELECT id FROM auth.users);

    GET DIAGNOSTICS v_deleted_count = ROW_COUNT;
    RETURN v_deleted_count;
END;
$$;

-- ============================================================
-- 5. FUNCTION: delete_own_account
-- RPC that allows an authenticated user to delete their own
-- account from auth.users (cascades to user_profiles and all data).
-- ============================================================
CREATE OR REPLACE FUNCTION internal.delete_own_account_internal(p_user_id UUID)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    -- Security assertion: null-safe check; caller must be service_role or deleting own account
    IF p_user_id IS NULL OR (p_user_id IS DISTINCT FROM auth.uid() AND auth.role() IS DISTINCT FROM 'service_role') THEN
        RAISE EXCEPTION 'Unauthorized: cannot delete account for another user';
    END IF;

    -- Delete from auth.users (cascades to user_profiles and triggers cleanup)
    DELETE FROM auth.users WHERE id = p_user_id;

    RETURN TRUE;
END;
$$;

-- Public wrapper
CREATE OR REPLACE FUNCTION public.delete_own_account()
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_id UUID := auth.uid();
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    RETURN internal.delete_own_account_internal(v_user_id);
END;
$$;

-- ============================================================
-- 6. GRANTS
-- ============================================================
REVOKE ALL ON FUNCTION public.delete_own_account() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.purge_orphaned_profiles() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION internal.delete_own_account_internal(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION internal.cleanup_on_user_deletion() FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.delete_own_account() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.purge_orphaned_profiles() TO service_role;
GRANT EXECUTE ON FUNCTION internal.delete_own_account_internal(uuid) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION internal.cleanup_on_user_deletion() TO postgres, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Account deletion & cascade purge logic ready';
    RAISE NOTICE '   - user_profiles_user_id_fkey: ON DELETE CASCADE enabled';
    RAISE NOTICE '   - cleanup_user_data_on_deletion: AFTER DELETE ON auth.users';
    RAISE NOTICE '   - purge_orphaned_profiles(): Available for maintenance';
END $$;
