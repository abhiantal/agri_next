-- ============================================================================
-- MIGRATION: Enable Supabase Realtime for public.battle_challenges
-- Fixes client channelError loop:
--   "Unable to subscribe to changes with given parameters. Please check
--    Realtime is enabled for the given connect parameters:
--    [event: *, schema: public, table: battle_challenges]"
-- ============================================================================

ALTER TABLE public.battle_challenges REPLICA IDENTITY FULL;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = 'battle_challenges'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.battle_challenges;
    END IF;
END $$;
