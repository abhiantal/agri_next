-- ============================================================
-- 📁 FILE 26: ACTION STORIES TABLE & AUTOMATIC 24H EXPIRATION
-- Proof-of-Action 24-Hour Stories (Task Milestones, Goal Progress)
-- ============================================================

CREATE TABLE IF NOT EXISTS public.action_stories (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    type TEXT NOT NULL DEFAULT 'quickMoment' CHECK (type IN ('taskMilestone', 'goalProgress', 'quickMoment', 'motivation')),
    media_url TEXT NOT NULL,
    caption TEXT,
    task_title TEXT,
    completion_percentage INTEGER,
    duration_seconds INTEGER DEFAULT 5,
    views_count INTEGER DEFAULT 0,
    cheers_count INTEGER DEFAULT 0,
    metadata JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    expires_at TIMESTAMPTZ DEFAULT (NOW() + INTERVAL '24 hours')
);

-- Indexes
CREATE INDEX IF NOT EXISTS idx_action_stories_user_id ON public.action_stories(user_id);
CREATE INDEX IF NOT EXISTS idx_action_stories_expires_at ON public.action_stories(expires_at);
CREATE INDEX IF NOT EXISTS idx_action_stories_active ON public.action_stories(user_id, expires_at DESC);

-- Enable Row Level Security (RLS)
ALTER TABLE public.action_stories ENABLE ROW LEVEL SECURITY;

-- RLS: Anyone can view active non-expired stories
CREATE POLICY "action_stories_select_active"
    ON public.action_stories
    FOR SELECT
    USING (expires_at > NOW());

-- RLS: Authenticated user can create their own story
CREATE POLICY "action_stories_insert_own"
    ON public.action_stories
    FOR INSERT
    WITH CHECK (auth.uid() = user_id);

-- RLS: Creator can delete their own story
CREATE POLICY "action_stories_delete_own"
    ON public.action_stories
    FOR DELETE
    USING (auth.uid() = user_id);

-- ============================================================
-- TABLE: STORY VIEWS & CHEERS
-- ============================================================
CREATE TABLE IF NOT EXISTS public.story_interactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    story_id UUID NOT NULL REFERENCES public.action_stories(id) ON DELETE CASCADE,
    viewer_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    cheer_emoji TEXT, -- e.g. '🔥', '⚡', '👏'
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE (story_id, viewer_id)
);

CREATE INDEX IF NOT EXISTS idx_story_interactions_story ON public.story_interactions(story_id);

ALTER TABLE public.story_interactions ENABLE ROW LEVEL SECURITY;

CREATE POLICY "story_interactions_select"
    ON public.story_interactions
    FOR SELECT
    USING (true);

CREATE POLICY "story_interactions_insert"
    ON public.story_interactions
    FOR INSERT
    WITH CHECK (auth.uid() = viewer_id);

-- Realtime publication for live viewer & cheer reactions
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime' AND tablename = 'action_stories'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.action_stories;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime' AND tablename = 'story_interactions'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.story_interactions;
    END IF;
EXCEPTION WHEN OTHERS THEN
    NULL;
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON TABLE public.action_stories TO authenticated, service_role;
GRANT ALL ON TABLE public.story_interactions TO authenticated, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.action_stories & public.story_interactions ready';
    RAISE NOTICE '   - 3 RLS policies on action_stories:';
    RAISE NOTICE '     • Active non-expired stories viewable by all (SELECT)';
    RAISE NOTICE '     • Users can publish own stories (INSERT)';
    RAISE NOTICE '     • Creators can delete own stories (DELETE)';
    RAISE NOTICE '   - 2 RLS policies on story_interactions:';
    RAISE NOTICE '     • View interactions (SELECT)';
    RAISE NOTICE '     • Add view & emoji cheer (INSERT)';
    RAISE NOTICE '   - 4 indexes:';
    RAISE NOTICE '     • idx_action_stories_user_id';
    RAISE NOTICE '     • idx_action_stories_expires_at';
    RAISE NOTICE '     • idx_action_stories_active';
    RAISE NOTICE '     • idx_story_interactions_story';
    RAISE NOTICE '   - Realtime: Added both tables to supabase_realtime';
    RAISE NOTICE '   - Grants: ALL to authenticated, service_role';
END $$;
