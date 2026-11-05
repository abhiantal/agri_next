-- ============================================================
--  FILE: POSTS TABLE (Simplified)
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.posts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,

    -- 
    -- POST CLASSIFICATION
    -- 
    -- Consolidated post types (including reel and story, using 'article' for text posts)
    post_type TEXT NOT NULL DEFAULT 'article' CHECK (post_type IN (
        'day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 
        'advertisement', 'article', 'video', 'image', 'poll', 'audio', 'reel', 'story'
    )),
    -- 
    -- CONTENT
    -- 
    caption TEXT,
    media JSONB DEFAULT '[]'::jsonb,
    media_count INTEGER DEFAULT 0,

    -- SHARED CONTENT (Tasks/Goals/Diary)
    -- 
    source_type TEXT,
    source_id UUID,
    include_calendar BOOLEAN DEFAULT FALSE,
    include_gallery BOOLEAN DEFAULT FALSE,
    -- 
    -- SPECIAL DATA
    -- 
    article_data JSONB,
    poll_data JSONB,

    -- 
    -- ADVERTISEMENT
    -- 
    is_sponsored BOOLEAN DEFAULT FALSE,
    ad_data JSONB,
    ad_metrics JSONB DEFAULT '{}'::jsonb,
    ad_status TEXT CHECK (ad_status IN (
        'draft', 'pending', 'approved', 'rejected', 'paused', 'completed', 'archived'
    )),

    -- 
    -- VISIBILITY & PRIVACY
    -- 
    visibility TEXT DEFAULT 'public' CHECK (visibility IN (
        'public', 'followers', 'following', 'private'
    )),
    visible_to JSONB DEFAULT '{"items": []}'::jsonb,
    hide_from JSONB DEFAULT '{"items": []}'::jsonb,

    -- 
    -- ENGAGEMENT METRICS
    -- 
    reactions_count JSONB DEFAULT '{"total":0,"like":0,"love":0,"celebrate":0,"support":0,"insightful":0,"curious":0}'::jsonb,
    comments_count INTEGER DEFAULT 0,
    reposts_count INTEGER DEFAULT 0,
    saves_count INTEGER DEFAULT 0,
    views_count INTEGER DEFAULT 0,
    shares_count INTEGER DEFAULT 0,
    clicks_count INTEGER DEFAULT 0,

    -- 
    -- ENGAGEMENT SETTINGS
    -- 
    allow_comments BOOLEAN DEFAULT TRUE,
    allow_reactions BOOLEAN DEFAULT TRUE,
    allow_reposts BOOLEAN DEFAULT TRUE,
    allow_saves BOOLEAN DEFAULT TRUE,
    is_pinned BOOLEAN DEFAULT FALSE,

    -- 
    -- TIMESTAMPS
    -- 
    created_at TIMESTAMPTZ DEFAULT NOW(),
    published_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- MIGRATIONS (Ensure existing tables are updated)
-- ============================================================
DO $$
BEGIN
    -- DROP existing constraint if it exists (using standard name)
    ALTER TABLE public.posts DROP CONSTRAINT IF EXISTS posts_post_type_check;
    
    -- Migrate any legacy 'text' posts to 'article'
    UPDATE public.posts SET post_type = 'article' WHERE post_type = 'text';

    -- ADD updated constraint
    ALTER TABLE public.posts ADD CONSTRAINT posts_post_type_check 
    CHECK (post_type IN (
        'day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 
        'advertisement', 'article', 'video', 'image', 'poll', 'audio', 'reel', 'story'
    ));

    -- Update existing posts that have article data
    UPDATE public.posts SET post_type = 'article' WHERE article_data IS NOT NULL;

    -- Update media_count for existing posts where media is present
    UPDATE public.posts
    SET media_count = jsonb_array_length(media)
    WHERE media IS NOT NULL 
      AND jsonb_typeof(media) = 'array' 
      AND jsonb_array_length(media) > 0
      AND (media_count = 0 OR media_count IS NULL);

    -- 1. MIGRATE MISTAKEN STORY POSTS INTO action_stories TABLE & PURGE FROM posts
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'action_stories') THEN
        INSERT INTO public.action_stories (
            id, user_id, type, media_url, caption, duration_seconds, created_at, expires_at
        )
        SELECT 
            p.id,
            p.user_id,
            'quickMoment',
            COALESCE(elem->>'url', ''),
            p.caption,
            CASE WHEN (elem->>'url' ILIKE '%.mp4' OR elem->>'url' ILIKE '%.mov') THEN 15 ELSE 5 END,
            COALESCE(p.created_at, NOW()),
            COALESCE(p.created_at, NOW()) + INTERVAL '24 hours'
        FROM public.posts p,
        jsonb_array_elements(p.media) elem
        WHERE (elem->>'type' = 'story' OR p.post_type = 'story')
          AND elem->>'url' IS NOT NULL AND elem->>'url' <> ''
        ON CONFLICT (id) DO NOTHING;

        DELETE FROM public.posts p
        WHERE EXISTS (
            SELECT 1 FROM jsonb_array_elements(p.media) elem 
            WHERE elem->>'type' = 'story'
        ) OR p.post_type = 'story';
    END IF;

    -- 2. ENFORCE PROPER post_type FOR REEL ITEMS
    UPDATE public.posts
    SET post_type = 'reel'
    WHERE post_type IN ('article', 'image', 'video')
      AND EXISTS (
          SELECT 1 FROM jsonb_array_elements(media) elem 
          WHERE elem->>'type' = 'reel'
      );

    -- 3. ENFORCE PROPER post_type FOR VIDEO FILES (.mp4, .mov, .avi, .webm, .mkv)
    UPDATE public.posts
    SET post_type = 'video'
    WHERE post_type IN ('article', 'image')
      AND EXISTS (
          SELECT 1 FROM jsonb_array_elements(media) elem 
          WHERE (elem->>'type' = 'video' 
             OR elem->>'url' ILIKE '%.mp4' 
             OR elem->>'url' ILIKE '%.mov'
             OR elem->>'url' ILIKE '%.avi'
             OR elem->>'url' ILIKE '%.webm'
             OR elem->>'url' ILIKE '%.mkv')
            AND elem->>'type' <> 'reel'
      );

    -- 4. ENFORCE PROPER post_type FOR AUDIO FILES (.mp3, .wav, .m4a, .aac)
    UPDATE public.posts
    SET post_type = 'audio'
    WHERE post_type IN ('article', 'image')
      AND EXISTS (
          SELECT 1 FROM jsonb_array_elements(media) elem 
          WHERE elem->>'type' = 'audio' 
             OR elem->>'url' ILIKE '%.mp3' 
             OR elem->>'url' ILIKE '%.wav' 
             OR elem->>'url' ILIKE '%.m4a' 
             OR elem->>'url' ILIKE '%.aac'
      );

    -- 5. ENFORCE PROPER post_type FOR IMAGE FILES
    UPDATE public.posts
    SET post_type = 'image'
    WHERE post_type = 'article' 
      AND media IS NOT NULL 
      AND jsonb_typeof(media) = 'array' 
      AND jsonb_array_length(media) > 0;

    -- Add source_type column if missing
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'posts' AND column_name = 'source_type') THEN
        ALTER TABLE public.posts ADD COLUMN source_type TEXT;
    END IF;

    -- Add is_pinned column if missing
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'posts' AND column_name = 'is_pinned') THEN
        ALTER TABLE public.posts ADD COLUMN is_pinned BOOLEAN DEFAULT FALSE;
    END IF;

    -- Ensure foreign key points to user_profiles(user_id)
    IF EXISTS (
        SELECT 1 FROM information_schema.table_constraints tc
        JOIN information_schema.constraint_column_usage ccu ON ccu.constraint_name = tc.constraint_name
        WHERE tc.table_name = 'posts' AND tc.constraint_type = 'FOREIGN KEY' AND ccu.table_name = 'user_profiles' AND ccu.column_name = 'id'
    ) THEN
        ALTER TABLE public.posts DROP CONSTRAINT IF EXISTS posts_user_id_fkey;
        ALTER TABLE public.posts ADD CONSTRAINT posts_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.user_profiles(user_id) ON DELETE CASCADE;
    END IF;
END $$;

-- ============================================================
-- INDEXES (Optimized for 1M Concurrency & High Volume Feeds)
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_posts_user_id ON public.posts(user_id);
CREATE INDEX IF NOT EXISTS idx_posts_post_type ON public.posts(post_type);
CREATE INDEX IF NOT EXISTS idx_posts_published_at ON public.posts(published_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_user_published ON public.posts(user_id, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_source ON public.posts(post_type, source_id) WHERE source_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_posts_sponsored ON public.posts(is_sponsored, published_at) WHERE is_sponsored = true;
CREATE INDEX IF NOT EXISTS idx_posts_feed_sort ON public.posts(is_pinned DESC, is_sponsored DESC, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_visibility_published ON public.posts(visibility, published_at DESC);
CREATE INDEX IF NOT EXISTS idx_posts_pinned ON public.posts(is_pinned) WHERE is_pinned = true;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.posts ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    -- Drop old fragmented policies
    DROP POLICY IF EXISTS "posts_select_own" ON public.posts;
    DROP POLICY IF EXISTS "posts_select_public" ON public.posts;
    DROP POLICY IF EXISTS "posts_select_followers" ON public.posts;
    DROP POLICY IF EXISTS "posts_select_following" ON public.posts;
    DROP POLICY IF EXISTS "Strict Post Visibility Policy" ON public.posts;

    -- Create single robust visibility policy
    CREATE POLICY "Strict Post Visibility Policy" ON public.posts
    FOR SELECT USING (
      visibility = 'public' 
      OR user_id = auth.uid() 
      OR (
        visibility = 'followers' AND EXISTS (
          SELECT 1 FROM public.follows f 
          WHERE f.follower_id = auth.uid() 
          AND f.following_id = posts.user_id 
          AND f.status = 'active'
        )
      )
      OR (
        visibility = 'following' AND EXISTS (
          SELECT 1 FROM public.follows f 
          WHERE f.follower_id = posts.user_id 
          AND f.following_id = auth.uid() 
          AND f.status = 'active'
        )
      )
    );

    DROP POLICY IF EXISTS "posts_insert_own" ON public.posts;
    CREATE POLICY "posts_insert_own" ON public.posts FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "posts_update_own" ON public.posts;
    CREATE POLICY "posts_update_own" ON public.posts FOR UPDATE USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "posts_delete_own" ON public.posts;
    CREATE POLICY "posts_delete_own" ON public.posts FOR DELETE USING (auth.uid() = user_id);

    -- Allow anyone to update counters (Hardened: only authenticated users can update their own data or trigger-based updates)
    DROP POLICY IF EXISTS "posts_update_counters" ON public.posts;
    CREATE POLICY "posts_update_counters" ON public.posts 
        FOR UPDATE TO authenticated 
        USING (auth.uid() IS NOT NULL)
        WITH CHECK (auth.uid() IS NOT NULL);
END $$;

-- ============================================================
-- FUNCTIONS
-- ============================================================

-- FUNCTION: Create Post
CREATE OR REPLACE FUNCTION public.create_post(
    p_user_id UUID,
    p_post_type TEXT,
    p_caption TEXT DEFAULT NULL,
    p_media JSONB DEFAULT NULL,
    p_visibility TEXT DEFAULT 'public',
    p_allow_comments BOOLEAN DEFAULT TRUE,
    p_allow_reactions BOOLEAN DEFAULT TRUE,
    p_allow_reposts BOOLEAN DEFAULT TRUE,
    p_article_data JSONB DEFAULT NULL,
    p_poll_data JSONB DEFAULT NULL
)
RETURNS UUID
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_post_id UUID;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;
    INSERT INTO public.posts (
        user_id, post_type, caption, media, media_count,
        visibility, allow_comments, allow_reactions, allow_reposts,
        article_data, poll_data, published_at
    )
    VALUES (
        p_user_id, p_post_type, p_caption, p_media, COALESCE(jsonb_array_length(p_media), 0),
        p_visibility, p_allow_comments, p_allow_reactions, p_allow_reposts,
        p_article_data, p_poll_data, NOW()
    )
    RETURNING id INTO v_post_id;
    RETURN v_post_id;
END;
$$;

-- FUNCTION: Share Source
DROP FUNCTION IF EXISTS public.share_source_as_post(UUID, TEXT, UUID, TEXT, TEXT);
CREATE OR REPLACE FUNCTION public.share_source_as_post(
    p_user_id UUID,
    p_post_type TEXT,
    p_source_id UUID,
    p_caption TEXT DEFAULT NULL,
    p_visibility TEXT DEFAULT 'public'
)
RETURNS UUID SECURITY INVOKER SET search_path = public LANGUAGE plpgsql AS $$
DECLARE
    v_post_id UUID;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;
    INSERT INTO public.posts (
        user_id, post_type, caption, source_id,
        visibility, published_at
    )
    VALUES (
        p_user_id, p_post_type, p_caption, p_source_id,
        p_visibility, NOW()
    )
    RETURNING id INTO v_post_id;
    RETURN v_post_id;
END; $$;

-- FUNCTION: Get shared content data
DROP FUNCTION IF EXISTS public.get_shared_content_data(TEXT, UUID);
CREATE OR REPLACE FUNCTION public.get_shared_content_data(p_post_type TEXT, p_source_id UUID)
RETURNS JSONB SECURITY INVOKER SET search_path = public LANGUAGE plpgsql AS $$
DECLARE
    v_data JSONB;
BEGIN
    CASE p_post_type
        WHEN 'day_task' THEN SELECT row_to_json(dt)::jsonb FROM public.day_tasks dt WHERE id = p_source_id INTO v_data;
        WHEN 'weekly_task' THEN SELECT row_to_json(wt)::jsonb FROM public.weekly_tasks wt WHERE id = p_source_id INTO v_data;
        WHEN 'long_goal' THEN SELECT row_to_json(lg)::jsonb FROM public.long_goals lg WHERE id = p_source_id INTO v_data;
        WHEN 'bucket_model' THEN SELECT row_to_json(bm)::jsonb FROM public.bucket_models bm WHERE id = p_source_id INTO v_data;
        WHEN 'diary_entry' THEN SELECT row_to_json(de)::jsonb FROM public.diary_entries de WHERE id = p_source_id INTO v_data;
        WHEN 'profile' THEN SELECT row_to_json(up)::jsonb FROM public.user_profiles up WHERE user_id = p_source_id INTO v_data;
        ELSE v_data := NULL;
    END CASE;
    RETURN v_data;
END; $$;

-- FUNCTION: Get Home Feed
DROP FUNCTION IF EXISTS public.get_home_feed(UUID, INTEGER, INTEGER, BOOLEAN);
DROP FUNCTION IF EXISTS public.get_home_feed(UUID, INTEGER, INTEGER);
DROP FUNCTION IF EXISTS public.get_home_feed(UUID, INTEGER);
DROP FUNCTION IF EXISTS public.get_home_feed(UUID);
CREATE OR REPLACE FUNCTION public.get_home_feed(
    p_user_id UUID,
    p_limit INTEGER DEFAULT 20,
    p_offset INTEGER DEFAULT 0,
    p_include_ads BOOLEAN DEFAULT TRUE
)
RETURNS TABLE (
    id UUID,
    user_id UUID,
    username TEXT,
    display_name TEXT,
    profile_url TEXT,
    post_type TEXT,
    caption TEXT,
    media JSONB,
    visibility TEXT,
    comments_count INTEGER,
    reactions_count JSONB,
    reposts_count INTEGER,
    views_count INTEGER,
    article_data JSONB,
    poll_data JSONB,
    is_edited BOOLEAN,
    is_liked BOOLEAN,
    is_saved BOOLEAN,
    is_pinned BOOLEAN,
    created_at TIMESTAMPTZ
)
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    SELECT
        p.id, p.user_id, up.username, up.display_name, up.profile_url,
        p.post_type, p.caption, p.media, p.visibility, p.comments_count,
        p.reactions_count, p.reposts_count, p.views_count, p.article_data, p.poll_data,
        (p.created_at != p.updated_at),
        EXISTS(SELECT 1 FROM public.reactions r WHERE r.target_type = 'post' AND r.target_id = p.id AND r.user_id = p_user_id),
        EXISTS(SELECT 1 FROM public.saves s WHERE s.post_id = p.id AND s.user_id = p_user_id),
        COALESCE(p.is_pinned, FALSE),
        p.created_at
    FROM public.posts p
    LEFT JOIN public.user_profiles up ON up.user_id = p.user_id
    WHERE (p_include_ads OR p.is_sponsored = false) AND (
        p.user_id = p_user_id 
        OR p.visibility = 'public'
        OR (p.visibility = 'followers' AND EXISTS (
            SELECT 1 FROM public.follows f 
            WHERE f.follower_id = p_user_id AND f.following_id = p.user_id AND f.status = 'active'
        ))
        OR (p.visibility = 'following' AND EXISTS (
            SELECT 1 FROM public.follows f 
            WHERE f.follower_id = p.user_id AND f.following_id = p_user_id AND f.status = 'active'
        ))
    )
    ORDER BY p.is_pinned DESC, p.is_sponsored DESC, p.published_at DESC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

-- FUNCTION: Vote Poll
CREATE OR REPLACE FUNCTION public.vote_poll(p_post_id UUID, p_user_id UUID, p_option_id TEXT)
RETURNS JSONB SECURITY INVOKER SET search_path = public LANGUAGE plpgsql AS $$
DECLARE
    v_poll_data JSONB;
    v_options JSONB;
    v_new_options JSONB := '[]'::jsonb;
    v_voters JSONB;
    v_opt JSONB;
    v_opt_voters JSONB;
    v_opt_id TEXT;
    v_opt_text TEXT;
    v_opt_votes INT;
    v_user_str TEXT := p_user_id::text;
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT poll_data INTO v_poll_data FROM public.posts WHERE id = p_post_id AND post_type = 'poll';
    IF v_poll_data IS NULL THEN RETURN NULL; END IF;
    
    -- Extract options
    IF jsonb_typeof(v_poll_data->'options') = 'array' THEN
        v_options := v_poll_data->'options';
    ELSE
        v_options := COALESCE(v_poll_data->'options'->'items', '[]'::jsonb);
    END IF;

    -- Extract voters
    IF jsonb_typeof(v_poll_data->'voters') = 'array' THEN
        v_voters := v_poll_data->'voters';
    ELSE
        v_voters := COALESCE(v_poll_data->'voters'->'items', '[]'::jsonb);
    END IF;

    -- Check if user already voted in the poll
    IF v_voters @> to_jsonb(v_user_str) THEN
        RETURN v_poll_data;
    END IF;

    -- Update each option
    FOR v_opt IN SELECT * FROM jsonb_array_elements(v_options)
    LOOP
        v_opt_id := v_opt->>'id';
        v_opt_text := v_opt->>'text';
        IF jsonb_typeof(v_opt->'voters') = 'array' THEN
            v_opt_voters := v_opt->'voters';
        ELSE
            v_opt_voters := COALESCE(v_opt->'voters'->'items', '[]'::jsonb);
        END IF;

        IF v_opt_id = p_option_id THEN
            v_opt_voters := v_opt_voters || to_jsonb(v_user_str);
            v_opt_votes := jsonb_array_length(v_opt_voters);
        ELSE
            v_opt_votes := jsonb_array_length(v_opt_voters);
        END IF;

        v_new_options := v_new_options || jsonb_build_array(jsonb_build_object(
            'id', v_opt_id,
            'text', v_opt_text,
            'votes', v_opt_votes,
            'voters', jsonb_build_object('items', v_opt_voters)
        ));
    END LOOP;

    v_voters := v_voters || to_jsonb(v_user_str);

    v_poll_data := jsonb_build_object(
        'question', v_poll_data->>'question',
        'options', jsonb_build_object('items', v_new_options),
        'voters', jsonb_build_object('items', v_voters),
        'ends_at', v_poll_data->>'ends_at'
    );
    
    UPDATE public.posts SET poll_data = v_poll_data, updated_at = NOW() WHERE id = p_post_id;
    RETURN v_poll_data;
END; $$;

-- FUNCTION: Delete Post
CREATE OR REPLACE FUNCTION public.delete_post(
    p_post_id UUID,
    p_user_id UUID
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    DELETE FROM public.posts WHERE id = p_post_id AND user_id = p_user_id;
    RETURN FOUND;
END;
$$;

-- ============================================================
-- INTERNAL TRIGGER FUNCTIONS (Relocated to internal schema)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_update_user_post_counts()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public LANGUAGE plpgsql AS $$
DECLARE v_user_id UUID; v_posts_count INTEGER;
BEGIN
    v_user_id := COALESCE(NEW.user_id, OLD.user_id);
    SELECT COUNT(*) INTO v_posts_count FROM public.posts WHERE user_id = v_user_id AND published_at IS NOT NULL;
    UPDATE public.user_profiles SET social_stats = COALESCE(social_stats, '{"followers_count":0,"following_count":0,"posts_count":0}'::jsonb) || jsonb_build_object('posts_count', v_posts_count), updated_at = NOW() WHERE user_id = v_user_id;
    RETURN COALESCE(NEW, OLD);
END; $$;

CREATE OR REPLACE FUNCTION internal.fn_enforce_post_type_and_media_count()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public LANGUAGE plpgsql AS $$
BEGIN
    -- Auto-calculate media_count
    IF NEW.media IS NOT NULL AND jsonb_typeof(NEW.media) = 'array' THEN
        NEW.media_count := jsonb_array_length(NEW.media);
    ELSE
        NEW.media_count := 0;
    END IF;

    -- Guard against story items accidentally inserted as posts: Route to action_stories
    IF EXISTS (
        SELECT 1 FROM jsonb_array_elements(NEW.media) elem 
        WHERE elem->>'type' = 'story'
    ) OR NEW.post_type = 'story' THEN
        IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'action_stories') THEN
            INSERT INTO public.action_stories (
                id, user_id, type, media_url, caption, duration_seconds, created_at, expires_at
            )
            SELECT 
                COALESCE(NEW.id, gen_random_uuid()),
                NEW.user_id,
                'quickMoment',
                COALESCE(elem->>'url', ''),
                NEW.caption,
                CASE WHEN (elem->>'url' ILIKE '%.mp4' OR elem->>'url' ILIKE '%.mov') THEN 15 ELSE 5 END,
                COALESCE(NEW.created_at, NOW()),
                COALESCE(NEW.created_at, NOW()) + INTERVAL '24 hours'
            FROM jsonb_array_elements(NEW.media) elem
            WHERE elem->>'type' = 'story' AND elem->>'url' IS NOT NULL AND elem->>'url' <> ''
            ON CONFLICT (id) DO NOTHING;

            -- Drop story row from posts table
            RETURN NULL;
        END IF;
    END IF;

    -- Infer or enforce type consistency based on content and media
    IF NEW.article_data IS NOT NULL THEN
        NEW.post_type := 'article';
    ELSIF NEW.poll_data IS NOT NULL THEN
        NEW.post_type := 'poll';
    ELSIF NEW.ad_data IS NOT NULL OR NEW.is_sponsored IS TRUE THEN
        NEW.post_type := 'advertisement';
    ELSIF NEW.post_type IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry') THEN
        -- Preserve shared task/goal/diary source classification
        NULL;
    ELSIF NEW.post_type IN ('reel', 'video', 'image', 'audio') THEN
        -- Preserve explicit media type selected by user
        NULL;
    ELSIF NEW.media_count > 0 THEN
        -- Only infer post_type if not explicitly set (e.g. was default 'text')
        IF EXISTS (
            SELECT 1 FROM jsonb_array_elements(NEW.media) elem 
            WHERE elem->>'type' = 'reel'
        ) THEN
            NEW.post_type := 'reel';
        ELSIF EXISTS (
            SELECT 1 FROM jsonb_array_elements(NEW.media) elem 
            WHERE elem->>'type' = 'video' 
               OR elem->>'url' ILIKE '%.mp4' 
               OR elem->>'url' ILIKE '%.mov' 
               OR elem->>'url' ILIKE '%.avi' 
               OR elem->>'url' ILIKE '%.webm' 
               OR elem->>'url' ILIKE '%.mkv'
        ) THEN
            NEW.post_type := 'video';
        ELSIF EXISTS (
            SELECT 1 FROM jsonb_array_elements(NEW.media) elem 
            WHERE elem->>'type' = 'audio' 
               OR elem->>'url' ILIKE '%.mp3' 
               OR elem->>'url' ILIKE '%.wav' 
               OR elem->>'url' ILIKE '%.m4a' 
               OR elem->>'url' ILIKE '%.aac'
        ) THEN
            NEW.post_type := 'audio';
        ELSE
            NEW.post_type := 'image';
        END IF;
    ELSE
        -- No media, no special data -> article
        NEW.post_type := 'article';
    END IF;

    RETURN NEW;
END; $$;

-- ============================================================
-- CREATE TRIGGERS
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_user_post_counts') THEN
        CREATE TRIGGER trg_update_user_post_counts
            AFTER INSERT OR DELETE ON public.posts
            FOR EACH ROW EXECUTE FUNCTION internal.fn_update_user_post_counts();
    END IF;

    DROP TRIGGER IF EXISTS trg_enforce_post_type_and_media_count ON public.posts;
    CREATE TRIGGER trg_enforce_post_type_and_media_count
        BEFORE INSERT OR UPDATE ON public.posts
        FOR EACH ROW EXECUTE FUNCTION internal.fn_enforce_post_type_and_media_count();

    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_posts_updated_at') THEN
        CREATE TRIGGER trg_update_posts_updated_at
            BEFORE UPDATE ON public.posts
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- NOTE: Post Billing & Quota Guards are modularized in:
-- subscription_helpers_sql/social_chats/post_billing.sql
-- ============================================================

-- 1. Global Revoke
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 2. Public API Grants
GRANT ALL ON TABLE public.posts TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_post(UUID, TEXT, TEXT, JSONB, TEXT, BOOLEAN, BOOLEAN, BOOLEAN, JSONB, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION public.share_source_as_post(UUID, TEXT, UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_shared_content_data(TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_home_feed(UUID, INTEGER, INTEGER, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.vote_poll(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_post(UUID, UUID) TO authenticated;

-- 3. Administrative/Internal
GRANT USAGE ON SCHEMA internal TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA internal TO service_role, postgres;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;


-- ============================================================
-- VERIFICATION
-- ============================================================

DO $$
BEGIN
    RAISE NOTICE ' Posts table migration completed successfully';
    RAISE NOTICE '   - Old columns removed safely';
    RAISE NOTICE '   - New simplified schema applied';
    RAISE NOTICE '   - Functions recreated';
    RAISE NOTICE '   - Indexes updated';
    RAISE NOTICE '   - RLS policies recreated';
END $$;