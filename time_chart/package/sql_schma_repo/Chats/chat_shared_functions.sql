-- ==============================================================================
-- 💬 CHATS MODULE SHARED FUNCTIONS
-- File: package/sql_schma_repo/Chats/chat_shared_functions.sql
-- Purpose: Centralizes all shared chat permission and membership checks.
-- Replaces duplicate definitions previously scattered across chats.sql,
-- chat_members.sql, chat_messages.sql, and storage_buckets_policies.sql.
-- ==============================================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ==============================================================================
-- 1. Check if user is the creator of the chat
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.is_chat_creator(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.chats
        WHERE id = p_chat_id
          AND created_by = p_user_id
    );
END;
$$;

ALTER FUNCTION internal.is_chat_creator(UUID, UUID) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_creator(UUID, UUID) TO postgres, service_role, authenticated;

-- ==============================================================================
-- 2. Check if user is an active member of the chat
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.is_chat_member(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id = p_chat_id
          AND user_id = p_user_id
          AND (is_active IS NOT FALSE)
          AND (is_blocked IS NULL OR is_blocked = false)
    );
END;
$$;

ALTER FUNCTION internal.is_chat_member(UUID, UUID) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_member(UUID, UUID) TO postgres, service_role, authenticated;

-- ==============================================================================
-- 3. Check if user is an admin or owner of the chat
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.is_chat_admin_or_owner(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM public.chats
        WHERE id = p_chat_id
          AND created_by = p_user_id
    ) OR EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id = p_chat_id
          AND user_id = p_user_id
          AND role IN ('owner', 'admin')
          AND is_active = true
          AND (is_blocked IS NULL OR is_blocked = false)
    );
END;
$$;

ALTER FUNCTION internal.is_chat_admin_or_owner(UUID, UUID) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_admin_or_owner(UUID, UUID) TO postgres, service_role, authenticated;

-- ==============================================================================
-- 4. Check if content (task, goal, diary, etc.) is shared in any chat user belongs to
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.is_shared_in_my_chats(
    content_id UUID, 
    content_type TEXT
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 
        FROM public.chat_messages cm
        JOIN public.chat_members cmem ON cmem.chat_id = cm.chat_id
        WHERE cmem.user_id = auth.uid()
          AND cmem.is_active = true
          AND (cmem.is_blocked IS NULL OR cmem.is_blocked = false)
          AND cm.shared_content_id = content_id
          AND cm.shared_content_type = content_type
          AND (cm.is_deleted IS NULL OR cm.is_deleted = false)
    );
END;
$$;

ALTER FUNCTION internal.is_shared_in_my_chats(UUID, TEXT) OWNER TO postgres;
GRANT EXECUTE ON FUNCTION internal.is_shared_in_my_chats(UUID, TEXT) TO postgres, service_role, authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ internal chat security helper functions ready';
    RAISE NOTICE '   - is_chat_creator, is_chat_member, is_chat_admin_or_owner, is_shared_in_my_chats';
END $$;
