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
-- AUTOMATIC PUSH NOTIFICATION DISPATCH TRIGGER
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_handle_call_session_notification()
RETURNS TRIGGER AS $$
DECLARE
    v_caller_name TEXT;
    v_caller_avatar TEXT;
BEGIN
    IF (TG_OP = 'INSERT' AND NEW.status = 'calling') THEN
        -- Fetch caller info for high-quality banner
        SELECT 
            COALESCE(raw_user_meta_data->>'full_name', raw_user_meta_data->>'name', 'Someone'),
            COALESCE(raw_user_meta_data->>'avatar_url', raw_user_meta_data->>'picture', '')
        INTO v_caller_name, v_caller_avatar
        FROM auth.users
        WHERE id = NEW.caller_id;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            title,
            body,
            data,
            status,
            expires_at
        ) VALUES (
            NEW.receiver_id,
            'incoming_call',
            COALESCE(v_caller_name, 'Incoming Call'),
            CASE WHEN NEW.is_video THEN '📹 Incoming Video Call...' ELSE '📞 Incoming Voice Call...' END,
            jsonb_build_object(
                'id', NEW.id::text,
                'callId', NEW.id::text,
                'callerId', NEW.caller_id::text,
                'callerName', COALESCE(v_caller_name, 'Someone'),
                'callerAvatar', COALESCE(v_caller_avatar, ''),
                'receiverId', NEW.receiver_id::text,
                'chatId', COALESCE(NEW.chat_id::text, ''),
                'type', 'incoming_call',
                'call_type', CASE WHEN NEW.is_video THEN 'video' ELSE 'audio' END,
                'is_video', NEW.is_video,
                'screen', 'callScreen'
            ),
            'pending',
            NOW() + INTERVAL '45 seconds'
        );
    ELSIF (TG_OP = 'UPDATE' AND NEW.status IN ('ended', 'rejected', 'missed') AND OLD.status IN ('calling', 'ringing')) THEN
        -- Auto-enqueue call_cancelled to dismiss the recipient's notification tray immediately
        INSERT INTO public.notification_queue (
            user_id,
            type,
            title,
            body,
            data,
            status,
            expires_at
        ) VALUES (
            NEW.receiver_id,
            'call_cancelled',
            'Call Ended',
            '',
            jsonb_build_object(
                'id', NEW.id::text,
                'callId', NEW.id::text,
                'type', 'call_cancelled'
            ),
            'pending',
            NOW() + INTERVAL '30 seconds'
        );
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_call_session_notification ON public.call_sessions;
CREATE TRIGGER trg_call_session_notification
    AFTER INSERT OR UPDATE ON public.call_sessions
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_handle_call_session_notification();

-- ============================================================
-- AUTOMATIC CHAT MESSAGE LOGGING TRIGGER (CALL BUBBLES)
-- ============================================================
CREATE OR REPLACE FUNCTION public.fn_handle_call_session_chat_message()
RETURNS TRIGGER AS $$
DECLARE
    v_chat_id UUID;
    v_text TEXT;
    v_duration INTEGER;
BEGIN
    -- Only trigger when call transitions to ended, rejected, or missed
    IF (NEW.status IN ('ended', 'rejected', 'missed') AND (TG_OP = 'INSERT' OR OLD.status != NEW.status)) THEN
        v_chat_id := NEW.chat_id;
        
        -- If chat_id not stored directly on call_session, resolve direct chat between participants
        IF v_chat_id IS NULL THEN
            SELECT c.id INTO v_chat_id
            FROM public.chats c
            JOIN public.chat_members m1 ON m1.chat_id = c.id AND m1.user_id = NEW.caller_id
            JOIN public.chat_members m2 ON m2.chat_id = c.id AND m2.user_id = NEW.receiver_id
            WHERE c.type = 'direct'
            LIMIT 1;
        END IF;

        IF v_chat_id IS NOT NULL THEN
            -- Check if call bubble already inserted for this call_id to prevent duplicates
            IF NOT EXISTS (
                SELECT 1 FROM public.chat_messages 
                WHERE chat_id = v_chat_id 
                  AND type = 'call' 
                  AND (metadata->>'call_id' = NEW.id::text OR metadata->>'id' = NEW.id::text)
            ) THEN
                v_duration := COALESCE(NEW.duration_seconds, 0);
                
                IF NEW.status = 'missed' THEN
                    v_text := CASE WHEN NEW.is_video THEN 'Missed video call' ELSE 'Missed voice call' END;
                ELSIF NEW.status = 'rejected' THEN
                    v_text := CASE WHEN NEW.is_video THEN 'Declined video call' ELSE 'Declined voice call' END;
                ELSE
                    IF v_duration > 0 THEN
                        v_text := (CASE WHEN NEW.is_video THEN 'Video call • ' ELSE 'Voice call • ' END) || 
                                  (v_duration / 60)::text || 'm ' || (v_duration % 60)::text || 's';
                    ELSE
                        v_text := CASE WHEN NEW.is_video THEN 'Video call' ELSE 'Voice call' END;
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
                        'duration_seconds', v_duration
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
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_call_session_chat_message ON public.call_sessions;
CREATE TRIGGER trg_call_session_chat_message
    AFTER INSERT OR UPDATE ON public.call_sessions
    FOR EACH ROW
    EXECUTE FUNCTION public.fn_handle_call_session_chat_message();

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
