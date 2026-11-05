-- ============================================================
-- ⚡ AGRINEXT SQL SCHEMA: POWERSYNC PUBLICATION FOR OFFLINE SYNC
-- ============================================================
-- Description:
--   Defines the Postgres publication and REPLICA IDENTITY FULL configuration
--   for PowerSync offline-first replication to SQLite on farmer mobile devices.
--
-- How It Is Used:
--   - Executed once in Supabase SQL editor to create the 'powersync' publication.
--   - Enables seamless bi-directional local sync for produce listings, crop logs,
--     health alerts, direct chats, community feed, and notification badges.
--
-- Tables Replicated (24 tables):
--   - Core: user_profiles, user_settings
--   - Agri Marketplace: farmer_listings, buyer_requirements, buyer_requirement_offers, services, service_bookings
--   - Advisory: agri_knowledge_hub, monitored_crops, crop_activity_logs, crop_health_alerts
--   - Chats: chats, chat_members, chat_messages, chat_message_attachments, chat_invites, community_reports
--   - Social: posts, reactions, comments, follows, saves, post_views
--   - Notifications: notifications
-- ============================================================

-- PowerSync Publication
DROP PUBLICATION IF EXISTS powersync;
CREATE PUBLICATION powersync FOR TABLE
    public.user_profiles,
    public.user_settings,
    public.farmer_listings,
    public.buyer_requirements,
    public.buyer_requirement_offers,
    public.services,
    public.service_bookings,
    public.agri_knowledge_hub,
    public.monitored_crops,
    public.crop_activity_logs,
    public.crop_health_alerts,
    public.chats,
    public.chat_members,
    public.chat_messages,
    public.chat_message_attachments,
    public.chat_invites,
    public.community_reports,
    public.posts,
    public.reactions,
    public.comments,
    public.follows,
    public.saves,
    public.post_views,
    public.notifications;

-- Enable full replica identity so updates and deletes sync reliably
ALTER TABLE public.user_profiles REPLICA IDENTITY FULL;
ALTER TABLE public.user_settings REPLICA IDENTITY FULL;
ALTER TABLE public.farmer_listings REPLICA IDENTITY FULL;
ALTER TABLE public.buyer_requirements REPLICA IDENTITY FULL;
ALTER TABLE public.buyer_requirement_offers REPLICA IDENTITY FULL;
ALTER TABLE public.services REPLICA IDENTITY FULL;
ALTER TABLE public.service_bookings REPLICA IDENTITY FULL;
ALTER TABLE public.agri_knowledge_hub REPLICA IDENTITY FULL;
ALTER TABLE public.monitored_crops REPLICA IDENTITY FULL;
ALTER TABLE public.crop_activity_logs REPLICA IDENTITY FULL;
ALTER TABLE public.crop_health_alerts REPLICA IDENTITY FULL;
ALTER TABLE public.chats REPLICA IDENTITY FULL;
ALTER TABLE public.chat_members REPLICA IDENTITY FULL;
ALTER TABLE public.chat_messages REPLICA IDENTITY FULL;
ALTER TABLE public.chat_message_attachments REPLICA IDENTITY FULL;
ALTER TABLE public.chat_invites REPLICA IDENTITY FULL;
ALTER TABLE public.community_reports REPLICA IDENTITY FULL;
ALTER TABLE public.posts REPLICA IDENTITY FULL;
ALTER TABLE public.reactions REPLICA IDENTITY FULL;
ALTER TABLE public.comments REPLICA IDENTITY FULL;
ALTER TABLE public.follows REPLICA IDENTITY FULL;
ALTER TABLE public.saves REPLICA IDENTITY FULL;
ALTER TABLE public.post_views REPLICA IDENTITY FULL;
ALTER TABLE public.notifications REPLICA IDENTITY FULL;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ PowerSync publication ready';
    RAISE NOTICE '   - Publication: powersync';
    RAISE NOTICE '   - 24 tables published with REPLICA IDENTITY FULL:';
    RAISE NOTICE '     • Core (2): user_profiles, user_settings';
    RAISE NOTICE '     • Marketplace (5): farmer_listings, buyer_requirements, buyer_requirement_offers, services, service_bookings';
    RAISE NOTICE '     • Advisory (4): agri_knowledge_hub, monitored_crops, crop_activity_logs, crop_health_alerts';
    RAISE NOTICE '     • Chats (6): chats, chat_members, chat_messages, chat_message_attachments, chat_invites, community_reports';
    RAISE NOTICE '     • Social (6): posts, reactions, comments, follows, saves, post_views';
    RAISE NOTICE '     • Notifications (1): notifications';
    RAISE NOTICE '==========================================================';
END $$;
