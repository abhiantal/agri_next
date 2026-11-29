-- ============================================================================
-- MIGRATION: 20261125000800_study_notes_time_promo_audit_hardening.sql
-- Purpose  : Idempotent, non-destructive schema convergence, RLS, privilege,
--            trigger & billing hardening for Study Notes & StudyBook
--            (public.study_subjects, public.study_notes, study_notes_billing).
--            Note: time_promo (Pomodoro & Timekeeper) is local-first with no
--            dedicated database tables.
-- Notes    : Zero tables, columns, or signatures dropped; zero user data modified.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================================
-- 1. PUBLIC.STUDY_SUBJECTS — Schema Convergence, RLS (WITH CHECK), Grants & Trigger
--    (Ordered before study_notes so subject_id foreign keys & RLS exist cleanly)
-- ============================================================================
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

CREATE INDEX IF NOT EXISTS idx_study_subjects_user_updated ON public.study_subjects (user_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_study_subjects_course ON public.study_subjects (user_id, course_name, semester);
CREATE INDEX IF NOT EXISTS idx_study_subjects_user_billing ON public.study_subjects (user_id);

ALTER TABLE public.study_subjects ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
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
END $$;

REVOKE ALL ON TABLE public.study_subjects FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.study_subjects TO authenticated;
GRANT ALL ON TABLE public.study_subjects TO service_role;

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

-- ============================================================================
-- 2. PUBLIC.STUDY_NOTES — Schema Convergence, Strict RLS & Scoped Media Cleanup
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.study_notes (
    id             UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id        UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title          TEXT        NOT NULL DEFAULT '',
    content        TEXT        NOT NULL DEFAULT '',
    color_hex      TEXT        NOT NULL DEFAULT '#0F172A',
    is_pinned      BOOLEAN     NOT NULL DEFAULT false,
    tags           TEXT[]      NOT NULL DEFAULT '{}',
    checklist      JSONB       NOT NULL DEFAULT '[]'::jsonb,
    media_urls     TEXT[]      NOT NULL DEFAULT '{}',
    subject_id     UUID        REFERENCES public.study_subjects(id) ON DELETE SET NULL,
    chapter_title  TEXT        NOT NULL DEFAULT '',
    topic_title    TEXT        NOT NULL DEFAULT '',
    note_type      TEXT        NOT NULL DEFAULT 'general',
    document_url   TEXT,
    annotations    JSONB       NOT NULL DEFAULT '[]'::jsonb,
    linked_task_id UUID,
    academic_meta  JSONB       NOT NULL DEFAULT '{}'::jsonb,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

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

CREATE INDEX IF NOT EXISTS idx_study_notes_user_updated ON public.study_notes (user_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_study_notes_pinned ON public.study_notes (user_id, is_pinned);
CREATE INDEX IF NOT EXISTS idx_study_notes_tags ON public.study_notes USING GIN (tags);
CREATE INDEX IF NOT EXISTS idx_study_notes_subject ON public.study_notes (user_id, subject_id);
CREATE INDEX IF NOT EXISTS idx_study_notes_type ON public.study_notes (user_id, note_type);
CREATE INDEX IF NOT EXISTS idx_study_notes_task ON public.study_notes (user_id, linked_task_id);
CREATE INDEX IF NOT EXISTS idx_study_notes_user_type_billing ON public.study_notes (user_id, note_type);

ALTER TABLE public.study_notes ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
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
END $$;

REVOKE ALL ON TABLE public.study_notes FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.study_notes TO authenticated;
GRANT ALL ON TABLE public.study_notes TO service_role;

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

-- ============================================================================
-- 3. BILLING GUARDS — search_path, auth.uid() match & idempotent upsert guard
-- ============================================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_study_subjects_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = internal, public, pg_temp
AS $$
DECLARE
    v_tier TEXT;
    v_subject_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    IF NEW.user_id IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Unauthorized: user_id mismatch';
    END IF;

    IF EXISTS (SELECT 1 FROM public.study_subjects WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    SELECT COUNT(*) INTO v_subject_count
    FROM public.study_subjects
    WHERE user_id = NEW.user_id
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

    IF v_tier = 'free' AND v_subject_count >= 1 THEN
        RAISE EXCEPTION 'Free plan allows 1 academic subject. Upgrade to Pro for 5 subjects, or Ultimate for unlimited curricula.';
    ELSIF v_tier = 'pro' AND v_subject_count >= 5 THEN
        RAISE EXCEPTION 'Pro plan allows up to 5 academic subjects. Upgrade to Ultimate for unlimited academic curricula.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_study_subjects_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_study_subjects_billing() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_guard_study_subjects_billing ON public.study_subjects;
CREATE TRIGGER trg_guard_study_subjects_billing
    BEFORE INSERT ON public.study_subjects
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_study_subjects_billing();

CREATE OR REPLACE FUNCTION internal.fn_guard_study_notes_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = internal, public, pg_temp
AS $$
DECLARE
    v_tier TEXT;
    v_notes_count INT := 0;
BEGIN
    IF auth.role() = 'service_role' OR auth.uid() IS NULL THEN
        RETURN NEW;
    END IF;

    IF NEW.user_id IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Unauthorized: user_id mismatch';
    END IF;

    IF EXISTS (SELECT 1 FROM public.study_notes WHERE id = NEW.id) THEN
        RETURN NEW;
    END IF;

    IF NEW.subject_id IS NOT NULL THEN
        RETURN NEW;
    END IF;

    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    IF v_tier IN ('pro', 'ultimate', 'creator_vip') THEN
        RETURN NEW;
    END IF;

    SELECT COUNT(*) INTO v_notes_count
    FROM public.study_notes
    WHERE user_id = NEW.user_id
      AND subject_id IS NULL
      AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

    IF v_tier = 'free' AND v_notes_count >= 15 THEN
        RAISE EXCEPTION 'Free plan allows up to 15 everyday notes. Upgrade to Pro for unlimited notes, sketches, and checklists.';
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_study_notes_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_study_notes_billing() TO postgres, service_role, authenticated;

DROP TRIGGER IF EXISTS trg_guard_study_notes_billing ON public.study_notes;
CREATE TRIGGER trg_guard_study_notes_billing
    BEFORE INSERT ON public.study_notes
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_study_notes_billing();

-- ============================================================================
-- 4. USER DATA RESET & ACCOUNT DELETION — Include study_notes & study_subjects
-- ============================================================================
CREATE OR REPLACE FUNCTION internal.clear_user_data(p_user_id UUID)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_user_id IS NULL THEN
        RAISE EXCEPTION 'User ID cannot be null';
    END IF;

    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    DELETE FROM public.notifications WHERE user_id = p_user_id;
    DELETE FROM public.notification_queue WHERE user_id = p_user_id;
    DELETE FROM public.post_views WHERE user_id = p_user_id;
    DELETE FROM public.saves WHERE user_id = p_user_id;
    DELETE FROM public.follows WHERE follower_id = p_user_id OR following_id = p_user_id;
    DELETE FROM public.comments WHERE user_id = p_user_id;
    DELETE FROM public.reactions WHERE user_id = p_user_id;

    DELETE FROM public.reactions WHERE target_type = 'comment' AND target_id IN (SELECT id FROM public.comments WHERE post_id IN (SELECT id FROM public.posts WHERE user_id = p_user_id));
    DELETE FROM public.reactions WHERE target_type = 'post' AND target_id IN (SELECT id FROM public.posts WHERE user_id = p_user_id);

    DELETE FROM public.posts WHERE user_id = p_user_id;
    DELETE FROM public.day_tasks WHERE user_id = p_user_id;
    DELETE FROM public.weekly_tasks WHERE user_id = p_user_id;
    DELETE FROM public.long_goals WHERE user_id = p_user_id;
    DELETE FROM public.bucket_models WHERE user_id = p_user_id;
    DELETE FROM public.diary_entries WHERE user_id = p_user_id;
    DELETE FROM public.categories WHERE user_id = p_user_id;
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'study_notes') THEN
        EXECUTE 'DELETE FROM public.study_notes WHERE user_id = $1' USING p_user_id;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'study_subjects') THEN
        EXECUTE 'DELETE FROM public.study_subjects WHERE user_id = $1' USING p_user_id;
    END IF;

    DELETE FROM public.chat_invites WHERE created_by = p_user_id;
    DELETE FROM public.chat_messages WHERE sender_id = p_user_id;
    DELETE FROM public.chat_members WHERE user_id = p_user_id;

    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'ai_history') THEN
        EXECUTE 'DELETE FROM public.ai_history WHERE user_id = $1' USING p_user_id;
    END IF;
    DELETE FROM public.fcm_tokens WHERE user_id = p_user_id;

    DELETE FROM public.mentorship_connections WHERE owner_id = p_user_id OR mentor_id = p_user_id;

    DELETE FROM public.battle_challenges WHERE user_id = p_user_id;
    UPDATE public.battle_challenges SET member1_id = NULL, member1_stats = NULL WHERE member1_id = p_user_id;
    UPDATE public.battle_challenges SET member2_id = NULL, member2_stats = NULL WHERE member2_id = p_user_id;
    UPDATE public.battle_challenges SET member3_id = NULL, member3_stats = NULL WHERE member3_id = p_user_id;
    UPDATE public.battle_challenges SET member4_id = NULL, member4_stats = NULL WHERE member4_id = p_user_id;
    UPDATE public.battle_challenges SET member5_id = NULL, member5_stats = NULL WHERE member5_id = p_user_id;

    UPDATE public.user_settings
    SET appearance = '{}'::jsonb,
        notifications = '{}'::jsonb,
        privacy = '{}'::jsonb,
        tasks = '{}'::jsonb,
        goals = '{}'::jsonb,
        updated_at = NOW()
    WHERE user_id = p_user_id;

    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION internal.cleanup_on_user_deletion()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth
LANGUAGE plpgsql
AS $$
BEGIN
    DELETE FROM public.notifications WHERE user_id = OLD.id;
    DELETE FROM public.notification_queue WHERE user_id = OLD.id;
    DELETE FROM public.post_views WHERE user_id = OLD.id;
    DELETE FROM public.saves WHERE user_id = OLD.id;
    DELETE FROM public.follows WHERE follower_id = OLD.id OR following_id = OLD.id;
    DELETE FROM public.comments WHERE user_id = OLD.id;
    DELETE FROM public.reactions WHERE user_id = OLD.id;

    DELETE FROM public.reactions
    WHERE target_type = 'comment'
      AND target_id IN (
          SELECT id FROM public.comments
          WHERE post_id IN (SELECT id FROM public.posts WHERE user_id = OLD.id)
      );

    DELETE FROM public.reactions
    WHERE target_type = 'post'
      AND target_id IN (SELECT id FROM public.posts WHERE user_id = OLD.id);

    DELETE FROM public.posts WHERE user_id = OLD.id;
    DELETE FROM public.day_tasks WHERE user_id = OLD.id;
    DELETE FROM public.weekly_tasks WHERE user_id = OLD.id;
    DELETE FROM public.long_goals WHERE user_id = OLD.id;
    DELETE FROM public.bucket_models WHERE user_id = OLD.id;
    DELETE FROM public.diary_entries WHERE user_id = OLD.id;
    DELETE FROM public.categories WHERE user_id = OLD.id;
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'study_notes') THEN
        EXECUTE 'DELETE FROM public.study_notes WHERE user_id = $1' USING OLD.id;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'study_subjects') THEN
        EXECUTE 'DELETE FROM public.study_subjects WHERE user_id = $1' USING OLD.id;
    END IF;

    DELETE FROM public.chat_invites WHERE created_by = OLD.id;
    DELETE FROM public.chat_messages WHERE sender_id = OLD.id;
    DELETE FROM public.chat_members WHERE user_id = OLD.id;
    DELETE FROM public.chats WHERE created_by = OLD.id;

    DELETE FROM public.user_settings WHERE user_id = OLD.id;
    DELETE FROM public.user_profiles WHERE user_id = OLD.id;

    DELETE FROM public.performance_analytics WHERE user_id = OLD.id;
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'ai_history') THEN
        EXECUTE 'DELETE FROM public.ai_history WHERE user_id = $1' USING OLD.id;
    END IF;
    DELETE FROM public.fcm_tokens WHERE user_id = OLD.id;

    DELETE FROM public.mentorship_connections WHERE owner_id = OLD.id OR mentor_id = OLD.id;

    UPDATE public.battle_challenges
    SET member1_id = NULL, member1_stats = NULL WHERE member1_id = OLD.id;
    UPDATE public.battle_challenges
    SET member2_id = NULL, member2_stats = NULL WHERE member2_id = OLD.id;
    UPDATE public.battle_challenges
    SET member3_id = NULL, member3_stats = NULL WHERE member3_id = OLD.id;
    UPDATE public.battle_challenges
    SET member4_id = NULL, member4_stats = NULL WHERE member4_id = OLD.id;
    UPDATE public.battle_challenges
    SET member5_id = NULL, member5_stats = NULL WHERE member5_id = OLD.id;

    RETURN OLD;
END;
$$;
