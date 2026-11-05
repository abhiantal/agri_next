# Reward Tags Documentation

The **Reward Tags** system is the universal gamification and achievement engine for TimeChart. It tracks, calculates, and celebrates user progress across all application modules: Daily Tasks, Weekly Tasks, Long-term Goals, Bucket List, Diary Entries, the central Dashboard, and Global Leaderboard Rankings.

---

## 📁 Source Directory Map

All reward tags infrastructure is encapsulated inside [lib/reward_tags/](file:///d:/flutter_projects/time_chart/lib/reward_tags):

| File | Purpose | Description |
| :--- | :--- | :--- |
| [reward_enums.dart](file:///d:/flutter_projects/time_chart/lib/reward_tags/reward_enums.dart) | Data Enums & Extensions | Defines all 28 `RewardTier` levels, `RewardColor` hex palettes, and `RewardSource` origins. |
| [reward_config.dart](file:///d:/flutter_projects/time_chart/lib/reward_tags/reward_config.dart) | Registry & Dynamic Text | Contains `kTierRegistry` metadata (points, names, emojis) and `RewardTextEngine` dynamic message generators. |
| [reward_manager.dart](file:///d:/flutter_projects/time_chart/lib/reward_tags/reward_manager.dart) | Calculation Engine | Central deterministic logic, `RewardPackage` model serialization, source-specific factory methods, and caching. |
| [reward_scratch_card.dart](file:///d:/flutter_projects/time_chart/lib/reward_tags/reward_scratch_card.dart) | Interactive UI Components | `PremiumRewardBox` thumbnail widget and `PremiumScratchCardPopup` full-screen interactive scratch-and-reveal experience. |
| [animated_reward_emoji.dart](file:///d:/flutter_projects/time_chart/lib/reward_tags/animated_reward_emoji.dart) | Visual FX & Animations | Renders multi-layer rotating halo rings, pulsating glowing auras, and animated emojis per tier. |

---

## 🏆 1. Complete 28-Tier Reward Registry

The application defines **28 distinct reward tiers** partitioned into three operational categories:
1. **Core Tiers (Levels 1–8)**: Individual task/goal progression.
2. **Dashboard Tiers (Levels 9–15)**: Aggregated multi-module consistency and momentum.
3. **Global Rank Tiers (Levels 16–28)**: Top leaderboard positioning worldwide.

---

### 1.1 Core Reward Tiers (Levels 1–8)

Used by: **Daily Tasks**, **Weekly Tasks**, **Long Goals**, **Bucket List**, and **Diary**.

| Level | Enum Key | Tag Name | Power Word | Emoji | Points | Hex Color | Color Name | Archetype / Theme |
| :---: | :--- | :--- | :--- | :---: | :---: | :---: | :--- | :--- |
| **1** | `spark` | First Spark | Ignited | ✨ | 10 | `#3B82F6` | Bright Blue | Ignition & First Step |
| **2** | `flame` | Rising Flame | Consistent | 🔥 | 20 | `#94A3B8` | Slate Silver | Early Consistency |
| **3** | `ember` | Deep Ember | Disciplined | 🌿 | 35 | `#10B981` | Emerald Green | Growing Discipline |
| **4** | `blaze` | Full Blaze | Unstoppable | ⚡ | 50 | `#F97316` | Vivid Orange | Peak Momentum |
| **5** | `crystal` | Crystal Mind | Expert | 💎 | 75 | `#1D4ED8` | Royal Blue | Precision Execution |
| **6** | `prism` | Prism Master | Masterful | 🏆 | 100 | `#F8FAFC` | Platinum White | Multi-Dimensional Mastery |
| **7** | `radiant` | Radiant Force | Champion | 👑 | 150 | `#F59E0B` | Amber Gold | Championship Radiance |
| **8** | `nova` | Nova Legend | Legendary | 🌟 | 250 | `#BE123C` | Rose Crimson | Pinnacle of Excellence |

---

### 1.2 Dashboard Aggregated Tiers (Levels 9–15)

Evaluated by the central **Dashboard** analyzing overall account health, multi-module execution, current streak, and recent point velocity.

| Level | Enum Key | Tag Name | Power Word | Emoji | Points | Hex Color | Qualification Summary |
| :---: | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **9** | `dashboardBronze` | Luck Guardian | Fortuitous | 🍀 | 100 | `#10B981` | Rewards ≥ 1, Completion ≥ 40%, Rating ≥ 2.0★ |
| **10** | `dashboardSilver` | Comet Sentinel | Vigilant | ☄️ | 150 | `#38BDF8` | Score ≥ 55, Rewards ≥ 3, Streak ≥ 3, Completion ≥ 60%, 2+ Task Types |
| **11** | `dashboardGold` | Golden Phoenix | Ascended | 🔱 | 200 | `#EAB308` | Score ≥ 70, Rewards ≥ 4, Streak ≥ 7, Completion ≥ 70%, 2+ Task Types |
| **12** | `dashboardPlatinum` | Platinum Oracle | Enlightened | 🔮 | 300 | `#94A3B8` | Score ≥ 85, Rewards ≥ 5, Streak ≥ 10, Completion ≥ 75%, 3+ Task Types |
| **13** | `dashboardDiamond` | Diamond Sovereign | Regal | 💎 | 400 | `#2563EB` | Score ≥ 105, Rewards ≥ 6, Streak ≥ 14, Completion ≥ 80%, 3+ Task Types |
| **14** | `dashboardOmega` | Omega Ascendant | Transcendent | Ω | 500 | `#7C3AED` | Score ≥ 115, Rewards ≥ 7, Streak ≥ 21, Completion ≥ 85%, 4 Task Types |
| **15** | `dashboardApex` | Apex Eternal | Immortal | ⚜️ | 750 | `#F59E0B` | Score ≥ 125, Rewards ≥ 8, Streak ≥ 30, Completion ≥ 90%, 4 Task Types |

---

### 1.3 Global Rank Tiers (Levels 16–28)

Dynamic placement tags awarded based on the user's verified position on the **Global Leaderboard**.

| Level | Enum Key | Tag Name | Power Word | Emoji | Points | Hex Color | Placement Target |
| :---: | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **16** | `rankElite` | Dragon Vanguard | Exceptional | 🐲 | 200 | `#16A34A` | Global Top 100 |
| **17** | `rankMaster` | Master Tactician | Strategic | 🏹 | 300 | `#F59E0B` | Global Top 50 |
| **18** | `rankLegend` | Legend Unbound | Mythic | 🐉 | 400 | `#15803D` | Global Top 20 |
| **19** | `rank10` | Obsidian Guard | Unbreakable | 🛡️ | 500 | `#1E293B` | Rank #10 Global |
| **20** | `rank9` | Crimson Blade | Fierce | ⚔️ | 550 | `#DC2626` | Rank #9 Global |
| **21** | `rank8` | Sapphire Knight | Noble | 🛡️ | 600 | `#2563EB` | Rank #8 Global |
| **22** | `rank7` | Emerald Sage | Wise | 🌿 | 650 | `#10B981` | Rank #7 Global |
| **23** | `rank6` | Amethyst Mystic | Arcane | 🔮 | 700 | `#9333EA` | Rank #6 Global |
| **24** | `rank5` | Godsend Alpha | Celestial | 💫 | 750 | `#EAB308` | Rank #5 Global (Verified) |
| **25** | `rank4` | Ice Icon | Dominant | 💠 | 800 | `#06B6D4` | Rank #4 Global (Verified) |
| **26** | `rank3` | Vanguard Supreme | Omnipotent | 🔱 | 1000 | `#6366F1` | Rank #3 Global (Verified) |
| **27** | `rank2` | Solar Champion | Radiant | ☀️ | 1250 | `#F59E0B` | Rank #2 Global (Verified) |
| **28** | `rank1` | Mystic Sentinel | Unmatched | 🦄 | 1500 | `#D946EF` | Rank #1 Global (Verified Champion) |

---

## ⚙️ 2. Core Calculation Engine (`RewardManager`)

The calculation engine in [RewardManager.calculate()](file:///d:/flutter_projects/time_chart/lib/reward_tags/reward_manager.dart#L197) is deterministic, on-device, and equipped with an LRU cache (capped at 500 entries) to guarantee instant UI rendering without stutter.

### 2.1 Core Tier Qualification Thresholds

Every tier in Core Progression evaluates 7 distinct metrics simultaneously:

| Tier | Min Progress | Min Rating | Min Points | Min Days | Min Consistency | Additional Criteria |
| :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **Spark** | ≥ 60% | ≥ 2.0★ | — | — | — | Baseline completion |
| **Flame** | ≥ 70% | ≥ 3.0★ | ≥ 20 pts | ≥ 3 days | — | Building initial habit |
| **Ember** | ≥ 80% | ≥ 3.5★ | ≥ 30 pts | — | ≥ 70% | Established discipline |
| **Blaze** | ≥ 88% | ≥ 4.0★ | ≥ 45 pts | ≥ 14 days | — | Or Task Stack ≥ 3 weeks |
| **Crystal** | ≥ 92% | ≥ 4.2★ | ≥ 60 pts | ≥ 21 days | ≥ 85% | High execution standard |
| **Prism** | ≥ 95% | ≥ 4.5★ | ≥ 75 pts | ≥ 30 days | ≥ 90% | ≥ 3 hours/day (or flexible) |
| **Radiant** | ≥ 97% | ≥ 4.7★ | ≥ 85 pts | ≥ 45 days | ≥ 95% | ≥ 4 hrs/day + On-Time completion |
| **Nova** | ≥ 99% | ≥ 4.9★ | ≥ 95 pts | ≥ 60 days | ≥ 98% | ≥ 5 hrs/day + On-Time completion |

---

## 🔌 3. Module-Specific Factory Methods

[RewardManager](file:///d:/flutter_projects/time_chart/lib/reward_tags/reward_manager.dart) provides purpose-built factory methods tailored to each module's data contracts:

### 3.1 Daily Tasks (`RewardManager.forDayTask`)
- **Qualification Criteria**:
  1. Task must be marked **complete** (`isComplete == true`).
  2. Task must not be **overdue** (`isOverdue == false`).
  3. Minimum **2 feedback entries** logged (`feedbackCount >= 2`).
  4. Minimum **1 text reflection** entry (`hasText == true`).
  5. Timeline commitment of at least **1 hour** (`timelineHours >= 1`).
  6. Net points must be positive (`netPoints > 0`).
  7. No AI verification penalty failure (`aiPenaltyApplied != true`).
- If any criterion fails, `RewardPackage.empty(reason: ...)` is returned explaining the exact missing prerequisite.

### 3.2 Weekly Tasks (`RewardManager.forWeekTaskDay` & `forWeekTaskSummary`)
- **Daily Progress**: Feedbacks grant +5 points each; text notes grant +10 points. If uncompleted without feedback, a -50 penalty is factored in.
- **Weekly Summary**: Aggregates points, ratings, and total active hours across only active/completed scheduled days, preventing future unfilled days from depressing the weekly rating.

### 3.3 Long-Term Goals (`RewardManager.forLongGoal`)
- Iterates across weekly log feedback arrays.
- Grants +5 points for each media feedback upload and +10 points for text entries.
- Calculates progress against `totalWeeks` and `completedWeeks` with stacked momentum.

### 3.4 Bucket List (`RewardManager.forBucket`)
- Calculates checklist item completion ratio: `(done / total) * 100`.
- Aggregates individual checklist item points on completion.

### 3.5 Diary Module (`RewardManager.forDiary`)
- Calculates single-entry reflection rewards using reflection depth, progress score, and qualitative rating.

### 3.6 Dashboard Composite Score (`RewardManager.forDashboardSummary`)
The dashboard aggregates overall progress into a weighted composite score (0–140):
- **Completion Rate (22%)**: Weighted 40% all-time, 30% weekly, 30% today.
- **Quality Score (20%)**: Average rating scaled from 1.0–5.0★.
- **Reward Count (15%)**: Total badges unlocked scaled to 15.
- **Consistency / Streak (13%)**: Exponential curve rewarding streaks up to 30+ days.
- **Progress Score (10%)**: Average progress percentage across all active tasks.
- **Diversification (7%)**: Balanced activity across Daily, Weekly, Goals, and Bucket lists.
- **Recent Momentum Bonus (up to +20)**: Today's points (max 10) + Weekly points (max 10).
- **Leaderboard Rank Bonus (up to +30)**: Rank 1 grants +30 bonus score, Top 3 grants +25, Top 5 grants +20, Top 10 grants +15.

---

## 📦 4. Data Model & Serialization (`RewardPackage`)

The single data model transmitted between services, state providers, and UI widgets:

```dart
class RewardPackage {
  final bool earned;
  final RewardTier tier;
  final String? rewardColor;     // Hex color string (e.g., "#3B82F6")
  final String tagName;         // e.g., "Full Blaze"
  final String tagReason;       // Dynamic generation description
  final int points;             // Points awarded
  final RewardSource source;    // dayTask, weekTask, longGoal, etc.
  final String suggestion;      // Dynamic advice for next tier
  final DateTime calculatedAt;  // UTC calculation timestamp
}
```

### JSON Serialization Contract
Matches the backend API and AI recommendation payloads:
```json
{
  "earned": true,
  "tier": "blaze",
  "tierLevel": 4,
  "rewardColor": "#F97316",
  "tagName": "Full Blaze",
  "tagReason": "⚡ FULL BLAZE on Daily Task — Blazing performance! 14 days at 90% progress and 4.2★ rating.",
  "points": 50,
  "source": "dayTask",
  "suggestion": "💎 Crystal clear! Target 95%+, 4.5★, 30+ days for Prism Master!",
  "calculatedAt": "2026-10-31T02:30:00.000Z"
}
```

---

## 🎨 5. UI Widgets & Reveal Mechanics

### 5.1 PremiumRewardBox
- Located in: [lib/reward_tags/reward_scratch_card.dart](file:///d:/flutter_projects/time_chart/lib/reward_tags/reward_scratch_card.dart#L26).
- Compact thumbnail container with multi-controller animation loop:
  - **Floating animation**: Gentle sinusoidal Y-offset float (2600ms).
  - **Shimmer sweep**: Diagonal linear gradient sheen across the badge (1800ms).
  - **Pulsing halo**: Subtle scale breathing (1400ms) when unscratched.
- Stores scratch state per task in local `SharedPreferences` (`scratched_${taskId}_${taskType}`).

### 5.2 PremiumScratchCardPopup
- Full-screen modal popup triggered on box tap.
- **Real-Time Scratch Canvas**: Custom painter tracking finger path strokes with translucent grey scratch coating.
- **32% Auto-Reveal Threshold**: When scratch coverage exceeds 32%, the remaining coating clears automatically with a rewarding pop animation.
- **Instant Reveal Button**: Appears after 10% scratched for users who prefer skipping the manual gesture.
- **Celebration Effects**:
  - Haptic feedback pulses (`HapticFeedback.heavyImpact`).
  - Tier-colored particle bursts and confetti showers.
  - Multi-tier dynamic suggestion card showing exact criteria required to level up.

### 5.3 AnimatedRewardEmoji
- Located in: [lib/reward_tags/animated_reward_emoji.dart](file:///d:/flutter_projects/time_chart/lib/reward_tags/animated_reward_emoji.dart).
- Pure Flutter vector painter rendering tier-specific multi-layer effects:
  - Multi-stop outer and inner glow rings.
  - Continuous counter-rotating aura rings.
  - Tier-calibrated scale pulsing and subtle floating wobbles.
- 100% offline and asset-free, relying on native Canvas drawing and Unicode emojis.
