# Bucket List - Notifications & Features

This document provides the complete specification of all features provided by the **Bucket List** module and the exact registry of all notifications, channels, and trigger conditions.

---

## 1. Module Features

The Bucket List module enables users to track lifelong dreams, milestones, travel goals, and multi-step ambitions.

### 1.1 Goal Planning & Lifecycle
- **Item Profile**: Define dream title, detailed description, target category (e.g., Travel, Career, Personal Growth, Adventure), priority, target budget/estimated cost, and target due date (`dueDate`).
- **Checklist Breakdown**: Decompose large bucket ambitions into granular sub-steps (`ChecklistItem`), each with individual toggle completion status and timestamp tracking.
- **Completion Deadline**: Hard 1-year completion deadline anchored to creation (`createdAt + 365 days`).
- **Item States**: Autonomous states including `active`, `completed`, `overdue` (past `dueDate`), and `missed` (past 1-year deadline without meeting qualified completion criteria).

### 1.2 Scoring, Rewards & Progress Calculation
- **Autonomous Progress**: Overall percentage calculated from checklist item completion ratio (e.g. 25%, 50%, 75%, 100%).
- **Checklist Points**: Earn +15 points for every individual checklist item checked off.
- **Milestone Rewards**: Bonus points granted upon crossing key milestone thresholds:
  - 25% milestone: +10 points
  - 50% milestone: +15 points
  - 75% milestone: +25 points
  - 100% milestone: +50 points
- **Completion Reward Tiers**: Performance tiers computed upon full completion based on completion speed, reflection depth, and proof:
  - **Diamond Tier**: Completed well ahead of due date with verified photo proof and in-depth reflection.
  - **Gold Tier**: Completed on or before due date with verified proof.
  - **Silver Tier**: Completed with standard reflection and checklist completion.
  - **Bronze Tier**: Completed late or partially qualified.
- **On-Time Bonus**: +50 bonus points if completed on or before `dueDate`.
- **Overdue Penalty**: -10 points deducted per week overdue past `dueDate`.
- **Qualified Completion (1-Year Rule)**: When reaching the 1-year hard deadline (`createdAt + 365 days`), the goal is auto-completed with full points if it satisfies:
  - 80% or greater checklist progress, AND
  - 3.5 or greater average rating, AND
  - 70% or greater of scheduled sub-tasks completed.
  - If criteria are not met, the item transitions to `missed`.

### 1.3 Verification & Reflection
- **Photo Evidence Proof**: Upload proof images upon completion.
- **Written Reflection**: Journal reflection capturing lessons learned and personal growth.
- **AI Verification Engine**: Validates submitted photo proof and text reflections against goal title and criteria. Detects fraudulent or irrelevant submissions and flags verification failure.
- **Word Count Bonus**: Detailed reflections exceeding word thresholds earn additional XP bonuses.

### 1.4 Collaboration & Social Sharing
- **Direct Peer Sharing**: Share goals directly with friends via `SharedWithUser` with read or edit permissions.
- **Social Feed Export**: Generate a rich achievement post (`toShareSnapshot`) to broadcast milestone completions to the community feed.

### 1.5 Subscription Limits & Monetization Guards
- **Free Tier**: 1 active bucket list item at any given time.
- **Pro Tier**: Up to 3 active bucket list items simultaneously.
- **Ultimate / VIP Tier**: Unlimited active bucket list items.
- **Monetization Triggers**: In-app upgrade nudges and micro-pass options when attempting to create beyond tier capacity.

### 1.6 Offline & Synchronization Architecture
- **PowerSync SQLite Engine**: Complete offline CRUD functionality with automatic background cloud sync.
- **Timezone-Aware Scheduling**: All alarms and notifications are anchored to the user's localized timezone (`timezone`).

---

## 2. Notifications & Trigger Conditions

### 2.1 Notification Channel Configuration
- **Channel ID**: `bucket`
- **Channel Name**: `Bucket List`
- **Channel Description**: Notifications for morning dream reflections, year-end alerts, and completed bucket achievements.
- **Importance**: `Importance.max`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_notification`
- **Large Icon**: `@drawable/brand_logo`

---

### 2.2 Notification Registry & Exact Conditions

| Notification Type | Trigger Time | Target Screen | Preconditions & Trigger Logic | Cancellation / Invalidation Condition |
| :--- | :--- | :--- | :--- | :--- |
| `bucket_morning_reminder` | Daily at 07:00 AM (scheduled 7 days ahead) | `bucket_list` | 1. Bucket item is active.<br>2. `isCompleted == false`.<br>3. `isLocked == false`.<br>4. Scheduled time is in the future. | Cancelled when bucket item is completed, locked, or deleted. |
| `bucket_deadline` | 7 days, 3 days, and 1 day before `dueDate` at 19:00 (7:00 PM) | `bucketDetail` | 1. `timeline.dueDate` is not null.<br>2. `isCompleted == false`.<br>3. `isLocked == false`.<br>4. Warning time is in the future (`warnTime > now`). | Cancelled immediately when item is completed, deleted, or if due date is rescheduled. |
| `bucket_status` | On `dueDate` at 19:00 (7:00 PM) (or immediately when marked missed) | `bucketDetail` | 1. `timeline.dueDate` reached without 100% completion.<br>2. Item is not yet marked complete.<br>3. Scheduled time is in the future. | Cancelled if item is completed prior to due date. |
| `bucket_overdue_evening` | Daily for 7 days past `dueDate` at 19:00 (7:00 PM) | `bucketDetail` | 1. Current time is past `dueDate`.<br>2. Days past due date is between 1 and 7 days.<br>3. `isCompleted == false`.<br>4. Item not locked or deleted. | Cancelled once item is completed or archived. |
| `bucket_missed_year` | At 1-year mark (`createdAt + 365 days`) on Dec 31 at 19:00 (7:00 PM) | `bucket_list` | 1. Goal reaches hard 1-year deadline.<br>2. Item has not qualified under completion rules.<br>3. Scheduled time is in the future. | Cancelled if item completes before the 1-year deadline. |
| `bucket_completed` | Instant upon completion | `bucket_list` | 1. User checks off all required checklist items or submits verified completion.<br>2. `isCompleted` transitions to true. | Triggered once on completion; all pending alerts for this bucket item are cancelled. |
| `bucket_milestone` | Instant upon reaching progress threshold | `bucketDetail` | 1. Checklist progress crosses 25%, 50%, or 75%.<br>2. Milestone bonus points awarded. | None (instant event notification). |
| `bucket_reward_tier_earned` | Instant upon final evaluation | `bucketDetail` | 1. Final reward tier computed (Diamond, Gold, Silver, or Bronze).<br>2. Completion feedback approved. | None (instant event notification). |

---

### 2.3 Unified Notification Content & Format

All Bucket List notifications adhere to the unified notification styling:
- **Title Format**: `🔭 Bucket List · {BucketItemName}`
- **Body Format**: Handled via `NotificationContentBuilder` and `NotificationTtsMessages`:
  - `bucket_morning_reminder`: Morning inspirational prompt to take a step toward the dream.
  - `bucket_deadline`: Countdown reminder alerting user that their target completion date is near.
  - `bucket_status`: Due date evaluation alert prompting status update.
  - `bucket_overdue_evening`: Evening prompt alerting that the target due date has passed and overdue penalties apply.
  - `bucket_missed_year`: Year-end rescue alert notifying user of the 1-year deadline.
  - `bucket_completed`: Congratulations alert celebrating goal completion and points earned.
  - `bucket_milestone`: Progress celebration alert when crossing 25%, 50%, or 75% thresholds.
  - `bucket_reward_tier_earned`: Reward tier unlocked alert announcing Diamond, Gold, Silver, or Bronze distinction.

---

## 3. Checkpoint Feedback Slot & Completion AI Lifecycle

### 3.1 In-Progress Feedback vs. Task Completion
1. **Feedback Dialog Completion Toggle**:
   - In `ChecklistFeedbackAddDialog`, users are provided an explicit toggle: **"Mark Item as Completed"**.
   - If left toggled off (or if the checklist item is currently in progress), the feedback is saved as an **in-progress note/reflection**.
   - In-progress notes keep `is_ai_verified == null` and do not trigger cloud AI requests or premature scoring updates.
2. **Explicit Milestone Completion**:
   - When the user toggles "Mark Item as Completed" or clicks the checklist checkbox to mark it done, the item transitions to `done: true`.
   - The system triggers Level 1 AI verification (`_runL1FeedbackInsightsAsync`) on pending feedbacks and Level 2 item insights (`_runL2ItemInsightsAsync`) strictly once.
   - Mutex sets and database state guards prevent repetitive background API calls.

### 3.2 Bucket Insights (`L3`) Milestone Triggering Contract
- Level 3 Bucket Insights evaluate **on key milestone transitions (25%, 50%, 75%, and 100%)**, as well as upon manual finalisation or deadline expiration:
  - **25% Milestone**: Analyzes baseline velocity, early commitment adherence, and initial habits.
  - **50% Milestone**: Evaluates halfway perseverance and recommends pacing adjustments.
  - **75% Milestone**: Delivers home-stretch logistics and final-stretch acceleration coaching.
  - **100% Completion**: Evaluates complete transformation, overall peer comparison, and final reward tier.
- In-memory mutex locks and milestone significance guards ensure that each milestone is evaluated seamlessly without duplicate processing.
- Standardized fallback failure insights are attached automatically if a bucket is finalised as `missed` without consuming LLM tokens.


