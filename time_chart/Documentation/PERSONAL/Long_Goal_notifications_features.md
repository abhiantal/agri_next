# Long Goal - Notifications & Features

This document provides the complete specification of all features provided by the **Long Goal** module and the exact registry of all notifications, channels, and trigger conditions.

---

## 1. Module Features

The Long Goal module manages multi-month, multi-quarter, and multi-year strategic roadmaps, featuring a 3-level points hierarchy, 8 gamified progression tiers, and automated weekly reflection cycles.

### 1.1 Goal Planning & Architecture
- **Roadmap Attributes**: Goal title, detailed description, category, priority, start date (`startDate`), end date (`endDate`), total duration in weeks (`totalWeeks`), designated `workingDays` (e.g., Monday through Friday), and daily session window (`startTime` to `endTime`).
- **30-Day Forward Rolling Scheduler**: Proactively buffers and schedules zoned local alarm notifications for up to 30 calendar days into the future.
- **20-Minute In-Session Slots**: Breaks daily focus sessions into 20-minute checkpoint slots (`long_goal_feedback`) for active time-boxing and micro-progress capture.
- **Weekly Review Cycle**: Sunday synthesis and reflection mechanism consolidating the week's output into structured weekly logs.

### 1.2 The 3-Level Points Hierarchy
1. **Daily Session Points**: Points awarded each day a scheduled working session is logged and completed.
2. **Weekly Log Points**: Bonus points awarded on Sundays upon synthesizing weekly logs and maintaining consistency.
3. **Overall Goal Completion Points**: Mega reward granted upon successfully crossing the multi-month finish line on or before `endDate`.

### 1.3 Gamified Progression: The 8 Nova Tiers
Goals automatically classify into one of 8 gamified progression tiers based on planned duration in weeks:
- **Spark**: 1 to 3 weeks
- **Ember**: 4 to 7 weeks
- **Flame**: 8 to 11 weeks
- **Blaze**: 12 to 15 weeks
- **Solar**: 16 to 23 weeks
- **Astral**: 24 to 35 weeks
- **Galactic**: 36 to 47 weeks
- **Nova Legend**: 48+ weeks (1 year or longer)

### 1.4 Completion Rules & The 80/3.5/70 Formula
A long goal qualifies for successful completion if either condition is satisfied:
1. **Full Completion**: 100% of all scheduled weeks and working sessions completed and verified.
2. **Qualified Early Completion**: The roadmap reaches or exceeds the autonomous completion formula:
   - 80% or greater average progress across all scheduled weeks, AND
   - 3.5 or greater average self-rating (out of 5 stars), AND
   - 70% or greater of total scheduled days logged and completed.

### 1.5 7-Day Overdue Grace Period
- If a goal reaches `endDate` without completion, it enters a 7-day morning overdue checkup window.
- Users receive morning checkup alerts at 07:00 AM on scheduled working days for up to 7 days, allowing them to backfill logs or request an official timeline extension.

### 1.6 Peer Collaboration & Social Sharing
- **Direct Peer Sharing**: Share strategic roadmaps with mentors or peers via `SharedWithUser` with read or edit permissions.
- **Social Feed Export**: Publish completed multi-month roadmaps and tier achievements to the community feed (`toShareSnapshot`).

### 1.7 Subscription Limits & Monetization Guards
- **Free Tier**: 1 active long goal at any given time.
- **Pro Tier**: Up to 2 active long goals simultaneously.
- **Ultimate / VIP Tier**: Unlimited active long goals.
- **Monetization Triggers**: Pro upgrade nudges and Weekend/Sprint pass options when attempting to create additional concurrent long goals.

### 1.8 Offline & Synchronization Architecture
- **PowerSync SQLite Engine**: Complete offline CRUD functionality with automatic background cloud sync.
- **Timezone-Aware Scheduling**: All alarms and notifications are anchored to the user's localized timezone (`timeline.timezone`).

---

## 2. Notifications & Trigger Conditions

### 2.1 Notification Channel Configuration
- **Channel ID**: `long_goals`
- **Channel Name**: `Long Goals Reminders`
- **Channel Description**: Notifications for scheduled sessions, feedback slots, overdue checkups, and goal completions.
- **Importance**: `Importance.max`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_notification`
- **Large Icon**: `@drawable/brand_logo`

---

### 2.2 Notification Registry & Exact Conditions

| Notification Type | Trigger Time | Target Screen | Preconditions & Trigger Logic | Cancellation / Invalidation Condition |
| :--- | :--- | :--- | :--- | :--- |
| `long_goal_reminder` | 10 minutes before `startTime` on scheduled working days | `longGoalDetail` | 1. Current day is one of the goal's `workingDays`.<br>2. Goal is active and incomplete (`isCompleted == false`).<br>3. `remind10m (sessionStart - 10m) > now`.<br>4. Within 30-day scheduling lookahead window. | Cancelled if goal completes, is archived, or scheduled session passes. |
| `long_goal_started` | Exactly at `startTime` on scheduled working days | `longGoalDetail` | 1. Current day is a scheduled working day.<br>2. Goal is active and incomplete.<br>3. `sessionStart > now`. | Cancelled if goal completes or is deleted prior to session kickoff. |
| `long_goal_feedback` | Every 20 minutes between `startTime` and `endTime` | `addDailyFeedback` | 1. Current day is a scheduled working day.<br>2. Slot time is in future (`slotTime > now`).<br>3. Slot time is before session end (`slotTime < sessionEnd + 1m`).<br>4. Goal is active and incomplete. | Cancelled if daily session finishes early or goal completes. |
| `long_goal_deadline` | 7 days, 3 days, and 1 day before `endDate` at 19:00 (7:00 PM) | `longGoalDetail` | 1. `timeline.endDate` is specified.<br>2. Goal is incomplete (`isCompleted == false`).<br>3. Warning time is in the future (`warnTime > now`). | Cancelled immediately when goal is marked complete or deleted. |
| `long_goal_status` | Exactly on `endDate` at 19:00 (7:00 PM) | `longGoalSummary` | 1. Goal reaches target `endDate`.<br>2. `completionTime > now`.<br>3. Prompts final evaluation and tier assessment. | Cancelled if goal is completed and finalized before target end date. |
| `long_goal_overdue` | Daily for 7 days past `endDate` at 07:00 AM on scheduled days | `longGoalDetail` | 1. Goal is past `endDate` without full completion.<br>2. Day is a scheduled working day within 7 days of deadline.<br>3. `notificationTime (07:00 AM) > now`. | Cancelled once goal is completed, extended, or officially marked missed. |
| `long_goal_week_complete` | At conclusion of each completed week | `longGoalDetail` | 1. Weekly target working sessions completed.<br>2. User logs Sunday weekly review. | One-time alert celebrating weekly milestone and granting bonus XP. |
| `long_goal_milestone` | Instant upon crossing progress thresholds | `longGoalDetail` | 1. Overall progress crosses 25%, 50%, 75%, or 100% of planned duration.<br>2. Milestone reward awarded. | None (instant event notification). |

---

### 2.3 Unified Notification Content & Format

All Long Goal notifications follow the unified styling:
- **Title Format**: `🎯 Long Goal · {GoalTitle}`
- **Body Format**: Handled via `NotificationContentBuilder` and `NotificationTtsMessages`:
  - `long_goal_reminder`: 10-minute alert to prepare for the scheduled strategic session.
  - `long_goal_started`: Kickoff prompt indicating today's scheduled goal session is starting.
  - `long_goal_feedback`: 20-minute interval checkpoint to capture micro-progress and ratings.
  - `long_goal_deadline`: Strategic deadline countdown alerting that the final goal completion date is near.
  - `long_goal_status`: Goal timeline conclusion alert prompting final summary review.
  - `long_goal_overdue`: Morning grace-period reminder to log pending sessions or adjust target dates.
  - `long_goal_week_complete`: Celebratory weekly recap acknowledging consistency and awarding weekly points.
  - `long_goal_milestone`: Major milestone notification celebrating tier advancements and progress.

---

## 3. AI Service & Insight Triggering Lifecycle

### 3.1 Scheduled Day Task Single-Run Verification & Day Insights
- **Intermediate Checkpoints**: During the daily scheduled session, feedback submitted at 20-minute slots keeps status as `inProgress` (`isComplete: false`). AI verification and day insights are strictly suppressed to eliminate redundant API calls and prevent token waste.
- **Terminal State Trigger (Strictly Once)**:
  - When the session reaches its scheduled slot end time (`endTime`), or when the user explicitly triggers **"Complete Day Session"**, or when marked `missed` by `reconcileMissedDays`.
  - Transitions status to `completed` or `missed`.
  - Executes `_runAsyncDailyVerification` and `_generateDayInsightsIfNeeded` **strictly once** (guarded by `dayInsights != null` and concurrency mutex).

### 3.2 End-of-Week Weekly Insights (`weeklyInsights`)
- Generated **only at the end of the week**:
  1. Triggered when the user completes Sunday weekly review (`markWeekComplete`).
  2. Triggered when `reconcileMissedDays` detects that `now.isAfter(week.endDate 23:59:59)`.
- Guarded by `targetWeek.weeklyInsights == null` to execute strictly once per week.

### 3.3 End-of-Week Goal Insights (`goalInsights`)
- Strategic Goal Insights update **only at the end of each completed week** alongside Weekly Insights.
- Synthesizes long-term consistency, habit cadence, peer comparisons, and predictive completion timelines across all finalized weeks.

