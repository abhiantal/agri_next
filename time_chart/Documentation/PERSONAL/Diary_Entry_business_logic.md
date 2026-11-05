# 📖 Diary Entry Module Specification

A complete guide covering **Status & Lock Lifecycle Logic**, **Points & Quality Tier Calculation**, **Original JSON Schema**, and **Formulas** for Diary Entries.

---

## 🧭 1. Status Calculation & Lock Lifecycle Logic

### A. Lifecycle Windows
* **Draft Window**:
  * Prior to submission $\rightarrow$ **`draft`** / **`editable`**. User can freely draft content, record emotions, attach photos, and answer guided reflection questions.
* **Submission & Locking**:
  * Upon saving with valid text content $\rightarrow$ Marked as **`saved`** and **`locked`**.
  * Once locked, the entry cannot be tampered with, safeguarding the authenticity of historical reflections.
* **Daily Expiry**:
  * An entry belongs to a specific calendar date (`entryDate`). Reflection logging is encouraged on the same day or within 24 hours of the entry date.

### B. Summary Table of Diary States
| Condition | State / Status | Description |
| :--- | :--- | :--- |
| No reflection content saved | `draft` / `empty` | Unsaved draft |
| Saved with reflection text | `saved` / `locked` | Permanent reflection entry |
| High quality score (85 or higher) | `exceptional` | Top-tier emotional insight |
| Solid quality score (70 to 84) | `strong` | Well-documented reflection |

---

## 🏆 2. Points & Scoring Calculation

Diary scoring combines text richness, media evidence, Q&A depth, entity linkages, and emotional sentiment into an integrated **Quality Score (0 to 100)** and rewarded points.

### A. Standardized Multi-Factor Quality Score (0 to 100)
1. **Text Richness (Up to 40 pts)**:
   * 80 or more words: `+40 pts`
   * 50 to 79 words: `+32 pts`
   * 25 to 49 words: `+24 pts`
   * 10 to 24 words: `+15 pts`
   * 1 to 9 words: `+8 pts`
2. **Attachment Evidence (Up to 25 pts)**:
   * 3 or more photos/files: `+25 pts`
   * 2 photos/files: `+20 pts`
   * 1 photo/file: `+15 pts`
3. **Q&A / Reflection Depth (Up to 20 pts)**:
   * 4 or more answered reflection prompts: `+20 pts`
   * 2 to 3 answered reflection prompts: `+15 pts`
   * 1 answered reflection prompt: `+10 pts`
4. **Linked Items & Sentiment (Up to 15 pts)**:
   * `+5 pts` per linked day task, week task, long goal, or bucket item.
   * `+5 pts` if positive sentiment score is recorded.

### B. Quality Score Tier Mapping
| Quality Score Range | Quality Tier |
| :--- | :--- |
| **85 – 100** | `exceptional` |
| **70 – 84** | `strong` |
| **50 – 69** | `good` |
| **35 – 49** | `fair` |
| **20 – 34** | `poor` |
| **0 – 19** | `insufficient` |

### C. Points Earned Formula
* **Plain Formula**:
  `Raw Points = Base (50 pts) + (5 × Attachments) + (0.5 × Words) + (10 × Linked Items) + (100 × Sentiment)`
  `Final Points Earned = Raw Points × (Consistency Score / 100)` (rounded to nearest whole number)

---

## 📦 3. Original Module Reference (JSON Format)

Below is the complete database and API representation of a Diary Entry (`diary_entries` table in SQLite/Supabase):

```json
{
  "id": "de-4a8b12c3-9d0e-41f2-b8a7-5c6d7e8f9012",
  "entry_id": "de-4a8b12c3-9d0e-41f2-b8a7-5c6d7e8f9012",
  "user_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "entry_date": "2026-10-04",
  "title": "🌅 Clarity After The Evening Exam",
  "content": {
    "feedback_text": "Today felt like a major milestone. Completed the IA-1 exam on time and spent two uninterrupted hours studying distributed streams. Breathing exercises in the morning helped keep test anxiety under control.",
    "summary": "Completed online exam, focused on distributed systems study, practiced mindfulness.",
    "word_count": 34,
    "reading_time_minutes": 1,
    "key_learnings": [
      "Consistent morning routines lower exam anxiety",
      "Stream broadcast controllers require clear closing semantics"
    ],
    "challenges_faced": [
      "Initial 10 minutes of test nervousness"
    ]
  },
  "mood": {
    "label": "Grateful & Focused",
    "intensity": 8,
    "score": 0.85,
    "emoji": "🧘‍♂️",
    "primary_emotion": "clarity",
    "factors": [
      "Academic accomplishment",
      "Meditation discipline"
    ]
  },
  "shot_qna": [
    {
      "question_id": "q-1",
      "question": "What was the highlight of your day?",
      "answer": "Submitting the online exam with 20 minutes to spare.",
      "category": "achievement"
    },
    {
      "question_id": "q-2",
      "question": "What would you improve tomorrow?",
      "answer": "Go for a light run in the morning instead of staying inside all day.",
      "category": "growth"
    }
  ],
  "attachments": [
    {
      "id": "att-1",
      "type": "image",
      "url": "https://supabase.your-project.co/storage/v1/object/public/diary-media/desk_evening_study.jpg",
      "thumbnail_url": "https://supabase.your-project.co/storage/v1/object/public/diary-media/thumb_desk_study.jpg",
      "caption": "Quiet study space after the exam",
      "uploaded_at": "2026-10-04T18:30:00.000Z"
    }
  ],
  "linked_items": {
    "day_task_ids": [
      "9c0415ba-198f-48eb-a946-bb8d53448132"
    ],
    "week_task_ids": [
      "e8a93102-3c87-4348-a0c5-5d93e1a6d71b"
    ],
    "goal_ids": [
      "7f8b91a2-4c5e-49b8-a123-9f87d65c4321"
    ],
    "bucket_ids": []
  },
  "metadata": {
    "entry_number": 42,
    "quality_score": 82,
    "quality_tier": "strong",
    "points_earned": 165,
    "penalty_points": 0,
    "net_points": 165,
    "rating": 4.6,
    "progress": 33,
    "is_locked": true,
    "word_count": 34,
    "media_count": 1,
    "reflection_depth": "deep",
    "reward_package": {
      "earned": true,
      "tag_name": "Flame Chronicler",
      "reward_display_name": "Mindful Scribe",
      "tier": "flame",
      "tier_level": 2,
      "primary_color": 4294936320
    },
    "breakdown": {
      "base_points": 50,
      "writing_points": 17,
      "media_points": 5,
      "linked_points": 30,
      "sentiment_points": 85,
      "penalty_points": 0
    }
  },
  "insights": {
    "sentiment_analysis": "Predominantly positive with high cognitive clarity",
    "dominant_theme": "Discipline & Academic Growth",
    "key_takeaways": [
      "Mindfulness directly improves cognitive focus during exams"
    ],
    "growth_indicators": {
      "resilience": "high",
      "self_awareness": "exceptional"
    }
  },
  "settings": {
    "is_private": true,
    "is_favorite": true,
    "is_pinned": false,
    "font_family": "Inter",
    "theme_color": "#4F46E5"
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
    "is_visible_to_public": false
  },
  "created_at": "2026-10-04T18:45:00.000Z",
  "updated_at": "2026-10-04T18:45:00.000Z"
}
```

---

## 📐 4. Complete Calculation Rules (Plain Human Language)

### Rule 1: Standardized Quality Score (0 to 100)
Measures the depth, thoughtfulness, and evidence in the reflection:

* **Category Breakdown**:
  * **Text Richness (Up to 40 pts)**:
    * 80+ words: +40 points
    * 50 to 79 words: +32 points
    * 25 to 49 words: +24 points
    * 10 to 24 words: +15 points
    * 1 to 9 words: +8 points
  * **Attachment Evidence (Up to 25 pts)**:
    * 3 or more photos or files: +25 points
    * 2 photos or files: +20 points
    * 1 photo or file: +15 points
  * **Q&A Reflection Depth (Up to 20 pts)**:
    * 4 or more answered prompts: +20 points
    * 2 to 3 answered prompts: +15 points
    * 1 answered prompt: +10 points
  * **Linked Items & Sentiment (Up to 15 pts)**:
    * +5 points per linked Day Task, Week Task, or Goal (up to 10 points)
    * +5 points if positive sentiment is recorded
* **Plain Formula**:
  `Quality Score = Text Points + Attachment Points + Q&A Points + Linked & Sentiment Points`
  *(Clamped strictly between 0 and 100).*
* **Concrete Example**:
  * 60 words (32 pts) + 1 photo (15 pts) + 2 prompts answered (15 pts) + 1 linked task (5 pts) + positive mood (5 pts) = **72 Quality Score** (Tier: `strong`).

---

### Rule 2: Points Earned Calculation
Rewards the effort of journaling and habit consistency:

* **What gives points**:
  * **Base Reflection Bonus**: +50 points for saving valid reflection text.
  * **Media Attachments**: +5 points for each photo or media file attached.
  * **Word Count**: +0.5 points for every word written.
  * **Linked Tasks**: +10 points for each linked Day Task, Week Task, or Goal.
  * **Sentiment Bonus**: Positive emotional sentiment adds up to +100 points (`Sentiment Score × 100`).
* **Plain Formula**:
  `Raw Points = Base (50) + (5 × Media) + (0.5 × Words) + (10 × Linked Items) + (100 × Sentiment)`
  `Points Earned = Raw Points × (Consistency Score / 100)` (rounded to nearest whole number).
* **Concrete Example**:
  * Base (50 pts) + 1 photo (5 pts) + 60 words (30 pts) + 1 linked item (10 pts) + 0.8 sentiment (80 pts) = 175 Raw Points.
  * At 100% journal consistency: **175 Points Earned**.

---

### Rule 3: Composite Star Rating (1.0 to 5.0 Stars)
Combines points earned, quality depth, and attached evidence:

* **Step 1: Calculate the 3 Performance Pillars**:
  * **Points Factor (40%)**: `(Points Earned / 500) × 0.40` (capped at 0.40)
  * **Quality Factor (40%)**: `(Quality Score / 100) × 0.40`
  * **Evidence Factor (20%)**: `(Attachment Ratio) × 0.20`
* **Step 2: Add Together for Composite Performance**:
  * `Composite Performance = Points Factor + Quality Factor + Evidence Factor` (between 0.0 and 1.0)
* **Step 3: Convert to 1.0 to 5.0 Stars**:
  * `Star Rating = 1.0 + (4.0 × Composite Performance)`
  * *(Clamped strictly between 1.0 and 5.0 stars).*
* **Concrete Example**:
  * Points factor (0.25) + Quality factor (0.30) + Evidence factor (0.15) = 0.70 Composite Performance.
  * `Star Rating = 1.0 + (4.0 × 0.70) = 1.0 + 2.8 = 3.8 Stars`.

---

### Rule 4: Progress Conversion (0% to 100%)
Converts earned points into percentage progress toward the 500-point benchmark:

* **Plain Formula**:
  `Progress % = Points Earned / 5`
  *(Clamped strictly between 0% and 100%).*
* **Examples**:
  * 500 points earned = **100% Progress**.
  * 250 points earned = **50% Progress**.
  * 175 points earned = **35% Progress**.

---

## 🛡️ 5. Subscription Entitlements & Monetization Enforcement

In strict compliance with `Documentation/Subscription_And_Monetization.md` (Row 31 & Section 3), the Diary Entry module enforces tier-specific quotas across monthly entries, multimedia attachments, linked cross-module entities, AI guided questions, and deep psychological AI insights.

### A. Subscription Entitlement Matrix

| Feature / Limit | Plan 1: Free (Starter ₹0) | Plan 2: Pro (Achiever ₹49/mo) | Plan 3: Ultimate (Elite ₹99/mo) | Creator & Mentor VIP (₹199/mo) |
| :--- | :--- | :--- | :--- | :--- |
| **Monthly Entry Quota** | Up to **15 entries / month** | ✅ **Full Access (Unlimited)** | ✅ **Full Access (Unlimited)** | ✅ **Full Access (Unlimited)** |
| **Media Attachments / Entry** | Up to **2 images** *(No video/audio)* | Up to **4 media** *(Photos, Video & Audio)* | Up to **4 media** *(Photos, Video & Audio)* | Up to **4 media** *(Photos, Video & Audio)* |
| **Cross-Module Item Links** | Up to **2 linked items** | Up to **5 linked items** | ✅ **Unlimited linked items** | ✅ **Unlimited linked items** |
| **Nova AI Guided Questions** | Up to **5 questions** | Up to **7 questions** | Up to **8 questions** | Up to **8 questions** |
| **Deep AI Insights & Voice** | ❌ Disabled | ❌ Disabled | ✅ **Included** *(Deep psychological audit)* | ✅ **Included** *(Deep psychological audit)* |
| **Gamified Pro Unlocks** | 7-day verified streak &rarr; **15 Days Free Pro**<br>3 verified referrals &rarr; **30 Days Free Pro** | N/A | N/A | N/A |

### B. Multi-Layered Enforcement Architecture

1. **Repository Guard (`DiaryRepository.createEntry`)**:
   - Evaluates the user's active subscription tier from SQLite/PowerSync `user_profiles`.
   - On `Free` tier, counts entries in current calendar month (`entry_date >= YYYY-MM-01`).
   - If count $\ge 15$, rejects creation with a descriptive warning snackbar prompting Pro upgrade.
   - Note: Upsert/update operations on existing entries are exempt from blocking.

2. **UI Navigation Guards (`EntitlementGuard.canAccessDiary`)**:
   - Evaluated at both `DiaryDashboardScreen` and `DiaryListScreen` before navigating to the writing screen.
   - If a Free user has reached 15 entries, displays `PaywallBottomSheet` with upgrade paths to Pro Achiever (₹49/mo).

3. **Media & Format Guard (`EntitlementGuard.canAccessDiaryMedia`)**:
   - Enforces max 2 images for Free; blocks video/audio file selection with an upsell modal.
   - Permits up to 4 attachments (including audio voice notes and video clips) for Pro, Ultimate, and VIP users.

4. **Entity Link Guard (`EntitlementGuard.canAddDiaryLinkedItem`)**:
   - Caps linked tasks, goals, or bucket list entries to 2 (Free) or 5 (Pro).
   - Allows unlimited cross-module linking for Ultimate Elite and VIP.

5. **AI Reflection & Prompt Services**:
   - `DiaryAIService.generateAdvancedInsights`: Only executed if `hasDiaryVoiceOrAi` is true (Ultimate/VIP).
   - `DiaryAIService.generateGuidedQuestions`: Clamped dynamically to `ent.maxDiaryAiQuestions` (5 for Free, 7 for Pro, 8 for Ultimate/VIP).

6. **Notification Warning Triggers (`SubscriptionNotificationService.checkDiaryLimitsOffline`)**:
   - **Approach Warning**: Dispatched when Free user reaches **12 to 14 entries** (`subscription_diary_limit_approach`, ID 201).
   - **Limit Reached**: Dispatched upon reaching **15 entries** (`subscription_diary_limit_reached`, ID 202).
   - **Tier Exemption**: Automatically skipped for Pro, Ultimate, and VIP accounts to prevent spam.

