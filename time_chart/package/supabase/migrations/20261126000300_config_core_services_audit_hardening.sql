-- ============================================================================
-- MIGRATION: 20261126000300_config_core_services_audit_hardening.sql
-- Purpose  : Idempotent, non-destructive backend hardening from the
--            config/core/services/ai_services deep audit:
--              1. Guard UUID cast in storage.objects INSERT policy
--                 storage_insert_own_folder for chat-media so non-UUID object
--                 paths fail RLS cleanly instead of raising 22P02 exceptions.
--              2. Add explicit path segment bounds (array_length >= 2) to
--                 storage_bucket_media_read, storage_daily_task_media_read,
--                 and storage_weekly_task_media_read policies.
--              3. Lock search_path on public.get_user_storage_usage(UUID)
--                 including pg_temp.
--              4. Ensure internal.clear_user_data(UUID) also clears
--                 public.performance_analytics during full data wipes.
-- Notes    : Zero tables, columns, or existing user data dropped/altered.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================================
-- 1. public.get_user_storage_usage — Harden search_path
-- ============================================================================
CREATE OR REPLACE FUNCTION public.get_user_storage_usage(p_user_id UUID)
RETURNS TABLE (
    bucket_name TEXT,
    total_size  BIGINT,
    file_count  BIGINT
)
SECURITY INVOKER
SET search_path = public, storage, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NOT NULL AND p_user_id IS DISTINCT FROM auth.uid() AND auth.role() IS DISTINCT FROM 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    SELECT
        o.bucket_id,
        COALESCE(SUM(COALESCE((o.metadata->>'size')::BIGINT, 0)), 0),
        COUNT(*)
    FROM storage.objects o
    WHERE o.bucket_id IN (
        'user-avatars', 'bucket-media', 'daily-task-media',
        'weekly-task-media', 'long-goals-media', 'social-media',
        'chat-media', 'diary-media', 'notes-media'
    )
    AND (
        (string_to_array(o.name, '/'))[1] = p_user_id::text
        OR o.owner = p_user_id
    )
    GROUP BY o.bucket_id
    ORDER BY o.bucket_id;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_user_storage_usage(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_user_storage_usage(UUID) TO authenticated, service_role;

-- ============================================================================
-- 2. storage.objects policies — UUID regex guard & path length bounds
-- ============================================================================
DROP POLICY IF EXISTS "storage_insert_own_folder" ON storage.objects;
CREATE POLICY "storage_insert_own_folder"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id IN (
        'user-avatars', 'bucket-media', 'daily-task-media',
        'weekly-task-media', 'long-goals-media', 'social-media',
        'chat-media', 'diary-media', 'notes-media'
    )
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR (
            bucket_id = 'chat-media'
            AND (string_to_array(name, '/'))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid,
                    auth.uid()
                )
        )
        OR (
            bucket_id = 'chat-media'
            AND array_length(string_to_array(name, '/'), 1) >= 3
            AND (string_to_array(name, '/'))[1] = auth.uid()::text
        )
    )
);

DROP POLICY IF EXISTS "storage_bucket_media_read" ON storage.objects;
CREATE POLICY "storage_bucket_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'bucket-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
        OR (
            array_length(string_to_array(name, '/'), 1) >= 2
            AND EXISTS (
                SELECT 1 FROM public.bucket_models
                WHERE id::text = (string_to_array(name, '/'))[2]
            )
        )
    )
);

DROP POLICY IF EXISTS "storage_daily_task_media_read" ON storage.objects;
CREATE POLICY "storage_daily_task_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'daily-task-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
        OR (
            array_length(string_to_array(name, '/'), 1) >= 2
            AND EXISTS (
                SELECT 1 FROM public.day_tasks
                WHERE id::text = (string_to_array(name, '/'))[2]
            )
        )
    )
);

DROP POLICY IF EXISTS "storage_weekly_task_media_read" ON storage.objects;
CREATE POLICY "storage_weekly_task_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'weekly-task-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
        OR (
            array_length(string_to_array(name, '/'), 1) >= 2
            AND EXISTS (
                SELECT 1 FROM public.weekly_tasks
                WHERE id::text = (string_to_array(name, '/'))[2]
            )
        )
    )
);

-- ============================================================================
-- 3. internal.clear_user_data — Ensure performance_analytics is wiped too
-- ============================================================================
CREATE OR REPLACE FUNCTION internal.clear_user_data(p_user_id UUID)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_user_id IS NULL THEN
        RAISE EXCEPTION 'User ID cannot be null';
    END IF;

    IF p_user_id IS DISTINCT FROM auth.uid() AND auth.role() IS DISTINCT FROM 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- 1. Social Interaction Data
    DELETE FROM public.notifications WHERE user_id = p_user_id;
    DELETE FROM public.notification_queue WHERE user_id = p_user_id;
    DELETE FROM public.post_views WHERE user_id = p_user_id;
    DELETE FROM public.saves WHERE user_id = p_user_id;
    IF to_regclass('public.post_reposts') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.post_reposts WHERE user_id = $1' USING p_user_id;
    END IF;
    DELETE FROM public.follows WHERE follower_id = p_user_id OR following_id = p_user_id;
    DELETE FROM public.comments WHERE user_id = p_user_id;
    DELETE FROM public.reactions WHERE user_id = p_user_id;

    DELETE FROM public.reactions WHERE target_type = 'comment' AND target_id IN (SELECT id FROM public.comments WHERE post_id IN (SELECT id FROM public.posts WHERE user_id = p_user_id));
    DELETE FROM public.reactions WHERE target_type = 'post' AND target_id IN (SELECT id FROM public.posts WHERE user_id = p_user_id);

    -- 2. Content Data
    DELETE FROM public.posts WHERE user_id = p_user_id;
    DELETE FROM public.day_tasks WHERE user_id = p_user_id;
    DELETE FROM public.weekly_tasks WHERE user_id = p_user_id;
    DELETE FROM public.long_goals WHERE user_id = p_user_id;
    DELETE FROM public.bucket_models WHERE user_id = p_user_id;
    DELETE FROM public.diary_entries WHERE user_id = p_user_id;
    DELETE FROM public.categories WHERE user_id = p_user_id;
    IF to_regclass('public.study_notes') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.study_notes WHERE user_id = $1' USING p_user_id;
    END IF;
    IF to_regclass('public.study_subjects') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.study_subjects WHERE user_id = $1' USING p_user_id;
    END IF;

    -- 3. Chat, Calls & Reports Data
    IF to_regclass('public.call_signals') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.call_signals WHERE from_user = $1 OR to_user = $1' USING p_user_id;
    END IF;
    IF to_regclass('public.call_sessions') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.call_sessions WHERE caller_id = $1 OR receiver_id = $1' USING p_user_id;
    END IF;
    IF to_regclass('public.chat_message_attachments') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.chat_message_attachments WHERE message_id IN (SELECT id FROM public.chat_messages WHERE sender_id = $1)' USING p_user_id;
    END IF;
    IF to_regclass('public.community_reports') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.community_reports WHERE reporter_id = $1' USING p_user_id;
    END IF;
    DELETE FROM public.chat_invites WHERE created_by = p_user_id;
    DELETE FROM public.chat_messages WHERE sender_id = p_user_id;
    DELETE FROM public.chat_members WHERE user_id = p_user_id;

    -- 4. Analytics, Feedback, Tokens & AI History
    IF to_regclass('public.performance_analytics') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.performance_analytics WHERE user_id = $1' USING p_user_id;
    END IF;
    IF to_regclass('public.app_feedback') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.app_feedback WHERE user_id = $1' USING p_user_id;
    END IF;
    IF to_regclass('public.ai_history') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.ai_history WHERE user_id = $1' USING p_user_id;
    END IF;
    DELETE FROM public.fcm_tokens WHERE user_id = p_user_id;

    -- 5. Mentorship & Battles
    DELETE FROM public.mentorship_connections WHERE owner_id = p_user_id OR mentor_id = p_user_id;
    DELETE FROM public.battle_challenges WHERE user_id = p_user_id;
    UPDATE public.battle_challenges SET member1_id = NULL, member1_stats = NULL WHERE member1_id = p_user_id;
    UPDATE public.battle_challenges SET member2_id = NULL, member2_stats = NULL WHERE member2_id = p_user_id;
    UPDATE public.battle_challenges SET member3_id = NULL, member3_stats = NULL WHERE member3_id = p_user_id;
    UPDATE public.battle_challenges SET member4_id = NULL, member4_stats = NULL WHERE member4_id = p_user_id;
    UPDATE public.battle_challenges SET member5_id = NULL, member5_stats = NULL WHERE member5_id = p_user_id;

    -- 6. Reset Settings to Full Schema Defaults
    DELETE FROM public.user_settings WHERE user_id = p_user_id;
    INSERT INTO public.user_settings (user_id) VALUES (p_user_id);

    RETURN TRUE;
END;
$$;

REVOKE ALL ON FUNCTION internal.clear_user_data(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.clear_user_data(UUID) TO postgres, service_role;

-- ============================================================================
-- VERIFICATION
-- ============================================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Migration 20261126000300_config_core_services_audit_hardening applied successfully';
END $$;
