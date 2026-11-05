# Time Chart — Comprehensive Existing Features Catalog
*A complete deep-dive documentation of every existing feature, functional module, navigation drawer, and visual canvas widget currently implemented across the Time Chart ecosystem.*

---

## 📑 Table of Contents

### Part I: Functional User Features (Core Engines)
1. [Module 1: Personal — Life Management & Planning](#module-1-personal--life-management--planning)
   - Day Tasks (Hour-by-hour timeline, checklists, reflection feedback, social sharing)
   - Week Tasks (7-day habit recurrence matrix, streak heatmaps)
   - Long Goals (Macro life vision, milestones, target outcomes)
   - Bucket List (Lifetime dream boarding, geo-locations, celebrations)
   - Diary & Journal (Encrypted mood calendar, voice memos, photo galleries)
2. [Module 2: Productivity Engines — Pomodoro & Cyber Notes](#module-2-productivity-engines--pomodoro--cyber-notes)
   - Pomodoro Focus Chronometer (Sci-Fi neon dial, audio soundscapes, DND alarm, Day Task linking)
   - Cyber Notes Knowledge Canvas (Notion-replacement canvas, obsidian color palettes, AI summaries)
3. [Module 3: Social — The Action Network & Content Engine](#module-3-social--the-action-network--content-engine)
   - Universal Post Feed (Carousels, articles, polls, verified proof-of-action cards)
   - 1-Tap & Quote Repost Engine (Emerald green indicators, 280-char commentary)
   - Reels Short-Form Video (Full-screen swipe, zero-lag preloading, loop playback)
   - Reactions, Comments & Collections (6 expressive reactions, nested replies, saves)
   - Follows & Public Engagement (Followers, following, activity stats)
4. [Module 4: Real-Time Communication — Chats & WebRTC Calling](#module-4-real-time-communication--chats--webrtc-calling)
   - Private 1-on-1 & Group Chats (Media attachments, polls, disappearing messages, QR invites)
   - Community Hubs & Promoted Communities (Topic channels, member roles, public hubs)
   - Nova Chat Copilot (In-chat AI task creation, translation, summarization)
   - Real-Time WebRTC Calling (Voice & HD Video, floating PiP, camera flip, mute)
5. [Module 5: Analytics — Productivity Metrics & Mentorship](#module-5-analytics--productivity-metrics--mentorship)
   - Executive Productivity Dashboard (Time-distribution, category charts, streak analysis)
   - 8-Page Executive Performance Report & Certificate PDF Exporter
   - Gamified Competitions & Battles (1v1 & Team Battle challenges, leaderboard ranks)
   - Mentorship Ecosystem (Mentor-mentee pairing, progress audit snapshots, coaching logs)
6. [Module 6: Alarms & System Audio Services](#module-6-alarms--system-audio-services)
   - Native High-Priority Alarm Engine (Full-screen waking alarm ringing through Do-Not-Disturb)
   - Text-to-Speech (TTS) Vocal Coaching & Dynamic Motivational Audio
7. [Module 7: Gamification & Rewards](#module-7-gamification--rewards)
   - Interactive Scratch Cards, XP leveling, animated reward celebration emojis
8. [Module 8: Media Utility & Creative Studio](#module-8-media-utility--creative-studio)
   - Camera Capture with Real-Time Color Filters & Live Overlays
   - Media Editor Suite (Drawing canvas, stickers, image rotation, video trimming)
   - Audio Studio (Voice recording with waveform, audio memo player)
9. [Module 9: Subscription & Study Squad Monetization](#module-9-subscription--study-squad-monetization)
   - Razorpay Payment Gateway & Entitlement Provisioning
   - Study Squad Multi-Member Plans (4-member host-invite squad system with invite codes)
   - 5-Tier Subscription Resolver (Free, Pro, Ultimate, Creator VIP, VIP)
10. [Module 10: Security, App Lock & User Settings](#module-10-security-app-lock--user-settings)
    - Biometric & Numeric PIN App Lock with Anti-Tamper Protection
    - Cloud Sync & Data Recovery Service (Wipe, backup, restore from Supabase/PowerSync)
    - Granular Module Settings (Appearance, notifications, privacy, accessibility)

---

# Part I: Functional User Features (Core Engines)

---

## Module 1: Personal — Life Management & Planning
**Directory:** `lib/features/personal/`

This module is the personal self-improvement and time-mastery foundation of Time Chart. It spans daily commitments, weekly consistency, long-term roadmaps, lifetime aspirations, and personal reflections.

### 1. Day Tasks Sub-module
* **Path:** `lib/features/personal/task_model/day_tasks/`
* **Data Model:** `models/day_task_model.dart`
  - Fields: `id`, `user_id`, `category_id`, `title`, `description`, `start_time`, `end_time`, `priority` (low, medium, high, urgent), `status` (pending, inProgress, completed, cancelled), `checklist`, `timeline`, `feedback`, `social_info`.
* **Screens:**
  - `day_schedule_screen.dart`: Visual timeline schedule of daily commitments with interactive time-blocking.
  - `add_edit_day_task_screen.dart`: Rich creator interface with category selector, priority chips, checklist builder, and time picker.
  - `day_task_detail_screen.dart`: Detail overview with live progress circle, checklist toggle, and **"Share to Social"** button.
  - `add_feedback_screen.dart`: Post-completion reflection logging lessons learned and energy levels.
* **Capabilities:**
  - Dynamic scheduling with conflict detection.
  - Subtask/checklist tracking with automatic progress calculation.
  - **Live Social Export**: Directly publishes completed tasks to the public feed with a single-source-of-truth card.

---

### 2. Week Tasks Sub-module
* **Path:** `lib/features/personal/task_model/week_task/`
* **Data Model:** `models/week_task_model.dart`
  - Fields: `id`, `user_id`, `category_id`, `title`, `days_of_week` (bitmask array), `target_completions`, `current_streak`, `indicators`, `timeline`.
* **Screens:**
  - `weekly_schedule_screen.dart`: 7-day matrix view displaying planned habits across Monday through Sunday.
  - `add_edit_weekly_task_screen.dart`: Recurring habit creator with day-of-week recurrence selectors and priority weights.
  - `week_task_detail_screen.dart`: Habit consistency analytics, completion rate graphs, and streak statistics.
  - `add_feedback_screen.dart`: End-of-week reflection logs.
* **Capabilities:**
  - Habit formation with multi-day tracking.
  - Consistency heatmaps across weeks and months.
  - Instant sharing of habit streaks to the social feed.

---

### 3. Long Goals Sub-module
* **Path:** `lib/features/personal/task_model/long_goal/`
* **Data Model:** `models/long_goal_model.dart`
  - Fields: `id`, `user_id`, `category_id`, `title`, `description`, `target_date`, `milestones` (JSONB checklist with dates), `progress_percentage`, `status`.
* **Screens:**
  - `long_goals_home_screen.dart`: Vision board dashboard categorizing active, achieved, and paused macro-goals.
  - `add_edit_long_goal_screen.dart`: Goal roadmap builder with milestones, target outcomes, and motivational imagery.
  - `long_goal_detail_screen.dart`: Interactive progress tracker with milestone checkpoints and linked daily habits.
* **Capabilities:**
  - High-level life vision tracking across multi-month/year horizons.
  - Breakdown of massive goals into achievable micro-milestones.
  - Verified milestone achievements exported to the public feed.

---

### 4. Bucket List Sub-module
* **Path:** `lib/features/personal/bucket_model/`
* **Data Model:** `models/bucket_model.dart`
  - Fields: `id`, `user_id`, `title`, `details`, `checklist`, `timeline`, `geo_location`, `inspiration_photos`, `status` (dreaming, planning, in-progress, achieved).
* **Screens:**
  - `bucket_list_screen.dart`: Card grid of life aspirations organized by category and status.
  - `add_edit_bucket_screen.dart`: Dream entry form with geo-coordinates, target date, budget, and inspiration gallery.
  - `bucket_detail_screen.dart`: Celebration screen for unlocked life dreams with photo galleries.
* **Capabilities:**
  - Visual dream boarding and lifetime milestone memory keeping.
  - Social celebration posts when a dream bucket item is checked off.

---

### 5. Diary & Journaling Sub-module
* **Path:** `lib/features/personal/diary_model/`
* **Data Model:** `models/diary_model.dart`
  - Fields: `id`, `user_id`, `entry_date`, `title`, `content`, `mood` (rating 1-5, emotion tags), `voice_memo_url`, `photo_attachments`, `insights`.
* **Screens:**
  - `diary_dashboard_screen.dart`: Calendar-based entry visualizer with annual mood heatmap.
  - `diary_entry_screen.dart`: Distraction-free rich text editor with voice recording and media embedding.
  - `diary_entry_detail_screen.dart`: Reading mode with audio memo playback and photo carousels.
* **Capabilities:**
  - End-to-end encrypted personal journaling.
  - Longitudinal mood analytics and emotional trend correlation.

---

## Module 2: Productivity Engines — Pomodoro & Cyber Notes
**Path:** `lib/features/pomodoro/` & `lib/features/notes/`

These modules replace standalone productivity apps like Forest, TickTick, Notion, and Google Keep.

### 1. Deep Focus Pomodoro Chronometer
* **Path:** `lib/features/pomodoro/`
* **Key Components:**
  - `models/pomodoro_session_model.dart`: State machine for focus duration, elapsed time, break intervals, linked Day Task, soundscape, and completion.
  - `providers/pomodoro_provider.dart`: Timer engine maintaining state during app backgrounding, pause/resume, and alarm dispatch.
  - `screens/pomodoro_screen.dart`:
    - **Holographic Neon Dial**: Custom radial painter with glowing particle aura and live millisecond countdown sweeps.
    - **Session Flow Modes**: 1-Tap toggle between `Deep Work` (25m / 50m / 90m), `Short Break` (5m / 10m), and `Long Break` (15m / 30m).
    - **Ambient Soundscape Generator**: Built-in audio generators (Binaural 40Hz Gamma Focus, Cyber Rain, Deep Space Drone, Midnight Lo-Fi Beats).
    - **Linked Day Task Bridge**: Links directly to the user's active Day Task, automatically logging verified focus minutes to the task's timeline.
  - `bottom_sheets/pomodoro_alarm_settings_sheet.dart`: Alarm sound selection, vibration strength, TTS sentence configuration, and auto-start breaks.

---

### 2. Cyber Notes Knowledge Canvas
* **Path:** `lib/features/notes/`
* **Key Components:**
  - `models/note_model.dart`: Rich note data model with polymorphic blocks, color palettes, media attachments, checklists, tags, and pinned status.
  - `providers/note_provider.dart`: Offline-first state provider managing note CRUD, keyword search, tag filtering, and color groupings.
  - `screens/notes_screen.dart`: Masonry grid canvas of rich cards with search, tag pills, pin headers, and quick voice/image notes.
  - `screens/note_editor_screen.dart`:
    - **Cyber Color Palettes**: Obsidian Dark (`#0F172A`), Electric Violet (`#8B5CF6`), Cyber Cyan (`#00F2FE`), Emerald Zen (`#10B981`), Solar Amber (`#F59E0B`), and Crimson Core (`#EF4444`).
    - **Multi-Media Attachments**: Embedded photo carousel and audio memo voice recordings with instant playback.
    - **Interactive Checklists**: Embedded todo checklist blocks with progress counters.
    - **1-Tap Bridge to Action**: Directly converts any note into a scheduled Day Task or publishes it as an article to the social feed.

---

## Module 3: Social — The Action Network & Content Engine
**Directory:** `lib/features/social/`

A conscious, non-toxic social network built around verified achievements, knowledge-sharing, and personal growth.

### 1. Universal Post Feed
* **Path:** `lib/features/social/post/`
* **Features:**
  - Multi-type post rendering: Text articles with Markdown, multi-image swipeable carousels, embedded video clips, and interactive polls.
  - **Proof-of-Action Task Embeds**: Renders live Day Task, Long Goal, and Bucket List achievement cards with verified progress bars.
  - Optimistic UI updates with instant like and bookmark response.

---

### 2. Action Repost & Quote Engine
* **Path:** `lib/features/social/post/widgets/helper/post_repost_sheet.dart`
* **Features:**
  - **1-Tap Instant Repost**: Instantly shares a post to the user's feed with optimistic count increments and emerald green (`#10B981`) active indicator.
  - **Interactive Quote Repost**: Allows writing up to 280 characters of commentary above an embedded preview card of the original post.
  - Backed by database triggers and deduplication constraints in `post_reposts.sql`.

---

### 3. Reels Short-Form Video Feed
* **Path:** `lib/features/social/reels/`
* **Features:**
  - Vertical swipe full-screen video player with zero-lag preloading and cache pooling.
  - Double-tap animated heart reaction.
  - Overlay with creator profile avatar, caption, audio track info, and comment drawer.

---

### 4. Expressive Reactions, Comments & Collections
* **Reactions (`lib/features/social/reactions/`):** 6 expressive reaction types (`like`, `love`, `celebrate`, `support`, `insightful`, `curious`) with animated reaction picker.
* **Comments (`lib/features/social/comments/`):** Threaded nested replies, user `@mentions`, and real-time comment streaming.
* **Saves (`lib/features/social/saves/`):** Folder-based bookmarking collections for organizing saved inspiration and study material.
* **Follows (`lib/features/social/follow/`):** Asymmetric social graph (Follow/Following/Mutuals) with follow status caching.

---

## Module 4: Real-Time Communication — Chats & WebRTC Calling
**Path:** `lib/features/chats/` & `lib/features/calling/`

A unified communication suite replacing WhatsApp, Telegram, Discord, and Zoom.

### 1. Real-Time Chat Engine
* **Path:** `lib/features/chats/`
* **Features:**
  - **Chat Topologies**: Direct 1-on-1 private messaging, multi-member study groups, and community servers with topic hubs.
  - **Message Types**: Text, photos, videos, PDF documents, voice memos, interactive polls, and task creation attachments.
  - **Modern Chat Controls**: Starred messages, archived chats, search filter sheet, member management with role badges (Host, Admin, Member), and QR code invite scanner.
  - **Separated Header Container Sheets**: 9 modular bottom sheets adhering to the standardized design system.

---

### 2. Nova Chat Copilot
* **Path:** `lib/features/chats/bottom_sheets/nova_chat_copilot_bottom_sheet.dart`
* **Features:**
  - In-chat AI copilot that analyzes conversations, extracts action items, creates tasks directly into Day Tasks, translates messages, and generates conversation summaries.

---

### 3. Real-Time WebRTC Calling
* **Path:** `lib/features/calling/`
* **Features:**
  - End-to-end WebRTC Voice and HD Video calling.
  - Floating Picture-in-Picture (PiP) window allowing users to navigate tasks while staying on the call.
  - Controls: Camera flip, microphone mute, speaker toggle, and call duration timer.
  - Global incoming call overlay ringing even when browsing other screens.

---

## Module 5: Analytics — Productivity Metrics & Mentorship
**Directory:** `lib/features/analytics/`

### 1. Executive Performance Dashboard
* **Path:** `lib/features/analytics/dashboard/`
* **Features:**
  - Hourly time-distribution charts across categories.
  - Task completion rates, efficiency scores, and active streak counters.
  - **8-Page Executive PDF Report Exporter**: Generates a formal, printable productivity portfolio complete with a Certificate of Achievement.

---

### 2. Gamified Competitions & Battles
* **Path:** `lib/features/analytics/competition/`
* **Features:**
  - **1v1 Battle Challenges**: Direct head-to-head productivity duels between friends with real-time scoring.
  - **Leaderboards**: Global, regional, and category-specific rankings with bronze, silver, gold, and diamond tier tiers.

---

### 3. Mentorship & Accountability Ecosystem
* **Path:** `lib/features/analytics/mentoring/`
* **Features:**
  - Formal mentor-mentee pairing with permission-based progress audits.
  - Mentors can view mentee task completion heatmaps, leave audio coaching feedback, and issue verified completion endorsements.

---

## Module 6: Alarms & System Audio Services
**Path:** `lib/alarm/`

* **Native High-Priority Alarm Engine**:
  - Full-screen waking alarm that rings through Android Do-Not-Disturb (DND) using `android_alarm_manager_plus` and system wake locks.
  - Pulsing emergency ring interface with snooze and dismiss actions.
* **Text-to-Speech (TTS) Engine**:
  - Reads personalized motivational sentences and task schedules out loud when alarms trigger.

---

## Module 7: Gamification & Rewards
**Path:** `lib/reward_tags/`

* **Interactive Scratch Cards**: Real-time scratchable foil card revealing unlocked rewards, XP points, and badges.
* **Animated Celebration Emojis**: Particle burst physics engine triggering upon completing difficult tasks or winning battles.

---

## Module 8: Media Utility & Creative Studio
**Path:** `lib/media_utility/`

* **Camera Capture Screen**: High-speed camera supporting live color filters, flash modes, and aspect ratio toggles.
* **Media Editor Suite**: Drawing canvas with color palette brush, text overlays with draggable typography, and image rotation.
* **Video Trimmer**: Native frame-accurate video trimming before upload.
* **Audio Studio**: High-fidelity voice recorder with live waveform visualization and pause/resume capability.

---

## Module 9: Subscription & Study Squad Monetization
**Path:** `lib/subscription/`

* **Razorpay Payment Gateway**: Server-order generation via Supabase Edge Functions with signature verification and anti-tamper security.
* **Study Squad Management**: Multi-member subscription plan allowing a host to invite up to 3 friends or family members using atomic 6-character invite codes.
* **Tier Resolver**: Dynamic entitlement resolver supporting `free`, `pro`, `ultimate`, `creator_vip`, and `vip`.

---

## Module 10: Security, App Lock & User Settings
**Path:** `lib/user_settings/` & `lib/core/`

* **App Lock Security**: Numeric PIN lock and biometric fingerprint/face authentication with brute-force lockout protection.
* **Cloud Sync & Data Recovery Service**: PowerSync local SQLite bidirectional sync with Supabase PostgreSQL, offline grace period banner, and one-tap database backup/restore.
