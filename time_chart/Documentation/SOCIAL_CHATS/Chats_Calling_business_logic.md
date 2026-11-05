# 💬 Chats & Calling Module — Business Logic & Database Specification

A complete backend and system specification covering **Status Calculations & Lifecycles**, **Quotas & Subscription Billing Guards**, **Original JSON Schemas**, **Database Architecture (SQL DDL)**, **RPC Stored Procedures**, **Triggers**, **Row Level Security (RLS)**, **Indexes**, and **Realtime/PowerSync Sync Rules** for the Time Chart Chats & WebRTC Calling ecosystem.

---

## 🧭 1. Status Calculation & Lifecycle Logic

### A. Chat Container Types & Hierarchy
Supported types defined in `public.chats.type`:
1. **`one_on_one`**:
   - Private direct communication between two users.
   - Enforces unique bidirectional lookup via `internal.get_or_create_direct_chat(user1, user2)`.
   - Also supports self-chat ("Note to Self") where `user1_id = user2_id`.
   - Unlimited for all subscription tiers.
2. **`group`**:
   - Multi-participant collaboration chat.
   - Supports custom name, avatar, description, and admin roles.
   - Member addition and sending permissions controlled by `who_can_add_members` and `who_can_send`.
3. **`community`**:
   - Umbrella organization entity representing an entire squad, academy, or interest group.
   - Can hold sub-channels (`community_channel`) linked via `community_id`.
   - Gated by subscription tier quotas (creation requires Pro/Ultimate/VIP).
4. **`community_channel`**:
   - Topic-specific discussion channel belonging to a parent community (`community_id NOT NULL`).
   - Inherits community membership and moderation rules.
5. **`broadcast`**:
   - One-to-many communication channel.
   - Strictly enforced sending permissions (`who_can_send = 'admins'` or `'owner'`). General members can only read and react.

### B. Message Status & Delivery Lifecycle
Messages in `public.chat_messages` transition through a strict delivery lifecycle:
* **`sending`**: Message stored in local client SQLite queue; optimistic UI rendering.
* **`sent`**: Successfully received and stored in Supabase `chat_messages` table (`sent_at` assigned).
* **`delivered`**: Message pushed to and acknowledged by recipient device.
* **`read`**: Recipient opened the conversation.
  - Tracked via cursor update: `public.mark_chat_as_read(p_chat_id, p_message_id)`.
  - Automatically resets `chat_members.unread_count = 0` and `chat_members.unread_mentions = 0`.
* **`failed`**: Network or validation failure during submission.

### C. Message Deletion & Disappearing Lifecycle
* **Soft Delete for Everyone**:
  - `is_deleted = true`, `text_content = NULL`, `metadata = '{"deleted_for_everyone": true}'`.
  - Retains message bubble footprint in thread with placeholder *"This message was deleted"*.
  - Sender or chat admin/owner only.
* **Delete for Me**:
  - Managed via `public.delete_message_for_me(p_message_id)`.
  - Appends user ID to `chat_messages.metadata->'deleted_for_users'` array.
  - Filtered out during client queries without affecting other members.
* **Disappearing Messages Engine**:
  - Configured at chat level: `chats.disappearing_messages = true` with `chats.disappearing_duration` (seconds, e.g., 86400 for 24h, 604800 for 7d).
  - On insert, trigger `internal.set_chat_message_defaults()` automatically sets `expires_at = sent_at + INTERVAL (duration || ' seconds')`.
  - Automatic scheduled purge via `public.cleanup_disappearing_messages()` deletes records where `NOW() > expires_at`.

### D. Shared Productivity Content (Zero-Duplication Architecture)
* Messages supporting `type = 'shared_content'` do **not** duplicate data:
  - Stored fields: `shared_content_type` (`day_task`, `weekly_task`, `long_goal`, `bucket_model`, `diary_entry`, `post`, `profile`, `chat_task`, `chat_poll`) and `shared_content_id` (UUID).
  - Client and helper RPCs dynamically resolve live data from canonical tables.
  - Ensures changes made to the task (e.g., status changes to `completed`) reflect in real-time inside the chat thread.

### E. Chat Members & Role Lifecycle
Managed in `public.chat_members`:
* **Roles**:
  - `owner`: Creator of the group or community. Full administrative rights, ownership transfer, and chat deletion privileges.
  - `admin`: Can add/remove members, pin messages, change chat settings, mute disruptive users, and create invites.
  - `member`: Standard participant. Can send messages according to chat permissions.
* **Per-User Flags**:
  - `is_pinned`: Pins conversation to the top of the user's Chat Hub.
  - `is_archived`: Moves conversation to Archived Chats screen.
  - `is_muted` & `mute_until`: Suppresses push notifications until designated timestamp.
  - `notification_level`: `'all'`, `'mentions'`, or `'none'`.
  - `is_active`: Set to `false` when a member leaves or is removed; preserves historical read tracking without breaking message joins.

### F. WebRTC Call Session Lifecycle & Telemetry
Call sessions in `public.call_sessions` manage 1:1 and group audio/video states with synchronized dual-device duration:
* **`calling`**: Caller initiated session; SDP offer broadcasted over `call_user_{receiverId}` and `call_room_{callId}`.
* **`ringing`**: Receiver device triggered heads-up dialog and high-fidelity polyphonic marimba chime loop.
* **`connected`**: Receiver accepted call; answer packet transmits authoritative connection epoch `connected_at_ms`.
  - **Synchronized Duration Formula**: Both devices anchor their elapsed timer to this exact epoch:
    $\text{durationSeconds} = \max\left(0, \left\lfloor\frac{\text{DateTime.now().millisecondsSinceEpoch} - \text{connected\_at\_ms}}{1000}\right\rfloor\right)$
  - This guarantees identical duration readouts across both devices regardless of UI frame jitter or network propagation delay.
* **`ended`**: Normal hangup by either party.
  - Sets `ended_at = NOW()`.
  - Commits `finalDuration = ended_at.difference(connected_at).inSeconds`.
  - Automatically creates a `chat_messages` row (`type = 'call'`) in the active conversation thread.
* **`rejected`**: Receiver declined call. Automatically creates a `type = 'call'` message with `status: rejected`.
* **`busy`**: Receiver was engaged in another active session; rejects offer with `reason: 'User is busy'`.
* **`missed`**: Call timed out after 45 seconds without an answer; records `status: missed` in both `call_sessions` and `chat_messages`.

---

## 💳 2. Quotas, Limits & Monetization Business Logic

Enforced via `package/helpers_functions/subscription_helpers_sql/social_chats/chat_billing.sql`:

### A. Group Chat Creation Limits
Enforced via trigger `trg_guard_chat_creation_billing` on `BEFORE INSERT ON public.chats`:
| Subscription Tier | Allowed Group Chats Created | Quota Action |
| :--- | :--- | :--- |
| **Free** | `2 groups` | Blocked: `Billing Gate: Free accounts can create up to 2 groups. Upgrade to Pro for 5, Ultimate for 15, or VIP for unlimited groups.` |
| **Pro** | `5 groups` | Blocked: `Billing Gate: Pro tier allows creating up to 5 groups. Upgrade to Ultimate for 15 or VIP for unlimited groups.` |
| **Ultimate** | `15 groups` | Blocked: `Billing Gate: Ultimate tier allows creating up to 15 groups. Upgrade to VIP for unlimited groups.` |
| **VIP / Creator VIP / Squad** | `Unlimited` | Unlimited group creation permitted |

*Note: 1:1 Direct chats (`type = 'one_on_one'`) are 100% free and unlimited for all users.*

### B. Community Creation Limits
| Subscription Tier | Allowed Communities Created | Quota Action |
| :--- | :--- | :--- |
| **Free** | `0 (Gated)` | Blocked: `Billing Gate: Creating communities requires a Pro or Ultimate subscription tier.` |
| **Pro** | `1 community` | Blocked: `Billing Gate: Pro tier allows creating up to 1 community. Upgrade to Ultimate for more.` |
| **Ultimate** | `2 communities` | Blocked: `Billing Gate: Ultimate tier allows creating up to 2 communities.` |
| **VIP / Creator VIP** | `3 communities` | Blocked: `Billing Gate: Maximum 3 communities reached.` |

### C. Community Member Capacity Limits
Enforced via trigger `trg_guard_community_member_capacity` on `BEFORE INSERT ON public.chat_members`:
| Community Owner Tier | Max Allowed Active Members | Limit Exceeded Action |
| :--- | :--- | :--- |
| **Free / Default** | `50 members` | Blocked: `Community capacity reached. Maximum 50 members allowed for this community tier.` |
| **Pro** | `50 members` | Blocked: `Community capacity reached. Maximum 50 members allowed for this community tier.` |
| **Ultimate** | `100 members` | Blocked: `Community capacity reached. Maximum 100 members allowed for this community tier.` |
| **VIP / Creator VIP** | `500 members` | Blocked: `Community capacity reached. Maximum 500 members allowed for this community tier.` |

---

## 📦 3. Original Module Reference (JSON Schemas)

### A. `ChatModel` JSON Representation
```json
{
  "id": "c8a1b2c3-d4e5-6f7a-8b9c-0d1e2f3a4b5c",
  "type": "group",
  "community_id": null,
  "name": "⚡ Morning 5AM Study Squad",
  "avatar": "https://storage.timechart.app/chats/avatars/study_squad.png",
  "description": "Daily deep work accountability group. Focus or get called out!",
  "visibility": "private",
  "who_can_send": "all",
  "who_can_add_members": "admins",
  "disappearing_messages": false,
  "disappearing_duration": null,
  "total_members": 14,
  "last_message_at": "2026-11-01T08:30:00Z",
  "metadata": {
    "category": "study",
    "theme_color": "#00E5FF",
    "milestone_goal_id": "7b2c3d4e-5f6a-7b8c-9d0e-1f2a3b4c5d6e"
  },
  "created_by": "809442fe-2575-485a-8e10-73c0aa71b204",
  "created_at": "2026-10-15T10:00:00Z",
  "updated_at": "2026-11-01T08:30:00Z"
}
```

### B. `ChatMessageModel` JSON Representation
```json
{
  "id": "m1a2b3c4-d5e6-7f8a-9b0c-1d2e3f4a5b6c",
  "chat_id": "c8a1b2c3-d4e5-6f7a-8b9c-0d1e2f3a4b5c",
  "sender_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "type": "shared_content",
  "text_content": "Just crushed my 2-hour Deep Work session! Check it out:",
  "metadata": {},
  "reply_to_id": null,
  "forwarded_from_message_id": null,
  "forward_count": 0,
  "shared_content_type": "day_task",
  "shared_content_id": "9c0415ba-198f-48eb-a946-bb8d53448132",
  "system_event_type": null,
  "system_event_data": null,
  "reactions": {
    "🔥": ["91a2b3c4-d5e6-7f8a-9b0c-1d2e3f4a5b6c", "e4b6d8a1-7c23-4e89-912f-5a1e8c9d2f34"],
    "👏": ["f5a6b7c8-d9e0-1f2a-3b4c-5d6e7f8a9b0c"]
  },
  "mentioned_user_ids": {
    "items": ["91a2b3c4-d5e6-7f8a-9b0c-1d2e3f4a5b6c"]
  },
  "is_edited": false,
  "is_deleted": false,
  "is_pinned": true,
  "pinned_at": "2026-11-01T08:32:00Z",
  "pinned_by": "809442fe-2575-485a-8e10-73c0aa71b204",
  "status": "read",
  "sent_at": "2026-11-01T08:30:00Z",
  "edited_at": null,
  "expires_at": null,
  "created_at": "2026-11-01T08:30:00Z",
  "updated_at": "2026-11-01T08:32:00Z"
}
```

### C. `CallModel` JSON Representation
```json
{
  "call_id": "call-7a8b9c0d-1e2f-3a4b-5c6d-7e8f9a0b1c2d",
  "chat_id": "c8a1b2c3-d4e5-6f7a-8b9c-0d1e2f3a4b5c",
  "caller_id": "809442fe-2575-485a-8e10-73c0aa71b204",
  "caller_name": "Abhi Kumar",
  "caller_avatar": "https://storage.timechart.app/avatars/abhi.png",
  "receiver_id": "91a2b3c4-d5e6-7f8a-9b0c-1d2e3f4a5b6c",
  "receiver_name": "Rohan Sharma",
  "receiver_avatar": "https://storage.timechart.app/avatars/rohan.png",
  "is_video": true,
  "status": "connected",
  "started_at": "2026-11-01T08:45:00Z",
  "connected_at": "2026-11-01T08:45:06Z",
  "ended_at": null,
  "duration_seconds": 342,
  "metadata": {
    "signaling_version": "v2_webrtc",
    "resolution": "1080p_hd"
  }
}
```

---

## 🗄️ 4. Database Architecture & SQL Schema Specifications

### A. Table: `public.chats`
```sql
CREATE TABLE IF NOT EXISTS public.chats (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    type TEXT NOT NULL DEFAULT 'one_on_one' CHECK (type IN (
        'one_on_one', 'group', 'community', 'community_channel', 'broadcast'
    )),
    community_id UUID REFERENCES public.chats(id) ON DELETE SET NULL,
    name TEXT,
    avatar TEXT,
    description TEXT,
    visibility TEXT DEFAULT 'private' CHECK (visibility IN ('public', 'private')),
    who_can_send TEXT DEFAULT 'all' CHECK (who_can_send IN ('all', 'admins', 'owner')),
    who_can_add_members TEXT DEFAULT 'admins' CHECK (who_can_add_members IN ('all', 'admins', 'owner')),
    disappearing_messages BOOLEAN DEFAULT false,
    disappearing_duration INTEGER,
    total_members INTEGER DEFAULT 0,
    last_message_at TIMESTAMPTZ,
    metadata JSONB DEFAULT '{}'::jsonb,
    created_by UUID NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);
```

### B. Table: `public.chat_members`
```sql
CREATE TABLE IF NOT EXISTS public.chat_members (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID NOT NULL REFERENCES public.chats(id) ON DELETE CASCADE,
    user_id UUID NOT NULL,
    role TEXT DEFAULT 'member' CHECK (role IN ('owner', 'admin', 'member')),
    is_pinned BOOLEAN DEFAULT false,
    is_muted BOOLEAN DEFAULT false,
    mute_until TIMESTAMPTZ,
    is_archived BOOLEAN DEFAULT false,
    is_blocked BOOLEAN DEFAULT false,
    last_read_message_id UUID,
    last_read_at TIMESTAMPTZ,
    unread_count INTEGER DEFAULT 0,
    unread_mentions INTEGER DEFAULT 0,
    is_active BOOLEAN DEFAULT true,
    joined_at TIMESTAMPTZ DEFAULT NOW(),
    invited_by UUID,
    notification_level TEXT DEFAULT 'all' CHECK (notification_level IN ('all', 'mentions', 'none')),
    settings JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    CONSTRAINT unique_chat_member UNIQUE(chat_id, user_id)
);
```

### C. Table: `public.chat_messages`
```sql
CREATE TABLE IF NOT EXISTS public.chat_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID NOT NULL REFERENCES public.chats(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL,
    type TEXT NOT NULL DEFAULT 'text' CHECK (type IN (
        'text', 'image', 'video', 'audio', 'voice', 'document',
        'location', 'contact', 'shared_content', 'system'
    )),
    text_content TEXT,
    metadata JSONB DEFAULT '{}'::jsonb,
    reply_to_id UUID REFERENCES public.chat_messages(id) ON DELETE SET NULL,
    forwarded_from_message_id UUID,
    forward_count INTEGER DEFAULT 0,
    shared_content_type TEXT CHECK (shared_content_type IN (
        'day_task', 'weekly_task', 'long_goal',
        'bucket_model', 'diary_entry', 'post', 'profile',
        'chat_task', 'chat_poll', NULL
    )),
    shared_content_id UUID,
    system_event_type TEXT CHECK (system_event_type IN (
        'chat_created', 'member_joined', 'member_left',
        'member_added', 'member_removed', 'member_promoted',
        'member_demoted', 'name_changed', 'avatar_changed',
        'disappearing_enabled', 'disappearing_disabled', NULL
    )),
    system_event_data JSONB,
    reactions JSONB DEFAULT '{}'::jsonb,
    mentioned_user_ids JSONB DEFAULT '{"items": []}'::jsonb,
    is_edited BOOLEAN DEFAULT false,
    is_deleted BOOLEAN DEFAULT false,
    is_pinned BOOLEAN DEFAULT false,
    pinned_at TIMESTAMPTZ,
    pinned_by UUID,
    status TEXT DEFAULT 'sent' CHECK (status IN ('sending', 'sent', 'delivered', 'read', 'failed')),
    sent_at TIMESTAMPTZ DEFAULT NOW(),
    edited_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);
```

### D. Table: `public.chat_message_attachments`
```sql
CREATE TABLE IF NOT EXISTS public.chat_message_attachments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    message_id UUID NOT NULL REFERENCES public.chat_messages(id) ON DELETE CASCADE,
    chat_id UUID REFERENCES public.chats(id) ON DELETE CASCADE,
    type TEXT NOT NULL CHECK (type IN ('image', 'video', 'audio', 'voice', 'document')),
    url TEXT NOT NULL,
    thumbnail_url TEXT,
    file_name TEXT,
    file_size BIGINT,
    mime_type TEXT,
    width INTEGER,
    height INTEGER,
    duration INTEGER,
    sort_order INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW()
);
```

### E. Table: `public.chat_invites`
```sql
CREATE TABLE IF NOT EXISTS public.chat_invites (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID NOT NULL REFERENCES public.chats(id) ON DELETE CASCADE,
    code TEXT NOT NULL UNIQUE,
    created_by UUID NOT NULL,
    max_uses INTEGER,
    uses_count INTEGER DEFAULT 0,
    expires_at TIMESTAMPTZ,
    invited_role TEXT DEFAULT 'member' CHECK (invited_role IN ('member', 'admin')),
    is_active BOOLEAN DEFAULT true,
    is_revoked BOOLEAN DEFAULT false,
    revoked_by UUID,
    revoked_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW()
);
```

### F. Table: `public.call_sessions`
```sql
CREATE TABLE IF NOT EXISTS public.call_sessions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID REFERENCES public.chats(id) ON DELETE SET NULL,
    caller_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    receiver_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    is_video BOOLEAN DEFAULT false,
    status TEXT NOT NULL DEFAULT 'calling' CHECK (status IN (
        'calling', 'ringing', 'connected', 'ended', 'rejected', 'busy', 'missed'
    )),
    started_at TIMESTAMPTZ DEFAULT NOW(),
    connected_at TIMESTAMPTZ,
    ended_at TIMESTAMPTZ,
    duration_seconds INTEGER DEFAULT 0,
    metadata JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);
```

---

## ⚙️ 5. RPC Stored Procedures & Backend Functions

### A. Chats Submodule (`chats.sql`)
1. **`internal.get_or_create_direct_chat(p_user1_id, p_user2_id, p_metadata)`**:
   - Searches for an existing 1:1 chat between the two users.
   - If not found, creates chat record in `public.chats` and inserts both members into `public.chat_members` inside an atomic transaction.
   - Handles self-chats ("Note to self") by checking for chats where user is the sole member.
2. **`public.mark_chat_as_read(p_chat_id, p_message_id)`**:
   - Updates `chat_members` for calling user: sets `last_read_message_id = p_message_id`, `last_read_at = NOW()`, `unread_count = 0`, and `unread_mentions = 0`.
3. **`public.create_group_chat(p_name, p_member_ids, p_avatar, p_description, p_metadata)`**:
   - Atomic group creation procedure: checks group creation quota trigger, creates group chat container, assigns creator as `owner`, and adds initial members.
4. **`public.get_user_chats(p_user_id, p_limit, p_offset)`**:
   - Retrieves all active conversations for user sorted by `is_pinned DESC, last_message_at DESC NULLS LAST`.
   - Returns unread counts, member count, and latest message snippet.
5. **`public.delete_chat(p_chat_id)`**:
   - Allows owner or admin to delete group/channel with cascade deletion to messages, attachments, and members.

### B. Chat Members Submodule (`chat_members.sql`)
1. **`internal.update_chat_member_count()`**:
   - Trigger function automatically maintaining `chats.total_members` based on active rows in `chat_members`.
2. **`public.get_chat_member_role(p_chat_id, p_user_id)`**:
   - Returns `'owner'`, `'admin'`, `'member'`, or `NULL`.
3. **`public.get_total_unread_chat_count(p_user_id)`**:
   - Returns aggregated count of all unread messages across all non-muted chats for app badge icon.

### C. Chat Messages Submodule (`chat_messages.sql`)
1. **`internal.on_chat_message_change()`**:
   - Trigger on message insert:
     - Updates `chats.last_message_at = NEW.sent_at`.
     - Increments `chat_members.unread_count` for all active members except sender.
     - Increments `chat_members.unread_mentions` for users in `mentioned_user_ids`.
2. **`public.toggle_message_reaction(p_message_id, p_reaction)`**:
   - Atomic JSONB manipulation: adds user ID to `reactions->p_reaction` array or removes it if already present.
3. **`public.get_chat_messages(p_chat_id, p_limit, p_before_time)`**:
   - Cursor-paginated message retrieval with attached attachments, reply snapshots, and user reaction states.
4. **`public.delete_message_for_me(p_message_id)`**:
   - Adds caller to `metadata.deleted_for_users` array.
5. **`public.cleanup_disappearing_messages()`**:
   - Automated cleanup job deleting expired messages where `NOW() > expires_at`.
6. **`public.search_chat_messages(p_chat_id, p_query, p_limit)`**:
   - Full-text search engine utilizing PostgreSQL GIN index on `to_tsvector('english', text_content)`.

### D. Chat Invites Submodule (`chat_invites.sql`)
1. **`public.create_chat_invite(p_chat_id, p_max_uses, p_expires_in_hours, p_role)`**:
   - Verifies caller is admin or owner; generates unique 8-character code via `generate_chat_invite_code()`.
2. **`public.join_chat_via_invite(p_code)`**:
   - Validates invite: checks active flag, expiration timestamp, and max use count.
   - Enforces community member capacity quota trigger.
   - Inserts member into `public.chat_members`, increments `uses_count`, and emits system event message (`'member_joined'`).
3. **`public.revoke_chat_invite(p_invite_id)`**:
   - Deactivates invite link.

### E. WebRTC Call Sessions Submodule (`call_sessions.sql`)
- Enables Realtime publication on `public.call_sessions`.
- WebRTC SDP offer, answer, and ICE candidate signaling exchange through Supabase Realtime broadcast channels.
- Records call initiation, answer, duration, and termination.

---

## ⚡ 6. Database Triggers & Automated Background Cascades

| Trigger Name | Source Table | Event | Executed Function | Action Summary |
| :--- | :--- | :--- | :--- | :--- |
| `trg_guard_chat_creation_billing` | `chats` | `BEFORE INSERT` | `internal.fn_guard_chat_creation_billing()` | Enforces Group & Community creation quotas per subscription tier. |
| `trg_guard_community_member_capacity` | `chat_members` | `BEFORE INSERT` | `internal.fn_guard_community_member_capacity()` | Enforces Community member limits (50 Pro, 100 Ultimate, 500 VIP). |
| `trg_update_chat_member_count` | `chat_members` | `AFTER INSERT OR DELETE OR UPDATE OF is_active` | `internal.update_chat_member_count()` | Updates `chats.total_members`. |
| `trg_set_chat_message_defaults` | `chat_messages` | `BEFORE INSERT` | `internal.set_chat_message_defaults()` | Sets `sent_at` and computes `expires_at` for disappearing messages. |
| `trg_on_chat_message_change` | `chat_messages` | `AFTER INSERT` | `internal.on_chat_message_change()` | Updates `chats.last_message_at` and increments unread/mention counters. |
| `trg_guard_message_update` | `chat_messages` | `BEFORE UPDATE` | `internal.fn_guard_message_update()` | Validates edit grace periods and protects critical message fields. |
| `on_new_chat_message_notification` | `chat_messages` | `AFTER INSERT` | `internal.handle_new_chat_message_notification()` | Emits `chat_new_message`, `chat_message_reply`, and `chat_mention` events. |
| `on_chat_invite_received` | `chat_invites` | `AFTER INSERT` | `internal.handle_chat_invite_notification()` | Emits `chat_invite_received` notification. |
| `trg_update_chats_updated_at` | `chats` | `BEFORE UPDATE` | `public.update_updated_at_column()` | Updates `updated_at = NOW()`. |

---

## 🛡️ 7. Row-Level Security (RLS) & Access Control Matrix

| Table | Operation | Allowed Actor | Condition / Rule |
| :--- | :--- | :--- | :--- |
| **`chats`** | `SELECT` | Active Member / Public | `internal.is_chat_member(id) OR (visibility = 'public' AND type IN ('community', 'group'))` |
| **`chats`** | `INSERT` | Authenticated | `auth.uid() = created_by` (governed by billing quota trigger) |
| **`chats`** | `UPDATE` | Owner / Admin | `internal.is_chat_admin_or_owner(id)` |
| **`chats`** | `DELETE` | Owner | `created_by = auth.uid()` |
| **`chat_members`** | `SELECT` | Member of Chat | `internal.is_chat_member(chat_id)` |
| **`chat_members`** | `INSERT` | Self / Admin | `user_id = auth.uid() OR internal.is_chat_admin_or_owner(chat_id)` |
| **`chat_members`** | `UPDATE` | Self (Settings) / Admin | `user_id = auth.uid() OR internal.is_chat_admin_or_owner(chat_id)` |
| **`chat_members`** | `DELETE` | Self (Leave) / Admin (Kick) | `user_id = auth.uid() OR internal.is_chat_admin_or_owner(chat_id)` |
| **`chat_messages`**| `SELECT` | Active Member | `internal.is_chat_member(chat_id)` |
| **`chat_messages`**| `INSERT` | Active Member | `auth.uid() = sender_id AND internal.is_chat_member(chat_id)` |
| **`chat_messages`**| `UPDATE` | Sender (Content) / Admin (Pin)| `sender_id = auth.uid() OR internal.is_chat_admin_or_owner(chat_id)` |
| **`chat_invites`** | `SELECT` | Admin / Anyone (by code)| `internal.is_chat_admin_or_owner(chat_id) OR is_active = true` |
| **`call_sessions`**| `SELECT / UPDATE`| Call Participants | `auth.uid() = caller_id OR auth.uid() = receiver_id` |
| **`call_sessions`**| `INSERT` | Caller | `auth.uid() = caller_id` |

---

## 🚀 8. Performance Indexes

* **`chats`**:
  * `idx_chats_type`: `(type)`
  * `idx_chats_created_by`: `(created_by)`
  * `idx_chats_last_message`: `(last_message_at DESC NULLS LAST)`
  * `idx_chats_visibility`: `(visibility) WHERE visibility = 'public'`
* **`chat_members`**:
  * `idx_chat_members_user`: `(user_id)`
  * `idx_chat_members_chat`: `(chat_id)`
  * `idx_chat_members_active`: `(user_id, is_active) WHERE is_active = true`
  * `idx_chat_members_unread`: `(user_id) WHERE unread_count > 0`
  * `idx_chat_members_pinned`: `(user_id) WHERE is_pinned = true`
* **`chat_messages`**:
  * `idx_chat_messages_chat_sent`: `(chat_id, sent_at DESC)`
  * `idx_chat_messages_not_deleted`: `(chat_id, sent_at DESC) WHERE is_deleted = false`
  * `idx_chat_messages_shared`: `(shared_content_type, shared_content_id) WHERE shared_content_id IS NOT NULL`
  * `idx_chat_messages_search`: `USING GIN (to_tsvector('english', COALESCE(text_content, '')))`
  * `idx_chat_messages_mentions`: `USING GIN (mentioned_user_ids)`
* **`call_sessions`**:
  * `idx_call_sessions_caller`: `(caller_id, status)`
  * `idx_call_sessions_receiver`: `(receiver_id, status)`
  * `idx_call_sessions_chat`: `(chat_id)`

---

## 🔄 9. Realtime & PowerSync Synchronization Rules

1. **PowerSync Client-Side Offline Engine**:
   - `chats`, `chat_members`, and `chat_messages` are cached in local SQLite via PowerSync.
   - Outbound messages write locally first with `status = 'sending'`, providing instantaneous UI responsiveness.
2. **Supabase Realtime Channel Integration**:
   - High-priority channels subscribe to typing indicators (`presence`), user online/offline statuses, and WebRTC call signaling (`webrtc_signal`).
   - Call invitations broadcast over Realtime for immediate heads-up overlay popups.
3. **Cursor-Based Sync**:
   - PowerSync efficiently synchronizes changes using timestamp cursors (`sent_at`, `updated_at`), minimizing cellular bandwidth consumption.

