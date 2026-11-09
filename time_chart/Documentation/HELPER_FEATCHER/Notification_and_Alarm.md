# Notification & Alarm System Architecture & Integration Plan

A production-grade architectural specification of the Time Chart notification, background alarm, real-time push, and wake-up challenge systems.

---

## 1. Core Architecture & Operating Philosophy

### Single Source of Truth
* **Database (SQL):** Pure event emitter. Database triggers emit clean, structured JSON payloads `(user_id, type, target_id, data)` into `public.notification_queue`. Zero hardcoded copy, raw user names, or emojis in SQL tables.
* **Server-Side Formatter:** Supabase Edge Function ([`send-notification`](file:///D:/flutter_projects/time_chart/package/supabase_edge_functions/notifications/send-notification)) with [`notification_copy.ts`](file:///D:/flutter_projects/time_chart/package/supabase_edge_functions/notifications/_shared/notification_copy.ts) formats consistent title/body copy for push payloads delivered when the app is in background or terminated state.
* **Flutter App (Dart):** Master client-side formatting and presentation authority. [`NotificationTextRegistry`](file:///D:/flutter_projects/time_chart/lib/notifications/core/notification_text_registry.dart), [`NotificationContentBuilder`](file:///D:/flutter_projects/time_chart/lib/notifications/core/notification_content_builder.dart), and [`NotificationTtsMessages`](file:///D:/flutter_projects/time_chart/lib/notifications/core/notification_tts_messages.dart) guarantee 100% word-for-word parity between local alerts, foreground banners, and Nova voice speech.

### Unified Headline & Content Format
All notifications across offline scheduling and server pushes strictly follow the unified visual format:
* **Title:** `{emoji} {itemName}` (e.g. `⏰ Room Cleaning`, `🔥 7-Day Journal Streak`)
* **Body:**
  ```text
  {ModuleLabel} · {TypeLabel} · {timeLabel}
  {content}
  ```
* No raw brackets, no buried task names in verbose sentences, and the originating module/type is always instantly recognizable.

### Clean, High-Value Notification Policy (Zero Spam)
* **Zero AI Token Notifications:** Artificial token limits and daily refill nagging notifications have been completely eliminated from SQL and Dart codebases. Nova AI operates as a seamless, on-demand assistant without spamming user notification trays.
* **TimePromo (Focus & Smart Alarms):** Self-contained, hardware-level Pomodoro focus intervals and wake-up challenge alarms. Runs natively offline via device alarm managers and foreground services without cloud notification queue overhead.
* **StudyBook (Academic Knowledge):** Silent, high-focus canvas studio and hierarchical syllabus tracker. Designed for distraction-free note-taking without unsolicited alert spam.

### Delivery Modes (Configured in [NotificationSettingsScreen](file:///D:/flutter_projects/time_chart/lib/user_settings/screens/notification_settings_screen.dart))
1. **Standard System Tray Push:** High-priority notification banner with channel-specific sound and vibration patterns.
2. **Full-Screen Alarm Takeover:** Wakes locked devices and launches [`AlarmScreen`](file:///D:/flutter_projects/time_chart/lib/notifiations_alarm/alarm_screen.dart) with continuous ringtone or 3x **Nova TTS Voice readout**. Available for the **5 core alarm modules** and **TimePromo challenges**.
3. **Vibration Only:** Tactile alerts without audible audio playback.

### Online / Offline Synchronization
* **Offline Mode (7 Local Services):** Pre-scheduled exact alerts in [`lib/notifications/services`](file:///D:/flutter_projects/time_chart/lib/notifications/services) execute reliably without network connectivity or cellular signal.
* **Online Mode (Server Push):** When push notifications arrive from FCM, [`AlarmController.cancelOverlappingLocalAlerts()`](file:///D:/flutter_projects/time_chart/lib/notifiations_alarm/alarm_controller.dart) deterministically sweeps local queues using integer-hashed notification IDs to eliminate duplicate alarms.

---

## 2. Offline Mode: The 7 Local Notification Services

The following 7 services run locally within the Flutter client ([`lib/notifications/services`](file:///D:/flutter_projects/time_chart/lib/notifications/services)) using `flutter_local_notifications` and exact timezone scheduling:

### Service 1: Day Tasks (`day_task_notification_service.dart`)
* **Path:** [`lib/notifications/services/day_task_notification_service.dart`](file:///D:/flutter_projects/time_chart/lib/notifications/services/day_task_notification_service.dart)
* **Channel:** `tasks` (Task Reminders)
* **Event Types:**
  * `day_task_reminder`: 10 minutes prior to scheduled start time.
  * `day_task_started`: Exact task start time (triggers Alarm if enabled).
  * `day_task_feedback_window`: Midpoint / task end reflection prompt.
  * `day_task_overdue`: Escalating overdue reminders (+1h, +2h, +3h past deadline).
  * `day_task_status`: Task marked completed, skipped, or failed.
  * `day_task_verification_failed`: AI photo/proof verification rejected.

### Service 2: Weekly Tasks (`weekly_task_notification_service.dart`)
* **Path:** [`lib/notifications/services/weekly_task_notification_service.dart`](file:///D:/flutter_projects/time_chart/lib/notifications/services/weekly_task_notification_service.dart)
* **Channel:** `tasks` (Task Reminders)
* **Event Types:**
  * `weekly_task_reminder`: Monday morning sprint launch reminder.
  * `weekly_task_started`: Scheduled weekly sprint block commencement.
  * `weekly_task_feedback`: Mid-sprint progress checkpoint review.
  * `weekly_task_deadline`: Friday / deadline sprint warning.
  * `weekly_task_status`: Sprint checklist progress milestone.
  * `weekly_task_week_complete`: Sunday weekly performance summary.

### Service 3: Long Goals (`long_goal_notification_service.dart`)
* **Path:** [`lib/notifications/services/long_goal_notification_service.dart`](file:///D:/flutter_projects/time_chart/lib/notifications/services/long_goal_notification_service.dart)
* **Channel:** `long_goals` (Long Goals)
* **Event Types:**
  * `long_goal_reminder`: 1 hour and 10 minutes prior to planned goal execution session.
  * `long_goal_started`: Exact session start time (triggers Alarm if enabled).
  * `long_goal_feedback`: Post-session outcome reflection check.
  * `long_goal_deadline`: Multi-month / quarterly milestone target alert.
  * `long_goal_overdue`: Post-session overdue checkup.
  * `long_goal_status`: Goal milestone/tier progression update.
  * `long_goal_week_complete`: Weekly cumulative long goal commitment recap.

### Service 4: Bucket List (`bucket_notification_service.dart`)
* **Path:** [`lib/notifications/services/bucket_notification_service.dart`](file:///D:/flutter_projects/time_chart/lib/notifications/services/bucket_notification_service.dart)
* **Channel:** `bucket_list` (Bucket List)
* **Event Types:**
  * `bucket_morning_reminder`: Morning life ambition alignment nudge.
  * `bucket_reminder`: Planned target season/date approach.
  * `bucket_deadline`: Target milestone / annual deadline alert.
  * `bucket_reward_tier_earned`: Bronze/Silver/Gold bucket badge unlocked.
  * `bucket_completed`: Lifetime ambition achieved.
  * `bucket_overdue_evening` & `bucket_missed_year`: End-of-period review alerts.

### Service 5: Personal Diary (`diary_notification_service.dart`)
* **Path:** [`lib/notifications/services/diary_notification_service.dart`](file:///D:/flutter_projects/time_chart/lib/notifications/services/diary_notification_service.dart)
* **Channel:** `diary` (Diary)
* **Event Types:**
  * `diary_evening_reminder`: Daily 9:00 PM evening journaling prompt.
  * `diary_locked_soon`: Daily 11:30 PM urgent alert before diary locks to preserve daily streak score.
  * `diary_streak_milestone`: 7, 30, 100, and 365-day diary streak milestones.

### Service 6: Dashboard & Activity (`dashboard_notification_service.dart`)
* **Path:** [`lib/notifications/services/dashboard_notification_service.dart`](file:///D:/flutter_projects/time_chart/lib/notifications/services/dashboard_notification_service.dart)
* **Channel:** `analytics` (Analytics)
* **Event Types:**
  * `dashboard_no_activity`: 7:00 AM, 12:00 PM, 3:00 PM, and 5:00 PM alerts if zero tasks are scheduled today.
  * `dashboard_streak_warning`: 8:00 PM warning that overall app streak is endangered.
  * `dashboard_streak_lost`: Morning notification if previous day's streak was severed.
  * `dashboard_new_reward`: Level-up badge or reward unlocked.
  * `dashboard_monthly_report`: Monthly productivity analysis ready.

### Service 7: Subscription & Limit Guards (`subscription_notification_service.dart`)
* **Path:** [`lib/notifications/services/subscription_notification_service.dart`](file:///D:/flutter_projects/time_chart/lib/notifications/services/subscription_notification_service.dart)
* **Channel:** `system` (System Notifications)
* **Event Types:**
  * `subscription_day_task_limit_approach` / `subscription_day_task_limit_reached`: Free tier task quota limit alerts.
  * `subscription_weekly_task_limit_reached`: Weekly task limit hit.
  * `subscription_long_goal_limit_reached`: Long goal capacity reached.
  * `subscription_bucket_limit_reached`: Bucket list limit reached.
  * `subscription_diary_limit_approach` / `subscription_diary_limit_reached`: Diary quota alerts.
  * `subscription_community_limit_reached` / `subscription_group_limit_reached`: Social group limit reached.
  * `subscription_competition_limit_reached` / `subscription_mentorship_limit_reached`: Duel/mentee limit reached.
  * `subscription_social_post_limit_reached`: Daily post limit reached.

---

## 3. Alarm Mode: Core Alarm-Eligible Modules

When the user selects **Full-Screen Alarm** in [`NotificationSettingsScreen`](file:///D:/flutter_projects/time_chart/lib/user_settings/screens/notification_settings_screen.dart), incoming alerts wake up the device and render the interactive [`AlarmScreen`](file:///D:/flutter_projects/time_chart/lib/notifiations_alarm/alarm_screen.dart):

| # | Module ID | Display Name | Alarm Trigger Events | Audio / Dismissal Behavior |
|---|-----------|--------------|----------------------|----------------------------|
| 1 | `day_task` | Day Tasks | Task start, 10m reminder, overdue | Ringtone OR Spoken Voice Announcement |
| 2 | `weekly_task` | Weekly Tasks | Sprint start, checkpoint, deadline | Ringtone OR Spoken Voice Announcement |
| 3 | `long_goal` | Long Goals | Scheduled session, milestone deadline | Ringtone OR Spoken Voice Announcement |
| 4 | `bucket` | Bucket List | Target date approach, annual deadline | Ringtone OR Spoken Voice Announcement |
| 5 | `diary` | Personal Diary | 9:00 PM prompt, 11:30 PM lock warning | Ringtone OR Spoken Voice Announcement |

### Dedicated Smart Alarm Engine: TimePromo
In addition to scheduled task alarms, **TimePromo** provides a native hardware-level wake-up challenge and focus alarm system:
* **Wakeup Challenges:**
  * Simple Math Challenge (Multi-tier arithmetic problems).
  * Shake Phone Challenge (Requires configurable accelerometer movement count).
  * Step Counter Challenge (Requires physical movement detected by step sensors).
  * Barcode / QR Code Scan Challenge (Must physically scan predefined bathroom/kitchen barcode to stop alarm).
* **Focus Soundscapes:** 40Hz Gamma binaural beats, Cyber Rain, Deep Space, and Lo-Fi study audio.

### Real-Time Call Takeover: Calling Module
* **Channel:** `calls` (`AudioAttributesUsage.notificationRingtone`)
* **Event Types:** `incoming_call`, `missed_call`
* **Behavior:** High-priority full-screen intent displaying caller avatar, full-screen ringtone, and instant Accept/Decline action buttons.

---

## 4. Online Mode: Server-Pushed Modules & Database Triggers

Cloud push notifications are orchestrated via SQL trigger functions in [`package/helpers_functions/notification_helpers_sql`](file:///D:/flutter_projects/time_chart/package/helpers_functions/notification_helpers_sql) that insert pending rows into `public.notification_queue`:

### 1. Personal Productivity
* **Day Tasks** (`personal/day_task_notifications.sql`): Real-time collaborative updates, partner completions, verification failures.
* **Weekly Tasks** (`personal/weekly_task_notifications.sql`): Sprint deadline warnings, milestone completions.
* **Long Goals** (`personal/long_goal_notifications.sql`): Multi-month progress milestones, consistency reviews.
* **Bucket List** (`personal/bucket_notifications.sql`): Tier badge awards, completion congratulations.
* **Personal Diary** (`personal/diary_notifications.sql`): Cloud-synced streak milestones, lock notifications.

### 2. Analytics & Gamified Competition
* **Dashboard & Streaks** (`analytics/dashboard_notifications.sql`): Monthly reports, overall streak status, reward claims.
* **Competitions & Duels** (`analytics/competition_notifications.sql`): Challenge invites, acceptances, live score lead changes, match completions.
* **Leaderboards** (`analytics/leaderboard_notifications.sql`): Tier rank-up/down, top 100 tournament finish.
* **Mentorship & Coaching** (`analytics/mentorship_notifications.sql`): Mentorship requests, connection approvals, access sharing, expiration warnings.

### 3. Social, Media & Communication
* **Chats & Groups** (`social_chats/chat_notifications.sql`): Direct messages, replies, reactions, `@mentions`, invite received, member promotions.
* **Social Feed** (`social_chats/social_notifications.sql`): Reactions, comments, replies, post mentions, reposts, follower updates, suggestions.
* **24-Hour Stories** (`social_chats/story_notifications.sql`): `story_new_from_following`, `story_reaction`, `story_view_milestone`.
* **Calling System**: `incoming_call`, `missed_call`.

### 4. Platform, Monetization & System
* **Subscription & Micro-Passes** (`system/subscription_notifications.sql`): Sachet micro-pass offers (₹9 crunch pass, ₹19 sprint pass, weekend pass), Pro activations, expiration warnings, payment failure alerts.
* **Sponsored Boosts**: `subscription_post_boost_activated`, `subscription_post_boost_expired`.
* **System & Security** (`system/system_notifications.sql`): Broadcast announcements, maintenance warnings, security alerts, app updates.

---

## 5. Audio Modes: Ringtone vs. Spoken Voice Announcement (TTS)

Configurable on a per-user basis in notification preferences:

* **Ringtone Mode (*Alarm Tones & Custom Audio*):**
  * Plays configured melody ([`assets/sounds/gentle_chime.mp3`](file:///D:/flutter_projects/time_chart/assets/sounds/gentle_chime.mp3) or custom device audio) at full alarm stream volume.
  * Text-to-speech engine is bypassed.
* **TTS Mode (*Spoken Voice Announcement*):**
  * Sets alarm audio track to [`assets/sounds/silence.mp3`](file:///D:/flutter_projects/time_chart/assets/sounds/silence.mp3) at volume `0.0`.
  * [`TtsService`](file:///D:/flutter_projects/time_chart/lib/notifiations_alarm/tts_service.dart) synthesizes and speaks the task headline and description **3 times out loud** with pristine clarity in the user's selected voice (Nova / Male / Female / Custom).

---

## 6. Android 14+ / 15 Full-Screen Lockscreen Permissions

Modern Android operating systems (API 34+) require explicit permissions to ensure alarms break through battery savers and lockscreens:

1. **`USE_FULL_SCREEN_INTENT`:** Declared in `AndroidManifest.xml` and validated in Special App Access so the OS never demotes alarms to passive notification banners.
2. **`SYSTEM_ALERT_WINDOW`:** Allows wakeful window overlay when the screen is locked.
3. **`SCHEDULE_EXACT_ALARM`:** Grants permission for precise millisecond-accurate alarm triggering.
4. **Native Activity Foregrounding:** [`MainActivity.kt`](file:///D:/flutter_projects/time_chart/android/app/src/main/kotlin/com/timechart/app/MainActivity.kt) invokes `bringAppToForeground` with `FLAG_ACTIVITY_NEW_TASK | FLAG_ACTIVITY_REORDER_TO_FRONT | FLAG_ACTIVITY_SINGLE_TOP` and `wakeAndShowOverLockscreen()` to dismiss keyguard.
5. **Direct User Grant Flow:** [`NotificationSettingsScreen`](file:///D:/flutter_projects/time_chart/lib/user_settings/screens/notification_settings_screen.dart) displays contextual permission warning badges and 1-tap deep links to system settings if permissions are revoked.

---

## 7. High-Scale Worker Queue Architecture (1M+ Users)

```text
[ PostgreSQL Triggers ]
        │
        ▼ (INSERT pure JSON parameters)
[ public.notification_queue ]
        │
        ▼ (FOR UPDATE SKIP LOCKED — 1,000 row batches)
[ Supabase Edge Function: send-notification ]
        │
        ├── Formats Title/Body using _shared/notification_copy.ts
        ├── Resolves recipient device tokens from user_devices
        │
        ▼ (Multicast batch of 500 tokens)
[ Firebase Cloud Messaging (FCM HTTP v1) ]
        │
        ▼
[ Flutter App: FirebaseNotificationCore / Local Services ]
```

* **Lock-Free Draining:** Edge Functions drain rows with PostgreSQL concurrency controls (`FOR UPDATE SKIP LOCKED`), preventing race conditions across multiple worker instances.
* **Automatic Queue Hygiene:** Successfully processed queue records older than 24 hours are automatically purged by scheduled database crons ([`notification_cron_jobs.sql`](file:///D:/flutter_projects/time_chart/package/helpers_functions/notification_helpers_sql/system/notification_cron_jobs.sql)); permanent notification history is retained in `public.notifications`.
* **Zero Discrepancy Build Pipeline:** The deployment script [`package/deployed_scripte/combine_notifications.ps1`](file:///D:/flutter_projects/time_chart/package/deployed_scripte/combine_notifications.ps1) verifies and bundles all SQL functions, triggers, and crons into production migrations without drift.
