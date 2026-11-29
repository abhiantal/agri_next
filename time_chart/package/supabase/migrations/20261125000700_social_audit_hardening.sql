-- ============================================================================
-- MIGRATION: 20261125000700_social_audit_hardening.sql
-- Purpose  : Security, RLS, RPC & trigger hardening for the Social module
--            (posts, comments, follows, reactions, saves, post_views,
--             post_reposts, community_reports, story_notifications).
-- Idempotent & non-destructive (no drops of tables, columns, or signatures).
-- ============================================================================

-- 1. POSTS: Tighten RLS, drop open counter-update bypass, replace raw updates
--           with audited SECURITY DEFINER RPCs, and harden grants.
DO $$
BEGIN
    DROP POLICY IF EXISTS "posts_update_counters" ON public.posts;
    DROP POLICY IF EXISTS "posts_update_own" ON public.posts;
    CREATE POLICY "posts_update_own" ON public.posts
        FOR UPDATE TO authenticated
        USING (auth.uid() = user_id)
        WITH CHECK (auth.uid() = user_id);
END $$;

REVOKE ALL ON TABLE public.posts FROM PUBLIC;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.posts TO authenticated;
GRANT ALL ON TABLE public.posts TO service_role;

CREATE OR REPLACE FUNCTION public.vote_poll(
    p_post_id UUID,
    p_user_id UUID,
    p_option_id TEXT
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, pg_catalog, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_poll_data JSONB;
    v_visibility TEXT;
    v_author_id UUID;
    v_options JSONB;
    v_new_options JSONB := '[]'::jsonb;
    v_voters JSONB;
    v_opt JSONB;
    v_opt_voters JSONB;
    v_opt_id TEXT;
    v_opt_text TEXT;
    v_opt_votes INT;
    v_user_str TEXT := p_user_id::text;
    v_option_found BOOLEAN := false;
    v_ends_at_text TEXT;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT poll_data, visibility, user_id
    INTO v_poll_data, v_visibility, v_author_id
    FROM public.posts
    WHERE id = p_post_id AND post_type = 'poll';

    IF v_poll_data IS NULL THEN
        RETURN NULL;
    END IF;

    -- Enforce post visibility before allowing vote
    IF auth.role() != 'service_role' AND v_author_id != p_user_id THEN
        IF v_visibility = 'private' THEN
            RAISE EXCEPTION 'Unauthorized';
        ELSIF v_visibility = 'followers' AND NOT EXISTS (
            SELECT 1 FROM public.follows f
            WHERE f.follower_id = p_user_id
              AND f.following_id = v_author_id
              AND f.status = 'active'
        ) THEN
            RAISE EXCEPTION 'Unauthorized';
        ELSIF v_visibility = 'following' AND NOT EXISTS (
            SELECT 1 FROM public.follows f
            WHERE f.follower_id = v_author_id
              AND f.following_id = p_user_id
              AND f.status = 'active'
        ) THEN
            RAISE EXCEPTION 'Unauthorized';
        END IF;
    END IF;

    v_ends_at_text := NULLIF(BTRIM(v_poll_data->>'ends_at'), '');
    IF v_ends_at_text IS NOT NULL AND v_ends_at_text ~ '^\d{4}-' AND v_ends_at_text::timestamptz < NOW() THEN
        RAISE EXCEPTION 'Poll has ended';
    END IF;

    IF jsonb_typeof(v_poll_data->'options') = 'array' THEN
        v_options := v_poll_data->'options';
    ELSE
        v_options := COALESCE(v_poll_data->'options'->'items', '[]'::jsonb);
    END IF;

    IF jsonb_typeof(v_poll_data->'voters') = 'array' THEN
        v_voters := v_poll_data->'voters';
    ELSE
        v_voters := COALESCE(v_poll_data->'voters'->'items', '[]'::jsonb);
    END IF;

    IF v_voters @> to_jsonb(v_user_str) THEN
        RETURN v_poll_data;
    END IF;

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
            v_option_found := true;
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

    IF NOT v_option_found THEN
        RAISE EXCEPTION 'Invalid poll option';
    END IF;

    v_voters := v_voters || to_jsonb(v_user_str);

    v_poll_data := jsonb_build_object(
        'question', v_poll_data->>'question',
        'options', jsonb_build_object('items', v_new_options),
        'voters', jsonb_build_object('items', v_voters),
        'ends_at', v_poll_data->>'ends_at',
        'allow_multiple', COALESCE((v_poll_data->>'allow_multiple')::boolean, false)
    );

    UPDATE public.posts
    SET poll_data = v_poll_data, updated_at = NOW()
    WHERE id = p_post_id;

    RETURN v_poll_data;
END;
$$;

CREATE OR REPLACE FUNCTION public.increment_post_shares(p_post_id UUID)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, pg_catalog, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_shares_count INTEGER;
BEGIN
    IF auth.role() != 'service_role' AND v_uid IS NULL THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    UPDATE public.posts p
    SET shares_count = COALESCE(p.shares_count, 0) + 1,
        updated_at = NOW()
    WHERE p.id = p_post_id
      AND (
          auth.role() = 'service_role'
          OR p.user_id = v_uid
          OR p.visibility = 'public'
          OR (
              p.visibility = 'followers' AND EXISTS (
                  SELECT 1 FROM public.follows f
                  WHERE f.follower_id = v_uid
                    AND f.following_id = p.user_id
                    AND f.status = 'active'
              )
          )
          OR (
              p.visibility = 'following' AND EXISTS (
                  SELECT 1 FROM public.follows f
                  WHERE f.follower_id = p.user_id
                    AND f.following_id = v_uid
                    AND f.status = 'active'
              )
          )
      )
    RETURNING p.shares_count INTO v_shares_count;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Post not found or unauthorized';
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'post_id', p_post_id,
        'shares_count', v_shares_count
    );
END;
$$;

REVOKE EXECUTE ON FUNCTION public.vote_poll(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.vote_poll(UUID, UUID, TEXT) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.increment_post_shares(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.increment_post_shares(UUID) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.create_post(UUID, TEXT, TEXT, JSONB, TEXT, BOOLEAN, BOOLEAN, BOOLEAN, JSONB, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_post(UUID, TEXT, TEXT, JSONB, TEXT, BOOLEAN, BOOLEAN, BOOLEAN, JSONB, JSONB) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.share_source_as_post(UUID, TEXT, UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.share_source_as_post(UUID, TEXT, UUID, TEXT, TEXT) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.get_shared_content_data(TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_shared_content_data(TEXT, UUID) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.get_home_feed(UUID, INTEGER, INTEGER, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_home_feed(UUID, INTEGER, INTEGER, BOOLEAN) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.delete_post(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_post(UUID, UUID) TO authenticated, service_role;

-- 2. COMMENTS: Drop open counter-update policy, normalize policies & grants,
--              add auth.uid() checks, convert moderation/reaction RPCs to
--              SECURITY DEFINER, and fix delete_comment RETURNS BOOLEAN bug.
DO $$
BEGIN
    DROP POLICY IF EXISTS "comments_update_counters" ON public.comments;
    DROP POLICY IF EXISTS "comments_select_post_visible" ON public.comments;
    CREATE POLICY "comments_select_post_visible" ON public.comments
        FOR SELECT USING (
            EXISTS (
                SELECT 1 FROM public.posts p
                WHERE p.id = comments.post_id
                AND p.published_at IS NOT NULL
                AND (
                    p.visibility = 'public'
                    OR p.user_id = auth.uid()
                    OR (
                        p.visibility = 'followers'
                        AND EXISTS (
                            SELECT 1 FROM public.follows f
                            WHERE f.follower_id = auth.uid()
                            AND f.following_id = p.user_id
                            AND f.status = 'active'
                        )
                    )
                    OR (
                        p.visibility = 'following'
                        AND EXISTS (
                            SELECT 1 FROM public.follows f
                            WHERE f.follower_id = p.user_id
                            AND f.following_id = auth.uid()
                            AND f.status = 'active'
                        )
                    )
                )
            )
        );

    DROP POLICY IF EXISTS "comments_select_own" ON public.comments;
    CREATE POLICY "comments_select_own" ON public.comments
        FOR SELECT USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "comments_insert_own" ON public.comments;
    CREATE POLICY "comments_insert_own" ON public.comments
        FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "comments_update_own" ON public.comments;
    CREATE POLICY "comments_update_own" ON public.comments
        FOR UPDATE USING (auth.uid() = user_id)
        WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "comments_delete_own" ON public.comments;
    CREATE POLICY "comments_delete_own" ON public.comments
        FOR DELETE USING (auth.uid() = user_id);
END $$;

REVOKE ALL ON TABLE public.comments FROM PUBLIC;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.comments TO authenticated;
GRANT ALL ON TABLE public.comments TO service_role;
GRANT SELECT ON TABLE public.comments TO anon;

CREATE OR REPLACE FUNCTION public.get_post_comments(
    p_post_id UUID,
    p_requesting_user_id UUID,
    p_sort_by TEXT DEFAULT 'newest',
    p_limit INTEGER DEFAULT 50,
    p_offset INTEGER DEFAULT 0,
    p_parent_comment_id UUID DEFAULT NULL
)
RETURNS TABLE (
    comment_id UUID,
    user_id UUID,
    username TEXT,
    display_name TEXT,
    profile_url TEXT,
    content TEXT,
    media JSONB,
    parent_comment_id UUID,
    reply_to_user_id UUID,
    reply_to_username TEXT,
    reply_to_display_name TEXT,
    thread_depth INTEGER,
    thread_path TEXT,
    reactions_count JSONB,
    replies_count INTEGER,
    is_edited BOOLEAN,
    is_by_author BOOLEAN,
    is_pinned BOOLEAN,
    is_liked BOOLEAN,
    is_disliked BOOLEAN,
    created_at TIMESTAMPTZ
)
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_requesting_user_id IS NOT NULL
       AND auth.role() != 'service_role'
       AND p_requesting_user_id != auth.uid() THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    SELECT
        c.id as comment_id,
        c.user_id,
        up.username,
        up.display_name,
        up.profile_url,
        CASE
            WHEN c.is_deleted THEN '[Comment deleted]'
            WHEN c.is_hidden AND c.user_id IS DISTINCT FROM p_requesting_user_id THEN '[Comment hidden]'
            ELSE c.content
        END as content,
        CASE WHEN c.is_deleted OR c.is_hidden THEN NULL ELSE c.media END as media,
        c.parent_comment_id,
        c.reply_to_user_id,
        rtu.username as reply_to_username,
        rtu.display_name as reply_to_display_name,
        c.thread_depth,
        c.thread_path,
        c.reactions_count,
        c.replies_count,
        c.is_edited,
        c.is_by_author,
        c.is_pinned,
        COALESCE(p_requesting_user_id = ANY(c.liked_by_users), false) as is_liked,
        COALESCE(p_requesting_user_id = ANY(c.disliked_by_users), false) as is_disliked,
        c.created_at
    FROM public.comments c
    JOIN public.user_profiles up ON up.user_id = c.user_id
    LEFT JOIN public.user_profiles rtu ON rtu.user_id = c.reply_to_user_id
    WHERE c.post_id = p_post_id
    AND (
        p_parent_comment_id IS NULL
        OR c.thread_path LIKE (SELECT c2.thread_path FROM public.comments c2 WHERE c2.id = p_parent_comment_id) || '/%'
        OR c.id = p_parent_comment_id
    )
    ORDER BY
        c.is_pinned DESC,
        CASE p_sort_by
            WHEN 'oldest' THEN EXTRACT(EPOCH FROM c.created_at)
            WHEN 'newest' THEN -EXTRACT(EPOCH FROM c.created_at)
            WHEN 'top' THEN -(COALESCE((c.reactions_count->>'like')::numeric::int, 0))::double precision
            WHEN 'threaded' THEN 0
            ELSE -EXTRACT(EPOCH FROM c.created_at)
        END,
        CASE WHEN p_sort_by = 'threaded' THEN c.thread_path ELSE NULL END ASC NULLS LAST,
        c.created_at ASC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

CREATE OR REPLACE FUNCTION public.edit_comment(
    p_comment_id UUID,
    p_user_id UUID,
    p_content TEXT
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_content TEXT;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT content INTO v_old_content
    FROM public.comments
    WHERE id = p_comment_id AND user_id = p_user_id AND is_deleted = false;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found or unauthorized';
    END IF;

    IF v_old_content = p_content THEN
        RETURN true;
    END IF;

    UPDATE public.comments
    SET
        content = p_content,
        is_edited = true,
        edited_at = NOW(),
        updated_at = NOW()
    WHERE id = p_comment_id AND user_id = p_user_id;

    RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_comment(
    p_comment_id UUID,
    p_user_id UUID
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, pg_catalog, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_comment RECORD;
    v_is_post_author BOOLEAN;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT c.*, p.user_id as post_author_id
    INTO v_comment
    FROM public.comments c
    JOIN public.posts p ON p.id = c.post_id
    WHERE c.id = p_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found';
    END IF;

    v_is_post_author := (v_comment.post_author_id = p_user_id);

    IF v_comment.user_id != p_user_id AND NOT v_is_post_author THEN
        RAISE EXCEPTION 'Unauthorized to delete this comment';
    END IF;

    UPDATE public.comments
    SET is_deleted = true, updated_at = NOW()
    WHERE id = p_comment_id;

    UPDATE public.posts
    SET comments_count = (
        SELECT COUNT(*) FROM public.comments
        WHERE post_id = v_comment.post_id AND is_deleted = false
    )
    WHERE id = v_comment.post_id;

    RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION public.toggle_pin_comment(
    p_comment_id UUID,
    p_user_id UUID
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, pg_catalog, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_comment RECORD;
    v_is_pinned BOOLEAN;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT c.*, p.user_id as post_author_id
    INTO v_comment
    FROM public.comments c
    JOIN public.posts p ON p.id = c.post_id
    WHERE c.id = p_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found';
    END IF;

    IF v_comment.post_author_id != p_user_id THEN
        RAISE EXCEPTION 'Only the post author can pin comments';
    END IF;

    v_is_pinned := NOT v_comment.is_pinned;

    IF v_is_pinned THEN
        UPDATE public.comments
        SET is_pinned = false, updated_at = NOW()
        WHERE post_id = v_comment.post_id AND is_pinned = true;
    END IF;

    UPDATE public.comments
    SET is_pinned = v_is_pinned, updated_at = NOW()
    WHERE id = p_comment_id;

    RETURN jsonb_build_object(
        'success', true,
        'comment_id', p_comment_id,
        'is_pinned', v_is_pinned
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.hide_comment(
    p_comment_id UUID,
    p_user_id UUID,
    p_hide BOOLEAN DEFAULT TRUE
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, pg_catalog, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_post_author_id UUID;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT p.user_id INTO v_post_author_id
    FROM public.comments c
    JOIN public.posts p ON p.id = c.post_id
    WHERE c.id = p_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found';
    END IF;

    IF v_post_author_id != p_user_id THEN
        RAISE EXCEPTION 'Only the post author can hide comments';
    END IF;

    UPDATE public.comments
    SET is_hidden = p_hide, updated_at = NOW()
    WHERE id = p_comment_id;

    RETURN jsonb_build_object(
        'success', true,
        'comment_id', p_comment_id,
        'is_hidden', p_hide
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.like_comment(
    p_comment_id UUID,
    p_user_id UUID
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, pg_catalog, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_liked UUID[];
    v_disliked UUID[];
    v_is_liked BOOLEAN;
    v_likes INT;
    v_dislikes INT;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT
        COALESCE(liked_by_users, '{}'),
        COALESCE(disliked_by_users, '{}')
    INTO v_liked, v_disliked
    FROM public.comments
    WHERE id = p_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found';
    END IF;

    v_is_liked := (p_user_id = ANY(v_liked));

    IF v_is_liked THEN
        v_liked := array_remove(v_liked, p_user_id);
    ELSE
        v_liked := array_append(array_remove(v_liked, p_user_id), p_user_id);
        v_disliked := array_remove(v_disliked, p_user_id);
    END IF;

    v_likes := COALESCE(cardinality(v_liked), 0);
    v_dislikes := COALESCE(cardinality(v_disliked), 0);

    UPDATE public.comments
    SET liked_by_users = v_liked,
        disliked_by_users = v_disliked,
        reactions_count = jsonb_build_object(
            'like', v_likes,
            'dislike', v_dislikes,
            'total', v_likes + v_dislikes
        )
    WHERE id = p_comment_id;

    RETURN jsonb_build_object(
        'success', true,
        'is_liked', NOT v_is_liked,
        'like', v_likes,
        'dislike', v_dislikes,
        'total', v_likes + v_dislikes
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.dislike_comment(
    p_comment_id UUID,
    p_user_id UUID
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, pg_catalog, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_liked UUID[];
    v_disliked UUID[];
    v_is_disliked BOOLEAN;
    v_likes INT;
    v_dislikes INT;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT
        COALESCE(liked_by_users, '{}'),
        COALESCE(disliked_by_users, '{}')
    INTO v_liked, v_disliked
    FROM public.comments
    WHERE id = p_comment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found';
    END IF;

    v_is_disliked := (p_user_id = ANY(v_disliked));

    IF v_is_disliked THEN
        v_disliked := array_remove(v_disliked, p_user_id);
    ELSE
        v_disliked := array_append(array_remove(v_disliked, p_user_id), p_user_id);
        v_liked := array_remove(v_liked, p_user_id);
    END IF;

    v_likes := COALESCE(cardinality(v_liked), 0);
    v_dislikes := COALESCE(cardinality(v_disliked), 0);

    UPDATE public.comments
    SET liked_by_users = v_liked,
        disliked_by_users = v_disliked,
        reactions_count = jsonb_build_object(
            'like', v_likes,
            'dislike', v_dislikes,
            'total', v_likes + v_dislikes
        )
    WHERE id = p_comment_id;

    RETURN jsonb_build_object(
        'success', true,
        'is_disliked', NOT v_is_disliked,
        'like', v_likes,
        'dislike', v_dislikes,
        'total', v_likes + v_dislikes
    );
END;
$$;

REVOKE EXECUTE ON FUNCTION public.add_comment(UUID, UUID, TEXT, UUID, UUID[], TEXT[], JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.add_comment(UUID, UUID, TEXT, UUID, UUID[], TEXT[], JSONB) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.edit_comment(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.edit_comment(UUID, UUID, TEXT) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.delete_comment(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_comment(UUID, UUID) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.toggle_pin_comment(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.toggle_pin_comment(UUID, UUID) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.hide_comment(UUID, UUID, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.hide_comment(UUID, UUID, BOOLEAN) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.like_comment(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.like_comment(UUID, UUID) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.dislike_comment(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.dislike_comment(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_post_comments(UUID, UUID, TEXT, INTEGER, INTEGER, UUID) TO authenticated, anon, service_role;

-- 3. FOLLOWS: Fix IF NOT EXISTS policy bugs, allow target user to remove follower
--             on reject/block, enforce auth.uid() checks in RPCs, tighten grants.
DO $$
BEGIN
    DROP POLICY IF EXISTS "follows_select_own" ON public.follows;
    CREATE POLICY "follows_select_own" ON public.follows
        FOR SELECT USING (auth.uid() = follower_id OR auth.uid() = following_id);

    DROP POLICY IF EXISTS "follows_select_public_active" ON public.follows;
    CREATE POLICY "follows_select_public_active" ON public.follows
        FOR SELECT USING (status = 'active');

    DROP POLICY IF EXISTS "follows_insert_own" ON public.follows;
    CREATE POLICY "follows_insert_own" ON public.follows
        FOR INSERT WITH CHECK (auth.uid() = follower_id);

    DROP POLICY IF EXISTS "follows_update_own" ON public.follows;
    CREATE POLICY "follows_update_own" ON public.follows
        FOR UPDATE USING (auth.uid() = follower_id OR auth.uid() = following_id)
        WITH CHECK (auth.uid() = follower_id OR auth.uid() = following_id);

    DROP POLICY IF EXISTS "follows_delete_own" ON public.follows;
    CREATE POLICY "follows_delete_own" ON public.follows
        FOR DELETE USING (auth.uid() = follower_id OR auth.uid() = following_id);
END $$;

REVOKE ALL ON TABLE public.follows FROM PUBLIC;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.follows TO authenticated;
GRANT ALL ON TABLE public.follows TO service_role;

CREATE OR REPLACE FUNCTION public.toggle_follow(
    p_follower_id UUID,
    p_following_id UUID
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_existing RECORD;
    v_action TEXT;
    v_status TEXT;
    v_is_private BOOLEAN;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_follower_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_follower_id = p_following_id THEN
        RAISE EXCEPTION 'Cannot follow yourself';
    END IF;

    SELECT * INTO v_existing
    FROM public.follows
    WHERE follower_id = p_follower_id AND following_id = p_following_id;

    IF FOUND THEN
        IF v_existing.status = 'blocked' THEN
            RAISE EXCEPTION 'You are blocked by this user';
        END IF;

        DELETE FROM public.follows WHERE id = v_existing.id;
        v_action := 'unfollowed';
        v_status := NULL;
    ELSE
        SELECT NOT COALESCE(up.is_profile_public, true)
        INTO v_is_private
        FROM public.user_profiles up
        WHERE up.user_id = p_following_id;

        IF v_is_private THEN
            v_status := 'pending';
            v_action := 'requested';
        ELSE
            v_status := 'active';
            v_action := 'followed';
        END IF;

        INSERT INTO public.follows (follower_id, following_id, status)
        VALUES (p_follower_id, p_following_id, v_status);
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'action', v_action,
        'status', v_status,
        'follower_id', p_follower_id,
        'following_id', p_following_id
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.update_follow_relationship(
    p_follower_id UUID,
    p_following_id UUID,
    p_relationship TEXT,
    p_show_in_feed BOOLEAN DEFAULT NULL,
    p_notifications JSONB DEFAULT NULL
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_feed_priority INTEGER;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_follower_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    v_feed_priority := CASE p_relationship
        WHEN 'favorite' THEN 10
        WHEN 'close_friend' THEN 5
        WHEN 'follow' THEN 0
        WHEN 'muted' THEN -10
        WHEN 'restricted' THEN -5
        ELSE 0
    END;

    UPDATE public.follows
    SET
        relationship = p_relationship,
        show_in_feed = COALESCE(
            p_show_in_feed,
            CASE WHEN p_relationship = 'muted' THEN false ELSE true END
        ),
        feed_priority = v_feed_priority,
        notifications = COALESCE(p_notifications, notifications),
        updated_at = NOW()
    WHERE follower_id = p_follower_id
      AND following_id = p_following_id
      AND status = 'active';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Follow relationship not found';
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'relationship', p_relationship,
        'show_in_feed', COALESCE(p_show_in_feed, p_relationship != 'muted'),
        'feed_priority', v_feed_priority
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.block_user(
    p_user_id UUID,
    p_blocked_user_id UUID
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = public, pg_catalog, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_user_id = p_blocked_user_id THEN
        RAISE EXCEPTION 'Cannot block yourself';
    END IF;

    DELETE FROM public.follows
    WHERE follower_id = p_blocked_user_id AND following_id = p_user_id;

    INSERT INTO public.follows (follower_id, following_id, status, show_in_feed)
    VALUES (p_user_id, p_blocked_user_id, 'blocked', false)
    ON CONFLICT (follower_id, following_id)
    DO UPDATE SET status = 'blocked', show_in_feed = false, updated_at = NOW();

    RETURN jsonb_build_object(
        'success', true,
        'action', 'blocked',
        'blocked_user_id', p_blocked_user_id
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.unblock_user(
    p_user_id UUID,
    p_blocked_user_id UUID
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    DELETE FROM public.follows
    WHERE follower_id = p_user_id
      AND following_id = p_blocked_user_id
      AND status = 'blocked';

    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'message', 'User was not blocked');
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'action', 'unblocked',
        'unblocked_user_id', p_blocked_user_id
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_follow_suggestions(
    p_user_id UUID,
    p_limit INTEGER DEFAULT 20
)
RETURNS TABLE (
    user_id UUID,
    username TEXT,
    display_name TEXT,
    profile_url TEXT,
    user_info JSONB,
    mutual_followers_count INTEGER,
    reason TEXT
)
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    WITH my_following AS (
        SELECT following_id
        FROM public.follows
        WHERE follower_id = p_user_id AND status = 'active'
    ),
    blocked_ids AS (
        SELECT CASE WHEN follower_id = p_user_id THEN following_id ELSE follower_id END AS uid
        FROM public.follows
        WHERE (follower_id = p_user_id OR following_id = p_user_id) AND status = 'blocked'
    ),
    tier1_mutuals AS (
        SELECT
            f2.following_id AS suggested_user_id,
            COUNT(DISTINCT f2.follower_id)::integer AS mutual_count,
            'mutual_connections'::text AS reason,
            1 AS tier_priority
        FROM public.follows f2
        JOIN public.user_profiles up ON up.user_id = f2.following_id
        LEFT JOIN public.user_settings us ON us.user_id = f2.following_id
        WHERE f2.follower_id IN (SELECT following_id FROM my_following)
          AND f2.following_id != p_user_id
          AND f2.following_id NOT IN (SELECT following_id FROM my_following)
          AND f2.following_id NOT IN (SELECT uid FROM blocked_ids)
          AND f2.status = 'active'
          AND up.is_profile_public = true
          AND COALESCE((us.privacy->>'show_in_suggestions')::boolean, true) = true
        GROUP BY f2.following_id
    ),
    tier2_popular AS (
        SELECT
            up.user_id AS suggested_user_id,
            0::integer AS mutual_count,
            CASE
                WHEN COALESCE(up.score, 0) >= 50 THEN 'top_achiever'::text
                ELSE 'popular'::text
            END AS reason,
            2 AS tier_priority
        FROM public.user_profiles up
        LEFT JOIN public.user_settings us ON us.user_id = up.user_id
        WHERE up.user_id != p_user_id
          AND up.user_id NOT IN (SELECT following_id FROM my_following)
          AND up.user_id NOT IN (SELECT suggested_user_id FROM tier1_mutuals)
          AND up.user_id NOT IN (SELECT uid FROM blocked_ids)
          AND up.is_profile_public = true
          AND COALESCE((us.privacy->>'show_in_suggestions')::boolean, true) = true
        ORDER BY
            up.score DESC NULLS LAST,
            COALESCE((up.social_stats->>'followers_count')::integer, 0) DESC NULLS LAST,
            up.created_at DESC
        LIMIT p_limit
    ),
    combined_suggestions AS (
        SELECT * FROM tier1_mutuals
        UNION ALL
        SELECT * FROM tier2_popular
    )
    SELECT
        cs.suggested_user_id AS user_id,
        up.username,
        up.display_name,
        up.profile_url,
        jsonb_build_object(
            'bio', up.about,
            'is_verified', (up.badge_type IS NOT NULL AND up.badge_type != 'none'),
            'score', COALESCE(up.score, 0),
            'followers_count', COALESCE((up.social_stats->>'followers_count')::integer, 0)
        ) AS user_info,
        cs.mutual_count AS mutual_followers_count,
        cs.reason
    FROM combined_suggestions cs
    JOIN public.user_profiles up ON up.user_id = cs.suggested_user_id
    ORDER BY cs.tier_priority ASC, cs.mutual_count DESC
    LIMIT p_limit;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.toggle_follow(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.toggle_follow(UUID, UUID) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.respond_follow_request(UUID, UUID, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.respond_follow_request(UUID, UUID, BOOLEAN) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.update_follow_relationship(UUID, UUID, TEXT, BOOLEAN, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_follow_relationship(UUID, UUID, TEXT, BOOLEAN, JSONB) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.block_user(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.block_user(UUID, UUID) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.unblock_user(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unblock_user(UUID, UUID) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.check_follow_status(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_follow_status(UUID, UUID) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.get_follow_suggestions(UUID, INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_follow_suggestions(UUID, INTEGER) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_followers(UUID, UUID, INTEGER, INTEGER, TEXT) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_following(UUID, UUID, TEXT, INTEGER, INTEGER, TEXT) TO authenticated, anon, service_role;

-- 4. REACTIONS & POST_REPOSTS: Normalize policies & replace GRANT ALL.
DO $$
BEGIN
    DROP POLICY IF EXISTS "reactions_select_all" ON public.reactions;
    CREATE POLICY "reactions_select_all" ON public.reactions
        FOR SELECT USING (true);

    DROP POLICY IF EXISTS "reactions_insert_own" ON public.reactions;
    CREATE POLICY "reactions_insert_own" ON public.reactions
        FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "reactions_update_own" ON public.reactions;
    CREATE POLICY "reactions_update_own" ON public.reactions
        FOR UPDATE USING (auth.uid() = user_id)
        WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "reactions_delete_own" ON public.reactions;
    CREATE POLICY "reactions_delete_own" ON public.reactions
        FOR DELETE USING (auth.uid() = user_id);
END $$;

REVOKE ALL ON TABLE public.reactions FROM PUBLIC;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.reactions TO authenticated;
GRANT ALL ON TABLE public.reactions TO service_role;
REVOKE EXECUTE ON FUNCTION public.toggle_reaction(UUID, TEXT, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.toggle_reaction(UUID, TEXT, UUID, TEXT) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.get_reaction_users(TEXT, UUID, TEXT, INTEGER, INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_reaction_users(TEXT, UUID, TEXT, INTEGER, INTEGER) TO authenticated, service_role;

REVOKE ALL ON TABLE public.post_reposts FROM PUBLIC;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.post_reposts TO authenticated;
GRANT ALL ON TABLE public.post_reposts TO service_role;
GRANT SELECT ON TABLE public.post_reposts TO anon;

-- 5. SAVES: Normalize policies, add auth.uid() checks in mutation RPCs, tighten grants.
DO $$
BEGIN
    DROP POLICY IF EXISTS "saves_select_own" ON public.saves;
    CREATE POLICY "saves_select_own" ON public.saves
        FOR SELECT USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "saves_insert_own" ON public.saves;
    CREATE POLICY "saves_insert_own" ON public.saves
        FOR INSERT WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "saves_update_own" ON public.saves;
    CREATE POLICY "saves_update_own" ON public.saves
        FOR UPDATE USING (auth.uid() = user_id)
        WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "saves_delete_own" ON public.saves;
    CREATE POLICY "saves_delete_own" ON public.saves
        FOR DELETE USING (auth.uid() = user_id);
END $$;

REVOKE ALL ON TABLE public.saves FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.saves TO authenticated;
GRANT ALL ON TABLE public.saves TO service_role;

CREATE OR REPLACE FUNCTION public.move_save_to_collection(
    p_user_id UUID,
    p_save_id UUID,
    p_new_collection_name TEXT
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_collection TEXT;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT collection_name INTO v_old_collection
    FROM public.saves
    WHERE id = p_save_id AND user_id = p_user_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Save not found or unauthorized';
    END IF;

    UPDATE public.saves
    SET collection_name = p_new_collection_name
    WHERE id = p_save_id AND user_id = p_user_id;

    RETURN jsonb_build_object(
        'success', true,
        'save_id', p_save_id,
        'old_collection', v_old_collection,
        'new_collection', p_new_collection_name
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.update_save_note(
    p_user_id UUID,
    p_save_id UUID,
    p_note TEXT
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    UPDATE public.saves
    SET note = p_note
    WHERE id = p_save_id AND user_id = p_user_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Save not found or unauthorized';
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'save_id', p_save_id,
        'note', p_note
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.rename_collection(
    p_user_id UUID,
    p_old_name TEXT,
    p_new_name TEXT
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_updated INTEGER;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_old_name = 'All Saved' THEN
        RAISE EXCEPTION 'Cannot rename the default collection';
    END IF;

    UPDATE public.saves
    SET collection_name = p_new_name
    WHERE user_id = p_user_id AND collection_name = p_old_name;

    GET DIAGNOSTICS v_updated = ROW_COUNT;

    RETURN jsonb_build_object(
        'success', v_updated > 0,
        'old_name', p_old_name,
        'new_name', p_new_name,
        'items_updated', v_updated
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_collection(
    p_user_id UUID,
    p_collection_name TEXT,
    p_delete_saves BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_affected INTEGER;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_collection_name = 'All Saved' THEN
        RAISE EXCEPTION 'Cannot delete the default collection';
    END IF;

    IF p_delete_saves THEN
        DELETE FROM public.saves
        WHERE user_id = p_user_id AND collection_name = p_collection_name;
    ELSE
        UPDATE public.saves
        SET collection_name = 'All Saved'
        WHERE user_id = p_user_id AND collection_name = p_collection_name;
    END IF;

    GET DIAGNOSTICS v_affected = ROW_COUNT;

    RETURN jsonb_build_object(
        'success', true,
        'collection', p_collection_name,
        'action', CASE WHEN p_delete_saves THEN 'deleted_with_saves' ELSE 'moved_to_default' END,
        'items_affected', v_affected
    );
END;
$$;

REVOKE EXECUTE ON FUNCTION public.toggle_save(UUID, UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.toggle_save(UUID, UUID, TEXT, TEXT) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.get_saved_posts(UUID, TEXT, INTEGER, INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_saved_posts(UUID, TEXT, INTEGER, INTEGER) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.get_user_collections(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_user_collections(UUID) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.move_save_to_collection(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.move_save_to_collection(UUID, UUID, TEXT) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.update_save_note(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_save_note(UUID, UUID, TEXT) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.rename_collection(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rename_collection(UUID, TEXT, TEXT) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.delete_collection(UUID, TEXT, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_collection(UUID, TEXT, BOOLEAN) TO authenticated, service_role;

-- 6. POST_VIEWS: Tighten insert policy, add auth.uid() checks, revoke sensitive
--                RPCs and internal helpers from anon/PUBLIC.
DO $$
BEGIN
    DROP POLICY IF EXISTS "post_views_select_post_owner" ON public.post_views;
    CREATE POLICY "post_views_select_post_owner" ON public.post_views
        FOR SELECT USING (
            EXISTS (
                SELECT 1 FROM public.posts p
                WHERE p.id = post_views.post_id
                AND p.user_id = auth.uid()
            )
        );

    DROP POLICY IF EXISTS "post_views_select_own_views" ON public.post_views;
    CREATE POLICY "post_views_select_own_views" ON public.post_views
        FOR SELECT USING (auth.uid() = user_id);

    DROP POLICY IF EXISTS "post_views_insert_authenticated" ON public.post_views;
    CREATE POLICY "post_views_insert_authenticated" ON public.post_views
        FOR INSERT WITH CHECK (
            auth.uid() IS NOT NULL AND (user_id IS NULL OR user_id = auth.uid())
        );

    DROP POLICY IF EXISTS "post_views_update_own" ON public.post_views;
    CREATE POLICY "post_views_update_own" ON public.post_views
        FOR UPDATE USING (auth.uid() = user_id)
        WITH CHECK (auth.uid() = user_id);
END $$;

REVOKE ALL ON TABLE public.post_views FROM PUBLIC;
GRANT SELECT, INSERT, UPDATE ON TABLE public.post_views TO authenticated;
GRANT ALL ON TABLE public.post_views TO service_role;
GRANT SELECT, INSERT ON TABLE public.post_views TO anon;

CREATE OR REPLACE FUNCTION public.get_post_analytics(
    p_post_id UUID,
    p_user_id UUID,
    p_days INTEGER DEFAULT 30
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_post RECORD;
    v_result JSONB;
    v_daily_views JSONB;
    v_source_breakdown JSONB;
    v_device_breakdown JSONB;
    v_engagement JSONB;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT * INTO v_post
    FROM public.posts
    WHERE id = p_post_id AND user_id = p_user_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Post not found or unauthorized';
    END IF;

    SELECT jsonb_agg(
        jsonb_build_object(
            'date', day_data.view_date,
            'views', day_data.view_count,
            'unique_views', day_data.unique_count
        ) ORDER BY day_data.view_date
    ) INTO v_daily_views
    FROM (
        SELECT
            view_date,
            COUNT(*) as view_count,
            COUNT(DISTINCT user_id) as unique_count
        FROM public.post_views
        WHERE post_id = p_post_id
        AND view_date >= CURRENT_DATE - (p_days || ' days')::interval
        GROUP BY view_date
    ) day_data;

    SELECT jsonb_object_agg(
        COALESCE(source_data.view_source, 'unknown'),
        source_data.count
    ) INTO v_source_breakdown
    FROM (
        SELECT view_source, COUNT(*) as count
        FROM public.post_views
        WHERE post_id = p_post_id
        GROUP BY view_source
    ) source_data;

    SELECT jsonb_object_agg(
        COALESCE(device_data.device_type, 'unknown'),
        device_data.count
    ) INTO v_device_breakdown
    FROM (
        SELECT device_type, COUNT(*) as count
        FROM public.post_views
        WHERE post_id = p_post_id
        AND device_type IS NOT NULL
        GROUP BY device_type
    ) device_data;

    IF v_post.post_type = 'video' OR v_post.post_type = 'reel' THEN
        SELECT jsonb_build_object(
            'avg_watch_time', ROUND(AVG(view_duration_seconds)::numeric, 1),
            'avg_completion', ROUND(AVG(view_percent)::numeric, 1),
            'completed_count', COUNT(*) FILTER (WHERE completed = true),
            'completion_rate', ROUND(
                (COUNT(*) FILTER (WHERE completed = true)::numeric / GREATEST(COUNT(*), 1) * 100), 1
            )
        ) INTO v_engagement
        FROM public.post_views
        WHERE post_id = p_post_id
        AND view_duration_seconds IS NOT NULL;
    ELSE
        v_engagement := '{}'::jsonb;
    END IF;

    v_result := jsonb_build_object(
        'post_id', p_post_id,
        'total_views', v_post.views_count,
        'unique_views', (
            SELECT COUNT(DISTINCT user_id)
            FROM public.post_views
            WHERE post_id = p_post_id AND user_id IS NOT NULL
        ),
        'reactions_count', v_post.reactions_count,
        'comments_count', v_post.comments_count,
        'reposts_count', v_post.reposts_count,
        'saves_count', v_post.saves_count,
        'shares_count', v_post.shares_count,
        'engagement_rate', ROUND(
            CASE WHEN v_post.views_count > 0 THEN
                (
                    COALESCE((v_post.reactions_count->>'total')::numeric::int, 0) +
                    v_post.comments_count +
                    v_post.reposts_count +
                    v_post.saves_count
                )::numeric / v_post.views_count * 100
            ELSE 0 END, 2
        ),
        'daily_views', COALESCE(v_daily_views, '[]'::jsonb),
        'source_breakdown', COALESCE(v_source_breakdown, '{}'::jsonb),
        'device_breakdown', COALESCE(v_device_breakdown, '{}'::jsonb),
        'video_engagement', v_engagement
    );

    IF v_post.is_sponsored THEN
        v_result := v_result || jsonb_build_object(
            'ad_metrics', v_post.ad_metrics,
            'cta_clicks', v_post.clicks_count,
            'ctr', ROUND(
                CASE WHEN v_post.views_count > 0 THEN
                    v_post.clicks_count::numeric / v_post.views_count * 100
                ELSE 0 END, 2
            )
        );
    END IF;

    RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_story_viewers(
    p_post_id UUID,
    p_user_id UUID,
    p_limit INTEGER DEFAULT 50,
    p_offset INTEGER DEFAULT 0
)
RETURNS TABLE (
    viewer_user_id UUID,
    viewer_username TEXT,
    viewer_display_name TEXT,
    viewer_profile_url TEXT,
    viewed_at TIMESTAMPTZ,
    is_follower BOOLEAN,
    is_mutual BOOLEAN,
    view_percent INTEGER,
    view_duration_seconds INTEGER,
    completed BOOLEAN
)
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.posts
        WHERE id = p_post_id
        AND user_id = p_user_id
    ) THEN
        RAISE EXCEPTION 'Post not found or unauthorized';
    END IF;

    RETURN QUERY
    SELECT
        pv.user_id as viewer_user_id,
        up.username as viewer_username,
        up.display_name as viewer_display_name,
        up.profile_url as viewer_profile_url,
        pv.created_at as viewed_at,
        EXISTS (
            SELECT 1 FROM public.follows f
            WHERE f.follower_id = pv.user_id
            AND f.following_id = p_user_id
            AND f.status = 'active'
        ) AS is_follower,
        (
            EXISTS (
                SELECT 1 FROM public.follows f1
                WHERE f1.follower_id = pv.user_id
                AND f1.following_id = p_user_id
                AND f1.status = 'active'
            ) AND EXISTS (
                SELECT 1 FROM public.follows f2
                WHERE f2.follower_id = p_user_id
                AND f2.following_id = pv.user_id
                AND f2.status = 'active'
            )
        ) AS is_mutual,
        COALESCE(pv.view_percent, 100) AS view_percent,
        COALESCE(pv.view_duration_seconds, 0) AS view_duration_seconds,
        COALESCE(pv.completed, false) AS completed
    FROM public.post_views pv
    JOIN public.user_profiles up ON up.user_id = pv.user_id
    WHERE pv.post_id = p_post_id
    AND pv.user_id IS NOT NULL
    AND pv.user_id != p_user_id
    ORDER BY pv.created_at DESC
    LIMIT p_limit OFFSET p_offset;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_view_progress(
    p_post_id UUID,
    p_user_id UUID,
    p_duration_seconds INTEGER,
    p_view_percent INTEGER,
    p_completed BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    UPDATE public.post_views
    SET
        view_duration_seconds = GREATEST(
            COALESCE(view_duration_seconds, 0),
            p_duration_seconds
        ),
        view_percent = GREATEST(
            COALESCE(view_percent, 0),
            p_view_percent
        ),
        completed = COALESCE(completed, false) OR p_completed
    WHERE post_id = p_post_id
    AND user_id = p_user_id
    AND view_date = CURRENT_DATE;

    IF NOT FOUND THEN
        PERFORM public.record_view(
            p_post_id, p_user_id, 'feed',
            p_duration_seconds, p_view_percent, p_completed
        );
    END IF;

    RETURN jsonb_build_object(
        'success', true,
        'post_id', p_post_id,
        'duration', p_duration_seconds,
        'percent', p_view_percent,
        'completed', p_completed
    );
END;
$$;

CREATE OR REPLACE FUNCTION internal.record_ad_click(
    p_post_id UUID,
    p_user_id UUID
)
RETURNS JSONB
SECURITY DEFINER
SET search_path = ''
LANGUAGE plpgsql
AS $$
DECLARE
    v_is_sponsored BOOLEAN;
    v_ad_metrics JSONB;
BEGIN
    IF auth.role() != 'service_role' AND (auth.uid() IS NULL OR p_user_id IS NULL OR p_user_id != auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT is_sponsored, ad_metrics
    INTO v_is_sponsored, v_ad_metrics
    FROM public.posts
    WHERE id = p_post_id;

    IF NOT FOUND OR NOT v_is_sponsored THEN
        RETURN jsonb_build_object('success', false, 'message', 'Not a sponsored post');
    END IF;

    UPDATE public.post_views
    SET clicked_cta = true
    WHERE post_id = p_post_id
    AND user_id = p_user_id
    AND view_date = CURRENT_DATE;

    IF NOT FOUND THEN
        INSERT INTO public.post_views (post_id, user_id, view_source, clicked_cta)
        VALUES (p_post_id, p_user_id, 'ad', true)
        ON CONFLICT (post_id, user_id, view_date) WHERE user_id IS NOT NULL
        DO UPDATE SET clicked_cta = true;
    END IF;

    v_ad_metrics := COALESCE(v_ad_metrics, '{}'::jsonb);
    v_ad_metrics := jsonb_set(
        v_ad_metrics,
        '{clicks}',
        to_jsonb(COALESCE((v_ad_metrics->>'clicks')::numeric::int, 0) + 1)
    );

    UPDATE public.posts
    SET
        clicks_count = clicks_count + 1,
        ad_metrics = v_ad_metrics,
        updated_at = NOW()
    WHERE id = p_post_id;

    RETURN jsonb_build_object(
        'success', true,
        'post_id', p_post_id,
        'total_clicks', COALESCE((v_ad_metrics->>'clicks')::numeric::int, 0) + 1
    );
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_post_analytics(UUID, UUID, INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_post_analytics(UUID, UUID, INTEGER) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.get_story_viewers(UUID, UUID, INTEGER, INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_story_viewers(UUID, UUID, INTEGER, INTEGER) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.update_view_progress(UUID, UUID, INTEGER, INTEGER, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_view_progress(UUID, UUID, INTEGER, INTEGER, BOOLEAN) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.record_ad_click(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_ad_click(UUID, UUID) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION internal.record_ad_click(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.record_ad_click(UUID, UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION internal.record_view(UUID, UUID, TEXT, INTEGER, INTEGER, BOOLEAN, TEXT, TEXT) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.record_view(UUID, UUID, TEXT, INTEGER, INTEGER, BOOLEAN, TEXT, TEXT) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_public_post_telemetry(UUID, INTEGER) TO authenticated, anon, service_role;

-- 7. STORY NOTIFICATIONS: Add 'count' key matching notification_copy.ts.
CREATE OR REPLACE FUNCTION internal.notify_on_story_view_milestone()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_catalog, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
  v_milestone INT := 0;
BEGIN
  IF NEW.post_type != 'story' THEN
    RETURN NEW;
  END IF;

  IF NEW.views_count >= 1000 AND (OLD.views_count IS NULL OR OLD.views_count < 1000) THEN
    v_milestone := 1000;
  ELSIF NEW.views_count >= 500 AND (OLD.views_count IS NULL OR OLD.views_count < 500) THEN
    v_milestone := 500;
  ELSIF NEW.views_count >= 100 AND (OLD.views_count IS NULL OR OLD.views_count < 100) THEN
    v_milestone := 100;
  ELSIF NEW.views_count >= 50 AND (OLD.views_count IS NULL OR OLD.views_count < 50) THEN
    v_milestone := 50;
  ELSIF NEW.views_count >= 25 AND (OLD.views_count IS NULL OR OLD.views_count < 25) THEN
    v_milestone := 25;
  END IF;

  IF v_milestone > 0 THEN
    INSERT INTO public.notification_queue (user_id, type, data, expires_at)
    VALUES (
      NEW.user_id,
      'story_view_milestone',
      jsonb_build_object(
        'post_id', NEW.id,
        'story_id', NEW.id,
        'screen', 'story_viewer',
        'count', v_milestone,
        'milestone_count', v_milestone,
        'target_id', NEW.id
      ),
      NOW() + INTERVAL '24 hours'
    );
  END IF;

  RETURN NEW;
END;
$$;
