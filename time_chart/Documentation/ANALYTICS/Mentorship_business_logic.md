# 👥 Mentorship & Supervised Analytics — Business Logic & Database Specification

A complete backend and system specification covering **Status Calculations & Connection Lifecycles**, **Granular Permissions & Screen Masking**, **Quotas & Subscription Billing Guards**, **Original JSON Schemas**, **Database Architecture (SQL DDL)**, **RPC Stored Procedures**, **Triggers**, **Row Level Security (RLS)**, **Indexes**, and **Offline PowerSync Rules** for the Time Chart Mentorship & Accountability Partner ecosystem.

---

## 🧭 1. Status Calculation & Connection Lifecycle Logic

### A. Two-Way Connection Initiation Architecture
Mentorship connections are created in `public.mentorship_connections` via two distinct flows:
1. **`request_access` (Mentor-Initiated)**:
   - A coach, teacher, parent, or supervisor sends a request to a mentee asking for permission to monitor their productivity analytics.
   - Creator is `mentor_id`, target is `owner_id`.
   - Mentee reviews request on `IncomingRequestsScreen` and configures granted screens before approving.
2. **`offer_share` (Mentee-Initiated)**:
   - A user proactively shares their productivity performance with a coach, accountability partner, or parent.
   - Creator is `owner_id`, recipient is `mentor_id`.
   - The mentee pre-authorizes specific screens and duration upon creation.

### B. Connection Request Lifecycles
* **`pending`**:
  - Initial state upon connection creation.
  - Generates a push notification (`mentorship_request`) to the recipient.
  - Awaits approval or rejection. Consumes an active connection slot under quota guards.
* **`approved`**:
  - Target accepted the request via `public.approve_mentorship`.
  - Sets `responded_at = NOW()`, `starts_at = NOW()`, and calculates `expires_at` based on duration.
  - Sets `access_status = 'active'`.
* **`rejected`**:
  - Target declined the request via `public.reject_mentorship`.
  - Sets `request_status = 'rejected'`, `access_status = 'inactive'`, and records optional rejection feedback.
* **`cancelled`**:
  - Initiator withdrew the pending request before response.
* **`expired`**:
  - Pending request was not responded to before expiration window (default: 14 days).

### C. Access Status Lifecycle (`access_status`)
* **`active`**:
  - Mentor has active, authorized visibility into mentee's permitted screens.
  - Grants read access to `performance_analytics` via RLS policy `pa_select_mentors`.
* **`paused`**:
  - Mentee temporarily suspended mentor's viewing privileges via `public.toggle_mentorship_pause`.
  - Maintains connection metadata and permissions intact without terminating the relationship.
* **`expired`**:
  - Automatically set by `internal.check_mentorship_expirations()` when `NOW() > expires_at`.
  - Revokes read access and dispatches `expired` notification.
* **`revoked`**:
  - Mentee permanently severed access via `public.revoke_mentorship`.

### D. Duration Calculation & Expiry Engine
Supported duration presets defined in `mentorship_valid_duration`:
* **`one_time`**: Single-session pass (expires 24 hours after first mentor view).
* **`1_day`**: Expires exactly `starts_at + INTERVAL '1 day'`.
* **`7_days`**: Expires `starts_at + INTERVAL '7 days'`.
* **`30_days`**: Expires `starts_at + INTERVAL '30 days'`.
* **`6_months`**: Expires `starts_at + INTERVAL '6 months'`.
* **`always`**: Permanent access (`expires_at = NULL`), active until explicitly revoked or paused.
* **Extension**: Mentee can extend access anytime via `public.extend_mentorship(connection_id, new_duration)`.

### E. Granular Screen & Data Masking Logic (`internal.can_mentor_view_screen`)
Access control operates on two layers:
1. **Screen-Level Whitelist (`allowed_screens` JSONB Array)**:
   - Must contain `'all'` or the specific screen key:
     `["dashboard", "today", "active_items", "progress_history", "category_stats", "streaks", "mood", "rewards", "weekly_history", "recent_activity"]`.
2. **Field-Level Data Masking (`permissions` JSONB Object)**:
   - Evaluated by the UI and API layer before rendering data:
     - `show_points`: Overall points totals.
     - `show_streak`: Habit streak counters.
     - `show_rank`: Global and competition ranks.
     - `show_tasks`: Day task names and completion status.
     - `show_task_details`: Sub-steps, feedback logs, and attached photos.
     - `show_goals`: Milestone titles.
     - `show_goal_details`: Sensitive milestone targets and financial/career descriptions.
     - `show_mood`: Emotional mood rating (1–10) and mood history.
     - `show_diary`: Personal journal entries (strictly disabled by default for privacy).
     - `show_rewards`: Earned badge tiers.
     - `show_progress`: Overall progress percentages.

### F. View Audit & Accountability Telemetry
* Every time a mentor inspects a mentee's screen, the app calls `public.log_mentorship_view(p_connection_id, p_screen)`.
* Increments `view_count`, sets `last_viewed_at = NOW()`, and records `last_viewed_screen`.
* If `notify_owner_on_view = TRUE`, sends an instant push notification informing the mentee that their mentor just reviewed their progress.

### G. Encouragement & Coaching Engine
* Mentors can send kudos and guidance via `public.send_mentorship_encouragement(...)`.
* Tracks `last_encouragement_at`, `last_encouragement_type`, and `last_encouragement_message`.
* Increments `encouragement_count` and triggers `mentorship_encouragement` push notification.

---

## 💳 2. Quotas, Limits & Monetization Business Logic

Enforced via `package/helpers_functions/subscription_helpers_sql/analytics/mentorship_billing.sql`:

### Mentorship Connection Limits
Enforced via trigger `trg_guard_mentorship_billing` on `public.mentorship_connections`:
| Subscription Tier | Max Active / Pending Connections | Limit Exceeded Action |
| :--- | :--- | :--- |
| **Free Starter** | `2 connections` | Blocked: `Free Starter accounts allow up to 2 mentorship connections. Upgrade to Pro for up to 5, Ultimate for 10, or VIP for unlimited.` |
| **Pro Tier** | `5 connections` | Blocked: `Your Pro plan allows up to 5 mentorship connections. Upgrade to Ultimate for up to 10 or VIP for unlimited mentorship.` |
| **Ultimate Tier** | `10 connections` | Blocked: `Your Ultimate plan allows up to 10 mentorship connections. Upgrade to VIP for unlimited mentorship.` |
| **VIP / Creator VIP** | `Unlimited` | Unlimited mentorship connections permitted |

*Note: Connections in states `rejected`, `cancelled`, `revoked`, or `expired` do not consume active connection slots.*

---

## 📦 3. Original Module Reference (JSON Schemas)

### `public.mentorship_connections` Database Record
```json
{
  "id": "mc-7a8b9c0d-1e2f-3a4b-5c6d-7e8f9a0b1c2d",
  "owner_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "mentor_id": "91a2b3c4-d5e6-7f8a-9b0c-1d2e3f4a5b6c",
  "request_type": "request_access",
  "request_status": "approved",
  "request_message": "Hi Abhi, I'd like to monitor your daily study schedule for our upcoming sprint.",
  "response_message": "Approved! Looking forward to your feedback.",
  "requested_at": "2026-11-01T08:00:00Z",
  "responded_at": "2026-11-01T08:15:00Z",
  "relationship_type": "teacher_student",
  "relationship_label": "CS Professor",
  "allowed_screens": [
    "dashboard",
    "today",
    "active_items",
    "progress_history",
    "streaks",
    "rewards"
  ],
  "permissions": {
    "show_points": true,
    "show_streak": true,
    "show_rank": true,
    "show_tasks": true,
    "show_task_details": true,
    "show_goals": true,
    "show_goal_details": false,
    "show_mood": false,
    "show_diary": false,
    "show_rewards": true,
    "show_progress": true
  },
  "duration": "30_days",
  "starts_at": "2026-11-01T08:15:00Z",
  "expires_at": "2026-12-01T08:15:00Z",
  "access_status": "active",
  "is_live_enabled": true,
  "view_count": 14,
  "last_viewed_at": "2026-11-01T09:30:00Z",
  "last_viewed_screen": "today",
  "notify_owner_on_view": true,
  "notify_mentor_on_update": true,
  "notify_mentor_on_inactive": true,
  "inactive_threshold_days": 3,
  "last_encouragement_at": "2026-11-01T09:32:00Z",
  "last_encouragement_type": "fire",
  "last_encouragement_message": "Fantastic pace on your morning tasks! Keep the momentum.",
  "encouragement_count": 5,
  "created_at": "2026-11-01T08:00:00Z",
  "updated_at": "2026-11-01T09:32:00Z"
}
```

---

## 🗄️ 4. Database Architecture & SQL Schema Specifications

### Table: `public.mentorship_connections`
```sql
CREATE TABLE IF NOT EXISTS public.mentorship_connections (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    mentor_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    request_type TEXT NOT NULL DEFAULT 'request_access' CHECK (request_type IN ('request_access', 'offer_share')),
    request_status TEXT NOT NULL DEFAULT 'pending' CHECK (request_status IN ('pending', 'approved', 'rejected', 'cancelled', 'expired')),
    request_message TEXT,
    response_message TEXT,
    requested_at TIMESTAMPTZ DEFAULT NOW(),
    responded_at TIMESTAMPTZ,
    relationship_type TEXT NOT NULL DEFAULT 'custom' CHECK (relationship_type IN (
        'teacher_student', 'parent_child', 'boss_employee', 'coach_athlete', 'accountability_partner', 'custom'
    )),
    relationship_label TEXT,
    allowed_screens JSONB NOT NULL DEFAULT '["all"]'::jsonb,
    permissions JSONB NOT NULL DEFAULT '{
        "show_points": true, "show_streak": true, "show_rank": true,
        "show_tasks": false, "show_task_details": false, "show_goals": false,
        "show_goal_details": false, "show_mood": false, "show_diary": false,
        "show_rewards": true, "show_progress": true
    }'::jsonb,
    duration TEXT NOT NULL DEFAULT '7_days' CHECK (duration IN (
        'one_time', '1_day', '7_days', '30_days', '6_months', 'always'
    )),
    starts_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ,
    access_status TEXT NOT NULL DEFAULT 'inactive' CHECK (access_status IN (
        'inactive', 'active', 'paused', 'expired', 'revoked'
    )),
    is_live_enabled BOOLEAN DEFAULT TRUE,
    view_count INT DEFAULT 0,
    last_viewed_at TIMESTAMPTZ,
    last_viewed_screen TEXT,
    cached_snapshot JSONB DEFAULT '{}'::jsonb,
    snapshot_captured_at TIMESTAMPTZ,
    notify_owner_on_view BOOLEAN DEFAULT FALSE,
    notify_mentor_on_update BOOLEAN DEFAULT TRUE,
    notify_mentor_on_inactive BOOLEAN DEFAULT TRUE,
    inactive_threshold_days INT DEFAULT 3,
    last_encouragement_at TIMESTAMPTZ,
    last_encouragement_type TEXT,
    last_encouragement_message TEXT,
    encouragement_count INT DEFAULT 0,
    last_notified JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    CONSTRAINT mentorship_unique_pair UNIQUE (owner_id, mentor_id),
    CONSTRAINT mentorship_no_self CHECK (owner_id != mentor_id)
);
```

---

## ⚙️ 5. RPC Stored Procedures & Backend Functions

### 1. `public.approve_mentorship(...)`
- Approves pending request or share offer.
- Calculates `starts_at = NOW()` and `expires_at` based on duration.
- Updates allowed screens and permissions if customized by mentee during approval.
- Sets `access_status = 'active'`.

### 2. `public.reject_mentorship(...)`
- Rejects pending request with optional message; sets `access_status = 'inactive'`.

### 3. `public.revoke_mentorship(p_connection_id UUID)`
- Mentee permanently terminates active access; sets `access_status = 'revoked'`.

### 4. `public.toggle_mentorship_pause(p_connection_id UUID)`
- Toggles `access_status` between `'active'` and `'paused'`.

### 5. `public.log_mentorship_view(p_connection_id UUID, p_screen TEXT)`
- Logs mentor viewing session, increments counter, updates timestamps, and triggers mentee view notification if enabled.

### 6. `public.extend_mentorship(p_connection_id UUID, p_duration TEXT)`
- Extends active or expired connection with a new duration window.

### 7. `public.send_mentorship_encouragement(...)`
- Sends kudos (emoji tag + coaching message) from mentor to mentee.
- Enforces 60-second cooldown to prevent spam.

### 8. `internal.check_mentorship_expirations()`
- Scheduled background worker checking for connections where `expires_at <= NOW()`.
- Automatically transitions `access_status` to `'expired'` and queues notifications.

### 9. `public.get_mentorship_stats(p_user_id UUID)`
- Returns aggregated counts: active mentees, active mentors, pending incoming requests, and pending outgoing requests.

---

## ⚡ 6. Database Triggers & Automated Background Cascades

| Trigger Name | Source Table | Event | Executed Function | Action Summary |
| :--- | :--- | :--- | :--- | :--- |
| `trg_guard_mentorship_billing` | `mentorship_connections` | `BEFORE INSERT OR UPDATE` | `internal.fn_guard_mentorship_billing()` | Enforces connection quotas (Free 2, Pro 5, Ultimate 10, VIP unlimited). |
| `trg_mentorship_updated_at` | `mentorship_connections` | `BEFORE UPDATE` | `internal.update_mentorship_updated_at()` | Sets `updated_at = NOW()`. |
| `trg_notify_mentorship_request` | `mentorship_connections` | `AFTER INSERT OR UPDATE` | `internal.fn_notify_mentorship_request()` | Dispatches `mentorship_request` push alert. |
| `trg_notify_mentorship_response`| `mentorship_connections` | `AFTER UPDATE` | `internal.fn_notify_mentorship_response()` | Dispatches `mentorship_response` on approval/rejection. |
| `trg_notify_mentorship_encouragement`| `mentorship_connections`| `AFTER UPDATE` | `internal.fn_notify_mentorship_encouragement()`| Dispatches `mentorship_encouragement` when kudos sent. |

---

## 🛡️ 7. Row-Level Security (RLS) & Access Control Matrix

| Table | Operation | Allowed Actor | Condition / Rule |
| :--- | :--- | :--- | :--- |
| **`mentorship_connections`** | `SELECT` | Mentee or Mentor | `auth.uid() = owner_id OR auth.uid() = mentor_id` |
| **`mentorship_connections`** | `INSERT` | Initiator | `auth.uid() = owner_id OR auth.uid() = mentor_id` |
| **`mentorship_connections`** | `UPDATE` | Mentee or Mentor | `auth.uid() = owner_id OR auth.uid() = mentor_id` |
| **`mentorship_connections`** | `DELETE` | Mentee or Mentor | `auth.uid() = owner_id OR auth.uid() = mentor_id` |
| **`performance_analytics`** | `SELECT (Mentors)` | Active Mentors | `EXISTS (SELECT 1 FROM mentorship_connections WHERE mentor_id = auth.uid() AND owner_id = performance_analytics.user_id AND access_status = 'active')` |

---

## 🚀 8. Performance Indexes

* `idx_mentorship_owner_id`: `(owner_id)`
* `idx_mentorship_mentor_id`: `(mentor_id)`
* `idx_mentorship_access_status`: `(access_status) WHERE access_status = 'active'`
* `idx_mentorship_expires_at`: `(expires_at) WHERE access_status = 'active'`

---

## 🔄 9. Synchronization & Realtime Architecture

1. **PowerSync Client-Side Offline Cache**:
   - Connection records, active mentees, and permission sets sync locally to SQLite via PowerSync.
   - Mentee list and supervisory stats load with zero latency.
2. **Realtime Permission Updates**:
   - Updates made to `allowed_screens` or `permissions` propagate immediately over Supabase Realtime channels, instantly masking restricted sections on the mentor's screen.

