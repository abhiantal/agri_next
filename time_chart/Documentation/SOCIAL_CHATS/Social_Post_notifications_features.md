# Social Post — Notifications & Features

This document provides the complete specification of all features provided by the **Social Post** module and the exact registry of all notifications, channels, and trigger conditions.

---

## 1. Module Features

The Social Post module serves as the primary community, accountability, and achievement sharing hub for Time Chart (NOVA). It seamlessly bridges individual personal productivity (tasks, habits, milestones) with an interactive, modern social feed equipped with multi-media authoring, proof-of-action stamps, 24-hour action stories, reels, threaded discussions, and AI-assisted content analysis.

### 1.1 Post Creation & Multi-Format Authoring
- **Create Post Composer (`CreatePostScreen`)**:
  - Full-featured multi-line caption editor with real-time character and tag detection.
  - Multi-media selector integrating camera, photo gallery, video picker, audio recorder, and local document picker.
  - Multi-media upload support: up to 10 media items per post with compression and preview thumbnails.
  - Format mode switch: Standard Feed Post, Vertical 9:16 Reel, or 24-Hour Ephemeral Action Story.
  - Interactive Poll Creator: Custom question prompt, 2 to 6 choices, and configurable voting duration (1 to 7 days).
  - Editorial Long-Form Article Editor: Markdown body formatting, estimated reading time, and header hero image.
  - Sponsored & Advertisement Creator: Business campaign headline, target destination URL, and custom Call-to-Action (CTA) label.
  - Boost Package Selector: 7-day, 14-day, or 30-day reach boosters with automatic expiration handling.
  - Multi-tier Visibility Picker: Public, Followers, Close Friends, or Private.
  - Daily Post Quota Guard: Enforces subscription tier limits (Free: 2/day, Pro: 5/day, VIP: unlimited) with real-time badge count.
  - Post Edit Mode: In-place updating of captions, tags, and visibility for published posts.
  - Quote Repost Mode: Embeds original post preview while adding personal commentary.
- **Dedicated Task & Goal Share Screen (`PostBGDWScreen`)**:
  - Direct sharing flow from any productivity module: DayTask, WeekTask, LongGoal, BucketList, or DiaryEntry.
  - Deep-crawls task JSON to extract title, category, priority, completion proof, duration, and points earned.
  - Automatically imports photos, screenshots, and attachments logged during the task session.
  - **Nova AI Caption Generator**: Context-aware AI automatically drafts high-impact motivational captions with relevant hashtags upon screen opening.
  - **AI Regenerate Engine**: One-tap regeneration generating distinct caption variations (formal, enthusiastic, concise).
  - **Proof-of-Action Verification Stamp**: Embeds source verification metadata and cryptographic link to the completed task.
  - **Include Interactive Calendar Toggle**: Embeds scheduled session timeframes directly into the feed card.
  - **Include Feedback Media Gallery Toggle**: Embeds the task's verified proof-of-work photo gallery into the post.
  - Mutually exclusive attachment logic: Cleanly switches between Calendar schedule view and Media Gallery.
  - Media Studio Integration: One-tap button to launch selected photos into the image filter and cropping studio.

### 1.2 Smart Post Card Dispatcher & Rendering Architecture
- **Intelligent Content Routing (`PostCard`)**: Automatically inspects post payload and dispatches to the optimal specialized renderer.
- **Hybrid Multi-Module Handling (`CompositePostCard`)**: If a post combines multiple content types (e.g., Article + Poll + Audio + Image Carousel), it renders all modules harmoniously without dropping elements.
- **8 Dedicated Card Renderers**:
  1. `TaskGoalPostCard`: Productive milestone card with category gradients, priority badges, proof attachments, and 1-tap clone button.
  2. `ImagePostCard`: Instagram-style high-definition photo card supporting single shots and swipeable carousels.
  3. `VideoPostCard`: 16:9 cinematic video stage with inline controls, full-screen expansion, and Nova AI summary button.
  4. `AudioPodcastCard`: Dedicated voice and podcast card featuring live waveform visualizer, play/pause, and scrubber.
  5. `TextPostCard`: Clean typographical micro-blogging and editorial card with expandable text view.
  6. `PollPostCard`: Interactive voting card with dynamic animated gradient bars and live percentage tallying.
  7. `AdvertisementPostCard`: Sponsored post card with frosted glass overlay, advertiser branding, and external CTA button.
  8. `CompositePostCard`: Universal hybrid card combining rich media, text, audio, and interactive widgets.

### 1.3 Proof-of-Action Verification Stamps & Source Navigation
- **Cryptographic Verification Badge**: Displays an authenticated stamp confirming the post is backed by real completed work in Time Chart.
- **Source Linkage**: Links directly back to `day_tasks`, `week_tasks`, `long_goals`, `bucket_lists`, or `diary_entries`.
- **Tappable Source Navigation**: Tapping the post type badge opens the original task or goal detail screen.
- **"Clone to My Day Tasks"**: One-tap productivity action allowing followers to duplicate the shared task into their own daily schedule with preset duration, priority, and category.
- **Interactive Calendar Sheet**: Displays scheduled timeline popup for weekly milestones and long-term goal checkpoints.
- **Feedback Media Gallery Sheet**: View original uncompressed proof photos submitted during task completion.

### 1.4 Post Actions & Interactive Engagement
- **Reaction System**:
  - Double-tap on images triggers heart burst animation.
  - Long-press reaction button opens the full 6-reaction emotional palette (Like, Love, Celebrate, Support, Insightful, Curious).
  - Live reaction counters formatted with smart compaction (e.g., 1.2K, 45K).
- **Threaded Commenting**:
  - Comment button launches `CommentsBottomSheet` with hierarchical materialized path discussion threads (up to 4 levels).
  - Live counter reflecting total replies and root comments.
- **Reposting & Quoting**:
  - Quick Repost: Reshares post to author's followers with a "Reposted by" attribution header.
  - Quote Post: Launches quote composer to attach custom insights above the reshared card.
  - Built-in duplicate prevention and permission flags (`allow_reposts`).
- **Bookmark & Collection Saves**:
  - One-tap save to default collection ("All Posts").
  - Long-press to organize bookmarks into custom categories (e.g., "Workout Inspiration", "Study Notes").
- **Multi-Channel Sharing**:
  - Direct Message: Select multiple contacts or study squads to send the post directly in private chat.
  - Deep Link Copy: Copies universal `https://timechart.app/p/{id}` link to clipboard.
  - Native System Share: Dispatches post card snapshot to WhatsApp, Telegram, Instagram Stories, Twitter, etc.

### 1.5 Header, Author Identity & Profile Integration
- **Author Identity Header (`PostHeader`)**:
  - Profile avatar with automatic Supabase storage token resolution and fallback initial badge.
  - Author display name accompanied by Blue Verified Creator Checkmark when authenticated.
  - Username handle with tap-to-profile navigation.
  - Live relative timestamp updating every 60 seconds ("just now", "15m", "3h", "2d").
  - "Edited" label when post content has been modified after initial publishing.
  - Visibility audience icon (🌐 Public, 👥 Followers, 🟢 Close Friends, 🔒 Private).
  - Inline One-Tap Follow button for non-followed authors.
  - Pinned post indicator banner featuring push-pin badge for highlighted publications.

### 1.6 Bottom Sheets, Modals & Moderation Controls
- **Post Menu Options Sheet (`PostBottomMenuSheet`)**:
  - *For Post Owners*: Pin/Unpin from Profile, Edit Post, Boost Post / Extend Boost, Copy Link, View Analytics, Delete Post.
  - *For Community Viewers*: Follow/Unfollow User, Mute Author, Mute Specific Keywords/Hashtags, Report Post (Spam, Harassment, Inappropriate), Block User.
- **Share Options Sheet (`PostBottomShareSheet`)**:
  - Chat picker, copy URL, external system share sheet, and owner-only viewer stats.
- **Audience Visibility Picker (`PostVisibilityBottomSheet`)**:
  - Easy selection between Public, Followers Only, Close Friends Ring, and Private Draft.

### 1.8 Futuristic Dual-Perspective View Telemetry & Nova AI Insights
The Social Post module incorporates an industry-leading view telemetry and performance analytics system engineered with custom cyberpunk neon visualizers, dual-perspective routing, and real-time Nova AI audience diagnostics:

- **Dual-Perspective Routing**:
  - Automatically identifies whether the active user is the post author or an external community viewer.
  - Tapping the views button or share sheet analytics tile seamlessly routes to the appropriate interface:
    - *For Post Creators*: Opens the 4-tab **Creator Studio Analytics** (`PostAnalyticsBottomSheet`).
    - *For Community Viewers*: Opens **Post Pulse & Virality Telemetry** (`PublicPostTelemetryBottomSheet`).

- **Post Pulse & Public Telemetry (`PublicPostTelemetryBottomSheet`)**:
  - **Virality Hologram Gauge**: 270° sweep radial arc visualizer displaying the dynamic virality score (0 - 100), algorithmic tier badge (⚡ Hyper-Viral, 🔥 Trending, 🚀 Rising, 📈 Steady, 👁️ Normal), and hourly view velocity rate.
  - **Interactive Sparkline Timeline (`FuturisticSparklineChart`)**:
    - Smooth cubic bezier neon curve with gradient glow fill.
    - Touch & drag scrubber displaying live day-by-day views overlay pill.
  - **Growth Dynamic Cards**: Real-time Day-over-Day (DoD) growth percentages, today vs yesterday comparison, and 7-day vs 30-day cumulative volume.
  - **Privacy Guarantee**: Aggregate metrics only; viewer identities are strictly shielded.

- **Creator Studio Analytics (`PostAnalyticsBottomSheet`)**:
  - **Tab 1: Overview**:
    - Large algorithmic reach gauge and 4-metric grid (Unique Reach, Engagement Rate %, Total Comments, Shares & Reposts).
    - Traffic Acquisition Channels breakdown (Feed, Profile, Explore, Search, Hashtag, Story, Reel, Direct).
    - Device and platform distribution bars (Mobile, Tablet, Desktop).
  - **Tab 2: Audience Viewers Studio (`RecentViewersBottomSheet`)**:
    - Interactive viewer search bar filtering handles and display names.
    - Quick filter chips: All Viewers, Mutual Friends, Followers, Discoveries (non-followers).
    - Circular watch progress indicator ring around each viewer's avatar.
    - Relationship pills: "Mutual" (Neon Magenta) and "Follows you" (Cyberpunk Cyan).
    - Watch completion badges: "100% ✓" or exact watch percentage.
  - **Tab 3: Retention Waterfall (`FuturisticRetentionWaterfallChart`)**:
    - Continuous second-by-second watch drop-off curve (0s Start, 3s Hook, 50% Watch, 100% Finish).
    - Automated 3-second hook benchmark indicator.
    - Average watch duration dwell time and watch-through completion rate.
  - **Tab 4: Nova AI Post Audit (`NovaAiInsightCard`)**:
    - AI Hook Retention Score meter with dynamic color coding (Green >=75%, Amber 50-74%, Red <50%).
    - Real-time virality diagnosis and algorithmic trajectory assessment.
    - Key content strength and retention drop-off analysis.
    - Tactical growth recommendations with glowing diamond vectors.
    - One-tap suggested tactical action button.

- **Interactive Feed & Action Bar Integration (`PostActions` & `BasePostCard`)**:
  - Dedicated bar-chart views action button positioned in the primary post action row.
  - Displays formatted real-time views count (e.g. `1.5K`, `24K`).
  - Single tap triggers contextual dual-perspective bottom sheet.

### 1.7 Rich Text, Mentions & Hashtags
- **Interactive @Mentions**: Highlighted in primary accent color; tapping navigates directly to the mentioned user's profile.
- **Interactive #Hashtags**: Highlighted in secondary accent color; tapping opens the hashtag search discovery feed.
- **Smart Expand/Collapse Engine (`PostCaption`)**:
  - Automatically calculates text height using `TextPainter`.
  - Displays "Read more" / "Show less" toggles for posts exceeding 3 lines.
  - Formats standalone hashtag pills when hashtags are placed at the very bottom of the post.

### 1.8 24-Hour Ephemeral Action Stories
- **Story Strip**: Horizontal avatar list at the top of the feed featuring animated gradient active rings.
- **Close Friends Green Ring**: Visual distinction for exclusive stories shared to close friends.
- **Action Stickers**:
  - *Pomodoro Focus Sticker*: Live counter displaying active deep work minutes.
  - *Countdown Milestone Sticker*: Real-time countdown to target exams, launches, or fitness tests.
  - *Task Verification Sticker*: Followers can tap to view verified completion details of daily tasks.
- **24-Hour Automatic Expiration**: Stories vanish from feeds after 24 hours while remaining in the author's personal archive.

### 1.9 Reels & Short-Form Video Hub
- Full-screen vertical 9:16 scrollable video player feed.
- Seamless auto-play and loop behavior with audio mute/unmute overlay controls.
- Original audio attribution track with soundwave animation.
- One-tap access to creator profile and pinned goal progress.

### 1.10 Nova AI Media Intel & Smart Chaptering
- **Nova Media Intel Hub (`NovaMediaSummarySheet`)**:
  - Real-time AI transcription and contextual executive summary for audio and video posts.
  - Smart Chapter Extraction: Breaks long videos and podcasts into clickable timestamped chapters.
  - 1-Tap "Convert to Day Task": Extracts actionable advice from videos or articles and converts them into personal schedule items.
  - Interactive Scrubber: Tapping any chapter timestamp seeks the media player directly to that segment.

### 1.11 Analytics, Impressions & Monetization
- **Owner Analytics Dashboard**:
  - Total impressions, unique reach, watch-time retention curves, and engagement breakdown.
  - Story Viewer Sheet: Chronological list of users who watched an action story with real-time timestamps.
- **Sponsored Ads & Post Boosting**:
  - Sponsored banner overlay with advertiser information.
  - Customizable Call-to-Action button (e.g., "Learn More", "Get Pass", "Visit Site") launching in-app browser.
  - Auto-demotion: Expired sponsored boosts automatically transition to private visibility to prevent stale ads.

### 1.12 Offline-First Architecture & State Synchronization
- **PowerSync SQLite Engine**: Complete offline read/write support for posts, comments, likes, and bookmarks.
- **Optimistic State Management**: Likes, bookmarks, and comments update instantly in the UI before network confirmation.
- **Background Upload Manager**: Compresses and uploads large video and carousel assets in background isolate tasks.

### 1.13 Profile-Wide View Telemetry & Creator Studio Pro (`ProfileAnalyticsScreen` & `PublicCreatorPulseScreen`)
The profile analytics experience has been re-architected into a state-of-the-art dual-perspective telemetry command center:

- **Dual-Perspective Routing**:
  - Automatically compares `userId == currentUser?.id` (or receives explicit `isOwner` parameter).
  - *For Profile Owners*: Renders the full **Creator Studio Pro** telemetry suite.
  - *For Public Viewers*: Renders **Public Creator Pulse** (`PublicCreatorPulseScreen`) with strict privacy guarantees.
  - *Live Preview Toggle*: Owners can tap the **Preview Public View** eye toggle in the top AppBar to inspect their public telemetry in real time.

- **Perspective A: Creator Studio Pro (Owner Mode)**:
  - **Dynamic Time-Range Selector**: Fluid pill switcher for 7 Days, 30 Days, and 90 Days with smooth animated highlight.
  - **Telemetry Hero Card**: Creator avatar, verified creator badge, DoD growth rate pill (`+X.X% DoD`), today/yesterday views, and real-time hourly velocity (`X.X/hr`).
  - **4-Metric Holographic Grid**:
    - *Total Views*: Cumulative views over the selected time window.
    - *Engagements*: Sum of reactions, comments, shares, and saves with audience response percentage.
    - *Reels Impact*: Percentage of overall views driven by short-form reels with raw views counter.
    - *Virality Momentum*: Active tier badge (`HYPER-VIRAL`, `TRENDING`, `RISING`, `STEADY`, `NORMAL`) with 0–100 score.
  - **Content Format Velocity Breakdown**: Stacked segmented distribution bar comparing Reels (Cyan `#00F0FF`), Standard Posts (Purple `#7000FF`), and Stories (Orange `#FF9100`) with per-type item and views totals.
  - **Views Velocity Curve (`FuturisticSparklineChart`)**: Interactive cubic bezier curve showing daily trajectory over the selected time range with glow fill and hover data overlays.
  - **Traffic Discovery Sources Matrix (`viewsBySource`)**: Breakdown across Feed, Explore, Profile, Share, Direct, Hashtag, and Search with percentage indicators and icons.
  - **Nova AI Creator Studio Audit Card (`NovaProfileAiInsight`)**: In-depth cognitive performance audit detailing key takeaways, bulleted strengths, growth opportunities, and 1-tap suggested next actions.
  - **Top Performing Content Leaderboard**: Ranked showcase (#1, #2, #3, ...) displaying format badges (`REEL` vs `POST`), captions, views, likes, and comments.

- **Perspective B: Public Creator Pulse (Viewer & Community Mode)**:
  - **Public Telemetry Header**: Verified creator badge and public reach status.
  - **Holographic Virality Gauge (`ViralityHologramGauge`)**: Radial arc visualizer displaying the creator's virality score (0 - 100), tier, and velocity per hour.
  - **3 Public Impact Metric Cards**: Clean cards for Public Views, Total Reactions, and Community Discussions (Comments & Shares).
  - **Audience Format Reach**: Reels vs Standard Posts public reach distribution ratio.
  - **Nova AI Community Spotlight**: Spectator-focused analysis highlighting community momentum and signature content styles.
  - **Trending Public Content**: Top 3 public posts with view and reaction counters.
  - **Privacy Guarantee Shield**: Reassures viewers that individual viewer identities, traffic routes, and device diagnostics are strictly private to the creator.

### 1.14 Dedicated Social View AI Service (`SocialViewAIService`)
Located at `lib/ai_services/features/social/social_view_ai_service.dart`, this dedicated cognitive AI engine powers all profile-level and view-model intelligence:
- **`generateCreatorStudioAudit`**:
  - Analyzes creator's total views, DoD growth rate, reels vs posts ratio, engagement rates, and traffic channels.
  - Outputs `NovaProfileAiInsight`: Creator Health Score (0-100), Virality Trajectory, Executive Summary, Key Strengths, Growth Gaps, Golden Hour to Post, Actionable Growth Hacks, and Benchmark Rating.
- **`generatePublicCommunityPulse`**:
  - Generates spectator-facing community spotlights and audience vibe tags for profile visitors.
- **Cognitive Infrastructure & Guardrails**:
  - **1-Hour In-Memory Cache**: Prevents duplicate LLM invocations and excessive token expenditure.
  - **Token Quota Verification (`TokenManagerService`)**: Verifies token balances before triggering AI reasoning (`NovaTaskCategory.deepReasoning`).
  - **Offline Heuristics Engine**: Deterministic fallback synthesizing real metrics into structured insights when offline or quota-limited.

---

## 2. Notifications & Trigger Conditions

### 2.1 Notification Channel Configuration
- **Channel ID**: `social_interactions`
- **Channel Name**: `Social & Community Alerts`
- **Channel Description**: Notifications for reactions, comments, replies, mentions, reposts, and follow requests.
- **Importance**: `Importance.max`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_social_notification`
- **Large Icon**: `@drawable/brand_logo`

---

### 2.2 Notification Registry & Exact Conditions

| Notification Type | Trigger Event / Source | Target Screen | Preconditions & Trigger Logic | Invalidation / Dismissal Condition |
| :--- | :--- | :--- | :--- | :--- |
| `social_new_reaction` | User reacts to a post or comment (`reactions` table) | `user_post_feed` (focus on target post) | 1. `NEW.target_type IN ('post', 'comment')`.<br>2. Recipient is post/comment owner (`recipient_id != NEW.user_id`).<br>3. Recipient has reaction notifications enabled in preferences. | Dismissed on tap or when reaction is removed before view. |
| `social_new_comment` | User leaves a root comment on a post (`comments` table) | `user_post_feed` (opens comment bottom sheet) | 1. `NEW.parent_comment_id IS NULL`.<br>2. Author is not commenting on their own post (`post.user_id != NEW.user_id`).<br>3. Post has `allow_comments = true`. | Dismissed when user opens the post comment section. |
| `social_new_reply` | User replies to an existing comment (`comments` table) | `user_post_feed` (expands parent comment thread) | 1. `NEW.parent_comment_id IS NOT NULL`.<br>2. Replier is not the parent comment author.<br>3. `depth <= 4`. | Dismissed when user views or replies to the thread. |
| `mention` | User is @mentioned in post caption or comment | `user_post_feed` (highlights mention) | 1. Content contains `@username`.<br>2. Mentioned user exists and has active profile.<br>3. Mentioned user is not the author. | Cleared upon navigation to referenced post. |
| `social_new_follower` | User receives a new follower (`follows` table) | `user_profile` (navigates to follower profile) | 1. `NEW.status = 'active'`.<br>2. Target user is not blocked.<br>3. `follower_id != following_id`. | Dismissed on tap or when user follows back. |
| `social_follow_request` | Follow request submitted for private profile | `follow_requests` (approval sheet) | 1. Target user has private profile enabled.<br>2. Follow record inserted with `NEW.status = 'pending'`. | Cleared when request is accepted or rejected. |
| `social_new_repost` | User reposts or quotes another creator's post | `user_post_feed` | 1. `post_reposts` record inserted.<br>2. Original post author != reposter.<br>3. Respects user repost alert settings. | Cleared on tap. |
| `post_quota_warning` | User reaches daily posting threshold (e.g. 2/2 Free) | `create_post` (upgrade paywall modal) | 1. User attempts post creation after hitting daily quota limit.<br>2. Triggered client-side or upon SQL exception return. | Cleared when user upgrades tier or day resets at midnight UTC. |
| `pinned_post_expiring`| Pinned post duration approaching 7-day limit | `user_profile` | 1. Creator VIP pinned post reaches 6 days 12 hours since pin.<br>2. Prompts user to renew pin via Super Boost pass. | Cleared when post is unpinned or renewed. |

---

### 2.3 Unified Notification Content & Format

All Social notifications utilize the client-side `NotificationContentBuilder` and Nova voice generation engine:
- **Title Format**: `🌐 Social · {ActorName}`
- **Body & Copy Rules**:
  - `social_new_reaction`: `"{ActorName} reacted with {ReactionEmoji} to your {TargetType}."`
  - `social_new_comment`: `"{ActorName} commented: \"{CommentPreview}\""`
  - `social_new_reply`: `"{ActorName} replied to your comment: \"{ReplyPreview}\""`
  - `mention`: `"{ActorName} mentioned you in a {TargetType}: \"{Snippet}\""`
  - `social_new_follower`: `"{ActorName} started following your productivity journey."`
  - `social_follow_request`: `"{ActorName} requested to follow your private feed."`
  - `social_new_repost`: `"{ActorName} shared your milestone to their followers."`
  - `post_quota_warning`: `"Daily post limit reached. Upgrade to Pro or VIP for unlimited posts."`
  - `pinned_post_expiring`: `"Your pinned post expires in 12 hours. Tap to extend with Super Boost."`
- **Data Payload**:
  - Always includes `post_id`, `target_id`, `screen: "user_post_feed"`, `actor_name`, `sender_avatar`, and `type`.
  - Facilitates instant deep-linking to the exact post, comment thread, or user profile screen.

