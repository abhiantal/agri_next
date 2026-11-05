# Day Task - Notifications & Features

This document provides the complete specification of all features provided by the **Day Task** module and the exact registry of all notifications, channels, and trigger conditions.

---

## 1. Module Features

The Day Task module manages single-day, focused productivity sessions with strict time-boxing, autonomous lifecycle transitions, and AI-assisted feedback verification.

### 1.1 Task Planning & Lifecycle
- **Session Attributes**: Task title, detailed description, priority (urgent, high, medium, low), category (work, personal, study, health, etc.), estimated duration in minutes, `taskDate`, `startingTime`, and `endingTime`.
- **Autonomous Status Engine**:
  - `scheduled`: Created and awaiting start time.
  - `in_progress`: Session active between starting and ending times.
  - `completed`: Successfully finished and verified by user.
  - `missed`: Uncompleted task past midnight (23:59:59) on the task date.
  - `failed`: Abandoned or failed validation criteria.
  - `cancelled` / `skipped`: Explicitly bypassed by user before completion.
- **Overdue Grace Period**: If unfinished at `endingTime`, the task enters an overdue window that lasts strictly until midnight (23:59:59) of the same day.

### 1.2 Feedback & Quality Assessment
- **20-Minute Progress Checkpoints**: Prompts user every 20 minutes (`startingTime + 20m * slot`) throughout the active session to maintain focus and log incremental feedback (matching Goal & Weekly Task).
- **Session End Review**: Captures actual duration, self-rating (1 to 5 stars), progress percentage (0-100%), constructive feedback text, and photo proof.
- **AI Verification System (Single Execution Guarantee)**:
  - **Runs strictly once** when a task meets terminal conditions: upon `completed` (manual completion or after endingTime), `missed`, or `failed`.
  - Incremental notes submitted during the active focus session do NOT trigger AI verification.
  - Generates comprehensive coaching insights (`TaskInsights`) including strengths, areas for improvement, consistency patterns, and tailored recommendations.
  - For missed tasks (past midnight with 0 feedback) or failed tasks, generates dedicated failure insights and recommendations to prevent future missed sessions.
  - If low-effort spam or mismatched proof is detected, applies a 50-point AI penalty and triggers an instant `day_task_verification_failed` notification.
- **Word Count Bonus**: Constructive, detailed feedback logs (+2 pts/word up to 50 words) award up to +100 bonus points.

### 1.3 Points & Rewards Scoring
- **One-Time Bonus Points**:
  - Priority: High (+15 pts), Medium (+10 pts), Low (+5 pts).
  - Focus Duration: Under 1h (+5 pts), 1-2h (+10 pts), 2-4h (+20 pts), >4h (+35 pts).
- **Session Quality Points**:
  - Verified Comments: +5 points each.
  - Photo Evidence: +10 points each.
  - Writing Bonus: +2 points per word (up to 50 words = up to +100 points).
  - On-Time Completion Bonus: +20 points if completed on or before `endingTime`.
- **Penalties**:
  - Overdue Penalty: -5 points per hour past `endingTime` (before midnight).
  - Missed Task Penalty: -100 points flat deduction if midnight passes with 0 feedback.
  - Net Points: `(Points Earned) - (Penalties)`, clamped between -100 and +500.
  - Star Rating: Scaled 0.0 to 5.0 stars based on Net Points.

### 1.4 Sharing & Social Integration
- **Direct Peer Sharing**: Share task details with specific friends using `SharedWithUser` with read/write permissions.
- **Community Feed Post**: Convert completed tasks into rich social feed cards (`toShareSnapshot`) to showcase accomplishments.

### 1.5 Subscription Limits & Monetization Guards
- **Free Tier**: 10 day tasks per rolling week.
- **Pro / Ultimate / VIP Tier**: Unlimited day tasks.
- **Limit Warnings**: Warning alert dispatched when reaching 8/10 tasks; hard paywall with Sachet Crunch Pass or Pro upgrade offer upon attempting the 11th task.

### 1.6 Offline & Synchronization Architecture
- **PowerSync SQLite Engine**: Complete offline CRUD functionality with automatic background cloud sync.
- **Timezone-Aware Scheduling**: All alarms and notifications are anchored to the user's localized timezone (`timeline.timezone`).

---

## 2. Notifications & Trigger Conditions

### 2.1 Notification Channel Configuration
- **Channel ID**: `tasks`
- **Channel Name**: `Task Reminders`
- **Channel Description**: Notifications for task sessions, starting alerts, and task deadlines.
- **Importance**: `Importance.max`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_notification`
- **Large Icon**: `@drawable/brand_logo`

---

### 2.2 Notification Registry & Exact Conditions

| Notification Type | Trigger Time | Target Screen | Preconditions & Trigger Logic | Cancellation / Invalidation Condition |
| :--- | :--- | :--- | :--- | :--- |
| `day_task_reminder` | 10 minutes before `startingTime` | `dayTaskDetail` | 1. Task name is non-empty.<br>2. `isComplete == false` and status is not `completed`, `cancelled`, `skipped`, `failed`, or `missed`.<br>3. `reminderTime (startingTime - 10m) > now`. | Cancelled when task is completed, deleted, or rescheduled. |
| `day_task_started` | Exactly at `startingTime` | `dayTaskDetail` | 1. Task is active and incomplete.<br>2. `startingTime > now`.<br>3. User notification settings enabled. | Cancelled if task is completed or cancelled before start time. |
| `day_task_feedback_window` | Every 20 minutes between `startingTime` and `endingTime` | `dayTaskDetail` | 1. `durationMinutes >= 20`.<br>2. `slotTime > now` and `slotTime < endingTime`.<br>3. Task is in progress and incomplete. | Cancelled if task completes early or is cancelled. |
| `day_task_status` | Exactly at `endingTime` | `dayTaskDetail` | 1. Task is incomplete.<br>2. `endingTime > now`.<br>3. Prompts user to log final feedback, rating, and wrap up. | Cancelled if task is finished and feedback submitted before end time. |
| `day_task_overdue` | 1 hr, 2 hrs, and 3 hrs past `endingTime` | `dayTaskDetail` | 1. Overdue time is in the future (`overdueTime > now`).<br>2. **Strict Same-Day Constraint**: `overdueTime <= taskDate 23:59:59` (never fires past midnight).<br>3. Task remains incomplete with no feedback submitted. | Cancelled immediately upon task completion, feedback submission, or at midnight. |
| `day_task_verification_failed` | Instant upon AI verification rejection | `dayTaskDetail` | 1. User submits feedback proof with text or image.<br>2. Automated AI inspection detects low-effort spam or mismatched photo.<br>3. Immediate local alert to prompt resubmission. | One-time alert; cleared upon user dismissal or re-submission. |

---

### 2.3 Unified Notification Content & Format

All Day Task notifications follow the unified styling:
- **Title Format**: `🗓️ Day Task · {TaskName}`
- **Body Format**: Handled via `NotificationContentBuilder` and `NotificationTtsMessages`:
  - `day_task_reminder`: 10-minute heads-up to prepare workspace and tools.
  - `day_task_started`: Kickoff prompt informing the session is starting now.
  - `day_task_feedback_window`: Midpoint check-in to log quick progress.
  - `day_task_status`: Session end wrap-up alert prompting feedback and star rating.
  - `day_task_overdue`: Urgent hourly nudge (before midnight) warning that task points are at risk.
  - `day_task_verification_failed`: Alert informing user that proof did not pass AI check, prompting valid resubmission.
