# 🎯 Long Goal Module Specification

A complete guide covering **Status Calculation**, **Points Calculation**, **Original JSON Schema**, and **Formulas** for Long Goals.

---

## 🧭 1. Status Calculation & Lifecycle Logic

There are **3 status types** tracked inside a Long Goal:

1. **Overall Goal Status (`indicators.status`)**: The lifecycle of the entire long-term goal from creation to completion or expiry.
2. **Weekly Log Status (`weekly_info.weeks[i].is_completed` + derived status)**: The completion state of each individual calendar week.
3. **Daily Schedule Day Status (`weekly_info.weeks[i].daily_feedbacks[j].metrics.status`)**: The session status of each individual scheduled working day inside a week.

---

### A. Overall Goal Lifecycle (`indicators.status`)
* **Before `startDate` (More than 7 Days Away)**:
  * When current time is more than 7 days before `startDate` -> **`pending`** *(Goal planned for the future)*.
* **Within 7 Days Before `startDate`**:
  * When current time is within 7 days of `startDate` -> **`upcoming`** *(Preparing to start the long goal)*.
* **Active Goal Window (Between `startDate` and `endDate`)**:
  * Between the goal's `startDate` and `endDate` -> **`in_progress`** *(Active working window)*.
* **Goal Conclusion (At or After `endDate`)**:
  * Evaluated once the goal reaches or passes `endDate`:
    * **`completed`**: Achieved if performance meets either of these:
      * **Full completion of all scheduled days**, OR
      * **Performance targets are met: 80% average progress + 3.5 average rating + 70% of scheduled days completed**.
    * **`missed`**: If completion criteria were not met at `endDate`.

---

### B. Weekly Log Lifecycle (per `weekly_info.weeks[i]`)
Each calendar week inside the long goal has its own completion state:

* **Week Not Yet Started**:
  * Current time is before the week's `start_date` -> Week is **`pending`** / not yet active.
* **Active Week Window (Between `start_date` and `end_date` of the week)**:
  * During the week window -> Week is **`in_progress`** *(Working days are open for feedback)*.
* **Week Ended (`is_completed = true`)**:
  * All scheduled working days in the week had feedback submitted -> Week is marked **`completed`** (`is_completed = true`).
* **Week Ended with Overdue / Missed Days**:
  * The week ended with one or more incomplete scheduled days -> Week is **`incomplete`** (`is_completed = false`, overdue days incur `-10 pts/day` up to `-100 pts` max per day; missed days after `endDate` incur `-100 pts`).

---

### C. Daily Working Day Lifecycle (`daily_feedbacks[j].metrics.status`)
Each individual scheduled working day inside a week follows the same lifecycle:

* **Pre-Session**:
  * More than 1 hour before `startingTime` -> **`pending`** *(Scheduled session in the future)*.
  * Within 1 hour before `startingTime` -> **`upcoming`** *(Preparing to start daily session)*.
* **Active Working Session**:
  * Between `startingTime` and `endingTime` -> Strictly **`inProgress`** *(Active daily working session)*.
* **Session End (Overdue Window Open Until Goal `endDate`)**:
  * If feedback is logged before or at `endingTime` -> **`completed`** *(On-time `+20` bonus awarded)*.
  * If no feedback was logged by `endingTime` while the goal is still within its overall `[startDate, endDate]` window -> **`overdue`** *(Incurs `-10 pts` per day overdue: Day 1 = `-10`, Day 2 = `-20`, Day 3 = `-30`, ..., capped at a maximum of **`-100 pts` per daily feedback**, while late feedback remains open until goal `endDate`)*.
  * If late feedback is submitted while `overdue` -> Day transitions to **`completed`** *(Earns quality points for the submission, no on-time bonus, retains the accumulated overdue penalty up to `-100 pts` max)*.
  * After goal `endDate` passes without any feedback submitted -> **`missed`** *(Earns `0` pts, incurs `-100 pts` missed day penalty per original plan)*.
* ⚠️ **LONG GOALS ALLOW OVERDUE**: Unlike Weekly Tasks, Long Goal daily sessions remain in **`overdue`** (`-10 pts/day overdue`, max **`-100 pts`**) with late feedback enabled until the goal's overall `endDate` closes.
* **Rest Days**: Any calendar day outside the selected `working_days` evaluates to **`restDay`**.

---

### D. Summary Tables

#### Table 1: Overall Long Goal Status (`indicators.status`)
| Condition / Time Window | Status | Description |
| :--- | :--- | :--- |
| More than 7 days before `startDate` | `pending` | Goal planned for the future |
| Within 7 days before `startDate` | `upcoming` | Preparing to start |
| Between `startDate` and `endDate` | `in_progress` | Active working window |
| At or after `endDate` with full completion (or 80% average progress + 3.5 average rating + 70% of scheduled days completed) | `completed` | Goal successfully achieved |
| At or after `endDate` without meeting completion criteria | `missed` | Goal missed / incomplete |

#### Table 2: Weekly Log Status (per `weekly_info.weeks[i]`)
| Condition | `is_completed` | Description |
| :--- | :--- | :--- |
| Week has not started yet | `false` | Week is pending / not yet active |
| Week is currently in progress | `false` | Working days open for feedback |
| All scheduled days in the week submitted feedback | `true` | Week fully completed |
| Week ended with one or more overdue/missed days | `false` | Week incomplete; `-10 pts/day` overdue (max `-100`), `-100 pts` per missed day |

#### Table 3: Daily Working Day Status (`daily_feedbacks[j].metrics.status`)
| Condition / Time Window | Status | Description |
| :--- | :--- | :--- |
| Calendar day is not in `working_days` | `restDay` | Scheduled rest day |
| Before `startingTime` (more than 1 hour) | `pending` | Scheduled session in the future |
| Within 1 hour before `startingTime` | `upcoming` | Preparing to start daily session |
| Between `startingTime` and `endingTime` | `inProgress` | Active daily working session |
| Past `endingTime` without feedback (while goal `[startDate, endDate]` is still active) | `overdue` | `-10 pts/day overdue` (`-10, -20, ...`, max `-100 pts`); late feedback remains open until goal `endDate` |
| Feedback submitted on time (or late during `overdue`) | `completed` | Successfully completed (`+20` on-time bonus if on time; accumulated `-10/day` penalty up to `-100` retained if late) |
| Goal `endDate` passed with zero feedback submitted | `missed` | Missed session (`0` pts earned, `-100 pts` original max daily penalty) |



---

## 🏆 2. Points & Scoring Calculation

Points operate on the complete **3-Level Hierarchy**:

```
🔹 Level 1: Daily Schedule Day
    Day Net Points = Day Points Earned - Day Penalties

🔹 Level 2: Weekly Log
    Weekly Net Points = Weekly Points Earned - Weekly Penalties

🔹 Level 3: Overall Goal
    Overall Net Points = Total Points Earned - Total Penalties
```

### A. Base Duration Points (Awarded on Completion)
Base quality points scale with total planned duration (`endDate - startDate`). These points reward users for committing to and successfully finishing ambitious, long-term roadmaps:

| Goal Duration Tier | Planned Calendar Duration | Approximate Weeks | Base Quality Points | Example Goal Scope |
| :--- | :--- | :--- | :--- | :--- |
| **Under 1 Month** | Less than 30 days (`1 – 29 days`) | `1 – 4 weeks` | `500 quality points` | Short Multi-Week Sprint *(e.g. 21-day habit challenge, fitness boot camp)* |
| **1 to 3 Months** | 30 to 90 days (`30 – 90 days`) | `4 – 13 weeks` | `1,000 quality points` | Quarterly Target *(e.g. beginner coding course, reading 6 books)* |
| **3 to 6 Months** | 91 to 180 days (`91 – 180 days`) | `13 – 26 weeks` | `2,500 quality points` | Mid-Term Roadmap *(e.g. professional certification, half-marathon prep)* |
| **6 to 12 Months** | 181 to 365 days (`181 – 365 days`) | `26 – 52 weeks` | `5,000 quality points` | Annual Major Goal *(e.g. building an app MVP, fluency in language)* |
| **Over 1 Year (Multi-Year)** | Greater than 365 days (`366+ days`) | `52+ weeks` | `10,000 quality points` | Multi-Year Mastery *(e.g. university degree, launching a business)* |

> 💡 **Award Rules**:
> * Base points are awarded upon reaching **`completed`** status at `endDate`.
> * Base points are adjusted by your **Execution Performance Multiplier** (Section B below) based on your attendance, average progress, and average rating.

### B. Execution Performance Multiplier
The base quality points are adjusted by your execution performance across all scheduled days:
* **Plain Formula**:
  `Performance Ratio = (50% × Completion Rate) + (30% × Average Progress) + (20% × Average Rating / 5)`
* **Adjusted Base Points**:
  `Adjusted Base Points = Base Points × Performance Ratio` (rounded to nearest whole number)
* **Concrete Example**:
  * If a 6-month goal has 5,000 base points, 100% completion rate (1.0), 90% average progress (0.90), and 4.5 average rating (0.90):
    * `Performance Ratio = (0.50 × 1.0) + (0.30 × 0.90) + (0.20 × 0.90) = 0.50 + 0.27 + 0.18 = 0.95 (95%)`
    * `Adjusted Base Points = 5,000 × 0.95 = 4,750 points`.

### C. Quality Points Per Scheduled Day (Added to each day's `dayPointsEarned`)
* Verified Comment: `+5 pts`
* Thoughtful Writing: `+2 pts/word` (up to `+100 pts`)
* Photo Proof: `+10 pts/photo`
* On-Time Bonus: `+20 pts`

### D. The 8 Gamified Reward Tiers
As accumulated points increase, the goal unlocks higher gamified tiers:
1. **Spark**: `0 – 250 pts`
2. **Flame**: `251 – 750 pts`
3. **Flare**: `751 – 1,500 pts`
4. **Blaze**: `1,501 – 3,000 pts`
5. **Inferno**: `3,001 – 5,000 pts`
6. **Supernova**: `5,001 – 8,000 pts`
7. **Hypernova**: `8,001 – 12,000 pts`
8. **Nova Legend**: `12,001+ pts`

### E. Penalties
* **Overdue Scheduled Day Penalty**: `-10 pts` per day overdue once its daily `endingTime` passes without feedback while the goal is still within its `[startDate, endDate]` window (`Day 1 = -10`, `Day 2 = -20`, ..., capped at a **maximum of `-100 pts` per daily feedback**). Submitting late feedback converts the day to `completed` and earns quality points, while retaining that accumulated overdue penalty (max `-100`).
* **Missed Scheduled Day Penalty**: `-100 pts` (maximum daily feedback penalty per original plan) per unfulfilled scheduled day once the goal's `endDate` expires without feedback (`overdue` -> `missed`).
* **Missed Goal Penalty**: `-100 pts` if the goal expires past `endDate` without meeting completion criteria (adds on top of day penalties; earned points from completed days are never wiped).

---

## 📦 3. Original Module Reference (JSON Format)

Below is the complete database and API representation of a Long Goal (`long_goals` table in SQLite/Supabase):

```json
{
  "id": "7f8b91a2-4c5e-49b8-a123-9f87d65c4321",
  "user_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "category_id": "a9fe298f-d70a-4ac6-b4ba-a51022b00f4e",
  "category_type": "Career & Growth",
  "sub_types": "Certification",
  "title": "🎓 Master Flutter & System Architecture",
  "description": {
    "brief": "Study 2 hours every scheduled day to achieve professional cloud & mobile architecture certification.",
    "detailed": "Comprehensive 6-month roadmap covering clean architecture, state management patterns, SQLite synchronization, CI/CD pipelines, and high-performance rendering.",
    "media_url": "https://supabase.your-project.co/storage/v1/object/public/long-goal-media/architecture_banner.jpg"
  },
  "timeline": {
    "is_unspecified": false,
    "working_days": [
      "Monday",
      "Tuesday",
      "Wednesday",
      "Thursday",
      "Friday"
    ],
    "hours_per_day": 2,
    "start_date": "2026-01-01",
    "end_date": "2026-06-30",
    "daily_time_slot": {
      "start_time": "19:00:00",
      "end_time": "21:00:00"
    },
    "total_weeks": 26,
    "total_days": 130,
    "timezone": "UTC"
  },
  "indicators": {
    "status": "in_progress",
    "priority": "high",
    "difficulty": "expert",
    "visibility": "public",
    "current_streak": 14,
    "best_streak": 21
  },
  "weekly_info": {
    "current_week": "Week 11",
    "total_weeks": 26,
    "weeks": [
      {
        "week_id": "wk-1",
        "week_number": 1,
        "start_date": "2026-01-01",
        "end_date": "2026-01-07",
        "is_completed": true,
        "metrics": {
          "progress": 100,
          "points_earned": 420,
          "penalty_points": 0,
          "net_points": 420,
          "rating": 4.8,
          "completed_days": 5,
          "total_scheduled_days": 5,
          "missed_days": 0,
          "streak_days": 5,
          "consistency_percentage": 100
        },
        "weekly_insights": {
          "strengths": [
            "Consistent deep-work blocks",
            "High verification quality with code snippets"
          ],
          "areas_for_improvement": [],
          "performance_score": 96,
          "recommendations": [
            "Maintain current 2-hour daily evening cadence"
          ]
        },
        "weekly_plan": {
          "planned_milestone": "Foundations of reactive stream programming",
          "focus_areas": [
            "Dart Streams",
            "Async generators",
            "Broadcast streams"
          ],
          "target_sessions": 5
        }
      }
    ]
  },
  "metadata": {
    "overall_stats": {
      "total_progress": 82,
      "average_rating": 4.6,
      "total_points_earned": 3250,
      "total_penalty_points": 0,
      "net_total_points": 3250,
      "total_completed_days": 65,
      "total_scheduled_days": 78,
      "completion_rate": 83.3,
      "reward_tier": "Inferno",
      "reward_package": {
        "earned": true,
        "tag_name": "Inferno Architect",
        "reward_display_name": "Elite System Architect",
        "tier": "inferno",
        "tier_level": 5,
        "primary_color": 4294917632
      },
      "task_stack": 1
    },
    "task_insights": {
      "strengths": [
        "Unbroken daily attendance during weekday sprints",
        "High quality architectural documentation"
      ],
      "areas_for_improvement": [
        "Review weekend mock test results"
      ],
      "performance_score": 91,
      "recommendations": [
        "Continue steady momentum toward Supernova tier"
      ]
    },
    "achievements": [
      {
        "type": "halfway_hero",
        "title": "Halfway Master",
        "bonus_points": 250,
        "icon": "🏅",
        "earned_at": "2026-03-15",
        "reason": "Completed over 50% of 6-month scheduled curriculum"
      }
    ]
  },
  "feedback": {
    "weekly_logs": [
      {
        "week_number": 1,
        "start_date": "2026-01-01",
        "end_date": "2026-01-07",
        "weekly_points_earned": 420,
        "daily_feedbacks": [
          {
            "date": "2026-01-02",
            "day_of_week": "Friday",
            "day_net_points": 85,
            "is_completed": true,
            "feedback_count": 1,
            "content": {
              "text": "Deep dived into state management streams and offline-first SQLite sync.",
              "media_urls": [
                {
                  "type": "image",
                  "url": "https://supabase.your-project.co/storage/v1/object/public/long-goal-media/arch_diagram_w1.jpg"
                }
              ],
              "key_learnings": [
                "Streams architecture",
                "PowerSync sync patterns"
              ],
              "challenges_faced": [
                "Handling conflict resolution during local rollback"
              ]
            },
            "metrics": {
              "progress": 100,
              "points_earned": 85,
              "penalty_points": 0,
              "net_points": 85,
              "rating": 4.8,
              "time_spent_hours": 2.0,
              "is_complete": true,
              "status": "completed"
            },
            "day_insights": {
              "engagement_level": "very_high",
              "energy_level": "optimal",
              "focus_score": 95
            }
          }
        ]
      }
    ],
    "total_entries": 65,
    "average_quality_score": 84.5
  },
  "social_info": {
    "is_posted": true,
    "visibility": "public",
    "post_id": "feed-998877",
    "likes_count": 28,
    "comments_count": 5,
    "shares_count": 2,
    "posted_at": "2026-01-02T18:00:00.000Z",
    "post_insights": {
      "engagement_rate": "6.5%",
      "reach": 320,
      "audience_sentiment": "enthusiastic",
      "top_comments": [
        {
          "user": "Elena R.",
          "text": "The stream architecture diagram is super clean!",
          "timestamp": "2026-01-02T19:15:00.000Z"
        }
      ]
    }
  },
  "share_info": {
    "is_shared": false,
    "share_type": "private",
    "share_link": null,
    "share_count": 0,
    "last_shared_at": null,
    "share_analytics": {
      "views": 0,
      "unique_viewers": 0,
      "click_through_rate": "0%",
      "shared_by_others": 0,
      "shares_per_recipient": 0.0,
      "shared_with_users": []
    },
    "is_visible_to_public": true
  },
  "created_at": "2026-01-01T00:00:00.000Z",
  "updated_at": "2026-03-15T12:00:00.000Z"
}
```

---

## 📐 4. Complete Calculation Rules (Plain Human Language)

### Rule 1: Level 1 — Daily Schedule Day Net Points
Points earned during individual daily sessions that make up the long-term goal:

* **Plain Formula**:
  `Day Net Points = (Points Earned on that Day) - (Day Penalties)`
* **Points from Daily Session**:
  * **Verified Comment**: +5 points for each verified comment.
  * **Photo Proof**: +10 points for each photo or screenshot attached.
  * **Word Bonus**: +2 points for every word written (up to 50 words, maximum +100 points).
  * **On-Time Bonus**: +20 points if submitted before or at scheduled ending time.
* **Concrete Example**:
  * 1 verified comment (5 pts) + 1 photo (10 pts) + 20 words (40 pts) + on-time (20 pts) = **75 Points Earned**.
* **Overdue / Missed Day Rule**:
  * **Overdue Day** *(past daily `endingTime` while goal `[startDate, endDate]` is active)*: Incurs **-10 pts per day overdue**, capped at a **maximum of -100 penalty points per daily feedback** (`Day 1 = -10`, `Day 2 = -20`, `Day 3 = -30`, ..., `Day 10+ = -100`). Submitting late feedback during the overdue window turns status to `completed` and earns comment/word/media points (no `+20` on-time bonus), retaining the accumulated overdue penalty (max `-100`).
  * **Missed Day** *(goal `endDate` passed with zero feedback)*: Earns 0 points, incurs **-100 penalty points** per original plan (`Day Net Points = -100`).

---

### Rule 2: Level 2 — Weekly Log Net Points
Rolls up all scheduled days within each calendar week of the goal:

* **Weekly Points Earned**:
  * Sum of all positive points earned on completed days during the week.
  * Example: 3 completed days earning 75 points each = **225 Weekly Points Earned**.
* **Weekly Penalty Points**:
  * `-10 pts/day` overdue (up to `-100 pts` max) for overdue/late-submitted days, and `-100 pts` for each missed scheduled day in that week.
  * Example: 1 missed scheduled day = **-100 Weekly Penalty Points**.
* **Weekly Net Points**:
  * `Weekly Net Points = (Weekly Points Earned) - (Weekly Penalties)`
  * Example: 225 earned - 100 penalty = **125 Weekly Net Points**.

---

### Rule 3: Level 3 — Overall Long Goal Net Points
Combines the base duration reward with all weekly points:

* **Plain Formula**:
  `Overall Net Points = Adjusted Base Points + (Sum of all Weekly Net Points)`
* **Concrete Example**:
  * 4,750 Adjusted Base Points + 2,200 total weekly net points = **6,950 Overall Net Points**.

---

### Rule 4: Performance Quality Multiplier
Adjusts the goal's Base Duration Points according to execution consistency across all scheduled days:

* **Step 1: Calculate the 3 Performance Pillars**:
  * **Completion Weight (50%)**: `(Completed Days / Total Scheduled Days) × 0.50`
  * **Progress Weight (30%)**: `(Average Progress % / 100) × 0.30`
  * **Rating Weight (20%)**: `(Average Star Rating / 5.0) × 0.20`
* **Step 2: Add Together for Performance Ratio**:
  * `Performance Ratio = Completion Weight + Progress Weight + Rating Weight`
* **Step 3: Multiply Base Points**:
  * `Adjusted Base Points = Base Points × Performance Ratio` (rounded to nearest whole number).
* **Concrete Example**:
  * Goal has 5,000 base points.
  * User completed 100% of days (0.50), had 90% average progress (0.27), and 4.5 average rating (0.18).
  * `Performance Ratio = 0.50 + 0.27 + 0.18 = 0.95 (95%)`.
  * `Adjusted Base Points = 5,000 × 0.95 = 4,750 points`.

---

### Rule 5: Goal Completion Window (`startDate` to `endDate`)
* Long goals operate strictly within their planned duration window between `startDate` and `endDate` (just like Weekly Tasks).
* Evaluated once current time reaches or passes `endDate`:
  * If full completion (or 80% average progress + 3.5 average rating + 70% of scheduled days completed) -> **`completed`**.
  * If completion criteria are not met -> **`missed`**.
* There is no 1-year deadline buffer or overdue state past `endDate`.

---

### Rule 6: Full Status Evaluation Summary

#### Overall Goal Status (`indicators.status`)
The overall status of a long goal is determined by the following clear rules:

* **`pending`**: Current time is **more than 7 days before `startDate`** *(Goal scheduled in the future)*.
* **`upcoming`**: Current time is **within 7 days of `startDate`** *(Preparing to start)*.
* **`in_progress`**: Current time is **between `startDate` and `endDate`** *(Active working window)*.
* **`completed`**: Current time is **at or after `endDate`**, and the user achieved:
  * **Full completion of all scheduled days**, OR
  * **80% average progress + 3.5 average rating + 70% of scheduled days completed**.
* **`missed`**: Current time is **at or after `endDate`**, and completion criteria were NOT met *(Goal missed / incomplete)*.

#### Weekly Log Status (per week in `weekly_info.weeks`)
* **Pending / Not Started**: Current date is before the week's `start_date`.
* **In Progress**: Current date is within the week's window.
* **`completed`** (`is_completed = true`): All scheduled working days in the week had feedback submitted.
* **Incomplete** (`is_completed = false`): Week ended with one or more overdue/missed scheduled days (`-10 pts/day` overdue up to `-100` max per day; `-100 pts` per missed day).

#### Daily Working Day Status (`daily_feedbacks[j].metrics.status`)
* **`restDay`**: Calendar day is not in the scheduled `working_days` list.
* **`pending`**: More than 1 hour before the day's `startingTime`.
* **`upcoming`**: Within 1 hour before the day's `startingTime`.
* **`inProgress`**: Currently between `startingTime` and `endingTime` *(Active session)*.
* **`overdue`**: Past `endingTime` while the goal `[startDate, endDate]` is still active — incurs `-10 pts` per day overdue (`-10, -20, ...`, max `-100 pts` per day), and late feedback stays open until goal `endDate`.
* **`completed`**: Daily session completed *(Points awarded; triggers single-run AI evaluation & Day Insights; late completions retain accumulated overdue penalty up to `-100`)*.
* **`missed`**: Goal `endDate` passed with zero feedback submitted *(Earns `0` pts, incurs `-100` missed day penalty per original plan; failure insights attached once)*.

---

## 🤖 5. Single-Run AI Verification & Insight Execution Architecture

### Rule 7: Single-Run Daily Scheduled Session AI Verification
* **Active Working Session (Intermediate Slots)**:
  * When a user logs feedback during their scheduled working session (e.g., at 20-minute checkpoint intervals before `dailyTimeSlot.endTime`), the day task status remains **`inProgress`** and `isComplete` remains **`false`**.
  * **AI verification (`verifyDailyProgress`) and Day Insights (`generateDayInsights`) DO NOT RUN** during intermediate checkpoints. Deterministic local progress points are tallied instantly without token latency or redundant background jobs.
* **Terminal Session Conclusion (`completed`, `missed`, `failed`)**:
  * AI verification and Day Insights execute **EXACTLY ONCE** only when the scheduled day task reaches a terminal state:
    1. **Completed**: When the scheduled slot time concludes (`now.isAfter(endTime)` / `feedbackDate.isAfter(endTime)`) or when the user explicitly triggers **"Complete Day Session"**.
    2. **Missed / Failed**: When the daily session window lapses without completion (`reconcileMissedDays`).
  * **Strict Execution Guard**:
    * Guarded in database & memory by checking `entry.dayInsights != null` and active concurrency locks.
    * Once a day's insights are populated, neither `_runAsyncDailyVerification` nor `_generateDayInsightsIfNeeded` will ever re-trigger for that day.

### Rule 8: End-of-Week Weekly Insights (`weeklyInsights`)
* **Trigger Timing**:
  * Weekly Insights execute **strictly at the end of the week**:
    1. When the user completes their Sunday weekly review (`markWeekComplete`).
    2. Automatically when the calendar week concludes (`now.isAfter(week.endDate 23:59:59)` evaluated via `reconcileMissedDays`).
* **Strict Execution Guard**:
  * Guarded by `targetWeek.weeklyInsights == null` and week completion status (`isCompleted == true || isPastEnd`).
  * Never runs during mid-week active working days.

### Rule 9: End-of-Week Goal Insights (`goalInsights`)
* **Trigger Timing**:
  * Strategic Goal Insights (`generateGoalInsights` / `_refreshGoalInsights`) run and update **strictly at the end of each completed week**.
  * Called upon `markWeekComplete` and whenever `reconcileMissedDays` detects ended weeks needing finalization.
* **Purpose**:
  * Consolidates multi-week pacing, cognitive friction patterns, habit adherence trends, peer comparisons, and predictive completion timelines across all finalized weeks.

---

## 📍 10. Live Location & Geographic Goal Anchoring

Long Goals support high-level geographical anchoring via `Description.location` (`TaskLocationModel`):
* **Target Destination & Relocation**: Anchor multi-month and multi-year life goals to target cities or regions (e.g. *"Relocate to Zurich, Switzerland"*, *"Run the Boston Marathon"*, *"Open Tokyo studio"*).
* **Life Footprint Progression**: Visualizes multi-year life chapters and milestones chronologically on a world map.



