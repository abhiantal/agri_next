-- ============================================================
-- 📁 FILE 08: DIARY ENTRIES TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.diary_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    entry_date DATE NOT NULL,
    title TEXT,
    content JSONB,
    mood JSONB,
    shot_qna JSONB,
    attachments JSONB,
    linked_items JSONB,
    metadata JSONB,
    insights JSONB,
    settings JSONB,
    social_info JSONB,
    share_info JSONB,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    search_vector tsvector GENERATED ALWAYS AS (
        to_tsvector('english',
            COALESCE(title, '') || ' ' ||
            COALESCE(content->>'feedback_text', content::text, '') || ' ' ||
            COALESCE(mood->>'label', '') || ' ' ||
            COALESCE(insights->>'summary', '')
        )
    ) STORED,
    CONSTRAINT unique_user_entry_per_day UNIQUE (user_id, entry_date)
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_diary_entries_user_id ON public.diary_entries(user_id);
CREATE INDEX IF NOT EXISTS idx_diary_entries_date ON public.diary_entries(entry_date DESC);
CREATE INDEX IF NOT EXISTS idx_diary_entries_user_date ON public.diary_entries(user_id, entry_date DESC);
CREATE INDEX IF NOT EXISTS idx_diary_entries_search ON public.diary_entries USING GIN(search_vector);

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.diary_entries ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    DROP POLICY IF EXISTS "diary_entries_select_own" ON public.diary_entries;
    CREATE POLICY "diary_entries_select_own" ON public.diary_entries
        FOR SELECT USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "diary_entries_insert_own" ON public.diary_entries;
    CREATE POLICY "diary_entries_insert_own" ON public.diary_entries
        FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "diary_entries_update_own" ON public.diary_entries;
    CREATE POLICY "diary_entries_update_own" ON public.diary_entries
        FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "diary_entries_delete_own" ON public.diary_entries;
    CREATE POLICY "diary_entries_delete_own" ON public.diary_entries
        FOR DELETE USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "diary_entries_select_shared" ON public.diary_entries;
    CREATE POLICY "diary_entries_select_shared" ON public.diary_entries
        FOR SELECT USING (
            share_info->>'is_shared' = 'true'
            AND (
                (
                    jsonb_typeof(share_info->'shared_with') = 'array'
                    AND share_info->'shared_with' @> to_jsonb(auth.uid()::text)
                )
                OR EXISTS (
                    SELECT 1
                    FROM jsonb_array_elements(
                        CASE
                            WHEN jsonb_typeof(share_info->'share_analytics'->'shared_with_users') = 'array'
                            THEN share_info->'share_analytics'->'shared_with_users'
                            ELSE '[]'::jsonb
                        END
                    ) AS recipient
                    WHERE recipient->>'user_id' = auth.uid()::text
                      AND COALESCE((recipient->>'is_revoked')::boolean, false) = false
                )
            )
        );

    DROP POLICY IF EXISTS "diary_entries_shared_read" ON public.diary_entries;
    CREATE POLICY "diary_entries_shared_read" ON public.diary_entries
        FOR SELECT USING (
            EXISTS (
                SELECT 1 FROM public.posts p
                WHERE p.source_id = diary_entries.id
                  AND (p.source_type = 'diary_entry' OR p.post_type = 'diary_entry')
                  AND COALESCE(p.visibility, 'public') IN ('public', 'followers')
            )
            OR internal.is_shared_in_my_chats(id, 'diary_entry')
        );
END $$;

-- ============================================================
-- FUNCTION: Calculate diary metadata
-- ============================================================
CREATE OR REPLACE FUNCTION public.calculate_diary_metadata()
RETURNS TRIGGER
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_trimmed_text TEXT;
    word_count INTEGER;
    has_attachments BOOLEAN;
BEGIN
    v_trimmed_text := trim(COALESCE(NEW.content->>'feedback_text', NEW.content::text, ''));

    -- Guard empty string because regexp_split_to_array('', '\s+') returns 1 empty element
    IF v_trimmed_text = '' OR NEW.content IS NULL THEN
        word_count := 0;
    ELSE
        word_count := COALESCE(
            array_length(
                regexp_split_to_array(v_trimmed_text, '\s+'),
                1
            ),
            0
        );
    END IF;

    -- Check for attachments
    has_attachments := jsonb_typeof(NEW.attachments) = 'array' AND jsonb_array_length(NEW.attachments) > 0;

    -- Update metadata
    NEW.metadata := COALESCE(NEW.metadata, '{}'::jsonb);
    NEW.metadata := jsonb_set(NEW.metadata, '{word_count}', to_jsonb(word_count));
    NEW.metadata := jsonb_set(NEW.metadata, '{has_attachments}', to_jsonb(has_attachments));

    RETURN NEW;
END;
$$;

-- ============================================================
-- TRIGGER: Updated at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'update_diary_entries_updated_at') THEN
        CREATE TRIGGER update_diary_entries_updated_at
            BEFORE UPDATE ON public.diary_entries
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- TRIGGER: Calculate metadata
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'calculate_diary_metadata_trigger') THEN
        CREATE TRIGGER calculate_diary_metadata_trigger
            BEFORE INSERT OR UPDATE ON public.diary_entries
            FOR EACH ROW EXECUTE FUNCTION public.calculate_diary_metadata();
    END IF;
END $$;

-- ============================================================
-- NOTE: Billing anti-bypass triggers & functions are modularized in:
-- subscription_helpers_sql/personal/diary_billing.sql
-- ============================================================

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;
GRANT ALL ON TABLE public.diary_entries TO authenticated;
GRANT EXECUTE ON FUNCTION public.calculate_diary_metadata() TO postgres, service_role, authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.diary_entries table ready';
    RAISE NOTICE '   - 2 triggers:';
    RAISE NOTICE '     • update_diary_entries_updated_at';
    RAISE NOTICE '     • calculate_diary_metadata_trigger';
    RAISE NOTICE '   - 1 function: calculate_diary_metadata()';
    RAISE NOTICE '   - 6 RLS policies';
    RAISE NOTICE '   - 4 indexes';
END $$;