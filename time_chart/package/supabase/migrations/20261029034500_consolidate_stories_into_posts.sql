-- ============================================================
-- CONSOLIDATE STORIES INTO POSTS TABLE (MINIMUM TABLE ARCHITECTURE)
-- ============================================================

-- 1. Migrate action_stories into posts table
INSERT INTO public.posts (
    id,
    user_id,
    post_type,
    caption,
    media,
    media_count,
    article_data,
    visibility,
    views_count,
    reactions_count,
    created_at,
    published_at,
    updated_at
)
SELECT 
    s.id,
    s.user_id,
    'story' AS post_type,
    s.caption,
    jsonb_build_array(
        jsonb_build_object(
            'id', '',
            'url', s.media_url,
            'type', CASE WHEN s.media_url ILIKE '%.mp4' OR s.media_url ILIKE '%.mov' THEN 'video' ELSE 'image' END,
            'thumbnail', null
        )
    ) AS media,
    1 AS media_count,
    jsonb_build_object(
        'story_type', s.type,
        'duration_seconds', s.duration_seconds,
        'task_title', s.task_title,
        'completion_percentage', s.completion_percentage
    ) || COALESCE(s.metadata, '{}'::jsonb) AS article_data,
    'public' AS visibility,
    COALESCE(s.views_count, 0) AS views_count,
    jsonb_build_object('total', COALESCE(s.cheers_count, 0)) AS reactions_count,
    s.created_at,
    s.created_at AS published_at,
    NOW() AS updated_at
FROM public.action_stories s
ON CONFLICT (id) DO UPDATE SET
    post_type = EXCLUDED.post_type,
    media = EXCLUDED.media,
    article_data = EXCLUDED.article_data,
    updated_at = NOW();

-- 2. Migrate story_interactions into post_views and reactions
INSERT INTO public.post_views (
    id, post_id, user_id, view_date, view_source, completed, created_at, updated_at
)
SELECT 
    si.id,
    si.story_id AS post_id,
    si.viewer_id AS user_id,
    (si.created_at)::date AS view_date,
    'story' AS view_source,
    TRUE AS completed,
    si.created_at,
    si.created_at AS updated_at
FROM public.story_interactions si
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.reactions (
    id, user_id, target_type, target_id, reaction_type, created_at, updated_at
)
SELECT 
    gen_random_uuid(),
    si.viewer_id AS user_id,
    'post' AS target_type,
    si.story_id AS target_id,
    si.cheer_emoji AS reaction_type,
    si.created_at,
    si.created_at AS updated_at
FROM public.story_interactions si
WHERE si.cheer_emoji IS NOT NULL
ON CONFLICT DO NOTHING;

-- 3. Drop redundant tables (PostgreSQL CASCADE automatically unpublishes them)
DROP TABLE IF EXISTS public.story_interactions CASCADE;
DROP TABLE IF EXISTS public.action_stories CASCADE;
