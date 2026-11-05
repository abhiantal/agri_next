-- ============================================================
-- 📢 POWERSYNC PUBLICATION — UPDATED FOR NEW CHAT SCHEMA
-- ============================================================
-- Removed: chat_message_media, chat_message_reactions,
--          chat_message_read_receipts, chat_pinned_messages,
--          chat_drafts, chat_typing_indicators,
--          activity_feed_logs, progress_sharing
-- Added:   chat_message_attachments
-- Fixed:   likes → reactions, views → post_views
-- ============================================================

DROP PUBLICATION IF EXISTS powersync;

CREATE PUBLICATION powersync FOR TABLE
    -- Core user tables
    public.user_profiles,
    public.user_settings,
    public.categories,

    -- Task & goal tables
    public.bucket_models,
    public.day_tasks,
    public.weekly_tasks,
    public.long_goals,
    public.diary_entries,

    -- Social tables
    public.posts,
    public.reactions,
    public.comments,
    public.follows,
    public.saves,
    public.post_views,
    public.post_reposts,
    
    -- Notification tables
    public.notifications,
   
    -- Chat tables (including call sessions)
    public.chats,
    public.chat_members,
    public.chat_messages,
    public.chat_message_attachments,
    public.chat_invites,
    public.call_sessions,
    public.community_reports,

    -- Academic & Productivity: Study Notes
    public.study_notes,

    -- Academic: StudyBook
    public.study_subjects,

    -- Competition, Mentorship and Analytics
    public.performance_analytics,
    public.battle_challenges,
    public.mentorship_connections;

-- ============================================================
-- REPLICA IDENTITY FOR POWERSYNC LOGICAL REPLICATION
-- ============================================================
-- Core user tables
ALTER TABLE public.user_profiles REPLICA IDENTITY FULL;
ALTER TABLE public.user_settings REPLICA IDENTITY FULL;
ALTER TABLE public.categories REPLICA IDENTITY FULL;

-- Task & goal tables
ALTER TABLE public.bucket_models REPLICA IDENTITY FULL;
ALTER TABLE public.day_tasks REPLICA IDENTITY FULL;
ALTER TABLE public.weekly_tasks REPLICA IDENTITY FULL;
ALTER TABLE public.long_goals REPLICA IDENTITY FULL;
ALTER TABLE public.diary_entries REPLICA IDENTITY FULL;
ALTER TABLE public.study_notes REPLICA IDENTITY FULL;

-- Social tables
ALTER TABLE public.posts REPLICA IDENTITY FULL;
ALTER TABLE public.reactions REPLICA IDENTITY FULL;
ALTER TABLE public.comments REPLICA IDENTITY FULL;
ALTER TABLE public.follows REPLICA IDENTITY FULL;
ALTER TABLE public.saves REPLICA IDENTITY FULL;
ALTER TABLE public.post_views REPLICA IDENTITY FULL;
ALTER TABLE public.post_reposts REPLICA IDENTITY FULL;

-- Notification tables
ALTER TABLE public.notifications REPLICA IDENTITY FULL;

-- Chat tables (including call sessions)
ALTER TABLE public.chats REPLICA IDENTITY FULL;
ALTER TABLE public.chat_members REPLICA IDENTITY FULL;
ALTER TABLE public.chat_messages REPLICA IDENTITY FULL;
ALTER TABLE public.chat_message_attachments REPLICA IDENTITY FULL;
ALTER TABLE public.chat_invites REPLICA IDENTITY FULL;
ALTER TABLE public.call_sessions REPLICA IDENTITY FULL;
ALTER TABLE public.community_reports REPLICA IDENTITY FULL;

-- Academic & Productivity: Study Notes
ALTER TABLE public.study_notes REPLICA IDENTITY FULL;

-- Competition, Mentorship and Analytics
ALTER TABLE public.performance_analytics REPLICA IDENTITY FULL;
ALTER TABLE public.battle_challenges REPLICA IDENTITY FULL;
ALTER TABLE public.mentorship_connections REPLICA IDENTITY FULL;

-- Academic: StudyBook
ALTER TABLE public.study_subjects REPLICA IDENTITY FULL;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
DECLARE
    v_count INTEGER;
    v_tables TEXT[];
BEGIN
    SELECT array_agg(tablename ORDER BY tablename)
    INTO v_tables
    FROM pg_publication_tables
    WHERE pubname = 'powersync';

    v_count := array_length(v_tables, 1);

    RAISE NOTICE '--- PowerSync Publication Verified ---';
    RAISE NOTICE '    Total tables included: %', v_count;
    RAISE NOTICE '    Tables: %', v_tables;
    RAISE NOTICE '--- End Verification ---';
END $$;
