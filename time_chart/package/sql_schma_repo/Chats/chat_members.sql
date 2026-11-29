-- ============================================================
-- 📁 FILE 21: CHAT MEMBERS TABLE
-- Participants, roles, read tracking, per-user settings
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
-- HELPER FUNCTIONS
-- Note: internal.is_chat_creator(), internal.is_chat_member(), and internal.is_chat_admin_or_owner()
-- are centrally defined in Chats/chat_shared_functions.sql
-- ============================================================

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
    DROP POLICY IF EXISTS "chat_members_own_select" ON public.chat_members;
    DROP POLICY IF EXISTS "chat_members_own_update" ON public.chat_members;
    DROP POLICY IF EXISTS "chat_members_own_delete" ON public.chat_members;
    DROP POLICY IF EXISTS "chat_members_own_insert" ON public.chat_members;
    
    CREATE POLICY "chat_members_own_select" ON public.chat_members FOR SELECT USING (user_id = auth.uid());
    CREATE POLICY "chat_members_own_update" ON public.chat_members FOR UPDATE USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
    CREATE POLICY "chat_members_own_delete" ON public.chat_members FOR DELETE USING (user_id = auth.uid());

    -- Users can only join public groups and communities as standard non-blocked active members
    CREATE POLICY "chat_members_own_insert" ON public.chat_members FOR INSERT
        WITH CHECK (
            user_id = auth.uid() AND
            role = 'member' AND
            is_active = true AND
            is_blocked = false AND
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
SET search_path = public, internal, pg_temp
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
SET search_path = public, internal, pg_temp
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
SET search_path = public, internal, pg_temp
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

-- ============================================================
-- TRIGGER GUARD: Prevent member self-promotion / self-unban
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_chat_member_update()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NULL OR auth.role() = 'service_role' THEN
        RETURN NEW;
    END IF;

    -- Immutable identity keys
    IF NEW.chat_id IS DISTINCT FROM OLD.chat_id OR NEW.user_id IS DISTINCT FROM OLD.user_id THEN
        RAISE EXCEPTION 'Unauthorized: Cannot reassign chat member identity';
    END IF;

    -- Admins/owners may manage roles, moderation, and active state
    IF internal.is_chat_admin_or_owner(OLD.chat_id, auth.uid()) THEN
        RETURN NEW;
    END IF;

    -- Non-admin members cannot alter role, block status, or unban themselves
    IF NEW.role IS DISTINCT FROM OLD.role THEN
        RAISE EXCEPTION 'Unauthorized: Only chat admins or owners can change member roles';
    END IF;
    IF NEW.is_blocked IS DISTINCT FROM OLD.is_blocked THEN
        RAISE EXCEPTION 'Unauthorized: Only chat admins or owners can modify block status';
    END IF;
    IF OLD.is_blocked = true AND NEW.is_active = true AND OLD.is_active = false THEN
        RAISE EXCEPTION 'Unauthorized: Blocked users cannot reactivate membership';
    END IF;

    RETURN NEW;
END;
$$;

DO $$
BEGIN
    DROP TRIGGER IF EXISTS update_chat_members_updated_at ON public.chat_members;
    CREATE TRIGGER update_chat_members_updated_at
        BEFORE UPDATE ON public.chat_members
        FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

    DROP TRIGGER IF EXISTS trg_guard_chat_member_update ON public.chat_members;
    CREATE TRIGGER trg_guard_chat_member_update
        BEFORE UPDATE ON public.chat_members
        FOR EACH ROW EXECUTE FUNCTION internal.fn_guard_chat_member_update();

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
END $$;

