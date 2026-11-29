-- ============================================================
-- FILE: package/sql_schma_repo/StudyBook/study_notes.sql
-- PURPOSE: Supabase PostgreSQL Schema for Unified Academic & General Notes
-- MODULE: StudyBook Academic Learning System & Notebook Shared Engine
-- TABLE: public.study_notes (formerly cyber_notes)
-- ============================================================

CREATE TABLE IF NOT EXISTS public.study_notes (
    id                UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id           UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title             TEXT        NOT NULL DEFAULT '',
    content           TEXT        NOT NULL DEFAULT '',
    color_hex         TEXT        NOT NULL DEFAULT '#0F172A',
    is_pinned         BOOLEAN     NOT NULL DEFAULT false,
    tags              TEXT[]      NOT NULL DEFAULT '{}',
    checklist         JSONB       NOT NULL DEFAULT '[]'::jsonb,
    
    -- 📁 Unified Media Array: Stores compiled canvas snapshot, audio memos, or single document proof
    -- (For canvas notes, holds solely the compiled snapshot rather than individual placed visual assets)
    media_urls        TEXT[]      NOT NULL DEFAULT '{}',
    
    -- Academic StudyBook Extensions (NULL/default for general Notebook notes)
    subject_id        UUID        REFERENCES public.study_subjects(id) ON DELETE SET NULL,
    chapter_title     TEXT        NOT NULL DEFAULT '',
    topic_title       TEXT        NOT NULL DEFAULT '',
    note_type         TEXT        NOT NULL DEFAULT 'general', -- 'general', 'academic', 'canvas', 'clinical', 'formula', 'legal_brief', 'summary'
    document_url      TEXT,                                   -- Attached PDF textbook / slides / syllabus document
    annotations       JSONB       NOT NULL DEFAULT '[]'::jsonb, -- PDF page highlights, coordinates, sticky notes
    linked_task_id    UUID,                                   -- Connected DayTask or WeeklyTask ID
    academic_meta     JSONB       NOT NULL DEFAULT '{}'::jsonb, -- High-yield callouts, exam weightage, mnemonics
    
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Ensure legacy/partial deployments (e.g. cyber_notes upgrades) converge all columns before indexes/policies
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS title TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS content TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS color_hex TEXT NOT NULL DEFAULT '#0F172A';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS is_pinned BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS tags TEXT[] NOT NULL DEFAULT '{}';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS checklist JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS media_urls TEXT[] NOT NULL DEFAULT '{}';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS subject_id UUID REFERENCES public.study_subjects(id) ON DELETE SET NULL;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS chapter_title TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS topic_title TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS note_type TEXT NOT NULL DEFAULT 'general';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS document_url TEXT;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS annotations JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS linked_task_id UUID;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS academic_meta JSONB NOT NULL DEFAULT '{}'::jsonb;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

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
    TO authenticated
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own study notes" ON public.study_notes;
CREATE POLICY "Users can insert their own study notes"
    ON public.study_notes
    FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() = user_id
        AND (
            subject_id IS NULL
            OR EXISTS (
                SELECT 1
                FROM public.study_subjects s
                WHERE s.id = study_notes.subject_id
                  AND s.user_id = auth.uid()
            )
        )
    );

DROP POLICY IF EXISTS "Users can update their own study notes" ON public.study_notes;
CREATE POLICY "Users can update their own study notes"
    ON public.study_notes
    FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (
        auth.uid() = user_id
        AND (
            subject_id IS NULL
            OR EXISTS (
                SELECT 1
                FROM public.study_subjects s
                WHERE s.id = study_notes.subject_id
                  AND s.user_id = auth.uid()
            )
        )
    );

DROP POLICY IF EXISTS "Users can delete their own study notes" ON public.study_notes;
CREATE POLICY "Users can delete their own study notes"
    ON public.study_notes
    FOR DELETE
    TO authenticated
    USING (auth.uid() = user_id);

-- ============================================================
-- GRANTS (Least Privilege — NO anon access)
-- ============================================================
REVOKE ALL ON public.study_notes FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.study_notes TO authenticated;
GRANT ALL ON public.study_notes TO service_role;

-- ============================================================
-- AUTO-UPDATE TIMESTAMP TRIGGER
-- ============================================================
CREATE OR REPLACE FUNCTION public.handle_study_notes_updated_at()
RETURNS TRIGGER
SECURITY INVOKER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_study_notes_updated_at ON public.study_notes;
CREATE TRIGGER trg_study_notes_updated_at
    BEFORE UPDATE ON public.study_notes
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_study_notes_updated_at();

-- ============================================================
-- STORAGE CLEANUP ON NOTE DELETE
-- Automatically purges associated cloud media files in 'notes-media' bucket
-- ============================================================
CREATE OR REPLACE FUNCTION public.handle_delete_study_note_media()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = storage, public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    DELETE FROM storage.objects
    WHERE bucket_id = 'notes-media'
      AND (
          name LIKE OLD.user_id::text || '/' || OLD.id::text || '/%'
          OR (
              owner = OLD.user_id
              AND name LIKE OLD.user_id::text || '/%' || OLD.id::text || '%'
          )
      );
    RETURN OLD;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.handle_delete_study_note_media() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_delete_study_note_media ON public.study_notes;
CREATE TRIGGER trg_delete_study_note_media
    AFTER DELETE ON public.study_notes
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_delete_study_note_media();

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
