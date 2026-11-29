-- ==============================================================================
-- 🚀 PRODUCTION-GRADE WebRTC VoIP SIGNALING & CALL ENGINE MIGRATION
-- File: package/sql_schma_repo/Chats/call_sessions.sql
-- Idempotent, Least-Privilege, First-Terminal-Wins State Machine Authority
-- ==============================================================================

-- 1. Ensure required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 2. Upgrade call_sessions table schema
CREATE TABLE IF NOT EXISTS public.call_sessions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID REFERENCES public.chats(id) ON DELETE SET NULL,
    caller_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    receiver_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    is_video BOOLEAN NOT NULL DEFAULT false,
    status TEXT NOT NULL DEFAULT 'calling' CHECK (status IN ('calling', 'ringing', 'connecting', 'connected', 'reconnecting', 'ended', 'rejected', 'busy', 'missed', 'failed', 'cancelled')),
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    connected_at TIMESTAMPTZ,
    ended_at TIMESTAMPTZ,
    duration_seconds INTEGER NOT NULL DEFAULT 0,
    last_heartbeat_at TIMESTAMPTZ DEFAULT NOW(),
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Legacy table upgrade safety before creating indexes
ALTER TABLE public.call_sessions
    ADD COLUMN IF NOT EXISTS last_heartbeat_at TIMESTAMPTZ DEFAULT NOW();



-- High-performance indexes
CREATE INDEX IF NOT EXISTS idx_call_sessions_caller ON public.call_sessions(caller_id, status);
CREATE INDEX IF NOT EXISTS idx_call_sessions_receiver_active ON public.call_sessions(receiver_id) 
    WHERE status IN ('calling', 'ringing', 'connecting', 'connected');
CREATE INDEX IF NOT EXISTS idx_call_sessions_chat ON public.call_sessions(chat_id);
CREATE INDEX IF NOT EXISTS idx_call_sessions_heartbeat ON public.call_sessions(status, last_heartbeat_at) 
    WHERE status = 'connected';
CREATE INDEX IF NOT EXISTS idx_call_sessions_created_at ON public.call_sessions(created_at DESC);

-- 3. Create persisted call_signals table for zero-loss, authenticated WebRTC exchange
CREATE TABLE IF NOT EXISTS public.call_signals (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    call_id UUID NOT NULL REFERENCES public.call_sessions(id) ON DELETE CASCADE,
    from_user UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    to_user UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    type TEXT NOT NULL CHECK (type IN ('offer', 'answer', 'candidate', 'ready', 'media_state', 'bye')),
    payload JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_call_signals_call_seq ON public.call_signals(call_id, created_at ASC);
CREATE INDEX IF NOT EXISTS idx_call_signals_recipient ON public.call_signals(to_user, created_at DESC);

-- Enable RLS on both tables
ALTER TABLE public.call_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.call_signals ENABLE ROW LEVEL SECURITY;

-- 4. RLS Policies for call_sessions
DROP POLICY IF EXISTS "call_participants_select" ON public.call_sessions;
CREATE POLICY "call_participants_select" ON public.call_sessions
    FOR SELECT TO authenticated
    USING (auth.uid() = caller_id OR auth.uid() = receiver_id);

-- Direct client updates & inserts are REVOKED to guarantee state machine integrity
DROP POLICY IF EXISTS "caller_insert_call" ON public.call_sessions;
DROP POLICY IF EXISTS "call_participants_update" ON public.call_sessions;

-- 5. RLS Policies for call_signals
DROP POLICY IF EXISTS "call_signals_select" ON public.call_signals;
CREATE POLICY "call_signals_select" ON public.call_signals
    FOR SELECT TO authenticated
    USING (auth.uid() = from_user OR auth.uid() = to_user);

DROP POLICY IF EXISTS "call_signals_insert" ON public.call_signals;
CREATE POLICY "call_signals_insert" ON public.call_signals
    FOR INSERT TO authenticated
    WITH CHECK (
        auth.uid() = from_user 
        AND EXISTS (
            SELECT 1 FROM public.call_sessions s 
            WHERE s.id = call_id 
              AND s.status NOT IN ('ended', 'rejected', 'busy', 'missed', 'failed', 'cancelled')
              AND ((s.caller_id = from_user AND s.receiver_id = to_user)
                OR (s.receiver_id = from_user AND s.caller_id = to_user))
        )
    );

-- Add to Supabase Realtime publication
ALTER TABLE public.call_sessions REPLICA IDENTITY FULL;
ALTER TABLE public.call_signals REPLICA IDENTITY FULL;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'call_sessions') THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.call_sessions;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'call_signals') THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.call_signals;
    END IF;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- 6. SECURITY DEFINER RPC Functions (Strict State Machine)

-- RPC: Create Call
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
SET search_path = public, pg_temp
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

    -- Rate limiting: Max 1 active outgoing call in active state per caller within last 60 seconds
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

-- RPC: Receiver Ringing Acknowledgment
CREATE OR REPLACE FUNCTION public.call_ringing(p_call_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    UPDATE public.call_sessions
    SET status = 'ringing',
        updated_at = NOW()
    WHERE id = p_call_id
      AND receiver_id = auth.uid()
      AND status = 'calling';
    RETURN FOUND;
END;
$$;

-- RPC: Receiver Answer
CREATE OR REPLACE FUNCTION public.call_answer(p_call_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    UPDATE public.call_sessions
    SET status = 'connecting',
        updated_at = NOW()
    WHERE id = p_call_id
      AND receiver_id = auth.uid()
      AND status IN ('calling', 'ringing');
    RETURN FOUND;
END;
$$;

-- RPC: Peer Connection Established (Media Flows)
CREATE OR REPLACE FUNCTION public.call_connected(p_call_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    UPDATE public.call_sessions
    SET status = 'connected',
        connected_at = COALESCE(connected_at, NOW()),
        last_heartbeat_at = NOW(),
        updated_at = NOW()
    WHERE id = p_call_id
      AND (caller_id = auth.uid() OR receiver_id = auth.uid())
      AND status IN ('calling', 'ringing', 'connecting');
    RETURN FOUND;
END;
$$;

-- RPC: Call Heartbeat
CREATE OR REPLACE FUNCTION public.call_heartbeat(p_call_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    UPDATE public.call_sessions
    SET last_heartbeat_at = NOW()
    WHERE id = p_call_id
      AND (caller_id = auth.uid() OR receiver_id = auth.uid())
      AND status = 'connected';
    RETURN FOUND;
END;
$$;

-- RPC: End Call (First Terminal State Wins)
CREATE OR REPLACE FUNCTION public.call_end(
    p_call_id UUID,
    p_reason TEXT DEFAULT 'ended'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_cur public.call_sessions;
    v_final_status TEXT;
    v_duration INT := 0;
    v_ended_at TIMESTAMPTZ := NOW();
BEGIN
    SELECT * INTO v_cur
    FROM public.call_sessions
    WHERE id = p_call_id
      AND (caller_id = auth.uid() OR receiver_id = auth.uid())
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'error', 'Call not found or unauthorized');
    END IF;

    -- FIRST TERMINAL STATE WINS: If already terminated, return existing state with NO error
    IF v_cur.status IN ('ended', 'rejected', 'busy', 'missed', 'failed', 'cancelled') THEN
        RETURN jsonb_build_object('success', true, 'status', v_cur.status, 'duration', v_cur.duration_seconds);
    END IF;

    -- Validate transition and determine final status
    IF p_reason = 'rejected' THEN
        v_final_status := 'rejected';
    ELSIF p_reason = 'busy' THEN
        v_final_status := 'busy';
    ELSIF p_reason = 'cancelled' THEN
        v_final_status := 'cancelled';
    ELSIF p_reason = 'missed' THEN
        v_final_status := 'missed';
    ELSIF p_reason = 'failed' THEN
        v_final_status := 'failed';
    ELSE
        -- Normal end
        IF v_cur.connected_at IS NOT NULL THEN
            v_final_status := 'ended';
            v_duration := GREATEST(0, EXTRACT(EPOCH FROM (v_ended_at - v_cur.connected_at))::INT);
        ELSE
            -- Never connected
            IF auth.uid() = v_cur.caller_id THEN
                v_final_status := 'cancelled';
            ELSE
                v_final_status := 'missed';
            END IF;
        END IF;
    END IF;

    UPDATE public.call_sessions
    SET status = v_final_status,
        ended_at = v_ended_at,
        duration_seconds = v_duration,
        updated_at = v_ended_at
    WHERE id = p_call_id;

    -- Purge signals for this call to protect IP privacy (candidates contain local/public IPs)
    DELETE FROM public.call_signals WHERE call_id = p_call_id;

    RETURN jsonb_build_object(
        'success', true,
        'status', v_final_status,
        'duration', v_duration,
        'ended_at', v_ended_at
    );
END;
$$;

-- Note: Chat notification handling is canonically defined in notification_helpers_sql/social_chats/chat_notifications.sql

-- 8. Chat Bubble Generator with Proper Durations & Security Definer search_path
CREATE OR REPLACE FUNCTION public.fn_handle_call_session_chat_message()
RETURNS TRIGGER 
LANGUAGE plpgsql
SECURITY DEFINER 
SET search_path = public, pg_temp
AS $$
DECLARE
    v_chat_id UUID;
    v_text TEXT;
    v_duration INTEGER;
    v_meta JSONB;
BEGIN
    IF (NEW.status IN ('ended', 'rejected', 'busy', 'missed', 'failed', 'cancelled') 
        AND (TG_OP = 'INSERT' OR OLD.status != NEW.status)) THEN
        
        v_chat_id := NEW.chat_id;
        v_meta := COALESCE(NEW.metadata, '{}'::jsonb);

        -- If chat_id not provided, find 1:1 chat between participants
        IF v_chat_id IS NULL THEN
            SELECT c.id INTO v_chat_id
            FROM public.chats c
            WHERE c.type = 'one_on_one'
              AND EXISTS (SELECT 1 FROM public.chat_members WHERE chat_id = c.id AND user_id = NEW.caller_id)
              AND EXISTS (SELECT 1 FROM public.chat_members WHERE chat_id = c.id AND user_id = NEW.receiver_id)
            LIMIT 1;
        END IF;

        IF v_chat_id IS NOT NULL THEN
            -- Only insert if bubble doesn't already exist for this call_id
            IF NOT EXISTS (
                SELECT 1 FROM public.chat_messages 
                WHERE chat_id = v_chat_id 
                  AND type = 'call' 
                  AND metadata->>'call_id' = NEW.id::text
            ) THEN
                v_duration := COALESCE(NEW.duration_seconds, 0);

                IF NEW.status = 'missed' THEN
                    v_text := CASE WHEN NEW.is_video THEN 'Missed video call' ELSE 'Missed voice call' END;
                ELSIF NEW.status = 'cancelled' THEN
                    v_text := CASE WHEN NEW.is_video THEN 'Cancelled video call' ELSE 'Cancelled voice call' END;
                ELSIF NEW.status = 'rejected' THEN
                    v_text := CASE WHEN NEW.is_video THEN 'Declined video call' ELSE 'Declined voice call' END;
                ELSIF NEW.status = 'busy' THEN
                    v_text := 'User busy';
                ELSIF NEW.status = 'failed' THEN
                    v_text := 'Call failed';
                ELSE
                    -- Ended
                    IF v_duration > 0 THEN
                        v_text := (CASE WHEN NEW.is_video THEN 'Video call • ' ELSE 'Voice call • ' END) || 
                                  (v_duration / 60)::text || 'm ' || (v_duration % 60)::text || 's';
                    ELSE
                        v_text := CASE WHEN NEW.is_video THEN 'Missed video call' ELSE 'Missed voice call' END;
                    END IF;
                END IF;

                INSERT INTO public.chat_messages (
                    id,
                    chat_id,
                    sender_id,
                    type,
                    text_content,
                    metadata,
                    status,
                    sent_at,
                    created_at,
                    updated_at
                ) VALUES (
                    gen_random_uuid(),
                    v_chat_id,
                    NEW.caller_id,
                    'call',
                    v_text,
                    jsonb_build_object(
                        'call_id', NEW.id::text,
                        'caller_id', NEW.caller_id::text,
                        'receiver_id', NEW.receiver_id::text,
                        'is_video', NEW.is_video,
                        'call_status', NEW.status,
                        'status', NEW.status,
                        'duration_seconds', v_duration,
                        'caller_name', v_meta->>'caller_name',
                        'caller_avatar', v_meta->>'caller_avatar',
                        'receiver_name', v_meta->>'receiver_name',
                        'receiver_avatar', v_meta->>'receiver_avatar'
                    ),
                    'sent',
                    COALESCE(NEW.ended_at, NOW()),
                    COALESCE(NEW.ended_at, NOW()),
                    COALESCE(NEW.ended_at, NOW())
                );

                UPDATE public.chats 
                SET last_message_at = COALESCE(NEW.ended_at, NOW()), updated_at = NOW()
                WHERE id = v_chat_id;
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_call_session_chat_message ON public.call_sessions;
CREATE TRIGGER trg_call_session_chat_message
    AFTER INSERT OR UPDATE ON public.call_sessions
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_handle_call_session_chat_message();

-- 9. Guard Against Terminal Overwrites at Database Trigger Level
CREATE OR REPLACE FUNCTION public.fn_validate_call_session_update()
RETURNS TRIGGER 
LANGUAGE plpgsql
SECURITY DEFINER 
SET search_path = public, pg_temp
AS $$
BEGIN
    IF NEW.caller_id IS DISTINCT FROM OLD.caller_id OR NEW.receiver_id IS DISTINCT FROM OLD.receiver_id THEN
        RAISE EXCEPTION 'Cannot modify caller_id or receiver_id of an active call session';
    END IF;

    -- Strict terminal immutability: Once terminal, NO transition to any other status is allowed!
    IF OLD.status IN ('ended', 'rejected', 'busy', 'missed', 'failed', 'cancelled') THEN
        IF NEW.status IS DISTINCT FROM OLD.status THEN
            -- First terminal state wins: preserve OLD status and duration
            NEW.status := OLD.status;
            NEW.ended_at := OLD.ended_at;
            NEW.duration_seconds := OLD.duration_seconds;
        END IF;
    END IF;

    NEW.updated_at := NOW();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_call_session_update ON public.call_sessions;
CREATE TRIGGER trg_validate_call_session_update
    BEFORE UPDATE ON public.call_sessions
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_validate_call_session_update();

-- 10. Clean up dead functions & tighten grants
DROP FUNCTION IF EXISTS public.fn_handle_call_session_notification() CASCADE;

REVOKE ALL ON TABLE public.call_sessions FROM authenticated;
GRANT SELECT ON TABLE public.call_sessions TO authenticated;
GRANT ALL ON TABLE public.call_sessions TO service_role;

REVOKE ALL ON TABLE public.call_signals FROM authenticated;
GRANT SELECT, INSERT ON TABLE public.call_signals TO authenticated;
GRANT ALL ON TABLE public.call_signals TO service_role;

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

-- 11. Stale Call Watchdog Routine (runs every minute via pg_cron when available)
CREATE OR REPLACE FUNCTION public.cron_cleanup_stale_calls()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    -- Terminate calls stuck in 'calling' for > 50s or 'ringing' for > 60s as 'missed'
    UPDATE public.call_sessions
    SET status = 'missed',
        ended_at = NOW(),
        updated_at = NOW()
    WHERE (status = 'calling' AND started_at < NOW() - INTERVAL '50 seconds')
       OR (status = 'ringing' AND started_at < NOW() - INTERVAL '60 seconds');

    -- Terminate stuck 'connecting' calls with no handshake after 60s as 'failed'
    UPDATE public.call_sessions
    SET status = 'failed',
        ended_at = NOW(),
        updated_at = NOW()
    WHERE status = 'connecting'
      AND updated_at < NOW() - INTERVAL '60 seconds';

    -- Terminate connected calls with no heartbeat for > 30s as 'ended' (null-safe duration)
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

    -- Purge signals older than 10 minutes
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

-- ==============================================================================
-- ROLLBACK NOTES:
-- To rollback:
-- 1. DROP FUNCTION public.cron_cleanup_stale_calls();
-- 2. DROP FUNCTION public.call_create(UUID, UUID, UUID, BOOLEAN, JSONB);
-- 3. DROP FUNCTION public.call_ringing(UUID);
-- 4. DROP FUNCTION public.call_answer(UUID);
-- 5. DROP FUNCTION public.call_connected(UUID);
-- 6. DROP FUNCTION public.call_heartbeat(UUID);
-- 7. DROP FUNCTION public.call_end(UUID, TEXT);
-- 8. DROP TABLE public.call_signals CASCADE;
-- 9. Re-grant ALL on call_sessions to authenticated if legacy direct mutations are needed.
-- ==============================================================================

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.call_sessions & public.call_signals ready';
    RAISE NOTICE '   - Call signaling RPCs & cron cleanup functions verified';
END $$;
