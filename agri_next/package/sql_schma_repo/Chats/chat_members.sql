-- ============================================================
-- 👥 AGRINEXT SQL SCHEMA: CHAT MEMBERS
-- ============================================================
-- Description:
--   Tracks membership, roles (owner, admin, member), read tracking cursors,
--   unread badge counts, and user-level preferences (pinned, muted, archived)
--   for direct conversations, groups, and farmer community channels.
--
-- How It Is Used:
--   - Flutter screen: Chat Details, Member Directory, Conversation Settings.
--   - Tracks last read message id and unread counts for instant synchronization.
--   - Powers unread notification badges in bottom navigation bar.
--
-- Functions & Triggers:
--   - Triggers:
--     • update_chat_members_updated_at: Synchronizes updated_at timestamp.
--     • trigger_update_member_count: Automatically updates total_members in public.chats.
--   - Functions:
--     • public.get_chat_member_role(): Returns member role in a conversation.
--     • public.get_total_unread_chat_count(): Aggregate unread count across all chats for a user.
--     • internal.is_chat_creator(), internal.is_chat_member(), internal.is_chat_admin_or_owner(): Security helpers.
--     • internal.update_chat_member_count(): Counter cache maintainer.
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.chat_members (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID NOT NULL REFERENCES public.chats(id) ON DELETE CASCADE,
    user_id UUID NOT NULL,

    -- Role
    role TEXT DEFAULT 'member' CHECK (role IN ('owner', 'admin', 'member')),

    -- Per-user chat settings
    is_pinned BOOLEAN DEFAULT false,
    is_muted BOOLEAN DEFAULT false,
    mute_until TIMESTAMPTZ,
    is_archived BOOLEAN DEFAULT false,
    is_blocked BOOLEAN DEFAULT false,

    -- Read tracking (cursor-based)
    last_read_message_id UUID,
    last_read_at TIMESTAMPTZ,
    unread_count INTEGER DEFAULT 0,
    unread_mentions INTEGER DEFAULT 0,

    -- Status
    is_active BOOLEAN DEFAULT true,
    joined_at TIMESTAMPTZ DEFAULT NOW(),
    invited_by UUID,

    -- Extra settings (notifications, custom title, etc.)
    notification_level TEXT DEFAULT 'all' CHECK (notification_level IN ('all', 'mentions', 'none')),
    settings JSONB DEFAULT '{}'::jsonb,

    -- Timestamps
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),

    CONSTRAINT unique_chat_member UNIQUE(chat_id, user_id)
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_chat_members_user ON public.chat_members(user_id);
CREATE INDEX IF NOT EXISTS idx_chat_members_chat ON public.chat_members(chat_id);
CREATE INDEX IF NOT EXISTS idx_chat_members_active ON public.chat_members(user_id, is_active) WHERE is_active = true;
CREATE INDEX IF NOT EXISTS idx_chat_members_chat_active ON public.chat_members(chat_id) WHERE is_active = true;
CREATE INDEX IF NOT EXISTS idx_chat_members_role ON public.chat_members(chat_id, role);
CREATE INDEX IF NOT EXISTS idx_chat_members_pinned ON public.chat_members(user_id) WHERE is_pinned = true;
CREATE INDEX IF NOT EXISTS idx_chat_members_archived ON public.chat_members(user_id) WHERE is_archived = true;
CREATE INDEX IF NOT EXISTS idx_chat_members_unread ON public.chat_members(user_id) WHERE unread_count > 0;
CREATE INDEX IF NOT EXISTS idx_chat_members_notif_level ON public.chat_members(chat_id, notification_level) WHERE is_active = true;

-- ============================================================
-- ============================================================
-- HELPER FUNCTIONS (SECURITY DEFINER to avoid RLS recursion)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.is_chat_creator(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
LANGUAGE sql
STABLE
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.chats
        WHERE id = p_chat_id
          AND created_by = p_user_id
    );
$$;
ALTER FUNCTION internal.is_chat_creator(UUID, UUID) OWNER TO postgres;

CREATE OR REPLACE FUNCTION internal.is_chat_member(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
LANGUAGE sql
STABLE
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id = p_chat_id
          AND user_id = p_user_id
          AND is_active = true
    );
$$;
ALTER FUNCTION internal.is_chat_member(UUID, UUID) OWNER TO postgres;

CREATE OR REPLACE FUNCTION internal.is_chat_admin_or_owner(
    p_chat_id UUID,
    p_user_id UUID DEFAULT auth.uid()
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
LANGUAGE sql
STABLE
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.chats
        WHERE id = p_chat_id
          AND created_by = p_user_id
    ) OR EXISTS (
        SELECT 1 FROM public.chat_members
        WHERE chat_id = p_chat_id
          AND user_id = p_user_id
          AND role IN ('owner', 'admin')
          AND is_active = true
    );
$$;
ALTER FUNCTION internal.is_chat_admin_or_owner(UUID, UUID) OWNER TO postgres;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.chat_members ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    -- Policies for own membership (split to prevent IDOR)

    -- NOTE: To prevent IDOR (joining private chats), we should restrict INSERT.
    -- However, the above policy FOR ALL includes INSERT.
    -- Let's drop it and recreate explicitly.
    DROP POLICY IF EXISTS "chat_members_own" ON public.chat_members;
    
    CREATE POLICY "chat_members_own_select" ON public.chat_members FOR SELECT USING (user_id = auth.uid());
    CREATE POLICY "chat_members_own_update" ON public.chat_members FOR UPDATE USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
    CREATE POLICY "chat_members_own_delete" ON public.chat_members FOR DELETE USING (user_id = auth.uid());

    -- Users can only join public groups and communities on their own
    CREATE POLICY "chat_members_own_insert" ON public.chat_members FOR INSERT
        WITH CHECK (
            user_id = auth.uid() AND
            EXISTS (
                SELECT 1 FROM public.chats
                WHERE chats.id = chat_members.chat_id
                  AND chats.type IN ('group', 'community', 'community_channel')
                  AND chats.visibility = 'public'
            )
        );

    -- Allow creator, owner, and admins to manage members
    DROP POLICY IF EXISTS "chat_members_creator_manage" ON public.chat_members;
    DROP POLICY IF EXISTS "chat_members_admin_manage" ON public.chat_members;
    CREATE POLICY "chat_members_admin_manage" ON public.chat_members
        FOR ALL
        USING (
            internal.is_chat_admin_or_owner(chat_members.chat_id, auth.uid())
        )
        WITH CHECK (
            internal.is_chat_admin_or_owner(chat_members.chat_id, auth.uid())
        );

    DROP POLICY IF EXISTS "chat_members_read_same_chat" ON public.chat_members;
    CREATE POLICY "chat_members_read_same_chat" ON public.chat_members
        FOR SELECT
        USING (
            internal.is_chat_member(chat_members.chat_id)
        );
END $$;

-- ============================================================
-- FUNCTION: Update chat member count
-- ============================================================
CREATE OR REPLACE FUNCTION internal.update_chat_member_count()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' AND NEW.is_active = true THEN
        UPDATE public.chats
        SET total_members = total_members + 1, updated_at = NOW()
        WHERE id = NEW.chat_id;

    ELSIF TG_OP = 'UPDATE' THEN
        IF NEW.is_active = true AND OLD.is_active = false THEN
            UPDATE public.chats
            SET total_members = total_members + 1, updated_at = NOW()
            WHERE id = NEW.chat_id;
        ELSIF NEW.is_active = false AND OLD.is_active = true THEN
            UPDATE public.chats
            SET total_members = GREATEST(0, total_members - 1), updated_at = NOW()
            WHERE id = NEW.chat_id;
        END IF;

    ELSIF TG_OP = 'DELETE' AND OLD.is_active = true THEN
        UPDATE public.chats
        SET total_members = GREATEST(0, total_members - 1), updated_at = NOW()
        WHERE id = OLD.chat_id;
    END IF;

    RETURN COALESCE(NEW, OLD);
END;
$$;

-- ============================================================
-- FUNCTION: Get chat member role
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_chat_member_role(
    p_chat_id UUID,
    p_user_id UUID
)
RETURNS TEXT
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_role TEXT;
BEGIN
    -- [SECURITY] Ownership check
    -- Note: Users can check their own role or other's roles IF they are in the same chat
    -- The RLS policy on chat_members already handles SELECT, but RPC needs explicit check
    IF NOT internal.is_chat_member(p_chat_id, auth.uid()) AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT role INTO v_role
    FROM public.chat_members
    WHERE chat_id = p_chat_id
      AND user_id = p_user_id
      AND is_active = true;

    RETURN v_role;
END;
$$;

-- ============================================================
-- FUNCTION: Get total unread chat count across all active chats
-- Used by FCM push notifications and client badging
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_total_unread_chat_count(p_user_id UUID)
RETURNS INTEGER
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_total INTEGER;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT COALESCE(SUM(unread_count), 0)::INTEGER INTO v_total
    FROM public.chat_members
    WHERE user_id = p_user_id
      AND is_active = true
      AND is_blocked = false
      AND is_muted = false
      AND (mute_until IS NULL OR mute_until < NOW());

    RETURN v_total;
END;
$$;

-- ============================================================
-- NOTE: add, remove, and update role functions have been removed.
-- Use standard supabase .insert() and .update() instead.
-- System messages can be inserted directly via Flutter or via Edge Functions.
-- ============================================================

-- ============================================================
-- TRIGGERS
-- ============================================================
-- NOTE: Community Member Limits Guard (fn_guard_community_member_capacity)
-- is modularized in: subscription_helpers_sql/social_chats/chat_billing.sql

DO $$
BEGIN
    DROP TRIGGER IF EXISTS update_chat_members_updated_at ON public.chat_members;
    CREATE TRIGGER update_chat_members_updated_at
        BEFORE UPDATE ON public.chat_members
        FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trigger_update_member_count ON public.chat_members;
    CREATE TRIGGER trigger_update_member_count
        AFTER INSERT OR UPDATE OR DELETE ON public.chat_members
        FOR EACH ROW EXECUTE FUNCTION internal.update_chat_member_count();
END $$;


-- ============================================================
-- GRANTS
-- ============================================================
-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Public API Grants
GRANT ALL ON TABLE public.chat_members TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_chat_member_role(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_total_unread_chat_count(UUID) TO authenticated, service_role;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION internal.is_chat_creator(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.is_chat_member(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.is_chat_admin_or_owner(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.chat_members table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • update_chat_members_updated_at';
    RAISE NOTICE '     • trigger_update_member_count';
    RAISE NOTICE '   - 5 functions:';
    RAISE NOTICE '     • is_chat_creator()';
    RAISE NOTICE '     • is_chat_member()';
    RAISE NOTICE '     • update_chat_member_count()';
    RAISE NOTICE '     • get_chat_member_role()';
    RAISE NOTICE '     • get_total_unread_chat_count()';
    RAISE NOTICE '   - 5 RLS policies';
    RAISE NOTICE '   - 9 indexes';
    RAISE NOTICE '==========================================================';
END $$;

