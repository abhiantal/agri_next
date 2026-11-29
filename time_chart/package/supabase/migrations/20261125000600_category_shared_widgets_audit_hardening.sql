-- ============================================================================
-- Migration: Category & Shared Widgets Audit Hardening (Additive / Idempotent)
-- Date: 2026-11-25
-- Purpose:
--   1. Add hot active-global index idx_categories_for_global_active on public.categories.
--   2. Re-apply hardened RLS policies cleanly (with is_active check on globals and TO authenticated).
--   3. Harden public.get_categories_for_type(TEXT, UUID) with COALESCE(p_user_id, auth.uid())
--      and non-null boolean is_user_owned.
--   4. Replace overly broad GRANT ALL ON TABLE public.categories with least-privilege CRUD grants.
-- ============================================================================

CREATE INDEX IF NOT EXISTS idx_categories_for_global_active
    ON public.categories(category_for, is_global, sort_order)
    WHERE is_active = TRUE;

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
SET search_path = public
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

DROP TRIGGER IF EXISTS update_categories_updated_at ON public.categories;
CREATE TRIGGER update_categories_updated_at
    BEFORE UPDATE ON public.categories
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

REVOKE EXECUTE ON FUNCTION public.get_categories_for_type(TEXT, UUID) FROM PUBLIC;
REVOKE ALL ON TABLE public.categories FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.categories TO authenticated;
GRANT ALL ON TABLE public.categories TO service_role;
GRANT EXECUTE ON FUNCTION public.get_categories_for_type(TEXT, UUID) TO authenticated, service_role;
