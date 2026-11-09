# 🌐 Social Post Module — Business Logic & Database Specification

A complete backend and system specification covering **Status Calculations & Lifecycles**, **Quotas & Subscription Guards**, **Original JSON Schemas**, **Database Architecture (SQL DDL)**, **RPC Stored Procedures**, **Triggers**, **Row Level Security (RLS)**, **Indexes**, and **Offline PowerSync Rules** for the Time Chart Social Post ecosystem.

---

## 🧭 1. Status Calculation & Lifecycle Logic

### A. Post Status & Publication Lifecycle
* **Draft (`draft`)**:
  * Temporary post state saved locally or in cloud before publication.
  * Not visible in any public or follower feed. Does not count against daily post quotas.
* **Published (`published`)**:
  * Default active state upon successful creation via `public.create_post` or `public.share_source_as_post`.
  * Timestamps recorded: `created_at` and `published_at` (UTC).
  * Automatically synced to followers' feeds and global explore algorithms according to visibility.
* **Scheduled (`scheduled`)**:
  * Created with a future publication timestamp (`published_at > NOW()`).
  * Filtered out of public feed queries until `published_at <= NOW()`.
* **Archived (`archived`)**:
  * Hidden from user's public profile grid and community feeds.
  * Preserved in author's private archive list; counters, comments, and reactions remain intact.
* **Deleted (`deleted`)**:
  * Supports soft-delete (`status = 'deleted'`) and permanent hard delete via `public.delete_post(post_id)`.
  * On deletion, cascading triggers decrement user post counts in `public.user_profiles.posts_count`.

### B. Audience Visibility Rules
| Visibility Tier | Enum Value | Feed Distribution | Access Criteria |
| :--- | :--- | :--- | :--- |
| **Public** | `'public'` | Home Feed, Explore Feed, Tag Searches, Profile Grid | Accessible to all authenticated users |
| **Followers** | `'followers'` | Following Feed, Profile Grid (Followers only) | Author must be followed with `status = 'active'` |
| **Close Friends** | `'close_friends'` | Close Friends Green Ring Feed | Target must have `relationship = 'close_friend'` in `public.follows` |
| **Private** | `'private'` | Author Profile Only | Strictly accessible only by post author (`auth.uid() = user_id`) |

### C. 13 Supported Post Types & Data Constraints
Enforced via SQL trigger `trg_enforce_post_type_and_media_count`:
1. `day_task`: Linked to a single-day focus task. Requires `source_id` pointing to `public.day_tasks(id)` and `source_type = 'day_task'`.
2. `weekly_task`: Linked to a weekly goal. Requires `source_id` pointing to `public.week_tasks(id)` and `source_type = 'weekly_task'`.
3. `long_goal`: Linked to a milestone/long goal. Requires `source_id` pointing to `public.long_goals(id)` and `source_type = 'long_goal'`.
4. `bucket_model`: Linked to bucket list achievement. Requires `source_id` pointing to `public.bucket_lists(id)`.
5. `diary_entry`: Linked to personal reflection. Requires `source_id` pointing to `public.diary_entries(id)`.
6. `advertisement`: Sponsored business post. Must contain valid `ad_data` (headline, target URL, CTA type, budget).
7. `article`: Long-form publication. Must contain non-null `article_data` (title, read time, markdown/HTML body).
8. `video`: Single video upload. Max media count = 1.
9. `image`: Photo carousel or single photo. Max media count = 10.
10. `poll`: Interactive survey. Must contain `poll_data` with question, 2-6 options, and expiration timestamp.
11. `audio`: Podcast or voice snippet. Must contain audio URL and duration.
12. `reel`: Full-screen 9:16 short video. Max media count = 1.
13. `story`: 24-hour ephemeral post. Automatically expires after 24 hours (`NOW() > published_at + INTERVAL '24 hours'`).

### D. Poll Lifecycle & Voting Logic
* Handled via atomic RPC `public.vote_poll(post_id, option_index)`.
* **Validation**:
  * Checks if `poll_data->>'expires_at'` has passed. If expired, raises `'Poll has already ended'`.
  * Verifies `option_index` is between `0` and `jsonb_array_length(options) - 1`.
* **Single Vote Enforcement**:
  * Tracks voters inside `poll_data.voters` array: `[{"user_id": "...", "option": 0, "voted_at": "..."}]`.
  * If `user_id` already exists in `voters`, raises `'User has already voted'`.
* **Atomic Counter Update**:
  * Increments `votes` counter on the selected option.
  * Increments `total_votes` on `poll_data`.
  * Recalculates `percentage` for all options atomically in SQL.

### E. Comment Threading & Path Calculation
* Utilizes **Materialized Path** hierarchy stored in `comments.path` (e.g. `0001.0002.0001`).
* **Max Depth**: Enforced at maximum 4 levels (`depth <= 4`).
* **Root Comments**: `parent_comment_id IS NULL`, `depth = 1`, `path = lpad(seq, 4, '0')`.
* **Replies**: `parent_comment_id = parent.id`, `depth = parent.depth + 1`, `path = parent.path || '.' || lpad(seq, 4, '0')`.
* **Pinned Comment**: Author can pin strictly **1 comment per post** via `public.toggle_pin_comment(comment_id)`. Previous pinned comment is automatically unpinned.
* **Moderation**: Post authors and comment authors can hide/unhide comments via `public.hide_comment(comment_id)`.

### F. Follow Relationship Lifecycle
* Enforced in `public.follows` table with uniqueness constraint `UNIQUE(follower_id, following_id)`.
* **Self-follow prevented**: `CHECK(follower_id != following_id)`.
* **States**:
  * `active`: Follower relationship active; target posts appear in follower's feed.
  * `pending`: For private accounts, awaits approval via `public.respond_follow_request(follower_id, 'accept' | 'reject')`.
  * `blocked`: User blocked via `public.block_user(target_user_id)`. Mutually severs follow links.
* **Relationship Tags**: `'follow'`, `'close_friend'`, `'favorite'`, `'muted'`, `'restricted'`.
* **Automatic Counter Triggers**: Trigger `trg_update_user_follow_counts` automatically maintains `followers_count` and `following_count` in `public.user_profiles`.

### G. Save & Collection Lifecycle
* Enforced in `public.saves` table with uniqueness constraint `UNIQUE(user_id, post_id)`.
* **Default Collection**: Posts saved without collection default to `'All Posts'`.
* **Custom Collections**: Users can create arbitrary collections (e.g., "Fitness Goals", "Design Ideas").
* **Collection Management**: Stored procedures allow moving saves (`move_save_to_collection`), renaming collections (`rename_collection`), and deleting collections (`delete_collection` with option to keep or delete saved posts).
* **Automatic Counter Triggers**: `fn_update_post_save_count()` increments/decrements `posts.saves_count`.

### H. Dual-Perspective View Telemetry & Nova AI Analytics Lifecycle
The Time Chart social ecosystem implements a **Dual-Perspective Telemetry Architecture** providing deep creator intelligence while enforcing strict privacy for community viewers:

#### 1. Dual-Perspective Access Matrix
| Persona | Screen / Bottom Sheet | Telemetry Scope & Privacy Boundary |
| :--- | :--- | :--- |
| **Post Creator / Owner** (`auth.uid() = post.user_id`) | **Creator Studio Analytics** (`PostAnalyticsBottomSheet`) | **Full Creator Fidelity**: Recent viewers list with usernames, avatars, follower & mutual status, second-by-second watch retention %, traffic acquisition channels (feed, explore, story, share, direct), device distribution, and Nova AI post diagnostics. |
| **Community Viewer / Public** (`auth.uid() != post.user_id`) | **Public Post Telemetry** (`PublicPostTelemetryBottomSheet`) | **Privacy-Guaranteed Aggregates**: Zero personal viewer identities disclosed. Surfaces public virality score (0-100), algorithmic tier badge, 24h velocity rate, and interactive sparkline timeline. |

#### 2. Virality Scoring & Algorithmic Tier Classification
Virality is computed in real time via the SQL stored procedure `public.get_public_post_telemetry`:
$$\text{Virality Score} = \min\left(100, \frac{(\text{shares} \times 4.5) + (\text{comments} \times 2.5) + (\text{likes} \times 1.0) + (\text{velocity/hr} \times 3.0)}{\max\left(1, \frac{\text{views}}{15.0} + 5.0\right)} \times 10\right)$$

| Virality Tier | Score Range | Badge & Emoji | Algorithmic Distribution Implication |
| :--- | :--- | :--- | :--- |
| **`HYPER_VIRAL`** | `80.0 – 100.0` | ⚡ Hyper-Viral (Neon Magenta `#FF007F`) | Promoted to global explore top banner, community spotlights, and high-frequency push recommendations. |
| **`TRENDING`** | `60.0 – 79.9` | 🔥 Trending (Neon Orange `#FF6D00`) | Prioritized in regional feeds, hashtag highlights, and follower notification digests. |
| **`RISING`** | `35.0 – 59.9` | 🚀 Rising (Cyberpunk Cyan `#00F0FF`) | Seeded to explore candidate queues and active follower feeds. |
| **`STEADY`** | `15.0 – 34.9` | 📈 Steady (Neon Green `#00E676`) | Standard chronological follower distribution. |
| **`NORMAL`** | `< 15.0` | 👁️ Normal (Muted Silver `#90CAF9`) | Organic direct and profile discovery. |

#### 3. Audience Watch Retention & Hook Waterfall Analysis
* **3-Second Hook Window**: Industry standard threshold. If retention at 3s exceeds **60%**, the content triggers high-velocity algorithmic signals.
* **Continuous Progress Tracking**: Video players dispatch debounced progress updates via `public.update_view_progress(p_post_id, p_duration, p_percent, p_completed)`.
* **Audience Dwell Metric**: Average dwell duration in seconds compared against overall media duration.

#### 4. Real-time Nova AI Post Audit Engine
The `NovaAiPostInsight` engine synthesizes engagement signals to generate:
* **Hook Retention Score (0 - 100)**: Evaluates early frame retention and repeat rates.
* **Virality Diagnosis**: Algorithmic assessment of reach velocity and audience engagement.
* **Key Strength & Drop-Off Alert**: Identifies what captivated viewers and the exact pacing drop-off point.
* **Tactical Growth Recommendations**: 3 actionable next steps (e.g., pin discussion prompt, cross-post to story, plan follow-up reel).

#### 5. Profile-Wide Telemetry & Day-over-Day (DoD) Growth Logic
Aggregates content performance across all publications by author (`user_id`):
- **Day-over-Day (DoD) Growth Rate**:
  $$\text{DoD Growth \%} = \begin{cases} 100.0 & \text{if } \text{viewsYesterday} = 0 \text{ and } \text{viewsToday} > 0 \\ 0.0 & \text{if } \text{viewsYesterday} = 0 \text{ and } \text{viewsToday} = 0 \\ \min\left(999.0, \max\left(-100.0, \frac{\text{viewsToday} - \text{viewsYesterday}}{\text{viewsYesterday}} \times 100.0\right)\right) & \text{otherwise} \end{cases}$$
- **Content Format Velocity Breakdown**:
  Calculates the proportional distribution of views generated across content formats:
  $$\text{Reels View Share} = \frac{\text{reelsViews}}{\text{totalViews}}, \quad \text{Posts View Share} = \frac{\text{postsViews}}{\text{totalViews}}, \quad \text{Stories View Share} = \frac{\text{storiesViews}}{\text{totalViews}}$$
- **Hourly View Velocity**:
  $$\text{Velocity / Hour} = \frac{\text{viewsToday}}{24.0}$$
- **Profile Virality Momentum Scoring**:
  $$\text{Virality Score} = \min\left(100.0, \frac{(\text{shares} \times 3.5) + (\text{comments} \times 2.0) + (\text{reactions} \times 0.8)}{\text{totalViews} + 15} \times 100.0\right)$$

#### 6. Cognitive Social View AI Architecture (`SocialViewAIService`)
- **Owner Creator Studio Audit**: Synthesizes retention metrics, engagement velocity, and traffic source channels into actionable strategy (`generateCreatorStudioAudit`). Produces `creatorHealthScore`, `viralityTrajectory`, `goldenHourToPost`, and `actionableHacks`.
- **Public Community Spotlight**: Spectator-safe AI generation highlighting why the creator resonates and their community vibe tags (`generatePublicCommunityPulse`).
- **Resilience Engine**: Enforces in-memory 1-hour cache TTL and falls back to deterministic heuristic intelligence when device is offline or token quotas are depleted.

---

## 💳 2. Quotas, Limits & Monetization Business Logic

Enforced via `package/helpers_functions/subscription_helpers_sql/social_chats/post_billing.sql`:

### A. Daily Post Creation Quotas
The daily post quota applies **strictly to standard social feed posts** created via `CreatePostScreen` (`create_post_screen.dart`), such as editorial articles, photos/video carousels, audio voice notes, polls, reels, and reposts.

| Subscription Tier | Allowed Standard Feed Posts / 24 Hours | Limit Exceeded Action |
| :--- | :--- | :--- |
| **Free** | `2 posts / day` | SQL Exception: `Daily post quota reached (2 posts max for free tier). Upgrade your plan to post more.` |
| **Pro** | `5 posts / day` | SQL Exception: `Daily post quota reached (5 posts max for pro tier). Upgrade your plan to post more.` |
| **Ultimate / VIP / Squad** | `Unlimited (999,999)` | Unlimited posting permitted |

#### 🛡️ Exemptions From Post Quota (Completely Free & Unlimited Across All Tiers)
1. **BGDW Sharing Screen (`post_bgdw_screen.dart`)**:
   - **Types**: `day_task`, `weekly_task`, `long_goal`, `bucket_model`, `diary_entry`.
   - **Rule**: Entirely **out of subscription plan limits**. Users can share unlimited tasks, goals, bucket items, and diary reflections regardless of their tier.
   - **Quota Impact**: BGDW posts do **not** consume daily post quota slots and do not check `EntitlementGuard.canCreateSocialPost`.
2. **24-Hour Action Stories (`SocialFormatMode.story`)**:
   - **Type**: `story` (stored in `posts` table with `post_type = 'story'` and `action_stories` table).
   - **Rule**: Ephemeral 24-hour stories are **out of the post limit plan**. Users across all tiers can publish stories freely without restriction.
   - **Quota Impact**: Story publications do **not** decrement daily post slots and are exempt from backend quota triggers.

### B. Pinned Posts Monetization Guard
* **Creator VIP & Mentor VIP**: Granted **1 free pinned post per 7-day rolling window**.
* **Super Boost Pass (₹99)**: Any user with an active transaction (`status = 'success'`) for plans `boost_super_15d`, `super_boost`, or `boost_15d` within the last 15 days can pin up to their active boost limit.
* **Unauthorized Pinned Post Attempt**: Blocked with SQL Exception:
  * Non-VIP: `'Creator VIP pinned post quota reached (1 free pinned post per week). Upgrade with Super Boost to pin more.'`

### C. Sponsored Ads & Boosted Posts
* Setting `is_sponsored = TRUE` or `is_boosted = TRUE` requires:
  1. Active Ad Campaign or Super Boost payment transaction.
  2. Or request executed by `service_role`.

---

## 📦 3. Original Module Reference (JSON Schemas)

### A. `PostModel` JSON Representation
```json
{
  "id": "e4b6d8a1-7c23-4e89-912f-5a1e8c9d2f34",
  "user_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "content": "Crushed my 10km morning run in 48 minutes! Consistency is key. 🏃💨 #FitnessGoals #TimeChart",
  "post_type": "day_task",
  "visibility": "public",
  "status": "published",
  "media_urls": [
    "https://storage.timechart.app/posts/run_map.png",
    "https://storage.timechart.app/posts/finish_line.jpg"
  ],
  "source_type": "day_task",
  "source_id": "9c0415ba-198f-48eb-a946-bb8d53448132",
  "source_data": {
    "task_id": "9c0415ba-198f-48eb-a946-bb8d53448132",
    "task_name": "🏃 10km Morning Endurance Run",
    "category": "Fitness & Health",
    "duration_minutes": 48,
    "points_earned": 85,
    "completion_date": "2026-11-01T07:30:00Z",
    "verification_proof_hash": "sha256-a8f9c4d2e1b3056789abcdef...",
    "status": "completed"
  },
  "poll_data": null,
  "article_data": null,
  "ad_data": null,
  "story_data": null,
  "reel_audio_data": null,
  "tags": ["FitnessGoals", "TimeChart", "Endurance"],
  "likes_count": 142,
  "comments_count": 19,
  "reposts_count": 7,
  "saves_count": 23,
  "views_count": 1250,
  "shares_count": 12,
  "is_pinned": false,
  "is_boosted": false,
  "is_sponsored": false,
  "published_at": "2026-11-01T07:45:00Z",
  "created_at": "2026-11-01T07:45:00Z",
  "updated_at": "2026-11-01T07:45:00Z"
}
```

### B. `CommentModel` JSON Representation
```json
{
  "id": "7a1b2c3d-4e5f-6a7b-8c9d-0e1f2a3b4c5d",
  "post_id": "e4b6d8a1-7c23-4e89-912f-5a1e8c9d2f34",
  "user_id": "91a2b3c4-d5e6-7f8a-9b0c-1d2e3f4a5b6c",
  "parent_comment_id": null,
  "content": "Incredible pace! What shoe rotation did you use for this?",
  "path": "0001",
  "depth": 1,
  "likes_count": 8,
  "dislikes_count": 0,
  "replies_count": 2,
  "is_pinned": true,
  "is_hidden": false,
  "created_at": "2026-11-01T08:00:00Z",
  "updated_at": "2026-11-01T08:00:00Z"
}
```

### C. `ReactionModel` JSON Representation
```json
{
  "id": "3f4a5b6c-7d8e-9f0a-1b2c-3d4e5f6a7b8c",
  "user_id": "91a2b3c4-d5e6-7f8a-9b0c-1d2e3f4a5b6c",
  "target_type": "post",
  "target_id": "e4b6d8a1-7c23-4e89-912f-5a1e8c9d2f34",
  "reaction_type": "celebrate",
  "created_at": "2026-11-01T08:05:00Z"
}
```

---

## 🗄️ 4. Database Architecture & SQL Schema Specifications

### A. Table: `public.posts`
```sql
CREATE TABLE IF NOT EXISTS public.posts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    content TEXT,
    post_type TEXT NOT NULL CHECK (post_type IN (
        'day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry',
        'advertisement', 'article', 'video', 'image', 'poll', 'audio', 'reel', 'story'
    )),
    visibility TEXT DEFAULT 'public' CHECK (visibility IN ('public', 'followers', 'close_friends', 'private')),
    status TEXT DEFAULT 'published' CHECK (status IN ('draft', 'published', 'scheduled', 'archived', 'deleted')),
    media_urls TEXT[] DEFAULT '{}',
    source_type TEXT CHECK (source_type IN ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry')),
    source_id UUID,
    source_data JSONB,
    poll_data JSONB,
    article_data JSONB,
    ad_data JSONB,
    story_data JSONB,
    reel_audio_data JSONB,
    tags TEXT[] DEFAULT '{}',
    likes_count INTEGER DEFAULT 0,
    comments_count INTEGER DEFAULT 0,
    reposts_count INTEGER DEFAULT 0,
    saves_count INTEGER DEFAULT 0,
    views_count INTEGER DEFAULT 0,
    shares_count INTEGER DEFAULT 0,
    is_pinned BOOLEAN DEFAULT FALSE,
    is_boosted BOOLEAN DEFAULT FALSE,
    is_sponsored BOOLEAN DEFAULT FALSE,
    published_at TIMESTAMPTZ DEFAULT NOW(),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);
```

### B. Table: `public.comments`
```sql
CREATE TABLE IF NOT EXISTS public.comments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    post_id UUID NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    parent_comment_id UUID REFERENCES public.comments(id) ON DELETE CASCADE,
    content TEXT NOT NULL,
    media_url TEXT,
    path TEXT NOT NULL,
    depth INTEGER DEFAULT 1 CHECK (depth >= 1 AND depth <= 4),
    likes_count INTEGER DEFAULT 0,
    dislikes_count INTEGER DEFAULT 0,
    replies_count INTEGER DEFAULT 0,
    is_pinned BOOLEAN DEFAULT FALSE,
    is_hidden BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);
```

### C. Table: `public.reactions`
```sql
CREATE TABLE IF NOT EXISTS public.reactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    target_type TEXT NOT NULL CHECK (target_type IN ('post', 'comment')),
    target_id UUID NOT NULL,
    reaction_type TEXT NOT NULL CHECK (reaction_type IN (
        'like', 'love', 'celebrate', 'support', 'insightful', 'curious',
        'haha', 'wow', 'sad', 'angry', 'dislike'
    )),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, target_type, target_id)
);
```

### D. Table: `public.follows`
```sql
CREATE TABLE IF NOT EXISTS public.follows (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    follower_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    following_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    status TEXT DEFAULT 'active' CHECK (status IN ('active', 'pending', 'blocked')),
    relationship TEXT DEFAULT 'follow' CHECK (relationship IN ('follow', 'close_friend', 'favorite', 'muted', 'restricted')),
    notifications JSONB DEFAULT '{"posts": true, "stories": true, "reels": true, "live": true, "all": true}'::jsonb,
    show_in_feed BOOLEAN DEFAULT TRUE,
    feed_priority INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(follower_id, following_id),
    CHECK(follower_id != following_id)
);
```

### E. Table: `public.saves`
```sql
CREATE TABLE IF NOT EXISTS public.saves (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    post_id UUID NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
    collection_name TEXT DEFAULT 'All Posts',
    note TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, post_id)
);
```

### F. Table: `public.post_views`
```sql
CREATE TABLE IF NOT EXISTS public.post_views (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    post_id UUID NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
    user_id UUID REFERENCES public.user_profiles(user_id) ON DELETE SET NULL,
    viewer_ip INET,
    duration_seconds INTEGER DEFAULT 0,
    view_source TEXT DEFAULT 'home_feed' CHECK (view_source IN ('home_feed', 'explore', 'profile', 'direct', 'hashtag')),
    completed BOOLEAN DEFAULT FALSE,
    ad_clicked BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);
```

### G. Table: `public.post_reposts`
```sql
CREATE TABLE IF NOT EXISTS public.post_reposts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.user_profiles(user_id) ON DELETE CASCADE,
    post_id UUID NOT NULL REFERENCES public.posts(id) ON DELETE CASCADE,
    quote_post_id UUID REFERENCES public.posts(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, post_id)
);
```

---

## ⚙️ 5. RPC Stored Procedures & Backend Functions

### A. Posts Submodule (`posts.sql`)
1. **`create_post(...)`**:
   - Creates general media, article, poll, audio, reel, or story posts.
   - Enforces user post quota guards and sets initial counters to 0.
2. **`share_source_as_post(p_source_type, p_source_id, p_content, p_visibility, ...)`**:
   - Atomic RPC that copies canonical task/goal data into `source_data` snapshot.
   - Updates original source's `social_info` column with `{ "is_shared": true, "post_id": "...", "post_type": "..." }`.
   - Embeds cryptographic proof hash of achievement.
3. **`get_shared_content_data(p_source_type, p_source_id)`**:
   - Queries source tables (`day_tasks`, `week_tasks`, `long_goals`, `bucket_lists`, `diary_entries`) and formats unified snapshot for creation preview.
4. **`get_home_feed(p_user_id, p_limit, p_offset)`**:
   - High-performance algorithm joining `posts`, `user_profiles`, `follows`, and user interaction flags (`is_liked`, `is_saved`, `is_reposted`).
   - Prioritizes close friends and high `feed_priority` followed users.
5. **`vote_poll(p_post_id, p_option_index)`**:
   - Atomic survey vote register. Validates deadline, verifies single vote, updates option counts and percentages.
6. **`delete_post(p_post_id)`**:
   - Author or admin safe deletion. Cascades deletions and decrements `posts_count`.

### B. Comments Submodule (`comments.sql`)
1. **`add_comment(p_post_id, p_content, p_parent_id, p_media_url)`**:
   - Computes sequence number, materialized `path`, and enforces `depth <= 4`.
   - Increments parent comment `replies_count` and post `comments_count`.
2. **`get_post_comments(p_post_id, p_parent_id, p_limit, p_offset)`**:
   - Returns hierarchically sorted comments ordered by `is_pinned DESC, path ASC, created_at ASC`.
3. **`edit_comment(p_comment_id, p_content)`**:
   - Modifies comment text and updates `updated_at`.
4. **`delete_comment(p_comment_id)`**:
   - Deletes comment and automatically cascades to sub-replies via database foreign key.
5. **`toggle_pin_comment(p_comment_id)`**:
   - Unpins existing pinned comment on the post and pins the specified comment (strictly 1 pinned comment per post).
6. **`hide_comment(p_comment_id)`**:
   - Toggles `is_hidden` for moderation purposes.
7. **`like_comment(p_comment_id)` / `dislike_comment(p_comment_id)`**:
   - Updates comment sentiment counters.

### C. Reactions Submodule (`reactions.sql`)
1. **`toggle_reaction(p_target_type, p_target_id, p_reaction_type)`**:
   - If reaction does not exist: inserts reaction and increments target `likes_count`.
   - If reaction exists with same type: deletes reaction and decrements counter.
   - If reaction exists with different type: updates `reaction_type` preserving count.
2. **`get_reaction_users(p_target_type, p_target_id, p_reaction_type, p_limit, p_offset)`**:
   - Fetches users who reacted with profile avatars, usernames, and follow statuses.

### D. Follows Submodule (`follows.sql`)
1. **`toggle_follow(p_following_id)`**:
   - Toggles follow state: handles immediate active follow or pending request based on privacy settings.
2. **`respond_follow_request(p_follower_id, p_action)`**:
   - Accepts or rejects pending follow requests for private profiles.
3. **`update_follow_relationship(p_following_id, p_relationship, ...)`**:
   - Updates relationship tier (e.g., marks as `close_friend` or `muted`).
4. **`block_user(p_target_user_id)` / `unblock_user(p_target_user_id)`**:
   - Establishes two-way block isolation between users.
5. **`get_followers(p_user_id)` / `get_following(p_user_id)`**:
   - Paginated list of followers and following relationships with mutual status indicators.
6. **`get_follow_suggestions(p_user_id, p_limit)`**:
   - Recommends mutual connections, top productive creators, and users with shared category interests.

### E. Saves & Collections Submodule (`saves.sql`)
1. **`toggle_save(p_post_id, p_collection_name, p_note)`**:
   - Booksmarks or un-bookmarks posts and updates `posts.saves_count`.
2. **`get_saved_posts(p_collection_name, p_limit, p_offset)`**:
   - Returns saved posts filtered by collection.
3. **`get_user_collections()`**:
   - Aggregates collection names with post counts and latest preview thumbnails.
4. **`move_save_to_collection(p_post_id, p_new_collection)`**:
   - Organizes bookmark into a new folder.
5. **`rename_collection(p_old_name, p_new_name)` / `delete_collection(p_name, p_delete_posts)`**:
   - Manages collection lifecycle.

### F. Post Views & Analytics Submodule (`post_views.sql`)
1. **`get_public_post_telemetry(p_post_id UUID, p_days INT DEFAULT 30)`**:
   - **Access**: Public / Authenticated.
   - **Returns**: JSON object with `total_views`, `unique_views`, `views_today`, `views_yesterday`, `views_7d`, `views_30d`, `velocity_per_hour`, `virality_score`, `virality_tier`, `average_completion_percent`, and daily `timeline` array.
   - **Privacy Enforcement**: Returns strictly aggregate numbers; zero viewer IDs or profile information.
2. **`get_story_viewers(p_post_id UUID, p_user_id UUID, p_limit INT, p_offset INT)`**:
   - **Access**: Strictly post/story creator (`p_user_id = post.user_id`).
   - **Returns**: Table of viewer profiles containing:
     - `viewer_user_id`, `viewer_username`, `viewer_display_name`, `viewer_profile_url`, `viewed_at`
     - `is_follower`: Boolean indicating whether viewer follows creator.
     - `is_mutual`: Boolean indicating mutual follow relationship.
     - `view_percent`: Audience watch completion percentage (0 - 100).
     - `view_duration_seconds`: Total seconds watched.
     - `completed`: Boolean indicating full media completion.
3. **`get_post_analytics(p_post_id UUID, p_user_id UUID, p_days INT)`**:
   - **Access**: Post creator only.
   - **Returns**: Comprehensive creator metrics including total/unique views, engagement rate, daily view history, traffic source breakdown (feed, explore, profile, search, hashtag, share, direct, ad, story, reel), and device distribution (mobile, tablet, desktop).
4. **`record_view(...)`**:
   - Atomic view logger with per-user-per-day deduplication and device fingerprinting.
5. **`update_view_progress(p_post_id, p_user_id, p_duration, p_percent, p_completed)`**:
   - Debounced progress updater maintaining maximum watched percentage and completion status.

---

## ⚡ 6. Database Triggers & Automated Background Cascades

| Trigger Name | Source Table | Event | Executed Function | Action Summary |
| :--- | :--- | :--- | :--- | :--- |
| `trg_user_post_counts` | `posts` | `AFTER INSERT OR DELETE OR UPDATE OF status` | `internal.fn_update_user_post_counts()` | Automatically updates `user_profiles.posts_count`. |
| `trg_enforce_post_type_and_media_count` | `posts` | `BEFORE INSERT OR UPDATE` | `internal.fn_enforce_post_type_and_media_count()` | Validates media count and payload integrity per post type. |
| `trg_guard_post_creation_billing` | `posts` | `BEFORE INSERT OR UPDATE OF is_pinned` | `internal.fn_guard_post_creation_billing()` | Enforces tier quotas (Free 2/day, Pro 5/day) & pin pass validation. |
| `trg_update_posts_updated_at` | `posts` | `BEFORE UPDATE` | `public.update_updated_at_column()` | Sets `updated_at = NOW()`. |
| `trg_update_post_comment_count` | `comments` | `AFTER INSERT OR DELETE` | `internal.fn_update_post_comment_count()` | Updates `posts.comments_count`. |
| `trg_update_parent_reply_count` | `comments` | `AFTER INSERT OR DELETE` | `internal.fn_update_parent_reply_count()` | Updates `comments.replies_count` for parent comment. |
| `trg_update_post_reaction_count`| `reactions`| `AFTER INSERT OR DELETE` | `internal.fn_update_reaction_counts()` | Updates `posts.likes_count` or `comments.likes_count`. |
| `trg_update_user_follow_counts` | `follows` | `AFTER INSERT OR DELETE OR UPDATE OF status` | `internal.fn_update_user_follow_counts()` | Updates `user_profiles.followers_count` & `following_count`. |
| `trg_update_post_save_count` | `saves` | `AFTER INSERT OR DELETE` | `internal.fn_update_post_save_count()` | Updates `posts.saves_count`. |
| `trg_update_post_view_count` | `post_views` | `AFTER INSERT` | `internal.fn_update_post_view_count()` | Updates `posts.views_count`. |
| `trg_update_post_reposts_count` | `post_reposts` | `AFTER INSERT OR DELETE` | `public.fn_update_post_reposts_count()` | Updates `posts.reposts_count`. |
| `on_new_like` | `reactions` | `AFTER INSERT` | `internal.notify_on_new_like()` | Dispatches `social_new_reaction` to notification queue. |
| `on_new_comment` | `comments` | `AFTER INSERT` | `internal.notify_on_new_comment()` | Dispatches `social_new_comment` or `social_new_reply`. |
| `on_new_follow` | `follows` | `AFTER INSERT OR UPDATE OF status` | `internal.notify_on_new_follow()` | Dispatches `social_new_follower` notification. |

---

## 🛡️ 7. Row-Level Security (RLS) & Access Control Matrix

| Table | Operation | Allowed Actor | Condition / Rule |
| :--- | :--- | :--- | :--- |
| **`posts`** | `SELECT` | Public / Followers | `visibility = 'public' OR user_id = auth.uid() OR (visibility = 'followers' AND EXISTS (SELECT 1 FROM follows WHERE follower_id = auth.uid() AND following_id = posts.user_id AND status = 'active'))` |
| **`posts`** | `INSERT` | Authenticated | `auth.uid() = user_id` (subject to quota trigger) |
| **`posts`** | `UPDATE` | Author / Admin | `auth.uid() = user_id` |
| **`posts`** | `DELETE` | Author / Admin | `auth.uid() = user_id` |
| **`comments`** | `SELECT` | Public | Visible if parent post is visible and `is_hidden = FALSE` (or viewer is author) |
| **`comments`** | `INSERT` | Authenticated | `auth.uid() = user_id` |
| **`comments`** | `UPDATE` | Author | `auth.uid() = user_id` |
| **`comments`** | `DELETE` | Author / Post Author | `auth.uid() = user_id OR auth.uid() = (SELECT user_id FROM posts WHERE id = comments.post_id)` |
| **`reactions`**| `SELECT` | Authenticated | Target post or comment is visible |
| **`reactions`**| `INSERT / DELETE`| Authenticated | `auth.uid() = user_id` |
| **`follows`** | `SELECT` | Authenticated | `follower_id = auth.uid() OR following_id = auth.uid() OR status = 'active'` |
| **`follows`** | `INSERT / UPDATE`| Follower / Target | `follower_id = auth.uid() OR following_id = auth.uid()` |
| **`saves`** | `ALL` | Saver Only | Strictly `auth.uid() = user_id` |
| **`post_views`**| `SELECT` | Author / Viewer | `viewer_id = auth.uid() OR auth.uid() = (SELECT user_id FROM posts WHERE id = post_views.post_id)` |

---

## 🚀 8. Performance Indexes

* **`posts`**:
  * `idx_posts_user_published`: `(user_id, published_at DESC) WHERE status = 'published'`
  * `idx_posts_visibility_published`: `(visibility, published_at DESC) WHERE status = 'published'`
  * `idx_posts_type_published`: `(post_type, published_at DESC) WHERE status = 'published'`
  * `idx_posts_pinned`: `(user_id, is_pinned) WHERE is_pinned = true`
  * `idx_posts_tags`: `USING GIN (tags)`
* **`comments`**:
  * `idx_comments_post_path`: `(post_id, path)`
  * `idx_comments_parent`: `(parent_comment_id) WHERE parent_comment_id IS NOT NULL`
  * `idx_comments_pinned`: `(post_id, is_pinned) WHERE is_pinned = true`
* **`reactions`**:
  * `idx_reactions_target`: `(target_type, target_id, reaction_type)`
  * `idx_reactions_user`: `(user_id, target_type, target_id)`
* **`follows`**:
  * `idx_follows_active`: `(follower_id, following_id) WHERE status = 'active'`
  * `idx_follows_feed_priority`: `(follower_id, feed_priority DESC) WHERE show_in_feed = true`
  * `idx_follows_relationship`: `(follower_id, relationship)`

---

## 🔄 9. Offline & Synchronization Architecture (PowerSync)

1. **Client-Side SQLite Cache**:
   - Posts, reactions, and comments are stored in local SQLite via PowerSync.
   - Enables immediate optimistic UI rendering when liking, bookmarking, or posting comments.
2. **Write Queue & Conflict Resolution**:
   - Outbound actions (`toggle_reaction`, `add_comment`, `toggle_save`) enter local mutation queue.
   - Last-Write-Wins (LWW) conflict strategy with atomic RPC resolution on the backend.
3. **Selective Media Caching**:
   - Video, audio, and image carousel assets cache locally with progressive playback to ensure smooth offline and low-bandwidth operation.

