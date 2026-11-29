-- ============================================================
-- FILE: package/sql_schma_repo/Posts/post_reposts.sql
-- PURPOSE: Supabase PostgreSQL Schema for Post Reposts (Twitter / X & Threads Replacement)
-- ============================================================

-- ============================================================
-- TABLE: post_reposts
-- ============================================================
CREATE TABLE IF NOT EXISTS public.post_reposts (
    id                UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id           UUID        NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    post_id           UUID        NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
    quote             TEXT,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT unique_user_post_repost UNIQUE (user_id, post_id)
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_post_reposts_post ON public.post_reposts (post_id);
CREATE INDEX IF NOT EXISTS idx_post_reposts_user ON public.post_reposts (user_id, created_at DESC);

-- ============================================================
-- TRIGGER FUNCTION: Update reposts_count on posts table
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_update_post_reposts_count()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE public.posts
        SET reposts_count = COALESCE(reposts_count, 0) + 1
        WHERE id = NEW.post_id;
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        UPDATE public.posts
        SET reposts_count = GREATEST(COALESCE(reposts_count, 0) - 1, 0)
        WHERE id = OLD.post_id;
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$;

-- ============================================================
-- TRIGGER
-- ============================================================
DROP TRIGGER IF EXISTS trg_update_post_reposts_count ON public.post_reposts;
CREATE TRIGGER trg_update_post_reposts_count
    AFTER INSERT OR DELETE ON public.post_reposts
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_update_post_reposts_count();

-- ============================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.post_reposts ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Anyone can view reposts" ON public.post_reposts;

CREATE POLICY "Anyone can view reposts"
    ON public.post_reposts
    FOR SELECT
    USING (true);
DROP POLICY IF EXISTS "Authenticated users can repost" ON public.post_reposts;

CREATE POLICY "Authenticated users can repost"
    ON public.post_reposts
    FOR INSERT
    WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can update their own repost" ON public.post_reposts;

CREATE POLICY "Users can update their own repost"
    ON public.post_reposts
    FOR UPDATE
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can remove their own repost" ON public.post_reposts;

CREATE POLICY "Users can remove their own repost"
    ON public.post_reposts
    FOR DELETE
    USING (auth.uid() = user_id);

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE ALL ON public.post_reposts FROM PUBLIC;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.post_reposts TO authenticated;
GRANT ALL ON public.post_reposts TO service_role;
GRANT SELECT ON public.post_reposts TO anon;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.tables
        WHERE table_schema = 'public' AND table_name = 'post_reposts'
    ) THEN
        RAISE NOTICE 'SUCCESS: post_reposts table verified.';
    ELSE
        RAISE EXCEPTION 'FAILURE: post_reposts table was not created.';
    END IF;
END $$;
