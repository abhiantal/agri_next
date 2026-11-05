-- ============================================================
-- 🧹 AGRINEXT SQL SCHEMA: CLEAR USER DATA RPC
-- ============================================================
-- Description:
--   Testing and development helper function. Clears all operational data
--   created by a user (listings, offers, bookings, crops, activity logs,
--   health alerts, posts, reactions, comments, messages, notifications)
--   while preserving their authenticated user profile and account.
--
-- How It Is Used:
--   - Invoked via RPC or SQL editor during testing or sandbox reset.
--   - Security check ensures users can only clear their own data (or service_role).
--
-- Functions & Triggers:
--   - Functions:
--     • public.clear_user_data(UUID): Resets operational data.
-- ============================================================

CREATE OR REPLACE FUNCTION public.clear_user_data(p_user_id UUID DEFAULT auth.uid())
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF p_user_id IS NULL THEN
        RAISE EXCEPTION 'User ID cannot be null';
    END IF;

    -- Only allow users to clear their own data or service_role
    IF auth.uid() IS NOT NULL AND auth.uid() != p_user_id AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- 1. Agri Marketplace & Services
    DELETE FROM public.buyer_requirement_offers WHERE farmer_id = p_user_id;
    DELETE FROM public.buyer_requirements WHERE buyer_id = p_user_id;
    DELETE FROM public.service_bookings WHERE farmer_id = p_user_id;
    DELETE FROM public.services WHERE provider_id = p_user_id;
    DELETE FROM public.farmer_listings WHERE farmer_id = p_user_id;

    -- 2. Precision Crop Monitoring
    DELETE FROM public.monitored_crops WHERE farmer_id = p_user_id;

    -- 3. Social Module
    DELETE FROM public.post_views WHERE user_id = p_user_id;
    DELETE FROM public.saves WHERE user_id = p_user_id;
    DELETE FROM public.reactions WHERE user_id = p_user_id;
    DELETE FROM public.comments WHERE user_id = p_user_id;
    DELETE FROM public.posts WHERE user_id = p_user_id;
    DELETE FROM public.follows WHERE follower_id = p_user_id OR following_id = p_user_id;

    -- 4. Chats Module
    DELETE FROM public.community_reports WHERE reporter_id = p_user_id;
    DELETE FROM public.chat_invites WHERE inviter_id = p_user_id;
    DELETE FROM public.chat_messages WHERE sender_id = p_user_id;
    DELETE FROM public.chat_members WHERE user_id = p_user_id;

    -- 5. Notifications & AI
    DELETE FROM public.notifications WHERE user_id = p_user_id;
    DELETE FROM public.notification_queue WHERE user_id = p_user_id;
    DELETE FROM public.fcm_tokens WHERE user_id = p_user_id;
    DELETE FROM public.ai_history WHERE user_id = p_user_id;

    -- 6. Core Feedback
    DELETE FROM public.app_feedback WHERE user_id = p_user_id;

    RETURN TRUE;
END;
$$;

-- Permissions
REVOKE EXECUTE ON FUNCTION public.clear_user_data(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.clear_user_data(UUID) TO authenticated, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.clear_user_data() function ready';
    RAISE NOTICE '   - 1 function: clear_user_data(p_user_id UUID)';
    RAISE NOTICE '   - Cascades: marketplace, crops, social, chats, notifications';
    RAISE NOTICE '==========================================================';
END $$;
