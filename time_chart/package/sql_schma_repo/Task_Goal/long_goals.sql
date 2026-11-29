-- ============================================================
-- 📁 FILE 07: LONG GOALS TABLE (v2.0 - EMBEDDED REWARD ARCHITECTURE)
-- Complete table with embedded rewards (daily → weekly → metadata)
-- Authoritative production schema - June 2026
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.long_goals (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,

    -- Core metadata
    category_id UUID REFERENCES public.categories(id) ON DELETE SET NULL,
    category_type TEXT,
    sub_types TEXT,
    title TEXT NOT NULL,

    -- Structured JSONB fields (Single Source of Truth)
    description   JSONB NOT NULL,   -- {need, motivation, outcome}
    timeline      JSONB NOT NULL,   -- {working_days, hours_per_day, start_date, end_date, daily_time_slot}
    indicators    JSONB NOT NULL,   -- {status, priority, difficulty, visibility, current_streak, best_streak}
    
    weekly_info   JSONB NOT NULL,   -- Weekly breakdown + embedded weekly reward_package + metrics
    metadata      JSONB NOT NULL,   -- Overall stats, rewards_summary, insights, predictions, achievements
    feedback      JSONB NOT NULL,   -- Raw audit trail with daily_feedbacks + embedded daily reward_package

    social_info   JSONB NOT NULL,
    share_info    JSONB NOT NULL,

    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),

    -- Full-text search vector
    search_vector tsvector GENERATED ALWAYS AS (
        to_tsvector('english',
            COALESCE(title, '') || ' ' ||
            COALESCE(description->>'need', '') || ' ' ||
            COALESCE(description->>'motivation', '') || ' ' ||
            COALESCE(description->>'outcome', '') || ' ' ||
            COALESCE(category_type, '') || ' ' ||
            COALESCE(sub_types, '') || ' ' ||
            COALESCE(metadata->'overall_stats'->>'insights', '')
        )
    ) STORED
);

-- ============================================================
-- INDEXES (Optimized for new structure)
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_long_goals_user_id          ON public.long_goals(user_id);
CREATE INDEX IF NOT EXISTS idx_long_goals_category         ON public.long_goals(category_id);
CREATE INDEX IF NOT EXISTS idx_long_goals_category_type    ON public.long_goals(category_type);
CREATE INDEX IF NOT EXISTS idx_long_goals_status           ON public.long_goals USING GIN((indicators->'status'));
CREATE INDEX IF NOT EXISTS idx_long_goals_priority         ON public.long_goals USING GIN((indicators->'priority'));
CREATE INDEX IF NOT EXISTS idx_long_goals_search            ON public.long_goals USING GIN(search_vector);
CREATE INDEX IF NOT EXISTS idx_long_goals_timeline         ON public.long_goals 
    ((timeline->>'start_date'), (timeline->>'end_date'));

CREATE INDEX IF NOT EXISTS idx_long_goals_weekly_info      ON public.long_goals USING GIN(weekly_info);
CREATE INDEX IF NOT EXISTS idx_long_goals_metadata         ON public.long_goals USING GIN(metadata);
CREATE INDEX IF NOT EXISTS idx_long_goals_feedback         ON public.long_goals USING GIN(feedback);
CREATE INDEX IF NOT EXISTS idx_long_goals_rewards_summary  ON public.long_goals 
    USING GIN((metadata->'rewards_summary'));

CREATE INDEX IF NOT EXISTS idx_long_goals_created_at       ON public.long_goals(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_long_goals_social_posted    ON public.long_goals((social_info->>'is_posted'));
CREATE INDEX IF NOT EXISTS idx_long_goals_share            ON public.long_goals((share_info->>'is_shared'));

-- ============================================================
-- RLS (Row Level Security)
-- ============================================================
ALTER TABLE public.long_goals ENABLE ROW LEVEL SECURITY;

-- Active non-terminal long goal index + share index
CREATE INDEX IF NOT EXISTS idx_long_goals_is_shared
    ON public.long_goals((share_info->>'is_shared'));

-- ============================================================
-- POLICIES (Unconditional drop + recreate for deterministic RLS)
-- ============================================================
ALTER TABLE public.long_goals ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    -- Own data policies
    DROP POLICY IF EXISTS "long_goals_select_own" ON public.long_goals;
    CREATE POLICY "long_goals_select_own" ON public.long_goals
        FOR SELECT USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "long_goals_insert_own" ON public.long_goals;
    CREATE POLICY "long_goals_insert_own" ON public.long_goals
        FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "long_goals_update_own" ON public.long_goals;
    CREATE POLICY "long_goals_update_own" ON public.long_goals
        FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "long_goals_delete_own" ON public.long_goals;
    CREATE POLICY "long_goals_delete_own" ON public.long_goals
        FOR DELETE USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "long_goals_shared_read" ON public.long_goals;
    CREATE POLICY "long_goals_shared_read" ON public.long_goals
        FOR SELECT USING (
            EXISTS (
                SELECT 1
                FROM public.posts p
                WHERE p.source_id = long_goals.id
                  AND p.source_type = 'long_goal'
                  AND COALESCE(p.visibility, 'public') IN ('public', 'followers')
            )
            OR internal.is_shared_in_my_chats(id, 'long_goal')
        );

    -- Shared goals policy (supports Dart share_analytics.shared_with_users and legacy shared_with / posted.with_id)
    DROP POLICY IF EXISTS "long_goals_select_shared" ON public.long_goals;
    CREATE POLICY "long_goals_select_shared" ON public.long_goals
        FOR SELECT USING (
            (
                share_info->>'is_shared' = 'true'
                AND (
                    EXISTS (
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
                    OR (
                        jsonb_typeof(share_info->'shared_with') = 'array'
                        AND share_info->'shared_with' @> to_jsonb(auth.uid()::text)
                    )
                )
            )
            OR (
                share_info->>'is_share' = 'true'
                AND share_info->'posted'->>'with_id' = auth.uid()::text
            )
        );
END $$;

-- ============================================================
-- TRIGGER: Auto-update updated_at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'update_long_goals_updated_at') THEN
        CREATE TRIGGER update_long_goals_updated_at
            BEFORE UPDATE ON public.long_goals
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- NOTE: Billing anti-bypass triggers & functions are modularized in:
-- subscription_helpers_sql/personal/long_goal_billing.sql
-- ============================================================

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON TABLE public.long_goals TO authenticated;
-- GRANT USAGE ON SEQUENCE IF EXISTS long_goals_id_seq TO authenticated;  -- if using serial in future

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.long_goals table successfully updated (v2.0)';
    RAISE NOTICE '   → Architecture: Embedded 3-layer reward system';
    RAISE NOTICE '   → Columns: weekly_info, metadata, feedback (with embedded RewardPackage)';
    RAISE NOTICE '   → Indexes: 15 total (optimized for JSONB paths)';
    RAISE NOTICE '   → RLS: 6 policies (own + feed/chat/direct shared goals)';
    RAISE NOTICE '   → Trigger: update_long_goals_updated_at';
    RAISE NOTICE '   → Ready for production with RewardManager integration';
END $$;
