# 🏆 Global Leaderboard — Business Logic & Database Specification

A complete backend and system specification covering **Status Calculations & Ranking Algorithms**, **Multi-Tier Tiebreakers**, **Original JSON Schemas**, **Database Architecture (SQL DDL)**, **RPC Stored Procedures**, **Triggers**, **Row Level Security (RLS)**, **Indexes**, and **Offline PowerSync Rules** for the Time Chart Global Championship Leaderboard.

---

## 🧭 1. Status Calculation & Ranking Logic

### A. Real-Time Ranking Calculation Engine
Global ranks are derived directly from `public.performance_analytics` joined with `public.user_profiles`. The calculation operates on high-speed indexed point fields and executes during daily cron updates, milestone completions, and on-demand dashboard refreshes:

```sql
SELECT
    up.user_id,
    ROW_NUMBER() OVER (
        ORDER BY
            COALESCE((pa.overview->'summary'->>'total_points')::bigint, 0) DESC,
            COALESCE((pa.overview->'summary'->>'completion_rate_all')::numeric, 0) DESC,
            COALESCE((pa.overview->'summary'->>'current_streak')::int, 0) DESC,
            COALESCE((pa.overview->'summary'->>'average_rating')::numeric, 0) DESC,
            CASE (pa.overview->'summary'->>'best_tier_achieved')
                WHEN 'nova'    THEN 8 
                WHEN 'radiant' THEN 7
                WHEN 'prism'   THEN 6 
                WHEN 'crystal' THEN 5
                WHEN 'blaze'   THEN 4 
                WHEN 'ember'   THEN 3
                WHEN 'flame'   THEN 2 
                WHEN 'spark'   THEN 1
                ELSE 0 
            END DESC,
            COALESCE((pa.overview->'summary'->>'average_progress')::numeric, 0) DESC,
            up.created_at ASC
    ) AS user_rank
FROM public.user_profiles up
LEFT JOIN public.performance_analytics pa ON pa.user_id = up.user_id;
```

### B. 7-Tier Tie-Breaking Hierarchy
When two or more users accumulate the exact same point total, the database applies an authoritative 7-tier tie-breaking sequence:
1. **Total Points Earned (`total_points` DESC)**: Primary sort key across all completed modules.
2. **Overall Completion Rate (`completion_rate_all` DESC)**: Rewards users with higher completion accuracy and fewer abandoned tasks.
3. **Current Active Streak (`current_streak` DESC)**: Prioritizes sustained daily momentum.
4. **Average Feedback Rating (`average_rating` DESC)**: Evaluates quality and thoroughness of self-ratings.
5. **Highest Reward Tier Achieved (`best_tier_achieved` DESC)**: Evaluates mastery rank (*Nova > Radiant > Prism > Crystal > Blaze > Ember > Flame > Spark*).
6. **Average Session Progress (`average_progress` DESC)**: Percentage progress units logged during active sessions.
7. **Account Seniority (`up.created_at` ASC)**: Earliest registered account wins the final tiebreaker.

### C. Public Privacy Enforcement & Filtering
* Enforced via Row Level Security (RLS) policy `pa_select_leaderboard`.
* Users who set `user_profiles.is_profile_public = FALSE` are **strictly excluded** from public leaderboard queries.
* Their points still contribute to their personal analytics, but their cards and identities are redacted from public rankings to respect user privacy.

### D. Global Rank Milestone Transitions
Tracked via trigger `internal.handle_rank_notification()` on `performance_analytics`:
* **`entered_top_100`**: User's rank was previously $> 100$ or `NULL`, and transitions to $\le 100$.
* **`rank_1`**: User claims the #1 global crown.
* **`top_10`**: User advances into the elite Top 10 ($2 \le \text{rank} \le 10$).
* **`improved_10`**: User advances by 10 or more places while already inside the Top 100 ($\text{old\_rank} - \text{new\_rank} \ge 10$).
* **Spam Prevention & Cooldown**: A strict 1-hour deduplication window prevents repeated push notifications during rapid point fluctuations. Rank drops (e.g. falling from #2 to #5) never trigger alerts.

---

## 🏆 2. 14-Tier Cosmic Championship Rank Hierarchy

Client-side rank rewards are determined dynamically by `RewardManager.forGlobalRank(rank)`:

| Global Rank | Tier Title | Badge Emoji | Theme Color | Cosmic Accolade Class |
| :--- | :--- | :---: | :---: | :--- |
| **Rank 1** | **Mystic Sentinel** | 🦄 | `#D946EF` (Fuchsia) | Supreme Sovereign Champion |
| **Rank 2** | **Solar Champion** | ☀️ | `#F59E0B` (Amber Gold) | Grand Champion |
| **Rank 3** | **Vanguard Supreme**| 🔱 | `#6366F1` (Indigo) | High Vanguard |
| **Rank 4** | **Ice Icon** | 💠 | `#06B6D4` (Cyan) | Frost Vanguard |
| **Rank 5** | **Godsend Alpha** | 💫 | `#EAB308` (Yellow Gold)| Cosmic Prodigy |
| **Rank 6** | **Amethyst Mystic** | 🔮 | `#9333EA` (Purple) | Mystic Tier |
| **Rank 7** | **Emerald Sage** | 🌿 | `#10B981` (Emerald) | Ancient Sage |
| **Rank 8** | **Sapphire Knight** | 🛡️ | `#2563EB` (Royal Blue) | Blue Knight |
| **Rank 9** | **Crimson Blade** | ⚔️ | `#DC2626` (Crimson) | Elite Striker |
| **Rank 10** | **Obsidian Guard** | 🛡️ | `#1E293B` (Slate Dark) | Iron Pillar |
| **Rank 11–25** | **Legend Unbound** | 🐉 | `#15803D` (Forest Green)| Grand Contender |
| **Rank 26–50** | **Master Tactician**| 🏹 | `#F59E0B` (Amber) | Master Class |
| **Rank 51–100**| **Dragon Vanguard** | 🐲 | `#16A34A` (Green) | Elite Contender |
| **Rank 101+** | **Contender** | ⭐ | `#64748B` (Steel Gray) | Challenger |

---

## 📦 3. Original Module Reference (JSON Schemas)

### `LeaderboardEntry` JSON Representation
```json
{
  "id": "pa-7b2c3d4e-5f6a-7b8c-9d0e-1f2a3b4c5d6e",
  "user_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "username": "abhikumar",
  "display_name": "Abhi Kumar",
  "avatar_url": "https://storage.timechart.app/avatars/abhi.png",
  "organization": "Stanford University",
  "location": "San Francisco, CA",
  "subscription_tier": "vip",
  "global_rank": 1,
  "points_today": 320,
  "total_points": 54200,
  "total_rewards": 48,
  "average_rating": 4.9,
  "current_streak": 85,
  "longest_streak": 85,
  "average_progress": 94,
  "points_this_week": 2450,
  "best_tier_achieved": "nova",
  "completion_rate_all": 96.4,
  "completion_rate_week": 98.0,
  "completion_rate_today": 100.0,
  "daily_tasks_points": 28400,
  "weekly_tasks_points": 14200,
  "long_goals_points": 8600,
  "bucket_list_points": 3000,
  "rank_reward": {
    "tier": "rank1",
    "title": "Mystic Sentinel",
    "badge_url": "assets/badges/mystic_sentinel.png",
    "color_hex": "#D946EF"
  },
  "updated_at": "2026-11-01T08:30:00Z"
}
```

---

## 🗄️ 4. Database Architecture & SQL Schema Specifications

### Leaderboard Source Table: `public.performance_analytics`
```sql
-- Leaderboard relies on performance_analytics.overview->'summary'
CREATE TABLE IF NOT EXISTS public.performance_analytics (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE UNIQUE,
    overview JSONB NOT NULL,
    today JSONB NOT NULL,
    active_items JSONB NOT NULL,
    progress_history JSONB NOT NULL,
    weekly_history JSONB NOT NULL,
    category_stats JSONB NOT NULL,
    rewards JSONB NOT NULL,
    mood JSONB NOT NULL,
    streaks JSONB NOT NULL,
    recent_activity JSONB NOT NULL,
    last_notified JSONB NOT NULL DEFAULT '{}'::jsonb,
    metadata JSONB DEFAULT '{}'::jsonb,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

### High-Speed Leaderboard Index
```sql
-- Enables instantaneous sorting across 1,000,000+ registered users
CREATE INDEX IF NOT EXISTS idx_pa_total_points_fast
    ON public.performance_analytics (
        (COALESCE((overview->'summary'->>'total_points')::bigint, 0)) DESC
    );
```

---

## ⚙️ 5. RPC Stored Procedures & Backend Functions

### 1. `internal.handle_rank_notification()`
- **Trigger**: `AFTER UPDATE ON public.performance_analytics`
- **Function**:
  1. Inspects `NEW.overview->'summary'->>'global_rank'` against `OLD.last_notified->>'rank'`.
  2. Verifies user has active participation (`total_points > 0` and `new_rank <= 100`).
  3. Verifies cooldown: ensures no rank notification sent within the last 1 hour.
  4. Detects milestone category (`entered_top_100`, `rank_1`, `top_10`, `improved_10`).
  5. Inserts payload into `public.notification_queue` with 2-day expiration.
  6. Updates `last_notified->'rank'` and `last_notified->'rank_at'`.

### 2. Leaderboard Query (`UserStatsRepository.getLeaderboard`)
- Queries `performance_analytics` joined with `user_profiles`.
- Sorts by `overview->'summary'->>'total_points' DESC`.
- Paginates in batches of 20 to 50 users.
- Hydrates client models with computed rank rewards.

---

## ⚡ 6. Database Triggers & Automated Background Cascades

| Trigger Name | Source Table | Event | Executed Function | Action Summary |
| :--- | :--- | :--- | :--- | :--- |
| `trg_pa_rank_notification` | `performance_analytics` | `AFTER UPDATE OF overview` | `internal.handle_rank_notification()` | Emits `leaderboard_top_100` notification when rank advances significantly. |
| `trg_battle_stats_refresh` | `performance_analytics` | `AFTER UPDATE OF overview` | `internal.trigger_battle_stats_refresh()` | Propagates updated leaderboard rank to active battle challenges. |

---

## 🛡️ 7. Row-Level Security (RLS) & Access Control Matrix

| Table | Operation | Allowed Actor | Condition / Rule |
| :--- | :--- | :--- | :--- |
| **`performance_analytics`** | `SELECT (Leaderboard)` | Authenticated Users | `EXISTS (SELECT 1 FROM public.user_profiles WHERE user_id = performance_analytics.user_id AND is_profile_public = TRUE)` |
| **`performance_analytics`** | `SELECT (Private)` | Self / Active Mentors | `auth.uid() = user_id OR EXISTS (SELECT 1 FROM mentorship_connections WHERE mentor_id = auth.uid() AND student_id = user_id AND status = 'active')` |

---

## 🚀 8. Performance Indexes

* `idx_pa_total_points_fast`: `((overview->'summary'->>'total_points')::bigint DESC)` (B-Tree index for sub-millisecond leaderboard ordering).
* `idx_pa_user_id`: `UNIQUE (user_id)` (fast lookup for current user rank extraction).
* `idx_user_profiles_public`: `(user_id) WHERE is_profile_public = true` (fast RLS filter).

---

## 🔄 9. Synchronization & Realtime Architecture

1. **PowerSync Client-Side Offline Caching**:
   - Leaderboard entries sync to local SQLite tables via PowerSync.
   - Pinned "My Rank" bar renders instantly offline with stored user points and calculated gap.
2. **Optimistic Rank Recalculation**:
   - `UserStatsProvider` applies optimistic local point increments when tasks are checked off, updating local position before server confirmation.
3. **Bandwidth Optimization**:
   - Only Top 100 entries and immediate neighbor rows (+/- 5 around the current user) are fetched over cellular connections.

