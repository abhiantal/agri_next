<!-- D:\flutter_projects\time_chart\package\helpers_functions\notification_helpers_sql\notification.md -->
# Complete Notification Mapping Directory



## 1. Personal Module

### Day Tasks (`day_task_notifications.sql`)
| Notification Type | Description |
| :--- | :--- |
| `day_task_reminder` | 10m before `startingTime`. |
| `day_task_started` | At `startingTime`. |
| `day_task_feedback_window` | Once, at midpoint between `startingTime` and `endingTime`. |
| `day_task_overdue` | Hourly after `endingTime` if `feedbackCount == 0`. |
| `day_task_verification_failed` | Immediately after `processTaskCompletion()` sets `aiPenaltyApplied: true`. |
| `day_task_status` | At final `evaluateTask()` (deadline or `endOfDay`). |


### Weekly Tasks (`weekly_task_notifications.sql`)
| Notification Type | Description |
| :--- | :--- |
| `weekly_task_reminder` | 10m before daily `dailyTimeSlot.startTime`. |
| `weekly_task_started` | At `dailyTimeSlot.startTime`. |
| `weekly_task_feedback` | Every 20 min during slot. |
| `weekly_task_status` | At `dailyTimeSlot.endTime` (per day, evaluates completed if >=1 feedback, else missed). |
| `weekly_task_deadline` | 7 days, 1 day, and on `endDate` at end_time. |
| `weekly_task_week_complete` | When `Week.isCompleted == true`. |

### Long Goals (`long_goal_notifications.sql`)
| Notification Type | Description |
| :--- | :--- |
| `long_goal_deadline` | Approaching warnings (7d, 3d, 1d) before `endDate`. |
| `long_goal_milestone` | Progress reached (25%, 50%, 75%, 100%). |
| `long_goal_reminder` | 10m before `dailyTimeSlot.startTime`. |
| `long_goal_started` | At `dailyTimeSlot.startTime`. |
| `long_goal_feedback` | Every 20 minutes during active work. |
| `long_goal_overdue` | Daily penalty reminder per `reconcileMissedDays()` sweep. |
| `long_goal_status` | Final status calculation at end_time on `endDate`. |
| `long_goal_week_complete` | When `markWeekComplete()` fires. |

### Buckets (`bucket_notifications.sql`)
| Notification Type | Description |
| :--- | :--- |
| `bucket_morning_reminder` | Daily at 7:00 AM. |
| `bucket_deadline` | Approaching warnings (7d, 3d, 1d) before `due_date`. |
| `bucket_milestone` | 25%, 50%, 75%, 100% completion milestones. |
| `bucket_status` | Fired on `due_date` at 7:00 PM once (completed/missed). |
| `bucket_reward_tier_earned` | Immediately when `RewardPackage.earned == true`. |
| `bucket_completed` | Sent immediately when the bucket is marked as fully completed. |
| `bucket_overdue_evening` | Evening reminder if the bucket is still open past its due date. |
| `bucket_missed_year` | End-of-year sweep for uncompleted buckets — rolls them to next period. |
| `bucket_reminder` | General reminder to take any step toward an active bucket goal. |

*(Bucket has no daily time-slot concept — no per-checklist-item feedback reminders needed, since checklist items can have unlimited feedback with no submission-window lock, unlike Day Task.)*

### Diary (`diary_notifications.sql`)
| Notification Type | Description |
| :--- | :--- |
| `diary_evening_reminder` | One single reminder at 7:00 PM to write a diary entry. |
| `diary_streak_milestone` | Notifies on streak milestones (7, 30, 100 days). |
| `diary_locked_soon` | ~30m before midnight, only if today's entry is missing. |




## 2. Analytics Module

### Competitions (`competition_notifications.sql`)
| Notification Type | Description |
| :--- | :--- |
| `competition_new_follower` | Notifies when someone add the user in his comptions. |
| `competition_new_unfollower` | Notifies when someone remove the user in this comptions. |
| `competition_added_as_member` | When a user is added to a battle by another user. |
| `competition_no_opponents` | Reminder when a user has no opponents |
| `competition_empty_slots` | Warning when a battle has fewer than 5 participants|
| `competition_going_to_lose` | Real-time alert when a user's competition rank drops. or change |
| `competition_won` | Sent when a user wins the battle . |
| `competition_lost` | Sent when a user loses the battle. |



### Dashboard (`dashboard_notifications.sql`)
| Notification Type | Description |
| :--- | :--- |
| `dashboard_new_reward` | Notifies when a user earns any new reward. |
| `dashboard_streak_lost` | Notifies user when a streak is officially broken. |
| `dashboard_no_activity` | Daily reminders at 7:00 AM, 12:00 PM, 3:00 PM, and 5:00 PM if no tasks scheduled today. |
| `dashboard_streak_warning` | Evening reminder if streak is at risk. Passes `is_free_tier` boolean — Free users prompted to complete a task; Pro+ also offered diary logging. |
| `dashboard_streak_status` | Positive streak status update confirming the user is building strong consistency. |
| `dashboard_monthly_report` | Monthly reminder based on signup anniversary. |


### Leaderboard (`leaderboard_notifications.sql`)
| Notification Type | Description |
| :--- | :--- |
| `leaderboard_top_100` | Notifies when a user enters the Top 100 rank globally, or their rank changes within the Top 100 (includes user's rank). |


### Mentorship (`mentorship_notifications.sql`)
| Notification Type | Description |
| :--- | :--- |
| `mentorship_request` | New access request (to owner) or offer (to mentor). |
| `mentorship_response` | Notifies of approval/rejection of a request/offer. |
| `mentorship_encouragement` | Notifies mentee of mentor reactions/advice. |
| `mentee_milestone` | Notifies mentor of significant mentee progress. |
| `expiry_warning` | 24h warning before mentorship access expires (Scheduled). |
| `expired` | Notice when mentorship access officially expires (Scheduled). |





## 3. Social & Chat Module

### Chat (`chat_notifications.sql`)
| Notification Type | Trigger / Source | Description |
| :--- | :--- | :--- |
| `chat_new_message` | `chat_messages` (INSERT) | Notifies when a new direct or group message is received. |
| `chat_message_reply` | `chat_messages` (INSERT with `reply_to_id`) | Dedicated alert sent to the original author when someone replies to their message. |
| `chat_message_reaction` | `chat_messages` (Reaction toggle) | Notifies user when an emoji reaction (❤️, 👍, etc.) is added to their message. |
| `chat_mention` | `chat_messages` (INSERT with `mentioned_user_ids`) | Notifies when a user is tagged via `@username` in a chat. |
| `chat_invite_received` | `chat_members` (INSERT with `invited_by`) | Notifies when invited or added to a new group/community. |
| `chat_member_promoted` | `chat_members` (UPDATE `role = 'admin'`) | Notifies user when granted admin privileges in a group/community. |

### Social (`social_notifications.sql`)
| Notification Type | Trigger / Source | Description |
| :--- | :--- | :--- |
| `social_new_reaction` | `reactions` (INSERT) | Notifies when someone reacts to user's post or comment. |
| `social_new_comment` | `comments` (INSERT top-level) | Notifies when someone posts a comment on user's post. |
| `social_new_reply` | `comments` (INSERT reply) | Notifies when someone replies directly to user's comment. |
| `social_post_mention` | `posts` / `comments` (`@username`) | Notifies when a user is tagged in a post caption or comment (aliased to legacy `mention`). |
| `social_post_repost` | `posts` (INSERT with `source_type = 'post'`) | Notifies original author when another user reposts their post/task. |
| `social_post_milestone` | Analytics sweep | Celebrates post milestones (25, 50, 100 reactions). |
| `social_new_follower` | `follows` (INSERT active) | Notifies when someone follows the user. |
| `social_new_unfollower` | `follows` (UPDATE inactive) | Notifies when someone unfollows the user. |
| `social_follower_new_post` | `posts` (INSERT active) | Notifies all active followers when an author publishes a new post or shared task/goal/diary. |
| `social_follow_suggestion` | Recommendation sweep | Prompts user with recommended peers based on Tier 1 (mutuals) & Tier 2 (top achievers). |




## 4. System Module

### System Alerts (`system_notifications.sql`)
| Notification Type | Description |
| :--- | :--- |
| `system_alert` | General system alerts for security or account activity. |
| `system_update` | Notifies users when a new app version is available. |
| `maintenance` | Scheduled maintenance warnings to inform about downtime. |
| `announcement` | General announcements and new feature news. |




## 5. Subscription & Monetization Module (Meaningful Full Names)

### A. Sachet Micro-Pass Offers & Upgrades
| Notification Type | Trigger / Frequency | Description & Conversion Strategy |
| :--- | :--- | :--- |
| `subscription_first_time_crunch_pass_offer` | Cron (Fridays at 7:00 PM) | Exclusive to Free users who have **never** paid/subscribed. Offers the **₹9 Crunch Pass** (24h Pro access with 1-tap UPI, no auto-debit). |
| `subscription_first_time_sprint_pass_offer` | Event (`day_tasks` 10th task) | Fired when a first-time Free user reaches the 10-task weekly limit. Offers the **₹19 Weekly Sprint Pass** (7 days of Pro access) as a zero-risk trial. |
| `subscription_weekend_pass_offer` | Cron (Fridays at 7:00 PM) | Friday sweep for repeat micro-pass users. Offers the **₹9 Crunch Pass** as a weekend productivity unlock. |
| `subscription_pro_upgrade_offer` | Cron (Fridays at 7:00 PM) | Sweeps Free users who have already used their trial passes. Offers standard **Pro Upgrade at ₹49/month** (or ₹399/yr). |

### B. Feature & Limit Threshold Notifications
| Notification Type | Trigger / Frequency | Description & Conversion Strategy |
| :--- | :--- | :--- |
| `subscription_day_task_limit_approach` | Event (`day_tasks` 8th/9th task) | Fired when a Free user creates their 8th or 9th day task in the current week. Warns before lockout. |
| `subscription_day_task_limit_reached` | Event (`day_tasks` 10th task) | Fired when a repeat Free user creates their 10th weekly task. Prompts upgrade to **Pro at ₹49/month**. |
| `subscription_weekly_task_limit_reached` | Event (`weekly_tasks` creation) | Fired when user reaches weekly task limit (Free: 1 active, Pro: 3 active, Ultimate+: unlimited). |
| `subscription_long_goal_limit_reached` | Event (`long_goals` creation) | Fired when user reaches active goal limit (Free: 1 active, Pro: 2 active, Ultimate+: unlimited). |
| `subscription_bucket_limit_reached` | Event (`bucket_models` creation) | Fired when user reaches bucket list limit (Free: 1 active, Pro: 3 active, Ultimate+: unlimited). |
| `subscription_diary_limit_approach` | Event (`diary_entries` 12th-14th entry) | Fired when a Free user logs 12 to 14 diary entries in a month (approaching the 15-entry limit). |
| `subscription_diary_limit_reached` | Event (`diary_entries` 15th entry) | Fired when a Free user logs their 15th monthly diary entry. Prompts Pro for unlimited entries & audio memos. |
| `subscription_community_limit_reached` | Event (`chats` community creation) | Fired when user exceeds community limit (Free: cannot create, Pro: 1, Ultimate: 2, VIP: 3). |
| `subscription_group_limit_reached` | Event (`chats` group creation) | Fired when user exceeds group chat limit (Free: 2, Pro: 5, Ultimate: 15, VIP: unlimited). |
| `subscription_competition_limit_reached` | Event (`battle_challenges` creation) | Fired when user exceeds active challenge limit (Free: 1-2, Pro: 3, Ultimate: 5). |
| `subscription_mentorship_limit_reached` | Event (`mentorship_connections` creation) | Fired when user exceeds mentorship link limit (Free: 2, Pro: 5, Ultimate: 10, VIP: unlimited). |
| `subscription_social_post_limit_reached` | Event (`social_posts` creation) | Fired when user hits daily post limit (Free: 2 posts/day, Pro: 5 posts/day). |

### C. Gamified Unlocks & Nudges
| Notification Type | Trigger / Frequency | Description & Conversion Strategy |
| :--- | :--- | :--- |
| `subscription_streak_reward_unlocked` | Event (7-day streak verified) | Fired when user completes a 7-day consistency streak with mandatory AI verification. Unlocks 15 Days of Pro for ₹0! |
| `subscription_referral_reward_unlocked` | Event (3 friends onboarded) | Fired when exactly 3 friends join via invite link. Unlocks 30 Days of Pro for ₹0! |
| `subscription_streak_nudge` | Event (`performance_analytics`) | Fired when a Free user hits a 3-day streak. Prompts reflection on Personal Diary with Pro. |

### D. Subscription Lifecycle & Expiries
| Notification Type | Trigger / Frequency | Description & Conversion Strategy |
| :--- | :--- | :--- |
| `subscription_activated` | Event (`user_profiles` update) | Immediate welcome upon upgrading to Pro Achiever, Ultimate Elite, or Creator & Mentor VIP. |
| `subscription_expiry_warning` | Cron (Daily at 9:00 AM) | Warns active subscribers 3 days before renewal to prevent loss of premium features. |
| `subscription_pass_expiring_soon` | Cron (Hourly sweep) | Warns 2 hours before 24-hr Crunch Pass or 7-day Sprint Pass expires. |
| `subscription_expired` | Cron (Hourly / Daily sweep) | Sweeps expired subscriptions/passes, reverts tier to free, and reassures user that all data is safe. |
| `subscription_payment_failed` | Event (`payment_transactions`) | Immediately alerts user if recurring payment fails, linking to resolution. |

### E. Advertisement & Sponsored Post Boosts
| Notification Type | Trigger / Frequency | Description & Conversion Strategy |
| :--- | :--- | :--- |
| `subscription_post_boost_activated` | Event (`sponsored_posts` activated) | Fired when a Basic Boost (3d), Weekly Boost (7d), or Super Boost (15d) goes live. |
| `subscription_post_boost_expired` | Event (`sponsored_posts` expired) | Fired when a boost campaign finishes, reporting total impressions and engagement metrics. |

---

## 6. Feature Gating & Tier Rules (`internal.fn_get_user_active_tier`)
- **First-Time Trial Pass Enforcement (₹9 Crunch Pass & ₹19 Sprint Pass)**: The ₹9 (24-Hour) and ₹19 (7-Day) sachet passes are strictly **one-time introductory trial offers for first-time buyers only**. If a user has any prior successful payment transaction for a pass or subscription in `payment_transactions`, they are permanently ineligible for the ₹9/₹19 trial rate and will not receive weekend pass promotions. Both the backend Razorpay order generator (`create-razorpay-order`) and the client (`subscription_service.dart`) reject repeat trial purchases, directing users to standard plans (Pro ₹49/mo).
- **Personal Diary**: Free tier allows up to **15 entries per month** (Pro+ is unlimited). Warning is triggered at 12–14 entries (`subscription_diary_limit_approach`), and hard cap notification is sent at 15 entries (`subscription_diary_limit_reached`).
- **Community Creation**: Free users cannot create communities (join only). Pro allows 1 community (up to 50 members), Ultimate allows 2 communities (up to 100 members each), and Creator VIP allows 3 communities (up to 500 members each).
- **Competitions**: Free tier allows up to 2 active members. Pro allows up to 3 active members. Ultimate & Creator VIP allow up to 5 active members.
- **Mentorship**: Free tier allows up to 2 connections (Overview screens only: Dashboard, Today, Streaks; max 30-day link). Pro allows 5 connections (all 10 screens, 6-month & Always link duration). Ultimate allows 10 connections (all 10 screens + granular permission customization). Creator VIP has unlimited mentees + Send Encouragement Boosts + Dedicated Mentor Profile Card.
- **Group Chats**: Free tier allows creating up to 2 group chats, Pro allows 5, Ultimate allows 15, VIP unlimited.
- **Deep Linking Navigation**: All subscription upgrade and limit notification types automatically navigate to `AllPlansScreen` via `context.pushNamed('allPlansScreen')`. Post boost notifications navigate to `allSocialFeed`.


