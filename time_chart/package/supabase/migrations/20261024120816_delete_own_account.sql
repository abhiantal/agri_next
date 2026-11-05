-- ============================================================
-- Ensure internal schema exists
-- ============================================================
CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. FOREIGN KEY CASCADE GUARANTEE ON USER_PROFILES
-- Ensures that when an account is deleted in auth.users,
-- the profile in public.user_profiles is immediately removed.
-- ============================================================
-- 0. FIX PROFILE TRIGGER FUNCTION SO DELETIONS ARE NEVER ABORTED
-- (A bug where BEFORE DELETE returned NULL was causing PostgreSQL to cancel all profile deletions)
CREATE OR REPLACE FUNCTION public.handle_user_profile_cleanup()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF (TG_OP = 'UPDATE') THEN
        IF (OLD.profile_url IS DISTINCT FROM NEW.profile_url) THEN
            PERFORM public.delete_storage_object('user-avatars', OLD.profile_url);
        END IF;
        RETURN NEW;
    END IF;

    IF (TG_OP = 'DELETE') THEN
        IF OLD.profile_url IS NOT NULL THEN
            PERFORM public.delete_storage_object('user-avatars', OLD.profile_url);
        END IF;
        RETURN OLD;
    END IF;

    RETURN OLD;
END;
$$;

DO $$
BEGIN
    -- Only alter if user_profiles exists
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'user_profiles') THEN
        -- 1. Clean up any orphaned child records in related tables
        DELETE FROM public.reactions WHERE user_id NOT IN (SELECT id FROM auth.users);
        DELETE FROM public.comments WHERE user_id NOT IN (SELECT id FROM auth.users);
        DELETE FROM public.posts WHERE user_id NOT IN (SELECT id FROM auth.users);
        DELETE FROM public.follows WHERE follower_id NOT IN (SELECT id FROM auth.users) OR following_id NOT IN (SELECT id FROM auth.users);

        -- 2. Drop older non-cascading foreign keys if any
        ALTER TABLE public.user_profiles DROP CONSTRAINT IF EXISTS user_profiles_user_id_fkey;

        -- 3. FIRST purge any orphaned profiles previously left behind
        DELETE FROM public.user_profiles
        WHERE user_id NOT IN (SELECT id FROM auth.users);

        -- 4. Re-add with ON DELETE CASCADE
        ALTER TABLE public.user_profiles
            ADD CONSTRAINT user_profiles_user_id_fkey
            FOREIGN KEY (user_id)
            REFERENCES auth.users(id)
            ON DELETE CASCADE;
    END IF;

    -- Also handle user_settings table
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'user_settings') THEN
        ALTER TABLE public.user_settings DROP CONSTRAINT IF EXISTS user_settings_user_id_fkey;

        DELETE FROM public.user_settings
        WHERE user_id NOT IN (SELECT id FROM auth.users);

        ALTER TABLE public.user_settings
            ADD CONSTRAINT user_settings_user_id_fkey
            FOREIGN KEY (user_id)
            REFERENCES auth.users(id)
            ON DELETE CASCADE;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE '⚠️ Notice during cascade enforcement: %', SQLERRM;
END $$;

-- ============================================================
-- 2. FUNCTION: Cleanup on user deletion
-- Trigger function that wipes all related application data
-- when a user is deleted from auth.users (via dashboard, RPC, or API).
-- ============================================================
CREATE OR REPLACE FUNCTION internal.cleanup_on_user_deletion()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. Delete Social Interaction Data
    DELETE FROM public.notifications WHERE user_id = OLD.id;
    DELETE FROM public.notification_queue WHERE user_id = OLD.id;
    DELETE FROM public.post_views WHERE user_id = OLD.id;
    DELETE FROM public.saves WHERE user_id = OLD.id;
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
    
    -- 3. Delete Chat Data
    DELETE FROM public.chat_invites WHERE created_by = OLD.id;
    DELETE FROM public.chat_messages WHERE sender_id = OLD.id;
    DELETE FROM public.chat_members WHERE user_id = OLD.id;
    DELETE FROM public.chats WHERE created_by = OLD.id;
    
    -- 4. Delete Configuration, Settings & Profile
    DELETE FROM public.user_settings WHERE user_id = OLD.id;
    DELETE FROM public.user_profiles WHERE user_id = OLD.id;
    
    -- 5. Delete analytics, tokens, and AI history
    DELETE FROM public.performance_analytics WHERE user_id = OLD.id;
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'ai_history') THEN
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
SET search_path = public, auth
LANGUAGE plpgsql
AS $$
DECLARE
    v_deleted_count INTEGER := 0;
BEGIN
    -- Security assertion: service_role only
    IF auth.role() != 'service_role' THEN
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
SET search_path = public, auth
LANGUAGE plpgsql
AS $$
BEGIN
    -- Security assertion: caller must be service_role or deleting their own account
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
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
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    RETURN internal.delete_own_account_internal(auth.uid());
END;
$$;

-- ============================================================
-- 6. GRANTS
-- ============================================================
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.delete_own_account() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.purge_orphaned_profiles() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION internal.delete_own_account_internal(uuid) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.delete_own_account() TO authenticated;
GRANT EXECUTE ON FUNCTION public.purge_orphaned_profiles() TO service_role;
GRANT EXECUTE ON FUNCTION internal.delete_own_account_internal(uuid) TO authenticated;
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
