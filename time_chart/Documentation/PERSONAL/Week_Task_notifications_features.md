# Weekly Task - Notifications & Features

This document provides the complete specification of all features provided by the **Weekly Task** module and the exact registry of all notifications, channels, and trigger conditions.

---

## 1. Module Features

The Weekly Task module coordinates structured, multi-day 7-day sprints with designated working days, recurring daily focus windows, and checkpoint-driven progress tracking.

### 1.1 Sprint Planning & Lifecycle
- **Sprint Attributes**: Task title, description, category, priority, start date (`startingDate`), end date (`endDate`), selected `workingDays` (e.g. Monday, Wednesday, Friday), and recurring daily session window (`startingTime` to `endingTime`).
- **Strict No-Overdue Architecture**: Weekly task sessions exist strictly within their scheduled start and end window on assigned days. **There is no overdue state or overdue notification for weekly tasks**. Uncompleted sessions expire at daily `endingTime` and are marked missed for that calendar day.
- **Rolling 7-Day Scheduler**: Automatically scans and schedules zoned local notifications for the upcoming 7 calendar days anchored to the current day.
- **20-Minute Checkpoint Slots**: Breaks daily focus sessions into 20-minute checkpoint slots (`weekly_task_feedback`) to foster focused time-boxing and incremental logging.

### 1.2 Completion Rules & The 80/3.5/70 Formula
A weekly task sprint reaches successful completion if either condition is met:
1. **Full Completion**: 100% of all scheduled working days are completed and logged.
2. **Qualified Early Completion**: The sprint meets the autonomous performance threshold:
   - 80% or greater average progress across all scheduled sessions, AND
   - 3.5 or greater average self-rating (out of 5 stars), AND
   - 70% or greater of total scheduled days logged and completed.

### 1.3 Points & Reward Scoring
- **Daily Session Points**: Base points awarded for completing each scheduled working day.
- **Duration Bonus**: +5 points per scheduled hour (capped at 30 bonus points per day).
- **Sprint Completion Bonus**: +100 bonus points granted upon successfully completing the sprint on or before `endDate`.
- **High-Performance Multiplier**: Bonus awarded when achieving a perfect 100% completion rate with an average rating exceeding 4.0 stars.

### 1.4 Peer Collaboration & Social Sharing
- **Direct Peer Sharing**: Share weekly sprint progress with colleagues or accountability partners via `SharedWithUser` with read/write access.
- **Social Feed Export**: Publish completed sprints and consistency stats directly to the community feed (`toShareSnapshot`).

### 1.5 Subscription Limits & Monetization Guards
- **Free Tier**: 1 active weekly sprint at any time.
- **Pro Tier**: Up to 3 active weekly sprints simultaneously.
- **Ultimate / VIP Tier**: Unlimited active weekly sprints.
- **Monetization Triggers**: Sachet Sprint Pass and Pro upgrade nudges presented when attempting to launch concurrent sprints beyond tier capacity.

### 1.6 Offline & Synchronization Architecture
- **PowerSync SQLite Engine**: Complete offline CRUD functionality with automatic background cloud sync.
- **Timezone-Aware Scheduling**: All alarms and notifications are anchored to the user's localized timezone (`timeline.timezone`).

---

## 2. Notifications & Trigger Conditions

### 2.1 Notification Channel Configuration
- **Channel ID**: `tasks`
- **Channel Name**: `Weekly Task Reminders`
- **Channel Description**: Timezone-aware notifications for weekly session reminders, starting alerts, slot checkpoints, and status reports.
- **Importance**: `Importance.max`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_notification`
- **Large Icon**: `@drawable/brand_logo`

---

### 2.2 Notification Registry & Exact Conditions

| Notification Type | Trigger Time | Target Screen | Preconditions & Trigger Logic | Cancellation / Invalidation Condition |
| :--- | :--- | :--- | :--- | :--- |
| `weekly_task_reminder` | 10 minutes before `startingTime` on scheduled working days | `weekTaskDetail` | 1. Current day matches one of the sprint's `workingDays`.<br>2. Sprint is active and incomplete (`isCompleted == false`).<br>3. `reminderTime (dayStartingTime - 10m) > now`. | Cancelled if sprint completes, is deleted, or scheduled day passes. |
| `weekly_task_started` | Exactly at `startingTime` on scheduled working days | `weekTaskDetail` | 1. Current day is a scheduled working day.<br>2. Sprint is active and incomplete.<br>3. `dayStartingTime > now`. | Cancelled if sprint is completed or deleted before session start. |
| `weekly_task_feedback` | Every 20 minutes between `startingTime` and `endingTime` | `addWeekTaskFeedback` | 1. Current day is a scheduled working day.<br>2. Slot time is in the future (`slotTime > now`).<br>3. Slot time is before session end (`slotTime < dayEndingTime`).<br>4. Sprint is incomplete. | Cancelled if daily session concludes early or sprint completes. |
| `weekly_task_status` | Exactly at `endingTime` on scheduled working days | `weekTaskDetail` | 1. Current day is a scheduled working day.<br>2. `dayEndingTime > now`.<br>3. Prompts user to submit daily feedback and rate session before window shuts. | Cancelled if daily session feedback is submitted before end time. |
| `weekly_task_deadline` | 7 days, 1 day, and 0 days (sprint end date) before `endDate` at 19:00 (7:00 PM) | `weekTaskDetail` | 1. `timeline.endDate` is specified.<br>2. Sprint is active and incomplete.<br>3. Warning time is in the future (`warnTime > now`). | Cancelled immediately when sprint is marked complete or deleted. |
| `weekly_task_week_complete` | Instant upon sprint completion or qualification | `weekTaskDetail` | 1. All working days completed OR sprint qualifies under the 80/3.5/70 rule.<br>2. Final sprint summary calculated. | One-time alert; cancels all remaining scheduled alarms for this sprint. |

---

### 2.3 Strict Constraints & Anti-Patterns
- **No Overdue Notifications**: Unlike Day Tasks, Weekly Tasks **never** fire overdue alerts. Daily sessions strictly expire at `endingTime`.
- **Rolling Window Guarantee**: Only notifications for the next 7 calendar days are held in the device alarm buffer, preventing alarm saturation.

---

### 2.4 Unified Notification Content & Format

All Weekly Task notifications follow the unified styling:
- **Title Format**: `📆 Weekly Task · {SprintName}`
- **Body Format**: Handled via `NotificationContentBuilder` and `NotificationTtsMessages`:
  - `weekly_task_reminder`: 10-minute readiness alert to prepare for the sprint session.
  - `weekly_task_started`: Kickoff prompt indicating today's scheduled sprint focus is underway.
  - `weekly_task_feedback`: 20-minute interval checkpoint to log notes and check progress.
  - `weekly_task_status`: Session end reminder prompting the user to wrap up and log daily ratings.
  - `weekly_task_deadline`: Sprint deadline countdown alerting that the final sprint date is approaching.
  - `weekly_task_week_complete`: Celebratory recap summarizing total days achieved, points, and streak status.

---

## 3. Notification & AI Service Interaction Lifecycle

### 3.1 Checkpoint Feedback Slots vs Session Completion
* **20-Minute Checkpoint Slots (`weekly_task_feedback`)**:
  * Checkpoint notifications arrive every 20 minutes during the scheduled working window (`startingTime` to `endingTime`).
  * Submitting feedback for intermediate slots logs reflections/media while keeping the day session status as `inProgress` (`isComplete: false`).
  * **AI verification is suppressed** during intermediate checkpoint slots.
* **Wrap-up Prompt (`weekly_task_status`)**:
  * Fires at session end (`endingTime`), prompting the user to wrap up and log their final rating.
  * When feedback is saved or session is completed, single-run AI evaluation and Day Insights run once.
* **Weekly & Task Insights**:
  * Evaluated strictly at the conclusion of the scheduled week or sprint. No premature mid-week calls are triggered.

