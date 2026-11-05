# Mentorship & Supervised Analytics — Notifications & Features

This document provides the complete specification of all features provided by the **Mentorship & Accountability Partner** module and the exact registry of all notifications, channels, and trigger conditions.

---

## 1. Module Features

The Mentorship module (branded as **Mentoring & Accountability**) is Time Chart's supervision, coaching, and peer accountability engine. It allows students, athletes, employees, and individuals to securely share granular productivity analytics with teachers, coaches, managers, parents, or accountability partners. Built with privacy-first data masking, customizable screen access, real-time kudos/encouragement, and automatic expiration passes.

### 1.1 Mentoring Command Hub (`MentoringHubScreen`)
- **Dual-Perspective Tab Architecture**:
  - `My Mentees`: For mentors, coaches, and parents managing students and supervisees.
  - `My Mentors`: For mentees reviewing who has authorized access to their productivity data.
- **Top Supervisory Stats Bar**:
  - Active Mentees count badge.
  - Active Mentors count badge.
  - Pending Incoming Requests count pill.
  - Pending Outgoing Requests count pill.
- **Quick Action Speed Dial**:
  - `Share My Analytics`: Proactively invite a mentor to monitor your progress.
  - `Request Mentee Access`: Request access to inspect a student's analytics.

### 1.2 Two-Way Connection Initiation
- **Share Access Composer (`ShareAccessBottomSheet`)**:
  - Search community users by username, email, or display name.
  - Select relationship role (Teacher, Coach, Parent, Accountability Partner).
  - Choose specific screens to grant (e.g., Today's Agenda, Streaks, Progress).
  - Set granular permission toggles (mask task details, hide mood, show points).
  - Choose duration window (1 Day, 7 Days, 30 Days, 6 Months, or Always).
- **Request Access Composer (`RequestAccessBottomSheet`)**:
  - Coaches or supervisors request viewing privileges from a user.
  - Attach custom coaching introduction message explaining the purpose of monitoring.

### 1.3 Granular Screen & Data Permission System
- **Screen Selector Sheet (`ScreenSelectorBottomSheet`)**:
  - Multi-select whitelist for authorized screens:
    - `Dashboard`: High-level summary and global score.
    - `Today`: Real-time daily focus agenda and clock.
    - `Active Items`: In-progress tasks and goals.
    - `Progress History`: 30-day historical timeline.
    - `Category Stats`: Domain distribution across Work, Study, Health.
    - `Streaks`: Habit consistency calendars and break logs.
    - `Mood & Reflections`: Emotional wellbeing history.
    - `Rewards`: Earned achievement badges.
    - `Weekly History`: 12-week sprint trend lines.
    - `Recent Activity`: 15-day activity audit trail.
- **Data Field Masking (`MenteePermissionsBottomSheet`)**:
  - `Show Points`: Overall score and daily points earned.
  - `Show Streak`: Current and longest streaks.
  - `Show Rank`: Global leaderboard position.
  - `Show Tasks`: Day Task titles and statuses.
  - `Show Task Details`: Sub-tasks, constructive feedback notes, and photos.
  - `Show Goals`: Long-term goal milestones.
  - `Show Goal Details`: Sensitive target metrics and financial/career objectives.
  - `Show Mood`: 1–10 emotional rating scale.
  - `Show Diary`: Journal entries (**strictly disabled by default** for personal privacy).
  - `Show Rewards`: Badge showcase.
  - `Show Progress`: Completion percentages.

### 1.4 Connection Duration & Expiration Management
- **Duration Presets (`DurationSelectorBottomSheet`)**:
  - `One-Time Pass`: 24-hour access window from mentor's first view.
  - `1 Day`: 24-hour fixed access pass.
  - `7 Days`: 1-week focus sprint pass.
  - `30 Days`: 1-month coaching cycle.
  - `6 Months`: Semester or long-term training contract.
  - `Always`: Permanent continuous access until explicitly revoked.
- **Duration Extension (`ExtendDurationBottomSheet`)**:
  - Mentee can extend an active or expiring pass with one tap without recreating the connection.

### 1.5 Relationship Categorization (`RelationshipSelectorBottomSheet`)
Tailors coaching terminology and privacy presets based on context:
- 👨‍🏫 **Teacher & Student**: Academic focus, hides mood/diary, emphasizes task completion and attendance.
- 👨‍👩‍👧 **Parent & Child**: Family accountability, balance between study, chores, and rest.
- 👔 **Boss & Employee**: Professional sprint tracking, milestone deliverables, and work focus.
- 🏋️ **Coach & Athlete**: Physical fitness, habit streaks, daily discipline, and nutrition/sleep logging.
- 🤝 **Accountability Partner**: Peer-to-peer mutual progress review with reciprocal transparency.
- ⚙️ **Custom Relationship**: User-defined relationship labels.

### 1.6 Request Review & Approval Workflow
- **Incoming Requests Hub (`IncomingRequestsScreen`)**:
  - Review all connection requests from coaches or peers.
  - Displays requester avatar, role, requested duration, and personal message.
  - **Accept with Modifications (`AcceptRequestBottomSheet`)**: Mentee can adjust granted screens and revoke sensitive permissions before tapping Accept.
  - One-tap Reject action with optional decline note.
- **Outgoing Requests Hub (`OutgoingRequestsScreen`)**:
  - Track pending requests sent to others with cancel/withdraw options.

### 1.7 My Mentees Management Suite (`MyMenteesScreen`)
- **Mentee Profile Cards (`MenteeCard`)**:
  - Mentee avatar, username, relationship badge, and current active streak.
  - Last Active indicator (e.g., "Active 15m ago", "Inactive for 3 days").
  - Quick action buttons: **Inspect Dashboard**, **Send Encouragement**, **View Connection Settings**.
- **Bulk Operations (`BulkActionsBottomSheet`)**:
  - Send group encouragement message to all active mentees simultaneously.
  - Filter mentees by activity status (Active Today, Inactive > 3 Days, At-Risk Streaks).

### 1.8 My Mentors Management Suite (`MyMentorsScreen`)
- **Supervisory Status Cards**:
  - Displays mentor identity, active status pill (🟢 Active, 🟡 Paused, 🔴 Expiring Soon), and days remaining.
- **Instant Control Actions**:
  - **Pause Access**: Temporarily freeze mentor's viewing rights during vacations or personal time.
  - **Resume Access**: Unpause viewing without altering duration.
  - **Revoke Connection**: Permanently terminate connection and delete access permissions.

### 1.9 Live Mentee Dashboard Inspector (`ViewMenteeScreen`)
- **Authorized Dashboard View**:
  - Renders the mentee's actual performance dashboard filtered through their granted permission matrix.
  - Unauthorized sections display clean privacy lock banners (*"Access to this section is private"*).
- **Live vs Snapshot Toggle**:
  - Switch between real-time data streaming or review the last cached historical snapshot.
- **Direct Coaching Header**:
  - Persistent floating bar with quick-action button to send real-time encouragement.

### 1.10 Real-Time Encouragement & Kudos Engine (`SendEncouragementScreen`)
- **7 Preset Quick Kudos**:
  - ✋ **High Five!**: Celebration of consistent effort.
  - 👏 **Keep it Up!**: Mid-session momentum boost.
  - 🔥 **On Fire!**: High daily points achievement.
  - ⭐ **Superstar!**: Exceptional milestone completion.
  - 💪 **Stay Strong!**: Motivation during difficult sprints.
  - ❤️ **Proud of You!**: Empathetic mentorship support.
  - 🏆 **Champion!**: Challenge victory or milestone completion.
- **Custom Coach Advice Notes**:
  - Freeform multi-line text input for tailored guidance, study advice, or schedule adjustments.
  - Dispatches instant high-priority push notification (`mentorship_encouragement`).

### 1.11 Audit Telemetry & Privacy Alerts
- **View Access Audit**:
  - Logs `view_count`, `last_viewed_at`, and `last_viewed_screen` on every mentor inspection.
- **Mentor View Alert**:
  - If enabled by the mentee (`notify_owner_on_view`), the app dispatches an alert: *"Coach Sarah just reviewed your Today Focus schedule."*

### 1.12 Subscription Limits & Monetization Guards
- **Active Connection Quotas**:
  - Free Starter: Up to 2 active/pending connections.
  - Pro Tier: Up to 5 connections.
  - Ultimate Tier: Up to 10 connections.
  - VIP / Creator VIP: Unlimited connections.
- **Capacity Paywall Alert**:
  - Displays upgrade prompt with Sachet Pass or Pro subscription when attempting to add connections beyond tier quota.

### 1.13 Offline Support & State Synchronization
- **PowerSync SQLite Engine**:
  - Active mentee rosters, mentor permissions, and connection metadata sync locally for instant offline loading.
- **Optimistic State Toggles**:
  - Pausing, extending, or approving connections updates the UI immediately.

---

## 2. Notifications & Trigger Conditions

### 2.1 Notification Channel Configuration

#### A. Mentorship Alerts Channel
- **Channel ID**: `mentorship_alerts`
- **Channel Name**: `Mentorship & Supervision`
- **Channel Description**: Notifications for connection requests, approvals, rejections, and access expirations.
- **Importance**: `Importance.high`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_mentorship_notification`
- **Large Icon**: `@drawable/brand_logo`

#### B. Encouragement & Coaching Channel
- **Channel ID**: `encouragement_alerts`
- **Channel Name**: `Mentor Kudos & Encouragement`
- **Channel Description**: Real-time notifications when a mentor sends praise, reactions, or coaching advice.
- **Importance**: `Importance.max`
- **Priority**: `Priority.high`
- **Sound**: `kudos_chime`
- **Icon**: `@drawable/ic_kudos_notification`

---

### 2.2 Notification Registry & Exact Conditions

| Notification Type | Trigger Event / Source | Target Screen | Preconditions & Trigger Logic | Invalidation / Dismissal Condition |
| :--- | :--- | :--- | :--- | :--- |
| `mentorship_request` | Row inserted into `mentorship_connections` (`request_status = 'pending'`) | `incoming_requests` (`IncomingRequestsScreen`) | 1. Requester creates connection request or share offer.<br>2. Recipient is target user (`owner_id` or `mentor_id`).<br>3. Recipient has mentorship notifications enabled. | Cleared upon approving, rejecting, or request cancellation. |
| `mentorship_response` | Connection transitions to `approved` or `rejected` | `mentoring_hub` (`MentoringHubScreen`) | 1. Target user responds to pending request.<br>2. Dispatched to original request initiator.<br>3. Informs user of approval or rejection. | Dismissed on tap. |
| `mentorship_encouragement` | Mentor invokes `send_mentorship_encouragement` | `view_mentee` / `dashboard` | 1. Mentor submits kudos emoji or coaching note.<br>2. Dispatched immediately to mentee device with celebration chime.<br>3. Cooldown: Max once per 60 seconds per connection. | Dismissed on tap or viewing encouragement sheet. |
| `mentee_milestone` | Mentee completes milestone or achieves streak record | `my_mentees` (`MyMenteesScreen`) | 1. Mentee finishes major sprint, long goal phase, or 30+ day streak.<br>2. Mentor has `notify_mentor_on_update = true`.<br>3. Nudges mentor to send praise. | Dismissed on tap. |
| `expiry_warning` | Scheduled cron worker 24 hours before `expires_at` | `mentoring_hub` | 1. Connection has `duration != 'always'`.<br>2. `expires_at` is between 23h and 24h in the future.<br>3. Informs both parties that access is ending tomorrow. | Cleared when connection is extended or expires. |
| `expired` | Scheduled cron worker transitions connection to `expired` | `mentoring_hub` | 1. `NOW() >= expires_at` and previous status was `active`.<br>2. Mentorship access officially terminated. | Dismissed on tap. |

---

### 2.3 Unified Notification Content & Format

All Mentorship notifications follow unified rendering via `NotificationContentBuilder` and Nova voice TTS:
- **Title Format**:
  - Requests & Responses: `👥 Mentorship · {ActorName}`
  - Encouragement: `🌟 Kudos from {MentorName}!`
  - Expiration: `⏰ Mentorship Access Expiring`
- **Body & Copy Rules**:
  - `mentorship_request` (Request Access): `"{ActorName} requested access to view your productivity analytics as your {Relationship}."`
  - `mentorship_request` (Share Offer): `"{ActorName} offered to share their productivity performance with you."`
  - `mentorship_response` (Approved): `"{ActorName} approved your mentorship connection! You can now view their progress."`
  - `mentorship_response` (Rejected): `"{ActorName} declined your mentorship connection request."`
  - `mentorship_encouragement`: `"{MentorName} sent you {EmojiKudos}: \"{CoachMessage}\""`
  - `mentee_milestone`: `"Your student {MenteeName} just completed a major milestone! Tap to send congratulations."`
  - `expiry_warning`: `"Your mentorship connection with {PartnerName} expires in 24 hours. Tap to extend access."`
  - `expired`: `"Mentorship access with {PartnerName} has expired."`
- **Data Payload**:
  - Always includes `connection_id`, `screen` (`"incoming_requests"`, `"my_mentees"`, `"mentoring_hub"`, `"view_mentee"`), `sender_id`, `relationship_type`, and `target_id` for instant routing to the review, management, or inspection stage.

