# AgriNext Database Schema Documentation

Comprehensive schema specifications for all tables, functions, triggers, RLS policies, storage buckets, and PowerSync replication rules across the AgriNext ecosystem. Every table has its own dedicated SQL file with full documentation and verification notice.

---

## 📁 1-Table-Per-File Repository Structure

```
sql_schma_repo/
├── Core/
│   ├── user_profiles.sql              # public.user_profiles
│   ├── user_settings.sql              # public.user_settings
│   └── app_feedback.sql               # public.app_feedback
├── Agri_Marketplace/
│   ├── farmer_listings.sql            # public.farmer_listings
│   ├── buyer_requirements.sql         # public.buyer_requirements
│   ├── buyer_requirement_offers.sql   # public.buyer_requirement_offers
│   ├── services.sql                   # public.services
│   └── service_bookings.sql           # public.service_bookings
├── Agri_Advisory/
│   ├── monitored_crops.sql            # public.monitored_crops
│   ├── crop_activity_logs.sql         # public.crop_activity_logs
│   ├── crop_health_alerts.sql         # public.crop_health_alerts
│   └── agri_knowledge_hub.sql         # public.agri_knowledge_hub
├── Social/
│   ├── posts.sql                      # public.posts
│   ├── comments.sql                   # public.comments
│   ├── reactions.sql                  # public.reactions
│   ├── follows.sql                    # public.follows
│   ├── saves.sql                      # public.saves
│   └── post_views.sql                 # public.post_views
├── Chats/
│   ├── chats.sql                      # public.chats
│   ├── chat_members.sql               # public.chat_members
│   ├── chat_invites.sql               # public.chat_invites
│   ├── chat_messages.sql              # public.chat_messages
│   ├── chat_message_attachments.sql   # public.chat_message_attachments
│   └── community_reports.sql          # public.community_reports
├── Notification_AI/
│   ├── notifications.sql              # public.notifications
│   ├── notification_queue.sql         # public.notification_queue
│   ├── fcm_tokens.sql                 # public.fcm_tokens
│   └── ai_history.sql                 # public.ai_history
├── storage_buckets/
│   └── storage_buckets_policies.sql   # 6 AgriNext storage buckets & RLS policies
├── Powersync/
│   ├── powersync_publication.sql      # 24 tables replication publication
│   └── powersync_rule.md              # Offline sync rules for PowerSync
└── Data/
    ├── auto_confirm_users.sql         # Instant auth confirm trigger
    ├── clear_user_data.sql            # RPC to purge test data safely
    ├── delete_own_account.sql         # RPC to comply with App Store deletion policies
    └── selective_storage_cleanup.sql  # Maintenance script for orphaned storage media
```

---

## 1. Core Module (`Core/`)

### 👤 `user_profiles.sql`
- **Table:** `public.user_profiles`
- **Foreign Key:** `user_id UUID -> auth.users(id) ON DELETE CASCADE`
- **Fields:** `email`, `full_name`, `username`, `display_name`, `profile_url`, `mobile_number`, `organization`, `role ('farmer', 'buyer', 'service_provider', 'agronomist', 'admin')`, `gender`, `date_of_birth`, `address`, `state`, `district`, `pincode`, `profile_photo_url`, `kcc_verified`, `onboarding_completed`, `social_stats`, `created_at`, `updated_at`
- **RLS:** Select for authenticated users; Insert/Update/Delete for own profile (`auth.uid() = user_id`).
- **Triggers:** `trigger_user_profiles_updated_at`.

### ⚙️ `user_settings.sql`
- **Table:** `public.user_settings`
- **Categories (15 AgriNext JSONB configurations):**
  - `appearance`: Theme, green emerald accent (`#16a34a`), contrast, motion
  - `notifications`: Multi-channel quiet hours, marketplace leads, advisory, services, chat, social, AI
  - `privacy`: Phone visibility to verified buyers, location sharing, message privacy
  - `farming_profile`: Primary role, crops, land size (acres), soil type, irrigation source
  - `marketplace`: Default price unit (Quintal), currency (INR), rate alerts, delivery radius
  - `advisory`: Cultivation schedules, soil testing reminders, pest warning radius
  - `ai`: AgroMitra AI assistant voice input/response, preferred language (Hindi/English), diagnosis, farming tips
  - `services`: Machinery & equipment hire notifications, radius filter
  - `chat`: Media auto-download, enter to send, link preview, voice speed
  - `social`: Default post visibility, video auto-play, data saver, muted terms
  - `data_storage`: PowerSync offline synchronization, local cache limit
  - `localization`: Languages (Hindi, English), state, district, INR currency, acres
  - `accessibility`: Screen reader, large text, haptic feedback, audio descriptions
  - `security`: Biometric app lock, login alerts, session timeout
  - `widgets`: Home dashboard widgets (mandi rates, weather, crop health) & quick actions
- **RLS:** Full CRUD strictly scoped to `auth.uid() = user_id`.
- **Functions:** `initialize_user_settings()` automatically sets up defaults on account creation.

### 📝 `app_feedback.sql`
- **Table:** `public.app_feedback`
- **Fields:** `user_id`, `category`, `rating (1-5)`, `description`, `created_at`
- **RLS:** Authenticated users insert and view their own feedback; service_role manages all.

---

## 2. Agri Marketplace Module (`Agri_Marketplace/`)

### 🌾 `farmer_listings.sql`
- **Table:** `public.farmer_listings`
- **Fields:** `farmer_id`, `crop_name`, `category`, `variety`, `quantity`, `quality_grade`, `price`, `price_unit`, `description`, `crop_image`, `crop_video`, `is_bulk_discount`, `verified`, `status ('active', 'sold', 'expired')`, `location_state`, `location_district`
- **Media Bucket:** `crop-media`
- **RLS:** Public read for active listings; owner write/delete.

### 🛒 `buyer_requirements.sql`
- **Table:** `public.buyer_requirements`
- **Fields:** `buyer_id`, `crop_name`, `category`, `variety`, `quantity_required`, `target_price`, `price_unit`, `quality_grade`, `description`, `delivery_state`, `delivery_district`, `required_by_date`, `verified`, `status ('active', 'fulfilled', 'closed')`
- **RLS:** Public read for active requirements; buyer write/delete.

### 🤝 `buyer_requirement_offers.sql`
- **Table:** `public.buyer_requirement_offers`
- **Fields:** `requirement_id`, `farmer_id`, `offered_price`, `offered_quantity`, `notes`, `status ('pending', 'accepted', 'rejected', 'withdrawn')`
- **RLS:** Accessible by the offering farmer and requirement owner buyer.
- **Triggers:** Counter cache maintaining `offers_count` on `buyer_requirements`.

### 🚜 `services.sql`
- **Table:** `public.services`
- **Fields:** `provider_id`, `title`, `description`, `category ('Machinery', 'Labor', 'Drones', 'Solar', 'Transport')`, `equipment_model`, `price_rate`, `price_unit`, `availability`, `region`, `state`, `district`, `provider_phone`, `service_images`, `rating`, `bookings_count`, `status`
- **Media Bucket:** `services-media`
- **RLS:** Public read; service provider write/delete.

### 📅 `service_bookings.sql`
- **Table:** `public.service_bookings`
- **Fields:** `service_id`, `farmer_id`, `farmer_name`, `farmer_phone`, `farmer_location`, `booking_date`, `area_or_hours`, `unit`, `estimated_cost`, `notes`, `status ('pending', 'confirmed', 'completed', 'cancelled')`
- **RLS:** Accessible only by the booking farmer and equipment provider.
- **Triggers:** Counter cache updating `bookings_count` on `services`.

---

## 3. Agri Advisory & Precision Farming (`Agri_Advisory/`)

### 🌱 `monitored_crops.sql`
- **Table:** `public.monitored_crops`
- **Fields:** `farmer_id`, `field_name`, `crop_name`, `variety`, `area_acres`, `sowing_date`, `expected_harvest_date`, `current_stage`, `stage_progress`, `health_status ('excellent', 'good', 'warning', 'critical')`, `health_score (0-100)`, `soil_moisture_percent`, `nitrogen_level`, `ndvi_score`, `pest_risk`, `next_action`, `location`, `state`, `district`, `crop_image_url`, `notes`, `is_active`
- **RLS:** Farmers have full CRUD over their own registered fields and crops.

### 📋 `crop_activity_logs.sql`
- **Table:** `public.crop_activity_logs`
- **Fields:** `crop_id`, `activity_type ('irrigation', 'fertilizer', 'pesticide', 'weeding', 'inspection', 'harvest', 'soil_test')`, `title`, `description`, `activity_date`, `cost_incurred`, `photo_url`, `notes`, `created_at`
- **RLS:** Access verified via parent crop ownership.

### 🚨 `crop_health_alerts.sql`
- **Table:** `public.crop_health_alerts`
- **Fields:** `crop_id`, `severity ('info', 'warning', 'critical')`, `title`, `message`, `recommendation`, `is_resolved`, `created_at`
- **RLS:** Access verified via parent crop ownership.

### 📚 `agri_knowledge_hub.sql`
- **Table:** `public.agri_knowledge_hub`
- **Fields:** `title`, `category`, `crop_name`, `scientific_name`, `overview`, `cultivation_guide`, `benefits`, `precautions`, `common_problems`, `organic_solutions`, `video_url`, `thumbnail_url`, `author_name`
- **RLS:** Public read for all authenticated farmers; service_role write.

---

## 4. Social Module (`Social/`)

### 🌾 `posts.sql`
- **Table:** `public.posts`
- **Fields:** `user_id`, `post_type`, `caption`, `media`, `media_count`, `source_type`, `source_id`, `poll_data`, `article_data`, `likes_count`, `comments_count`, `shares_count`, `views_count`, `saves_count`, `visibility`, `status`
- **Media Bucket:** `social-media` (100 MB)
- **Functions:** `create_post()`, `get_home_feed()`, `vote_poll()`, `delete_post()`.

### 💬 `comments.sql`
- **Table:** `public.comments`
- **Fields:** `user_id`, `post_id`, `parent_comment_id`, `thread_depth`, `thread_path`, `content`, `mentions`, `reactions_count`, `is_pinned`, `replies_count`
- **Functions:** `add_comment()`, `get_post_comments()`, `edit_comment()`, `delete_comment()`.

### 👍 `reactions.sql`
- **Table:** `public.reactions`
- **Fields:** `user_id`, `target_type ('post', 'comment')`, `target_id`, `reaction_type ('like', 'love', 'celebrate', 'support', 'insightful', 'curious', 'haha', 'wow', 'sad', 'angry', 'dislike')`
- **Functions:** `toggle_reaction()`, `get_reaction_users()`.

### 🤝 `follows.sql`
- **Table:** `public.follows`
- **Fields:** `follower_id`, `following_id`, `status ('active', 'pending', 'blocked')`, `relationship ('follow', 'favorite', 'close_friend', 'muted')`, `notifications`
- **Functions:** `toggle_follow()`, `get_followers()`, `get_following()`, `get_follow_suggestions()`.

### 🔖 `saves.sql`
- **Table:** `public.saves`
- **Fields:** `user_id`, `post_id`, `collection_name`, `note`, `created_at`
- **Functions:** `toggle_save()`, `get_saved_posts()`, `get_user_collections()`, `move_save_to_collection()`.

### 👁️ `post_views.sql`
- **Table:** `public.post_views`
- **Fields:** `post_id`, `user_id`, `view_date`, `view_source`, `view_duration_seconds`, `view_percent`, `completed`
- **Functions:** `record_view()`, `get_post_analytics()`, `update_view_progress()`.

---

## 5. Chats Module (`Chats/`)

### 💬 `chats.sql`
- **Table:** `public.chats`
- **Fields:** `type ('one_on_one', 'group', 'community', 'community_channel', 'broadcast')`, `name`, `avatar`, `description`, `total_members`, `last_message_at`, `created_by`
- **Functions:** `get_or_create_direct_chat()`, `create_group_chat()`, `mark_chat_as_read()`, `get_user_chats()`.

### 👥 `chat_members.sql`
- **Table:** `public.chat_members`
- **Fields:** `chat_id`, `user_id`, `role ('owner', 'admin', 'member')`, `is_pinned`, `is_muted`, `unread_count`, `last_read_message_id`, `last_read_at`
- **Functions:** `get_chat_member_role()`, `get_total_unread_chat_count()`.

### 🔗 `chat_invites.sql`
- **Table:** `public.chat_invites`
- **Fields:** `chat_id`, `code`, `created_by`, `max_uses`, `uses_count`, `expires_at`, `invited_role`, `is_active`
- **Functions:** `create_chat_invite()`, `join_chat_via_invite()`, `revoke_chat_invite()`.

### 💬 `chat_messages.sql`
- **Table:** `public.chat_messages`
- **Fields:** `chat_id`, `sender_id`, `type ('text', 'image', 'video', 'audio', 'voice', 'document', 'location', 'contact', 'shared_content', 'system')`, `text_content`, `reply_to_id`, `shared_content_type`, `shared_content_id`
- **Functions:** `toggle_message_reaction()`, `get_chat_messages()`, `cleanup_disappearing_messages()`.

### 📎 `chat_message_attachments.sql`
- **Table:** `public.chat_message_attachments`
- **Fields:** `message_id`, `chat_id`, `type ('image', 'video', 'audio', 'voice', 'document')`, `url`, `thumbnail_url`, `file_name`, `file_size`, `mime_type`
- **Media Bucket:** `chat-media` (50 MB)
- **Functions:** `get_chat_media_gallery()`, `get_chat_media_counts()`.

### 🛡️ `community_reports.sql`
- **Table:** `public.community_reports`
- **Fields:** `chat_id`, `type`, `content`, `reporter_id`, `reported_id`, `reason`, `severity`, `status ('pending', 'resolved', 'dismissed')`

---

## 6. Notifications & AI Module (`Notification_AI/`)

### 🔔 `notifications.sql`
- **Table:** `public.notifications`
- **Fields:** `user_id`, `type`, `notification_info JSONB`, `is_read`, `read_at`, `metadata`
- **Functions:** `create_notification()`, `mark_notification_read()`, `mark_all_notifications_read()`, `get_unread_notification_count()`, `fn_delete_user_notification()`.

### 📨 `notification_queue.sql`
- **Table:** `public.notification_queue`
- **Fields:** `user_id`, `type`, `title`, `body`, `data JSONB`, `status ('pending', 'dispatched', 'failed')`, `error_message`, `expires_at`
- **Triggers:** `trg_instant_notif` (calls `internal.trigger_instant_notification()`).

### 📲 `fcm_tokens.sql`
- **Table:** `public.fcm_tokens`
- **Fields:** `user_id`, `token`, `platform ('android', 'ios', 'web')`, `device_info`, `is_active`
- **Functions:** `upsert_fcm_token()`, `remove_fcm_token()`, `get_user_fcm_tokens()`.

### 🤖 `ai_history.sql`
- **Table:** `public.ai_history`
- **Fields:** `user_id`, `context_type`, `ai_usage_source`, `api_provider`, `model_name`, `tokens_used`, `token_quota`, `response_time_ms`, `success`
- **Functions:** `log_ai_usage()`, `get_ai_usage_stats()`, `cleanup_ai_history_7days()`.

---

## 7. Storage Buckets (`storage_buckets/`)

| Bucket ID | Access | Size Limit | Allowed MIME Types & Purpose |
| :--- | :--- | :--- | :--- |
| `user-avatars` | Public | 15 MB | Images only (JPEG, PNG, WebP, HEIC) — Farmer, buyer & expert profiles, group icons |
| `crop-media` | Public | 50 MB | Images & Videos (JPEG, PNG, WebP, MP4, WebM) — Marketplace harvest & produce listings |
| `problem-attachments` | Public | 25 MB | Images & PDFs (JPEG, PNG, WebP, PDF) — Pest/disease diagnosis & soil/lab reports |
| `services-media` | Public | 50 MB | Images & Videos (JPEG, PNG, WebP, MP4, WebM) — Tractor, drone sprayer & machinery hire |
| `social-media` | Public | 100 MB | Images, Videos & Audio (MP4, WebM, MP3, M4A) — Social posts, farming reels & tutorials |
| `chat-media` | Private (Members) | 50 MB | Images, Videos, Voice notes, Documents (PDF, Word, Excel) — Direct chat messages |

---

## 8. PowerSync Offline Synchronization (`Powersync/`)

Publication `powersync` replicates 24 tables with `REPLICA IDENTITY FULL`:
- Core (2): `user_profiles`, `user_settings`
- Marketplace (5): `farmer_listings`, `buyer_requirements`, `buyer_requirement_offers`, `services`, `service_bookings`
- Advisory (4): `agri_knowledge_hub`, `monitored_crops`, `crop_activity_logs`, `crop_health_alerts`
- Chats (6): `chats`, `chat_members`, `chat_messages`, `chat_message_attachments`, `chat_invites`, `community_reports`
- Social (6): `posts`, `reactions`, `comments`, `follows`, `saves`, `post_views`
- Notifications (1): `notifications`

---

## 9. Account & Data Utilities (`Data/`)

- **`auto_confirm_users.sql`**: Binds to `auth.users` to confirm accounts immediately.
- **`delete_own_account.sql`**: RPC `public.delete_own_account()` that cleanly cascades deletion across all tables and auth account.
- **`clear_user_data.sql`**: RPC `public.clear_user_data(p_user_id)` to reset test data while preserving the auth user.
- **`selective_storage_cleanup.sql`**: Purges orphaned files across all 6 AgriNext buckets.
