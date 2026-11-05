# Notification & Alarm System Integration Plan

A comprehensive, production-grade architectural specification of the Time Chart notification, background alarm, and real-time push systems.

---

## 1. Core Architecture & Operating Modes

* **Single Source of Truth:**
  * **Database (SQL):** Pure event emitter. Database triggers emit pure JSON parameters `(user_id, type, target_id, data)` into `notification_queue`. Zero hardcoded copy or emojis in SQL.
  * **Flutter App (Dart):** Master copy and layout authority. [`NotificationTextRegistry`](file:///c:/StudioProjects/time_chart/lib/notifications/core/notification_text_registry.dart), [`NotificationContentBuilder`](file:///c:/StudioProjects/time_chart/lib/notifications/core/notification_content_builder.dart), and [`NotificationTtsMessages`](file:///c:/StudioProjects/time_chart/lib/notifications/core/notification_tts_messages.dart) format the titles, bodies, colors, and Nova voice speech.
* **Delivery Modes (Configured in [NotificationSettingsScreen](file:///c:/StudioProjects/time_chart/lib/user_settings/screens/notification_settings_screen.dart)):**
  * **1. Standard Notification:** Normal OS system tray push notification with sound/vibration. Works across all 14 modules.
  * **2. Full-Screen Alarm:** Wakeful screen takeover ([`AlarmScreen`](file:///c:/StudioProjects/time_chart/lib/alarm/alarm_screen.dart)) with alarm melody or continuous 3x **Nova TTS Voice readout**. Available for the **5 core alarm modules**.
  * **3. Vibration Only:** Silent notification with vibration alert.
* **Online / Offline Synchronization:**
  * **Offline Mode (6 Modules):** Local alerts and limit guards run offline in [`lib/notifications/services`](file:///c:/StudioProjects/time_chart/lib/notifications/services). Works even in Airplane mode without network connectivity.
  * **Online Mode (All 14 Modules):** When cloud pushes arrive via FCM, [`AlarmController.cancelOverlappingLocalAlerts()`](file:///c:/StudioProjects/time_chart/lib/alarm/alarm_controller.dart) sweeps and cancels local scheduled alerts using deterministic integer IDs to prevent double ringing.

---

## 2. Offline Mode: The 6 Local Notification Services

The following 6 modules run offline notification background/periodic services located in [`lib/notifications/services`](file:///c:/StudioProjects/time_chart/lib/notifications/services):

### Service 1: Day Tasks (`day_task_notification_service.dart`)
* **File:** [`lib/notifications/services/day_task_notification_service.dart`](file:///c:/StudioProjects/time_chart/lib/notifications/services/day_task_notification_service.dart)
* **Events & Types:**
  * `day_task_reminder`: 10 minutes before task scheduled start.
  * `day_task_started`: Exact task start time.
  * `day_task_feedback_window`: Task end time reflection prompt.
  * `day_task_overdue`: Scheduled alerts at +1h, +2h, +3h past deadline.
  * `day_task_status`: Task marked completed, skipped, or failed.
  * `day_task_verification_failed`: AI photo/verification failed.
* **Mechanism:** Pre-schedules exact time alerts locally via `AlarmController.scheduleAlert()`.

### Service 2: Weekly Tasks (`weekly_task_notification_service.dart`)
* **File:** [`lib/notifications/services/weekly_task_notification_service.dart`](file:///c:/StudioProjects/time_chart/lib/notifications/services/weekly_task_notification_service.dart)
* **Events & Types:**
  * `weekly_task_reminder`: Monday morning weekly sprint launch alert.
  * `weekly_task_checkpoint`: Wednesday mid-week sprint progress evaluation.
  * `weekly_task_deadline` / `weekly_task_due_soon`: Friday deadline warning.
  * `weekly_task_status`: Checklist items completed.
  * `weekly_task_week_complete`: Sunday weekly performance summary.
* **Mechanism:** Pre-schedules rolling weekly milestone checkups locally.

### Service 3: Bucket List (`bucket_notification_service.dart`)
* **File:** [`lib/notifications/services/bucket_notification_service.dart`](file:///c:/StudioProjects/time_chart/lib/notifications/services/bucket_notification_service.dart)
* **Events & Types:**
  * `bucket_morning_reminder`: Morning reflection nudge.
  * `bucket_reminder`: Planned target season/date reminder.
  * `bucket_deadline`: Milestone / annual deadline alert.
  * `bucket_reward_tier_earned`: Bronze/Silver/Gold bucket badge earned.
  * `bucket_completed`: Lifetime ambition achieved.
* **Mechanism:** Schedules seasonal and target-date alert chimes locally.

### Service 4: Personal Diary (`diary_notification_service.dart`)
* **File:** [`lib/notifications/services/diary_notification_service.dart`](file:///c:/StudioProjects/time_chart/lib/notifications/services/diary_notification_service.dart)
* **Events & Types:**
  * `diary_evening_reminder`: Daily 9:00 PM evening journaling prompt.
  * `diary_locked_soon`: 11:30 PM reminder before daily diary entry locks for streak scoring.
  * `diary_streak_milestone`: 7, 30, 100, 365-day diary streak milestones.
* **Mechanism:** Schedules daily recurring 9:00 PM and 11:30 PM local notifications offline to protect streaks.

### Service 5: Dashboard & Activity (`dashboard_notification_service.dart`)
* **File:** [`lib/notifications/services/dashboard_notification_service.dart`](file:///c:/StudioProjects/time_chart/lib/notifications/services/dashboard_notification_service.dart)
* **Events & Types:**
  * `dashboard_no_activity`: 7:00 AM, 12:00 PM, 3:00 PM, and 5:00 PM nudges if no tasks scheduled today.
  * `dashboard_streak_warning`: 8:00 PM alert that overall daily streak is at risk.
  * `dashboard_streak_lost`: Morning notification if previous day was missed.
  * `dashboard_new_reward`: Gamified level up / badge reward earned.
* **Mechanism:** Locally monitored engagement service. Delivers standard push notifications (NOT alarms).

### Service 6: Subscription & Limit Guards (`subscription_notification_service.dart`)
* **File:** [`lib/notifications/services/subscription_notification_service.dart`](file:///c:/StudioProjects/time_chart/lib/notifications/services/subscription_notification_service.dart)
* **Events & Types:**
  * `subscription_day_task_limit_approach` / `subscription_day_task_limit_reached`: Free tier task quota warnings.
  * `subscription_weekly_task_limit_reached`: Weekly task limit hit.
  * `subscription_long_goal_limit_reached`: Goal quota limit hit.
  * `subscription_bucket_limit_reached`: Bucket list quota limit hit.
  * `subscription_diary_limit_approach` / `subscription_diary_limit_reached`: 4th and 5th free diary entry warnings.
  * `subscription_social_post_limit_reached`: Daily post limit reached.
  * `subscription_group_limit_reached` / `subscription_community_limit_reached`: Group creation limit reached.
* **Mechanism:** Offline entitlement evaluator. Dispatches standard system notifications prompting the user to upgrade to Pro via `AllPlansScreen`.

---

## 3. Alarm Mode: The 5 Core Alarm Modules

When the user selects **Full-Screen Alarm** in [`NotificationSettingsScreen`](file:///c:/StudioProjects/time_chart/lib/user_settings/screens/notification_settings_screen.dart), only the following **5 modules** are eligible to wake the device and display the full-screen [`AlarmScreen`](file:///c:/StudioProjects/time_chart/lib/alarm/alarm_screen.dart):

| # | Module ID | Display Name | Alarm Trigger Events | Audio Behavior |
|---|-----------|--------------|----------------------|----------------|
| 1 | `day_task` | Day Tasks | Task start, 10m reminder, overdue | Melody chime OR Spoken Voice Announcement |
| 2 | `weekly_task` | Weekly Tasks | Sprint start, checkpoint, sprint deadline | Melody chime OR Spoken Voice Announcement |
| 3 | `long_goal` | Long Goals | Scheduled goal session, milestone deadline | Melody chime OR Spoken Voice Announcement |
| 4 | `bucket` | Bucket List | Annual / target date deadline alert | Melody chime OR Spoken Voice Announcement |
| 5 | `diary` | Personal Diary | 9:00 PM daily prompt, 11:30 PM lock warning | Melody chime OR Spoken Voice Announcement |

* Non-alarm modules (e.g., Dashboard, Subscription, Social, Chats, Competitions) automatically deliver as high-priority standard system tray notifications even when Alarm mode is enabled.

---

## 4. Online Mode: All 14 Server-Pushed Modules

All 14 modules emit cloud notifications via database triggers and background workers:

### Personal Modules
1. **Day Tasks** (`day_task_notifications.sql`): Real-time collaborative updates, partner completions, verification failures.
2. **Weekly Tasks** (`weekly_task_notifications.sql`): Sprint deadline warnings, milestone completions.
3. **Long Goals** (`long_goal_notifications.sql`): Multi-month progress milestones, consistency reviews.
4. **Bucket List** (`bucket_notifications.sql`): Tier badge awards, completion congratulations.
5. **Personal Diary** (`diary_notifications.sql`): Cloud-synced streak milestones, lock notifications.

### Analytics & Gamification Modules
6. **Dashboard & Streaks** (`dashboard_notifications.sql`): Monthly reports, overall streak freezes, reward claims.
7. **Competitions & Duels** (`competition_notifications.sql`): Challenge invites, acceptances, live score lead changes, match completions.
8. **Mentorship & Coaching** (`mentorship_notifications.sql`): Mentorship requests, connection approvals, access sharing, expiration warnings.
9. **Leaderboard & Tournaments** (`leaderboard_notifications.sql`): League tier rank-up/down, top 3 tournament finish.

### Community & System Modules
10. **Chats & Groups** (`chat_notifications.sql`): Direct messages, group mentions (`@user`), community invites.
11. **Social Feed** (`social_notifications.sql`): Likes, comments, comment replies, profile follows.
12. **Nova AI Engine** (`ai_notifications.sql`): Daily token refills, token exhaustion alerts, AI plan breakdown ready.
13. **Subscription & Paywalls** (`subscription_notifications.sql`): Sachet micro-pass offers, subscription activation, expiry countdowns, payment issues.
14. **System & Security** (`system_notifications.sql`): Broadcast announcements, maintenance warnings, new device logins.

---

## 5. Audio Modes: Ringtone vs. Spoken Voice Announcement (TTS)

* **Ringtone Mode (*Alarm Tones & Custom Songs*):**
  * Plays native alarm ringtone audio ([`gentle_chime.mp3`](file:///c:/StudioProjects/time_chart/assets/sounds/gentle_chime.mp3) or custom device audio) at configured volume.
  * TTS speech engine is silenced.
* **TTS Mode (*Spoken Voice Announcement*):**
  * Native alarm audio plays [`assets/sounds/silence.mp3`](file:///c:/StudioProjects/time_chart/assets/sounds/silence.mp3) at `VolumeSettings.fixed(volume: 0.0)`.
  * Zero ringtone audio is played.
  * [`TtsService`](file:///c:/StudioProjects/time_chart/lib/alarm/tts_service.dart) synthesizes and speaks the task title and description 3 times out loud with 100% clarity in the selected voice (Nova / Male / Female / Custom).

---

## 6. Android 14+ / 15 Full-Screen Lockscreen Permissions

On Android 14 (API 34) and Android 15 (API 35):
1. **Full-Screen Intent:** `USE_FULL_SCREEN_INTENT` must be permitted in Special App Access so Android does not demote alarms to notification shade banners.
2. **Display Over Other Apps:** `SYSTEM_ALERT_WINDOW` permission allows background wakefulness.
3. **Native Foreground Launch:** [`MainActivity.kt`](file:///c:/StudioProjects/time_chart/android/app/src/main/kotlin/com/timechart/app/MainActivity.kt) executes `bringAppToForeground` with `FLAG_ACTIVITY_NEW_TASK | FLAG_ACTIVITY_REORDER_TO_FRONT | FLAG_ACTIVITY_SINGLE_TOP` and `wakeAndShowOverLockscreen()` to dismiss keyguard.
4. **Settings Screen Integration:** [`NotificationSettingsScreen`](file:///c:/StudioProjects/time_chart/lib/user_settings/screens/notification_settings_screen.dart) provides instant 1-tap buttons to grant both permissions if needed.

---

## 7. High-Scale Worker Queue Architecture (1M+ Users)

* **Queue Table:** `public.notification_queue`
* **Lock-Free Draining:** Edge Functions drain batches of 1,000 rows using PostgreSQL `FOR UPDATE SKIP LOCKED`.
* **Multicast Dispatch:** FCM HTTP v1 delivers batches of 500 device tokens per API call.
* **Auto-Purge:** Processed queue entries older than 24 hours are cleared; persistent user history is retained in `public.notifications`.