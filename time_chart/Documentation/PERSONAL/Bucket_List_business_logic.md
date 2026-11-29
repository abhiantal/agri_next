# 🪣 Bucket List Module Specification

A complete guide covering **Status Calculation**, **Points Calculation**, **Original JSON Schema**, and **Formulas** for Bucket Lists.

---

## 🧭 1. Status Calculation & Lifecycle Logic

### A. Lifecycle Windows & Rules
* **1-Year Completion Window**: Calculated from the bucket list's **created date** (`createdAt`):
  * `Completion Deadline = Exactly 1 year after created date at 11:59:59 PM`.
  * *Example*: Created on March 15, 2026 -> 1-Year Deadline is March 15, 2027 at 11:59:59 PM.
* **All Items Completed**: Any time all checklist items are finished (100% completed) -> Marked as **`completed`**.
* **Past Due Date (Before 1-Year Deadline)**:
  * If items are incomplete and current time is past `dueDate` -> Marked as **`overdue`**.
* **Past 1-Year Completion Deadline**:
  * Evaluated once the absolute 1-year deadline passes (1 year after created date):
    * **`completed`**: Achieved with **full completion (or 80% average progress + 3.5 average rating + 70% of scheduled checklist items completed)**.
    * **`missed`**: If none of the completion criteria are met -> Expired incomplete.
* **Before Start Date**:
  * Current time before `startDate` -> **`pending`**.
* **Otherwise**:
  * Goal is actively **`in_progress`**.

### B. Summary Table of Bucket List Statuses
| Condition | Status | Description |
| :--- | :--- | :--- |
| All checklist items finished (100%) | `completed` | Successfully achieved |
| Before `startDate` | `pending` | Future bucket list |
| Within window & items incomplete | `in_progress` | Active working list |
| Past `dueDate` & incomplete | `overdue` | Target due date exceeded |
| Past 1-Year Deadline with full completion (or 80% average progress + 3.5 average rating + 70% of scheduled checklist items completed) | `completed` | Goal successfully achieved |
| Past 1-Year Deadline without meeting completion criteria | `missed` | Expired incomplete |

---

## 🏆 2. Points & Scoring Calculation

Points operate on the 2-tier checklist hierarchy:

```
🔹 Level 1: Checklist Item Level
    Day Net Points = Day Points Earned - Day Penalties

🔹 Level 3: Overall Bucket List Level
    Overall Net Points = Total Points Earned - Total Penalties
```

### A. Quality Points Per Checklist Item (Added to `dayPointsEarned`)
* **Checklist Item Completed**: `+25 quality points` per checked item.
* **Feedback Proof**: Logging reflections and photos on checklist items awards standard quality points (comment `+5`, word bonus `+2/word`, photo `+10`).

### B. One-Time Bonus Points (Added directly to overall `pointsEarned`)
* **Milestone Bonuses**:
  * **25% Items Completed**: `+50 bonus points`
  * **50% Items Completed**: `+100 bonus points`
  * **75% Items Completed**: `+200 bonus points`
  * **100% Full Completion**: `+500 bonus points`
* **On-Time Goal Finish**: `+150 bonus points` if all items are completed on or before `dueDate`.
* **Priority Multiplier**:
  * High Priority: 1.3x
  * Medium Priority: 1.0x
  * Low Priority: 0.8x

### C. Penalties (Added to `penaltyPoints`)
* **Overdue Penalty**: `-2 points per day overdue` past target `dueDate` (maximum penalty `-100 points`).
* **Missed Goal Penalty**: `-100 points` if 1 full year passes without meeting completion criteria (full completion or 60%+ completion at 1-year deadline).

---

## 📦 3. Original Module Reference (JSON Format)

Below is the complete database and API representation of a Bucket List item (`bucket_lists` table in SQLite/Supabase):

```json
{
  "id": "b3c4d5e6-7f8a-4912-bcde-0123456789ab",
  "user_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "category_id": "a9fe298f-d70a-4ac6-b4ba-a51022b00f4e",
  "category_type": "Adventure & Travel",
  "sub_types": "Scuba Diving",
  "title": "🌊 Scuba Diving Certification in Andaman",
  "details": {
    "description": "Complete Open Water Scuba certification with 10 logged ocean dives.",
    "motivation": "Overcome deep-water anxiety and explore marine biodiversity in Havelock Island.",
    "media_url": [
      "https://supabase.your-project.co/storage/v1/object/public/bucket-media/andaman_scuba_cover.jpg"
    ],
    "tags": [
      "Scuba Diving",
      "Andaman",
      "Ocean Adventure"
    ]
  },
  "checklist": [
    {
      "id": "chk-1",
      "task": "Complete pool training and breathing drills",
      "done": true,
      "date": "2026-02-10T14:00:00.000Z",
      "points": 25,
      "feedbacks": [
        {
          "id": "fb-chk-1",
          "timestamp": "2026-02-10T14:00:00.000Z",
          "content": {
            "feedback_text": "Passed the 200m swim and 10min water tread with calm breathing control.",
            "media_urls": [
              {
                "type": "image",
                "url": "https://supabase.your-project.co/storage/v1/object/public/bucket-media/pool_test_cert.jpg"
              }
            ],
            "key_learnings": [
              "Regulator clearing under water",
              "Buoyancy neutral hover"
            ],
            "challenges_faced": [
              "Ear equalization at 3m depth"
            ]
          },
          "is_ai_verified": true,
          "ai_feedback": "Authentic pool training log with verifiable underwater cert metrics.",
          "feedback_insights": {
            "quality_score": 85,
            "submission_quality": "exceptional",
            "text_quality": {
              "score": 88,
              "word_count": 24,
              "has_key_learnings": true,
              "has_challenges": true,
              "detail_level": "thorough"
            },
            "media_quality": {
              "score": 90,
              "media_count": 1,
              "has_evidence": true,
              "relevance": "highly_relevant"
            }
          }
        }
      ],
      "item_insights": {
        "completion_pace": "on_time",
        "effort_rating": "high"
      },
      "is_visible_to_public": true
    },
    {
      "id": "chk-2",
      "task": "Perform 4 open water dives with instructor",
      "done": true,
      "date": "2026-03-04T11:30:00.000Z",
      "points": 25,
      "feedbacks": [
        {
          "id": "fb-chk-2",
          "timestamp": "2026-03-04T11:30:00.000Z",
          "content": {
            "feedback_text": "Completed 18m dive at Elephant Beach. Saw manta rays and coral gardens.",
            "media_urls": [
              {
                "type": "image",
                "url": "https://supabase.your-project.co/storage/v1/object/public/bucket-media/dive_log_stamp.jpg"
              }
            ],
            "key_learnings": [
              "Compass navigation on seabed",
              "Controlled emergency swimming ascent"
            ],
            "challenges_faced": [
              "Strong undercurrent during safety stop"
            ]
          },
          "is_ai_verified": true,
          "ai_feedback": "Verified official dive log stamp and underwater instructor signature.",
          "feedback_insights": {
            "quality_score": 92,
            "submission_quality": "exceptional",
            "text_quality": {
              "score": 90,
              "word_count": 26,
              "has_key_learnings": true,
              "has_challenges": true,
              "detail_level": "thorough"
            },
            "media_quality": {
              "score": 95,
              "media_count": 1,
              "has_evidence": true,
              "relevance": "highly_relevant"
            }
          }
        }
      ],
      "item_insights": {
        "completion_pace": "ahead_of_schedule",
        "effort_rating": "expert"
      },
      "is_visible_to_public": true
    },
    {
      "id": "chk-3",
      "task": "Log 6 independent exploration dives",
      "done": false,
      "date": null,
      "points": 0,
      "feedbacks": [],
      "item_insights": null,
      "is_visible_to_public": true
    }
  ],
  "timeline": {
    "added_date": "2026-01-01T00:00:00.000Z",
    "start_date": "2026-01-01T00:00:00.000Z",
    "due_date": "2026-11-30T23:59:59.000Z",
    "complete_date": null,
    "target_year": 2026,
    "timezone": "UTC"
  },
  "metadata": {
    "points_earned": 150,
    "penalty_points": 0,
    "net_total_points": 150,
    "rating": 4.2,
    "progress": 66.6,
    "consistency_score": 90.0,
    "total_checklist": 3,
    "completed_checklist": 2,
    "total_chatlist": 3,
    "completed_chacklist": 2,
    "priority": "high",
    "status": "in_progress",
    "weekly_reward": {
      "earned": true,
      "tag_name": "Blaze Diver",
      "reward_display_name": "Ocean Explorer",
      "tier": "blaze",
      "tier_level": 4,
      "primary_color": 4294940672
    },
    "rewards_summary": {
      "total_rewards_earned": 1,
      "highest_tier_achieved": "Blaze",
      "highest_tier_level": 4,
      "total_reward_points": 150,
      "total_achievement_bonus": 50,
      "reward_tiers_unlocked": [
        "Spark",
        "Flame",
        "Flare",
        "Blaze"
      ],
      "last_reward_earned": "2026-03-04"
    },
    "insights": {
      "completion_velocity": 1.25,
      "reflection_depth": "deep",
      "evidence_completeness": 1.0
    },
    "bucket_insights": {
      "strengths": [
        "High quality evidence with signed dive logbook",
        "Proactive safety stop management"
      ],
      "areas_for_improvement": [
        "Schedule remaining 6 dives before monsoon season starts"
      ],
      "patterns": {
        "completion_pace": "steady",
        "documentation_quality": "expert",
        "emotional_journey": "fear_to_confidence",
        "engagement_trend": "increasing",
        "best_feedback": "Passed the 200m swim and 10min water tread with calm breathing control.",
        "average_feedback_quality": 88,
        "total_media_files": 2,
        "total_word_count": 50
      },
      "personal_growth": {
        "confidence_increase": "significant",
        "fear_management": "mastered",
        "planning_skills": "proficient",
        "documentation_ability": "exceptional",
        "inspiration_to_others": "high",
        "self_awareness": "heightened"
      },
      "comparison_to_peers": {
        "percentile": 92,
        "message": "Top 8% in outdoor adventure milestone documentation",
        "top_categories": [
          "Scuba Diving",
          "Adventure"
        ]
      },
      "recommendations": [
        "Book final 6 exploration dives to earn full 500 completion bonus points"
      ]
    },
    "is_visible_to_public": true
  },
  "social_info": {
    "is_posted": true,
    "visibility": "public",
    "post_id": "post-scuba-101",
    "likes_count": 45,
    "comments_count": 8,
    "shares_count": 4,
    "posted_at": "2026-03-04T12:00:00.000Z",
    "post_insights": {
      "engagement_rate": "8.1%",
      "reach": 510,
      "audience_sentiment": "inspiring",
      "top_comments": [
        {
          "user": "Maya Dive Instructor",
          "text": "Incredible buoyancy control on dive #4!",
          "timestamp": "2026-03-04T12:45:00.000Z"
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
  "updated_at": "2026-03-04T12:00:00.000Z"
}
```

---

## 📐 4. Complete Calculation Rules (Plain Human Language)

### Rule 1: Level 1 — Checklist Item Quality Points
Each checklist item in the bucket list earns points when checked off:

* **What gives points**:
  * **Checklist Item Completed**: +25 quality points.
  * **Verified Comment**: +5 points for each verified comment.
  * **Photo Proof**: +10 points for each photo or screenshot attached.
  * **Word Bonus**: +2 points for every word written (up to 50 words, maximum +100 points).
* **Plain Formula**:
  `Item Points = 25 + (5 × Comments) + (10 × Photos) + (2 × Words up to 50)`
* **Concrete Example**:
  * Checked item (25 pts) + 1 photo (10 pts) + 10 words (20 pts) = **55 Item Quality Points**.

---

### Rule 2: Milestone Bonuses
As you complete more checklist items, you unlock one-time milestone rewards:

* **Milestone Tier Thresholds**:
  * **25% of items completed**: +50 bonus points
  * **50% of items completed**: +100 bonus points
  * **75% of items completed**: +200 bonus points
  * **100% full completion**: +500 bonus points
* **Concrete Example**:
  * In a 4-item bucket list, checking off the 2nd item reaches 50% completion and awards the **+100 bonus points** milestone.

---

### Rule 3: Level 3 — Overall Bucket List Net Points
Combines all item points, milestone bonuses, and priority scaling:

* **Plain Formula**:
  `Total Points Earned = (Sum of all Item Points + Milestone Bonus + On-Time Bonus) × Priority Multiplier`
  `Overall Net Points = Total Points Earned - Overdue Penalties`
* **On-Time Bonus**:
  * +150 bonus points if all items are completed on or before `dueDate`.
* **Priority Multipliers**:
  * High Priority: 1.3x
  * Medium Priority: 1.0x
  * Low Priority: 0.8x
* **Concrete Example**:
  * 4 items completed earning 55 pts each (220 pts) + 100% milestone (500 pts) + on-time (150 pts) = 870 points.
  * With High Priority (1.3x): `870 × 1.3 = 1,131 Points Earned`.
  * Zero penalties: **1,131 Overall Net Points**.

---

### Rule 4: Overdue Penalty (Past Due Date)
Penalties apply only if the target due date has passed with incomplete items:

* **Plain Formula**:
  `Overdue Penalty = -2 points × (Number of Days Overdue)`
  *(Capped at a maximum penalty deduction of -100 points; expired uncompleted goals after 1 year incur `-100` missed goal penalty).*
* **Concrete Examples**:
  * 15 days past due date: `15 × -2 = -30 Penalty Points`.
  * 60 days past due date: Capped at **-100 Penalty Points**.
  * Completed on time: **0 Penalty Points**.

---

### Rule 5: Bucket List Progress (0% to 100%)
Reflects the exact percentage of checklist items checked off:

* **Plain Formula**:
  `Progress % = (Completed Items / Total Checklist Items) × 100%`
* **Concrete Example**:
  * 3 out of 4 items completed: `(3 / 4) × 100% = 75% Progress`.

---

### Rule 6: Bucket List Rating (0.0 to 5.0 Stars)
The star rating reflects both checklist completion and on-time timeliness:

* **Completion Stars**: Up to 4.5 stars from completed items (`Completion Ratio × 4.5 stars`).
* **On-Time Bonus**: +0.5 star bonus if finished on or before `dueDate`.
* **Plain Formula**:
  `Star Rating = (Completion Ratio × 4.5 stars) + (On-Time Bonus of 0.5 stars)`
  *(Clamped strictly between 0.0 and 5.0 stars).*
* **Concrete Examples**:
  * 100% completed on time: `(1.0 × 4.5) + 0.5 = 5.0 Stars`.
  * 100% completed late: `(1.0 × 4.5) + 0.0 = 4.5 Stars`.
  * 50% completed: `(0.5 × 4.5) = 2.3 Stars`.

---

### Rule 7: Overall Bucket List Status Evaluation (`metadata.status`)
The overall status of a bucket list is determined by the following clear rules:

* **`pending`**: Current time is **before `startDate`** *(Future bucket list)*.
* **`in_progress`**: Current time is within the active period and checklist items remain incomplete.
* **`overdue`**: Current time is **past `dueDate`** but the 1-year deadline has not passed, and items remain incomplete *(Can still catch up)*.
* **`completed`**: The bucket list is achieved when:
  * All checklist items are completed (100% full completion at any point), OR
  * Current time is **past the 1-Year Completion Deadline**, and achieved **full completion (or 80% average progress + 3.5 average rating + 70% of scheduled checklist items completed)**.
* **`missed`**: Current time is **past the 1-Year Completion Deadline** and completion criteria were NOT met *(Goal is permanently expired incomplete)*.

---

## 5. Checklist Check-In & Milestone-Triggered Bucket Insights Architecture

To provide continuous, intelligent guidance as users advance toward their dreams, the Bucket List module executes AI evaluation across two distinct operational cadences:

### 5.1 Checklist Item AI Service (Runs on Every Check-In)
1. **In-Progress Notes Isolation (Draft Phase)**:
   - While working toward a checklist milestone, users can record journal reflections, lessons learned, and media uploads via `ChecklistFeedbackAddDialog`.
   - When `markItemCompleted: false` (or when the checklist item is in-progress), feedback is saved as an in-progress milestone draft (`is_ai_verified: null`, `feedback_insights: null`).
2. **Execution on Every Check-In**:
   - Every time a checklist item is checked off (`done: true` via checkbox toggle or `completeChecklistItem`), the **checklist item inside AI service** runs:
     - Level 1 AI verification (`_runL1FeedbackInsightsAsync`) verifies any pending feedback notes, validating photo evidence and text reflections.
     - Level 2 item insights (`_runL2ItemInsightsAsync`) evaluates completion pace, effort rating, strengths, and recommendations for that specific checklist task.
   - Mutex locks (`_evaluatingFeedbackIds`, `_evaluatingItemIds`) prevent concurrent duplicate requests while guaranteeing that every distinct check-in receives updated insights.

### 5.2 Bucket Inside AI Service (Runs at 25%, 50%, 75%, 100% Milestones & Finalisation)
1. **Milestone Progression Triggers**:
   - The **overall bucket inside AI service** (`_runL3BucketInsightsAsync`) evaluates whenever the bucket list's progress reaches or crosses the key milestone thresholds:
     - **25% Milestone**: Analyzes initial momentum, planning consistency, and foundational habit formation.
     - **50% Milestone**: Evaluates halfway perseverance, adjusts pacing recommendations, and identifies emerging execution patterns.
     - **75% Milestone**: Delivers the home-stretch acceleration analysis, fine-tuning final checklist logistics.
     - **100% Full Completion**: Generates comprehensive retrospective insights, milestone significance, peer comparison, and personal growth transformation.
2. **Instant Milestone Notifications**:
   - Each transition across 25%, 50%, and 75% simultaneously triggers the corresponding milestone celebration notification (`bucket_milestone`).
   - Reaching 100% triggers the goal completion notification (`bucket_completed`).
3. **End-of-Goal Finalisation & Missed Handling**:
   - Manual "Finalise & Evaluate" action from the options menu or timer finalisation past `dueDate` / 1-year hard deadline runs full bucket evaluation.
   - If a bucket list expires as `missed`, standardized fallback failure insights are attached automatically without consuming cloud AI tokens.

---

## 📍 6. Live Location & Global Dream Map

Bucket List items can be tagged with precise world coordinates via `BucketDetails.location` (`TaskLocationModel`):
* **Global Pinning**: Lock travel aspirations (e.g. *"Northern Lights in Tromsø, Norway"*, *"Scuba diving in Great Barrier Reef, Australia"*) with precise latitude and longitude.
* **Proximity Radar**: Triggers an alert when a user travels within range of a pinned bucket destination.
* **World Dream Map View**: Enables plotting wishlist dreams (🟡 planned), in-progress targets (🔵 active), and completed triumphs (🟢 conquered) on an interactive world map.




