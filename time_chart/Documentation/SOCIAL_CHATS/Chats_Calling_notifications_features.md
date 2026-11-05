# Chats & Calling — Notifications & Features

This document provides the complete specification of all features provided by the **Chats** and **Calling** modules and the exact registry of all notifications, channels, and trigger conditions.

---

## 1. Module Features

The Chats & Calling module is Time Chart's real-time communication, accountability squad coordination, and WebRTC calling engine. It integrates standard modern messaging with native productivity features: direct task sharing, milestone tracking, group study accountability, voice/video calls, and Nova AI chat assistance.

### 1.1 Chat Hub & Navigation Architecture (`ChatHubScreen`)
- **Multi-Tab Filter Header**:
  - `All`: Unified view of all active conversations.
  - `Direct`: Filter strictly for 1:1 private conversations.
  - `Groups`: Collaborative study squads and team groups.
  - `Communities`: Multi-channel interest hubs and creator academies.
  - `Broadcasts`: Announcement and news channels (one-to-many).
- **Conversation Tiles (`ChatListTile`)**:
  - Profile avatar with live online status dot (green for active, gray for offline).
  - Group avatars with composite badge styling.
  - Unread message count badges with high-visibility pill indicator.
  - Unread mention indicator (`@`) when user was explicitly tagged.
  - Delivery ticks (Single gray: sent, Double gray: delivered, Double blue: read).
  - Typing indicator animation ("John is typing...").
  - Last message timestamp formatted relative to current time.
  - Pinned conversation pin icon.
  - Muted conversation bell icon.
- **Swipe Actions (`ChatSwipeActions`)**:
  - Swipe right to Pin / Unpin conversation to the top.
  - Swipe left to Archive / Unarchive conversation.
  - Quick action to Mark as Read / Mark as Unread.
- **Dedicated Section Screens**:
  - **Archived Chats Screen (`ArchivedChatsScreen`)**: Holds archived conversations out of main view.
  - **Starred Messages Screen (`StarredMessagesScreen`)**: Global library of all bookmarked/starred messages across chats.
  - **Secret Vault Screen (`SecretVaultScreen`)**: Biometrically locked/PIN-protected chat vault for sensitive conversations.
- **Global & In-Chat Search**:
  - `GlobalSearchScreen`: Searches across all messages, chat names, and usernames.
  - `InChatSearchScreen`: Dedicated message history search inside the current conversation.
  - Search filters by media type: Photos, Videos, Links, Documents, Audio, and Shared Tasks.

### 1.2 Multi-Type Chat Containers & Workflows
- **1:1 Direct Chat**:
  - Private end-to-end communication between two users.
  - Automatic chat creation via `get_or_create_direct_chat`.
  - "Note to Self" support for personal note-taking and task drafting.
- **Group Chats (`CreateGroupScreen`, `GroupDetailScreen`)**:
  - Custom group name, avatar upload, and description.
  - Member management: add, remove, promote to admin, or transfer ownership.
  - Configurable permissions: Who can send messages (`all`, `admins`, `owner`) and who can add members.
- **Communities & Channels (`CreateCommunityScreen`, `CommunityDetailScreen`)**:
  - Top-level community organization for large squads, schools, or fitness programs.
  - Nested discussion channels (`community_channel`) organized by topic (e.g., `#announcements`, `#general`, `#study-room`, `#fitness-logs`).
  - Community discoverability: Public directory (`DiscoverCommunitiesScreen`) and invite-only private communities.
  - Community permissions and governance controls (`CommunityPermissionsScreen`).
- **Broadcast Channels (`CreateBroadcastChannelScreen`)**:
  - One-to-many communication channel.
  - Only admins and owners can send messages; members consume content and interact via emoji reactions.

### 1.3 Message Input & Multi-Media Composition (`ChatInputContainer`)
- **Smart Text Input**:
  - Multi-line expanding text area with character counters.
  - Auto-growing input box with smooth spring animation.
- **Interactive @Mentions (`MentionTextController`, `ChatMentionPopup`)**:
  - Typing `@` triggers popup list of group members with search-as-you-type filtering.
  - Tapping member inserts styled mention chip and records ID into `mentioned_user_ids`.
- **Reply Bar (`ChatReplyBar`)**:
  - Shows preview thumbnail, author name, and text snippet of message being replied to with cancel button.
- **Attachment Picker (`ChatAttachmentButton`)**:
  - Camera: Instant photo or video capture.
  - Gallery: Multi-image and video picker with compression.
  - Audio: Audio file picker from device storage.
  - Document: PDF, DOC, spreadsheet, or zip file picker with file size validation.
  - Location: Shared real-time or pinned map location.
  - Contact: Shared vCard contact card.
  - Shared Productivity: Direct share modal for Day Task, Week Task, Long Goal, Bucket List, or Diary.
- **Voice Message Recorder (`ChatVoiceRecorder`)**:
  - Hold-to-record or slide-to-lock hands-free recording.
  - Live soundwave visualization during audio capture.
  - Pause, resume, and trash cancel actions.
  - Instant playback preview before sending.
- **Emoji & Sticker Picker (`ChatEmojiButton`, `EmojiReactionPickerBottomSheet`)**:
  - Native emoji palette with recent emojis and search.

### 1.4 Bubble Renderers & Supported Message Types
- **Text Message Bubble (`TextMessageBubble`)**:
  - Auto-links web URLs, email addresses, and phone numbers.
  - Formatted markdown support (bold, italic, strikethrough, monospace).
- **Image Message Bubble (`ImageMessageBubble`)**:
  - High-resolution cached image with aspect-ratio preservation.
  - Tap opens full-screen interactive image viewer with pinch-to-zoom.
- **Video Message Bubble (`VideoMessageBubble`)**:
  - Video thumbnail with play button overlay and duration badge.
  - Inline or full-screen video playback with controls.
- **Voice Message Bubble (`VoiceMessageBubble`)**:
  - Audio waveform visualizer with scrubbable progress bar.
  - Variable playback speed toggle: `1.0x`, `1.5x`, `2.0x`.
  - Total duration and elapsed playback time display.
- **Document Message Bubble (`DocumentMessageBubble`)**:
  - File extension icon (PDF, DOCX, ZIP, XLS), file name, and file size in KB/MB.
  - One-tap download and open with system viewer.
- **System Event Bubble (`SystemMessageBubble`)**:
  - Centered neutral pill message for chat events: "John created the group", "Alice joined via invite", "Disappearing messages enabled".
- **Deleted Message Bubble (`DeletedMessageBubble`)**:
  - Italicized placeholder: *"This message was deleted"*.
- **VoIP Call Log Bubble (`CallMessageBubble`)**:
  - **Bidirectional Call State Icons**: High-contrast glowing badge indicating call type and outcome (Incoming, Outgoing, Missed, or Declined for Voice and HD Video).
  - **Synchronized Duration Readout**: Displays formatted duration (e.g., `Voice Call • 3 min 12 sec`) anchored to authoritative signaling timestamps.
  - **1-Tap Call Back Action**: Integrated quick-dial button allowing instant voice or video callback without opening user profile or dialing pad.
  - **Neo-Glass Container**: Modern frosted pill card with outcome-based ambient border coloring (Cyan for video, Emerald for voice, Coral Red for missed, Amber for declined).

### 1.5 Shared Productivity Content Bubbles (Direct Task Integration)
- **Task & Goal Card Bubbles (`ChatTaskBubble`, `SharedContentBubble`)**:
  - Live preview card rendering Day Task, Week Task, or Long Goal details.
  - Displays category color bar, title, target time, and completion status.
  - **Live Dynamic Status**: Updates automatically when the task is finished in the personal module (zero duplication).
  - Tapping bubble navigates directly to the task's full detail screen.
- **In-Chat Poll Bubble (`ChatPollBubble`)**:
  - Interactive poll directly in conversation thread.
  - Option voting buttons with live percentage fill animation and total voter count.
  - Tap to view detailed voters breakdown sheet (`PollResultsBottomSheet`).
- **In-Chat Squad Task Bubble (`ChatTaskBubble`)**:
  - Group task assignment where squad members can claim or mark tasks as completed.
- **Social Post Bubble (`ChatPostBubble`)**:
  - Card preview of a community social post shared to the chat.
- **Profile Bubble (`ChatProfileBubble`)**:
  - User card with avatar, bio, follower count, and view profile CTA.

### 1.6 Message Interactions & Context Actions
- **Message Action Menu (`MessageActionsBottomSheet`)**:
  - **Reply**: Slides message into active reply bar.
  - **Copy**: Copies text content to system clipboard.
  - **Forward**: Launches `ChatPickerBottomSheet` to forward message to multiple individual or group chats.
  - **Pin to Header**: Pins message to the top of the conversation banner (`PinnedMessageBanner`).
  - **Edit Message**: Allows editing sent text within grace window; appends *(edited)* label.
  - **Star Message**: Adds message to personal Starred Messages library.
  - **Delete for Me**: Removes message from user's view only.
  - **Delete for Everyone**: Soft-deletes message for all members (available to sender or chat admin).
- **Inline Message Reactions (`MessageReactionsRow`, `MessageReactionsBottomSheet`)**:
  - Quick reaction bar on long-press (👍, ❤️, 😂, 😮, 😢, 🙏, +).
  - Mini reaction chips pinned to message bubble bottom edge with count.
  - Tapping chips opens reactions modal showing who reacted with which emoji.

### 1.7 Ephemeral & Privacy Controls
- **Disappearing Messages Engine**:
  - Chat admin can toggle disappearing messages with timer presets: 24 Hours, 7 Days, or 90 Days.
  - Countdown expiry indicator on ephemeral messages.
  - Expired messages automatically purged by database background worker.
- **Secret Vault (`SecretVaultScreen`)**:
  - Hide private chats behind biometric fingerprint/Face ID or PIN passcode.
  - Vaulted chats do not appear in main chat list or global search results.

### 1.8 Community Management, Roles & Governance
- **Role Hierarchy**:
  - `Owner`: Complete control, transfer ownership, delete community/group.
  - `Admin`: Manage members, moderate content, pin messages, change chat settings.
  - `Member`: Standard messaging and interaction permissions.
- **Moderation Actions (`ModerationActionBottomSheet`)**:
  - Promote to Admin / Demote to Member (`MemberAdminBottomSheet`).
  - Remove / Kick member from conversation.
  - Mute user from sending messages for 1 hour, 24 hours, or permanently.
  - Ban user from re-joining community.
- **Report & Safety Suite (`ReportDetailsBottomSheet`, `ReportUserScreen`, `ModerationQueueScreen`)**:
  - Report messages or members for Spam, Harassment, Inappropriate Content, or Scams.
  - Community moderators access a central moderation review queue.

### 1.9 Invite System & QR Code Engine (`ChatInvites`)
- **Shareable Invite Links**:
  - Unique 8-character alphanumeric codes generated via backend RPC (`create_chat_invite`).
  - Optional parameters: Maximum uses limit and expiration duration (e.g., 24h, 7d).
- **QR Code Engine (`QrCodeScreen`, `QrScannerScreen`)**:
  - Generates scannable QR code embedded with chat invite deep link.
  - Built-in camera QR scanner allowing instant group joining with one click.
  - Share QR code as image to social media or messaging platforms.

### 1.10 Nova AI Chat Assistant & Copilot
- **Nova AI Conversation Summarizer (`AiSummaryBottomSheet`)**:
  - Analyzes unread or long chat threads and generates concise bullet-point summary.
  - Extracts key decisions, discussed deadlines, and meeting times.
- **Nova Chat Copilot (`NovaChatCopilotBottomSheet`)**:
  - Smart Reply Suggestions: Context-aware 1-tap quick replies.
  - Tone Polishing: Converts drafts into Professional, Friendly, or Assertive tones.
  - Translation: Translates foreign language messages in-place into user's preferred language.
  - Task Extraction: Detects promises in chat (e.g., "I will submit the report by 4 PM") and offers 1-tap conversion to a Day Task.

### 1.11 Media Gallery, Links & Documents Hub (`ChatSharedContentScreen`)
- Consolidated tabbed media browser accessible from chat info:
  - `Media`: Grid view of all photos and videos shared in the chat.
  - `Docs`: List of all PDF and document attachments with download triggers.
  - `Links`: Extracted list of all shared web URLs with rich link previews.
  - `Tasks`: Historical list of all shared productivity tasks and goals.

### 1.12 WebRTC 1:1 Voice & HD Video Calling (`CallScreen`)
- **WebRTC Engine (`WebRtcCallService`)**:
  - Peer-to-peer audio/video streaming with adaptive bitrate for crystal-clear calls over variable networks.
  - Real-time signaling via Supabase Realtime channels with broadcast acknowledgments.
- **Studio Acoustic Audio Ringtones (`CallRingtoneService`)**:
  - **Incoming Call Loop**: 44.1kHz 16-bit stereo polyphonic marimba chime chord progression (`chat_call_ringtone.wav`) with harmonic overtone decay.
  - **Outgoing Ringback Loop**: Pristine PBX dual-frequency harmonic tone (440Hz + 480Hz) with soft Hann envelope zero-crossing (`chat_outgoing_ringtone.wav`).
- **Zero-Latency Instant Hangup & Responsive Teardown**:
  - Tapping End Call pops the screen immediately (<16ms) and cleans up hardware/signaling asynchronously in the background, eliminating UI freeze.
- **Authoritative Drift-Free Synchronized Call Duration**:
  - Signaling answer packets transmit authoritative `connected_at_ms` millisecond epoch.
  - Both caller and receiver compute elapsed duration dynamically ($\Delta t = \text{now} - \text{connectedAt}$), guaranteeing 100% synchronized timers down to the exact second.
- **Automatic Conversation Call Bubble Logging**:
  - On call termination, an event row is automatically committed to `chat_messages` as type `call`, rendering the `CallMessageBubble` in real time on both devices.
- **In-Call Controls & PiP Stage**:
  - Microphone mute/unmute, Camera toggle, Front/Back switch, Speakerphone toggle, and OS screen sharing.
  - Draggable self-view camera overlay and PiP minimization.

### 1.13 Group Audio & Video Calling (`GroupCallScreen`)
- Multi-participant video conference with responsive grid layout (up to 8 participants).
- Active speaker detection with dynamic visual highlight border.
- Seamless join/leave participant notifications.

### 1.14 Incoming Call Experience (`IncomingCallDialog`)
- **High-Priority Heads-Up Overlay**: Floating frosted glass modal with blur sigma 16 and pulsing avatar ring.
- **Instant Non-Blocking Pickup**: Tapping "Accept" immediately stops the ringtone, transitions state, and pushes the call screen with zero delay, while WebRTC handshake completes smoothly in the background.
- **Instant Rejection**: Tapping "Decline" immediately dismisses the overlay and posts a declined call bubble in the chat thread.
- **Busy & Timeout Handling**: Automatically transitions to `missed` status if unanswered after 45 seconds.

### 1.15 Chat Personalization
- **Chat Themes (`ChatThemeScreen`)**: Preset dynamic accent themes (Cyan Neon, Amber Gold, Emerald Focus, Royal Purple).
- **Custom Wallpapers (`ChatWallpaperScreen`)**: Solid colors, dark gradients, or custom gallery background images per chat.
- **Custom Notifications**: Custom alert sounds and vibration patterns per conversation.

### 1.16 Subscription Limits & Monetization Guards
- **Group Creation Quotas**:
  - Free: 2 groups max.
  - Pro: 5 groups max.
  - Ultimate: 15 groups max.
  - VIP / Creator VIP: Unlimited groups.
- **Community Creation Paywall**:
  - Free: 0 (gated).
  - Pro: 1 community.
  - Ultimate: 2 communities.
  - VIP: 3 communities.
- **Community Member Limits**:
  - Free / Pro Owner: Max 50 active members.
  - Ultimate Owner: Max 100 active members.
  - VIP Owner: Max 500 active members.

---

## 2. Notifications & Trigger Conditions

### 2.1 Notification Channel Configuration

#### A. Chat Messages Channel
- **Channel ID**: `chat_messages`
- **Channel Name**: `Chat Messages`
- **Channel Description**: Notifications for new 1:1 messages, group discussions, replies, and mentions.
- **Importance**: `Importance.high`
- **Priority**: `Priority.high`
- **Icon**: `@drawable/ic_chat_notification`
- **Large Icon**: `@drawable/brand_logo`

#### B. Incoming Calling Channel
- **Channel ID**: `call_alerts`
- **Channel Name**: `Incoming Calls`
- **Channel Description**: High-priority full-screen alerts for WebRTC audio and video calls.
- **Importance**: `Importance.max`
- **Priority**: `Priority.max`
- **Sound**: `call_ringtone`
- **Vibration Pattern**: `[0, 1000, 1000, 1000, 1000]`
- **Icon**: `@drawable/ic_call_notification`

---

### 2.2 Notification Registry & Exact Conditions

| Notification Type | Trigger Event / Source | Target Screen | Preconditions & Trigger Logic | Invalidation / Dismissal Condition |
| :--- | :--- | :--- | :--- | :--- |
| `chat_new_message` | Message inserted into `chat_messages` table | `chat_conversation` | 1. `NEW.type != 'system'`.<br>2. Recipient is active member of chat (`is_active = true`).<br>3. Recipient != sender (`user_id != NEW.sender_id`).<br>4. Chat is not muted (`is_muted = false` or `mute_until < NOW()`).<br>5. Member notification level is `'all'`. | Dismissed when conversation is opened or marked as read. |
| `chat_message_reply` | Message with `reply_to_id IS NOT NULL` inserted | `chat_conversation` | 1. Recipient is author of original message being replied to.<br>2. Recipient != replier.<br>3. Dedicated reply notification overrides muted group settings if configured. | Dismissed when reply is viewed. |
| `chat_mention` | Message contains user ID in `mentioned_user_ids` | `chat_conversation` | 1. Recipient is tagged in `NEW.mentioned_user_ids`.<br>2. Recipient != sender.<br>3. Fires even if member notification level is set to `'mentions'`. | Dismissed when conversation is opened. |
| `chat_invite_received` | New invite generated or direct member added | `chat_info` / `chat_hub` | 1. Direct member addition or private invite shared.<br>2. Target user is notified of new group/community invitation. | Cleared upon accepting or declining invite. |
| `chat_member_promoted` | `chat_members.role` updated to `'admin'` | `chat_conversation` | 1. Admin or Owner promotes member.<br>2. Emitted to promoted user. | Dismissed on tap. |
| `incoming_call` | Row inserted into `call_sessions` with `status = 'calling'` | `incoming_call_dialog` / `call_screen` | 1. Caller initiates voice/video call.<br>2. Receiver is online or push wake-up received.<br>3. Receiver is not currently marked busy. | Dismissed upon call answer, rejection, or 45-second timeout. |
| `call_missed` | `call_sessions.status` transitions to `'missed'` | `call_screen` / `chat_conversation` | 1. Call rings for 45s with no answer, or caller hangs up before answer.<br>2. Emitted to receiver device as missed call alert. | Dismissed on tap or callback. |
| `community_capacity_warning` | Active members reach community limit threshold | `community_detail` (owner paywall) | 1. Community reaches 90% or 100% of member capacity (e.g. 50/50).<br>2. Prompts owner to upgrade tier (Pro -> Ultimate -> VIP). | Cleared upon tier upgrade. |

---

### 2.3 Unified Notification Content & Format

All Chat & Calling notifications utilize client-side `NotificationContentBuilder` and Nova TTS voice alerts:
- **Title Format**:
  - Direct Chat: `💬 {SenderName}`
  - Group Chat: `💬 {GroupName} · {SenderName}`
  - Incoming Call: `📞 Incoming {Voice/Video} Call · {CallerName}`
  - Missed Call: `📵 Missed {Voice/Video} Call · {CallerName}`
- **Body & Copy Rules**:
  - `chat_new_message` (Text): `"{MessageSnippet}"`
  - `chat_new_message` (Media): `"📷 Sent a photo"` / `"🎥 Sent a video"` / `"🎤 Sent a voice message"` / `"📄 Sent a document"`
  - `chat_new_message` (Task): `"📋 Shared a Day Task: {TaskTitle}"`
  - `chat_message_reply`: `"{SenderName} replied to your message: \"{ReplySnippet}\""`
  - `chat_mention`: `"{SenderName} mentioned you: \"{MessageSnippet}\""`
  - `chat_invite_received`: `"You were invited to join {GroupName}."`
  - `chat_member_promoted`: `"You are now an Admin in {GroupName}."`
  - `incoming_call`: `"Incoming WebRTC call from {CallerName}. Tap to answer."`
  - `call_missed`: `"Missed call from {CallerName} at {Time}."`
  - `community_capacity_warning`: `"Your community has reached its member limit ({MaxCount}). Upgrade to expand capacity."`
- **Data Payload**:
  - Always includes `chat_id`, `message_id`, `caller_id`, `screen: "chat_conversation"`, `call_type`, and `sender_name` for instant routing to the conversation or active call stage.

