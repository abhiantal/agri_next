-- ============================================================
-- FILE: package/sql_schma_repo/StudyBook/study_notes.sql
-- PURPOSE: Supabase PostgreSQL Schema for Unified Academic & General Notes
-- MODULE: StudyBook Academic Learning System & Notebook Shared Engine
-- TABLE: public.study_notes (formerly cyber_notes)
-- ============================================================

-- ============================================================
-- TABLE: study_notes (Safe migration from cyber_notes if existing)
-- ============================================================
DO $$
BEGIN
    -- 1. If cyber_notes exists and study_notes doesn't, rename it
    IF EXISTS (
        SELECT 1 FROM information_schema.tables 
        WHERE table_schema = 'public' AND table_name = 'cyber_notes'
    ) AND NOT EXISTS (
        SELECT 1 FROM information_schema.tables 
        WHERE table_schema = 'public' AND table_name = 'study_notes'
    ) THEN
        ALTER TABLE public.cyber_notes RENAME TO study_notes;
    END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.study_notes (
    id                UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id           UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title             TEXT        NOT NULL DEFAULT '',
    content           TEXT        NOT NULL DEFAULT '',
    color_hex         TEXT        NOT NULL DEFAULT '#0F172A',
    is_pinned         BOOLEAN     NOT NULL DEFAULT false,
    tags              TEXT[]      NOT NULL DEFAULT '{}',
    checklist         JSONB       NOT NULL DEFAULT '[]'::jsonb,
    
    -- 📁 Unified Media Array: Stores ALL attachments (images, diagrams, lecture audios, voice notes & videos)
    media_urls        TEXT[]      NOT NULL DEFAULT '{}',
    
    -- Academic StudyBook Extensions (NULL/default for general Notebook notes)
    subject_id        UUID        REFERENCES public.study_subjects(id) ON DELETE SET NULL,
    chapter_title     TEXT        NOT NULL DEFAULT '',
    topic_title       TEXT        NOT NULL DEFAULT '',
    note_type         TEXT        NOT NULL DEFAULT 'general', -- 'general', 'academic', 'clinical', 'formula', 'legal_brief', 'summary'
    document_url      TEXT,                                   -- Attached PDF textbook / slides / syllabus document
    annotations       JSONB       NOT NULL DEFAULT '[]'::jsonb, -- PDF page highlights, coordinates, sticky notes
    linked_task_id    UUID,                                   -- Connected DayTask or WeeklyTask ID
    academic_meta     JSONB       NOT NULL DEFAULT '{}'::jsonb, -- High-yield callouts, exam weightage, mnemonics
    
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Ensure academic extension columns exist if table was renamed from cyber_notes
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS media_urls TEXT[] NOT NULL DEFAULT '{}';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS subject_id UUID REFERENCES public.study_subjects(id) ON DELETE SET NULL;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS chapter_title TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS topic_title TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS note_type TEXT NOT NULL DEFAULT 'general';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS document_url TEXT;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS annotations JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS linked_task_id UUID;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS academic_meta JSONB NOT NULL DEFAULT '{}'::jsonb;

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_study_notes_user_updated ON public.study_notes (user_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_study_notes_pinned ON public.study_notes (user_id, is_pinned);
CREATE INDEX IF NOT EXISTS idx_study_notes_tags ON public.study_notes USING GIN (tags);
CREATE INDEX IF NOT EXISTS idx_study_notes_subject ON public.study_notes (user_id, subject_id);
CREATE INDEX IF NOT EXISTS idx_study_notes_type ON public.study_notes (user_id, note_type);
CREATE INDEX IF NOT EXISTS idx_study_notes_task ON public.study_notes (user_id, linked_task_id);

-- ============================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.study_notes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own cyber notes" ON public.study_notes;
DROP POLICY IF EXISTS "Users can insert their own cyber notes" ON public.study_notes;
DROP POLICY IF EXISTS "Users can update their own cyber notes" ON public.study_notes;
DROP POLICY IF EXISTS "Users can delete their own cyber notes" ON public.study_notes;

DROP POLICY IF EXISTS "Users can view their own study notes" ON public.study_notes;
CREATE POLICY "Users can view their own study notes"
    ON public.study_notes
    FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own study notes" ON public.study_notes;
CREATE POLICY "Users can insert their own study notes"
    ON public.study_notes
    FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own study notes" ON public.study_notes;
CREATE POLICY "Users can update their own study notes"
    ON public.study_notes
    FOR UPDATE
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own study notes" ON public.study_notes;
CREATE POLICY "Users can delete their own study notes"
    ON public.study_notes
    FOR DELETE
    USING (auth.uid() = user_id);

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON public.study_notes TO authenticated;
GRANT ALL ON public.study_notes TO service_role;
GRANT SELECT ON public.study_notes TO anon;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.tables
        WHERE table_schema = 'public' AND table_name = 'study_notes'
    ) THEN
        RAISE NOTICE 'SUCCESS: study_notes table verified with StudyBook extensions in StudyBook module.';
    ELSE
        RAISE EXCEPTION 'FAILURE: study_notes table was not created.';
    END IF;
END $$;
