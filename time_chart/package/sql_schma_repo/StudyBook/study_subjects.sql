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

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_study_subjects_user_updated ON public.study_subjects (user_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_study_subjects_course ON public.study_subjects (user_id, course_name, semester);

-- ============================================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.study_subjects ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view their own study subjects"
    ON public.study_subjects
    FOR SELECT
    USING (auth.uid() = user_id);

CREATE POLICY "Users can insert their own study subjects"
    ON public.study_subjects
    FOR INSERT
    WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update their own study subjects"
    ON public.study_subjects
    FOR UPDATE
    USING (auth.uid() = user_id);

CREATE POLICY "Users can delete their own study subjects"
    ON public.study_subjects
    FOR DELETE
    USING (auth.uid() = user_id);

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON public.study_subjects TO authenticated;
GRANT ALL ON public.study_subjects TO service_role;
GRANT SELECT ON public.study_subjects TO anon;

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

