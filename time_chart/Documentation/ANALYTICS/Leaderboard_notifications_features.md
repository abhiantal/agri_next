# Global Leaderboard — Notifications & Features

This document provides the complete specification of all features provided by the **Global Leaderboard & Cosmic Championship** module and the exact registry of all notifications, channels, and trigger conditions.

---

## 1. Module Features

The Global Leaderboard (branded as the **Cosmic Championship Arena**) is Time Chart's premier global showcase of productivity, focus endurance, and discipline. It gathers all community members into a gamified, real-time ranked championship featuring animated trophy podiums, a 14-tier cosmic prestige hierarchy, interactive donut point breakdowns, in-card radar capability charts, and instant milestone celebration alerts.

### 1.1 Cosmic Championship Arena & Visual Presentation (`StatsScreen`)
- **Animated Constellation Canvas (`_ConstellationPainter`)**:
  - Cosmic space background rendering rotating ambient star constellations, nebula glows, and subtle grid lines.
  - Smooth 60 FPS floating particle transitions that adjust automatically to dark and light display modes.
- **Header Championship Banner**:
  - Displays tournament season status, total global participants, and user's current standing.
  - Integrated help button launching the Elite Features championship rule dialog (`FeatureInfoCard.showEliteDialog`).

### 1.2 Top 3 Trophy Podium (`_PodiumView`)
- **Interactive Rising Podium Pillars**:
  - 3D physical stage elevating the Top 3 global champions:
    - **1st Place (Gold)**: Tallest center pillar with shimmering golden crown, glowing gold halo ring, and Sovereign Champion badge.
    - **2nd Place (Silver)**: Left pillar with polished silver crown and Solar Champion badge.
    - **3rd Place (Bronze)**: Right pillar with bronze crown and Vanguard Supreme badge.
- **Podium Avatar & Identity Display**:
  - High-resolution profile avatar with animated pulse border.
  - Display name, username handle, total championship points, and current active streak.
  - One-tap interaction to view user profile or initiate a 1v1 battle challenge.

### 1.3 Global Ranking List (Ranks 4 to 100)
- **Staggered Animated Entry Cards**:
  - Smooth slide-and-fade entrance animations for ranks 4 through 100.
  - Clean card layout with high-contrast typography and subtle glassmorphism borders.
- **Rank Indicator Badges**:
  - Numerical position chip styled according to rank tier.
  - Instant indicator showing point difference required to overtake the user directly ahead.

### 1.4 14-Tier Visual Prestige Hierarchy
Every rank bracket features unique cosmic symbolism and dedicated color identities:
- **Rank 1**: 🦄 **Mystic Sentinel** (Fuchsia `#D946EF`) — Supreme Sovereign Champion
- **Rank 2**: ☀️ **Solar Champion** (Amber Gold `#F59E0B`) — Solar Titan
- **Rank 3**: 🔱 **Vanguard Supreme** (Indigo `#6366F1`) — Vanguard Leader
- **Rank 4**: 💠 **Ice Icon** (Cyan `#06B6D4`) — Frost Vanguard
- **Rank 5**: 💫 **Godsend Alpha** (Yellow `#EAB308`) — Cosmic Prodigy
- **Rank 6**: 🔮 **Amethyst Mystic** (Purple `#9333EA`) — Master Mystic
- **Rank 7**: 🌿 **Emerald Sage** (Emerald `#10B981`) — Ancient Sage
- **Rank 8**: 🛡️ **Sapphire Knight** (Royal Blue `#2563EB`) — Blue Knight
- **Rank 9**: ⚔️ **Crimson Blade** (Crimson Red `#DC2626`) — Elite Striker
- **Rank 10**: 🛡️ **Obsidian Guard** (Slate `#1E293B`) — Iron Bastion
- **Ranks 11–25**: 🐉 **Legend Unbound** (Forest Green `#15803D`) — Mythic Contender
- **Ranks 26–50**: 🏹 **Master Tactician** (Amber `#F59E0B`) — High Tactician
- **Ranks 51–100**: 🐲 **Dragon Vanguard** (Green `#16A34A`) — Elite Vanguard
- **Ranks 101+**: ⭐ **Contender** (Steel Gray `#64748B`) — Striving Challenger

### 1.5 Per-Entry Productivity Insights
- **Points Donut Breakdown**:
  - Mini circular donut chart illustrating the user's point composition: Day Tasks (Cyan), Weekly Sprints (Blue), Long Goals (Purple), and Bucket List experiences (Amber).
- **Streak Flame Indicator**:
  - Live active streak counter with flame animation and longest-streak badge.
- **Average Performance Ratings**:
  - Star rating badge (0.0 to 5.0) reflecting thoroughness and consistency of task feedback reviews.
- **Progress Completion Meter**:
  - Horizontal progress bar displaying all-time completion rate percentage.

### 1.6 Expandable Radar Charts & Deep-Dive Inspection
- **In-Card 6-Axis Radar Visualizer**:
  - Tapping any leaderboard entry expands a detailed card inspection drawer.
  - Renders a multi-axis radar chart showing the user's balance across Tasks, Goals, Buckets, Habits, Streaks, and Diary Consistency.
- **Comparative Assessment**:
  - Visually evaluate whether a top competitor's points stem from high task volume or balanced multi-domain lifestyle mastery.

### 1.7 Gamified Scratch Cards & Reward Accolades
- **Reward Scratch Card Integration (`RewardScratchCard`)**:
  - Users achieving major leaderboard milestones unlock gamified scratch cards.
  - Interactive scratching mechanic revealing bonus badge tokens and cosmetic profile borders.
- **Profile Badge Display (`ProfileBadgeWidget`)**:
  - Verified badges and subscription status tags (Free, Pro, Ultimate, VIP, Mentor) displayed inline beside user handles.

### 1.8 Sticky "My Rank" Bottom Action Bar
- **Persistent Position Bar**:
  - Anchored at the bottom of the screen regardless of scroll position.
  - Shows current logged-in user's avatar, active rank number, total points, and current tier badge.
- **Point Gap Calculator**:
  - Live metric showing exact points needed to claim the next rank position (e.g., *"140 pts to overtake #13"*).
- **1-Tap Jump to My Position**:
  - Tapping the bottom bar auto-scrolls the list directly to the user's highlighted card in the rankings.

### 1.9 Search, Discovery & Filtering Suite
- **Debounced Universal Search (`CustomTextField`)**:
  - Real-time search by username, display name, school/organization, or geographic location.
- **Filter Tabs**:
  - `Global`: All community members worldwide.
  - `Following`: Compete strictly against users you follow.
  - `Organization`: Filter by shared university, company, or study academy.
  - `Tier Brackets`: Filter to view specific rank tiers (e.g. Top 10, Legends, Masters).

### 1.10 Social & Battle Integration
- **Direct User Profile Navigation**:
  - Tapping competitor avatars navigates seamlessly to `UserProfileScreen`.
- **1-Tap Battle Challenge**:
  - Direct CTA button on competitor cards allowing users to instantly invite that competitor into a 1v1 Battle Arena face-off.

### 1.11 Privacy & Visibility Architecture
- **Public Profile Guard**:
  - Respects `user_profiles.is_profile_public` flag. Users who opt out of public visibility are excluded from public lists without compromising their private points.

### 1.12 Offline Caching & State Synchronization
- **PowerSync SQLite Engine**:
  - Cached leaderboard snapshots load instantly on offline launch.
- **Optimistic State Updates**:
  - `UserStatsProvider` locally increments user points when focus sessions finish, updating local rank position immediately before server round-trips.

---

## 2. Notifications & Trigger Conditions

### 2.1 Notification Channel Configuration
- **Channel ID**: `leaderboard_alerts`
- **Channel Name**: `Global Leaderboard Milestones`
- **Channel Description**: High-priority alerts for entering the global Top 100, reaching the #1 crown, entering Top 10, or achieving major rank jumps.
- **Importance**: `Importance.high`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_leaderboard_notification`
- **Large Icon**: `@drawable/brand_logo`

---

### 2.2 Notification Registry & Exact Conditions

| Notification Type | Milestone Subtype | Target Screen | Preconditions & Trigger Logic | Invalidation / Dismissal Condition |
| :--- | :--- | :--- | :--- | :--- |
| `leaderboard_top_100` | `entered_top_100` | `/leaderboard` (`StatsScreen`) | 1. User's previous rank was $> 100$ or NULL.<br>2. New rank $\le 100$ and `total_points > 0`.<br>3. Cooldown: No rank alert sent within last 1 hour. | Dismissed on tap or navigation to leaderboard. |
| `leaderboard_top_100` | `rank_1` | `/leaderboard` (Crown Modal) | 1. New rank is **#1** globally.<br>2. Previous rank was $> 1$ or NULL.<br>3. Celebrates the user taking the global championship crown. | Cleared upon viewing celebration modal. |
| `leaderboard_top_100` | `top_10` | `/leaderboard` | 1. New rank $\le 10$ and previous rank was $> 10$.<br>2. Celebrates advancing into the elite Top 10 tier. | Dismissed on tap. |
| `leaderboard_top_100` | `improved_10` | `/leaderboard` | 1. User is already inside the Top 100.<br>2. Rank improved by at least 10 positions ($\text{old\_rank} - \text{new\_rank} \ge 10$).<br>3. Suppressed for small single-rank shuffles. | Dismissed on tap. |

*Note: Rank drops (e.g. falling from #2 to #5) or minor 1-rank fluctuations will NEVER trigger a notification.*

---

### 2.3 Unified Notification Content & Format

All Leaderboard notifications follow client-side rendering via `NotificationContentBuilder` and Nova voice TTS:
- **Title Format**: `🏆 Leaderboard · Top 100`
- **Body & Copy Rules**:
  - `entered_top_100`: `"Incredible achievement! You broke into the Global Top 100 at rank #{Rank}! Keep climbing!"`
  - `rank_1`: `"👑 You are now #1 in the World! The supreme productivity champion!"`
  - `top_10`: `"🔥 Outstanding focus! You just entered the elite Global Top 10 at rank #{Rank}!"`
  - `improved_10`: `"🚀 Great momentum! You surged forward {JumpCount} positions to rank #{Rank}!"`
- **Data Payload**:
  - Always includes `screen: "/leaderboard"`, `rank`, `milestone_type`, `target_id: user_id`, and `points` for instant deep-linking and highlight-scrolling to the user's card.

