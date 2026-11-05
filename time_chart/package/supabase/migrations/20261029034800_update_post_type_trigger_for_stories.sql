-- Update trigger function to allow story posts
CREATE OR REPLACE FUNCTION internal.fn_enforce_post_type_and_media_count()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public LANGUAGE plpgsql AS $$
BEGIN
    -- Auto-calculate media_count
    IF NEW.media IS NOT NULL AND jsonb_typeof(NEW.media) = 'array' THEN
        NEW.media_count := jsonb_array_length(NEW.media);
    ELSE
        NEW.media_count := 0;
    END IF;

    -- If explicitly marked as story, preserve story post_type
    IF NEW.post_type = 'story' THEN
        RETURN NEW;
    END IF;

    -- Infer or enforce type consistency based on content and media
    IF NEW.article_data IS NOT NULL THEN
        NEW.post_type := 'article';
    ELSIF NEW.poll_data IS NOT NULL THEN
        NEW.post_type := 'poll';
    ELSIF NEW.ad_data IS NOT NULL OR NEW.is_sponsored IS TRUE THEN
        NEW.post_type := 'advertisement';
    ELSIF NEW.post_type IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 'story') THEN
        -- Preserve classification
        NULL;
    ELSIF NEW.media IS NOT NULL AND jsonb_typeof(NEW.media) = 'array' AND jsonb_array_length(NEW.media) > 0 THEN
        IF EXISTS (
            SELECT 1 FROM jsonb_array_elements(NEW.media) elem 
            WHERE elem->>'type' = 'video'
        ) THEN
            NEW.post_type := 'video';
        ELSIF EXISTS (
            SELECT 1 FROM jsonb_array_elements(NEW.media) elem 
            WHERE elem->>'type' = 'audio'
        ) THEN
            NEW.post_type := 'audio';
        ELSE
            NEW.post_type := 'image';
        END IF;
    ELSE
        NEW.post_type := 'article';
    END IF;

    RETURN NEW;
END; $$;

-- Insert the user stories directly into posts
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
) VALUES 
(
    '1bdb2108-43dd-4b5c-a51f-69d533507721',
    '69dfd9e1-2728-4263-8704-4e57cec4ac2a',
    'story',
    '🤖 AI is changing the way we work! 🚀\n\nWill AI replace jobs or create new opportunities? 👀\n\nWatch till the end and tell me what you think! 👇🔥\n\n#AI #ArtificialIntelligence #TechTok #FutureOfWork #Technology #Innovation #MachineLearning #Business #AIFuture #DigitalTransformation #LearnOnTikTok #TikTokIndia #FYP #ForYou #Viral #Trending',
    '[{"id":"","url":"69dfd9e1-2728-4263-8704-4e57cec4ac2a/1bdb2108-43dd-4b5c-a51f-69d533507721/social/195105e307ef4622.jpg","type":"image","thumbnail":null}]'::jsonb,
    1,
    '{"story_type":"quickMoment","duration_seconds":5}'::jsonb,
    'public',
    0,
    '{"total":0}'::jsonb,
    '2026-10-28 21:51:36.308803+00',
    '2026-10-28 21:51:36.308803+00',
    NOW()
),
(
    '7b2c54ac-b346-4045-92c6-0f2994bc697a',
    '69dfd9e1-2728-4263-8704-4e57cec4ac2a',
    'story',
    '🤖 AI is changing the way we work! 🚀\n\nWill AI replace jobs or create new opportunities? 👀\n\nWatch till the end and tell me what you think! 👇🔥\n\n#AI #ArtificialIntelligence #TechTok #FutureOfWork #Technology #Innovation #MachineLearning #Business #AIFuture #DigitalTransformation #LearnOnTikTok #TikTokIndia #FYP #ForYou #Viral #Trending',
    '[{"id":"","url":"69dfd9e1-2728-4263-8704-4e57cec4ac2a/7b2c54ac-b346-4045-92c6-0f2994bc697a/social/7c4dbaee774868e2.mp4","type":"video","thumbnail":null}]'::jsonb,
    1,
    '{"story_type":"quickMoment","duration_seconds":15}'::jsonb,
    'public',
    0,
    '{"total":0}'::jsonb,
    '2026-10-28 21:41:37.188736+00',
    '2026-10-28 21:41:37.188736+00',
    NOW()
)
ON CONFLICT (id) DO UPDATE SET
    post_type = EXCLUDED.post_type,
    media = EXCLUDED.media,
    article_data = EXCLUDED.article_data,
    updated_at = NOW();
