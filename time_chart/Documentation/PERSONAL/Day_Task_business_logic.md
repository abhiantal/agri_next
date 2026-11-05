# 📅 Day Task Module Specification

A complete guide covering **Status Calculation**, **Points Calculation**, **Original JSON Schema**, and **Formulas** for Day Tasks.

---

## 🧭 1. Status Calculation & Lifecycle Logic

### A. Lifecycle Windows
* **Pre-Session Window**:
  * More than 1 hour before `startingTime` -> **`pending`**
  * Within 1 hour before `startingTime` -> **`upcoming`**
* **Active Session Window**:
  * Between `startingTime` and `endingTime` -> Strictly **`inProgress`**
  * User can submit incremental notes, photos, and progress updates without prematurely completing the task or re-running AI verification.
* **Overdue Window (Ending Time to Midnight 11:59:59 PM)**:
  * If user has **not submitted feedback** -> Marked as **`overdue`**
  * If user **submits feedback during overdue** -> Transitions immediately to **`completed`** and triggers AI verification **ONCE**.
  * User can also tap **"Complete Task"** manually if finished before ending time.
* **Midnight Lock (12:00 AM / Next Day)**:
  * **Task is PERMANENTLY LOCKED** (user cannot submit feedback anymore; screen displays *"Feedback Disabled"*).
  * If feedback was **already submitted before midnight** -> Permanently locked as **`completed`**. AI verification runs **ONCE** if not yet processed.
  * If **no feedback was submitted before midnight** -> Permanently locked as **`missed`** (or **`failed`** if priority is High). Generates failure insights **ONCE** and incurs flat `-100` penalty.

### B. Summary Table of Status Transitions
| Condition / Time Window | Status | Feedback Allowed? | AI Verification Trigger |
| :--- | :--- | :---: | :--- |
| More than 1 hr before `startingTime` | `pending` | ❌ No | ❌ None |
| Within 1 hr before `startingTime` | `upcoming` | ❌ No | ❌ None |
| Between `startingTime` and `endingTime` | `inProgress` | ✅ Yes (Incremental) | ⏳ Awaiting session completion |
| User taps "Complete Task" (with feedback) | `completed` | ❌ Locked | 🤖 **Runs ONCE** |
| Past `endingTime` without feedback (before midnight) | `overdue` | ✅ Yes | ❌ None |
| Overdue feedback submitted before midnight | `completed` | ❌ Locked | 🤖 **Runs ONCE** |
| Auto-evaluation past endingTime (with feedback logged) | `completed` | ❌ Locked | 🤖 **Runs ONCE** |
| After midnight with feedback already logged | `completed` | ❌ Locked | 🤖 **Runs ONCE** (if pending) |
| After midnight with zero feedback logged (Medium/Low) | `missed` | ❌ Locked | 🤖 **Failure Insights ONCE** (-100 pts) |
| After midnight with zero feedback logged (High Priority) | `failed` | ❌ Locked | 🤖 **Failure Insights ONCE** (-100 pts) |

### C. Single AI Evaluation Guarantee ("Meets Only Once")
1. **Never on intermediate notes**: Submitting notes during the active focus session preserves `inProgress` status and does not trigger AI evaluation.
2. **Single execution on completion/failure**: The AI engine runs **strictly once** when the task meets a terminal condition (`completed`, `missed`, or `failed`).
3. **Persisted Guard**: Once evaluated, results and AI coaching insights are stored directly into `metadata.taskInsights`. Any future app reload, background sync, or timer tick detects `taskInsights != null` and skips re-evaluation.

---

## 🏆 2. Points & Scoring Calculation

Points operate on a straightforward daily rule:
* **Day Net Points = (Points Earned) - (Penalties)**

### A. One-Time Bonus Points (Added directly to `pointsEarned`)
* **Priority Level Points**:
  * High Priority: `+15 points`
  * Medium Priority: `+10 points`
  * Low Priority: `+5 points`
* **Session Duration Bonus** (Total scheduled focus time):
  * Under 1 Hour: `+5 points`
  * 1 to 2 Hours: `+10 points`
  * 2 to 4 Hours: `+20 points`
  * Over 4 Hours: `+35 points`

### B. Quality Points (Added to `dayPointsEarned`)
* **Verified Feedback Comment**: `+5 points` per verified comment.
* **Thoughtful Writing Bonus**: `+2 points per word` written in feedback (up to 50 words = up to `+100 points`).
* **Photo Proof**: `+10 points` per attached photo/screenshot.
* **On-Time Bonus**: `+20 points` if completed before `endingTime`.

### C. Penalties (Added to `penaltyPoints`)
* **Hourly Late Penalty**: `-5 points per hour overdue` if feedback is submitted late after `endingTime` before midnight:
  * Formula: `Late Penalty = -5 points × Hours Overdue`
  * Example: If completed 2 hours after ending time, penalty is `-10 points`.
* **Missed Task Rule (Day Tasks ONLY)**:
  * If midnight passes with zero feedback:
    * All Bonus Points are wiped to `0` (Priority = 0, Duration = 0).
    * Missed Penalty of `-100 points` is applied.
    * Resulting `Net Points = -100 points`.
* **AI Verification Penalty**: If spam or copy-paste is detected by AI, all comment and photo points are revoked.

---

## 📦 3. Original Module Reference (JSON Format)

Below is the complete database and API representation of a Day Task (`day_tasks` table in SQLite/Supabase):

```json
{
  "task_id": "9c0415ba-198f-48eb-a946-bb8d53448132",
  "id": "9c0415ba-198f-48eb-a946-bb8d53448132",
  "user_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "category_id": "a9fe298f-d70a-4ac6-b4ba-a51022b00f4e",
  "category_type": "Work & Focus",
  "sub_types": "Learning",
  "about_task": {
    "task_name": "📝 IA-1 Examination",
    "task_description": "All students are required to appear for the IA-1 examination online.",
    "media_url": "https://supabase.your-project.co/storage/v1/object/public/day-task-media/exam_cover.jpg"
  },
  "indicators": {
    "status": "completed",
    "priority": "high",
    "difficulty": "medium",
    "visibility": "private"
  },
  "timeline": {
    "task_date": "2026-10-04",
    "starting_time": "2026-10-04T15:30:00.000Z",
    "ending_time": "2026-10-04T16:00:00.000Z",
    "completion_time": "2026-10-04T15:39:05.395Z",
    "overdue": false,
    "timezone": "UTC"
  },
  "feedback": {
    "comments": {
      "items": [
        {
          "feedback_number": "FB-1",
          "text": "Completed the online test with full focus and submitted all answers.",
          "media_urls": [
            "https://supabase.your-project.co/storage/v1/object/public/day-task-media/exam_submission_proof.jpg"
          ],
          "timestamp": "2026-10-04T15:39:05.395Z",
          "is_pass": true,
          "verification_reason": "Authentic reflection with valid exam evidence",
          "submission_quality": "strong"
        }
      ]
    }
  },
  "metadata": {
    "reward_package": {
      "earned": true,
      "tag_name": "Blaze Master",
      "reward_display_name": "Focus Champion",
      "tier": "blaze",
      "tier_level": 4,
      "primary_color": 4294940672
    },
    "penalty": {
      "penalty_points": 0,
      "reason": "",
      "ai_penalty_applied": false
    },
    "progress": 100,
    "points_earned": 85,
    "penalty_points": 0,
    "net_points": 85,
    "rating": 4.3,
    "task_color": "#667EEA",
    "is_complete": true,
    "submission_quality": "strong",
    "breakdown": {
      "feedback_points": 5,
      "media_points": 10,
      "text_points": 24,
      "priority_points": 15,
      "on_time_bonus": 20,
      "duration_points": 5,
      "slot_penalty": 0,
      "overdue_penalty": 0
    },
    "task_insights": {
      "strengths": [
        "Prompt on-time submission",
        "Clear authentic photo verification evidence"
      ],
      "areas_for_improvement": [
        "Include more detailed post-exam learning reflections"
      ],
      "patterns": {
        "completion_time": "2026-10-04T15:39:05.395Z",
        "time_before_deadline": "20m 55s",
        "feedback_entries_submitted": 1,
        "average_feedback_quality": "strong",
        "media_types_provided": [
          "image"
        ],
        "consistency_rating": "consistent",
        "engagement_level": "high"
      },
      "performance_score": 92,
      "compared_to_average": "+18% above typical focus tasks",
      "recommendations": [
        "Keep up the early completion routine for upcoming modules"
      ]
    },
    "achievements": [
      {
        "type": "speed_demon",
        "title": "Fast Finisher",
        "bonus_points": 20,
        "icon": "⚡",
        "earned_at": "2026-10-04",
        "reason": "Submitted verified feedback 20 minutes before deadline"
      }
    ],
    "last_feedback_at": "2026-10-04T15:39:05.395Z",
    "last_overdue_notified_at": null,
    "is_visible_to_public": true
  },
  "social_info": {
    "is_posted": false,
    "visibility": "private",
    "post_id": null,
    "likes_count": 0,
    "comments_count": 0,
    "shares_count": 0,
    "posted_at": null,
    "post_insights": {
      "engagement_rate": "0%",
      "reach": 0,
      "audience_sentiment": "neutral",
      "top_comments": []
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
  "created_at": "2026-10-04T15:00:00.000Z",
  "updated_at": "2026-10-04T15:39:05.395Z"
}
```

---

## 📐 4. Complete Calculation Rules (Plain Human Language)

### Rule 1: Quality Points from Feedback Session
When a user logs their reflection and proof for the day's session:

* **What gives points**:
  * **Verified Comments**: +5 points for each verified comment.
  * **Photo Proof**: +10 points for each photo or screenshot attached.
  * **Word Bonus**: +2 points for every word written in your reflection (up to 50 words, maximum +100 points).
  * **On-Time Bonus**: +20 points if completed on or before scheduled ending time.
* **Plain Formula**:
  `Quality Points = (5 × Verified Comments) + (10 × Photos) + (2 × Words up to 50) + (On-Time Bonus)`
* **Concrete Example**:
  * 1 verified comment (5 pts) + 1 photo (10 pts) + 20 words written (40 pts) + on-time (20 pts) = **75 Points Earned**.

---

### Rule 2: One-Time Bonus Points
Awarded based on the task setup itself:

* **Priority Level Points**:
  * High Priority: +15 points
  * Medium Priority: +10 points
  * Low Priority: +5 points
* **Session Duration Bonus** (Total scheduled focus time):
  * Under 1 hour: +5 points
  * 1 to 2 hours: +10 points
  * 2 to 4 hours: +20 points
  * Over 4 hours: +35 points
* **Plain Formula**:
  `One-Time Bonus Points = Priority Points + Duration Points`
* **Concrete Example**:
  * High priority (+15 pts) with a 2-hour scheduled focus session (+10 pts) = **25 Bonus Points**.

---

### Rule 3: Penalties and Missed Day Task Rule
Penalties are deducted based on timeliness:

* **Completed On Time**:
  * 0 penalty points.
* **Completed Late (Overdue before midnight)**:
  * -5 points for every hour past the scheduled ending time.
  * Example: If completed 2 hours after ending time: `Penalties = -10 points`.
* **Missed / Failed (Midnight passes with zero feedback)**:
  * All One-Time Bonus Points are wiped to `0` (Priority = 0, Duration = 0).
  * All Session Quality Points are wiped to `0`.
  * A flat missed task penalty of `-100 points` is applied.
  * Resulting Net Points = **-100 Net Points**.

---

### Rule 4: Total Day Task Net Points
Combines all positive points and subtracts penalties:

* **Plain Formula**:
  `Total Net Points = (One-Time Bonus Points) + (Quality Points Earned) - (Penalty Points)`
* **Concrete Example**:
  * Bonus points (25 pts) + Quality points earned (75 pts) - Penalties (0 pts) = **100 Net Points**.
  * If completed 2 hours late: 25 + 75 - 10 = **90 Net Points**.
  * If missed: 0 + 0 - 100 = **-100 Net Points**.

---

### Rule 5: Star Rating Scale (0.0 to 5.0 Stars)
The star rating represents how well the task was performed:

* **Plain Formula**:
  `Star Rating = (Total Net Points / 100) × 5.0 stars`
  *(Clamped strictly between 0.0 and 5.0 stars).*
* **Examples**:
  * 100 Net Points = **5.0 Stars**.
  * 80 Net Points = **4.0 Stars**.
  * 70 Net Points = **3.5 Stars**.
  * 0 or negative Net Points (Missed task) = **0.0 Stars**.

---

### Rule 6: Progress % (0% to 100%)
Reflects completion state of the day's task:

* **When completed with feedback**: Automatically **100% Progress**.
* **When in progress or overdue**: Matches net points earned so far (from 0% up to 100%).
* **When missed or failed**: **0% Progress**.

---

## 📍 7. Live Location & 5m–50m Geofencing Integration

Day Tasks can optionally be anchored to a physical venue with high-precision arrival detection:

### A. Geofence Radius Options
* **Ultra-Tight Spot (5m – 15m)**: Specific desk, laboratory bench, or classroom.
* **Standard Venue (20m – 35m)**: Gym, office building, coffee shop (Recommended default: **30m**).
* **Large Complex (40m – 50m)**: Shopping mall, university campus, sports facility.

### B. User Experience & Automation
1. **Creation / Edit**: Tapping **[📍 Add Venue / Location]** in `AddEditDayTaskScreen` opens the interactive location picker sheet with 1-tap GPS locking, address search, preset chips (Gym, Office, Home, etc.), and radius slider.
2. **Task Card**: `DayTaskCard` renders a dedicated navigation pill (`📍 Venue Name (30m)`).
3. **1-Tap Navigation**: Tapping the location pill opens turn-by-turn navigation directly in Google Maps or Apple Maps.
4. **Arrival Check-In**: During the scheduled focus window, entering the task's 5m–50m geofence can prompt the user to start their focus timer or auto-verify presence.

