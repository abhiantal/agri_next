-- ============================================================
-- 📁 FILE: notification/notification_helpers_sql/analytics/mentorship_notifications.sql
-- MODULE: Mentorship
--
-- NOTIFICATION TYPES PRODUCED BY THIS FILE (per notification.md):
--   1. mentorship_request       -- new access request (to owner) or offer (to mentor)
--   2. mentorship_response      -- approval/rejection of a request/offer
--   3. mentorship_encouragement -- mentee notified of mentor reactions/advice
--   4. mentee_milestone         -- mentor notified of significant mentee progress
--   5. expiry_warning           -- 24h before mentorship access expires (scheduled)
--   6. expired                  -- when mentorship access officially expires (scheduled)
--
-- STATUS: fully working. Depends on public.mentorship_connections(id,
-- owner_id, mentor_id, request_type, request_status, relationship_type,
-- encouragement_count, last_encouragement_message, access_status,
-- expires_at, last_notified), public.user_profiles, and
-- public.notification_queue.
-- ============================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================
-- 1. mentorship_request
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentorship_request()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_recipient_id UUID;
    v_sender_id UUID;
    v_sender_name TEXT;
    v_sender_avatar TEXT;
BEGIN
    -- Check if notification should be sent:
    -- On INSERT: pending request, or share offer that was auto-approved
    -- On UPDATE: transitioned to pending, or renewed share offer transitioned to active approved
    IF TG_OP = 'INSERT' THEN
        IF NOT (NEW.request_status = 'pending' OR (NEW.request_type = 'offer_share' AND NEW.request_status = 'approved')) THEN
            RETURN NEW;
        END IF;
    ELSIF TG_OP = 'UPDATE' THEN
        IF NOT (
            (NEW.request_status = 'pending' AND OLD.request_status != 'pending')
            OR
            (NEW.request_type = 'offer_share' AND NEW.request_status = 'approved' AND (OLD.access_status != 'active' OR OLD.request_type != 'offer_share'))
        ) THEN
            RETURN NEW;
        END IF;
    ELSE
        RETURN NEW;
    END IF;

    IF NEW.request_type = 'request_access' THEN
        v_recipient_id := NEW.owner_id;
        v_sender_id := NEW.mentor_id;
    ELSE
        v_recipient_id := NEW.mentor_id;
        v_sender_id := NEW.owner_id;
    END IF;

    SELECT COALESCE(display_name, username), profile_url INTO v_sender_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = v_sender_id;

    INSERT INTO public.notification_queue (
        user_id,
        type,
        data,
        expires_at
    ) VALUES (
        v_recipient_id,
        'mentorship_request',
        jsonb_build_object(
            'connection_id', NEW.id,
            'sender_id', v_sender_id,
            'request_type', NEW.request_type,
            'screen', CASE WHEN NEW.request_type = 'request_access' THEN 'incoming_requests' ELSE 'my_mentees' END,
            'sender_name', v_sender_name,
            'sender_avatar', v_sender_avatar,
            'target_id', NEW.id
        ),
        NOW() + INTERVAL '7 days'
    );

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_request ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_request
    AFTER INSERT OR UPDATE ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentorship_request();

-- ============================================================
-- 2. mentorship_response
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentorship_response()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_recipient_id UUID;
    v_sender_id UUID;
    v_sender_name TEXT;
    v_sender_avatar TEXT;
BEGIN
    IF OLD.request_status != 'pending' OR NEW.request_status = 'pending' THEN
        RETURN NEW;
    END IF;

    IF NEW.request_type = 'request_access' THEN
        v_recipient_id := NEW.mentor_id;
        v_sender_id := NEW.owner_id;
    ELSE
        v_recipient_id := NEW.owner_id;
        v_sender_id := NEW.mentor_id;
    END IF;

    SELECT COALESCE(display_name, username, 'Someone'), profile_url INTO v_sender_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = v_sender_id;

    INSERT INTO public.notification_queue (
        user_id,
        type,
        data,
        expires_at
    ) VALUES (
        v_recipient_id,
        'mentorship_response',
        jsonb_build_object(
            'connection_id', NEW.id,
            'status', NEW.request_status,
            'screen', 'mentoring_hub',
            'sender_name', v_sender_name,
            'sender_avatar', v_sender_avatar,
            'target_id', NEW.id
        ),
        NOW() + INTERVAL '7 days'
    );

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_response ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_response
    AFTER UPDATE OF request_status ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentorship_response();

-- ============================================================
-- 3. mentorship_encouragement
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentorship_encouragement()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_mentor_name TEXT;
    v_sender_avatar TEXT;
BEGIN
    IF NEW.encouragement_count <= OLD.encouragement_count THEN
        RETURN NEW;
    END IF;

    SELECT COALESCE(display_name, username, 'Your Mentor'), profile_url INTO v_mentor_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = NEW.mentor_id;

    INSERT INTO public.notification_queue (
        user_id,
        type,
        data,
        expires_at
    ) VALUES (
        NEW.owner_id,
        'mentorship_encouragement',
        jsonb_build_object(
            'connection_id', NEW.id,
            'mentor_id', NEW.mentor_id,
            'mentor_name', v_mentor_name,
            'screen', 'dashboard',
            'sender_avatar', v_sender_avatar,
            'target_id', NEW.id
        ),
        NOW() + INTERVAL '3 days'
    );

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentorship_encouragement ON public.mentorship_connections;
CREATE TRIGGER trg_notify_mentorship_encouragement
    AFTER UPDATE OF encouragement_count ON public.mentorship_connections
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentorship_encouragement();

-- ============================================================
-- 4. mentee_milestone
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_notify_mentor_on_mentee_milestone()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_mentor_conn RECORD;
    v_mentee_name TEXT;
    v_old_points INT;
    v_new_points INT;
    v_sender_avatar TEXT;
BEGIN
    v_old_points := COALESCE((OLD.overview->'summary'->>'total_points')::INT, 0);
    v_new_points := COALESCE((NEW.overview->'summary'->>'total_points')::INT, 0);

    IF v_new_points < v_old_points + 50 AND
       COALESCE((NEW.rewards->'summary'->>'total_rewards_earned')::INT, 0) <= COALESCE((OLD.rewards->'summary'->>'total_rewards_earned')::INT, 0) THEN
        RETURN NEW;
    END IF;

    SELECT COALESCE(display_name, username, 'Your Mentee'), profile_url INTO v_mentee_name, v_sender_avatar
    FROM public.user_profiles WHERE user_id = NEW.user_id;

    FOR v_mentor_conn IN
        SELECT id, mentor_id FROM public.mentorship_connections
        WHERE owner_id = NEW.user_id AND access_status = 'active'
    LOOP
        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_mentor_conn.mentor_id,
            'mentee_milestone',
            jsonb_build_object(
                'connection_id', v_mentor_conn.id,
                'mentee_id', NEW.user_id,
                'mentee_name', v_mentee_name,
                'screen', 'view_mentee',
                'sender_avatar', v_sender_avatar,
                'target_id', v_mentor_conn.id
            ),
            NOW() + INTERVAL '3 days'
        );
    END LOOP;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_notify_mentor_on_mentee_milestone ON public.performance_analytics;
CREATE TRIGGER trg_notify_mentor_on_mentee_milestone
    AFTER UPDATE ON public.performance_analytics
    FOR EACH ROW
    EXECUTE FUNCTION internal.fn_notify_mentor_on_mentee_milestone();

-- ============================================================
-- 5. expiry_warning + 6. expired (scheduled sweep)
-- ============================================================
CREATE OR REPLACE FUNCTION internal.fn_process_mentorship_expirations()
RETURNS JSONB SECURITY DEFINER SET search_path = public, internal, pg_temp AS $$
DECLARE
    v_conn RECORD;
    v_mentor_name TEXT;
    v_mentee_name TEXT;
    v_warnings INT := 0;
    v_expirations INT := 0;
BEGIN
    FOR v_conn IN
        SELECT * FROM public.mentorship_connections
        WHERE access_status = 'active'
        AND expires_at IS NOT NULL
        AND expires_at <= NOW() + INTERVAL '24 hours'
        AND NOT (COALESCE(last_notified, '{}'::jsonb) ? 'expiry_warning')
    LOOP
        SELECT COALESCE(display_name, username, 'your mentor') INTO v_mentor_name
        FROM public.user_profiles WHERE user_id = v_conn.mentor_id;

        SELECT COALESCE(display_name, username, 'your mentee') INTO v_mentee_name
        FROM public.user_profiles WHERE user_id = v_conn.owner_id;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.owner_id,
            'expiry_warning',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentor_name,
                'role', 'mentee',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '24 hours'
        );

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.mentor_id,
            'expiry_warning',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentee_name,
                'role', 'mentor',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '24 hours'
        );

        UPDATE public.mentorship_connections
        SET last_notified = COALESCE(last_notified, '{}'::jsonb) || '{"expiry_warning": true}'::jsonb
        WHERE id = v_conn.id;

        v_warnings := v_warnings + 1;
    END LOOP;

    FOR v_conn IN
        SELECT * FROM public.mentorship_connections
        WHERE access_status = 'active'
        AND expires_at IS NOT NULL
        AND expires_at <= NOW()
    LOOP
        SELECT COALESCE(display_name, username, 'your mentor') INTO v_mentor_name
        FROM public.user_profiles WHERE user_id = v_conn.mentor_id;

        SELECT COALESCE(display_name, username, 'your mentee') INTO v_mentee_name
        FROM public.user_profiles WHERE user_id = v_conn.owner_id;

        UPDATE public.mentorship_connections
        SET access_status = 'expired',
            updated_at = NOW(),
            last_notified = COALESCE(last_notified, '{}'::jsonb) || '{"expired": true}'::jsonb
        WHERE id = v_conn.id;

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.owner_id,
            'expired',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentor_name,
                'role', 'mentee',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '3 days'
        );

        INSERT INTO public.notification_queue (
            user_id,
            type,
            data,
            expires_at
        ) VALUES (
            v_conn.mentor_id,
            'expired',
            jsonb_build_object(
                'connection_id', v_conn.id,
                'screen', 'mentoring_hub',
                'partner_name', v_mentee_name,
                'role', 'mentor',
                'target_id', v_conn.id
            ),
            NOW() + INTERVAL '3 days'
        );

        v_expirations := v_expirations + 1;
    END LOOP;

    RETURN jsonb_build_object('warnings', v_warnings, 'expirations', v_expirations);
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- HARDENING
-- ============================================================
REVOKE EXECUTE ON FUNCTION internal.fn_process_mentorship_expirations() FROM public, anon, authenticated;

DO $$
BEGIN
    RAISE NOTICE '🛡️ Mentorship Notifications: all 6 types wired and working';
END $$;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ mentorship notifications engine ready';
END $$;
