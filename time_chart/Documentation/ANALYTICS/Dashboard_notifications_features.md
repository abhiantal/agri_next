# Performance Dashboard & Analytics — Notifications & Features

This document provides the complete specification of all features provided by the **Performance Dashboard & Analytics** module and the exact registry of all notifications, channels, and trigger conditions.

---

## 1. Module Features

The Dashboard & Analytics module is Time Chart's central command station for personal intelligence, performance metrics, emotional tracking, habit consistency, and executive reporting. It consolidates activity across Day Tasks, Weekly Sprints, Long-Term Goals, Bucket Lists, and Daily Reflections into a unified, lightning-fast dashboard equipped with circadian productivity clocks, multi-page PDF executive report generation, and AI psychological burnout analysis.

### 1.1 Performance Dashboard Command Center (`DashboardHomeScreen`)
- **Executive Header Bar**:
  - Displays user profile avatar, verified creator badge, current global rank, and all-time total points.
  - Quick action to export multi-page Executive PDF Report or generate achievement certificates.
  - Pull-to-refresh action triggering on-demand recalculation via `refresh_performance_analytics`.
- **Top Metrics Grid**:
  - Total Points Earned with week-over-week performance delta badges (+% / -%).
  - Global Leaderboard Rank cross-reference (#1 to Top 100).
  - Overall Task Completion Rate percentage.
  - Current Active Day Streak counter with flame indicator.
- **Modular Dashboard Sections**:
  - Tap any card to navigate to dedicated deep-dive screens: Today's Agenda, Global Overview, Active Portfolio, Progress History, Weekly History, Categories, Mood & Wellbeing, Streaks, Rewards, and Recent Activity.
- **Skeleton Shimmer Loading**:
  - High-fidelity shimmer skeleton cards (`SkeletonWidgets`) displayed during initial data fetch to prevent layout shifts.

### 1.2 Today's Live Focus & Circadian Productivity Clock (`TodayDetailScreen`, `ProductivityClock`)
- **24-Hour Circadian Productivity Dial (`ProductivityClock`)**:
  - Visual 24-hour circular analog dial representing today's scheduled focus sessions.
  - Color-coded wedges mapping scheduled tasks, active focus sessions, completed milestones, and break periods throughout the day.
  - Highlights peak cognitive focus hours and evening wind-down zones.
- **Today's Real-Time Agenda**:
  - Chronological list of scheduled Day Tasks with start/end timestamps and priority indicators.
  - Weekly Tasks due today with sprint checkpoint reminders.
  - Active bucket list checklist items scheduled for today.
  - Today's Daily Reflection status: Shows logged mood emoji, mood rating (1–10), and word count, or prompts immediate journaling.
- **Daily Performance Score**:
  - Live points earned today with star rating scaled from 0.0 to 5.0 stars.

### 1.3 Holistic Overview & Global Score Card (`OverviewDetailScreen`)
- **Module Performance Breakdown Cards**:
  - *Daily Tasks*: Total scheduled, completed, completion rate %, total progress units, and total points earned.
  - *Weekly Tasks*: Total sprints, completed milestones, completion rate %, and sprint points.
  - *Long Goals*: Strategic objectives active, completed, average completion %, and goal points.
  - *Bucket Lists*: Life experiences in progress, completed, and bucket fulfillment points.
- **Global Health Score**:
  - Weighted composite index evaluating overall consistency, punctuality, and multi-domain balance.

### 1.4 Active Portfolio Management (`ActiveItemsDetailScreen`)
- **Strict In-Progress Filtering**:
  - Lists **strictly active items** (`status = 'inProgress'`), hiding completed, failed, or cancelled items to reduce cognitive clutter.
- **Categorized Tabs**:
  - Filter active items by Day Tasks, Weekly Milestones, Long-Term Goals, or Bucket List adventures.
- **Progress Sliders & Metadata**:
  - Displays current progress percentage, target completion date, earned points to date, and penalties at risk.
  - One-tap navigation directly to the item's detail or focus session screen.

### 1.5 30-Day Daily Progress History (`ProgressHistoryDetailScreen`)
- **Continuous 30-Day Timeline Chart**:
  - Interactive smooth spline and area line chart plotting daily points and completed tasks over the past 30 days.
  - Zero-gap data guarantee: missing dates automatically filled with 0 points to prevent chart distortion.
- **Peak Performance Highlights**:
  - *Best Day*: Displays date, points record, and tasks completed on the user's most productive day.
  - *Worst / Inactive Day*: Highlights lowest productivity day with AI coaching suggestions for recovery.
  - *30-Day Trend Indicator*: Automatically categorizes momentum as `rising`, `stable`, or `falling`.
- **Daily Stats Historical Log**:
  - Scrollable chronological list of all 30 days with points, tasks completed, and completion rates.

### 1.6 12-Week Sprint & Historical Trends (`WeeklyHistoryDetailScreen`)
- **Week-over-Week (WoW) Analytics**:
  - 12-week bar chart comparing weekly points earned and milestones achieved.
  - WoW growth percentage indicator comparing current week points against last week points.
- **Weekly Sprint Metrics**:
  - Average weekly points, best week on record, and consistency rating across quarters.

### 1.7 Category Balance & Domain Distribution (`CategoryStatsDetailScreen`)
- **Productivity Domain Donut Chart**:
  - Interactive donut/pie chart visualizing point and time allocation across life domains (Work, Study, Fitness, Personal, Finance, etc.).
- **Category Ranking & Distribution**:
  - Identifies top productivity domain and percentage share of total focus time.
  - Visual alerts if critical categories (e.g., Health or Personal) are neglected relative to Work.

### 1.8 Emotional Wellbeing & Mood Psychological Tracking (`MoodDetailScreen`)
- **1–10 Mood Rating System**:
  - Sourced directly from `diary_entries.mood` logged during evening reflections.
  - Tracks emotional trend (`rising`, `stable`, `falling`).
- **Rolling Moving Averages**:
  - Displays 7-day rolling average and 30-day rolling average mood scores.
- **Mood Frequency Histogram**:
  - Distribution bar chart showing frequency of feelings (e.g., Energetic, Focused, Peaceful, Tired, Stressed).
- **Correlation with Productivity**:
  - Maps mood scores against task completion rates to reveal emotional drivers of high focus sessions.

### 1.9 Streak Engine & Habit Longevity (`StreaksDetailScreen`)
- **Dual Streak Metrics**:
  - Current active streak in days with animated fire status.
  - All-time longest streak record with start and end dates.
- **Milestone Countdown Tracker**:
  - Displays progress towards next habit milestone (3, 7, 14, 21, 30, 60, 90, 180, 365 days) with days remaining and progress bar.
- **Streak Risk Detection**:
  - Real-time alert banner warning if streak is at risk of breaking before midnight.
- **30-Day Heatmap & 90-Day Break Audit**:
  - GitHub-style 30-day activity calendar heatmap.
  - Historical audit of streak resets over the last 90 days identifying most common break days (e.g., "Sunday slump").

### 1.10 Gamified Rewards & Tier Badges (`RewardsDetailScreen`)
- **8-Tier Progression Hierarchy**:
  - *Nova* (50,000+ pts / 365-day streak) — Legendary Master
  - *Radiant* (25,000+ pts / 180-day streak) — Grandmaster Focus
  - *Prism* (15,000+ pts / 90-day streak) — Diamond Elite
  - *Crystal* (10,000+ pts / 60-day streak) — Master Achiever
  - *Blaze* (5,000+ pts / 30-day streak) — High Performer
  - *Ember* (2,500+ pts / 21-day streak) — Dedicated Builder
  - *Flame* (1,000+ pts / 14-day sprint) — Consistent Achiever
  - *Spark* (250+ pts / 3-day kickoff) — Momentum Starter
- **Unlocked Accolades Showcase**:
  - Grid view of all earned badges, unlock timestamps, and point rewards with 3D glowing medal effects.

### 1.11 Chronological Activity Audit Trail (`RecentActivityDetailScreen`)
- **15-Day Unified Audit Log**:
  - Real-time feed of all productivity actions across Day Tasks, Weekly Tasks, Goals, Buckets, and Reflections.
  - Color-coded action tags (`task_completed`, `goal_milestone`, `reward_earned`, `streak_milestone`).

### 1.12 Multi-Page Executive PDF Report Generator (`ExecutiveReportGenerator`)
- **8-Page Corporate-Grade PDF Document**:
  - *Page 1: Executive Cover Page*: User credentials, verification badge, date range, and company branding.
  - *Page 2: Executive Summary & Points*: High-level performance metrics, global rank, and score breakdown.
  - *Page 3: Active Portfolio*: Matrix of currently active strategic goals, sprints, and tasks.
  - *Page 4: 30-Day Progress & 12-Week Trends*: High-resolution vector charts showing daily and weekly trajectories.
  - *Page 5: Category & Rewards Breakdown*: Domain distribution and all-time reward badges earned.
  - *Page 6: Streaks & Psychological Mood*: Consistency calendars, break audits, and mood tracking trends.
  - *Page 7: AI Psychological Analysis & Burnout Prediction*: Comprehensive AI evaluation of cognitive load and balance.
  - *Page 8: Official Completion Certificate*: Certificate of productivity achievement with verification stamps.
- **1-Tap Export & Print**:
  - Built via `pdf` and `printing` packages; allows direct system sharing, email attachment, or physical printing.

### 1.13 AI Psychological Analysis & Burnout Prediction (`AiPsychologicalAnalysis`)
- **Burnout Risk Assessment**:
  - Analyzes high task volume combined with low mood ratings or late-night focus sessions to calculate a Burnout Risk Index (Low, Moderate, High).
- **Cognitive Load & Balance Scoring**:
  - Evaluates work vs personal category ratios and recommends scheduled recovery days.
- **Customized Coaching Recommendations**:
  - Contextual AI tips on pacing, focus duration limits, and mindfulness interventions.

### 1.14 Official Productivity & Milestone Certificates (`CertificateService`)
- Generates high-resolution landscape certificate graphics for reaching major streak milestones, reward tiers, or challenge victories.
- Features gold foil aesthetic borders, user display name, completion date, and verification hash.

### 1.15 Subscription Limits & Entitlement Gating
- **Free Tier**: Access to core dashboard overview, today's focus, and standard streak tracking.
- **Pro Tier**: Unlocks 30-day progress history, 12-week sprint history, mood tracking, and basic PDF summaries.
- **Ultimate / VIP Tier**: Full access to multi-page Executive PDF reports, AI Psychological Analysis, Circadian Clock, and unlimited certificates.

---

## 2. Notifications & Trigger Conditions

### 2.1 Notification Channel Configuration

#### A. Dashboard & Performance Alerts Channel
- **Channel ID**: `dashboard_alerts`
- **Channel Name**: `Performance & Analytics`
- **Channel Description**: Notifications for new reward unlocks, activity reminders, and monthly reports.
- **Importance**: `Importance.high`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_dashboard_notification`
- **Large Icon**: `@drawable/brand_logo`

#### B. Streak Alerts Channel
- **Channel ID**: `streak_alerts`
- **Channel Name**: `Streak & Habit Reminders`
- **Channel Description**: Evening alerts when a streak is at risk and morning notifications for streak milestones.
- **Importance**: `Importance.max`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_streak_notification`

---

### 2.2 Notification Registry & Exact Conditions

| Notification Type | Trigger Event / Source | Target Screen | Preconditions & Trigger Logic | Invalidation / Dismissal Condition |
| :--- | :--- | :--- | :--- | :--- |
| `dashboard_new_reward` | `rewards` count increments in `performance_analytics` | `rewards_detail` (`RewardsDetailScreen`) | 1. `NEW.rewards->'summary'->>'total_rewards_earned' > OLD.count`.<br>2. De-duplicated: No duplicate reward notification within 15 seconds.<br>3. Instant event-driven alert. | Dismissed on tap or reward modal view. |
| `dashboard_streak_warning` | Daily cron worker at 7:00 PM local time | `streaks_detail` (`StreaksDetailScreen`) | 1. User has an active streak (`current_streak > 0`).<br>2. Zero tasks, focus sessions, or reflections completed today.<br>3. Urgent evening alert: streak will break at midnight. | Cancelled immediately if user completes any task before midnight. |
| `dashboard_streak_lost` | Daily cron worker at 7:00 AM local time | `streaks_detail` | 1. Yesterday passed with zero activity logged.<br>2. Streak was reset to 0 at midnight.<br>3. Dispatched once at 7:00 AM next morning with encouraging recovery copy. | Dismissed on tap. |
| `dashboard_streak_status` | User completes task hitting streak milestone | `streaks_detail` | 1. Streak reaches milestone (3, 7, 14, 21, 30, 60, 90, 180, 365 days).<br>2. Celebrates habit momentum and awards bonus points. | Dismissed on tap. |
| `dashboard_no_activity` | Daily cron worker at 7 AM, 12 PM, 3 PM, 5 PM local | `today_detail` (`TodayDetailScreen`) | 1. Zero tasks scheduled or completed for today.<br>2. User has notifications enabled.<br>3. Cooldown: Max once per scheduled time window. | Cancelled as soon as user schedules or completes a task. |
| `dashboard_monthly_report` | Monthly cron worker at 7:00 AM local | `overview_detail` (Executive Report) | 1. Fires on user's monthly signup anniversary date at 7:00 AM local.<br>2. Informs user that their 30-day executive performance report is ready. | Dismissed on tap or upon viewing report. |

---

### 2.3 Unified Notification Content & Format

All Dashboard & Analytics notifications follow unified rendering via `NotificationContentBuilder` and Nova voice TTS:
- **Title Format**:
  - Rewards: `🏆 Reward Unlocked · {RewardTier}`
  - Streaks: `🔥 Streak Alert · {StreakDays} Days`
  - Daily Focus: `📅 Daily Focus · Time Chart`
  - Monthly Executive: `📊 Monthly Performance Report Ready`
- **Body & Copy Rules**:
  - `dashboard_new_reward`: `"Congratulations! You unlocked the {RewardTier} badge (+{Points} pts)!"`
  - `dashboard_streak_warning`: `"⚠️ Your {StreakDays}-day streak is at risk! Complete one task before midnight to keep it alive."`
  - `dashboard_streak_lost`: `"Your streak was reset. Don't worry — every master started fresh. Begin a new streak today!"`
  - `dashboard_streak_status`: `"🔥 Unstoppable! You just achieved a {StreakDays}-day consistency streak!"`
  - `dashboard_no_activity`: `"Your schedule is empty today. Plan 1 focus task to keep your momentum going."`
  - `dashboard_monthly_report`: `"Your executive performance analysis for the past 30 days is compiled. Tap to view your report."`
- **Data Payload**:
  - Always includes `screen` (`"rewards_detail"`, `"streaks_detail"`, `"today_detail"`, `"overview_detail"`), `target_id`, `points`, `streak_days`, and `reward_tier` for immediate routing to the relevant analytics screen.

