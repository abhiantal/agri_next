-- ============================================================
-- 📁 FILE 12: FCM TOKENS TABLE
-- Complete table with all functions and triggers
-- ============================================================

-- ============================================================
-- TABLE
-- ============================================================
CREATE TABLE IF NOT EXISTS public.fcm_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    token TEXT NOT NULL,
    platform TEXT NOT NULL CHECK (platform IN ('android', 'ios', 'web')),
    device_info JSONB DEFAULT '{}'::jsonb,
    app_version TEXT,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, token)
);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_fcm_tokens_user_id ON public.fcm_tokens(user_id);
CREATE INDEX IF NOT EXISTS idx_fcm_tokens_platform ON public.fcm_tokens(platform);
CREATE INDEX IF NOT EXISTS idx_fcm_tokens_updated ON public.fcm_tokens(updated_at);
CREATE INDEX IF NOT EXISTS idx_fcm_tokens_active ON public.fcm_tokens(user_id) WHERE is_active = TRUE;

-- ============================================================
-- RLS
-- ============================================================
ALTER TABLE public.fcm_tokens ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    DROP POLICY IF EXISTS "fcm_tokens_all_own" ON public.fcm_tokens;
    CREATE POLICY "fcm_tokens_all_own" ON public.fcm_tokens
        FOR ALL
        TO authenticated
        USING (auth.uid() = user_id)
        WITH CHECK (auth.uid() = user_id);

    DROP POLICY IF EXISTS "service_role_all_fcm_tokens" ON public.fcm_tokens;
    CREATE POLICY "service_role_all_fcm_tokens" ON public.fcm_tokens
        FOR ALL TO service_role
        USING (true)
        WITH CHECK (true);
END $$;

-- ============================================================
-- INTERNAL HELPER / TRIGGER FOR DEVICE CONFLICT RESOLUTION
-- Runs with SECURITY DEFINER in internal schema (not exposed to API)
-- ============================================================
CREATE SCHEMA IF NOT EXISTS internal;

CREATE OR REPLACE FUNCTION internal.trg_deactivate_conflicting_fcm_tokens()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    IF NEW.is_active = TRUE THEN
        -- Deactivate this token for any other user who previously logged in on this device
        UPDATE public.fcm_tokens
        SET is_active = FALSE, updated_at = NOW()
        WHERE token = NEW.token 
          AND user_id != NEW.user_id 
          AND is_active = TRUE;

        -- Deactivate other active tokens for this user on the same platform
        UPDATE public.fcm_tokens
        SET is_active = FALSE, updated_at = NOW()
        WHERE user_id = NEW.user_id 
          AND platform = NEW.platform 
          AND token != NEW.token 
          AND is_active = TRUE;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_fcm_token_device_cleanup ON public.fcm_tokens;
CREATE TRIGGER trg_fcm_token_device_cleanup
    AFTER INSERT OR UPDATE OF is_active, token ON public.fcm_tokens
    FOR EACH ROW
    WHEN (NEW.is_active = TRUE)
    EXECUTE FUNCTION internal.trg_deactivate_conflicting_fcm_tokens();

-- ============================================================
-- FUNCTION 1: Upsert FCM token (SECURITY INVOKER — safe for public API)
-- ============================================================
CREATE OR REPLACE FUNCTION public.upsert_fcm_token(
    p_user_id UUID,
    p_token TEXT,
    p_platform TEXT,
    p_device_info JSONB DEFAULT NULL,
    p_app_version TEXT DEFAULT NULL
)
RETURNS void
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check (handles NULL p_user_id / NULL auth.uid())
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    INSERT INTO public.fcm_tokens (
        user_id,
        token,
        platform,
        device_info,
        app_version,
        is_active
    )
    VALUES (
        p_user_id,
        p_token,
        p_platform,
        COALESCE(p_device_info, '{}'::jsonb),
        p_app_version,
        TRUE
    )
    ON CONFLICT (user_id, token)
    DO UPDATE SET
        platform = EXCLUDED.platform,
        device_info = EXCLUDED.device_info,
        app_version = EXCLUDED.app_version,
        is_active = TRUE,
        updated_at = NOW();
END;
$$;

-- ============================================================
-- FUNCTION 2: Remove FCM token (SECURITY INVOKER — safe for public API)
-- ============================================================
CREATE OR REPLACE FUNCTION public.remove_fcm_token(
    p_user_id UUID,
    p_token TEXT DEFAULT NULL
)
RETURNS void
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check (handles NULL p_user_id / NULL auth.uid())
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_token IS NULL THEN
        -- Deactivate all tokens for user
        UPDATE public.fcm_tokens
        SET is_active = FALSE, updated_at = NOW()
        WHERE user_id = p_user_id;
    ELSE
        -- Deactivate specific token
        UPDATE public.fcm_tokens
        SET is_active = FALSE, updated_at = NOW()
        WHERE user_id = p_user_id AND token = p_token;
    END IF;
END;
$$;

-- ============================================================
-- FUNCTION 2B: Claim device token (SECURITY DEFINER — allows hardware reassignment)
-- ============================================================
CREATE OR REPLACE FUNCTION public.claim_fcm_token(p_token TEXT)
RETURNS void
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    -- Deactivate this physical device token for any other user account previously signed in
    UPDATE public.fcm_tokens
    SET is_active = FALSE, updated_at = NOW()
    WHERE token = p_token AND user_id != auth.uid();
END;
$$;
ALTER FUNCTION public.claim_fcm_token(TEXT) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.claim_fcm_token(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_fcm_token(TEXT) TO authenticated, service_role;

-- ============================================================
-- FUNCTION 3: Get user FCM tokens
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_user_fcm_tokens(p_user_id UUID)
RETURNS TABLE (token TEXT, platform TEXT)
SECURITY INVOKER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    -- [SECURITY] Ownership check (handles NULL p_user_id / NULL auth.uid())
    IF auth.role() != 'service_role'
       AND (auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid()) THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    RETURN QUERY
    SELECT ft.token, ft.platform
    FROM public.fcm_tokens ft
    WHERE ft.user_id = p_user_id AND ft.is_active = TRUE;
END;
$$;

-- ============================================================
-- TRIGGER: Updated at
-- ============================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_update_fcm_tokens_updated_at') THEN
        CREATE TRIGGER trg_update_fcm_tokens_updated_at
            BEFORE UPDATE ON public.fcm_tokens
            FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
    END IF;
END $$;

-- ============================================================
-- GRANTS
-- ============================================================
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC;
GRANT ALL ON TABLE public.fcm_tokens TO postgres, service_role, authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_fcm_token(UUID, TEXT, TEXT, JSONB, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.remove_fcm_token(UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_user_fcm_tokens(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO service_role, postgres;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ public.fcm_tokens table ready';
    RAISE NOTICE '   - 1 trigger: trg_update_fcm_tokens_updated_at';
    RAISE NOTICE '   - 3 functions:';
    RAISE NOTICE '     • upsert_fcm_token()';
    RAISE NOTICE '     • remove_fcm_token()';
    RAISE NOTICE '     • get_user_fcm_tokens()';
    RAISE NOTICE '   - 1 RLS policy';
    RAISE NOTICE '   - 4 indexes';
END $$;
