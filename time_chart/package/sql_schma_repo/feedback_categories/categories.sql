-- ============================================================
-- 📁 FILE 01: CATEGORIES TABLE
-- Purpose : Stores global system categories and user custom categories
--           for long_goal, bucket, day_task, weekly_task, and community.
-- RLS     : Owners can CRUD their own non-global rows; all authenticated
--           users can read active global categories.
-- RPCs    : public.get_categories_for_type(TEXT, UUID)
-- Triggers: update_categories_updated_at (updated_at auto-touch)
-- ============================================================

-- ============================================================
-- CORE UTILITIES
-- ============================================================
-- Note: update_updated_at_column() trigger function is centrally defined in Data/global_shared_functions.sql

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.categories (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    category_for TEXT NOT NULL CHECK (category_for IN ('long_goal', 'bucket', 'day_task', 'weekly_task', 'community')),
    category_type TEXT NOT NULL,
    sub_types JSONB DEFAULT '{"items": []}'::jsonb,
    description TEXT,
    color TEXT DEFAULT '#6366f1',
    icon TEXT DEFAULT '📁',
    is_global BOOLEAN DEFAULT FALSE,
    is_active BOOLEAN DEFAULT TRUE,
    sort_order INTEGER DEFAULT 0,
    metadata JSONB DEFAULT '{}',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_categories_user_id ON public.categories(user_id);
CREATE INDEX IF NOT EXISTS idx_categories_global ON public.categories(is_global) WHERE is_global = TRUE;
CREATE INDEX IF NOT EXISTS idx_categories_type ON public.categories(category_for, category_type);
CREATE INDEX IF NOT EXISTS idx_categories_active ON public.categories(is_active) WHERE is_active = TRUE;
CREATE INDEX IF NOT EXISTS idx_categories_user_for ON public.categories(user_id, category_for);
CREATE INDEX IF NOT EXISTS idx_categories_for_global_active ON public.categories(category_for, is_global, sort_order) WHERE is_active = TRUE;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "categories_select_global_own" ON public.categories;
CREATE POLICY "categories_select_global_own" ON public.categories
    FOR SELECT TO authenticated
    USING ((is_global = TRUE AND is_active = TRUE) OR auth.uid() = user_id);

DROP POLICY IF EXISTS "categories_insert_own" ON public.categories;
CREATE POLICY "categories_insert_own" ON public.categories
    FOR INSERT TO authenticated
    WITH CHECK (auth.uid() = user_id AND is_global = FALSE);

DROP POLICY IF EXISTS "categories_update_own" ON public.categories;
CREATE POLICY "categories_update_own" ON public.categories
    FOR UPDATE TO authenticated
    USING (auth.uid() = user_id AND is_global = FALSE)
    WITH CHECK (auth.uid() = user_id AND is_global = FALSE);

DROP POLICY IF EXISTS "categories_delete_own" ON public.categories;
CREATE POLICY "categories_delete_own" ON public.categories
    FOR DELETE TO authenticated
    USING (auth.uid() = user_id AND is_global = FALSE);

-- ============================================================
-- FUNCTION: Get categories for type
-- Purpose     : Returns active global + user-owned categories for a domain.
-- Params      : p_category_for (TEXT), p_user_id (UUID, defaults to auth.uid())
-- Returns     : Table of matching categories ordered by global/sort/name.
-- Side effects: None (STABLE read-only query).
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_categories_for_type(
    p_category_for TEXT,
    p_user_id UUID DEFAULT NULL
)
RETURNS TABLE (
    id UUID,
    category_type TEXT,
    sub_types JSONB,
    description TEXT,
    color TEXT,
    icon TEXT,
    is_global BOOLEAN,
    is_user_owned BOOLEAN
)
STABLE
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_uid UUID := COALESCE(p_user_id, auth.uid());
BEGIN
    RETURN QUERY
    SELECT
        c.id,
        c.category_type,
        c.sub_types,
        c.description,
        c.color,
        c.icon,
        c.is_global,
        COALESCE(c.user_id = v_uid, FALSE) AS is_user_owned
    FROM public.categories c
    WHERE c.category_for = p_category_for
      AND c.is_active = TRUE
      AND (c.is_global = TRUE OR (v_uid IS NOT NULL AND c.user_id = v_uid))
    ORDER BY c.is_global DESC, c.sort_order ASC, c.category_type ASC;
END;
$$;

-- ============================================================
-- TRIGGER: Updated at
-- ============================================================
DROP TRIGGER IF EXISTS update_categories_updated_at ON public.categories;
CREATE TRIGGER update_categories_updated_at
    BEFORE UPDATE ON public.categories
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE EXECUTE ON FUNCTION public.get_categories_for_type(TEXT, UUID) FROM PUBLIC;
REVOKE ALL ON TABLE public.categories FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.categories TO authenticated;
GRANT ALL ON TABLE public.categories TO service_role;
GRANT EXECUTE ON FUNCTION public.get_categories_for_type(TEXT, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.categories table ready';
    RAISE NOTICE '   - 1 trigger: update_categories_updated_at';
    RAISE NOTICE '   - 1 function: get_categories_for_type()';
    RAISE NOTICE '   - 4 RLS policies';
    RAISE NOTICE '   - 6 indexes';
END $$;