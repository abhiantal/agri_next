# ⚔️ Competition & Battle Challenges — Business Logic & Database Specification

A complete backend and system specification covering **Status Calculations & Lifecycles**, **Quotas & Subscription Billing Guards**, **Original JSON Schemas**, **Database Architecture (SQL DDL)**, **RPC Stored Procedures**, **Triggers**, **Row Level Security (RLS)**, **Indexes**, and **Synchronization Architecture** for the Time Chart Competition & Battle Arena module.

---

## 🧭 1. Status Calculation & Lifecycle Logic

### A. Battle Challenge States
Managed via `public.battle_challenges.status`:
1. **`active`**:
   - The battle is ongoing.
   - Enforces unique constraint: strictly **one active battle created per user** (`idx_bc_one_active_per_user`).
   - Dynamically tracks participant score snapshots from `performance_analytics.overview`.
   - Re-evaluates rankings automatically whenever any participant completes tasks, logs feedback, or earns points.
2. **`completed`**:
   - Battle reached its scheduled deadline (`ends_at`).
   - Trigger worker `internal.fn_notify_competition_outcomes()` executes at 7:00 PM local time on `ends_at`.
   - Emits final outcome events (`competition_won` or `competition_lost`) and permanently locks the competition state.
3. **`cancelled`**:
   - Creator manually abandoned or removed the challenge.
   - Frees up user active competition quota slot without deleting historical analytics.

### B. Participant Slots & Slot Architecture
The Battle system uses a dedicated 6-participant slot model (Owner + up to 5 Competitors):
* **Owner Slot (`user_id`, `user_stats`)**: The challenge initiator (Slot `0`).
* **Competitor 1 (`member1_id`, `member1_stats`)**: Competitor slot 1.
* **Competitor 2 (`member2_id`, `member2_stats`)**: Competitor slot 2.
* **Competitor 3 (`member3_id`, `member3_stats`)**: Competitor slot 3.
* **Competitor 4 (`member4_id`, `member4_stats`)**: Competitor slot 4.
* **Competitor 5 (`member5_id`, `member5_stats`)**: Competitor slot 5.

### C. Ranking Calculation Engine (`internal._update_competition_ranks`)
* **Execution Trigger**: Executes on every competitor addition/removal and every performance analytics update.
* **Algorithm**:
  1. Scans non-null stats slots across `['user', 'member1', 'member2', 'member3', 'member4', 'member5']`.
  2. Extracts total points: `COALESCE(slot_stats->'overview'->'summary'->>'total_points', '0')::bigint`.
  3. Sorts participants in descending order (`points DESC`).
  4. Assigns 1-based integer ranks (`1, 2, 3...`) into `slot_stats.profile.competition_rank`.
* **Rank Drop Detection**:
  - The trigger `trg_notify_competition_rank_changed` tracks if `new_rank > old_rank`.
  - Instantly queues a real-time `competition_going_to_lose` alert to motivate the user.

### D. Automated Stats Snapshot Refresh (`internal.refresh_battle_stats_for_user`)
* Prevents data staleness without expensive multi-table JOINs on client queries.
* Whenever a user completes a Day Task, Weekly Milestone, or Goal, `public.performance_analytics` is updated.
* Trigger `trg_battle_stats_refresh` fires `AFTER UPDATE ON public.performance_analytics`.
* It calls `refresh_battle_stats_for_user(user_id)`, which:
  1. Locates all active battles where the user is either owner or an invited member.
  2. Rebuilds the snapshot via `internal.calc_battle_member_stats(...)`.
  3. Triggers `_update_competition_ranks(battle_id)`.

---

## 💳 2. Quotas, Limits & Monetization Business Logic

Enforced via `package/helpers_functions/subscription_helpers_sql/analytics/competition_billing.sql` and `public.toggle_battle_competitor`:

### A. Active Competitions Quotas
Enforced via trigger `trg_guard_battle_challenge_billing` on `public.battle_challenges`:
| Subscription Tier | Allowed Active Competitions | Limit Exceeded Action |
| :--- | :--- | :--- |
| **Free Starter** | `1 active competition` | Blocked: `Free Starter tier is limited to 1 active competition at a time. Upgrade to Pro for up to 3 competitions or Ultimate for unlimited.` |
| **Pro Tier** | `3 active competitions` | Blocked: `Pro tier is limited to 3 active competitions at a time. Upgrade to Ultimate for unlimited competitions.` |
| **Ultimate / VIP** | `Unlimited` | Unlimited active competitions permitted |

*Note: Competitions with status `completed` or `cancelled` do not consume active quota slots.*

### B. Competitor Slot Limits per Battle
Enforced via `public.toggle_battle_competitor`:
| Creator Tier | Max Active Competitors | Participant Structure | Limit Exceeded Action |
| :--- | :--- | :--- | :--- |
| **Free Starter** | `1 competitor` | `1v1 Battle` (Owner vs 1 Opponent) | Error: `Free tier is limited to 1 competitor (1-on-1 battle). Upgrade to Pro for up to 2 competitors or Ultimate for up to 5 competitors.` |
| **Pro Tier** | `2 competitors` | `1v2 Battle` (Owner + 2 Opponents = 3 Total) | Error: `Pro tier is limited to 2 competitors (3 participants total). Upgrade to Ultimate or Creator VIP for up to 5 competitors.` |
| **Ultimate / VIP** | `5 competitors` | `Group Battle Arena` (Owner + 5 Opponents = 6 Total) | Error: `Competition is full (maximum 5 competitors + owner reached).` |

---

## 📦 3. Original Module Reference (JSON Schemas)

### A. `BattleChallenge` Database Representation
```json
{
  "id": "b8a1c2d3-e4f5-6a7b-8c9d-0e1f2a3b4c5d",
  "user_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "title": "⚡ 30-Day Productivity Sprint",
  "description": "Daily deep work and fitness milestone accountability battle.",
  "status": "active",
  "starts_at": "2026-11-01T00:00:00Z",
  "ends_at": "2026-11-30T23:59:59Z",
  "member1_id": "91a2b3c4-d5e6-7f8a-9b0c-1d2e3f4a5b6c",
  "member2_id": "e4b6d8a1-7c23-4e89-912f-5a1e8c9d2f34",
  "member3_id": null,
  "member4_id": null,
  "member5_id": null,
  "user_stats": {
    "profile": {
      "id": "809442fe-2575-485a-8e10-73c0aa71b204",
      "username": "abhikumar",
      "display_name": "Abhi Kumar",
      "profile_url": "https://storage.timechart.app/avatars/abhi.png",
      "global_rank": 14,
      "competition_rank": 1,
      "is_owner": true,
      "joined_at": "2026-11-01T00:00:00Z"
    },
    "overview": {
      "summary": {
        "total_points": 3450,
        "global_rank": 14,
        "completion_rate": 92.5,
        "current_streak": 18,
        "longest_streak": 25,
        "total_rewards": 42
      },
      "tasks": {
        "daily_completed": 45,
        "daily_total": 48,
        "weekly_completed": 8,
        "weekly_total": 8
      },
      "goals": {
        "active": 3,
        "completed": 2,
        "progress_percentage": 78.4
      },
      "buckets": {
        "completed": 4,
        "total": 10
      },
      "diary": {
        "entries_count": 28,
        "mood_average": 4.6,
        "last_mood": "🔥"
      }
    }
  },
  "member1_stats": {
    "profile": {
      "id": "91a2b3c4-d5e6-7f8a-9b0c-1d2e3f4a5b6c",
      "username": "rohansharma",
      "display_name": "Rohan Sharma",
      "profile_url": "https://storage.timechart.app/avatars/rohan.png",
      "global_rank": 28,
      "competition_rank": 2,
      "is_owner": false,
      "joined_at": "2026-11-01T02:30:00Z"
    },
    "overview": {
      "summary": {
        "total_points": 3120,
        "global_rank": 28,
        "completion_rate": 88.0,
        "current_streak": 12,
        "longest_streak": 20,
        "total_rewards": 35
      }
    }
  },
  "metadata": {
    "last_no_opponents_notified_date": null,
    "last_empty_slots_notified_date": null,
    "outcome_7pm_notified": false
  },
  "created_at": "2026-11-01T00:00:00Z",
  "updated_at": "2026-11-01T08:30:00Z"
}
```

---

## 🗄️ 4. Database Architecture & SQL Schema Specifications

### Table: `public.battle_challenges`
```sql
CREATE TABLE IF NOT EXISTS public.battle_challenges (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    title TEXT NOT NULL DEFAULT 'Battle Challenge',
    description TEXT,
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'completed', 'cancelled')),
    starts_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ends_at TIMESTAMPTZ,
    
    -- Participant Slots
    member1_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member2_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member3_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member4_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    member5_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,

    -- Snapshots (Trigger-Maintained)
    user_stats JSONB,
    member1_stats JSONB,
    member2_stats JSONB,
    member3_stats JSONB,
    member4_stats JSONB,
    member5_stats JSONB,

    metadata JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

---

## ⚙️ 5. RPC Stored Procedures & Backend Functions

### 1. `public.toggle_battle_competitor(p_target_id UUID)`
- **Behavior**: Atomic invite and removal toggle.
- **Workflow**:
  1. Resolves `p_target_id` (supports passing either `user_profiles.id` or `auth.users.id`).
  2. Ensures caller is not trying to compete with self (`user_id != target_id`).
  3. Finds or automatically creates an active battle for the caller.
  4. Checks if target is already in a slot (`member1` to `member5`). If found, removes the competitor and zeroes out their snapshot.
  5. If target is new, verifies creator's subscription tier limits (Free: 1, Pro: 2, Ultimate: 5).
  6. Places target into the first available empty slot and computes snapshot via `internal.calc_battle_member_stats`.
  7. Runs `internal._update_competition_ranks` to synchronize ranks immediately.

### 2. `public.get_battle(p_battle_id UUID)`
- **Behavior**: Secure fetch procedure returning full battle JSON.
- **Security**: Verifies caller is either owner or an active member of the challenge (`auth.uid() IN (user_id, member1_id, member2_id, member3_id, member4_id, member5_id)`).

### 3. `internal.calc_battle_member_stats(...)`
- **Behavior**: Compiles a participant snapshot combining `user_profiles` (avatar, display name, handle) and `performance_analytics.overview` (total points, streak, task/goal breakdown).

### 4. `internal._update_competition_ranks(p_battle_id UUID)`
- **Behavior**: Sorts participants in descending order based on total points and updates `profile.competition_rank` across all member JSONB columns.

### 5. `internal.refresh_battle_stats_for_user(p_user_id UUID)`
- **Behavior**: Finds all active battles containing `p_user_id` and updates their snapshots with the latest points from `performance_analytics`.

### 6. Scheduled Notification Workers
- `internal.fn_notify_competition_no_opponents()`: Scans battles at 7:00 PM local time with 0 competitors and nudges creator.
- `internal.fn_notify_competition_empty_slots()`: Scans battles at 7:00 PM local time for Ultimate/VIP users with unfilled slots (< 5).
- `internal.fn_notify_competition_outcomes()`: Scans battles at 7:00 PM local time on `ends_at`, marks battle as `completed`, and emits `competition_won` or `competition_lost`.

---

## ⚡ 6. Database Triggers & Automated Background Cascades

| Trigger Name | Source Table | Event | Executed Function | Action Summary |
| :--- | :--- | :--- | :--- | :--- |
| `trg_guard_battle_challenge_billing` | `battle_challenges` | `BEFORE INSERT OR UPDATE` | `internal.fn_guard_battle_challenge_billing()` | Enforces active challenge quotas (Free 1, Pro 3, Ultimate unlimited). |
| `trg_battle_updated_at` | `battle_challenges` | `BEFORE INSERT OR UPDATE` | `public.trigger_battle_updated_at()` | Sets `updated_at = NOW()`. |
| `trg_battle_stats_refresh` | `performance_analytics`| `AFTER UPDATE OF overview` | `internal.trigger_battle_stats_refresh()` | Auto-refreshes competitor snapshots when productivity stats change. |
| `trg_notify_competition_added` | `battle_challenges` | `AFTER UPDATE` | `internal.trg_notify_competition_added()` | Dispatches `competition_added_as_member` notification. |
| `trg_notify_competition_rank_changed` | `battle_challenges`| `AFTER UPDATE` | `internal.trg_notify_competition_rank_changed()`| Dispatches real-time `competition_going_to_lose` alert on rank drops. |

---

## 🛡️ 7. Row-Level Security (RLS) & Access Control Matrix

| Table | Operation | Allowed Actor | Condition / Rule |
| :--- | :--- | :--- | :--- |
| **`battle_challenges`** | `SELECT` | All Participants | `auth.uid() = user_id OR auth.uid() IN (member1_id, member2_id, member3_id, member4_id, member5_id)` |
| **`battle_challenges`** | `INSERT` | Creator | `auth.uid() = user_id` (subject to billing quota trigger) |
| **`battle_challenges`** | `UPDATE` | Creator | `auth.uid() = user_id` |
| **`battle_challenges`** | `DELETE` | Creator | `auth.uid() = user_id` |

---

## 🚀 8. Performance Indexes

* `idx_bc_one_active_per_user`: `UNIQUE (user_id) WHERE status = 'active'` (ensures single active challenge per creator).
* `idx_bc_user`: `(user_id)`
* `idx_bc_status`: `(status)`

---

## 🔄 9. Synchronization & Realtime Architecture

1. **Reactive Stream Subscription**:
   - Flutter frontend subscribes to active battles via `BattleChallengeRepository.watchBattlesForUser(userId)` using Supabase Realtime channel stream.
2. **Zero-Latency Optimistic State**:
   - `BattleChallengeProvider` maintains in-memory competitor maps, allowing instant UI reordering when points increase before server round-trips.
3. **Biometric Security Vaulting**:
   - Module access is protected via `SecurityService().isModuleUnlocked('battle')` requiring PIN/Biometrics if locked by user settings.

