-- ============================================================
-- 📁 FILE: subscription_helpers_sql/social_chats/post_billing.sql
-- MODULE: Social Posts, Pinned Posts & Advertisement Billing Guards
-- RULES:
--   Daily Posts: Free: 2, Pro: 5, Ultimate/VIP/Squad: Unlimited
--   Pinned Posts: Creator VIP (1 free/week) or Super Boost (₹99)
--   Sponsored/Ads: Post Boost or Advertisement package required
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- FUNCTION: internal.fn_guard_post_creation_billing()
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_guard_post_creation_billing()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_tier TEXT := 'free';
    v_posts_today INT := 0;
    v_max_posts INT := 2;
    v_has_active_boost BOOLEAN := FALSE;
    v_pinned_this_week INT := 0;
BEGIN
    -- 1. Fetch user's active tier using canonical multi-tier & pass helper
    v_tier := internal.fn_get_user_active_tier(NEW.user_id);

    -- Determine daily post quota: Free: 2, Pro: 5, Ultimate/VIP/Squad: Unlimited
    IF v_tier = 'pro' THEN
        v_max_posts := 5;
    ELSIF v_tier IN ('ultimate', 'vip', 'creator_vip', 'squad') THEN
        v_max_posts := 999999;
    ELSE
        v_max_posts := 2;
    END IF;

    -- Count posts published today only on INSERT (and not an upsert of an existing post)
    -- EXEMPTIONS:
    -- 1. BGDW posts ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry') are out of subscription plan (unlimited).
    -- 2. Stories ('story') are 24-hour ephemeral updates and exempt from daily post quotas.
    IF TG_OP = 'INSERT' AND NOT EXISTS (SELECT 1 FROM public.posts WHERE id = NEW.id) THEN
        IF NEW.post_type NOT IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 'story') THEN
            SELECT COUNT(*) INTO v_posts_today
            FROM public.posts
            WHERE user_id = NEW.user_id
              AND id != COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
              AND post_type NOT IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry', 'story')
              AND DATE(published_at AT TIME ZONE internal.fn_get_user_tz(NEW.user_id)) = (NOW() AT TIME ZONE internal.fn_get_user_tz(NEW.user_id))::date;

            IF v_posts_today >= v_max_posts THEN
                RAISE EXCEPTION 'Daily post quota reached (% posts max for % tier). Upgrade your plan to post more.', v_max_posts, v_tier;
            END IF;
        END IF;
    END IF;

    -- 2. Guard Pinned Posts
    -- Creator & Mentor VIP gets 1 free pinned post per week. Super Boost (₹99) also enables pinned post.
    IF NEW.is_pinned IS TRUE THEN
        IF v_tier IN ('creator_vip', 'vip') THEN
            -- Check weekly pinned posts limit (1 per week)
            SELECT COUNT(*) INTO v_pinned_this_week
            FROM public.posts
            WHERE user_id = NEW.user_id
              AND is_pinned = TRUE
              AND published_at >= NOW() - INTERVAL '7 days'
              AND (TG_OP = 'INSERT' OR id != NEW.id);

            IF v_pinned_this_week >= 1 THEN
                -- Check if user has an active super boost
                SELECT EXISTS (
                    SELECT 1 FROM public.payment_transactions
                    WHERE user_id = NEW.user_id
                      AND status = 'success'
                      AND plan_id IN ('boost_super_15d', 'super_boost', 'boost_15d')
                      AND COALESCE(NULLIF(metadata->>'expires_at', '')::timestamptz, created_at + INTERVAL '15 days') > NOW()
                ) INTO v_has_active_boost;

                IF NOT v_has_active_boost AND auth.role() != 'service_role' THEN
                    RAISE EXCEPTION 'Creator VIP pinned post quota reached (1 free pinned post per week). Upgrade with Super Boost to pin more.';
                END IF;
            END IF;
        ELSE
            -- Non-VIP user trying to pin post requires Super Boost (₹99)
            SELECT EXISTS (
                SELECT 1 FROM public.payment_transactions
                WHERE user_id = NEW.user_id
                  AND status = 'success'
                  AND plan_id IN ('boost_super_15d', 'super_boost', 'boost_15d')
                  AND COALESCE(NULLIF(metadata->>'expires_at', '')::timestamptz, created_at + INTERVAL '15 days') > NOW()
            ) INTO v_has_active_boost;

            IF NOT v_has_active_boost AND auth.role() != 'service_role' THEN
                RAISE EXCEPTION 'Pinning posts requires Creator VIP membership or a Super Boost (₹99) package.';
            END IF;
        END IF;
    END IF;

    -- 3. Guard Advertisement & Post Boost (Anti-Bypass)
    IF NEW.is_sponsored IS TRUE OR NEW.post_type = 'advertisement' THEN
        SELECT EXISTS (
            SELECT 1 FROM public.payment_transactions
            WHERE user_id = NEW.user_id
              AND status = 'success'
              AND (
                  plan_type IN ('boost', 'post_boost', 'advertisement')
                  OR plan_id IN (
                      'boost_basic_3d', 'boost_weekly_7d', 'boost_super_15d',
                      'basic_boost', 'weekly_boost', 'super_boost',
                      'post_boost', 'advertisement', 'boost_24h', 'boost_7d', 'boost_15d', 'boost_30d'
                  )
              )
              AND COALESCE(NULLIF(metadata->>'expires_at', '')::timestamptz, created_at + INTERVAL '15 days') > NOW()
        ) INTO v_has_active_boost;

        IF NOT v_has_active_boost AND auth.role() != 'service_role' THEN
            RAISE EXCEPTION 'Billing Gate: Sponsored advertisements require a valid Post Boost or Advertisement package.';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

REVOKE EXECUTE ON FUNCTION internal.fn_guard_post_creation_billing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION internal.fn_guard_post_creation_billing() TO postgres, service_role, authenticated;

-- ============================================================
-- TRIGGER: trg_guard_post_creation_billing
-- ============================================================
DROP TRIGGER IF EXISTS trg_guard_post_creation_billing ON public.posts;
CREATE TRIGGER trg_guard_post_creation_billing
    BEFORE INSERT OR UPDATE OF is_pinned, is_sponsored, post_type ON public.posts
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_guard_post_creation_billing();

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ post creation tier billing guard ready';
END $$;
