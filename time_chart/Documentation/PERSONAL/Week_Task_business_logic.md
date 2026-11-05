# 📆 Weekly Task Module Specification

A complete guide covering **Status Calculation**, **Points Calculation**, **Original JSON Schema**, and **Formulas** for Weekly Tasks.

---

## 🧭 1. Status Calculation & Lifecycle Logic

Weekly task tracking operates on **two distinct lifecycle dimensions**:
1. **Overall Task Status (`indicators.status`)**: The lifecycle of the entire weekly sprint from creation to completion.
2. **Daily Schedule Day Status (`daily_feedbacks[i].metrics.status`)**: The session status of each individual scheduled working day.

---

### A. Overall Task Lifecycle (`indicators.status`)
* **Before `startDate` (More than 1 Day / 24 hours)**:
  * When current time is more than 1 day before `startDate` -> **`pending`** *(Scheduled weekly sprint in the future)*.
* **Within 1 Day Before `startDate` (24 hours or less)**:
  * When current time is within 24 hours of `startDate` -> **`upcoming`** *(Preparing to start the weekly sprint)*.
* **Active Weekly Sprint Window (Between `startDate` and `endDate`)**:
  * Between the sprint's `startDate` and `endDate` -> Strictly **`inProgress`** *(Active working window)*.
* **Sprint Conclusion (At or After `endDate`)**:
  * Evaluated once the sprint reaches or passes `endDate`:
    * **`completed`**: Achieved if performance meets either of these:
      * **Full completion of all scheduled days**, OR
      * **Performance targets are met: 80% average progress + 3.5 average rating + 70% of scheduled days completed**.
    * **`missed`**: If completion criteria were not met for Medium or Low priority tasks.
    * **`failed`**: If completion criteria were not met for High priority tasks.

---

### B. Daily Working Day Lifecycle (`daily_feedbacks[i].metrics.status`)
* **Daily Session Window**: Strictly between `startingTime` and `endingTime` for each scheduled working day.
* **Pre-Session**:
  * More than 1 hour before session -> **`pending`**
  * Within 1 hour before session -> **`upcoming`**
* **Active Working Session**:
  * Between `startingTime` and `endingTime` -> Strictly **`inProgress`**
* **Session End**:
  * If feedback is logged before or at end time -> **`completed`**
  * If no feedback was logged at end time -> **`missed`** *(Earns 0 points and incurs -100 day penalty)*
* ⚠️ **NO OVERDUE STATE**: Weekly Tasks have **strictly no overdue state**. Sessions close cleanly at `endingTime`.
* **Rest Days**: Any calendar day outside the selected `workingDays` evaluates to **`restDay`**.

---

### C. Summary Tables

#### Table 1: Overall Weekly Task Status (`indicators.status`)
| Condition / Time Window | Status | Description |
| :--- | :--- | :--- |
| More than 1 day before `startDate` | `pending` | Scheduled weekly sprint in the future |
| Within 1 day (24 hours) before `startDate` | `upcoming` | Preparing to start |
| Between `startDate` and `endDate` | `inProgress` | Active working window |
| At or after `endDate` with full completion (or 80% average progress + 3.5 average rating + 70% of scheduled days completed) | `completed` | Weekly sprint successfully achieved |
| At or after `endDate` without meeting completion criteria (Medium/Low Priority) | `missed` | Sprint missed / incomplete |
| At or after `endDate` without meeting completion criteria (High Priority) | `failed` | High-priority sprint failed |

#### Table 2: Daily Schedule Day Status (`daily_feedbacks[i].metrics.status`)
| Condition / Time Window | Status | Description |
| :--- | :--- | :--- |
| Calendar day is not in `workingDays` | `restDay` | Scheduled rest day |
| Before `startingTime` (> 1 hr) | `pending` | Scheduled session in the future |
| Within 1 hr before `startingTime` | `upcoming` | Preparing to start daily session |
| Between `startingTime` and `endingTime` | `inProgress` | Active daily working session |
| At or after `endingTime` with feedback | `completed` | Successfully completed session |
| At or after `endingTime` without feedback | `missed` | Missed session (0 pts, -100 penalty) |

---

## 🏆 2. Points & Scoring Calculation

Points operate on the complete **3-Level Hierarchy**:

```
🔹 Level 1: Daily Schedule Day
    dayNetPoints = dayPointsEarned + dayPenaltyPoints

🔹 Level 2: Weekly Sprint
    weeklyNetPoints = weeklyPointsEarned + weeklyPenaltyPoints

🔹 Level 3: Overall Task
    netPoints = pointsEarned + penaltyPoints
```

### A. One-Time Bonus Points (Added directly to overall `pointsEarned`)
* **Priority Level Points**:
  * High Priority: `+15 points`
  * Medium Priority: `+10 points`
  * Low Priority: `+5 points`
* **Session Duration Bonus** (Daily scheduled focus length):
  * Under 1 Hour: `+5 points`
  * 1 to 2 Hours: `+10 points`
  * 2 to 4 Hours: `+20 points`
  * Over 4 Hours: `+35 points`

### B. Quality Points Per Scheduled Day (Added to each day's `dayPointsEarned`)
Every scheduled day the user works and logs feedback:
* **Verified Feedback Comment**: `+5 points` per verified comment.
* **Thoughtful Writing Bonus**: `+2 points per word` written in feedback (up to 50 words = up to `+100 points`).
* **Photo Proof**: `+10 points` per attached photo/screenshot.
* **On-Time Bonus**: `+20 points` if completed before the day session end time.

### C. Penalties
* **Zero Overdue Drag**: Since there is no overdue state, there are no late hourly overdue penalties.
* **Incomplete Days**: If a user misses a scheduled day, that day earns `0 dayPointsEarned` and incurs `dayPenaltyPoints = -100` (yielding `dayNetPoints = -100` for that missed scheduled day).
* **One-Time Bonus Preservation**: The overall weekly sprint's one-time bonus points (Priority Bonus & Duration Bonus) are **NOT wiped** when a single day is missed (the full zero-bonus wipe rule applies strictly to Day Tasks only).

---

## 📦 3. Original Module Reference (JSON Format)

Below is the complete database and API representation of a Weekly Task (`weekly_tasks` table in SQLite/Supabase):

```json
{
  "id": "e8a93102-3c87-4348-a0c5-5d93e1a6d71b",
  "user_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "category_id": "a9fe298f-d70a-4ac6-b4ba-a51022b00f4e",
  "category_type": "Fitness & Health",
  "sub_types": "Running",
  "about_task": {
    "task_name": "🏃 Weekly 5K Sprint Series",
    "task_description": "Complete four 5K runs every week on Mon, Wed, Fri, and Sat.",
    "media_url": "https://supabase.your-project.co/storage/v1/object/public/week-task-media/run_banner.jpg"
  },
  "indicators": {
    "status": "inProgress",
    "priority": "medium",
    "difficulty": "hard",
    "visibility": "public",
    "current_streak": 3,
    "best_streak": 5
  },
  "timeline": {
    "is_unspecified": false,
    "working_days": [
      "Monday",
      "Wednesday",
      "Friday",
      "Saturday"
    ],
    "hours_per_day": 1,
    "start_date": "2026-10-01",
    "end_date": "2026-10-07",
    "daily_time_slot": {
      "start_time": "06:00:00",
      "end_time": "07:30:00"
    },
    "total_weeks": 1,
    "total_days": 4,
    "timezone": "UTC"
  },
  "weekly_info": {
    "current_week": "Week 1",
    "total_weeks": 1,
    "weeks": [
      {
        "week_id": "w1-e8a93102",
        "week_number": 1,
        "start_date": "2026-10-01",
        "end_date": "2026-10-07",
        "is_completed": false,
        "metrics": {
          "progress": 75,
          "points_earned": 225,
          "penalty_points": 0,
          "net_points": 225,
          "rating": 4.1,
          "completed_days": 3,
          "total_scheduled_days": 4,
          "missed_days": 0,
          "streak_days": 3,
          "consistency_percentage": 75,
          "is_visible_to_public": true
        },
        "weekly_insights": {
          "strengths": [
            "Pacing consistency above target",
            "Morning routine adhered to on scheduled days"
          ],
          "areas_for_improvement": [
            "Saturday hydration and endurance prep"
          ],
          "performance_score": 88,
          "recommendations": [
            "Complete final Saturday 5K to lock in full week completion bonus"
          ]
        }
      }
    ]
  },
  "feedback": {
    "daily_progress_list": {
      "daily_feedbacks": [
        {
          "day_id": "df-2026-10-02",
          "day_of_week": "Wednesday",
          "scheduled_date": "2026-10-02",
          "feedback_count": 1,
          "feedback_timestamps": [
            "2026-10-02T07:15:00.000Z"
          ],
          "content": {
            "feedback_text": "Finished the morning 5k in 26 minutes with strong pacing and steady heart rate.",
            "media_urls": [
              {
                "type": "image",
                "url": "https://supabase.your-project.co/storage/v1/object/public/week-task-media/run_proof_wed.jpg"
              }
            ],
            "key_learnings": [
              "Negative splits worked well on final kilometer"
            ],
            "challenges_faced": [
              "Cold morning breeze during first 1 km"
            ]
          },
          "metrics": {
            "progress": 100,
            "points_earned": 75,
            "penalty_points": 0,
            "penalty_reason": null,
            "net_points": 75,
            "rating": 4.5,
            "time_spent_hours": 1.25,
            "is_complete": true,
            "status": "completed",
            "submission_quality": "strong",
            "is_visible_to_public": true
          },
          "day_insights": {
            "engagement_level": "high",
            "energy_level": "optimal",
            "focus_score": 90
          }
        },
        {
          "day_id": "df-2026-10-04",
          "day_of_week": "Friday",
          "scheduled_date": "2026-10-04",
          "feedback_count": 1,
          "feedback_timestamps": [
            "2026-10-04T07:10:00.000Z"
          ],
          "content": {
            "feedback_text": "Sprint intervals along riverside trail completed smoothly.",
            "media_urls": [
              {
                "type": "image",
                "url": "https://supabase.your-project.co/storage/v1/object/public/week-task-media/run_proof_fri.jpg"
              }
            ],
            "key_learnings": [
              "Cadence improved to 175 spm"
            ],
            "challenges_faced": []
          },
          "metrics": {
            "progress": 100,
            "points_earned": 75,
            "penalty_points": 0,
            "penalty_reason": null,
            "net_points": 75,
            "rating": 4.2,
            "time_spent_hours": 1.0,
            "is_complete": true,
            "status": "completed",
            "submission_quality": "strong",
            "is_visible_to_public": true
          },
          "day_insights": {
            "engagement_level": "high",
            "energy_level": "high",
            "focus_score": 85
          }
        }
      ]
    },
    "total_entries": 2,
    "average_quality_score": 82.0
  },
  "metadata": {
    "progress": 75,
    "points_earned": 235,
    "duration_bonus": 10,
    "penalty_points": 0,
    "net_total_points": 235,
    "rating": 4.1,
    "consistency_score": 85.0,
    "total_scheduled_days": 4,
    "completed_days": 2,
    "missed_days": 0,
    "missed_dates": [],
    "best_day": "Wednesday",
    "worst_day": "",
    "status": "inProgress",
    "reward_package": {
      "earned": true,
      "tag_name": "Flame Runner",
      "reward_display_name": "Sprint Runner",
      "tier": "flame",
      "tier_level": 2,
      "primary_color": 4294936320
    },
    "rewards_summary": {
      "total_rewards_earned": 1,
      "highest_tier_achieved": "Flame",
      "highest_tier_level": 2,
      "total_reward_points": 235,
      "total_achievement_bonus": 20,
      "reward_tiers_unlocked": [
        "Spark",
        "Flame"
      ],
      "last_reward_earned": "2026-10-04"
    },
    "task_insights": {
      "strengths": [
        "Consistent on-time completion across 2 consecutive sessions",
        "Clear photo submissions"
      ],
      "areas_for_improvement": [
        "Log reflections immediately post-run"
      ],
      "performance_score": 86,
      "recommendations": [
        "Maintain current pace to unlock Blaze tier by week end"
      ]
    }
  },
  "social_info": {
    "is_posted": true,
    "visibility": "public",
    "post_id": "post-run-weekly-01",
    "likes_count": 12,
    "comments_count": 3,
    "shares_count": 1,
    "posted_at": "2026-10-04T08:00:00.000Z",
    "post_insights": {
      "engagement_rate": "4.2%",
      "reach": 140,
      "audience_sentiment": "positive",
      "top_comments": [
        {
          "user": "Coach Dave",
          "text": "Solid cadence improvement!",
          "timestamp": "2026-10-04T08:30:00.000Z"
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
  "created_at": "2026-10-01T05:00:00.000Z",
  "updated_at": "2026-10-04T08:00:00.000Z"
}
```

---

## 📐 4. Calculation Rules & Explanations (Human-Readable)

### Rule 1: Level 1 — Daily Schedule Day Net Points
Each scheduled day has its own score based on whether the user completed their session or missed it:

* **Daily Formula**:
  `Day Net Points = (Points Earned on that Day) - (Day Penalties)`

* **When you complete a scheduled session on time**:
  * **Verified Comment**: +5 points for each verified comment.
  * **Photo Proof**: +10 points for each photo or screenshot attached.
  * **Word Bonus**: +2 points for every word written in your reflection (up to 50 words, maximum +100 points).
  * **On-Time Bonus**: +20 points if completed before or at scheduled ending time.
  * **Penalties**: 0 penalty points.
  * **Example**:
    * 1 verified comment (5 pts) + 1 photo (10 pts) + 20 words written (40 pts) + on-time (20 pts) = **75 Points Earned** (`Day Net Points = +75`).

* **When you miss a scheduled session**:
  * **Points Earned**: 0 points.
  * **Penalty**: -100 penalty points.
  * **Day Net Points**: `0 - 100 = -100 Net Points`.

---

### Rule 2: Level 2 — Weekly Sprint Net Points
Aggregates all scheduled working days in the weekly sprint:

* **Weekly Points Earned**:
  * Sum up all positive points earned across every completed scheduled day.
  * Example: If you completed 3 days earning 75, 75, and 75 points: `Weekly Points Earned = 225 points`.
* **Weekly Penalty Points**:
  * Every missed scheduled day incurs a -100 point penalty.
  * Plain Formula: `Weekly Penalties = -100 points × (Number of Missed Days)`.
  * Example: If you missed 1 scheduled day: `Weekly Penalties = -100 points`.
* **Weekly Net Points**:
  * `Weekly Net Points = (Weekly Points Earned) - (Weekly Penalties)`.
  * Example: `225 points earned - 100 penalty = 125 Weekly Net Points`.

---

### Rule 3: Level 3 — Overall Weekly Task Net Points
Combines your one-time bonus points with the weekly net points:

* **One-Time Bonus Points**:
  * **Priority Bonus**: High Priority = +15 points, Medium Priority = +10 points, Low Priority = +5 points.
  * **Duration Bonus**: Under 1 hour = +5 points, 1 to 2 hours = +10 points, 2 to 4 hours = +20 points, Over 4 hours = +35 points.
  * *Important Rule*: These one-time bonus points are **never wiped** if an individual day is missed.
* **Overall Net Points**:
  * `Overall Net Points = (One-Time Bonus Points) + (Weekly Net Points)`.
  * Example: `25 bonus points + 125 weekly net points = 150 Overall Net Points`.

---

### Rule 4: Weekly Progress (0% to 100%)
* **Plain Formula**:
  `Progress % = (Completed Days / Total Scheduled Days) × 100%`
* **Example**:
  * Scheduled for 4 days and completed 3 days: `(3 / 4) × 100% = 75% Progress`.

---

### Rule 5: Weekly Star Rating (0.0 to 5.0 Stars)
The star rating reflects both your progress and your verification feedback consistency:
* **Base Rating from Progress**: Up to 4.0 stars based on progress (`Progress % × 4.0`).
* **Feedback Bonus**: Up to +1.0 star for consistent feedback (+0.2 stars per feedback entry, maximum +1.0 star).
* **Final Star Rating**: `Base Rating + Feedback Bonus` (strictly clamped between 0.0 and 5.0 stars).
* **Example**:
  * At 75% progress (3.0 stars) with 3 verified feedbacks (+0.6 stars) = **3.6 Stars**.

---

### Rule 6: Overall Weekly Task Status Evaluation (`indicators.status`)
The overall status of a weekly task is determined by the following clear rules:

* **`pending`**: Current time is **more than 1 day (24 hours) before `startDate`** *(Scheduled sprint in the future)*.
* **`upcoming`**: Current time is **within 1 day (24 hours) before `startDate`** *(Preparing to start)*.
* **`inProgress`**: Current time is **between `startDate` and `endDate`** *(Active working sprint)*.
* **`completed`**: Current time is **at or after `endDate`**, AND the user achieved:
  * **Full completion of all scheduled days**, OR
  * **80% average progress + 3.5 average rating + 70% of scheduled days completed**.
* **`failed`**: Current time is **at or after `endDate`**, completion criteria were **not met**, and priority is **High**.
* **`missed`**: Current time is **at or after `endDate`**, completion criteria were **not met**, and priority is **Medium or Low**.

---

## 🤖 5. AI Service & Insights Execution Lifecycle

### A. Scheduled Day Task AI Verification & Day Insights (Single-Run Rule)
* **Intermediate 20-Minute Slots (`weekly_task_feedback`)**:
  * Logging intermediate feedback notes or media during an ongoing scheduled session window (`startingTime` to `endingTime`) records progress checkpoints and preserves session state as `DayStatus.inProgress` (`isComplete: false`).
  * **AI verification (`verifyDayFeedback`) and Day Insights (`generateDayInsights`) are STRICTLY SUPPRESSED** during intermediate in-session checkpoints to prevent redundant AI API calls.
* **Terminal Trigger Only (Runs Strictly Once)**:
  * AI verification and Day Insights execute **only once** when a scheduled day reaches a terminal state:
    1. **Explicit Completion**: User toggles "Complete Session for Today" in `WeeklyFeedbackAddDialog` or selects "Complete Day Session" from `WeeklyTaskOptionsMenu`.
    2. **Session Window Expiry**: Current time passes scheduled `endingTime` with logged feedback (`status: completed, isComplete: true`).
    3. **Missed Session**: Current time passes scheduled `endingTime` without logged feedback (`status: missed, isComplete: false`). A standardized failure Day Insight is attached once.
  * **Duplicate Execution Guards**:
    * In-memory mutex `_evaluatingDayIds` prevents concurrent parallel runs.
    * Persisted existence check (`targetEntry.dayInsights != null`) prevents repeated execution across rebuilds and syncs.

### B. Weekly Insights (`weekly_insights`) (End of Week Only)
* **Strict End-of-Week Trigger**:
  * Weekly Insights are evaluated **strictly at the end of the sprint week** (`now.isAfter(DateTime(wEnd.year, wEnd.month, wEnd.day, 23, 59, 59))`) or when the overall sprint is marked complete.
  * Intermediate day updates throughout the week do **not** trigger weekly insight evaluation prematurely.
  * Guarded by `_evaluatingWeekIds` and `targetWeek.weeklyInsights != null` to execute **strictly once**.

### C. Task Insights (`task_insights` / `metadata.taskInsights`) (End of Week Only)
* **End-of-Week Synthesis**:
  * Task-level holistic insights update alongside `weekly_insights` at the close of the week.
  * Task insights synthesize all scheduled day feedbacks, streak consistency, and quality metrics to formulate strategic next-step directives.

---

## 📍 7. Live Location & Multi-Day Route Planning

Weekly Tasks support venue anchoring via `AboutTask.location` (`TaskLocationModel`):
* **Meeting & Venue Anchoring**: Assign a venue (client office, coworking hub, sports ground) with a configurable 5m–50m geofence radius.
* **Turn-by-Turn Navigation**: Direct map link for scheduled meeting venues throughout the 7-day sprint.
* **Geographical Workload Balancing**: Helps users cluster appointments geographically on specific days of the week to reduce transit time and fuel costs.



