# ⚙️ User Settings & Preferences — Complete System Specification

A comprehensive architectural and functional specification of the **User Settings & Configuration System** in Time Chart (NOVA). This document covers the **Single Source of Truth Backend SQL Architecture**, **All 18 Modular Configuration Domains**, and the complete catalog of **Frontend Features in Bullet Points**.

---

## 🧭 1. Architectural Overview & Operating Modes

* **Single Source of Truth:**
  * **Database (PostgreSQL / Supabase):** Centralized in `public.user_settings` table. Stores 18 modular configuration objects as validated `JSONB` structures, allowing granular schema evolution without frequent table migrations.
  * **Frontend (Flutter):** Managed via [`SettingsProvider`](file:///d:/flutter_projects/time_chart/lib/user_settings/providers/settings_provider.dart) and [`SettingsRepository`](file:///d:/flutter_projects/time_chart/lib/user_settings/repositories/settings_repository.dart). Hydrates the strongly-typed Dart model [`UserSettings`](file:///d:/flutter_projects/time_chart/lib/user_settings/models/settings_model.dart).
* **Zero-Latency Offline Synchronization:**
  * Synchronized locally to device SQLite via **PowerSync**.
  * Any setting toggle (theme, notifications, privacy, security) updates locally in memory and SQLite instantly (**optimistic UI**), then syncs asynchronously to the cloud.
  * Fully operational in offline and airplane modes.
* **Automatic Initialization:**
  * Whenever a new user account is registered, the database trigger `trg_on_auth_user_created_init_settings` automatically provisions a complete, default `user_settings` row.

---

## 📌 2. All Module Features (Bullet Points)

### 2.1 Appearance & Theming Settings (`AppearanceSettingsScreen`)
- **Theme Mode Selector**:
  - `System Default`: Automatically mirrors Android/iOS system theme.
  - `Dark Mode`: Pure dark/cosmic palette optimized for OLED displays and battery savings.
  - `Light Mode`: Crisp high-contrast daylight theme.
  - Instant theme rebuild without requiring app restart.
- **Color Scheme & Palette Selector**:
  - 6 Presets: `Default Scheme` (Indigo Neon), `Ocean` (Deep Cyan), `Forest` (Emerald Green), `Sunset` (Vibrant Amber/Orange), `Lavender` (Royal Purple), and `Custom`.
  - Dynamic Material 3 harmonized color token generation across all app screens.
- **Custom Accent Color Picker**:
  - Interactive HSV/RGB color wheel to select personalized primary brand accent.
- **Typography & Font Scaling**:
  - Font Size adjustments: `Small` (85%), `Medium` (100% default), `Large` (115%), `Extra Large` (130%).
  - Font Family selection: System Default, Roboto, Inter, Outfit, and Fira Code for developers.
- **Visual Ergonomics**:
  - `Compact Mode`: Reduces list tile padding and card heights to maximize visible items per screen.
  - `High Contrast Mode`: Enforces bold border outlines and sharp contrast ratios.
  - `Reduce Motion`: Suppresses physics spring animations, floating particle engines, and parallax effects for motion-sensitive users.

### 2.2 Notification & Alarm Settings (`NotificationSettingsScreen`)
- **Master Push Notification Switch**:
  - Globally enables or disables all incoming alerts with immediate OS notification permission sync.
- **Alert Delivery Characteristics**:
  - Sound toggle with custom chime selection.
  - Vibration toggle with device haptic pattern synchronization.
  - App Icon Badge Count toggle (shows live unread indicator on Android/iOS home screens).
  - Preview Content toggle (show or hide sensitive task names/message snippets on device lockscreen).
- **Quiet Hours / Do Not Disturb Engine**:
  - Master Quiet Hours toggle.
  - Configurable Quiet Start Time (default: `22:00`) and Quiet End Time (default: `07:00`).
  - Active Days selector: Select specific days of the week (e.g., weekends only or every day).
  - Emergency Alarm Override: Allows High-Priority alarms to bypass quiet hours if configured.
- **Granular Module Notification Channels**:
  - *Tasks Channel*: Reminders (10m heads-up), starting alarms, due soon alerts, overdue warnings, and completion fanfare.
  - *Goals Channel*: Milestone checkpoints, progress percentage nudges, and Sunday weekly reviews.
  - *Social Channel*: Post reactions, comments, replies, new followers, mentions, and reposts.
  - *Chat Channel*: Direct messages, group discussions, @mentions, and reaction badges.
  - *Diary Channel*: Evening reflection prompt with customizable daily reminder time (default: `21:00`).
  - *AI Channel*: Nova AI coaching suggestions and productivity insights.
  - *System Channel*: Security alerts, app updates, and account notices.
- **Nova AI TTS Voice Selector (`TtsVoiceSelectorBottomSheet`)**:
  - Select Nova AI voice personality, pitch slider, speech rate, and speech language.

### 2.3 Privacy & Identity Controls (`SecuritySettingsScreen`, `SocialSettingsScreen`)
- **Profile Visibility**:
  - Toggle between `Public` (discoverable by all users), `Private` (only approved followers), and `Friends Only`.
- **Online Presence & Activity Indicators**:
  - `Show Online Status`: Displays live green presence dot.
  - `Show Last Seen`: Displays relative timestamp of last activity.
  - `Show Activity Status`: Displays active focus session tags (e.g., "In Deep Work").
  - `Show Read Receipts`: Blue double-check delivery indicators in chat.
  - `Show Typing Indicator`: Live "typing..." animation in conversations.
- **Inbound Communication Permissions**:
  - Who Can Message Me: `Everyone`, `Friends/Followers`, or `Nobody`.
  - Who Can Follow Me: `Everyone` or `Requires Approval`.
  - Who Can Comment on My Posts: `Everyone`, `Followers`, or `Nobody`.
- **Discovery & Tagging Permissions**:
  - Show Profile in Global Search results.
  - Show Profile in Friend / Study Squad Suggestions.
  - Allow Tagging and @Mentions in posts and comments.
- **User Moderation Lists**:
  - `Blocked Users`: Complete list of blocked accounts with 1-tap unblock.
  - `Restricted Accounts`: Limits interactions without notifying the user.
  - `Hidden From`: Specific users hidden from viewing stories or achievements.
- **Telemetry & Data Sharing**:
  - Anonymous Product Analytics toggle.
  - Personalized AI Experience toggle.
  - Third-Party Data Sharing toggle (**strictly disabled** by default).

### 2.4 Task & Schedule Preferences (`ModulesSettingsScreen`)
- **Default Task View**:
  - Switch default view between `List`, `Grid`, `Kanban Board`, and `Calendar Timeline`.
- **Task Lifecycle Controls**:
  - Show / Hide completed tasks from active daily view.
  - `Auto-Archive Completed Tasks`: Automatically archives completed tasks after configurable day threshold (e.g., 7 days).
  - `Rollover Incomplete Tasks`: Automatically reschedules yesterday's uncompleted tasks to today's schedule at midnight.
  - `Daily Task Limit`: Optional productivity cap (e.g., maximum 5 core tasks per day to prevent burnout).
- **Default Planning Attributes**:
  - Default Task Priority: `Low`, `Medium`, `High`, or `Urgent`.
  - Default Reminder Offset: `None`, `5m`, `10m`, `15m`, `30m`, or `1h` before start.
  - Default Category: Pre-assign default domain (Work, Study, Health).
- **Work Schedule & Time-Boxing**:
  - Week Starts On: `Monday` vs `Sunday`.
  - Working Days selector (e.g., Monday through Friday).
  - Working Hours window: Configurable Start Time (e.g., `09:00`) and End Time (e.g., `17:00`).
  - Show Subtasks checklist and Time Duration Estimates switches.

### 2.5 Goal & Sprint Configuration
- **Default Goal View**:
  - Switch between `Grid`, `List`, and `Milestone Timeline`.
- **Progress Tracking Engine**:
  - `Automatic Calculation`: Goal progress percentage calculated dynamically from sub-tasks and milestones.
  - `Manual Calculation`: User manually updates progress slider.
- **Weekly Sprint Review Engine**:
  - Configurable Review Day (e.g., Sunday) and Review Time (e.g., `10:00 AM`).
  - Milestone completion push notifications toggle.
  - Display Habit Streaks directly on goal cards.
  - AI Goal Decomposition suggestions toggle.

### 2.6 Bucket List Preferences
- **Default View**: `Grid`, `List`, or interactive `World Travel Map`.
- **Display Options**:
  - Show / Hide completed life bucket items.
  - Show estimated budgets and financial cost targets.
  - Default visibility: `Private` vs `Public`.
  - Community Inspiration Feed & AI Location Suggestions toggles.

### 2.7 Personal Diary & Reflection Settings
- **Daily Journaling Nudge**:
  - Daily Reflection Prompt toggle with configurable alarm time (default: `21:00`).
  - Evening reflection lock countdown warning.
- **Mood Tracking Scale**:
  - 1–10 numerical and emoji mood rating system.
- **Editor Ergonomics**:
  - Show live word count and reading time.
  - `Auto-Save Engine`: Background auto-saves drafts every 30 seconds.
  - Show linked Day Tasks and completed milestones inside the daily journal entry.
  - Rich text formatting toolbar toggle.
  - Weather & Geo-location: Auto-fetches current weather and location tags on entry creation.
  - Custom Journal Prompts and reflection templates library.

### 2.8 Chat & Messaging Preferences (`ChatSettingsScreen`)
- **Keyboard Behavior**:
  - "Enter to Send" toggle for physical and on-screen keyboards.
- **Media Auto-Download**:
  - Network preferences: `Wi-Fi Only`, `Cellular + Wi-Fi`, or `Never` (manual tap to download).
  - Auto-Save Received Photos & Videos to device gallery toggle.
- **Rich Messaging**:
  - Rich URL Link Previews generator.
  - In-chat Emoji and Sticker prediction suggestions.
- **Disappearing Messages & Backup**:
  - Default Disappearing Messages duration for new chats (Off, 24 Hours, 7 Days, 90 Days).
  - Chat Backup engine: Frequency (Daily, Weekly, Monthly) and include/exclude media.
- **Chat Aesthetics & Swipes**:
  - Chat Bubble styling: `Default`, `Modern`, `Minimal`, `Rounded`.
  - Chat Font Size scaling.
  - Custom Chat Wallpaper selector (Solid dark, Neon gradients, or Custom Gallery image).
  - Configurable Swipe Actions: Swipe Left to Reply, Swipe Right to Archive.

### 2.9 Social & Community Feed Preferences (`SocialSettingsScreen`)
- **Post Defaults**:
  - Default Post Visibility: `Public`, `Followers`, `Close Friends`, or `Private`.
  - Auto-Share Achievements: Automatically drafts a social post when milestones or major streaks are unlocked.
  - Show productivity activity and badges on public profile grid.
- **Feed Algorithm & Optimization**:
  - Feed Distribution: Show content from `All`, `Following Only`, or `Close Friends`.
  - Sort Feed By: `Recent`, `Popular`, or `Relevant`.
  - Video Auto-Play network preferences (`Wi-Fi Only`, `Always`, `Never`).
  - Data Saver Mode: Compresses media and lowers preview resolutions.
  - Hide Seen Posts toggle.
- **Content Moderation Filters**:
  - `Muted Words & Hashtags (`MutedWordsBottomSheet`)`: Block specific keywords from appearing in captions or comments.
  - `Muted Accounts (`MutedAccountsBottomSheet`)`: Silence creators without unfollowing them.

### 2.10 NOVA AI Assistant Configuration (`AiSettingsScreen`)
- **Master NOVA AI Switch**: Globally toggles all AI copilot features.
- **Suggestion Frequency**: `Minimal`, `Moderate`, or `Frequent`.
- **Model Selection**: Switch between High Performance, Balanced, and Lightweight Speed models.
- **Response Style**: `Concise & Direct`, `Balanced Coaching`, or `Detailed & Educational`.
- **Domain-Specific AI Toggles**:
  - AI Task Suggestions & time-boxing recommendations.
  - AI Goal Planning & milestone decomposition.
  - AI Diary Prompts & cognitive reflection assistance.
  - Productivity coaching insights & burnout risk evaluation.
  - Writing assistant & caption generator.
- **Data Privacy & AI Learning**:
  - Allow NOVA to learn from user task history to personalize productivity advice.
  - Daily Token Limit cap and live AI usage statistics dashboard.

### 2.11 Competition & Battle Preferences
- Allow Challenge Invitations from other users.
- Auto-accept 1v1 battle invitations from mutual friends.
- Show Profile on the Global Championship Leaderboard toggle.
- Share performance analytics with battle competitors.
- Competition notification toggles: challenge received, real-time rank drops, and match victory alerts.

### 2.12 Security & Biometric Lock (`SecuritySettingsScreen`)
- **Biometric App Lock**:
  - Protects the app with Fingerprint, Face ID, or 4-digit security PIN.
  - Inactivity Auto-Lock Timeout: `Immediately`, `1 Minute`, `5 Minutes`, `15 Minutes`, `1 Hour`.
- **Granular Module PIN Locking (`require_auth_for`)**:
  - Require PIN/Biometric authentication specifically for:
    - Secret Diary (`diary`).
    - Private Chats & Vault (`chat`).
    - Battle Arena (`battle`).
    - App Settings (`settings`).
    - Full Data Export (`export`).
- **Two-Factor Authentication (2FA)**:
  - Setup and manage 2FA authenticator apps.
- **Session & Device Governance**:
  - Trusted Devices List: Displays active sessions with device model, IP address, and last active timestamp.
  - 1-Tap Remote Logout of all other active sessions.
  - Login Alerts: Push notifications on new device login.

### 2.13 Storage, Cache & Backup (`StorageSettingsScreen`)
- **Storage Analytics**:
  - Real-time disk usage meter breaking down Images, Videos, Audio Voice Notes, and SQLite Database size.
- **Cache Management**:
  - 1-Tap "Clear Cache" button freeing temporary media files.
  - Maximum Cache Size Limit slider (e.g., 250 MB, 500 MB, 1 GB, 2 GB).
  - Auto-Clear Cache threshold (Clear items older than 7, 14, 30, or 60 days).
- **Data Export & Portability**:
  - 1-Tap Complete Export: Generates full user data archive in `JSON`, `CSV`, or corporate `PDF` formats.
- **Offline & Cloud Sync**:
  - Sync on Wi-Fi Only toggle.
  - Cloud Backup integration: Schedule automatic encrypted backups to cloud storage.

### 2.14 Localization & Regional Formats
- Multi-language localization selector.
- Timezone selector with automatic GPS auto-detection or manual timezone override.
- Date Format: `DD/MM/YYYY`, `MM/DD/YYYY`, or `YYYY-MM-DD`.
- Time Format: `12-Hour (AM/PM)` vs `24-Hour (Military)`.
- Currency selector: USD (\$), EUR (€), INR (₹), GBP (£), JPY (¥), etc.
- Measurement Units: `Metric` (km, m, kg) vs `Imperial` (mi, ft, lbs).

### 2.15 Accessibility Suite
- Screen Reader optimization tags for Visually Impaired navigation.
- High Contrast and Reduced Background Transparency modes.
- Larger Text and Bold Text system overrides.
- Haptic Feedback toggles for button taps, switches, and task completions.
- Audio Descriptions and Closed Captions for video media.
- Mono Audio downmixing.
- Shake-to-Undo action toggle.

### 2.16 Experimental & Developer Mode
- Beta Features & Early Access feature toggles.
- Developer Mode with debug logging console and network traffic inspector.

### 2.17 Subscription & Membership Overview (`AllPlansScreen`)
- Active plan tier badge, renewal date, and transaction receipts.
- Interactive tier comparison matrix: Free Starter vs Pro Focus vs Ultimate Mastery vs Creator VIP vs Squad.
- Sachet Crunch Pass purchases (₹99 Super Boost, 24h Crunch Pass, Day Task Add-on Pass).

### 2.18 Legal, Feedback & Support (`AboutScreen`, `FeedbackScreen`, `TermsAndConditionsScreen`)
- App version, build number, and official changelog.
- Direct in-app Bug Reporting and Feature Request feedback submission form.
- Terms of Service and Privacy Policy legal document viewer.

---

## 🗄️ 3. Database Architecture & SQL Schema Specifications

### Table: `public.user_settings`
```sql
CREATE TABLE IF NOT EXISTS public.user_settings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
    appearance JSONB DEFAULT '{
        "theme": "system", "color_scheme": "default", "accent_color": "#6366f1",
        "font_size": "medium", "font_family": "system", "reduce_motion": false,
        "high_contrast": false, "compact_mode": false
    }'::jsonb,
    notifications JSONB DEFAULT '{
        "enabled": true, "sound": true, "vibration": true, "badge_count": true,
        "preview_content": true,
        "quiet_hours": {"enabled": false, "start": "22:00", "end": "07:00", "days": ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]},
        "channels": {
            "tasks": {"enabled": true, "reminders": true, "due_soon": true, "overdue": true, "completed": false},
            "goals": {"enabled": true, "milestones": true, "progress_updates": true, "weekly_summary": true},
            "social": {"enabled": true, "likes": true, "comments": true, "follows": true, "mentions": true, "shares": true},
            "chat": {"enabled": true, "messages": true, "group_messages": true, "mentions": true, "reactions": false},
            "diary": {"enabled": true, "daily_reminder": true, "reminder_time": "21:00"},
            "ai": {"enabled": true, "suggestions": true, "insights": true},
            "system": {"enabled": true, "updates": true, "security": true, "promotions": false}
        }
    }'::jsonb,
    privacy JSONB DEFAULT '{
        "profile_visibility": "public", "show_online_status": true, "show_last_seen": true,
        "show_activity_status": true, "show_read_receipts": true, "show_typing_indicator": true,
        "allow_messages_from": "everyone", "allow_follows_from": "everyone", "allow_comments_from": "everyone",
        "show_in_search": true, "show_in_suggestions": true, "allow_tagging": true, "allow_mentions": true,
        "hide_from_users": [], "blocked_users": [], "restricted_users": [],
        "data_sharing": {"analytics": true, "personalization": true, "third_party": false}
    }'::jsonb,
    tasks JSONB DEFAULT '{
        "default_view": "list", "show_completed": true, "auto_archive_completed": false, "archive_after_days": 7,
        "default_priority": "medium", "default_reminder": 30, "week_starts_on": "monday",
        "working_days": ["monday", "tuesday", "wednesday", "thursday", "friday"],
        "working_hours": {"start": "09:00", "end": "17:00"}, "show_subtasks": true,
        "show_time_estimates": true, "auto_schedule": false, "rollover_incomplete": true,
        "daily_task_limit": null, "default_category": null, "quick_add_defaults": {"priority": "medium", "add_to_today": true}
    }'::jsonb,
    goals JSONB DEFAULT '{
        "default_view": "grid", "show_archived": false, "progress_calculation": "automatic",
        "milestone_notifications": true, "weekly_review_day": "sunday", "weekly_review_time": "10:00",
        "show_streak": true, "goal_templates": true, "ai_suggestions": true
    }'::jsonb,
    bucket_list JSONB DEFAULT '{
        "default_view": "grid", "show_completed": true, "show_cost_estimates": true,
        "default_visibility": "private", "inspiration_feed": true, "location_suggestions": true
    }'::jsonb,
    diary JSONB DEFAULT '{
        "daily_prompt": true, "prompt_time": "21:00", "default_mood_tracking": true,
        "show_word_count": true, "auto_save": true, "auto_save_interval": 30,
        "show_linked_items": true, "default_visibility": "private", "enable_rich_text": true,
        "show_weather": true, "show_location": false, "templates": [], "favorite_prompts": []
    }'::jsonb,
    chat JSONB DEFAULT '{
        "enter_to_send": true, "media_auto_download": "wifi", "save_to_gallery": false,
        "link_preview": true, "emoji_suggestions": true, "sticker_suggestions": true,
        "chat_backup": {"enabled": false, "frequency": "weekly", "include_media": false},
        "default_disappearing": null, "bubble_style": "default", "font_size": "medium",
        "chat_wallpaper": null, "swipe_actions": {"left": "reply", "right": "archive"}
    }'::jsonb,
    social JSONB DEFAULT '{
        "default_post_visibility": "public", "auto_share_achievements": false,
        "show_activity_on_profile": true,
        "feed_preferences": {"show_from": "all", "content_types": ["posts", "achievements", "goals", "buckets"], "sort_by": "recent"},
        "auto_play_videos": "wifi", "reduce_data_usage": false, "hide_seen_posts": false,
        "muted_words": [], "muted_accounts": []
    }'::jsonb,
    ai JSONB DEFAULT '{
        "enabled": true, "auto_suggestions": true, "suggestion_frequency": "moderate",
        "preferred_model": "default", "response_style": "balanced",
        "use_for": {"task_suggestions": true, "goal_planning": true, "diary_prompts": true, "productivity_insights": true, "writing_assistance": true},
        "data_usage": {"learn_from_history": true, "personalized_suggestions": true},
        "daily_token_limit": null, "show_usage_stats": true
    }'::jsonb,
    competition JSONB DEFAULT '{
        "allow_challenges": true, "auto_accept_from_friends": false,
        "show_on_leaderboard": true, "share_stats": true,
        "notifications": {"challenge_received": true, "challenge_updates": true, "leaderboard_changes": true}
    }'::jsonb,
    security JSONB DEFAULT '{
        "biometric_lock": false, "app_lock_enabled": false, "app_lock_timeout": 0,
        "require_auth_for": {"diary": false, "chat": false, "settings": false, "export": true, "battle": false},
        "two_factor_enabled": false, "trusted_devices": [], "login_alerts": true,
        "session_timeout": null, "auto_logout": false
    }'::jsonb,
    data_storage JSONB DEFAULT '{
        "auto_sync": true, "sync_on_wifi_only": false, "offline_mode": true,
        "cache_size_limit": 500, "auto_clear_cache": true, "clear_cache_after_days": 30,
        "backup": {"enabled": false, "frequency": "weekly", "include_media": true, "cloud_provider": null},
        "export_format": "json"
    }'::jsonb,
    localization JSONB DEFAULT '{
        "language": "en", "region": null, "timezone": "auto", "date_format": "auto",
        "time_format": "12h", "first_day_of_week": "auto", "currency": "USD", "measurement_unit": "metric"
    }'::jsonb,
    accessibility JSONB DEFAULT '{
        "screen_reader_optimized": false, "reduce_motion": false, "increase_contrast": false,
        "larger_text": false, "bold_text": false, "reduce_transparency": false,
        "haptic_feedback": true, "audio_descriptions": false, "closed_captions": true,
        "mono_audio": false, "shake_to_undo": true
    }'::jsonb,
    experimental JSONB DEFAULT '{
        "beta_features": false, "early_access": false, "developer_mode": false,
        "debug_logging": false, "features": {}
    }'::jsonb,
    widgets JSONB DEFAULT '{
        "home_widgets": [
            {"type": "today_tasks", "size": "medium", "position": 0},
            {"type": "active_goals", "size": "small", "position": 1},
            {"type": "streak", "size": "small", "position": 2}
        ],
        "quick_actions": ["add_task", "add_diary", "start_timer", "voice_note"],
        "dashboard_layout": "default"
    }'::jsonb,
    analytics JSONB DEFAULT '{
        "weekly_report": true, "weekly_report_day": "sunday", "monthly_insights": true,
        "productivity_tracking": true, "mood_analytics": true, "goal_analytics": true,
        "share_anonymous_data": false
    }'::jsonb,
    mentoring JSONB DEFAULT '{
        "mentoring_enabled": true, "is_public": true, "allow_mentoring_requests": true,
        "default_permissions": {
            "show_points": true, "show_streak": true, "show_rank": true,
            "show_tasks": false, "show_task_details": false, "show_goals": false,
            "show_goal_details": false, "show_mood": false, "show_diary": false,
            "show_rewards": true, "show_progress": true
        }
    }'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);
```

---

## ⚡ 4. Database Triggers & Row-Level Security (RLS)

### Automatic Provisioning Trigger
```sql
CREATE OR REPLACE FUNCTION internal.on_auth_user_created_init_settings()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
BEGIN
    INSERT INTO public.user_settings (user_id)
    VALUES (NEW.id)
    ON CONFLICT (user_id) DO NOTHING;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_init_user_settings ON auth.users;
CREATE TRIGGER trg_init_user_settings
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION internal.on_auth_user_created_init_settings();
```

### Row Level Security (RLS) Policies
```sql
ALTER TABLE public.user_settings ENABLE ROW LEVEL SECURITY;

-- 1. SELECT: Users can only read their own settings
CREATE POLICY "user_settings_select_own"
    ON public.user_settings FOR SELECT
    TO authenticated
    USING (auth.uid() = user_id);

-- 2. INSERT: Users can only insert their own settings row
CREATE POLICY "user_settings_insert_own"
    ON public.user_settings FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

-- 3. UPDATE: Users can only update their own settings
CREATE POLICY "user_settings_update_own"
    ON public.user_settings FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);
```

---

## 🚀 5. Performance Indexes & Synchronization

* **`idx_user_settings_user_id`**: `UNIQUE (user_id)` ($O(1)$ sub-millisecond configuration read).
* **PowerSync Local Caching**: Synchronized client-side in SQLite to guarantee instant access to UI preferences upon app kickoff before network initialization.

