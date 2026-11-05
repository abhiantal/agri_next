-- ============================================================
-- 🗑️ AGRINEXT SQL SCHEMA: DELETE OWN ACCOUNT RPC
-- ============================================================
-- Description:
--   Allows an authenticated user to completely delete their account and
--   associated data. Complies with Google Play & Apple App Store account
--   deletion policies (Right to Erasure / GDPR).
--
-- How It Is Used:
--   - Flutter screen: Settings -> Account Security -> "Delete Account".
--   - Requires active user session; immediately purges all operational data,
--     profiles, settings, and removes auth.users record.
--
-- Functions & Triggers:
--   - Functions:
--     • public.delete_own_account(): SECURITY DEFINER deletion RPC.
-- ============================================================

CREATE OR REPLACE FUNCTION public.delete_own_account()
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID;
BEGIN
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    -- 1. Agri Marketplace & Services
    DELETE FROM public.buyer_requirement_offers WHERE farmer_id = v_user_id;
    DELETE FROM public.buyer_requirements WHERE buyer_id = v_user_id;
    DELETE FROM public.service_bookings WHERE farmer_id = v_user_id;
    DELETE FROM public.services WHERE provider_id = v_user_id;
    DELETE FROM public.farmer_listings WHERE farmer_id = v_user_id;

    -- 2. Precision Crop Monitoring
    DELETE FROM public.monitored_crops WHERE farmer_id = v_user_id;

    -- 3. Social Module
    DELETE FROM public.post_views WHERE user_id = v_user_id;
    DELETE FROM public.saves WHERE user_id = v_user_id;
    DELETE FROM public.reactions WHERE user_id = v_user_id;
    DELETE FROM public.comments WHERE user_id = v_user_id;
    DELETE FROM public.posts WHERE user_id = v_user_id;
    DELETE FROM public.follows WHERE follower_id = v_user_id OR following_id = v_user_id;

    -- 4. Chats Module
    DELETE FROM public.community_reports WHERE reporter_id = v_user_id;
    DELETE FROM public.chat_invites WHERE inviter_id = v_user_id;
    DELETE FROM public.chat_messages WHERE sender_id = v_user_id;
    DELETE FROM public.chat_members WHERE user_id = v_user_id;

    -- 5. Notifications & AI
    DELETE FROM public.notifications WHERE user_id = v_user_id;
    DELETE FROM public.notification_queue WHERE user_id = v_user_id;
    DELETE FROM public.fcm_tokens WHERE user_id = v_user_id;
    DELETE FROM public.ai_history WHERE user_id = v_user_id;

    -- 6. Core Profile & Settings
    DELETE FROM public.app_feedback WHERE user_id = v_user_id;
    DELETE FROM public.user_settings WHERE user_id = v_user_id;
    DELETE FROM public.user_profiles WHERE user_id = v_user_id;

    -- 7. Remove Auth Account
    DELETE FROM auth.users WHERE id = v_user_id;

    RETURN TRUE;
END;
$$;

-- Permissions
REVOKE EXECUTE ON FUNCTION public.delete_own_account() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_own_account() TO authenticated, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ public.delete_own_account() function ready';
    RAISE NOTICE '   - 1 function: delete_own_account()';
    RAISE NOTICE '   - Complies with Play Store / App Store account deletion policies';
    RAISE NOTICE '==========================================================';
END $$;
