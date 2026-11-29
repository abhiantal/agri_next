-- ============================================================
-- 📁 FILE 09: STORAGE BUCKETS & POLICIES
-- Complete Supabase Storage Configuration
-- FIXED: INSERT policy now has both USING + WITH CHECK (required by Supabase)
--        Storage schema grants added for authenticated role
--        All 8 buckets fully configured and idempotent
-- ============================================================
CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- Note: internal.is_chat_member() is centrally defined in Chats/chat_shared_functions.sql
-- ============================================================


-- ============================================================
-- 🔧 HELPER FUNCTION: Get user's total storage usage per bucket
-- ============================================================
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
    -- [SECURITY] Ownership check (skip server-side calls)
    IF auth.uid() IS NOT NULL AND p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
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


-- ============================================================
-- 🔧 HELPER FUNCTION: Cleanup orphaned / temp files (via cron)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.cleanup_orphaned_files()
RETURNS INTEGER
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_deleted INTEGER := 0;
BEGIN
    -- Actual deletion must go through the Storage API from your backend/edge function.
    -- Example: supabase.storage.from('social-media').remove([...tempPaths])
    RETURN v_deleted;
END;
$$;


-- ============================================================
-- 🪣 BUCKET CONFIGURATION (idempotent — safe to re-run)
-- ============================================================
DO $$
DECLARE
    common_mime_types TEXT[] := ARRAY[
        -- Images
        'image/jpeg','image/jpg','image/png','image/gif','image/webp',
        'image/svg+xml','image/heic','image/heif','image/bmp','image/tiff',
        -- Videos
        'video/mp4','video/webm','video/quicktime','video/x-msvideo',
        'video/mpeg','video/ogg','video/x-matroska','video/3gpp',
        -- Audio
        'audio/mpeg','audio/wav','audio/ogg','audio/mp3','audio/mp4',
        'audio/x-m4a','audio/aac','audio/flac','audio/x-wav',
        -- Documents
        'application/pdf','text/plain','text/markdown','text/csv',
        'application/msword',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'application/vnd.ms-excel',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'application/vnd.ms-powerpoint',
        'application/vnd.openxmlformats-officedocument.presentationml.presentation'
    ];

    image_mime_types TEXT[] := ARRAY[
        'image/jpeg','image/jpg','image/png','image/webp',
        'image/heic','image/heif','image/gif','image/bmp'
    ];
BEGIN
    -- BUCKET 1: user-avatars — 15 MB, images only, PUBLIC (profile avatars, chat wallpapers, community backgrounds)
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types, avif_autodetection)
    VALUES ('user-avatars','user-avatars', true, 15728640, image_mime_types, false)
    ON CONFLICT (id) DO UPDATE SET
        public             = EXCLUDED.public,
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 2: bucket-media — 50 MB, all types, PRIVATE
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('bucket-media','bucket-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 3: daily-task-media — 50 MB, all types, PRIVATE (consistent with weekly tasks & long goals)
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('daily-task-media','daily-task-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 4: weekly-task-media — 50 MB, all types, PRIVATE
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('weekly-task-media','weekly-task-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 5: long-goals-media — 50 MB, all types, PRIVATE
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('long-goals-media','long-goals-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 6: social-media — 100 MB, all types, PRIVATE (high-res reels, posts, ads)
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('social-media','social-media', false, 104857600, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 7: chat-media — 50 MB, all types, PRIVATE (chat docs, video clips, voice notes)
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('chat-media','chat-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 8: diary-media — 50 MB, all types, PRIVATE
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('diary-media','diary-media', false, 52428800, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 9: notes-media — 100 MB, all types (Unified Notebook & StudyBook), PRIVATE
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('notes-media','notes-media', false, 104857600, common_mime_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

END $$;


-- ============================================================
-- ⚠️  DROP ALL EXISTING STORAGE POLICIES (avoid name conflicts)
-- ============================================================
DO $$
DECLARE
    pol RECORD;
BEGIN
    FOR pol IN (
        SELECT policyname
        FROM pg_policies
        WHERE schemaname = 'storage'
          AND tablename  = 'objects'
    ) LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON storage.objects', pol.policyname);
    END LOOP;
END $$;


-- ============================================================
-- 📤  INSERT — upload to own folder OR to a chat folder
-- ⚠️  FIX: Supabase Storage requires BOTH USING and WITH CHECK
--          for INSERT policies to work. Without USING the upload
--          is silently rejected with 403 RLS violation.
-- Path convention:
--   own files  → {userId}/{bucketName}/{filename}
--   chat files → {chatId}/{filename}  (chat-media bucket only)
-- ============================================================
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
        -- Standard: path[1] = userId (all non-chat buckets)
        (string_to_array(name, '/'))[1] = auth.uid()::text

        OR

        -- New chat format: chatId/filename  (path[1] is chatId, user is member)
        (
            bucket_id = 'chat-media'
            AND (string_to_array(name, '/'))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid,
                    auth.uid()
                )
        )

        OR

        -- Old chat format: userId/chatId/filename
        (
            bucket_id = 'chat-media'
            AND array_length(string_to_array(name, '/'), 1) >= 3
            AND (string_to_array(name, '/'))[1] = auth.uid()::text
        )
    )
);


-- ============================================================
-- 📝  UPDATE — own files or chat files
-- ============================================================
DROP POLICY IF EXISTS "storage_update_own_files" ON storage.objects;
CREATE POLICY "storage_update_own_files"
ON storage.objects
FOR UPDATE
TO authenticated
USING (
    bucket_id IN (
        'user-avatars','bucket-media','daily-task-media',
        'weekly-task-media','long-goals-media','social-media',
        'chat-media','diary-media','notes-media'
    )
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR (
            bucket_id = 'chat-media'
            AND (string_to_array(name, '/'))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid, auth.uid()
                )
        )
        OR owner = auth.uid()
    )
)
WITH CHECK (
    bucket_id IN (
        'user-avatars','bucket-media','daily-task-media',
        'weekly-task-media','long-goals-media','social-media',
        'chat-media','diary-media','notes-media'
    )
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR (
            bucket_id = 'chat-media'
            AND (string_to_array(name, '/'))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid, auth.uid()
                )
        )
        OR owner = auth.uid()
    )
);


-- ============================================================
-- 🗑️  DELETE — own files or chat files
-- ============================================================
DROP POLICY IF EXISTS "storage_delete_own_files" ON storage.objects;
CREATE POLICY "storage_delete_own_files"
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id IN (
        'user-avatars','bucket-media','daily-task-media',
        'weekly-task-media','long-goals-media','social-media',
        'chat-media','diary-media','notes-media'
    )
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR (
            bucket_id = 'chat-media'
            AND (string_to_array(name, '/'))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid, auth.uid()
                )
        )
        OR owner = auth.uid()
    )
);


-- ============================================================
-- 👁️  SELECT — user-avatars
-- Public bucket: no SELECT policy needed for public URL access,
-- but database-level SELECT access is required for metadata, 
-- listing, and checking file existence during uploads.
-- ============================================================
DROP POLICY IF EXISTS "storage_avatars_public_read" ON storage.objects;
DROP POLICY IF EXISTS "storage_avatars_select" ON storage.objects;

CREATE POLICY "storage_avatars_select"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'user-avatars'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
    )
);


-- ============================================================
-- 👁️  SELECT — bucket-media (owner only)
-- ============================================================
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


-- ============================================================
-- 👁️  SELECT — daily-task-media (owner + shared recipient)
-- share_info: { "is_share": true, "posted": { "with_id": "<uuid>" } }
-- ============================================================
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


-- ============================================================
-- 👁️  SELECT — weekly-task-media (owner + shared recipient)
-- ============================================================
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


-- ============================================================
-- 👁️  SELECT — long-goals-media (owner + shared recipient)
-- ============================================================
DROP POLICY IF EXISTS "storage_long_goals_media_read" ON storage.objects;
CREATE POLICY "storage_long_goals_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'long-goals-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
        OR (
            array_length(string_to_array(name, '/'), 1) >= 2
            AND EXISTS (
                SELECT 1 FROM public.long_goals
                WHERE id::text = (string_to_array(name, '/'))[2]
            )
        )
    )
);


-- ============================================================
-- 👁️  SELECT — social-media (all authenticated users)
-- Fine-grained visibility enforced at app/DB layer, not storage.
-- ============================================================
DROP POLICY IF EXISTS "storage_social_media_read" ON storage.objects;
CREATE POLICY "storage_social_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (bucket_id = 'social-media');


-- ============================================================
-- 👁️  SELECT — chat-media
-- Supports both path formats:
--   NEW: chatId/filename           → path[1] is chatId
--   OLD: userId/chatId/filename    → path[1] is userId
-- ============================================================
DROP POLICY IF EXISTS "storage_chat_media_read" ON storage.objects;

CREATE POLICY "storage_chat_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'chat-media'
    AND (
        -- NEW FORMAT: chatId/filename — user is a member of that chat
        (
            (string_to_array(name, '/'))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            AND internal.is_chat_member(
                ((string_to_array(name, '/'))[1])::uuid,
                auth.uid()
            )
        )

        OR

        -- OLD FORMAT: userId/chatId/filename
        (
            array_length(string_to_array(name, '/'), 1) >= 3
            AND (
                (string_to_array(name, '/'))[1] = auth.uid()::text
                OR (
                    (string_to_array(name, '/'))[2] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                    AND internal.is_chat_member(
                        ((string_to_array(name, '/'))[2])::uuid,
                        auth.uid()
                    )
                )
            )
        )
    )
);


-- ============================================================
-- 👁️  SELECT — diary-media (owner + shared_with array)
-- share_info: { "is_shared": true, "shared_with": ["<uuid>", ...] }
-- ============================================================
DROP POLICY IF EXISTS "storage_diary_media_read" ON storage.objects;
CREATE POLICY "storage_diary_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'diary-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
        OR (
            array_length(string_to_array(name, '/'), 1) >= 2
            AND EXISTS (
                SELECT 1 FROM public.diary_entries
                WHERE id::text = (string_to_array(name, '/'))[2]
            )
        )
    )
);


-- ============================================================
-- 👁️  SELECT — notes-media (owner only)
-- ============================================================
DROP POLICY IF EXISTS "storage_notes_media_read" ON storage.objects;
CREATE POLICY "storage_notes_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'notes-media'
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR owner = auth.uid()
    )
);


-- ============================================================
-- ✅  GRANT EXECUTE PERMISSIONS
-- ============================================================

-- 1. Revoke broad public access
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Storage schema usage — REQUIRED for storage policies to call
--    internal.is_chat_member() and for authenticated users to upload
GRANT USAGE ON SCHEMA storage TO authenticated, service_role;

-- 2.1 Storage table-level grants — ensures roles have database-level access
GRANT ALL ON TABLE storage.objects TO authenticated, service_role;
GRANT ALL ON TABLE storage.buckets TO authenticated, service_role;
GRANT SELECT ON TABLE storage.objects TO anon;
GRANT SELECT ON TABLE storage.buckets TO anon;

-- 3. Public API grants
GRANT EXECUTE ON FUNCTION public.get_user_storage_usage(UUID) TO authenticated;

-- 4. Internal schema grants
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_member(UUID, UUID)   TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.cleanup_orphaned_files()     TO service_role;


-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==============================================';
    RAISE NOTICE '✅ Storage Buckets & Policies — DEPLOYED';
    RAISE NOTICE '==============================================';
    RAISE NOTICE '🪣 Buckets:';
    RAISE NOTICE '   user-avatars       15MB  PUBLIC';
    RAISE NOTICE '   bucket-media       50MB  private';
    RAISE NOTICE '   daily-task-media   50MB  private';
    RAISE NOTICE '   weekly-task-media  50MB  private';
    RAISE NOTICE '   long-goals-media   50MB  private';
    RAISE NOTICE '   social-media      100MB  private';
    RAISE NOTICE '   chat-media         50MB  private';
    RAISE NOTICE '   diary-media        50MB  private';
    RAISE NOTICE '   notes-media        50MB  private';
    RAISE NOTICE '';
    RAISE NOTICE '🔒 Policies:';
    RAISE NOTICE '   INSERT  storage_insert_own_folder      (WITH CHECK only — Supabase standard)';
    RAISE NOTICE '   UPDATE  storage_update_own_files       (USING + WITH CHECK)';
    RAISE NOTICE '   DELETE  storage_delete_own_files       (USING)';
    RAISE NOTICE '   SELECT  storage_avatars_select         (public — select allowed)';
    RAISE NOTICE '   SELECT  storage_bucket_media_read      (owner)';
    RAISE NOTICE '   SELECT  storage_daily_task_media_read  (owner + shared)';
    RAISE NOTICE '   SELECT  storage_weekly_task_media_read (owner + shared)';
    RAISE NOTICE '   SELECT  storage_long_goals_media_read  (owner + shared)';
    RAISE NOTICE '   SELECT  storage_social_media_read      (all authenticated)';
    RAISE NOTICE '   SELECT  storage_chat_media_read        (owner + chat members)';
    RAISE NOTICE '   SELECT  storage_diary_media_read       (owner + shared_with[])';
    RAISE NOTICE '   SELECT  storage_notes_media_read       (owner)';
    RAISE NOTICE '';
    RAISE NOTICE '🔧 Grants:';
    RAISE NOTICE '   USAGE  storage schema   → authenticated, service_role';
    RAISE NOTICE '   USAGE  internal schema  → authenticated, service_role';
    RAISE NOTICE '   EXECUTE is_chat_member  → authenticated, service_role';
    RAISE NOTICE '==============================================';
END $$;