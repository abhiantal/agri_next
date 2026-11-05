-- ============================================================
-- AGRINEXT SQL SCHEMA: USER SETTINGS TABLE & AUTOMATION
-- Tailored exclusively for AgriNext (Farmer, Buyer & Expert Preferences)
-- Modules:
--   - appearance (Theme, Agri green accents, contrast)
--   - notifications (Marketplace, Advisory, Weather, Services, Chat, Social)
--   - privacy (Phone visibility, location sharing, message privacy)
--   - farming_profile (Crops, land acres, soil type, irrigation)
--   - marketplace (Mandi rates, price alerts, preferred units)
--   - advisory (AgroMitra AI, weather alerts, pest warnings)
--   - services (Machinery & equipment hire notifications)
--   - chat (Farmer-buyer messaging, auto-download, voice)
--   - social (Agricultural feed, reels, auto-play)
--   - data_storage (PowerSync offline sync, media caching)
--   - localization (Languages: Hindi, English, regional; INR, acres)
--   - accessibility (High contrast, screen reader, larger text)
--   - security (Biometrics, app lock, login alerts)
--   - widgets (Mandi rates, weather forecast, crop health, quick actions)
-- ============================================================

CREATE SCHEMA IF NOT EXISTS public;

-- ============================================================
-- 🛠️ TABLE: user_settings
-- ============================================================
CREATE TABLE IF NOT EXISTS public.user_settings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,

    -- 1. Visual Appearance
    appearance JSONB DEFAULT '{
        "theme": "system",
        "color_scheme": "emerald",
        "accent_color": "#16a34a",
        "font_size": "medium",
        "font_family": "system",
        "reduce_motion": false,
        "high_contrast": false,
        "compact_mode": false
    }'::jsonb,

    -- 2. Multi-Channel Notifications
    notifications JSONB DEFAULT '{
        "enabled": true,
        "sound": true,
        "vibration": true,
        "badge_count": true,
        "preview_content": true,
        "quiet_hours": {
            "enabled": false,
            "start": "22:00",
            "end": "06:00",
            "days": ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        },
        "channels": {
            "marketplace": {"enabled": true, "new_leads": true, "price_alerts": true, "order_updates": true},
            "advisory": {"enabled": true, "weather_alerts": true, "pest_warnings": true, "irrigation_reminders": true},
            "services": {"enabled": true, "booking_requests": true, "booking_status": true},
            "chat": {"enabled": true, "direct_messages": true, "group_messages": true},
            "social": {"enabled": true, "likes": true, "comments": true, "reposts": true, "follows": true},
            "ai": {"enabled": true, "agromitra_tips": true, "crop_health_insights": true},
            "system": {"enabled": true, "updates": true, "security": true}
        }
    }'::jsonb,

    -- 3. Privacy & Communication
    privacy JSONB DEFAULT '{
        "profile_visibility": "public",
        "phone_number_visibility": "verified_buyers",
        "show_location": true,
        "show_online_status": true,
        "show_last_seen": true,
        "show_read_receipts": true,
        "allow_messages_from": "everyone",
        "allow_calls_from": "verified_only",
        "show_in_search": true,
        "show_in_suggestions": true,
        "hide_from_users": [],
        "blocked_users": [],
        "data_sharing": {"analytics": true, "mandi_price_index": true}
    }'::jsonb,

    -- 4. Farming Profile Preferences
    farming_profile JSONB DEFAULT '{
        "primary_role": "farmer",
        "primary_crops": ["Wheat", "Rice"],
        "land_size_acres": 2.5,
        "farming_type": "conventional",
        "soil_type": "Loamy",
        "irrigation_source": "Tube Well",
        "preferred_mandi": "",
        "organic_certified": false
    }'::jsonb,

    -- 5. Agri Marketplace Preferences
    marketplace JSONB DEFAULT '{
        "default_price_unit": "Quintal",
        "default_currency": "INR",
        "auto_notify_buyer_leads": true,
        "price_drop_alerts": true,
        "mandi_rate_alerts": true,
        "min_order_quantity_alert": 1.0,
        "preferred_delivery_radius_km": 50
    }'::jsonb,

    -- 6. Advisory Preferences
    advisory JSONB DEFAULT '{
        "preferred_language": "hi",
        "auto_weather_alerts": true,
        "pest_warning_radius_km": 25,
        "advisory_mode": "integrated",
        "soil_testing_reminders": true
    }'::jsonb,

    -- 7. AgroMitra AI Assistant & Agronomic Intelligence
    ai JSONB DEFAULT '{
        "enabled": true,
        "assistant_name": "AgroMitra",
        "voice_input_enabled": true,
        "voice_response_enabled": true,
        "preferred_language": "hi",
        "response_style": "simple_farmer_friendly",
        "auto_crop_diagnosis": true,
        "daily_farming_tips": true,
        "pest_disease_detection": true,
        "weather_smart_suggestions": true,
        "learn_from_crop_history": true,
        "voice_speed": 1.0,
        "show_confidence_score": true
    }'::jsonb,

    -- 7. Machinery & Services Hire
    services JSONB DEFAULT '{
        "notify_nearby_machinery": true,
        "booking_reminders": true,
        "preferred_equipment": ["Tractor", "Harvester", "Drone Sprayer"],
        "service_radius_km": 30
    }'::jsonb,

    -- 8. Direct Chat & Messages
    chat JSONB DEFAULT '{
        "enter_to_send": true,
        "media_auto_download": "wifi",
        "save_to_gallery": false,
        "link_preview": true,
        "voice_message_speed": 1.0,
        "chat_wallpaper": null,
        "swipe_actions": {"left": "reply", "right": "archive"}
    }'::jsonb,

    -- 9. Social Community Feed & Reels
    social JSONB DEFAULT '{
        "default_post_visibility": "public",
        "auto_play_videos": "wifi",
        "reduce_data_usage": false,
        "show_farmer_badge": true,
        "feed_preferences": {"content_types": ["posts", "reels", "advisory", "marketplace"], "sort_by": "recent"},
        "muted_words": [],
        "muted_accounts": []
    }'::jsonb,

    -- 10. Data & Offline Sync (PowerSync / SQLite)
    data_storage JSONB DEFAULT '{
        "auto_sync": true,
        "sync_on_wifi_only": false,
        "offline_mode": true,
        "cache_size_limit": 500,
        "auto_clear_cache": true,
        "clear_cache_after_days": 30,
        "export_format": "json"
    }'::jsonb,

    -- 11. Regional Localization
    localization JSONB DEFAULT '{
        "language": "hi",
        "fallback_language": "en",
        "state": "",
        "district": "",
        "currency": "INR",
        "land_unit": "acres",
        "weight_unit": "quintal",
        "timezone": "Asia/Kolkata"
    }'::jsonb,

    -- 12. Accessibility Options
    accessibility JSONB DEFAULT '{
        "screen_reader_optimized": false,
        "reduce_motion": false,
        "increase_contrast": false,
        "larger_text": false,
        "bold_text": false,
        "haptic_feedback": true,
        "audio_descriptions": true,
        "shake_to_report": true
    }'::jsonb,

    -- 13. Security & App Lock
    security JSONB DEFAULT '{
        "biometric_lock": false,
        "app_lock_enabled": false,
        "app_lock_timeout": 0,
        "login_alerts": true,
        "session_timeout": null
    }'::jsonb,

    -- 14. Home Dashboard Widgets & Shortcuts
    widgets JSONB DEFAULT '{
        "home_widgets": [
            {"type": "weather_forecast", "size": "medium", "position": 0},
            {"type": "mandi_rates", "size": "medium", "position": 1},
            {"type": "crop_health", "size": "small", "position": 2},
            {"type": "market_leads", "size": "small", "position": 3}
        ],
        "quick_actions": ["sell_produce", "ask_agromitra", "book_equipment", "new_post"]
    }'::jsonb,

    settings_version INTEGER DEFAULT 1,
    last_synced_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- ⚡ PERFORMANCE INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_user_settings_user_id ON public.user_settings(user_id);
CREATE INDEX IF NOT EXISTS idx_user_settings_updated ON public.user_settings(updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_user_settings_notifications_enabled 
    ON public.user_settings(user_id) 
    WHERE (notifications->>'enabled')::boolean = true;

-- ============================================================
-- 🔒 ROW LEVEL SECURITY (RLS)
-- ============================================================
ALTER TABLE public.user_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_settings_select_own" ON public.user_settings;
CREATE POLICY "user_settings_select_own" ON public.user_settings
    FOR SELECT TO authenticated USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_settings_insert_own" ON public.user_settings;
CREATE POLICY "user_settings_insert_own" ON public.user_settings
    FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_settings_update_own" ON public.user_settings;
CREATE POLICY "user_settings_update_own" ON public.user_settings
    FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_settings_delete_own" ON public.user_settings;
CREATE POLICY "user_settings_delete_own" ON public.user_settings
    FOR DELETE TO authenticated USING (auth.uid() = user_id);


-- ============================================================
-- 👤 AUTOMATIC INITIALIZATION ON USER SIGNUP
-- ============================================================
CREATE OR REPLACE FUNCTION public.initialize_user_settings()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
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


-- ============================================================
-- 📖 FUNCTION: Get User Setting by Category
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_user_setting(
    p_user_id UUID,
    p_category TEXT
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_settings JSONB;
BEGIN
    -- Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Whitelist validation for AgriNext categories
    IF p_category NOT IN (
        'appearance', 'notifications', 'privacy', 'farming_profile',
        'marketplace', 'advisory', 'ai', 'services', 'chat', 'social',
        'data_storage', 'localization', 'accessibility', 'security', 'widgets'
    ) THEN
        RAISE EXCEPTION 'Invalid AgriNext settings category: %', p_category;
    END IF;

    EXECUTE format('SELECT %I FROM public.user_settings WHERE user_id = $1', p_category)
    INTO v_settings
    USING p_user_id;

    RETURN v_settings;
END;
$$;


-- ============================================================
-- ✏️ FUNCTION: Update User Setting by Category
-- ============================================================
CREATE OR REPLACE FUNCTION public.update_user_setting(
    p_user_id UUID,
    p_category TEXT,
    p_settings JSONB
)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_updated JSONB;
BEGIN
    -- Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    -- Whitelist validation for AgriNext categories
    IF p_category NOT IN (
        'appearance', 'notifications', 'privacy', 'farming_profile',
        'marketplace', 'advisory', 'ai', 'services', 'chat', 'social',
        'data_storage', 'localization', 'accessibility', 'security', 'widgets'
    ) THEN
        RAISE EXCEPTION 'Invalid AgriNext settings category: %', p_category;
    END IF;

    EXECUTE format(
        'UPDATE public.user_settings
         SET %I = COALESCE(%I, ''{}''::jsonb) || $2, updated_at = NOW()
         WHERE user_id = $1
         RETURNING %I',
        p_category, p_category, p_category
    )
    INTO v_updated
    USING p_user_id, p_settings;

    RETURN v_updated;
END;
$$;


-- ============================================================
-- 🔄 FUNCTION: Reset User Settings
-- ============================================================
CREATE OR REPLACE FUNCTION public.reset_user_settings(
    p_user_id UUID,
    p_category TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    -- Ownership check
    IF p_user_id != auth.uid() AND auth.role() != 'service_role' THEN
        RAISE EXCEPTION 'Unauthorized';
    END IF;

    IF p_category IS NULL THEN
        DELETE FROM public.user_settings WHERE user_id = p_user_id;
        INSERT INTO public.user_settings (user_id) VALUES (p_user_id);
    ELSE
        EXECUTE format(
            'UPDATE public.user_settings SET %I = (
                SELECT %I FROM public.user_settings WHERE user_id IS NULL LIMIT 1
            ) WHERE user_id = $1',
            p_category, p_category
        )
        USING p_user_id;
    END IF;

    RETURN TRUE;
END;
$$;


-- ============================================================
-- 🔔 FUNCTION: Notification Policy Evaluator
-- ============================================================
CREATE OR REPLACE FUNCTION public.should_send_notification(
    p_user_id UUID,
    p_channel TEXT,
    p_type TEXT DEFAULT NULL
)
RETURNS BOOLEAN
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_settings JSONB;
    v_now TIME;
    v_quiet_start TIME;
    v_quiet_end TIME;
    v_current_day TEXT;
BEGIN
    SELECT notifications INTO v_settings
    FROM public.user_settings
    WHERE user_id = p_user_id;

    IF v_settings IS NULL OR NOT (v_settings->>'enabled')::boolean THEN
        RETURN FALSE;
    END IF;

    -- Evaluate Quiet Hours
    IF (v_settings->'quiet_hours'->>'enabled')::boolean THEN
        v_now := CURRENT_TIME;
        v_quiet_start := (v_settings->'quiet_hours'->>'start')::time;
        v_quiet_end := (v_settings->'quiet_hours'->>'end')::time;
        v_current_day := LOWER(to_char(CURRENT_DATE, 'day'));

        IF v_settings->'quiet_hours'->'days' ? trim(v_current_day) THEN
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

    -- Evaluate Channel
    IF NOT (v_settings->'channels'->p_channel->>'enabled')::boolean THEN
        RETURN FALSE;
    END IF;

    -- Evaluate Specific Type within Channel
    IF p_type IS NOT NULL THEN
        IF v_settings->'channels'->p_channel ? p_type THEN
            RETURN (v_settings->'channels'->p_channel->>p_type)::boolean;
        END IF;
    END IF;

    RETURN TRUE;
END;
$$;


-- ============================================================
-- 📦 FUNCTION: Export User Settings
-- ============================================================
CREATE OR REPLACE FUNCTION public.export_user_settings(p_user_id UUID)
RETURNS JSONB
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
DECLARE
    v_settings RECORD;
BEGIN
    SELECT * INTO v_settings
    FROM public.user_settings
    WHERE user_id = p_user_id;

    RETURN jsonb_build_object(
        'appearance', v_settings.appearance,
        'notifications', v_settings.notifications,
        'privacy', v_settings.privacy,
        'farming_profile', v_settings.farming_profile,
        'marketplace', v_settings.marketplace,
        'advisory', v_settings.advisory,
        'ai', v_settings.ai,
        'services', v_settings.services,
        'chat', v_settings.chat,
        'social', v_settings.social,
        'data_storage', v_settings.data_storage,
        'localization', v_settings.localization,
        'accessibility', v_settings.accessibility,
        'security', v_settings.security,
        'widgets', v_settings.widgets,
        'exported_at', NOW()
    );
END;
$$;


-- ============================================================
-- 📥 FUNCTION: Import User Settings
-- ============================================================
CREATE OR REPLACE FUNCTION public.import_user_settings(
    p_user_id UUID,
    p_settings JSONB
)
RETURNS BOOLEAN
SECURITY INVOKER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE public.user_settings
    SET
        appearance = COALESCE(p_settings->'appearance', appearance),
        notifications = COALESCE(p_settings->'notifications', notifications),
        privacy = COALESCE(p_settings->'privacy', privacy),
        farming_profile = COALESCE(p_settings->'farming_profile', farming_profile),
        marketplace = COALESCE(p_settings->'marketplace', marketplace),
        advisory = COALESCE(p_settings->'advisory', advisory),
        ai = COALESCE(p_settings->'ai', ai),
        services = COALESCE(p_settings->'services', services),
        chat = COALESCE(p_settings->'chat', chat),
        social = COALESCE(p_settings->'social', social),
        data_storage = COALESCE(p_settings->'data_storage', data_storage),
        localization = COALESCE(p_settings->'localization', localization),
        accessibility = COALESCE(p_settings->'accessibility', accessibility),
        security = COALESCE(p_settings->'security', security),
        widgets = COALESCE(p_settings->'widgets', widgets),
        updated_at = NOW()
    WHERE user_id = p_user_id;

    RETURN FOUND;
END;
$$;


-- ============================================================
-- ⚙️ TRIGGERS
-- ============================================================
DROP TRIGGER IF EXISTS update_user_settings_updated_at ON public.user_settings;
CREATE TRIGGER update_user_settings_updated_at
    BEFORE UPDATE ON public.user_settings
    FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_tables WHERE schemaname = 'auth' AND tablename = 'users') THEN
        DROP TRIGGER IF EXISTS create_user_settings_on_signup ON auth.users;
        CREATE TRIGGER create_user_settings_on_signup
            AFTER INSERT ON auth.users
            FOR EACH ROW EXECUTE FUNCTION public.initialize_user_settings();
    END IF;
END $$;


-- ============================================================
-- 🔑 PERMISSIONS & GRANTS
-- ============================================================
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT ALL ON TABLE public.user_settings TO authenticated, service_role;

-- API Functions
GRANT EXECUTE ON FUNCTION public.get_user_setting(UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_user_setting(UUID, TEXT, JSONB) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reset_user_settings(UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.export_user_settings(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.import_user_settings(UUID, JSONB) TO authenticated, service_role;

-- Administrative Functions
GRANT EXECUTE ON FUNCTION public.initialize_user_settings() TO postgres, service_role;
GRANT EXECUTE ON FUNCTION public.should_send_notification(UUID, TEXT, TEXT) TO service_role, postgres;
REVOKE EXECUTE ON FUNCTION public.should_send_notification(UUID, TEXT, TEXT) FROM PUBLIC, authenticated, anon;


-- ============================================================
-- 📊 VERIFICATION
-- ============================================================
DO $$
BEGIN
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '✅ AgriNext user_settings Table & APIs — CONFIGURED';
    RAISE NOTICE '==========================================================';
    RAISE NOTICE '🌾 Settings Categories (15):';
    RAISE NOTICE '   - appearance, notifications, privacy, farming_profile';
    RAISE NOTICE '   - marketplace, advisory, ai, services, chat, social';
    RAISE NOTICE '   - data_storage, localization, accessibility, security, widgets';
    RAISE NOTICE '';
    RAISE NOTICE '🔒 RLS Policies: Active (Own records only)';
    RAISE NOTICE '⚡ Automation: initialize_user_settings() on auth signup';
    RAISE NOTICE '==========================================================';
END $$;