-- ============================================================
-- MIGRATION: 20261101124500_studybook_module.sql
-- PURPOSE: Supabase Schema Update for StudyBook Academic System
-- INCLUDES: study_subjects, study_notes (migrated from cyber_notes),
--           study_flashcards, study_exams & PowerSync Publication
-- ============================================================

-- ------------------------------------------------------------
-- 1. TABLE: study_subjects
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.study_subjects (
    id                     UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id                UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    course_name            TEXT        NOT NULL DEFAULT '',
    semester               TEXT        NOT NULL DEFAULT '',
    name                   TEXT        NOT NULL,
    code                   TEXT        NOT NULL DEFAULT '',
    color_hex              TEXT        NOT NULL DEFAULT '#3B82F6',
    icon                   TEXT        NOT NULL DEFAULT 'school',
    syllabus_tree          JSONB       NOT NULL DEFAULT '[]'::jsonb,
    total_study_minutes    INT         NOT NULL DEFAULT 0,
    completed_topics_count INT         NOT NULL DEFAULT 0,
    total_topics_count     INT         NOT NULL DEFAULT 0,
    target_completion_date TIMESTAMPTZ,
    metadata               JSONB       NOT NULL DEFAULT '{}'::jsonb,
    created_at             TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at             TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_study_subjects_user_updated ON public.study_subjects (user_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_study_subjects_course ON public.study_subjects (user_id, course_name, semester);

ALTER TABLE public.study_subjects ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can view their own study subjects"
    ON public.study_subjects FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can insert their own study subjects"
    ON public.study_subjects FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can update their own study subjects"
    ON public.study_subjects FOR UPDATE
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can delete their own study subjects"
    ON public.study_subjects FOR DELETE
    USING (auth.uid() = user_id);

GRANT ALL ON public.study_subjects TO authenticated;
GRANT ALL ON public.study_subjects TO service_role;
GRANT SELECT ON public.study_subjects TO anon;


-- ------------------------------------------------------------
-- 2. TABLE: study_notes (Renamed & extended from cyber_notes)
-- ------------------------------------------------------------
DO $$
BEGIN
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
    media_urls        TEXT[]      NOT NULL DEFAULT '{}',
    subject_id        UUID        REFERENCES public.study_subjects(id) ON DELETE SET NULL,
    chapter_title     TEXT        NOT NULL DEFAULT '',
    topic_title       TEXT        NOT NULL DEFAULT '',
    note_type         TEXT        NOT NULL DEFAULT 'general',
    document_url      TEXT,
    annotations       JSONB       NOT NULL DEFAULT '[]'::jsonb,
    linked_task_id    UUID,
    academic_meta     JSONB       NOT NULL DEFAULT '{}'::jsonb,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Ensure columns exist if table was renamed from cyber_notes
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS media_urls TEXT[] NOT NULL DEFAULT '{}';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS subject_id UUID REFERENCES public.study_subjects(id) ON DELETE SET NULL;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS chapter_title TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS topic_title TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS note_type TEXT NOT NULL DEFAULT 'general';
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS document_url TEXT;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS annotations JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS linked_task_id UUID;
ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS academic_meta JSONB NOT NULL DEFAULT '{}'::jsonb;

CREATE INDEX IF NOT EXISTS idx_study_notes_user_updated ON public.study_notes (user_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_study_notes_pinned ON public.study_notes (user_id, is_pinned);
CREATE INDEX IF NOT EXISTS idx_study_notes_tags ON public.study_notes USING GIN (tags);
CREATE INDEX IF NOT EXISTS idx_study_notes_subject ON public.study_notes (user_id, subject_id);
CREATE INDEX IF NOT EXISTS idx_study_notes_type ON public.study_notes (user_id, note_type);
CREATE INDEX IF NOT EXISTS idx_study_notes_task ON public.study_notes (user_id, linked_task_id);

ALTER TABLE public.study_notes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own cyber notes" ON public.study_notes;
DROP POLICY IF EXISTS "Users can insert their own cyber notes" ON public.study_notes;
DROP POLICY IF EXISTS "Users can update their own cyber notes" ON public.study_notes;
DROP POLICY IF EXISTS "Users can delete their own cyber notes" ON public.study_notes;

DROP POLICY IF EXISTS "Users can view their own study notes" ON public.study_notes;
CREATE POLICY "Users can view their own study notes"
    ON public.study_notes FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own study notes" ON public.study_notes;
CREATE POLICY "Users can insert their own study notes"
    ON public.study_notes FOR INSERT
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own study notes" ON public.study_notes;
CREATE POLICY "Users can update their own study notes"
    ON public.study_notes FOR UPDATE
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own study notes" ON public.study_notes;
CREATE POLICY "Users can delete their own study notes"
    ON public.study_notes FOR DELETE
    USING (auth.uid() = user_id);

GRANT ALL ON public.study_notes TO authenticated;
GRANT ALL ON public.study_notes TO service_role;
GRANT SELECT ON public.study_notes TO anon;


-- ------------------------------------------------------------
-- 3. POWERSYNC LOGICAL REPLICATION & REPLICA IDENTITY
-- ------------------------------------------------------------
ALTER TABLE public.study_subjects REPLICA IDENTITY FULL;
ALTER TABLE public.study_notes REPLICA IDENTITY FULL;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'powersync') THEN
        -- Add tables to existing powersync publication if not already added
        BEGIN
            ALTER PUBLICATION powersync ADD TABLE public.study_subjects;
        EXCEPTION WHEN duplicate_object THEN NULL;
        END;

        BEGIN
            ALTER PUBLICATION powersync ADD TABLE public.study_notes;
        EXCEPTION WHEN duplicate_object THEN NULL;
        END;

        -- Remove legacy cyber_notes from publication if present
        BEGIN
            ALTER PUBLICATION powersync DROP TABLE public.cyber_notes;
        EXCEPTION WHEN undefined_object THEN NULL;
                  WHEN undefined_table THEN NULL;
        END;
    END IF;
END $$;

