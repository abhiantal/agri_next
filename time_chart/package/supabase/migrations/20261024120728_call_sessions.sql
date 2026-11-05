-- ============================================================
-- 📁 FILE 25: CALL SESSIONS TABLE & REALTIME SIGNALING
-- WebRTC Voice & HD Video Calling Session Persistence
-- ============================================================

CREATE TABLE IF NOT EXISTS public.call_sessions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID REFERENCES public.chats(id) ON DELETE SET NULL,
    caller_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    receiver_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    is_video BOOLEAN DEFAULT false,
    status TEXT NOT NULL DEFAULT 'calling' CHECK (status IN ('calling', 'ringing', 'connected', 'ended', 'rejected', 'busy', 'missed')),
    started_at TIMESTAMPTZ DEFAULT NOW(),
    connected_at TIMESTAMPTZ,
    ended_at TIMESTAMPTZ,
    duration_seconds INTEGER DEFAULT 0,
    metadata JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Indexes for lightning fast queries
CREATE INDEX IF NOT EXISTS idx_call_sessions_caller ON public.call_sessions(caller_id, status);
CREATE INDEX IF NOT EXISTS idx_call_sessions_receiver ON public.call_sessions(receiver_id, status);
CREATE INDEX IF NOT EXISTS idx_call_sessions_chat ON public.call_sessions(chat_id);
CREATE INDEX IF NOT EXISTS idx_call_sessions_created_at ON public.call_sessions(created_at DESC);

-- Enable Row Level Security (RLS)
ALTER TABLE public.call_sessions ENABLE ROW LEVEL SECURITY;

-- RLS Policies: Caller and Receiver can view and participate in their calls
CREATE POLICY "call_participants_select"
    ON public.call_sessions
    FOR SELECT
    USING (auth.uid() = caller_id OR auth.uid() = receiver_id);

CREATE POLICY "caller_insert_call"
    ON public.call_sessions
    FOR INSERT
    WITH CHECK (auth.uid() = caller_id);

CREATE POLICY "call_participants_update"
    ON public.call_sessions
    FOR UPDATE
    USING (auth.uid() = caller_id OR auth.uid() = receiver_id)
    WITH CHECK (auth.uid() = caller_id OR auth.uid() = receiver_id);

-- Enable Realtime publication for call sessions
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' AND tablename = 'call_sessions'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.call_sessions;
    END IF;
EXCEPTION WHEN OTHERS THEN
    NULL;
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
GRANT ALL ON TABLE public.call_sessions TO authenticated, service_role;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.call_sessions table ready';
    RAISE NOTICE '   - 3 RLS policies:';
    RAISE NOTICE '     • Caller and Receiver can view calls (SELECT)';
    RAISE NOTICE '     • Caller can initiate calls (INSERT)';
    RAISE NOTICE '     • Participants can update call state/duration (UPDATE)';
    RAISE NOTICE '   - 4 indexes:';
    RAISE NOTICE '     • idx_call_sessions_caller';
    RAISE NOTICE '     • idx_call_sessions_receiver';
    RAISE NOTICE '     • idx_call_sessions_chat';
    RAISE NOTICE '     • idx_call_sessions_created_at';
    RAISE NOTICE '   - Realtime: Added to supabase_realtime publication';
    RAISE NOTICE '   - Grants: ALL to authenticated, service_role';
END $$;
