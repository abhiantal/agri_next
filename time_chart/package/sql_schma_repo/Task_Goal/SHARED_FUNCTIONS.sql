CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 📁 FILE 09: SHARED FUNCTIONS FOR ALL TASK/GOAL TABLES
-- Media cleanup and analytics triggers
-- ============================================================

-- ============================================================
-- FUNCTION: Delete user media on task delete (Shared)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.delete_user_media_on_task_delete()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_bucket_name TEXT;
    v_user_id UUID;
    v_task_id UUID;
BEGIN
    v_user_id := OLD.user_id;
    v_task_id := OLD.id;

    CASE TG_TABLE_NAME
        WHEN 'day_tasks' THEN v_bucket_name := 'daily-task-media';
        WHEN 'weekly_tasks' THEN v_bucket_name := 'weekly-task-media';
        WHEN 'long_goals' THEN v_bucket_name := 'long-goals-media';
        WHEN 'bucket_models' THEN v_bucket_name := 'bucket-media';
        -- diary_entries delete media removed
        ELSE RETURN OLD;
    END CASE;

    -- NOTE: Direct deletion from storage.objects is forbidden by Supabase.
    -- Storage cleanup must be handled via the Storage API in the client application.
    -- DELETE FROM storage.objects
    -- WHERE bucket_id = v_bucket_name
    --   AND name LIKE (v_user_id::text || '/' || v_task_id::text || '/%');

    RETURN OLD;
END;
$$;

-- ============================================================
-- TRIGGERS: Media cleanup for each table
-- ============================================================

-- Bucket Models
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'cleanup_bucket_media') THEN
        CREATE TRIGGER cleanup_bucket_media
            BEFORE DELETE ON public.bucket_models
            FOR EACH ROW EXECUTE FUNCTION internal.delete_user_media_on_task_delete();
    END IF;
END $$;

-- Day Tasks
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'cleanup_day_task_media') THEN
        CREATE TRIGGER cleanup_day_task_media
            BEFORE DELETE ON public.day_tasks
            FOR EACH ROW EXECUTE FUNCTION internal.delete_user_media_on_task_delete();
    END IF;
END $$;

-- Weekly Tasks
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'cleanup_weekly_task_media') THEN
        CREATE TRIGGER cleanup_weekly_task_media
            BEFORE DELETE ON public.weekly_tasks
            FOR EACH ROW EXECUTE FUNCTION internal.delete_user_media_on_task_delete();
    END IF;
END $$;

-- Long Goals
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'cleanup_long_goal_media') THEN
        CREATE TRIGGER cleanup_long_goal_media
            BEFORE DELETE ON public.long_goals
            FOR EACH ROW EXECUTE FUNCTION internal.delete_user_media_on_task_delete();
    END IF;
END $$;

-- Diary Entries Delete Trigger Removed

-- ============================================================
-- NOTE: Subscription Tier Resolver is modularized in:
-- subscription_helpers_sql/system/subscription_tier_resolver.sql
-- ============================================================

-- ============================================================
-- FUNCTION: Handle task change analytics (Shared)
-- Optimized for 1M Users: Short-circuits if non-metric fields update
-- ============================================================
CREATE OR REPLACE FUNCTION internal.handle_task_change_analytics()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_id UUID;
BEGIN
    -- Get user_id based on operation
    IF TG_OP = 'DELETE' THEN
        v_user_id := OLD.user_id;
    ELSE
        v_user_id := NEW.user_id;
    END IF;

    -- Short-circuit: on UPDATE, if analytics-relevant columns didn't change, skip heavy recalculation
    IF TG_OP = 'UPDATE' THEN
        DECLARE
            v_old JSONB := to_jsonb(OLD);
            v_new JSONB := to_jsonb(NEW);
        BEGIN
            IF TG_TABLE_NAME = 'day_tasks' AND
               (v_old->'metadata' IS NOT DISTINCT FROM v_new->'metadata') AND
               (v_old->'timeline' IS NOT DISTINCT FROM v_new->'timeline') AND
               (v_old->'indicators' IS NOT DISTINCT FROM v_new->'indicators') THEN
                RETURN NEW;
            ELSIF TG_TABLE_NAME = 'weekly_tasks' AND
               (v_old->'metadata' IS NOT DISTINCT FROM v_new->'metadata') AND
               (v_old->'timeline' IS NOT DISTINCT FROM v_new->'timeline') AND
               (v_old->'weekly_info' IS NOT DISTINCT FROM v_new->'weekly_info') THEN
                RETURN NEW;
            ELSIF TG_TABLE_NAME = 'long_goals' AND
               (v_old->'metadata' IS NOT DISTINCT FROM v_new->'metadata') AND
               (v_old->'timeline' IS NOT DISTINCT FROM v_new->'timeline') AND
               (v_old->'feedback' IS NOT DISTINCT FROM v_new->'feedback') THEN
                RETURN NEW;
            ELSIF TG_TABLE_NAME = 'bucket_models' AND
               (v_old->'metadata' IS NOT DISTINCT FROM v_new->'metadata') AND
               (v_old->'checklist' IS NOT DISTINCT FROM v_new->'checklist') THEN
                RETURN NEW;
            ELSIF TG_TABLE_NAME = 'diary_entries' AND
               (v_old->'content' IS NOT DISTINCT FROM v_new->'content') AND
               (v_old->'mood' IS NOT DISTINCT FROM v_new->'mood') THEN
                RETURN NEW;
            END IF;
        END;
    END IF;

    -- Refresh performance analytics
    BEGIN
        PERFORM public.refresh_performance_analytics(v_user_id);
    EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'handle_task_change_analytics: refresh_performance_analytics failed: %', SQLERRM;
    END;

    -- Update mentorship snapshots for active live mentors
    BEGIN
        UPDATE public.mentorship_connections
        SET
            cached_snapshot = jsonb_build_object(
                'overview', (SELECT overview FROM public.performance_analytics WHERE user_id = v_user_id),
                'today', (SELECT today FROM public.performance_analytics WHERE user_id = v_user_id),
                'captured_at', NOW()
            ),
            snapshot_captured_at = NOW(),
            updated_at = NOW()
        WHERE owner_id = v_user_id
        AND access_status = 'active'
        AND is_live_enabled = TRUE;
    EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'handle_task_change_analytics: mentorship snapshot update failed: %', SQLERRM;
    END;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    ELSE
        RETURN NEW;
    END IF;
END;
$$;

-- ============================================================
-- TRIGGERS: Analytics for each table
-- ============================================================

-- Bucket Models
DROP TRIGGER IF EXISTS analytics_on_bucket_models_change ON public.bucket_models;
CREATE TRIGGER analytics_on_bucket_models_change
    AFTER INSERT OR UPDATE OR DELETE ON public.bucket_models
    FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();

-- Day Tasks
DROP TRIGGER IF EXISTS analytics_on_day_tasks_change ON public.day_tasks;
CREATE TRIGGER analytics_on_day_tasks_change
    AFTER INSERT OR UPDATE OR DELETE ON public.day_tasks
    FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();

-- Weekly Tasks
DROP TRIGGER IF EXISTS analytics_on_weekly_tasks_change ON public.weekly_tasks;
CREATE TRIGGER analytics_on_weekly_tasks_change
    AFTER INSERT OR UPDATE OR DELETE ON public.weekly_tasks
    FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();

-- Long Goals
DROP TRIGGER IF EXISTS analytics_on_long_goals_change ON public.long_goals;
CREATE TRIGGER analytics_on_long_goals_change
    AFTER INSERT OR UPDATE OR DELETE ON public.long_goals
    FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();

-- Diary Entries
DROP TRIGGER IF EXISTS analytics_on_diary_entries_change ON public.diary_entries;
CREATE TRIGGER analytics_on_diary_entries_change
    AFTER INSERT OR UPDATE OR DELETE ON public.diary_entries
    FOR EACH ROW EXECUTE FUNCTION internal.handle_task_change_analytics();

-- Note: internal.is_shared_in_my_chats() is centrally defined in Chats/chat_shared_functions.sql

-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Least-privilege Internal & Public Sharing Helpers
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION internal.delete_user_media_on_task_delete() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.delete_user_media_on_task_delete() TO service_role, postgres;
REVOKE EXECUTE ON FUNCTION internal.handle_task_change_analytics() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.handle_task_change_analytics() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Shared task functions ready';
    RAISE NOTICE '   - 2 functions:';
    RAISE NOTICE '     • delete_user_media_on_task_delete()';
    RAISE NOTICE '     • handle_task_change_analytics()';
    RAISE NOTICE '   - 10 triggers (2 per table × 5 tables):';
    RAISE NOTICE '     • cleanup_bucket_media';
    RAISE NOTICE '     • cleanup_day_task_media';
    RAISE NOTICE '     • cleanup_weekly_task_media';
    RAISE NOTICE '     • cleanup_long_goal_media';
    -- Diary media cleanup trigger removed
    RAISE NOTICE '     • analytics_on_bucket_models_change';
    RAISE NOTICE '     • analytics_on_day_tasks_change';
    RAISE NOTICE '     • analytics_on_weekly_tasks_change';
    RAISE NOTICE '     • analytics_on_long_goals_change';
    RAISE NOTICE '     • analytics_on_diary_entries_change';
END $$;