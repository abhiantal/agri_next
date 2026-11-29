-- ============================================================================
-- Migration: Calling Module Deep Audit Hardening (Additive / Idempotent)
-- Date: 2026-11-27
-- Purpose:
--   1. Ensure last_heartbeat_at column exists on public.call_sessions.
--   2. Enforce NULL-safe p_receiver_id check in public.call_create().
--   3. Revoke default PUBLIC and anon EXECUTE grants on calling RPCs.
--   4. Harden and schedule public.cron_cleanup_stale_calls() for service_role.
-- ============================================================================

ALTER TABLE public.call_sessions
    ADD COLUMN IF NOT EXISTS last_heartbeat_at TIMESTAMPTZ DEFAULT NOW();

CREATE OR REPLACE FUNCTION public.call_create(
    p_call_id UUID,
    p_receiver_id UUID,
    p_chat_id UUID,
    p_is_video BOOLEAN,
    p_metadata JSONB DEFAULT '{}'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_caller_id UUID := auth.uid();
    v_active_call_count INT;
    v_row public.call_sessions;
BEGIN
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required';
    END IF;
    IF p_receiver_id IS NULL THEN
        RAISE EXCEPTION 'Receiver ID is required';
    END IF;
    IF v_caller_id = p_receiver_id THEN
        RAISE EXCEPTION 'Cannot initiate call to yourself';
    END IF;

    -- Rate limiting: Max 1 active outgoing call per caller within 60 seconds
    SELECT COUNT(*) INTO v_active_call_count
    FROM public.call_sessions
    WHERE caller_id = v_caller_id
      AND status IN ('calling', 'ringing', 'connecting', 'connected')
      AND created_at > NOW() - INTERVAL '60 seconds';

    IF v_active_call_count >= 1 THEN
        RAISE EXCEPTION 'Another call is already in progress';
    END IF;

    INSERT INTO public.call_sessions (
        id,
        chat_id,
        caller_id,
        receiver_id,
        is_video,
        status,
        started_at,
        metadata
    ) VALUES (
        COALESCE(p_call_id, gen_random_uuid()),
        p_chat_id,
        v_caller_id,
        p_receiver_id,
        COALESCE(p_is_video, false),
        'calling',
        NOW(),
        COALESCE(p_metadata, '{}'::jsonb)
    )
    RETURNING * INTO v_row;

    RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.call_create(UUID, UUID, UUID, BOOLEAN, JSONB) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.call_ringing(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.call_answer(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.call_connected(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.call_heartbeat(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.call_end(UUID, TEXT) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.call_create(UUID, UUID, UUID, BOOLEAN, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION public.call_ringing(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.call_answer(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.call_connected(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.call_heartbeat(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.call_end(UUID, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.cron_cleanup_stale_calls()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    UPDATE public.call_sessions
    SET status = 'missed',
        ended_at = NOW(),
        updated_at = NOW()
    WHERE (status = 'calling' AND started_at < NOW() - INTERVAL '50 seconds')
       OR (status = 'ringing' AND started_at < NOW() - INTERVAL '60 seconds');

    UPDATE public.call_sessions
    SET status = 'failed',
        ended_at = NOW(),
        updated_at = NOW()
    WHERE status = 'connecting'
      AND updated_at < NOW() - INTERVAL '60 seconds';

    UPDATE public.call_sessions
    SET status = 'ended',
        ended_at = NOW(),
        duration_seconds = COALESCE(
            GREATEST(0, EXTRACT(EPOCH FROM (NOW() - COALESCE(connected_at, started_at, NOW())))::INT),
            0
        ),
        updated_at = NOW()
    WHERE status = 'connected'
      AND COALESCE(last_heartbeat_at, connected_at, started_at) < NOW() - INTERVAL '30 seconds';

    DELETE FROM public.call_signals
    WHERE created_at < NOW() - INTERVAL '10 minutes';
END;
$$;

REVOKE ALL ON FUNCTION public.cron_cleanup_stale_calls() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cron_cleanup_stale_calls() TO service_role;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
        PERFORM cron.unschedule(jobid)
        FROM cron.job
        WHERE jobname = 'calling-cleanup-stale-calls';

        PERFORM cron.schedule(
            'calling-cleanup-stale-calls',
            '*/1 * * * *',
            'SELECT public.cron_cleanup_stale_calls();'
        );
    END IF;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;
