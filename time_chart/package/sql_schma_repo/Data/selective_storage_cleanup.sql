-- ============================================================
-- 📁 FILE: packages/Core/selective_storage_cleanup.sql
-- Automated storage object cleanup for individual record 
-- deletions and updates (Posts, Tasks, Profiles, etc.)
-- ============================================================

-- 1. Helper function to delete an object from storage.objects
-- Handles both full URLs and relative paths.
DROP FUNCTION IF EXISTS public.delete_storage_object(TEXT, TEXT);
DROP FUNCTION IF EXISTS internal.delete_storage_object(TEXT, TEXT);

CREATE OR REPLACE FUNCTION internal.delete_storage_object(p_bucket_id TEXT, p_path_or_url TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = storage, public, pg_temp
AS $$
DECLARE
    v_path TEXT;
BEGIN
    IF p_path_or_url IS NULL OR p_path_or_url = '' THEN
        RETURN;
    END IF;

    -- Extract path from URL if necessary
    -- Format: .../storage/v1/object/public/[bucket]/[path]
    -- Or: .../storage/v1/object/sign/[bucket]/[path]?token=...
    IF p_path_or_url ~ '^https?://' THEN
        v_path := substring(p_path_or_url from '/storage/v1/object/(?:public|sign)/[^/]+/(.+?)(?:\?|$)');
    ELSE
        v_path := p_path_or_url;
    END IF;

    -- If path still starts with bucket name e.g. "social-media/...", strip bucket prefix
    IF v_path IS NOT NULL AND p_bucket_id IS NOT NULL AND v_path LIKE p_bucket_id || '/%' THEN
        v_path := substring(v_path from length(p_bucket_id) + 2);
    END IF;

    IF v_path IS NOT NULL AND v_path <> '' THEN
        DELETE FROM storage.objects 
        WHERE bucket_id = p_bucket_id 
          AND name = v_path;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        RAISE WARNING 'Notice in delete_storage_object (% / %): %', p_bucket_id, p_path_or_url, SQLERRM;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_storage_object(p_bucket_id TEXT, p_path_or_url TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = storage, public, pg_temp
AS $$
BEGIN
    PERFORM internal.delete_storage_object(p_bucket_id, p_path_or_url);
END;
$$;

-- 2. POSTS: Handle media deletions on delete/update
CREATE OR REPLACE FUNCTION public.handle_post_media_cleanup()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = storage, public, pg_temp
AS $$
DECLARE
    v_item JSONB;
    v_old_array JSONB;
    v_new_array JSONB;
BEGIN
    -- Extract old media array flexibly (supports either raw array or {items: [...]})
    IF OLD.media IS NOT NULL THEN
        IF jsonb_typeof(OLD.media) = 'array' THEN
            v_old_array := OLD.media;
        ELSIF OLD.media ? 'items' AND jsonb_typeof(OLD.media->'items') = 'array' THEN
            v_old_array := OLD.media->'items';
        END IF;
    END IF;

    -- ON DELETE: Clear all media
    IF (TG_OP = 'DELETE') THEN
        IF v_old_array IS NOT NULL THEN
            FOR v_item IN SELECT * FROM jsonb_array_elements(v_old_array) LOOP
                PERFORM public.delete_storage_object('social-media', v_item->>'url');
            END LOOP;
        END IF;
        RETURN OLD;
    END IF;

    -- ON UPDATE: Clear media that was removed from the list
    IF (TG_OP = 'UPDATE') THEN
        IF NEW.media IS NOT NULL THEN
            IF jsonb_typeof(NEW.media) = 'array' THEN
                v_new_array := NEW.media;
            ELSIF NEW.media ? 'items' AND jsonb_typeof(NEW.media->'items') = 'array' THEN
                v_new_array := NEW.media->'items';
            END IF;
        END IF;

        IF v_old_array IS NOT NULL AND v_new_array IS NOT NULL THEN
            -- Find items in OLD that are NOT in NEW
            FOR v_item IN 
                SELECT o.value FROM jsonb_array_elements(v_old_array) o
                WHERE NOT EXISTS (
                    SELECT 1 FROM jsonb_array_elements(v_new_array) n 
                    WHERE n.value->>'url' = o.value->>'url'
                )
            LOOP
                PERFORM public.delete_storage_object('social-media', v_item->>'url');
            END LOOP;
        ELSIF v_old_array IS NOT NULL AND v_new_array IS NULL THEN
            FOR v_item IN SELECT * FROM jsonb_array_elements(v_old_array) LOOP
                PERFORM public.delete_storage_object('social-media', v_item->>'url');
            END LOOP;
        END IF;
        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

-- 3. TASKS (Day/Weekly/Long/Bucket): Handle main media and feedback media
CREATE OR REPLACE FUNCTION public.handle_task_media_cleanup()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_bucket TEXT;
    v_comment JSONB;
    v_media_item JSONB;
    v_log JSONB;
    v_checklist_item JSONB;
    v_feedback JSONB;
    v_old_media TEXT;
    v_new_media TEXT;
BEGIN
    -- Determine bucket based on table
    v_bucket := CASE TG_TABLE_NAME
        WHEN 'day_tasks' THEN 'daily-task-media'
        WHEN 'weekly_tasks' THEN 'weekly-task-media'
        WHEN 'long_goals' THEN 'long-goals-media'
        WHEN 'bucket_models' THEN 'bucket-media'
    END;

    -- Extract media URLs safely based on table schema
    IF TG_TABLE_NAME IN ('day_tasks', 'weekly_tasks') THEN
        v_old_media := OLD.about_task->>'media_url';
        IF (TG_OP = 'UPDATE') THEN v_new_media := NEW.about_task->>'media_url'; END IF;
    ELSIF TG_TABLE_NAME = 'long_goals' THEN
        v_old_media := OLD.description->>'media_url';
        IF (TG_OP = 'UPDATE') THEN v_new_media := NEW.description->>'media_url'; END IF;
    ELSIF TG_TABLE_NAME = 'bucket_models' THEN
        IF OLD.details IS NOT NULL AND jsonb_typeof(OLD.details->'media_url') = 'string' THEN
            v_old_media := OLD.details->>'media_url';
        END IF;
        IF (TG_OP = 'UPDATE') AND NEW.details IS NOT NULL AND jsonb_typeof(NEW.details->'media_url') = 'string' THEN
            v_new_media := NEW.details->>'media_url';
        END IF;
    END IF;

    -- ON DELETE: Clear main media and all feedback media
    IF (TG_OP = 'DELETE') THEN
        -- Clear main media (single string)
        IF v_old_media IS NOT NULL THEN
            PERFORM public.delete_storage_object(v_bucket, v_old_media);
        END IF;

        -- Clear feedback media for day tasks (comments->items: supports both media_urls array and media_url string)
        IF TG_TABLE_NAME = 'day_tasks' THEN
            IF OLD.feedback IS NOT NULL AND OLD.feedback ? 'comments' 
               AND (OLD.feedback->'comments' ? 'items') 
               AND jsonb_typeof(OLD.feedback->'comments'->'items') = 'array' THEN
                FOR v_comment IN SELECT * FROM jsonb_array_elements(OLD.feedback->'comments'->'items') LOOP
                    IF v_comment ? 'media_urls' AND jsonb_typeof(v_comment->'media_urls') = 'array' THEN
                        FOR v_media_item IN SELECT * FROM jsonb_array_elements(v_comment->'media_urls') LOOP
                            IF v_media_item IS NOT NULL AND jsonb_typeof(v_media_item) = 'string' THEN
                                PERFORM public.delete_storage_object(v_bucket, v_media_item#>>'{}');
                            END IF;
                        END LOOP;
                    ELSIF v_comment ? 'media_url' AND v_comment->>'media_url' IS NOT NULL THEN
                        PERFORM public.delete_storage_object(v_bucket, v_comment->>'media_url');
                    END IF;
                END LOOP;
            END IF;
        END IF;

        -- Clear feedback media for weekly tasks (daily_progress_list->daily_feedbacks->content->media_urls)
        IF TG_TABLE_NAME = 'weekly_tasks' THEN
            IF OLD.feedback IS NOT NULL 
               AND (OLD.feedback ? 'daily_progress_list')
               AND (OLD.feedback->'daily_progress_list' ? 'daily_feedbacks') 
               AND jsonb_typeof(OLD.feedback->'daily_progress_list'->'daily_feedbacks') = 'array' THEN
                FOR v_comment IN SELECT * FROM jsonb_array_elements(OLD.feedback->'daily_progress_list'->'daily_feedbacks') LOOP
                    IF v_comment ? 'content' AND (v_comment->'content' ? 'media_urls') 
                       AND jsonb_typeof(v_comment->'content'->'media_urls') = 'array' THEN
                        FOR v_media_item IN SELECT * FROM jsonb_array_elements(v_comment->'content'->'media_urls') LOOP
                            IF v_media_item ? 'url' AND v_media_item->>'url' IS NOT NULL THEN
                                PERFORM public.delete_storage_object(v_bucket, v_media_item->>'url');
                            END IF;
                        END LOOP;
                    END IF;
                END LOOP;
            END IF;
        END IF;

        -- Clear feedback media for long goals (feedback->weekly_logs->daily_feedbacks->content->media_urls)
        IF TG_TABLE_NAME = 'long_goals' THEN
            IF OLD.feedback IS NOT NULL AND (OLD.feedback ? 'weekly_logs')
               AND jsonb_typeof(OLD.feedback->'weekly_logs') = 'array' THEN
                FOR v_log IN SELECT * FROM jsonb_array_elements(OLD.feedback->'weekly_logs') LOOP
                    IF v_log ? 'daily_feedbacks' AND jsonb_typeof(v_log->'daily_feedbacks') = 'array' THEN
                        FOR v_comment IN SELECT * FROM jsonb_array_elements(v_log->'daily_feedbacks') LOOP
                            IF v_comment ? 'content' AND (v_comment->'content' ? 'media_urls')
                               AND jsonb_typeof(v_comment->'content'->'media_urls') = 'array' THEN
                                FOR v_media_item IN SELECT * FROM jsonb_array_elements(v_comment->'content'->'media_urls') LOOP
                                    IF v_media_item ? 'url' AND v_media_item->>'url' IS NOT NULL THEN
                                        PERFORM public.delete_storage_object(v_bucket, v_media_item->>'url');
                                    END IF;
                                END LOOP;
                            END IF;
                        END LOOP;
                    END IF;
                END LOOP;
            END IF;
        END IF;

        -- Clear media for bucket models:
        -- 1. Main media if array (details->media_url is array of strings)
        -- 2. Checklist item feedback media (checklist->feedbacks->content->media_urls)
        IF TG_TABLE_NAME = 'bucket_models' THEN
            IF OLD.details IS NOT NULL AND (OLD.details ? 'media_url')
               AND jsonb_typeof(OLD.details->'media_url') = 'array' THEN
                FOR v_media_item IN SELECT * FROM jsonb_array_elements(OLD.details->'media_url') LOOP
                    IF v_media_item IS NOT NULL AND jsonb_typeof(v_media_item) = 'string' THEN
                        PERFORM public.delete_storage_object(v_bucket, v_media_item#>>'{}');
                    END IF;
                END LOOP;
            END IF;

            IF OLD.checklist IS NOT NULL AND jsonb_typeof(OLD.checklist) = 'array' THEN
                FOR v_checklist_item IN SELECT * FROM jsonb_array_elements(OLD.checklist) LOOP
                    IF v_checklist_item ? 'feedbacks' AND jsonb_typeof(v_checklist_item->'feedbacks') = 'array' THEN
                        FOR v_feedback IN SELECT * FROM jsonb_array_elements(v_checklist_item->'feedbacks') LOOP
                            IF v_feedback ? 'content' AND (v_feedback->'content' ? 'media_urls')
                               AND jsonb_typeof(v_feedback->'content'->'media_urls') = 'array' THEN
                                FOR v_media_item IN SELECT * FROM jsonb_array_elements(v_feedback->'content'->'media_urls') LOOP
                                    IF v_media_item ? 'url' AND v_media_item->>'url' IS NOT NULL THEN
                                        PERFORM public.delete_storage_object(v_bucket, v_media_item->>'url');
                                    END IF;
                                END LOOP;
                            END IF;
                        END LOOP;
                    END IF;
                END LOOP;
            END IF;
        END IF;
        
        RETURN OLD;
    END IF;

    -- ON UPDATE: Clear old main media if replaced
    IF (TG_OP = 'UPDATE') THEN
        IF v_old_media IS DISTINCT FROM v_new_media THEN
            PERFORM public.delete_storage_object(v_bucket, v_old_media);
        END IF;
        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

-- 4. PROFILES: Delete old avatar on update OR wipe all media on profile deletion
CREATE OR REPLACE FUNCTION public.handle_user_profile_cleanup()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    -- ON UPDATE: Delete old profile image if replaced
    IF (TG_OP = 'UPDATE') THEN
        IF (OLD.profile_url IS DISTINCT FROM NEW.profile_url) THEN
            PERFORM public.delete_storage_object('user-avatars', OLD.profile_url);
        END IF;
        RETURN NEW;
    END IF;

    -- ON DELETE: Must return OLD so PostgreSQL actually deletes the row
    IF (TG_OP = 'DELETE') THEN
        IF OLD.profile_url IS NOT NULL THEN
            PERFORM public.delete_storage_object('user-avatars', OLD.profile_url);
        END IF;
        RETURN OLD;
    END IF;

    RETURN NULL;
END;
$$;

-- 5. CHAT ATTACHMENTS: Delete file on message/attachment removal
CREATE OR REPLACE FUNCTION public.handle_chat_attachment_cleanup()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    PERFORM public.delete_storage_object('chat-media', OLD.url);
    RETURN OLD;
END;
$$;

-- ============================================================
-- REGISTER TRIGGERS
-- ============================================================

-- Posts
DROP TRIGGER IF EXISTS cleanup_post_media_trigger ON public.posts;
CREATE TRIGGER cleanup_post_media_trigger
    BEFORE DELETE OR UPDATE ON public.posts
    FOR EACH ROW EXECUTE FUNCTION public.handle_post_media_cleanup();

-- Tasks
DROP TRIGGER IF EXISTS cleanup_day_task_media_trigger ON public.day_tasks;
CREATE TRIGGER cleanup_day_task_media_trigger
    BEFORE DELETE OR UPDATE ON public.day_tasks
    FOR EACH ROW EXECUTE FUNCTION public.handle_task_media_cleanup();

DROP TRIGGER IF EXISTS cleanup_weekly_task_media_trigger ON public.weekly_tasks;
CREATE TRIGGER cleanup_weekly_task_media_trigger
    BEFORE DELETE OR UPDATE ON public.weekly_tasks
    FOR EACH ROW EXECUTE FUNCTION public.handle_task_media_cleanup();

DROP TRIGGER IF EXISTS cleanup_long_goal_media_trigger ON public.long_goals;
CREATE TRIGGER cleanup_long_goal_media_trigger
    BEFORE DELETE OR UPDATE ON public.long_goals
    FOR EACH ROW EXECUTE FUNCTION public.handle_task_media_cleanup();

DROP TRIGGER IF EXISTS cleanup_bucket_model_media_trigger ON public.bucket_models;
CREATE TRIGGER cleanup_bucket_model_media_trigger
    BEFORE DELETE OR UPDATE ON public.bucket_models
    FOR EACH ROW EXECUTE FUNCTION public.handle_task_media_cleanup();

-- Profiles
DROP TRIGGER IF EXISTS cleanup_user_profile_trigger ON public.user_profiles;
CREATE TRIGGER cleanup_user_profile_trigger
    BEFORE DELETE OR UPDATE ON public.user_profiles
    FOR EACH ROW EXECUTE FUNCTION public.handle_user_profile_cleanup();

-- Chat Attachments
DROP TRIGGER IF EXISTS cleanup_chat_attachment_trigger ON public.chat_message_attachments;
CREATE TRIGGER cleanup_chat_attachment_trigger
    BEFORE DELETE ON public.chat_message_attachments
    FOR EACH ROW EXECUTE FUNCTION public.handle_chat_attachment_cleanup();
    
-- ============================================================
-- GRANTS
-- ============================================================
-- NOTE: delete_storage_object is SECURITY DEFINER and mutates storage.objects;
-- never grant EXECUTE to PUBLIC, anon, or authenticated (only triggers/service_role).
REVOKE ALL ON FUNCTION public.delete_storage_object(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION internal.delete_storage_object(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.delete_storage_object(TEXT, TEXT) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION internal.delete_storage_object(TEXT, TEXT) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION public.handle_post_media_cleanup() TO postgres, service_role;
GRANT EXECUTE ON FUNCTION public.handle_task_media_cleanup() TO postgres, service_role;
GRANT EXECUTE ON FUNCTION public.handle_user_profile_cleanup() TO postgres, service_role;
GRANT EXECUTE ON FUNCTION public.handle_chat_attachment_cleanup() TO postgres, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Selective storage cleanup ready';
    RAISE NOTICE '   - 7 triggers registered';
    RAISE NOTICE '   - 5 cleanup functions ready';
END $$;

