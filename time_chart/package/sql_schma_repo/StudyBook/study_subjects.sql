-- ============================================================
-- FILE: package/sql_schma_repo/StudyBook/study_subjects.sql
-- PURPOSE: Supabase PostgreSQL Schema for StudyBook Subjects & Syllabus Tree
-- MODULE: StudyBook Academic Learning System
-- ============================================================

-- ============================================================
-- TABLE: study_subjects
-- ============================================================
CREATE TABLE IF NOT EXISTS public.study_subjects (
    id                    UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id               UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    course_name           TEXT        NOT NULL DEFAULT '', -- e.g., 'MBBS 2nd Prof', 'B.Tech CSE', 'UPSC Prelims'
    semester              TEXT        NOT NULL DEFAULT '', -- e.g., 'Semester 4', 'Year 2', 'Foundation'
    name                  TEXT        NOT NULL,            -- e.g., 'Pathology', 'Data Structures & Algorithms'
    code                  TEXT        NOT NULL DEFAULT '', -- Subject code, e.g. 'PATH201', 'CS302'
    color_hex             TEXT        NOT NULL DEFAULT '#3B82F6', -- Accent color for subject theming
    icon                  TEXT        NOT NULL DEFAULT 'school',  -- Material icon identifier
    
    -- Hierarchical Syllabus Tree stored as JSONB
    -- Structure:
    -- [
    --   {
    --     "unit_id": "unit-1",
    --     "unit_title": "Unit 1: General Pathology",
    --     "chapters": [
    --       {
    --         "chapter_id": "chap-1-1",
    --         "title": "Cellular Adaptations & Injury",
    --         "weightage_marks": 15,
    --         "topics": [
    --           {
    --             "topic_id": "top-1-1-1",
    --             "name": "Hypertrophy, Hyperplasia & Atrophy",
    --             "status": "mastered", -- 'not_started', 'in_progress', 'revised', 'mastered'
    --             "confidence_level": 5, -- 1 to 5 scale
    --             "last_revised_at": "2026-11-01T10:00:00Z",
    --             "linked_task_id": null
    --           }
    --         ]
    --       }
    --     ]
    --   }
    -- ]
    syllabus_tree         JSONB       NOT NULL DEFAULT '[]'::jsonb,
    
    -- Aggregate Metrics & Feedback
    total_study_minutes   INT         NOT NULL DEFAULT 0,  -- Accumulated from linked Pomodoro / task sessions
    completed_topics_count INT        NOT NULL DEFAULT 0,
    total_topics_count    INT         NOT NULL DEFAULT 0,
    target_completion_date TIMESTAMPTZ,
    metadata              JSONB       NOT NULL DEFAULT '{}'::jsonb, -- Professor, recommended textbook, credit points
    
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Ensure legacy/partial deployments converge all columns before indexes/policies
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS course_name TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS semester TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS name TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS code TEXT NOT NULL DEFAULT '';
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS color_hex TEXT NOT NULL DEFAULT '#3B82F6';
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS icon TEXT NOT NULL DEFAULT 'school';
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS syllabus_tree JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS total_study_minutes INT NOT NULL DEFAULT 0;
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS completed_topics_count INT NOT NULL DEFAULT 0;
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS total_topics_count INT NOT NULL DEFAULT 0;
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS target_completion_date TIMESTAMPTZ;
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS metadata JSONB NOT NULL DEFAULT '{}'::jsonb;
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_study_subjects_user_updated ON public.study_subjects (user_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_study_subjects_course ON public.study_subjects (user_id, course_name, semester);

-- ============================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.study_subjects ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can view their own study subjects"
    ON public.study_subjects
    FOR SELECT
    TO authenticated
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can insert their own study subjects"
    ON public.study_subjects
    FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can update their own study subjects"
    ON public.study_subjects
    FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete their own study subjects" ON public.study_subjects;
CREATE POLICY "Users can delete their own study subjects"
    ON public.study_subjects
    FOR DELETE
    TO authenticated
    USING (auth.uid() = user_id);

-- ============================================================
-- GRANTS (Least Privilege — NO anon access)
-- ============================================================
REVOKE ALL ON public.study_subjects FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.study_subjects TO authenticated;
GRANT ALL ON public.study_subjects TO service_role;

-- ============================================================
-- AUTO-UPDATE TIMESTAMP TRIGGER
-- ============================================================
CREATE OR REPLACE FUNCTION public.handle_study_subjects_updated_at()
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

DROP TRIGGER IF EXISTS trg_study_subjects_updated_at ON public.study_subjects;
CREATE TRIGGER trg_study_subjects_updated_at
    BEFORE UPDATE ON public.study_subjects
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_study_subjects_updated_at();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.tables
        WHERE table_schema = 'public' AND table_name = 'study_subjects'
    ) THEN
        RAISE NOTICE 'SUCCESS: study_subjects table verified.';
    ELSE
        RAISE EXCEPTION 'FAILURE: study_subjects table was not created.';
    END IF;
END $$;

