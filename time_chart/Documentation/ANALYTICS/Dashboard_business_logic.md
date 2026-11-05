# 📊 Performance Dashboard & Analytics — Business Logic & Database Specification

A complete backend and system specification covering **Status Calculations & Aggregations**, **Points Formulas & Reward Tiers**, **Original JSON Schemas**, **Database Architecture (SQL DDL)**, **RPC Stored Procedures**, **Triggers**, **Row Level Security (RLS)**, **Indexes**, and **Offline PowerSync Rules** for the Time Chart Dashboard & Performance Analytics ecosystem.

---

## 🧭 1. Status Calculation & Aggregation Logic

### A. Dedicated 10-Column Data Architecture
The `public.performance_analytics` table implements a denormalized, high-performance JSONB storage model that serves the complete user dashboard in a **single database read** without real-time multi-table JOINs:

| Column Name | Type | Coverage & Purpose |
| :--- | :--- | :--- |
| **`overview`** | `JSONB` | Global header summary, total points, global rank, overall completion rates, and module-specific all-time aggregates (`daily_tasks_stats`, `weekly_tasks_stats`, `long_goals_stats`, `bucket_list_stats`). |
| **`today`** | `JSONB` | Real-time agenda for current calendar date: scheduled day tasks, weekly milestones due today, active bucket checklists, today's diary entry status, points earned today, and day star rating. |
| **`active_items`** | `JSONB` | Filtered portfolio containing **strictly in-progress** items (`status = 'inProgress'`). Excludes completed, failed, or cancelled tasks across all 4 modules. |
| **`progress_history`** | `JSONB` | Consolidated 30-day daily historical timeline: points earned, tasks completed, completion rates, best day, worst day, and trend direction (`rising`, `stable`, `falling`). |
| **`weekly_history`** | `JSONB` | 12-week rolling sprint history: week-over-week growth percentage, average weekly points, best week, worst week, and weekly performance arrays. |
| **`category_stats`** | `JSONB` | Productivity domain breakdown across Work, Health, Study, Finance, Personal, etc., with point distributions and percentage shares. |
| **`rewards`** | `JSONB` | All-time reward points, highest tier achieved, tier counts across all 8 tiers (`nova`, `radiant`, `prism`, `crystal`, `blaze`, `ember`, `flame`, `spark`), and full unlocked rewards history. |
| **`mood`** | `JSONB` | Psychological tracking sourced from `diary_entries`: 1–10 mood rating scale, 7-day and 30-day rolling averages, dominant mood emoji, and mood frequency histograms. |
| **`streaks`** | `JSONB` | Current streak, longest all-time streak, next milestone target, streak-at-risk detection (hours until break), 30-day consistency calendar, and 90-day break history. |
| **`recent_activity`** | `JSONB` | Unified chronological audit trail of the user's last 15 days of activity across Day Tasks, Weekly Tasks, Goals, Buckets, and Diary entries. |

### B. Global Points Formula & Scoring Engine
Points are aggregated from source modules into `overview.summary.total_points`:
$$\text{Total Points} = \text{Daily Task Points} + \text{Weekly Task Points} + \text{Long Goal Points} + \text{Bucket Points} + \text{Diary Bonuses} + \text{Streak Multipliers} - \text{Penalties}$$

1. **Daily Tasks**:
   - Priority bonus: High (+15), Medium (+10), Low (+5).
   - Duration bonus: <1h (+5), 1-2h (+10), 2-4h (+20), >4h (+35).
   - Feedback quality: +2 pts/word (up to +100), Photo proof (+10), On-time bonus (+20).
   - Penalties: Overdue (-5 pts/hour late), Missed (-100 flat penalty at midnight), Spam penalty (-50).
2. **Weekly Tasks**:
   - Milestone achievement points (+50 to +250 depending on sprint complexity).
3. **Long Goals**:
   - Strategic milestone increments (+100 to +500 per phase).
4. **Bucket Lists**:
   - Life experience fulfillment (+150 to +1000 per tier).
5. **Diary Entries**:
   - Reflection bonus (+10 per entry) + word count quality bonus.

### C. Streak Calculation & Risk Window Logic
* **Active Day Criteria**: A day is marked as active if the user completed at least 1 focus session, task, or verified diary entry before 23:59:59 local time.
* **Streak Increment**: If active today and yesterday was active $\rightarrow \text{current\_streak} = \text{yesterday\_streak} + 1$.
* **Streak at Risk (`streaks.risk.is_at_risk`)**:
  - Automatically activates at **7:00 PM local time** if zero activity has been logged for today.
  - Computes `hours_until_break = EXTRACT(HOUR FROM (midnight - NOW()))`.
  - Triggers push notification `dashboard_streak_warning`.
* **Streak Break**: If midnight passes with 0 activity, streak is officially reset to 0, logged into `streaks.history.breaks_in_last_90_days`, and dispatches `dashboard_streak_lost` at 7:00 AM next morning.

### D. Global Rank Computation
* Backed by high-speed index `idx_pa_total_points_fast` on `(overview->'summary'->>'total_points')::bigint DESC`.
* Re-evaluated periodically or on major milestone completions.
* Milestone events (`entered_top_100`, `rank_1`, `top_10`, `improved_10`) dispatch dedicated `leaderboard_top_100` alerts.

---

## 🏆 2. Gamified Rewards & Tier Hierarchy

Rewards are automatically awarded when point thresholds and consistency milestones are met:

| Tier Name | Badge / Icon | Point Requirement / Unlock Condition | Accolade Category |
| :--- | :---: | :--- | :--- |
| **Nova** | 🌟 | `50,000+ Points` or 365-Day Legendary Streak | Legendary Master |
| **Radiant** | ✨ | `25,000+ Points` or 180-Day Streak | Grandmaster Focus |
| **Prism** | 💎 | `15,000+ Points` or 90-Day Streak | Diamond Elite |
| **Crystal** | 🔮 | `10,000+ Points` or 60-Day Streak | Master Achiever |
| **Blaze** | 🔥 | `5,000+ Points` or 30-Day Streak | High Performer |
| **Ember** | ⚡ | `2,500+ Points` or 21-Day Habit Milestone | Dedicated Builder |
| **Flame** | 🎯 | `1,000+ Points` or 14-Day Sprint | Consistent Achiever |
| **Spark** | 💡 | `250+ Points` or 3-Day Kickoff Streak | Momentum Starter |

---

## 📦 3. Original Module Reference (JSON Schemas)

### `public.performance_analytics` Database Record
```json
{
  "id": "pa-7b2c3d4e-5f6a-7b8c-9d0e-1f2a3b4c5d6e",
  "user_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "overview": {
    "summary": {
      "global_rank": 14,
      "total_points": 12450,
      "points_today": 185,
      "points_this_week": 840,
      "total_rewards": 18,
      "average_rating": 4.8,
      "average_progress": 86.4,
      "completion_rate_all": 91.2,
      "completion_rate_week": 94.0,
      "completion_rate_today": 100.0,
      "current_streak": 22,
      "longest_streak": 35,
      "best_tier_achieved": "crystal",
      "daily_tasks_points": 6450,
      "weekly_tasks_points": 3200,
      "long_goals_points": 2100,
      "bucket_list_points": 700
    },
    "daily_tasks_stats": {
      "total_day_tasks": 142,
      "day_tasks_completed": 131,
      "day_tasks_not_completed": 11,
      "day_tasks_completion_rate": 92.2,
      "total_day_tasks_progress": 13100,
      "total_day_tasks_points": 6450
    }
  },
  "today": {
    "date": "2026-11-01",
    "day_name": "Sunday",
    "diary_entry": {
      "has_entry": true,
      "mood_label": "Energetic",
      "mood_rating": 9,
      "word_count": 145
    },
    "buckets_entry": [],
    "day_tasks": [
      {
        "task_id": "9c0415ba-198f-48eb-a946-bb8d53448132",
        "task_name": "Morning 10km Run",
        "status": "completed",
        "starting_time": "06:00:00",
        "ending_time": "07:00:00",
        "points_earned": 85
      }
    ],
    "week_tasks_due_today": [],
    "long_goals_due_today": [],
    "summary": {
      "total_scheduled_task": 3,
      "completed": 2,
      "in_progress": 1,
      "not_completed": 0,
      "points_earned": 185,
      "day_rating": 4.9
    }
  },
  "streaks": {
    "current": {
      "days": 22,
      "is_active": true,
      "started_date": "2026-10-10",
      "last_active_date": "2026-11-01"
    },
    "longest": {
      "days": 35,
      "started_date": "2026-06-01",
      "ended_date": "2026-07-06"
    },
    "next_milestone": {
      "target": 30,
      "days_remaining": 8,
      "progress_percent": 73.3
    },
    "risk": {
      "is_at_risk": false,
      "hours_until_break": null
    }
  },
  "mood": {
    "trend": "rising",
    "today_mood": 9,
    "most_common_mood": "Happy",
    "average_mood_last_7_days": 8.4,
    "average_mood_last_30_days": 7.9
  },
  "snapshot_at": "2026-11-01T08:30:00Z",
  "updated_at": "2026-11-01T08:30:00Z"
}
```

---

## 🗄️ 4. Database Architecture & SQL Schema Specifications

### Table: `public.performance_analytics`
```sql
CREATE TABLE IF NOT EXISTS public.performance_analytics (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE UNIQUE,
    overview JSONB NOT NULL DEFAULT '{...}'::jsonb,
    today JSONB NOT NULL DEFAULT '{...}'::jsonb,
    active_items JSONB NOT NULL DEFAULT '{...}'::jsonb,
    progress_history JSONB NOT NULL DEFAULT '{...}'::jsonb,
    weekly_history JSONB NOT NULL DEFAULT '{...}'::jsonb,
    category_stats JSONB NOT NULL DEFAULT '{...}'::jsonb,
    rewards JSONB NOT NULL DEFAULT '{...}'::jsonb,
    mood JSONB NOT NULL DEFAULT '{...}'::jsonb,
    streaks JSONB NOT NULL DEFAULT '{...}'::jsonb,
    recent_activity JSONB NOT NULL DEFAULT '[]'::jsonb,
    last_notified JSONB NOT NULL DEFAULT '{}'::jsonb,
    metadata JSONB DEFAULT '{}'::jsonb,
    snapshot_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

---

## ⚙️ 5. RPC Stored Procedures & Backend Functions

### 1. `public.get_dashboard(p_user_id UUID, p_force_refresh BOOLEAN)`
- Fetches the unified dashboard snapshot for the requested user.
- If `p_force_refresh = TRUE` or `updated_at < NOW() - INTERVAL '6 hours'`, invokes `refresh_performance_analytics` before returning data.
- Enforces security: users can only fetch their own dashboard unless authorized via service role or mentorship contract.

### 2. `public.refresh_performance_analytics(p_user_id UUID)`
- Comprehensive coordinator function:
  1. Computes `calc_total_points(user_id)`.
  2. Runs sub-calculators: `calc_overview`, `calc_today`, `calc_active_items`, `calc_progress_history`, `calc_weekly_history`, `calc_category_stats`, `calc_rewards`, `calc_mood`, `calc_streaks`, `calc_recent_activity`.
  3. Updates all 10 columns atomically in a single SQL transaction.
  4. Cascades updates to active battles (`refresh_battle_stats_for_user`) and mentorship contracts.

### 3. Modular Internal Calculators
- `internal.calc_today(user_id)`: Filters Day Tasks where `task_date = CURRENT_DATE` and attaches scheduled session checkpoints.
- `internal.calc_active_items(user_id)`: Filters items where `status = 'inProgress'` from `day_tasks`, `week_tasks`, `long_goals`, and `bucket_models`.
- `internal.calc_progress_history(user_id)`: Generates a 30-day continuous timeline filling missing dates with 0 points to guarantee consistent charts.
- `internal.calc_streaks(user_id)`: Scans consecutive days with logged activity; computes current/longest streak and milestone distances.
- `internal.calc_mood(user_id)`: Aggregates `diary_entries.mood` (1 to 10 scale) over 7-day and 30-day windows.

### 4. Scheduled Notification Workers (`dashboard_notifications.sql`)
- `internal.handle_reward_notification()`: Fires upon reward count increment.
- `internal.fn_notify_streak_lost()`: 7:00 AM local runner checking broken streaks.
- `internal.fn_notify_no_activity()`: 7 AM, 12 PM, 3 PM, 5 PM reminders if no tasks are scheduled today.
- `internal.fn_notify_streak_warning()`: 7:00 PM evening alert if streak is at risk.
- `internal.fn_notify_monthly_report()`: Monthly 7:00 AM executive report notification.

---

## ⚡ 6. Database Triggers & Automated Background Cascades

| Trigger Name | Source Table | Event | Executed Function | Action Summary |
| :--- | :--- | :--- | :--- | :--- |
| `trg_pa_from_day_tasks` | `day_tasks` | `AFTER INSERT OR UPDATE OR DELETE` | `internal.trigger_refresh_analytics()` | Auto-refreshes performance analytics on task updates. |
| `trg_pa_from_week_tasks` | `week_tasks` | `AFTER INSERT OR UPDATE OR DELETE` | `internal.trigger_refresh_analytics()` | Auto-refreshes performance analytics on weekly goal changes. |
| `trg_pa_from_long_goals` | `long_goals` | `AFTER INSERT OR UPDATE OR DELETE` | `internal.trigger_refresh_analytics()` | Auto-refreshes analytics on long-term goal progress. |
| `trg_pa_from_bucket_models` | `bucket_models` | `AFTER INSERT OR UPDATE OR DELETE` | `internal.trigger_refresh_analytics()` | Auto-refreshes analytics on bucket list achievements. |
| `trg_pa_from_diary_entries`| `diary_entries` | `AFTER INSERT OR UPDATE OR DELETE` | `internal.trigger_refresh_analytics()` | Auto-refreshes mood and reflection analytics. |
| `trg_init_analytics_on_signup` | `user_profiles`| `AFTER INSERT` | `internal.on_user_profile_created_init_analytics()` | Initializes empty analytics row on user registration. |
| `trg_reward_earned` | `performance_analytics` | `AFTER UPDATE OF rewards` | `internal.handle_reward_notification()` | Emits `dashboard_new_reward` alert. |
| `trg_pa_rank_notification` | `performance_analytics` | `AFTER UPDATE OF overview` | `internal.handle_rank_notification()` | Emits `leaderboard_top_100` alert. |

---

## 🛡️ 7. Row-Level Security (RLS) & Access Control Matrix

| Table | Operation | Allowed Actor | Condition / Rule |
| :--- | :--- | :--- | :--- |
| **`performance_analytics`** | `SELECT` | Owner / Mentor / Service Role | `auth.uid() = user_id OR EXISTS (SELECT 1 FROM mentorship_connections WHERE mentor_id = auth.uid() AND student_id = performance_analytics.user_id AND status = 'active')` |
| **`performance_analytics`** | `INSERT` | Self / Service Role | `auth.uid() = user_id` |
| **`performance_analytics`** | `UPDATE` | Self / Service Role | `auth.uid() = user_id` |
| **`performance_analytics`** | `DELETE` | Self / Cascade on user delete | `auth.uid() = user_id` |

---

## 🚀 8. Performance Indexes

* `idx_pa_user_id`: `UNIQUE (user_id)` (fast $O(1)$ dashboard lookup).
* `idx_pa_updated_at`: `(updated_at DESC)` (staleness checks).
* `idx_pa_total_points_fast`: `((overview->'summary'->>'total_points')::bigint DESC)` (instant multi-million user global leaderboard query).

---

## 🔄 9. Offline & Synchronization Architecture (PowerSync)

1. **Client-Side SQLite Cache**:
   - `performance_analytics` is synchronized locally to SQLite via PowerSync.
   - All 10 dashboard sections load instantaneously with 0 network latency.
2. **Background Sync Pull**:
   - PowerSync pulls refreshed snapshots in the background whenever network connection is restored.
3. **Executive PDF Offline Generation**:
   - PDF report compilation (`ExecutiveReportGenerator`) reads purely from local SQLite cache, enabling users to generate official reports even in airplane mode.

