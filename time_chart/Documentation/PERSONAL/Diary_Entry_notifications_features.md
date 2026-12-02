# Diary Entry - Notifications & Features

This document provides the complete specification of all features provided by the **Diary Entry** module and the exact registry of all notifications, channels, and trigger conditions.

---

## 1. Module Features

The Diary Entry module provides a private, daily reflective sanctuary featuring structured prompts, multimedia attachments, AI sentiment analysis, streak tracking, and strict midnight chronological locking.

### 1.1 Daily Journaling & Reflection Architecture
- **Entry Structure**: Entry title, long-form narrative body, entry date (`entryDate`), mood rating (1 to 5 stars), and dynamic card color theming based on selected mood.
- **Structured Q&A Prompts**: Guided reflection templates (e.g., "What went well today?", "What challenges did you overcome?", "What are you most grateful for?").
- **Multimedia Attachments**: Attach photos, audio voice notes, and document links directly to the day's journal record.
- **Linked Entity Tagging**: Associate diary entries with Day Tasks, Weekly Tasks, Long Goals, or Bucket List items to provide context across the entire productivity ecosystem.
- **Midnight Lock Policy**: Daily entries automatically lock at 23:59:59 on their respective entry date to ensure chronological integrity and prevent retrospective tampering.

### 1.2 AI Sentiment Analysis & Quality Scoring
- **Automated Sentiment Classification**: Categorizes reflection tone (positive, reflective, calm, stressed, challenging).
- **Quality Scoring Engine**: Evaluates entry depth, word count richness, and reflective insight.
- **Quality Tiers**:
  - **Exceptional**: Deep, multi-paragraph reflection with rich vocabulary and emotional self-awareness.
  - **Strong**: Well-developed entry covering daily highlights and learnings.
  - **Good**: Standard thoughtful reflection meeting baseline word count.
  - **Fair / Poor**: Brief or single-sentence notes.
- **XP & Word Count Rewards**: High-quality reflections unlock bonus points and reward packages.

### 1.3 Streak Engine & Consistency Tracking
- **Consecutive Day Tracker**: Tracks uninterrupted daily journaling streaks.
- **Milestone Achievements**: Special celebratory milestones at 3, 7, 14, 30, 50, 100, and 365 consecutive days.
- **Streak Protection & Grace Periods**: Provides streak protection mechanics to preserve hard-earned momentum.

### 1.4 Peer Sharing & Social Integration
- **Direct Peer Sharing**: Share private reflections with mentors, therapists, or accountability partners via `SharedWithUser` with read-only access.
- **Social Feed Post**: Export curated, public-safe snippets to the community feed (`toShareSnapshot`).

### 1.5 Subscription Limits & Monetization Guards
In accordance with `Subscription_And_Monetization.md` (Row 31 & Section 3):
- **Plan 1: Free (Starter ₹0)**:
  - **15 entries / calendar month** (blocked on 16th).
  - **Max 2 media items / entry** (Images only, **NO video/audio**).
  - **Max 2 cross-module item links** (tasks, goals, bucket).
  - **AI insights included** (`ai_insights` / `insights` enabled on every plan).
  - **AI guided questions up to 5**.
  - Gamified unlocks: 7-day verified streak unlocks 15 Days Free Pro; 3 verified referrals unlock 30 Days Free Pro.
- **Plan 2: Pro (Achiever ₹49/mo)**:
  - **Full Access (Unlimited entries)**.
  - **Up to 4 media items / entry** (Photos, Video & Audio voice notes).
  - **Up to 5 item links**.
  - **AI insights included** (`ai_insights` / `insights` enabled on every plan).
  - **AI guided questions up to 7**.
- **Plan 3: Ultimate (Elite ₹99/mo)** & **Creator & Mentor VIP (₹199/mo)**:
  - **Full Access (Unlimited entries)**.
  - **Up to 4 media items / entry** (Photos, Video & Audio voice notes).
  - **Unlimited item links**.
  - **AI insights included** (Deep psychological audit & reflection).
  - **AI guided questions up to 8**.
- **Monetization & Warning Triggers**:
  - `subscription_diary_limit_approach` (subId: 201): Dispatched offline when Free users reach 12 to 14 entries.
  - `subscription_diary_limit_reached` (subId: 202): Dispatched offline when Free users reach 15 entries.
  - Hard paywall (`PaywallBottomSheet`) prevents creating the 16th entry unless upgraded.
  - Pro / Ultimate / VIP accounts are exempted from diary limit notifications.

### 1.6 Offline & Synchronization Architecture
- **PowerSync SQLite Engine**: Complete offline CRUD functionality with automatic background cloud sync.
- **Timezone-Aware Scheduling**: All daily reminder alarms are anchored to the user's localized timezone (`timezone`).

---

## 2. Notifications & Trigger Conditions

### 2.1 Notification Channel Configuration
- **Channel ID**: `diary`
- **Channel Name**: `Diary`
- **Channel Description**: Notifications for daily diary reminders, streaks, and reflections.
- **Importance**: `Importance.max`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_notification`
- **Large Icon**: `@drawable/brand_logo`

---

### 2.2 Notification Registry & Exact Conditions

| Notification Type | Trigger Time | Target Screen | Preconditions & Trigger Logic | Cancellation / Postponement Condition |
| :--- | :--- | :--- | :--- | :--- |
| `diary_evening_reminder` | Daily at 19:00 (7:00 PM) (or user-customized hour) | `diaryCreate` | 1. No diary entry exists in local database for `today` (`SELECT id FROM diary_entries WHERE user_id = ? AND entry_date = ?` returns null).<br>2. Reminder time is in the future. | Postponed to tomorrow (`cancelTodayReminders`) immediately upon user saving today's entry. |
| `diary_locked_soon` | Daily at 23:30 (11:30 PM) (30 mins before midnight lock) | `diaryCreate` | 1. No diary entry logged for `today`.<br>2. Exactly 30 minutes before midnight lock (23:59:59).<br>3. Urgent alert prompting user to record thoughts before day closes. | Cancelled immediately upon user logging today's entry before 23:30. |
| `diary_streak_milestone` | Instant upon saving an entry that reaches a streak milestone | `diaryList` | 1. User saves today's diary entry.<br>2. Consecutive streak count reaches milestone tier (e.g. 3, 7, 14, 30, 50, 100 days).<br>3. Fires 2 seconds after entry save. | None (instant event notification). |

---

### 2.3 Postponement & Rescheduling Logic
- When a user logs an entry for the current day:
  1. Any pending `diary_evening_reminder` (19:00) and `diary_locked_soon` (23:30) for today are **immediately cancelled**.
  2. The notification service automatically schedules both alarms for **tomorrow** at 19:00 and 23:30, ensuring no duplicate or redundant alerts interrupt the user.
- If the user signs out or disables diary alerts, `cancelAllNotifications` cancels all pending alarms.

---

### 2.4 Unified Notification Content & Format

All Diary notifications follow the unified styling:
- **Title Format**: `📔 Diary · {DiaryTitleOrAction}`
- **Body Format**: Handled via `NotificationContentBuilder` and `NotificationTtsMessages`:
  - `diary_evening_reminder`: Gentle evening reflection prompt to record today's memories and thoughts.
  - `diary_locked_soon`: Final call notification warning that the daily diary window locks in 30 minutes.
  - `diary_streak_milestone`: Celebratory cheer recognizing milestone consistency and consecutive streak days.
