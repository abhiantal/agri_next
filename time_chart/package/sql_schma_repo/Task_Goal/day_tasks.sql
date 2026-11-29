

-- ============================================================
-- FILE 05: DAY TASKS TABLE (v2)
-- Changes from v1:
--   • indicators → added difficulty, visibility
--   • timeline   → removed is_unspecified
--   • metadata   → reward_package, achievements, insights lifted out;
--                   flat penalty_points / net_points added
--   • notifications → promoted to its own top-level JSONB column
--   • social_info  → fully restructured (post_id, likes/comments/shares count)
--   • share_info   → fully restructured (share_type, shared_with[], share_link, etc.)
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.day_tasks (
    id                UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id           UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    category_id       UUID        REFERENCES public.categories(id) ON DELETE SET NULL,
    category_type     TEXT,
    sub_types         TEXT,

    -- Core task data
    about_task        JSONB NOT NULL,   -- { task_name, task_description, media_url }

    -- Status + priority + NEW: difficulty, visibility
    indicators        JSONB,            -- { status, priority, difficulty, visibility }

    -- Timeline (is_unspecified removed)
    timeline          JSONB NOT NULL,   -- { task_date, starting_time, ending_time,
                                        --   completion_time, overdue }

    -- Feedback comments array
    feedback          JSONB,            -- { comments: { items: [...] } }

    -- Scores, reward, achievements, insights
    metadata          JSONB,            -- { progress, points_earned, penalty_points,
                                        --   net_points, rating, task_color, is_complete,
                                        --   summary, breakdown, reward_package,
                                        --   achievements, insights,
                                        --   last_feedback_at, last_overdue_notified_at }

    -- Social (restructured: post_id, visibility, counts)
    social_info       JSONB,            -- { is_posted, visibility, post_id,
                                        --   likes_count, comments_count, shares_count,
                                        --   posted_at }

    -- Sharing (restructured: share_type, shared_with[], share_link, share_count)
    share_info        JSONB,            -- { is_shared, share_type, shared_with[],
                                        --   share_link, share_count, last_shared_at }

    created_at        TIMESTAMPTZ DEFAULT NOW(),
    updated_at        TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_day_tasks_user_id
    ON public.day_tasks(user_id);

CREATE INDEX IF NOT EXISTS idx_day_tasks_category
    ON public.day_tasks(category_id);

CREATE INDEX IF NOT EXISTS idx_day_tasks_category_type
    ON public.day_tasks(category_type);

CREATE INDEX IF NOT EXISTS idx_day_tasks_created
    ON public.day_tasks(created_at DESC);

CREATE INDEX IF NOT EXISTS idx_day_tasks_status
    ON public.day_tasks((metadata->>'is_complete'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_task_date
    ON public.day_tasks((timeline->>'task_date'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_priority
    ON public.day_tasks((indicators->>'priority'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_difficulty
    ON public.day_tasks((indicators->>'difficulty'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_visibility
    ON public.day_tasks((indicators->>'visibility'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_social_posted
    ON public.day_tasks((social_info->>'is_posted'));

-- share_info key renamed from is_share → is_shared
CREATE INDEX IF NOT EXISTS idx_day_tasks_share
    ON public.day_tasks((share_info->>'is_shared'));

CREATE INDEX IF NOT EXISTS idx_day_tasks_reward_tier
    ON public.day_tasks((metadata->'reward_package'->>'tier'));

-- ============================================================
-- MIGRATION: v1 → v2  (run once on existing data)
-- ============================================================
DO $$
BEGIN
    -- 2) Add net_points = points_earned - penalty_points where missing
    UPDATE public.day_tasks
    SET metadata = metadata || jsonb_build_object(
        'net_points',
        COALESCE((metadata->>'points_earned')::int, 0)
        - COALESCE((metadata->'penalty'->>'penalty_points')::int, 0)
    )
    WHERE metadata->>'net_points' IS NULL;

    -- 3) Rename social_info.is_share → share_info.is_shared
    UPDATE public.day_tasks
    SET share_info = jsonb_set(
        share_info - 'is_share',
        '{is_shared}',
        COALESCE(share_info->'is_share', 'false')
    )
    WHERE share_info ? 'is_share';

    RAISE NOTICE '✅ Migration v1→v2 complete';
END $$;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.day_tasks ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    DROP POLICY IF EXISTS "day_tasks_select_own" ON public.day_tasks;
    CREATE POLICY "day_tasks_select_own" ON public.day_tasks
        FOR SELECT USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "day_tasks_insert_own" ON public.day_tasks;
    CREATE POLICY "day_tasks_insert_own" ON public.day_tasks
        FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "day_tasks_update_own" ON public.day_tasks;
    CREATE POLICY "day_tasks_update_own" ON public.day_tasks
        FOR UPDATE
        USING (auth.uid() = user_id)
        WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "day_tasks_delete_own" ON public.day_tasks;
    CREATE POLICY "day_tasks_delete_own" ON public.day_tasks
        FOR DELETE USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "day_tasks_shared_read" ON public.day_tasks;
    CREATE POLICY "day_tasks_shared_read" ON public.day_tasks
        FOR SELECT USING (
            EXISTS (
                SELECT 1
                FROM public.posts p
                WHERE p.source_id = day_tasks.id
                  AND p.source_type = 'day_task'
                  AND COALESCE(p.visibility, 'public') IN ('public', 'followers')
            )
            OR internal.is_shared_in_my_chats(id, 'day_task')
        );

    -- Shared tasks: recipients listed in Dart share_analytics.shared_with_users
    -- or legacy shared_with / posted.with_id can read safely without unsafe bool casts.
    DROP POLICY IF EXISTS "day_tasks_select_shared" ON public.day_tasks;
    CREATE POLICY "day_tasks_select_shared" ON public.day_tasks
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
-- TRIGGER: updated_at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_trigger
        WHERE tgname = 'update_day_tasks_updated_at'
    ) THEN
        CREATE TRIGGER update_day_tasks_updated_at
            BEFORE UPDATE ON public.day_tasks
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- NOTE: Billing anti-bypass triggers & functions are modularized in:
-- subscription_helpers_sql/personal/day_task_billing.sql
-- ============================================================

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON TABLE public.day_tasks TO authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.day_tasks (v2) ready';
    RAISE NOTICE '   Columns : about_task, indicators(+difficulty,+visibility),';
    RAISE NOTICE '             timeline(-is_unspecified), feedback, metadata,';
    RAISE NOTICE '             share_info (v2)';
    RAISE NOTICE '   Indexes : 12 total';
    RAISE NOTICE '   Policies: 6 RLS policies';
    RAISE NOTICE '   Triggers: update_day_tasks_updated_at';
END $$;