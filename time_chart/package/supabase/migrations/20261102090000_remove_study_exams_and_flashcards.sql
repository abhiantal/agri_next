-- ============================================================
-- MIGRATION: Remove Study Exams & Flashcards Modules
-- PURPOSE: Drop unused study_exams and study_flashcards tables & publication entries
-- ============================================================

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'powersync') THEN
        BEGIN
            ALTER PUBLICATION powersync DROP TABLE public.study_flashcards;
        EXCEPTION WHEN undefined_object THEN NULL;
                  WHEN undefined_table THEN NULL;
        END;

        BEGIN
            ALTER PUBLICATION powersync DROP TABLE public.study_exams;
        EXCEPTION WHEN undefined_object THEN NULL;
                  WHEN undefined_table THEN NULL;
        END;
    END IF;
END $$;

DROP TABLE IF EXISTS public.study_exams CASCADE;
DROP TABLE IF EXISTS public.study_flashcards CASCADE;

