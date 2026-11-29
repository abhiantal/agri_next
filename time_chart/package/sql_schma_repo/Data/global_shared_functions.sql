-- ==============================================================================
-- 🌐 GLOBAL SHARED FUNCTIONS & EXTENSIONS
-- File: package/sql_schma_repo/Data/global_shared_functions.sql
-- Purpose: Central source of truth for global extensions, schemas, and utilities
-- used across all database modules.
-- ==============================================================================

-- 1. BASE EXTENSIONS
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS pg_cron;

-- 2. BASE INTERNAL SCHEMA
CREATE SCHEMA IF NOT EXISTS internal;
REVOKE ALL ON SCHEMA internal FROM PUBLIC;
GRANT USAGE ON SCHEMA internal TO authenticated, anon, service_role;

-- ==============================================================================
-- 3. GLOBAL TRIGGER FUNCTION: update_updated_at_column
-- Automatically keeps 'updated_at' column current on row updates.
-- Replaces duplicated definitions across all modules.
-- ==============================================================================
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER
SECURITY INVOKER
SET search_path = ''
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

GRANT EXECUTE ON FUNCTION public.update_updated_at_column() TO postgres, service_role, authenticated;

-- ==============================================================================
-- 4. GLOBAL TIMEZONE RESOLVER: internal.fn_get_user_tz
-- Resolves the effective IANA timezone for a user with hierarchical fallback:
--   1. public.user_profiles.timezone (primary source updated by app)
--   2. public.user_settings.localization->>'timezone' (settings preference)
--   3. Fallback default: 'Asia/Kolkata'
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.fn_get_user_tz(p_user_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_tz TEXT;
BEGIN
    IF p_user_id IS NULL THEN
        RETURN 'Asia/Kolkata';
    END IF;

    -- 1. Check user_profiles.timezone
    BEGIN
        SELECT NULLIF(TRIM(timezone), '') INTO v_tz
        FROM public.user_profiles
        WHERE user_id = p_user_id;

        IF v_tz IS NOT NULL AND v_tz <> '' AND v_tz <> 'auto' AND v_tz <> 'UTC' THEN
            IF EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = v_tz) THEN
                RETURN v_tz;
            END IF;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    -- 2. Check user_settings.localization->>'timezone'
    BEGIN
        SELECT NULLIF(TRIM(localization->>'timezone'), 'auto') INTO v_tz
        FROM public.user_settings
        WHERE user_id = p_user_id;

        IF v_tz IS NOT NULL AND v_tz <> '' AND v_tz <> 'auto' AND v_tz <> 'UTC' THEN
            IF EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = v_tz) THEN
                RETURN v_tz;
            END IF;
        END IF;
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    RETURN 'Asia/Kolkata';
EXCEPTION WHEN OTHERS THEN
    RETURN 'Asia/Kolkata';
END;
$$;

GRANT EXECUTE ON FUNCTION internal.fn_get_user_tz(UUID) TO postgres, service_role, authenticated;

-- ==============================================================================
-- 5. GLOBAL TIMESTAMP PARSER: internal.fn_cast_to_timestamptz
-- Safely parses ISO or timezone-agnostic string into TIMESTAMPTZ using the user's
-- local timezone.
-- ==============================================================================
CREATE OR REPLACE FUNCTION internal.fn_cast_to_timestamptz(p_time_str TEXT, p_user_id UUID DEFAULT NULL)
RETURNS TIMESTAMPTZ
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, internal, pg_temp
AS $$
DECLARE
    v_tz TEXT;
BEGIN
    IF p_time_str IS NULL OR p_time_str = '' THEN
        RETURN NULL;
    END IF;

    v_tz := internal.fn_get_user_tz(p_user_id);

    IF p_time_str ~ 'Z$' OR p_time_str ~ '[+-]\d{2}(:?\d{2})?$' THEN
        RETURN p_time_str::TIMESTAMPTZ;
    ELSE
        RETURN (p_time_str::TIMESTAMP) AT TIME ZONE v_tz;
    END IF;
EXCEPTION WHEN OTHERS THEN
    RETURN p_time_str::TIMESTAMPTZ;
END;
$$;

GRANT EXECUTE ON FUNCTION internal.fn_cast_to_timestamptz(TEXT, UUID) TO postgres, service_role, authenticated;

-- ============================================================
-- VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '✅ global shared extensions & internal helper functions ready';
    RAISE NOTICE '   - update_updated_at_column, fn_get_user_tz, fn_cast_to_timestamptz';
END $$;
