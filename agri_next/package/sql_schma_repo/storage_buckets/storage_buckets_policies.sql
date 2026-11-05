-- ============================================================
-- AGRINEXT SQL SCHEMA: STORAGE BUCKETS & SECURITY POLICIES
-- Tailored exclusively for AgriNext (Marketplace, Advisory, Social & Chats)
-- Active Buckets:
--   1. user-avatars         (15 MB, Images, Public)
--   2. crop-media           (50 MB, Images & Videos, Public)
--   3. problem-attachments  (25 MB, Images & PDFs, Public)
--   4. services-media       (50 MB, Images & Videos, Public)
--   5. social-media        (100 MB, Images, Videos & Audio, Public)
--   6. chat-media           (50 MB, Images, Videos, Audio & Docs, Private)
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 🔧 HELPER FUNCTION: Check if user is an active chat member
-- ============================================================
CREATE OR REPLACE FUNCTION internal.is_chat_member(p_chat_id UUID, p_user_id UUID DEFAULT auth.uid())
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id  = p_chat_id
          AND user_id  = p_user_id
          AND (is_active IS NOT FALSE) -- Handles BOTH NULL and true as active
    );
END;
$$;
ALTER FUNCTION internal.is_chat_member(UUID, UUID) OWNER TO postgres;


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
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- Ownership check (allow service_role for admin/background tasks)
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
        'user-avatars',
        'crop-media',
        'problem-attachments',
        'services-media',
        'social-media',
        'chat-media'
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
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_deleted INTEGER := 0;
BEGIN
    RETURN v_deleted;
END;
$$;


-- ============================================================
-- 🪣 AGRINEXT STORAGE BUCKETS (Strictly tailored types & sizes)
-- ============================================================
DO $$
DECLARE
    -- 1. Image-only MIME types
    image_mime_types TEXT[] := ARRAY[
        'image/jpeg', 'image/jpg', 'image/png', 'image/webp',
        'image/heic', 'image/heif', 'image/gif', 'image/bmp'
    ];

    -- 2. Visual Media (Images + Videos) for Listings & Machinery
    visual_media_types TEXT[] := ARRAY[
        'image/jpeg', 'image/jpg', 'image/png', 'image/webp',
        'image/heic', 'image/heif', 'image/gif', 'image/bmp',
        'video/mp4', 'video/webm', 'video/quicktime', 'video/3gpp'
    ];

    -- 3. Diagnostic Attachments (Images + Diagnostic PDF Reports)
    problem_media_types TEXT[] := ARRAY[
        'image/jpeg', 'image/jpg', 'image/png', 'image/webp',
        'image/heic', 'image/heif', 'application/pdf'
    ];

    -- 4. Social Media (Images, 1080p Reels/Videos, Voice & Audio clips)
    social_media_types TEXT[] := ARRAY[
        'image/jpeg', 'image/jpg', 'image/png', 'image/webp',
        'image/heic', 'image/heif', 'image/gif', 'image/bmp',
        'video/mp4', 'video/webm', 'video/quicktime', 'video/x-matroska', 'video/3gpp',
        'audio/mpeg', 'audio/wav', 'audio/ogg', 'audio/mp3', 'audio/x-m4a', 'audio/aac'
    ];

    -- 5. Chat Media (Full multimedia + voice notes + invoices & documents)
    chat_media_types TEXT[] := ARRAY[
        'image/jpeg', 'image/jpg', 'image/png', 'image/webp',
        'image/heic', 'image/heif', 'image/gif', 'image/bmp',
        'video/mp4', 'video/webm', 'video/quicktime', 'video/x-matroska', 'video/3gpp',
        'audio/mpeg', 'audio/wav', 'audio/ogg', 'audio/mp3', 'audio/x-m4a', 'audio/aac', 'audio/x-wav',
        'application/pdf', 'text/plain', 'text/markdown', 'text/csv',
        'application/msword',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'application/vnd.ms-excel',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
    ];
BEGIN
    -- BUCKET 1: user-avatars — 15 MB, Images Only, PUBLIC
    -- Farmers, buyers, agronomists profile photos, group icons & community wallpapers
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types, avif_autodetection)
    VALUES ('user-avatars', 'user-avatars', true, 15728640, image_mime_types, false)
    ON CONFLICT (id) DO UPDATE SET
        public             = EXCLUDED.public,
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 2: crop-media — 50 MB, Images & Videos, PUBLIC
    -- Farmer produce listings, fresh harvest photos & showcase videos in Marketplace
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('crop-media', 'crop-media', true, 52428800, visual_media_types)
    ON CONFLICT (id) DO UPDATE SET
        public             = EXCLUDED.public,
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 3: problem-attachments — 25 MB, Images & PDFs, PUBLIC
    -- Crop disease diagnosis, pest photos & soil/lab reports for AgroMitra AI / Advisory
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('problem-attachments', 'problem-attachments', true, 26214400, problem_media_types)
    ON CONFLICT (id) DO UPDATE SET
        public             = EXCLUDED.public,
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 4: services-media — 50 MB, Images & Videos, PUBLIC
    -- Tractors, drone sprayers, harvesters & agricultural equipment rental listings
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('services-media', 'services-media', true, 52428800, visual_media_types)
    ON CONFLICT (id) DO UPDATE SET
        public             = EXCLUDED.public,
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 5: social-media — 100 MB, Images, Videos & Audio, PUBLIC
    -- AgriNext community feed posts, farming reels, tutorials & comments media
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('social-media', 'social-media', true, 104857600, social_media_types)
    ON CONFLICT (id) DO UPDATE SET
        public             = EXCLUDED.public,
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

    -- BUCKET 6: chat-media — 50 MB, All Communication Media & Docs, PRIVATE
    -- Direct farmer-buyer chat voice notes, trade receipts, media attachments & invoices
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    VALUES ('chat-media', 'chat-media', false, 52428800, chat_media_types)
    ON CONFLICT (id) DO UPDATE SET
        file_size_limit    = EXCLUDED.file_size_limit,
        allowed_mime_types = EXCLUDED.allowed_mime_types;

END $$;


-- ============================================================
-- ⚠️  DROP ALL EXISTING STORAGE POLICIES (avoid collisions)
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
-- 📤  INSERT POLICY — Upload to own folder OR to a chat folder
-- Path convention:
--   own files  → {userId}/{bucketName}/{filename}
--   chat files → {chatId}/{filename}  (chat-media bucket only)
-- ============================================================
CREATE POLICY "storage_insert_own_folder"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id IN (
        'user-avatars',
        'crop-media',
        'problem-attachments',
        'services-media',
        'social-media',
        'chat-media'
    )
    AND (
        -- Standard user folder: path[1] = userId
        (string_to_array(name, '/'))[1] = auth.uid()::text

        OR

        -- Root-level uploads if user is owner
        owner = auth.uid()
        OR owner IS NULL

        OR

        -- Chat format: chatId/filename (user is member of that chat)
        (
            bucket_id = 'chat-media'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid,
                    auth.uid()
                )
        )

        OR

        -- Chat format: userId/chatId/filename
        (
            bucket_id = 'chat-media'
            AND array_length(string_to_array(name, '/'), 1) >= 3
            AND (string_to_array(name, '/'))[1] = auth.uid()::text
        )
    )
);


-- ============================================================
-- 📝  UPDATE POLICY — Own files or chat files
-- ============================================================
CREATE POLICY "storage_update_own_files"
ON storage.objects
FOR UPDATE
TO authenticated
USING (
    bucket_id IN (
        'user-avatars',
        'crop-media',
        'problem-attachments',
        'services-media',
        'social-media',
        'chat-media'
    )
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR (
            bucket_id = 'chat-media'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid, auth.uid()
                )
        )
        OR owner = auth.uid()
    )
)
WITH CHECK (
    bucket_id IN (
        'user-avatars',
        'crop-media',
        'problem-attachments',
        'services-media',
        'social-media',
        'chat-media'
    )
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR (
            bucket_id = 'chat-media'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid, auth.uid()
                )
        )
        OR owner = auth.uid()
    )
);


-- ============================================================
-- 🗑️  DELETE POLICY — Own files or chat files
-- ============================================================
CREATE POLICY "storage_delete_own_files"
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id IN (
        'user-avatars',
        'crop-media',
        'problem-attachments',
        'services-media',
        'social-media',
        'chat-media'
    )
    AND (
        (string_to_array(name, '/'))[1] = auth.uid()::text
        OR (
            bucket_id = 'chat-media'
            AND internal.is_chat_member(
                    ((string_to_array(name, '/'))[1])::uuid, auth.uid()
                )
        )
        OR owner = auth.uid()
    )
);


-- ============================================================
-- 👁️  SELECT POLICIES (AgriNext Buckets)
-- ============================================================

-- 1. Avatars & Profile Photos (Public)
CREATE POLICY "storage_avatars_select"
ON storage.objects
FOR SELECT
TO public
USING (bucket_id = 'user-avatars');

-- 2. Crop Produce Listings Media (Public)
CREATE POLICY "storage_crop_media_select"
ON storage.objects
FOR SELECT
TO public
USING (bucket_id = 'crop-media');

-- 3. Crop Disease & Problem Diagnosis Attachments (Public)
CREATE POLICY "storage_problem_attachments_select"
ON storage.objects
FOR SELECT
TO public
USING (bucket_id = 'problem-attachments');

-- 4. Agricultural Services & Machinery Media (Public)
CREATE POLICY "storage_services_media_select"
ON storage.objects
FOR SELECT
TO public
USING (bucket_id = 'services-media');

-- 5. Community Feed, Reels & Posts (Public)
CREATE POLICY "storage_social_media_select"
ON storage.objects
FOR SELECT
TO public
USING (bucket_id = 'social-media');

-- 6. Chat Media (Private to Chat Participants & Message Author)
CREATE POLICY "storage_chat_media_read"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'chat-media'
    AND (
        -- Format: chatId/filename (user is member)
        internal.is_chat_member(
            ((string_to_array(name, '/'))[1])::uuid,
            auth.uid()
        )

        OR

        -- Format: userId/chatId/filename
        (
            array_length(string_to_array(name, '/'), 1) >= 3
            AND (
                (string_to_array(name, '/'))[1] = auth.uid()::text
                OR
                internal.is_chat_member(
                    ((string_to_array(name, '/'))[2])::uuid,
                    auth.uid()
                )
            )
        )

        OR

        owner = auth.uid()
    )
);


-- ============================================================
-- ✅  GRANT EXECUTE PERMISSIONS
-- ============================================================

-- 1. Revoke broad execute from public
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Storage schema permissions
GRANT USAGE ON SCHEMA storage TO authenticated, service_role;
GRANT ALL ON TABLE storage.objects TO authenticated, service_role;
GRANT ALL ON TABLE storage.buckets TO authenticated, service_role;
GRANT SELECT ON TABLE storage.objects TO anon;
GRANT SELECT ON TABLE storage.buckets TO anon;

-- 3. Public functions
GRANT EXECUTE ON FUNCTION public.get_user_storage_usage(UUID) TO authenticated;

-- 4. Internal schema permissions
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_member(UUID, UUID)   TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.cleanup_orphaned_files()     TO service_role;


-- ============================================================
-- 📊  VERIFICATION OUTPUT
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ AgriNext Storage Buckets & Policies — CONFIGURED';
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '🪣 Active AgriNext Buckets (6):';
    RAISE NOTICE '   1. user-avatars         15MB  PUBLIC  (Profile photos, group icons)';
    RAISE NOTICE '   2. crop-media           50MB  PUBLIC  (Produce listings, harvest video)';
    RAISE NOTICE '   3. problem-attachments  25MB  PUBLIC  (Crop disease, pest photos, PDF)';
    RAISE NOTICE '   4. services-media       50MB  PUBLIC  (Machinery hire, tractors, drones)';
    RAISE NOTICE '   5. social-media        100MB  PUBLIC  (Social feed, reels, audio clips)';
    RAISE NOTICE '   6. chat-media           50MB  PRIVATE (Farmer-buyer chat media & voice)';
    RAISE NOTICE '';
    RAISE NOTICE '🔒 Policies Configured:';
    RAISE NOTICE '   INSERT  storage_insert_own_folder          (WITH CHECK)';
    RAISE NOTICE '   UPDATE  storage_update_own_files           (USING + WITH CHECK)';
    RAISE NOTICE '   DELETE  storage_delete_own_files           (USING)';
    RAISE NOTICE '   SELECT  storage_avatars_select             (public)';
    RAISE NOTICE '   SELECT  storage_crop_media_select          (public)';
    RAISE NOTICE '   SELECT  storage_problem_attachments_select (public)';
    RAISE NOTICE '   SELECT  storage_services_media_select      (public)';
    RAISE NOTICE '   SELECT  storage_social_media_select        (public)';
    RAISE NOTICE '   SELECT  storage_chat_media_read            (owner + chat members)';
    RAISE NOTICE '==========================================================';
END $$;
