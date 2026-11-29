-- ============================================================================
-- MIGRATION: 20261126000200_auth_profile_settings_audit_hardening.sql
-- Purpose  : Idempotent, non-destructive security, RLS, RPC, trigger, and
--            data-lifecycle hardening for Authentication, User Profile, and
--            User Settings modules:
--              1. Tighten public.user_profiles RLS & table grants so anon can
--                 no longer bulk-scrape user emails/profiles while preserving
--                 username availability & suggestion RPCs for onboarding
--              2. Harden pg_temp search_path on auth/profile/settings SECURITY
--                 DEFINER functions & triggers
--              3. Bound loop attempts & limit in public.suggest_usernames
--              4. Repair user_settings RLS DO-block, add NULL-safe IS DISTINCT
--                 FROM ownership checks to all 5 user settings RPCs (including
--                 export/import), fix reset_user_settings category defaults, and
--                 align should_send_notification with user timezone & array/items
--              5. Revoke PUBLIC/anon/authenticated EXECUTE from arbitrary
--                 storage deleter delete_storage_object(TEXT, TEXT) (IDOR fix)
--              6. Harden clear_user_data & delete_own_account/cleanup trigger
--                 with NULL-safe checks, internal.* revokes, SECURITY DEFINER
--                 wrappers, and cleanup for reposts/reports/calls/feedback
-- Notes    : Zero tables, columns, or existing user data dropped/altered.
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS internal;

-- ============================================================================
-- 1. PUBLIC.USER_PROFILES — RLS, Grants & Trigger Hardening
-- ============================================================================
ALTER TABLE public.user_profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_profiles_select_own" ON public.user_profiles;
CREATE POLICY "user_profiles_select_own" ON public.user_profiles
    FOR SELECT TO authenticated
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_profiles_insert_own" ON public.user_profiles;
CREATE POLICY "user_profiles_insert_own" ON public.user_profiles
    FOR INSERT TO authenticated
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_profiles_update_own" ON public.user_profiles;
CREATE POLICY "user_profiles_update_own" ON public.user_profiles
    FOR UPDATE TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_profiles_delete_own" ON public.user_profiles;
CREATE POLICY "user_profiles_delete_own" ON public.user_profiles
    FOR DELETE TO authenticated
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_profiles_select_public" ON public.user_profiles;
CREATE POLICY "user_profiles_select_public" ON public.user_profiles
    FOR SELECT TO authenticated
    USING (is_profile_public = TRUE);

REVOKE ALL ON TABLE public.user_profiles FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.user_profiles TO authenticated;
GRANT ALL ON TABLE public.user_profiles TO service_role;

CREATE OR REPLACE FUNCTION internal.handle_new_user()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    new_username TEXT;
    new_display_name TEXT;
    new_avatar_url TEXT;
BEGIN
    new_username := COALESCE(
        NEW.raw_user_meta_data->>'username',
        split_part(NEW.email, '@', 1)
    );

    new_username := regexp_replace(new_username, '[^a-zA-Z0-9_]', '', 'g');

    IF length(new_username) < 3 THEN
        new_username := 'user_' || substr(NEW.id::text, 1, 8);
    END IF;

    IF EXISTS (SELECT 1 FROM public.user_profiles WHERE LOWER(username) = LOWER(new_username)) THEN
        new_username := substr(new_username, 1, 22) || '_' || substr(md5(random()::text), 1, 4);
    END IF;

    new_display_name := COALESCE(
        NEW.raw_user_meta_data->>'full_name',
        NEW.raw_user_meta_data->>'display_name',
        NEW.raw_user_meta_data->>'name',
        new_username
    );

    new_avatar_url := COALESCE(
        NEW.raw_user_meta_data->>'avatar_url',
        NEW.raw_user_meta_data->>'picture'
    );

    INSERT INTO public.user_profiles (
        id,
        user_id,
        email,
        username,
        display_name,
        profile_url,
        onboarding_completed,
        created_at,
        updated_at
    ) VALUES (
        NEW.id,
        NEW.id,
        NEW.email,
        new_username,
        new_display_name,
        new_avatar_url,
        FALSE,
        NOW(),
        NOW()
    )
    ON CONFLICT (user_id) DO UPDATE SET
        email = EXCLUDED.email,
        updated_at = NOW();

    RETURN NEW;

EXCEPTION
    WHEN unique_violation THEN
        BEGIN
            INSERT INTO public.user_profiles (
                id,
                user_id,
                email,
                username,
                display_name,
                profile_url,
                onboarding_completed,
                created_at,
                updated_at
            ) VALUES (
                NEW.id,
                NEW.id,
                NEW.email,
                'user_' || substr(NEW.id::text, 1, 8) || '_' || substr(md5(random()::text), 1, 4),
                new_display_name,
                new_avatar_url,
                FALSE,
                NOW(),
                NOW()
            )
            ON CONFLICT (user_id) DO NOTHING;
        EXCEPTION
            WHEN OTHERS THEN
                RAISE WARNING 'Failed to create profile for user %: %', NEW.id, SQLERRM;
        END;
        RETURN NEW;

    WHEN OTHERS THEN
        RAISE WARNING 'Profile creation error for user %: %', NEW.id, SQLERRM;
        RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.check_username_available(
    p_username TEXT,
    p_exclude_user_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    clean_user TEXT;
    is_taken BOOLEAN;
BEGIN
    clean_user := LOWER(TRIM(COALESCE(p_username, '')));

    IF clean_user = '' OR length(clean_user) < 3 OR length(clean_user) > 30 THEN
        RETURN FALSE;
    END IF;

    IF clean_user !~ '^[a-z0-9_]{3,30}$' THEN
        RETURN FALSE;
    END IF;

    IF p_exclude_user_id IS NOT NULL THEN
        SELECT EXISTS (
            SELECT 1 FROM public.user_profiles
            WHERE LOWER(username) = clean_user AND user_id <> p_exclude_user_id
        ) INTO is_taken;
    ELSE
        SELECT EXISTS (
            SELECT 1 FROM public.user_profiles
            WHERE LOWER(username) = clean_user
        ) INTO is_taken;
    END IF;

    RETURN NOT is_taken;
END;
$$;

CREATE OR REPLACE FUNCTION public.suggest_usernames(
    p_base TEXT,
    p_display_name TEXT DEFAULT NULL,
    p_limit INT DEFAULT 4
)
RETURNS TEXT[]
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    base_clean TEXT;
    disp_clean TEXT;
    candidates TEXT[];
    results TEXT[] := ARRAY[]::TEXT[];
    cand TEXT;
    r INT;
    rnd_suffix INT;
    v_limit INT := LEAST(GREATEST(COALESCE(p_limit, 4), 1), 20);
    v_attempts INT := 0;
BEGIN
    base_clean := regexp_replace(LOWER(TRIM(COALESCE(p_base, ''))), '[^a-z0-9_]', '', 'g');
    IF base_clean = '' THEN
        base_clean := 'user';
    END IF;
    IF length(base_clean) > 20 THEN
        base_clean := substr(base_clean, 1, 20);
    END IF;

    disp_clean := regexp_replace(LOWER(TRIM(COALESCE(p_display_name, ''))), '[^a-z0-9_]', '', 'g');
    IF length(disp_clean) > 20 THEN
        disp_clean := substr(disp_clean, 1, 20);
    END IF;

    rnd_suffix := floor(random() * 90 + 10)::int;

    candidates := ARRAY[
        base_clean || '_' || rnd_suffix,
        'the_' || base_clean,
        'iam_' || base_clean,
        base_clean || '_tc',
        base_clean || '_official',
        base_clean || floor(random() * 900 + 100)::int
    ];

    IF disp_clean <> '' AND disp_clean <> base_clean THEN
        candidates := candidates || ARRAY[
            disp_clean,
            disp_clean || '_' || rnd_suffix,
            'iam_' || disp_clean,
            disp_clean || '_official'
        ];
    END IF;

    FOREACH cand IN ARRAY candidates LOOP
        cand := regexp_replace(cand, '[^a-z0-9_]', '', 'g');
        IF length(cand) >= 3 AND length(cand) <= 30 THEN
            IF NOT EXISTS (SELECT 1 FROM public.user_profiles WHERE LOWER(username) = cand) THEN
                IF NOT (cand = ANY(results)) THEN
                    results := array_append(results, cand);
                END IF;
            END IF;
        END IF;
        EXIT WHEN array_length(results, 1) >= v_limit;
    END LOOP;

    WHILE COALESCE(array_length(results, 1), 0) < v_limit AND v_attempts < 50 LOOP
        v_attempts := v_attempts + 1;
        r := floor(random() * 9000 + 1000)::int;
        cand := substr(base_clean, 1, 20) || '_' || r;
        IF NOT EXISTS (SELECT 1 FROM public.user_profiles WHERE LOWER(username) = cand) THEN
            IF NOT (cand = ANY(results)) THEN
                results := array_append(results, cand);
            END IF;
        END IF;
    END LOOP;

    RETURN results;
END;
$$;

REVOKE ALL ON FUNCTION internal.handle_new_user() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.handle_new_user() TO postgres, service_role;
GRANT EXECUTE ON FUNCTION public.check_username_available(TEXT, UUID) TO authenticated, anon, service_role;
GRANT EXECUTE ON FUNCTION public.suggest_usernames(TEXT, TEXT, INT) TO authenticated, anon, service_role;

-- ============================================================================
-- 2. PUBLIC.USER_SETTINGS — RLS, Grants, RPC & Trigger Hardening
-- ============================================================================
ALTER TABLE public.user_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_settings_select_own" ON public.user_settings;
CREATE POLICY "user_settings_select_own" ON public.user_settings
    FOR SELECT TO authenticated
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_settings_insert_own" ON public.user_settings;
CREATE POLICY "user_settings_insert_own" ON public.user_settings
    FOR INSERT TO authenticated
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_settings_update_own" ON public.user_settings;
CREATE POLICY "user_settings_update_own" ON public.user_settings
    FOR UPDATE TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_settings_delete_own" ON public.user_settings;
CREATE POLICY "user_settings_delete_own" ON public.user_settings
    FOR DELETE TO authenticated
    USING (auth.uid() = user_id);

REVOKE ALL ON TABLE public.user_settings FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.user_settings TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.initialize_user_settings()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO public.user_settings (user_id)
    VALUES (NEW.id)
    ON CONFLICT (user_id) DO NOTHING;
    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Failed to initialize settings for user %: %', NEW.id, SQLERRM;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_user_setting(
    p_user_id UUID,
    p_category TEXT
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_settings JSONB;
BEGIN
    IF p_user_id IS NULL OR (p_user_id IS DISTINCT FROM auth.uid() AND auth.role() IS DISTINCT FROM 'service_role') THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_category IS NULL OR p_category NOT IN (
        'appearance', 'notifications', 'privacy', 'tasks', 'goals',
        'bucket_list', 'diary', 'chat', 'social', 'ai', 'competition',
        'security', 'data_storage', 'localization', 'accessibility',
        'experimental', 'widgets', 'analytics', 'mentoring', 'integrations'
    ) THEN
        RAISE EXCEPTION 'Invalid settings category: %', p_category;
    END IF;

    EXECUTE format('SELECT %I FROM public.user_settings WHERE user_id = $1', p_category)
    INTO v_settings
    USING p_user_id;

    RETURN v_settings;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_user_setting(
    p_user_id UUID,
    p_category TEXT,
    p_settings JSONB
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_updated JSONB;
BEGIN
    IF p_user_id IS NULL OR (p_user_id IS DISTINCT FROM auth.uid() AND auth.role() IS DISTINCT FROM 'service_role') THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_category IS NULL OR p_category NOT IN (
        'appearance', 'notifications', 'privacy', 'tasks', 'goals',
        'bucket_list', 'diary', 'chat', 'social', 'ai', 'competition',
        'security', 'data_storage', 'localization', 'accessibility',
        'experimental', 'widgets', 'analytics', 'mentoring', 'integrations'
    ) THEN
        RAISE EXCEPTION 'Invalid settings category: %', p_category;
    END IF;

    EXECUTE format(
        'UPDATE public.user_settings
         SET %I = COALESCE(%I, ''{}''::jsonb) || COALESCE($2, ''{}''::jsonb), updated_at = NOW()
         WHERE user_id = $1
         RETURNING %I',
        p_category, p_category, p_category
    )
    INTO v_updated
    USING p_user_id, p_settings;

    RETURN v_updated;
END;
$$;

CREATE OR REPLACE FUNCTION public.reset_user_settings(
    p_user_id UUID,
    p_category TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_default_expr TEXT;
BEGIN
    IF p_user_id IS NULL OR (p_user_id IS DISTINCT FROM auth.uid() AND auth.role() IS DISTINCT FROM 'service_role') THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_category IS NULL THEN
        DELETE FROM public.user_settings WHERE user_id = p_user_id;
        INSERT INTO public.user_settings (user_id) VALUES (p_user_id);
    ELSE
        IF p_category NOT IN (
            'appearance', 'notifications', 'privacy', 'tasks', 'goals',
            'bucket_list', 'diary', 'chat', 'social', 'ai', 'competition',
            'security', 'data_storage', 'localization', 'accessibility',
            'experimental', 'widgets', 'analytics', 'mentoring', 'integrations'
        ) THEN
            RAISE EXCEPTION 'Invalid settings category: %', p_category;
        END IF;

        SELECT pg_get_expr(d.adbin, d.adrelid)
        INTO v_default_expr
        FROM pg_attribute a
        JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
        WHERE a.attrelid = 'public.user_settings'::regclass
          AND a.attname = p_category
          AND NOT a.attisdropped;

        IF v_default_expr IS NULL THEN
            v_default_expr := '''{}''::jsonb';
        END IF;

        EXECUTE format(
            'UPDATE public.user_settings SET %I = (%s), updated_at = NOW() WHERE user_id = $1',
            p_category, v_default_expr
        )
        USING p_user_id;
    END IF;

    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.should_send_notification(
    p_user_id UUID,
    p_channel TEXT,
    p_type TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_settings JSONB;
    v_tz TEXT;
    v_local_ts TIMESTAMP;
    v_now TIME;
    v_quiet_start TIME;
    v_quiet_end TIME;
    v_current_day TEXT;
    v_days JSONB;
BEGIN
    SELECT notifications INTO v_settings
    FROM public.user_settings
    WHERE user_id = p_user_id;

    IF v_settings IS NULL THEN
        RETURN TRUE;
    END IF;

    IF COALESCE((v_settings->>'enabled')::boolean, TRUE) IS FALSE THEN
        RETURN FALSE;
    END IF;

    IF COALESCE((v_settings->'quiet_hours'->>'enabled')::boolean, FALSE) IS TRUE THEN
        v_tz := COALESCE(internal.fn_get_user_tz(p_user_id), 'UTC');
        v_local_ts := NOW() AT TIME ZONE v_tz;
        v_now := v_local_ts::time;
        v_quiet_start := (v_settings->'quiet_hours'->>'start')::time;
        v_quiet_end := (v_settings->'quiet_hours'->>'end')::time;
        v_current_day := LOWER(trim(to_char(v_local_ts, 'day')));

        v_days := v_settings->'quiet_hours'->'days';
        IF jsonb_typeof(v_days) = 'object' AND v_days ? 'items' THEN
            v_days := v_days->'items';
        END IF;

        IF v_quiet_start IS NOT NULL AND v_quiet_end IS NOT NULL AND (v_days IS NULL OR (jsonb_typeof(v_days) = 'array' AND v_days ? v_current_day)) THEN
            IF v_quiet_start > v_quiet_end THEN
                IF v_now >= v_quiet_start OR v_now <= v_quiet_end THEN
                    RETURN FALSE;
                END IF;
            ELSE
                IF v_now >= v_quiet_start AND v_now <= v_quiet_end THEN
                    RETURN FALSE;
                END IF;
            END IF;
        END IF;
    END IF;

    IF COALESCE((v_settings->'channels'->p_channel->>'enabled')::boolean, TRUE) IS FALSE THEN
        RETURN FALSE;
    END IF;

    IF p_type IS NOT NULL AND (v_settings->'channels'->p_channel ? p_type) THEN
        RETURN COALESCE((v_settings->'channels'->p_channel->>p_type)::boolean, TRUE);
    END IF;

    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.export_user_settings(p_user_id UUID)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_settings RECORD;
BEGIN
    IF p_user_id IS NULL OR (p_user_id IS DISTINCT FROM auth.uid() AND auth.role() IS DISTINCT FROM 'service_role') THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    SELECT * INTO v_settings
    FROM public.user_settings
    WHERE user_id = p_user_id;

    IF NOT FOUND THEN
        RETURN '{}'::jsonb;
    END IF;

    RETURN jsonb_build_object(
        'appearance', v_settings.appearance,
        'notifications', v_settings.notifications,
        'privacy', v_settings.privacy,
        'tasks', v_settings.tasks,
        'goals', v_settings.goals,
        'bucket_list', v_settings.bucket_list,
        'diary', v_settings.diary,
        'chat', v_settings.chat,
        'social', v_settings.social,
        'ai', v_settings.ai,
        'competition', v_settings.competition,
        'security', v_settings.security,
        'data_storage', v_settings.data_storage,
        'localization', v_settings.localization,
        'accessibility', v_settings.accessibility,
        'widgets', v_settings.widgets,
        'analytics', v_settings.analytics,
        'mentoring', v_settings.mentoring,
        'integrations', v_settings.integrations,
        'exported_at', NOW()
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.import_user_settings(
    p_user_id UUID,
    p_settings JSONB
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_user_id IS NULL OR (p_user_id IS DISTINCT FROM auth.uid() AND auth.role() IS DISTINCT FROM 'service_role') THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    UPDATE public.user_settings
    SET
        appearance = COALESCE(p_settings->'appearance', appearance),
        notifications = COALESCE(p_settings->'notifications', notifications),
        privacy = COALESCE(p_settings->'privacy', privacy),
        tasks = COALESCE(p_settings->'tasks', tasks),
        goals = COALESCE(p_settings->'goals', goals),
        bucket_list = COALESCE(p_settings->'bucket_list', bucket_list),
        diary = COALESCE(p_settings->'diary', diary),
        chat = COALESCE(p_settings->'chat', chat),
        social = COALESCE(p_settings->'social', social),
        ai = COALESCE(p_settings->'ai', ai),
        competition = COALESCE(p_settings->'competition', competition),
        security = COALESCE(p_settings->'security', security),
        data_storage = COALESCE(p_settings->'data_storage', data_storage),
        localization = COALESCE(p_settings->'localization', localization),
        accessibility = COALESCE(p_settings->'accessibility', accessibility),
        widgets = COALESCE(p_settings->'widgets', widgets),
        analytics = COALESCE(p_settings->'analytics', analytics),
        mentoring = COALESCE(p_settings->'mentoring', mentoring),
        integrations = COALESCE(p_settings->'integrations', integrations),
        updated_at = NOW()
    WHERE user_id = p_user_id;

    RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION internal.sync_user_settings_open_to_chat()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_raw TEXT;
    v_open BOOLEAN;
BEGIN
    v_raw := LOWER(TRIM(COALESCE(NEW.chat->>'open_to_chat', '')));
    IF v_raw IN ('true', 'false') THEN
        v_open := (v_raw = 'true');
        UPDATE public.user_profiles
        SET open_to_chat = v_open,
            updated_at = NOW()
        WHERE user_id = NEW.user_id
          AND open_to_chat IS DISTINCT FROM v_open;
    END IF;
    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.should_send_notification(UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.should_send_notification(UUID, TEXT, TEXT) TO postgres, service_role;
REVOKE ALL ON FUNCTION public.initialize_user_settings() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.initialize_user_settings() TO postgres, service_role;
REVOKE ALL ON FUNCTION internal.sync_user_settings_open_to_chat() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.sync_user_settings_open_to_chat() TO postgres, service_role;

-- ============================================================================
-- 3. STORAGE OBJECT CLEANUP PRIVILEGE HARDENING (IDOR FIX)
-- ============================================================================
DO $$
BEGIN
    IF to_regprocedure('public.delete_storage_object(text,text)') IS NOT NULL THEN
        REVOKE ALL ON FUNCTION public.delete_storage_object(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
        GRANT EXECUTE ON FUNCTION public.delete_storage_object(TEXT, TEXT) TO postgres, service_role;
    END IF;

    IF to_regprocedure('internal.delete_storage_object(text,text)') IS NOT NULL THEN
        REVOKE ALL ON FUNCTION internal.delete_storage_object(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
        GRANT EXECUTE ON FUNCTION internal.delete_storage_object(TEXT, TEXT) TO postgres, service_role;
    END IF;
END $$;

-- ============================================================================
-- 4. ACCOUNT DATA WIPE & ACCOUNT DELETION LIFECYCLE HARDENING
-- ============================================================================
CREATE OR REPLACE FUNCTION internal.clear_user_data(p_user_id UUID)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_user_id IS NULL THEN
        RAISE EXCEPTION 'User ID cannot be null';
    END IF;

    IF p_user_id IS DISTINCT FROM auth.uid() AND auth.role() IS DISTINCT FROM 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- 1. Social Interaction Data
    DELETE FROM public.notifications WHERE user_id = p_user_id;
    DELETE FROM public.notification_queue WHERE user_id = p_user_id;
    DELETE FROM public.post_views WHERE user_id = p_user_id;
    DELETE FROM public.saves WHERE user_id = p_user_id;
    IF to_regclass('public.post_reposts') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.post_reposts WHERE user_id = $1' USING p_user_id;
    END IF;
    DELETE FROM public.follows WHERE follower_id = p_user_id OR following_id = p_user_id;
    DELETE FROM public.comments WHERE user_id = p_user_id;
    DELETE FROM public.reactions WHERE user_id = p_user_id;

    DELETE FROM public.reactions WHERE target_type = 'comment' AND target_id IN (SELECT id FROM public.comments WHERE post_id IN (SELECT id FROM public.posts WHERE user_id = p_user_id));
    DELETE FROM public.reactions WHERE target_type = 'post' AND target_id IN (SELECT id FROM public.posts WHERE user_id = p_user_id);

    -- 2. Content Data
    DELETE FROM public.posts WHERE user_id = p_user_id;
    DELETE FROM public.day_tasks WHERE user_id = p_user_id;
    DELETE FROM public.weekly_tasks WHERE user_id = p_user_id;
    DELETE FROM public.long_goals WHERE user_id = p_user_id;
    DELETE FROM public.bucket_models WHERE user_id = p_user_id;
    DELETE FROM public.diary_entries WHERE user_id = p_user_id;
    DELETE FROM public.categories WHERE user_id = p_user_id;
    IF to_regclass('public.study_notes') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.study_notes WHERE user_id = $1' USING p_user_id;
    END IF;
    IF to_regclass('public.study_subjects') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.study_subjects WHERE user_id = $1' USING p_user_id;
    END IF;

    -- 3. Chat, Calls & Reports Data
    IF to_regclass('public.call_signals') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.call_signals WHERE from_user = $1 OR to_user = $1' USING p_user_id;
    END IF;
    IF to_regclass('public.call_sessions') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.call_sessions WHERE caller_id = $1 OR receiver_id = $1' USING p_user_id;
    END IF;
    IF to_regclass('public.chat_message_attachments') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.chat_message_attachments WHERE message_id IN (SELECT id FROM public.chat_messages WHERE sender_id = $1)' USING p_user_id;
    END IF;
    IF to_regclass('public.community_reports') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.community_reports WHERE reporter_id = $1' USING p_user_id;
    END IF;
    DELETE FROM public.chat_invites WHERE created_by = p_user_id;
    DELETE FROM public.chat_messages WHERE sender_id = p_user_id;
    DELETE FROM public.chat_members WHERE user_id = p_user_id;

    -- 4. Analytics, Feedback, Tokens & AI History
    IF to_regclass('public.app_feedback') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.app_feedback WHERE user_id = $1' USING p_user_id;
    END IF;
    IF to_regclass('public.ai_history') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.ai_history WHERE user_id = $1' USING p_user_id;
    END IF;
    DELETE FROM public.fcm_tokens WHERE user_id = p_user_id;

    -- 5. Mentorship & Battles
    DELETE FROM public.mentorship_connections WHERE owner_id = p_user_id OR mentor_id = p_user_id;
    DELETE FROM public.battle_challenges WHERE user_id = p_user_id;
    UPDATE public.battle_challenges SET member1_id = NULL, member1_stats = NULL WHERE member1_id = p_user_id;
    UPDATE public.battle_challenges SET member2_id = NULL, member2_stats = NULL WHERE member2_id = p_user_id;
    UPDATE public.battle_challenges SET member3_id = NULL, member3_stats = NULL WHERE member3_id = p_user_id;
    UPDATE public.battle_challenges SET member4_id = NULL, member4_stats = NULL WHERE member4_id = p_user_id;
    UPDATE public.battle_challenges SET member5_id = NULL, member5_stats = NULL WHERE member5_id = p_user_id;

    -- 6. Reset Settings to Full Schema Defaults
    DELETE FROM public.user_settings WHERE user_id = p_user_id;
    INSERT INTO public.user_settings (user_id) VALUES (p_user_id);

    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.clear_user_data()
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_id UUID := auth.uid();
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    RETURN internal.clear_user_data(v_user_id);
END;
$$;

REVOKE ALL ON FUNCTION public.clear_user_data() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.clear_user_data() TO authenticated, service_role;
REVOKE ALL ON FUNCTION internal.clear_user_data(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION internal.clear_user_data(UUID) TO postgres, service_role;

CREATE OR REPLACE FUNCTION internal.cleanup_on_user_deletion()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public, auth, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    DELETE FROM public.notifications WHERE user_id = OLD.id;
    DELETE FROM public.notification_queue WHERE user_id = OLD.id;
    DELETE FROM public.post_views WHERE user_id = OLD.id;
    DELETE FROM public.saves WHERE user_id = OLD.id;
    IF to_regclass('public.post_reposts') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.post_reposts WHERE user_id = $1' USING OLD.id;
    END IF;
    DELETE FROM public.follows WHERE follower_id = OLD.id OR following_id = OLD.id;
    DELETE FROM public.comments WHERE user_id = OLD.id;
    DELETE FROM public.reactions WHERE user_id = OLD.id;

    DELETE FROM public.reactions
    WHERE target_type = 'comment'
      AND target_id IN (
          SELECT id FROM public.comments
          WHERE post_id IN (SELECT id FROM public.posts WHERE user_id = OLD.id)
      );

    DELETE FROM public.reactions
    WHERE target_type = 'post'
      AND target_id IN (SELECT id FROM public.posts WHERE user_id = OLD.id);

    DELETE FROM public.posts WHERE user_id = OLD.id;
    DELETE FROM public.day_tasks WHERE user_id = OLD.id;
    DELETE FROM public.weekly_tasks WHERE user_id = OLD.id;
    DELETE FROM public.long_goals WHERE user_id = OLD.id;
    DELETE FROM public.bucket_models WHERE user_id = OLD.id;
    DELETE FROM public.diary_entries WHERE user_id = OLD.id;
    DELETE FROM public.categories WHERE user_id = OLD.id;
    IF to_regclass('public.study_notes') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.study_notes WHERE user_id = $1' USING OLD.id;
    END IF;
    IF to_regclass('public.study_subjects') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.study_subjects WHERE user_id = $1' USING OLD.id;
    END IF;

    IF to_regclass('public.call_signals') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.call_signals WHERE from_user = $1 OR to_user = $1' USING OLD.id;
    END IF;
    IF to_regclass('public.call_sessions') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.call_sessions WHERE caller_id = $1 OR receiver_id = $1' USING OLD.id;
    END IF;
    IF to_regclass('public.chat_message_attachments') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.chat_message_attachments WHERE message_id IN (SELECT id FROM public.chat_messages WHERE sender_id = $1)' USING OLD.id;
    END IF;
    IF to_regclass('public.community_reports') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.community_reports WHERE reporter_id = $1 OR reported_id = $1' USING OLD.id;
    END IF;
    DELETE FROM public.chat_invites WHERE created_by = OLD.id;
    DELETE FROM public.chat_messages WHERE sender_id = OLD.id;
    DELETE FROM public.chat_members WHERE user_id = OLD.id;
    DELETE FROM public.chats WHERE created_by = OLD.id;

    DELETE FROM public.user_settings WHERE user_id = OLD.id;
    DELETE FROM public.user_profiles WHERE user_id = OLD.id;

    DELETE FROM public.performance_analytics WHERE user_id = OLD.id;
    IF to_regclass('public.app_feedback') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.app_feedback WHERE user_id = $1' USING OLD.id;
    END IF;
    IF to_regclass('public.ai_history') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.ai_history WHERE user_id = $1' USING OLD.id;
    END IF;
    DELETE FROM public.fcm_tokens WHERE user_id = OLD.id;

    DELETE FROM public.mentorship_connections WHERE owner_id = OLD.id OR mentor_id = OLD.id;

    UPDATE public.battle_challenges SET member1_id = NULL, member1_stats = NULL WHERE member1_id = OLD.id;
    UPDATE public.battle_challenges SET member2_id = NULL, member2_stats = NULL WHERE member2_id = OLD.id;
    UPDATE public.battle_challenges SET member3_id = NULL, member3_stats = NULL WHERE member3_id = OLD.id;
    UPDATE public.battle_challenges SET member4_id = NULL, member4_stats = NULL WHERE member4_id = OLD.id;
    UPDATE public.battle_challenges SET member5_id = NULL, member5_stats = NULL WHERE member5_id = OLD.id;

    RETURN OLD;
END;
$$;

CREATE OR REPLACE FUNCTION public.purge_orphaned_profiles()
RETURNS INTEGER
SECURITY DEFINER
SET search_path = public, auth, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_deleted_count INTEGER := 0;
BEGIN
    IF auth.role() IS DISTINCT FROM 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized: only service_role can trigger profile purges';
    END IF;

    DELETE FROM public.user_profiles
    WHERE user_id NOT IN (SELECT id FROM auth.users);

    GET DIAGNOSTICS v_deleted_count = ROW_COUNT;
    RETURN v_deleted_count;
END;
$$;

CREATE OR REPLACE FUNCTION internal.delete_own_account_internal(p_user_id UUID)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth, pg_temp
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_user_id IS NULL OR (p_user_id IS DISTINCT FROM auth.uid() AND auth.role() IS DISTINCT FROM 'service_role') THEN
        RAISE EXCEPTION 'Unauthorized: cannot delete account for another user';
    END IF;

    DELETE FROM auth.users WHERE id = p_user_id;
    RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_own_account()
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public, auth, internal, pg_temp
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_id UUID := auth.uid();
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    RETURN internal.delete_own_account_internal(v_user_id);
END;
$$;

REVOKE ALL ON FUNCTION public.delete_own_account() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.purge_orphaned_profiles() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION internal.delete_own_account_internal(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION internal.cleanup_on_user_deletion() FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.delete_own_account() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.purge_orphaned_profiles() TO service_role;
GRANT EXECUTE ON FUNCTION internal.delete_own_account_internal(uuid) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION internal.cleanup_on_user_deletion() TO postgres, service_role;

-- ============================================================================
-- VERIFICATION
-- ============================================================================
DO $$
BEGIN
    RAISE NOTICE '✅ Migration 20261126000200_auth_profile_settings_audit_hardening applied successfully';
    RAISE NOTICE '   - user_profiles SELECT restricted to authenticated + pg_temp hardening';
    RAISE NOTICE '   - user_settings RLS policies + NULL-safe RPC ownership + TZ quiet-hours alignment';
    RAISE NOTICE '   - delete_storage_object revoked from PUBLIC/anon/authenticated';
    RAISE NOTICE '   - clear_user_data & delete_own_account hardened with internal.* isolation';
END $$;
