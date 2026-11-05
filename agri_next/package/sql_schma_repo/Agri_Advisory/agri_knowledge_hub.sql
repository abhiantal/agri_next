-- ============================================================
-- 📚 AGRINEXT SQL SCHEMA: SCIENTIFIC KNOWLEDGE HUB & CROP GUIDES
-- ============================================================
-- Description:
--   Repository of agronomy guides, crop cultivation lifecycle steps,
--   pest & disease identification, organic remedies, and video tutorials.
--
-- How It Is Used:
--   - Flutter screen: Knowledge Hub / Crop Encyclopedia / Best Practices.
--   - Readily readable by all authenticated and guest farmers.
--   - Curated by AgriNext scientific agronomists and verified team members.
--   - Used as reference ground truth for AgroMitra AI contextual prompts.
--
-- Structure:
--   - Table: public.agri_knowledge_hub
--   - Triggers: trigger_agri_knowledge_hub_updated_at
--   - Functions: update_updated_at_column()
--   - RLS: Public read-only; admin/service_role write.
-- ============================================================

-- ============================================================
-- 1. HELPER TRIGGER FUNCTION
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- 2. TABLE DEFINITION
-- ============================================================
CREATE TABLE IF NOT EXISTS public.agri_knowledge_hub (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title TEXT NOT NULL,
    category TEXT NOT NULL DEFAULT 'Crop',
    crop_name TEXT NOT NULL,
    scientific_name TEXT DEFAULT '',
    overview TEXT DEFAULT '',
    cultivation_guide TEXT NOT NULL DEFAULT '',
    benefits TEXT[] DEFAULT '{}',
    precautions TEXT[] DEFAULT '{}',
    common_problems TEXT[] DEFAULT '{}',
    organic_solutions TEXT[] DEFAULT '{}',
    video_url TEXT,
    thumbnail_url TEXT,
    author_name TEXT DEFAULT 'AgriNext Scientific Team',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- 3. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_knowledge_crop_name ON public.agri_knowledge_hub(crop_name);
CREATE INDEX IF NOT EXISTS idx_knowledge_category ON public.agri_knowledge_hub(category);
CREATE INDEX IF NOT EXISTS idx_knowledge_created_at ON public.agri_knowledge_hub(created_at DESC);

-- ============================================================
-- 4. TRIGGERS
-- ============================================================
DROP TRIGGER IF EXISTS trigger_agri_knowledge_hub_updated_at ON public.agri_knowledge_hub;
CREATE TRIGGER trigger_agri_knowledge_hub_updated_at
    BEFORE UPDATE ON public.agri_knowledge_hub
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ============================================================
-- 5. ROW LEVEL SECURITY (RLS) POLICIES
-- ============================================================
ALTER TABLE public.agri_knowledge_hub ENABLE ROW LEVEL SECURITY;

-- Anyone can read knowledge base articles
DROP POLICY IF EXISTS "Anyone can read knowledge base articles" ON public.agri_knowledge_hub;
CREATE POLICY "Anyone can read knowledge base articles"
    ON public.agri_knowledge_hub FOR SELECT
    TO anon, authenticated
    USING (true);

-- Admin / service_role can manage knowledge base articles
DROP POLICY IF EXISTS "Service role can manage knowledge base articles" ON public.agri_knowledge_hub;
CREATE POLICY "Service role can manage knowledge base articles"
    ON public.agri_knowledge_hub FOR ALL
    TO service_role
    USING (true)
    WITH CHECK (true);

-- ============================================================
-- 6. PERMISSIONS & GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT SELECT ON TABLE public.agri_knowledge_hub TO anon, authenticated;
GRANT ALL ON TABLE public.agri_knowledge_hub TO service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.agri_knowledge_hub table ready';
    RAISE NOTICE '   - 1 trigger: trigger_agri_knowledge_hub_updated_at';
    RAISE NOTICE '   - 1 function: update_updated_at_column()';
    RAISE NOTICE '   - 2 RLS policies (select, service_role manage)';
    RAISE NOTICE '   - 3 indexes (crop_name, category, created_at)';
    RAISE NOTICE '==========================================================';
END $$;
