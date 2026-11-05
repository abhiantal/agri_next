# Competition & Battle Challenges — Notifications & Features

This document provides the complete specification of all features provided by the **Competition & Battle Arena** module and the exact registry of all notifications, channels, and trigger conditions.

---

## 1. Module Features

The Competition module (branded as **Battle Arena**) is Time Chart's premier gamified accountability engine. It transforms personal task completion, goal tracking, and daily focus into live head-to-head battles and multi-competitor showdowns. Users challenge friends, study partners, or community members to productivity face-offs backed by live metrics, animated charts, radar capability maps, and instant ranking alerts.

### 1.1 Battle Arena & Multi-View Navigation Architecture
- **Main Battle Arena Dashboard (`CompetitionOverviewScreen`)**:
  - Central battle command center displaying active challenge metrics and competitor standings.
  - Global Competition Stats card showing total battle points, combined rewards earned, average completion rates, and highest active streaks.
  - Multi-competitor score comparison bar chart with interactive taps routing to detailed comparison views.
  - Competitor Avatar Strip displaying active competitors with live rank badges (#1, #2, #3, etc.) and quick-add buttons.
  - Global Progress matrix breaking down Task, Goal, Bucket List, and Diary completion.
  - Recent battle activity timeline tracking latest milestone completions by participants.
- **1v1 Deep-Dive Face-Off View (`CompetitionDetailScreen`)**:
  - Dedicated head-to-head comparison screen between the user and any chosen competitor.
  - `EpicBattleHeader`: High-impact face-off layout featuring both profile avatars, custom battle titles, and live rank chips.
  - `LiveScoreProgress`: Tug-of-war visual score bar comparing user total points against competitor score with point differential.
  - `CategoryTabBar`: Tabbed category filter toggling between **Overall**, **Tasks**, **Goals**, **Buckets**, **Diary**, and **Streaks**.
  - Dynamic radar capability graph comparing 6 performance dimensions simultaneously.
  - Dual progress rings displaying circular task completion comparisons.
  - Comprehensive metric cards comparing daily task completion rate, weekly sprints, active goals, mood scores, and total rewards with victory crown icons for leaders.
- **Multi-Competitor Matrix (`MyCompetitionDataScreen`)**:
  - Side-by-side comparative dashboard displaying the user against all competitors in the challenge simultaneously.
  - Multi-bar comparison charts rendering score breakdowns across all participants.
  - Interactive Battle Leaderboard with real-time podium placements and expandable metric tables.
- **Competitions Directory (`CompetitionsListScreen`)**:
  - Full list of all active and past battles the user has participated in or created.
  - Displays competitor names, avatars, and overall productivity progress percentage.

### 1.2 Competitor Management & Discovery
- **Add Competitor Bottom Sheet (`AddCompetitorSheet`)**:
  - Debounced search bar querying users across the community by username or display name.
  - Real-time search results showing user avatar, verified checkmarks, and global ranks.
  - 1-Tap Toggle Action: Instantly add or remove users from the active battle via `toggle_battle_competitor`.
  - Live slot indicator showing remaining empty slots based on subscription tier (e.g., "Slot 2 of 2").
  - Upgrade CTA button displayed when attempting to add members beyond active tier limits.
- **Competitor Removal & Forfeit**:
  - Challenge owners can remove competitors directly from the 1v1 detail screen with confirmation dialogs.
  - Automatically recalculates in-battle ranks and reallocates slot positions upon competitor departure.
- **User Profile Navigation**:
  - Tapping competitor avatars anywhere in the module opens their full public profile (`UserProfileScreen`).

### 1.3 Interactive Charts & Data Visualizations
- **Multi-Axis Radar Comparison Chart (`RadarChartWidget`)**:
  - Visualizes 6 core productivity axes: Tasks, Goals, Buckets, Habits, Streaks, and Diary Consistency.
  - Overlays user's performance polygon against the competitor's polygon with distinct color fills and transparent gradients.
- **Score Comparison Bar Chart (`BarComparisonChart`)**:
  - Grouped bar chart comparing total scores across all battle participants.
  - Tapping on the user bar opens `MyCompetitionDataScreen`; tapping competitor bars opens `CompetitionDetailScreen`.
- **Category Deep-Dive Charts (`CategoryComparisonChart`)**:
  - Category-specific bar visualizations for daily task count, weekly milestones, goal progress, and streak longevity.
- **Live Tug-of-War Score Tracker (`LiveScoreProgress`)**:
  - Dual-colored segmented progress bar illustrating the live point share between two competing users.
- **Dual Progress Rings (`DualProgressRings`)**:
  - Concentric circular meters displaying user vs competitor completion rates with animated entry transitions.

### 1.4 Detailed Metric Comparison Cards
- **Task Metrics**: Daily tasks completed vs total scheduled, weekly sprint milestone completion, and on-time feedback rates.
- **Goal Metrics**: Active long-term goals, completed milestones, and overall progress percentage.
- **Bucket List Metrics**: Bucket items conquered, pending bucket experiences, and category distribution.
- **Diary & Reflection Metrics**: Journal entries logged, average emotional mood rating (1.0 to 5.0), and predominant mood emojis.
- **Streak & Consistency Metrics**: Current active daily streak, longest all-time streak, and consistency stability scores.
- **Points Breakdown Table**: Explicit breakdown of points earned from Day Tasks, Weekly Tasks, Goals, Buckets, and Streak multipliers.

### 1.5 Battle Leaderboards & Podium
- **Live In-Battle Rankings**:
  - Real-time placement from #1 to #6 calculated automatically via `_update_competition_ranks`.
  - Gold (#1), Silver (#2), and Bronze (#3) medal badges with distinct color themes and shimmer effects.
  - Point gap indicators showing exact points required to overtake the next higher rank.
- **Global Rank Cross-Referencing**:
  - Cross-references each competitor's global standing on the global leaderboard alongside their battle rank.

### 1.6 Gamified Certificates & Victory Accolades
- **Battle Certificate Generator (`CertificateService`)**:
  - Allows battle winners to generate and export official high-resolution achievement certificates.
  - Custom victory cards with participant names, battle duration, final scores, and date stamps.
  - One-tap sharing to social feeds, Instagram stories, or chat study squads.

### 1.7 Security & Privacy Lock (Battle PIN Protection)
- **Module Lock Integration (`SecurityService`)**:
  - Users can lock the Battle Arena behind a 4-digit PIN or biometric fingerprint / Face ID.
  - Fully integrated with `PinEntryScreen` preventing unauthorized viewing of competitive stats.
  - Preserves privacy of task completion and journal reflections from casual observers.

### 1.8 Subscription Limits & Monetization Guards
- **Active Battle Creation Limits**:
  - Free Starter: 1 active competition at a time.
  - Pro Tier: Up to 3 active competitions simultaneously.
  - Ultimate / VIP: Unlimited concurrent competitions.
- **Competitor Slot Capacity**:
  - Free Starter: 1 competitor (1v1 face-off).
  - Pro Tier: 2 competitors (1v2, 3 total participants).
  - Ultimate / Creator VIP: Up to 5 competitors (6 total participants in battle arena).
- **Entitlement Guards (`EntitlementGuard`)**:
  - Restricts deep-dive views and competitor additions based on active subscription tier with upgrade paywall prompts.

### 1.9 Animations, Visual FX & Futuristic Aesthetics
- **Dynamic Background Painter (`_BackgroundPainter`)**:
  - Animated canvas rendering ambient rotating radial gradients and subtle grid lines.
- **Competition Animation Mixin (`CompetitionAnimationMixin`)**:
  - Floating element animations, pulsing glow effects, and staggered slide-up entry transitions.
- **Shimmer Text Effects (`ShimmerText`)**:
  - Gradient shifting text for battle titles, winner announcements, and high-rank tags.

---

## 2. Notifications & Trigger Conditions

### 2.1 Notification Channel Configuration

#### A. Competition Alerts Channel
- **Channel ID**: `competition_alerts`
- **Channel Name**: `Battle Arena & Challenges`
- **Channel Description**: Real-time alerts for battle invitations, rank drops, daily battle status, and match victories.
- **Importance**: `Importance.max`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_competition_notification`
- **Large Icon**: `@drawable/brand_logo`

#### B. Leaderboard Alerts Channel
- **Channel ID**: `leaderboard_alerts`
- **Channel Name**: `Global Leaderboard Milestones`
- **Channel Description**: Notifications for entering the global Top 100 or achieving major leaderboard rank leaps.
- **Importance**: `Importance.high`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_leaderboard_notification`

---

### 2.2 Notification Registry & Exact Conditions

| Notification Type | Trigger Event / Source | Target Screen | Preconditions & Trigger Logic | Invalidation / Dismissal Condition |
| :--- | :--- | :--- | :--- | :--- |
| `competition_added_as_member` | User added to a battle challenge (`battle_challenges` table) | `competitions` (`CompetitionOverviewScreen`) | 1. User ID added to `member1_id` through `member5_id`.<br>2. Challenge `status = 'active'`.<br>3. Target user is not the challenge owner. | Dismissed when user opens the battle arena. |
| `competition_no_opponents` | Daily cron worker at 7:00 PM local time (`ends_at > NOW()`) | `competitions` | 1. Challenge is `active`.<br>2. Owner has 0 competitors added (`member1_id` through `member5_id` are all NULL).<br>3. Notified at most once per calendar day (`last_no_opponents_notified_date < CURRENT_DATE`). | Cleared when owner adds at least one competitor. |
| `competition_empty_slots` | Daily cron worker at 7:00 PM local time | `competitions` | 1. Challenge owner is Ultimate or VIP tier.<br>2. Challenge has between 1 and 4 competitors (< 5 max slots).<br>3. Nudges creator to invite more members to fill the arena. | Cleared when slots reach 5 or challenge ends. |
| `competition_going_to_lose` | Real-time trigger on `battle_challenges` update | `competitions` (`CompetitionDetailScreen`) | 1. Trigger `trg_notify_competition_rank_changed` detects `new_rank > old_rank`.<br>2. User's rank dropped behind another competitor.<br>3. Real-time alert to motivate immediate task completion. | Cleared upon tapping or when user regains higher rank. |
| `competition_won` | Final battle outcome at 7:00 PM local on `ends_at` | `competitions` (Victory Celebration Modal) | 1. Challenge reached scheduled `ends_at` date.<br>2. User finished in **Rank #1** (`competition_rank = 1`).<br>3. Challenge transitions to `status = 'completed'`. | Dismissed upon viewing certificate or victory dialog. |
| `competition_lost` | Final battle outcome at 7:00 PM local on `ends_at` | `competitions` | 1. Challenge reached scheduled `ends_at` date.<br>2. User finished with rank > 1 (`competition_rank > 1`).<br>3. Challenge transitions to `status = 'completed'`. | Dismissed on tap. |
| `leaderboard_top_100` | User enters or advances in global Top 100 (`performance_analytics`) | `/leaderboard` (`LeaderboardScreen`) | 1. `new_rank <= 100` and `points > 0`.<br>2. First time entering Top 100, OR reached #1, OR reached Top 10, OR improved by 10+ positions.<br>3. Cooldown: Max 1 rank notification per 1 hour window. | Dismissed on tap. |

---

### 2.3 Unified Notification Content & Format

All Competition & Leaderboard notifications follow client-side rendering via `NotificationContentBuilder` and Nova voice TTS:
- **Title Format**:
  - Battle Challenges: `⚔️ Battle Arena · {Title}`
  - Global Leaderboard: `🏆 Leaderboard · Top 100`
- **Body & Copy Rules**:
  - `competition_added_as_member`: `"{OwnerName} challenged you to a battle: \"{Title}\". Tap to accept the challenge!"`
  - `competition_no_opponents`: `"Your battle \"{Title}\" has no opponents yet! Invite a friend to start competing."`
  - `competition_empty_slots`: `"You have empty competitor slots in \"{Title}\". Invite up to 5 friends to maximize the arena!"`
  - `competition_going_to_lose`: `"Watch out! A competitor just overtook your rank in \"{Title}\". Log your tasks to regain #1!"`
  - `competition_won`: `"🏆 Victory! You finished #1 in \"{Title}\"! Tap to view your Winner Certificate."`
  - `competition_lost`: `"Match concluded! You finished rank #{Rank} in \"{Title}\". Great effort — train up for the next sprint!"`
  - `leaderboard_top_100` (Entered): `"Incredible! You just entered the Global Top 100 at rank #{Rank}!"`
  - `leaderboard_top_100` (Rank 1): `"👑 You are now #1 on the Global Leaderboard! Unstoppable consistency!"`
  - `leaderboard_top_100` (Top 10): `"🔥 Outstanding performance! You climbed into the elite Global Top 10 (Rank #{Rank})!"`
- **Data Payload**:
  - Includes `battle_id`, `target_id`, `rank`, `screen: "competitions"`, `owner_id`, and `milestone_type` for instantaneous deep-linking directly into the battle comparison or leaderboard stage.

