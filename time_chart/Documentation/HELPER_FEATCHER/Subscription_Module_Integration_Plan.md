# Subscription Plan Integration Files & Implementation

> [!IMPORTANT]
> **CORE ARCHITECTURAL RULES:**
> 1. **Trigger-Point Gating for NEW Items Only:** All entitlement checks, quota limits, and paywalls (`EntitlementGuard`) MUST be evaluated strictly on the **entry trigger / button** (FAB, "+ Add", or menu item) **BEFORE** opening a creation screen.
> 2. **Unrestricted Editing:** Users can edit their existing goals, day tasks, weekly tasks, bucket lists, and diary entries at any time as much as they want. **Editing is never blocked or included in billing limits.**
> 3. **No Inner Screen / Save Form Gating:** Users must never be allowed into a creation form only to be blocked when clicking "Save".
> 4. **No Fresh Item Creation from Menus:** Contextual options menus must ONLY provide item-level actions (Edit, Delete, Share, Post, Analysis, Feedback). Menus NEVER contain fresh item creation buttons ("Add Goal", "Add Task", "Add Bucket", "Add Entry"). All fresh entries are initiated exclusively through primary screen FAB / '+ Add' triggers where subscription limits are strictly enforced.
> 5. **Public View Safety:** Read-only displays on another user's profile must never show upgrade triggers.

---

## 1. Day Tasks Module (3 Files)

### [`lib/features/personal/task_model/day_tasks/screens/day_schedule_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/personal/task_model/day_tasks/screens/day_schedule_screen.dart)
* **Why:** Main screen FAB entry trigger for creating new daily tasks.
* **Short & Clear Points:**
  * Checks `EntitlementGuard.canCreateDayTask` before opening the task creation form.
  * Enforces weekly task quota (Free: 10 tasks/week, Pro / Ultimate / VIP: Unlimited).
  * Prompts upgrade paywall immediately if the weekly limit is exhausted.

### [`lib/features/personal/task_model/day_tasks/screens/add_edit_day_task_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/personal/task_model/day_tasks/screens/add_edit_day_task_screen.dart)
* **Why:** Static helper entry points (`showCreateTask` vs `showEditTask`) used across chat bubbles and shortcuts.
* **Short & Clear Points:**
  * `showCreateTask`: Checks `EntitlementGuard.canCreateDayTask` before launching creation mode.
  * `showEditTask`: Bypasses all entitlement checks so editing existing tasks is 100% free and unrestricted.

### [`sql_schma_repo/Task_Goal/day_tasks.sql`](file:///c:/StudioProjects/sql_schma_repo/Task_Goal/day_tasks.sql)
* **Why:** Database-level quota enforcement against direct API or bypass requests.
* **Short & Clear Points:**
  * `BEFORE INSERT` trigger verifies user's weekly task count against tier limit (10 for Free).
  * `BEFORE UPDATE` allows unrestricted editing with zero billing checks.

---

## 2. Weekly Tasks Module (2 Files)

### [`lib/features/personal/task_model/week_task/screens/weekly_schedule_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/personal/task_model/week_task/screens/weekly_schedule_screen.dart)
* **Why:** FAB trigger for creating new weekly tasks / sprint plans.
* **Short & Clear Points:**
  * Calls `EntitlementGuard.canCreateWeeklyTask` on `+ Add Task` tap.
  * Enforces active sprint quotas (Free: 1 active sprint, Pro: 3, Ultimate / VIP: Unlimited).
  * Shows upgrade paywall before navigating if quota is reached.

### [`sql_schma_repo/Task_Goal/weekly_tasks.sql`](file:///c:/StudioProjects/sql_schma_repo/Task_Goal/weekly_tasks.sql)
* **Why:** Database-level quota enforcement against direct API or bypass requests.
* **Short & Clear Points:**
  * `BEFORE INSERT` trigger validates active sprint count against user subscription tier.
  * Updates and edits on existing weekly tasks are never blocked.

---

## 3. Long Goals Module (2 Files)

### [`lib/features/personal/task_model/long_goal/screens/long_goals_home_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/personal/task_model/long_goal/screens/long_goals_home_screen.dart)
* **Why:** FAB trigger for creating new long-term goals.
* **Short & Clear Points:**
  * Calls `EntitlementGuard.canCreateLongGoal` on `Create Goal` tap.
  * Enforces active goal quotas (Free: 1 active goal, Pro: 2, Ultimate / VIP: Unlimited).
  * Shows upgrade paywall before navigating if quota is reached.

### [`sql_schma_repo/Task_Goal/long_goals.sql`](file:///c:/StudioProjects/sql_schma_repo/Task_Goal/long_goals.sql)
* **Why:** Database-level quota enforcement against direct API or bypass requests.
* **Short & Clear Points:**
  * `BEFORE INSERT` trigger validates active goal count against user subscription tier.
  * Updates and edits on existing goals are never blocked.

---

## 4. Bucket List Module (2 Files)

### [`lib/features/personal/bucket_model/screen/bucket_list_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/personal/bucket_model/screen/bucket_list_screen.dart)
* **Why:** FAB trigger for creating new bucket items.
* **Short & Clear Points:**
  * Calls `EntitlementGuard.canCreateBucketItem` on `Create Bucket` tap.
  * Enforces active bucket quotas (Free: 1 active bucket, Pro: 3, Ultimate / VIP: Unlimited).
  * Shows upgrade paywall before navigating if quota is reached.

### [`sql_schma_repo/Task_Goal/bucket_models.sql`](file:///c:/StudioProjects/sql_schma_repo/Task_Goal/bucket_models.sql)
* **Why:** Database-level quota enforcement against direct API or bypass requests.
* **Short & Clear Points:**
  * `BEFORE INSERT` trigger validates active bucket count against user subscription tier.
  * Updates and edits on existing bucket items are never blocked.

---

## 5. Personal Diary Module (4 Files)

### [`lib/features/personal/diary_model/screens/diary_dashboard_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/personal/diary_model/screens/diary_dashboard_screen.dart)
* **Why:** Main entry trigger for creating new monthly diary entries.
* **Short & Clear Points:**
  * Calls `EntitlementGuard.canAccessDiary` on `New Entry` tap.
  * Enforces monthly quota (Free: 15 entries/month, Pro / Ultimate / VIP: Unlimited).
  * Shows upgrade paywall before opening entry screen if quota is exhausted.

### [`lib/features/personal/diary_model/screens/diary_entry_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/personal/diary_model/screens/diary_entry_screen.dart)
* **Why:** Feature-level gates for per-entry attachments, media types, and AI questions.
* **Short & Clear Points:**
  * `canAccessDiaryMedia`: Clamps Free users to max 2 images; locks video and audio recording to Pro+.
  * `canAddDiaryLinkedItem`: Restricts linked goals/tasks per entry (Free: 2, Pro: 5, Ultimate+: Unlimited).
  * `canUseAiDiaryQuestions`: Dynamic question limit based on tier (Free: 5, Pro: 7, Ultimate+: 8).
  * `canAccessDiary`: Validates monthly limit on new entry submit; bypassed on editing existing entries.

### [`lib/features/personal/diary_model/screens/diary_entry_detail_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/personal/diary_model/screens/diary_entry_detail_screen.dart)
* **Why:** Gating AI Reflection deep analysis.
* **Short & Clear Points:**
  * Calls `EntitlementGuard.canAccessDiaryVoiceOrAi` on the 'AI Reflection' tab.
  * Locked for Free and Pro tiers; exclusive to Ultimate Elite and Creator VIP.

### [`sql_schma_repo/Task_Goal/diary_entries.sql`](file:///c:/StudioProjects/sql_schma_repo/Task_Goal/diary_entries.sql)
* **Why:** Database-level quota enforcement against direct API or bypass requests.
* **Short & Clear Points:**
  * `BEFORE INSERT` trigger verifies monthly entry count (max 15/month for Free).
  * Updates and edits are never blocked.

---

## 6. Leaderboard Module (2 Files)

### [`lib/features/analytics/leaderboard/screens/stats_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/leaderboard/screens/stats_screen.dart)
* **Why:** Gating global rank visibility, rank card expansion, and prize/reward visibility.
* **Short & Clear Points:**
  * Free users can view own personal rank, streak, and score with zero paywalls.
  * `canViewGlobalLeaderboard`: Tapping competitor cards prompts Pro paywall for Free users.
  * `canExpandLeaderboardCard`: Expanding detailed rank breakdown cards prompts Ultimate paywall.
  * `canViewLeaderboardRewards`: Prize and reward claim cards are exclusive to Creator VIP.
  * Renders verified tier badges (`ProfileBadgeWidget.fromTier`) next to ranked usernames.

### [`sql_schma_repo/Analytics/performance_analytics.sql`](file:///c:/StudioProjects/sql_schma_repo/Analytics/performance_analytics.sql)
* **Why:** Database calculations for percentile rank and subscription tier verification.
* **Short & Clear Points:**
  * Computes percentile rankings and confirms active subscription tiers for leaderboard entries.

---

## 7. Dashboard Analytics Module (2 Files)

### [`lib/features/analytics/dashboard/screens/dashboard_home_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/dashboard/screens/dashboard_home_screen.dart)
* **Why:** Gating drill-down metric detail screens vs overview summary.
* **Short & Clear Points:**
  * Free users can view summary dashboard, today cards, and interactive 24-hr productivity clock.
  * `canAccessAnalyticsDetail`: Tapping any metric card checks Pro tier before opening the 10 granular detail screens.
  * Mentee Mode (`isMenteeView: true`): Checks both mentee granted permissions and mentor Pro tier before allowing detail views.

### [`lib/user_settings/screens/all_plans_screen.dart`](file:///c:/StudioProjects/time_chart/lib/user_settings/screens/all_plans_screen.dart)
* **Why:** Gating PDF Performance Report export.
* **Short & Clear Points:**
  * Calls `EntitlementGuard.canExportAnalyticsPdf` before generating and downloading PDF performance reports.
  * Exclusive to Ultimate Elite and Creator VIP.

---

## 8. Mentorship Module (13 Files)

### [`lib/features/analytics/mentoring/bottom_sheet/share_access_bottom_sheet.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/bottom_sheet/share_access_bottom_sheet.dart)
* **Why:** Entry trigger modal for sharing progress with a mentor.
* **Short & Clear Points:**
  * `EntitlementGuard.canAddMentorOrMentee`: Checks active connection slots before opening the sheet (Free: 2, Pro: 5, Ultimate: 10, Creator VIP: Unlimited).
  * Automatically clamps default selected screens to Overview (`dashboard`, `today`, `streaks`) for Free tier users.

### [`lib/features/analytics/mentoring/bottom_sheet/request_access_bottom_sheet.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/bottom_sheet/request_access_bottom_sheet.dart)
* **Why:** Entry trigger modal for requesting viewer access to another user's progress.
* **Short & Clear Points:**
  * `EntitlementGuard.canAddMentorOrMentee`: Checks active connection quota before opening the sheet (Free: 2, Pro: 5, Ultimate: 10, Creator VIP: Unlimited).
  * Clamps default duration selection to 30 days max for Free tier users.

### [`lib/features/analytics/mentoring/bottom_sheet/screen_selector_bottom_sheet.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/bottom_sheet/screen_selector_bottom_sheet.dart)
* **Why:** Gating selectable shared screens for mentors/mentees.
* **Short & Clear Points:**
  * `EntitlementGuard.canAccessMentorshipDetailScreen`: Tapping any of the 7 granular detail screens (`activeItems`, `progressHistory`, `categoryStats`, `mood`, `rewards`, `weeklyHistory`, `recentActivity`) requires Pro Achiever+; Free is limited to Overview screens.
  * Toggling 'Select All' checks `hasMentorshipDetailScreens` and presents the Pro upgrade paywall to Free users.

### [`lib/features/analytics/mentoring/bottom_sheet/duration_selector_bottom_sheet.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/bottom_sheet/duration_selector_bottom_sheet.dart)
* **Why:** Gating mentorship access duration selection.
* **Short & Clear Points:**
  * `EntitlementGuard.canSelectMentorshipDuration`: Tapping 6-Month or Permanent (`always`) duration requires Pro Achiever+; Free tier is clamped to 30 days max.

### [`lib/features/analytics/mentoring/bottom_sheet/extend_duration_bottom_sheet.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/bottom_sheet/extend_duration_bottom_sheet.dart)
* **Why:** Gating duration extensions on active connections.
* **Short & Clear Points:**
  * `EntitlementGuard.canSelectMentorshipDuration`: Extending duration to 6-Month or Permanent (`always`) checks for Pro Achiever+ before applying.

### [`lib/features/analytics/mentoring/bottom_sheet/permission_selector_bottom_sheet.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/bottom_sheet/permission_selector_bottom_sheet.dart)
* **Why:** Gating custom granular privacy and detail overrides.
* **Short & Clear Points:**
  * `EntitlementGuard.canCustomizeMentorshipPermissions`: Customizing granular privacy controls (tasks, goals, mood, diary details) requires Ultimate Elite (₹99/mo) or Creator VIP; Free & Pro use default preset permissions.

### [`lib/features/analytics/mentoring/screens/access_settings_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/screens/access_settings_screen.dart)
* **Why:** Entry trigger screen for customizing permissions and extending link duration.
* **Short & Clear Points:**
  * Tapping 'Customize Details' evaluates `canCustomizeMentorshipPermissions` before opening permission customization (Ultimate Elite+).
  * Tapping 'Extend Duration' evaluates `canSelectMentorshipDuration` before opening duration extension (Pro+).

### [`lib/features/analytics/mentoring/screens/view_mentee_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/screens/view_mentee_screen.dart)
* **Why:** Gating mentor drill-down into mentee detail screens.
* **Short & Clear Points:**
  * `EntitlementGuard.canAccessMentorshipDetailScreen`: Tapping metric cards on a mentee overview checks mentor's Pro entitlement before opening detail screens.

### [`lib/features/analytics/mentoring/screens/send_encouragement_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/screens/send_encouragement_screen.dart)
* **Why:** Exclusive Creator & Mentor VIP feature for sending boosts and motivation nudges.
* **Short & Clear Points:**
  * `EntitlementGuard.canSendMentorshipBoosts` / `canSendMentorshipEncouragement`: Evaluated in `navigateTo` static entry point; sending direct boosts, emoji reactions, and custom notes is exclusive to Creator & Mentor VIP (₹199/mo).

### [`lib/features/analytics/mentoring/screens/my_mentees_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/screens/my_mentees_screen.dart)
* **Why:** Entry trigger for sending encouragement boosts from the mentees list.
* **Short & Clear Points:**
  * `EntitlementGuard.canSendMentorshipEncouragement`: Checked on the 'Encourage' button tap before launching `SendEncouragementScreen`.

### [`lib/features/analytics/mentoring/screens/incoming_requests_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/screens/incoming_requests_screen.dart)
* **Why:** Gating request acceptance against recipient's connection quota.
* **Short & Clear Points:**
  * `EntitlementGuard.canAddMentorOrMentee`: Checks remaining connection slots before accepting single requests or bulk batches.
  * Clamps granted screens to Overview if recipient does not have Pro+ (`hasMentorshipDetailScreens`).

### [`lib/features/analytics/mentoring/bottom_sheet/accept_request_bottom_sheet.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/mentoring/bottom_sheet/accept_request_bottom_sheet.dart)
* **Why:** Modal for approving connection requests with custom permissions.
* **Short & Clear Points:**
  * `EntitlementGuard.canAddMentorOrMentee`: Verifies remaining connection slots before opening the accept sheet.
  * Clamps allowed screens to Overview for Free users unless recipient has Pro+.

### [`sql_schma_repo/Analytics/mentorship_connections.sql`](file:///c:/StudioProjects/sql_schma_repo/Analytics/mentorship_connections.sql)
* **Why:** Database-level connection quota validation and billing anti-bypass.
* **Short & Clear Points:**
  * `internal.fn_guard_mentorship_billing()`: `BEFORE INSERT` and status activation trigger rejects connections exceeding initiator or recipient tier limits (Free: 2, Pro: 5, Ultimate: 10, Creator VIP: Unlimited).

---

## 9. Competitions Module (3 Files)

### [`lib/features/analytics/competition/screens/competition_overview_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/competition/screens/competition_overview_screen.dart)
* **Why:** Primary dashboard trigger for adding competitors and navigating to competition screens.
* **Short & Clear Points:**
  * `_showAddCompetitorSheet`: Checks `EntitlementGuard.canJoinOrCreateCompetition` before opening the sheet (Free: 2 active members + owner, Pro: up to 3 active members + owner, Ultimate/VIP: up to 5 active members + owner).
  * `_navigateToDetail`: Checks `EntitlementGuard.canViewCompetitionDetail` before opening `CompetitionDetailScreen` (Free: ❌, Pro+: ✅).
  * `_navigateToMyData`: Checks `EntitlementGuard.canViewMyCompetitionData` before opening `MyCompetitionDataScreen` (Free: ❌, Pro: ❌, Ultimate: ❌, Creator VIP: ✅).
  * `_navigateToCompetitionsList`: 100% Free & Unlimited on all tiers (shows list of users who added current user, zero billing).

### [`lib/user_profile/view_profile/screens/user_profile_screen.dart`](file:///c:/StudioProjects/time_chart/lib/user_profile/view_profile/screens/user_profile_screen.dart)
* **Why:** Profile trigger for challenging a user to a battle and opening the competitor list.
* **Short & Clear Points:**
  * `_handleBattleAction`: Evaluates `EntitlementGuard.canJoinOrCreateCompetition` before challenging a user (validates active member quota per tier: Free: 2 + owner, Pro: 3 + owner, Ultimate/VIP: 5 + owner).
  * Competitions stat tile opens `CompetitionsListScreen` freely for all users without billing checks.

### [`sql_schma_repo/Analytics/battle_challenges.sql`](file:///c:/StudioProjects/sql_schma_repo/Analytics/battle_challenges.sql)
* **Why:** Database-level challenge capacity, active member validation, and billing anti-bypass.
* **Short & Clear Points:**
  * `toggle_battle_competitor`: Enforces member slots (Free: 2 active members + owner = member1, member2; Pro: up to 3 active members + owner = member1, member2, member3; Ultimate/VIP: up to 5 active members + owner = member1..member5).
  * Uses canonical `internal.fn_get_user_active_tier()` to automatically grant active Pro slots (3 + owner) to Sachet Pass holders (Crunch Pass ₹9, Sprint Pass ₹19, Streak & Referral rewards).

---

## 10. Chats & Communities Module (4 Files)

### [`lib/features/chats/screens/home/chat_hub_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/chats/screens/home/chat_hub_screen.dart)
* **Why:** Primary trigger button entry point for creating new groups or communities from the chat hub.
* **Short & Clear Points:**
  * `_onNewChatPressed`: Validates `EntitlementGuard.canCreateGroupChat` (Free: 2, Pro: 5, Ultimate: 15, Creator VIP: Unlimited) before launching `CreateGroupScreen`.
  * `_onNewChatPressed`: Validates `EntitlementGuard.canCreateCommunity` (Free: ❌, Pro: 1, Ultimate: 2, Creator VIP: 3) before launching `CreateCommunityScreen`.

### [`lib/features/chats/screens/home/chat_list_filter_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/chats/screens/home/chat_list_filter_screen.dart)
* **Why:** Trigger button entry point for creating groups and communities from filtered list states.
* **Short & Clear Points:**
  * `onAction` (Groups empty state): Validates `EntitlementGuard.canCreateGroupChat` before navigation.
  * `onSecondaryAction` (Communities empty state): Validates `EntitlementGuard.canCreateCommunity` before navigation.

### [`sql_schma_repo/Chats/chats.sql`](file:///c:/StudioProjects/sql_schma_repo/Chats/chats.sql)
* **Why:** Database-level chat creation billing enforcement, RLS, and admin permissions.
* **Short & Clear Points:**
  * `internal.fn_guard_chat_creation_billing()`: `BEFORE INSERT` trigger strictly enforces group creation caps (Free: 2, Pro: 5, Ultimate: 15, VIP: Unlimited) and community caps (Free: 0, Pro: 1, Ultimate: 2, VIP: 3).
  * `chats_public_select`: Grants public discoverability for public groups and communities.
  * `internal.is_chat_admin_or_owner()`: Authorizes group and community admins/owners to update settings and manage chats.

### [`sql_schma_repo/Chats/chat_members.sql`](file:///c:/StudioProjects/sql_schma_repo/Chats/chat_members.sql)
* **Why:** Database-level community member capacity enforcement.
* **Short & Clear Points:**
  * `internal.fn_guard_community_member_capacity()`: `BEFORE INSERT` trigger inspects owner's subscription tier via `internal.fn_get_user_active_tier()` and prevents member joins beyond tier limits (Pro: 50, Ultimate: 100, Creator VIP: 500).
  * `chat_members_admin_manage`: Enables admins and owners to manage memberships securely.

---

## 11. Social Posts & Advertisements Module (3 Files)

### [`lib/features/social/create_post_screens/create_post_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/social/create_post_screens/create_post_screen.dart)
* **Why:** Primary entry point for creating text, media, poll, article, and sponsored advertisement posts.
* **Short & Clear Points:**
  * `_createPost`: Evaluates `EntitlementGuard.canCreateSocialPost` against user's daily post quota (Free: 2/day, Pro: 5/day, Ultimate/VIP: Unlimited).
  * Advertisement validation: Requires valid boost package selection (`PostAdvertisementBottomSheet.show`) before publishing sponsored ads.

### [`lib/features/social/post/widgets/helper/post_bottom_menu_sheet.dart`](file:///c:/StudioProjects/time_chart/lib/features/social/post/widgets/helper/post_bottom_menu_sheet.dart)
* **Why:** Menu triggers for boosting, pinning, editing, and deleting posts.
* **Short & Clear Points:**
  * "Pin to Profile & Community": Guards action with `EntitlementGuard.canPinSocialPost` (Creator VIP: 1 free pinned post/week, or via ₹99 Super Boost).
  * "Boost Post / Re-Boost": Launches `PostAdvertisementBottomSheet` with Basic (₹29 / 3d), Weekly (₹59 / 7d), and Super (₹99 / 15d) packages.

### [`sql_schma_repo/Posts/posts.sql`](file:///c:/StudioProjects/sql_schma_repo/Posts/posts.sql)
* **Why:** Database-level post quotas, pinned post gates, ad boost verification, and high-concurrency feed indexes.
* **Short & Clear Points:**
  * `internal.fn_guard_post_creation_billing()`: `BEFORE INSERT OR UPDATE` trigger enforces daily post quotas via `internal.fn_get_user_active_tier()` (Free: 2, Pro: 5, Ultimate/VIP: Unlimited), Creator VIP weekly pinned post limits (1/week or ₹99 Super Boost), and sponsored advertisement payment packages.
  * 1M Scalability Indexes: `idx_posts_feed_sort`, `idx_posts_visibility_published`, and `idx_posts_pinned` ensure instant index scans under massive concurrent read load.

---

## 12. Nova AI Engine & Token Quotas (4 Files)

### [`lib/ai_services/services/universal_ai_service.dart`](file:///c:/StudioProjects/time_chart/lib/ai_services/services/universal_ai_service.dart)
* **Why:** Central intelligent routing engine for all AI requests across tasks, goals, diary, vision verification, and chats.
* **Short & Clear Points:**
  * Auto Quota & Token Gate: Automatically pre-evaluates `TokenManagerService().canUseTokens(userId, estimatedTokens)` before dispatching API requests.
  * 1M Concurrency Optimization: Uses `NovaCacheEngine` with SingleFlight coalescing to prevent redundant network calls, and instant multi-key pool failover across Groq, Gemini, DeepSeek, OpenAI, and Mistral.

### [`lib/ai_services/services/token_manager_service.dart`](file:///c:/StudioProjects/time_chart/lib/ai_services/services/token_manager_service.dart)
* **Why:** In-memory user token allocation tracking, estimation, and quota warning manager.
* **Short & Clear Points:**
  * 1M Concurrency Auto-Reset: Uses zero-network local midnight rollover invalidation instead of heavy database table scans.
  * Daily Quotas: Free: 10,000 | Pro: 50,000 | Ultimate: 150,000 | Creator VIP: 500,000.

### [`lib/ai_services/repositories/ai_repository.dart`](file:///c:/StudioProjects/time_chart/lib/ai_services/repositories/ai_repository.dart)
* **Why:** Supabase storage and daily token usage summarization.
* **Short & Clear Points:**
  * `getUsageSummaryForQuota`: Uses canonical `UserEntitlements.fromProfile()` to dynamically resolve token quota based on active subscription tier and sachet passes (Crunch Pass ₹9, Sprint Pass ₹19, Streak, and Referral rewards).

### [`sql_schma_repo/Notification_AI/ai_history.sql`](file:///c:/StudioProjects/sql_schma_repo/Notification_AI/ai_history.sql)
* **Why:** Authoritative server-side AI token billing trigger and anti-bypass guard.
* **Short & Clear Points:**
  * `internal.fn_guard_ai_token_quota_billing()`: `BEFORE INSERT` trigger calculates today's consumed tokens in UTC and validates against authoritative quota from `internal.fn_get_user_active_tier()` (Free: 10k, Pro: 50k, Ultimate/Squad: 150k, Creator VIP: 500k), automatically alerting the user and raising an exception upon limit breach.

---

## 13. Profile Badges Module (3 Files)

### [`lib/user_profile/view_profile/widgets/profile_badge_widget.dart`](file:///c:/StudioProjects/time_chart/lib/user_profile/view_profile/widgets/profile_badge_widget.dart)
* **Why:** Core badge emblem renderer for user avatars, headers, and list tiles across the entire application.
* **Short & Clear Points:**
  * Provides `ProfileBadgeWidget.fromTier(tier: ...)` to render the verified badge anywhere across the app without requiring a full profile model.
  * Tiers: Free (Standard Profile / `none` &rarr; renders `SizedBox.shrink()`), Pro (🥉 Brushed Bronze Executive Badge), Ultimate (👑 Imperial Gold Crown Badge), Creator VIP (🌟 Verified Gold Checkmark).
  * Expiration & pass aware: Degrades to `none` if paid subscription has expired unless lifetime or active pass.

### [`lib/user_profile/view_profile/widgets/user_profile_card.dart`](file:///c:/StudioProjects/time_chart/lib/user_profile/view_profile/widgets/user_profile_card.dart)
* **Why:** Glassmorphic public view card displaying identity, affiliation, and verified badge.
* **Short & Clear Points:**
  * Strictly public, read-only: Displays the badge on the avatar overlay, next to the display name, and in the account matrix data row without any Upgrade/Manage buttons or paywall triggers.

### [`lib/features/analytics/leaderboard/screens/stats_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/analytics/leaderboard/screens/stats_screen.dart)
* **Why:** Global leaderboard ranking list and current user rank strip.
* **Short & Clear Points:**
  * Displays the verified tier badge inline next to user names on both `_MyRankCard` and global ranking `_RowCard` list items via `ProfileBadgeWidget.fromTier(tier: entry.subscriptionTier)`.

---

## 14. StudyNotes & Academic Knowledge Module (4 Files)

### [`lib/features/study_notes/studybook/screens/notebook_studybook_home_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/study_notes/studybook/screens/notebook_studybook_home_screen.dart)
* **Why:** Unified navigation hub for Everyday Notebook & Academic StudyBook.
* **Short & Clear Points:**
  * Checks `EntitlementGuard.canCreateEverydayNote` before opening `NoteEditorScreen`.
  * Checks `EntitlementGuard.canCreateSubject` on `+ Add Subject` tap before opening `AddEditSubjectSheet`.
  * Enforces quotas: Free (1 subject, 15 notes), Pro (5 subjects, unlimited notes), Ultimate/VIP (unlimited).

### [`lib/features/study_notes/notebook/screens/notes_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/study_notes/notebook/screens/notes_screen.dart)
* **Why:** Main screen for everyday quick notes, checklists, and sketches.
* **Short & Clear Points:**
  * Checks `EntitlementGuard.canCreateEverydayNote` on FAB and empty-state "+ Add Note" taps.
  * Allows free and unrestricted editing for all existing notes without billing checks.

### [`lib/features/study_notes/studybook/widgets/academic_canvas_tool_dock.dart`](file:///c:/StudioProjects/time_chart/lib/features/study_notes/studybook/widgets/academic_canvas_tool_dock.dart)
* **Why:** Floating digital canvas toolbar for handwritten lecture notes and styluses.
* **Short & Clear Points:**
  * Checks `EntitlementGuard.canAccessCanvasTemplate` when selecting paper styles.
  * Free tier: Blank and College Ruled lines unlocked.
  * Pro+: Engineering Grid, Dot Journal, Cornell Cue Layout, and Dark Slate unlocked.

### [`package/helpers_functions/subscription_helpers_sql/personal/study_notes_billing.sql`](file:///c:/StudioProjects/time_chart/package/helpers_functions/subscription_helpers_sql/personal/study_notes_billing.sql)
* **Why:** Authoritative PostgreSQL triggers enforcing subject and everyday note limits.
* **Short & Clear Points:**
  * `fn_guard_study_subjects_billing()`: `BEFORE INSERT ON public.study_subjects` enforces Free (1 subject) and Pro (5 subjects).
  * `fn_guard_study_notes_billing()`: `BEFORE INSERT ON public.study_notes` enforces Free limit (15 notes).

---

## 15. TimePromo: Pomodoro & Timekeeper Module (4 Files)

### [`lib/features/time_promo/Timekeeper/screens/pomodoro_timekeeper_home_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/time_promo/Timekeeper/screens/pomodoro_timekeeper_home_screen.dart)
* **Why:** Combined dual-tab home screen for Pomodoro Focus & Timekeeper Smart Alarms.
* **Short & Clear Points:**
  * Checks `EntitlementGuard.canCreateAlarm` on `+ New Alarm` button tap.
  * Free: max 2 active alarms; Pro: 10 alarms; Ultimate/VIP: Unlimited.

### [`lib/features/time_promo/Timekeeper/screens/timekeeper_home_screen.dart`](file:///c:/StudioProjects/time_chart/lib/features/time_promo/Timekeeper/screens/timekeeper_home_screen.dart)
* **Why:** Dedicated alarm management list with digital flip clock view.
* **Short & Clear Points:**
  * Checks `EntitlementGuard.canCreateAlarm` in `_openEditor` when creating fresh alarms.
  * Modifying and toggling existing alarms is 100% free and unrestricted.

### [`lib/features/time_promo/Timekeeper/bottom_sheets/timekeeper_alarm_editor_sheet.dart`](file:///c:/StudioProjects/time_chart/lib/features/time_promo/Timekeeper/bottom_sheets/timekeeper_alarm_editor_sheet.dart)
* **Why:** Configuration sheet for alarm timing, snoozes, audio, and wake-up challenges.
* **Short & Clear Points:**
  * Checks `EntitlementGuard.canSelectAlarmChallenge` on challenge selection.
  * Free: Simple Math challenges.
  * Pro: Shake Phone wake-up challenge & Multi-step math.
  * Ultimate: QR/Barcode scan & Step counter guaranteed wake-up challenges.

### [`lib/features/time_promo/pomodoro/bottom_sheets/pomodoro_soundscape_sheet.dart`](file:///c:/StudioProjects/time_chart/lib/features/time_promo/pomodoro/bottom_sheets/pomodoro_soundscape_sheet.dart)
* **Why:** Audio center for focus timers, custom tones, TTS voice coach, and ambient background audio.
* **Short & Clear Points:**
  * Checks `EntitlementGuard.canAccessSoundscape` before activating ambient focus tracks.
  * Free: Silent Void.
  * Pro+: Binaural Gamma Waves 40Hz, Cyber Rainfall, Deep Space Resonance, and Midnight Lo-Fi.


