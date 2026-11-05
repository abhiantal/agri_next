import 'package:powersync/powersync.dart';

/// PowerSync Client Schema for AgriNext Local Offline SQLite Cache
const Schema appSchema = Schema([
  Table('user_profiles', [
    Column.text('user_id'),
    Column.text('email'),
    Column.text('full_name'),
    Column.text('mobile_number'),
    Column.text('organization'),
    Column.text('role'),
    Column.text('gender'),
    Column.text('date_of_birth'),
    Column.text('address'),
    Column.text('state'),
    Column.text('district'),
    Column.text('pincode'),
    Column.text('profile_photo_url'),
    Column.text('username'),
    Column.text('display_name'),
    Column.text('profile_url'),
    Column.integer('kcc_verified'),
    Column.integer('onboarding_completed'),
    Column.text('created_at'),
    Column.text('updated_at'),
  ], indexes: [
    Index('idx_user_profiles_user_id', [IndexedColumn('user_id')]),
    Index('idx_user_profiles_role', [IndexedColumn('role')]),
  ]),

  Table('farmer_listings', [
    Column.text('farmer_id'),
    Column.text('crop_name'),
    Column.text('category'),
    Column.text('variety'),
    Column.real('quantity'),
    Column.text('quality_grade'),
    Column.real('price'),
    Column.text('price_unit'),
    Column.text('description'),
    Column.text('crop_image'),
    Column.text('crop_video'),
    Column.integer('is_bulk_discount'),
    Column.integer('verified'),
    Column.text('status'),
    Column.text('location_state'),
    Column.text('location_district'),
    Column.text('created_at'),
    Column.text('updated_at'),
  ], indexes: [
    Index('idx_farmer_listings_farmer_id', [IndexedColumn('farmer_id')]),
    Index('idx_farmer_listings_category', [IndexedColumn('category')]),
    Index('idx_farmer_listings_status', [IndexedColumn('status')]),
  ]),

  Table('buyer_requirements', [
    Column.text('buyer_id'),
    Column.text('crop_name'),
    Column.text('category'),
    Column.real('quantity'),
    Column.real('price_min'),
    Column.real('price_max'),
    Column.text('price_unit'),
    Column.text('timeline'),
    Column.text('quality_grade'),
    Column.text('delivery_location'),
    Column.text('description'),
    Column.integer('verified'),
    Column.text('status'),
    Column.text('created_at'),
    Column.text('updated_at'),
  ], indexes: [
    Index('idx_buyer_requirements_buyer_id', [IndexedColumn('buyer_id')]),
    Index('idx_buyer_requirements_crop_name', [IndexedColumn('crop_name')]),
  ]),

  Table('services', [
    Column.text('provider_id'),
    Column.text('title'),
    Column.text('description'),
    Column.text('category'),
    Column.text('price_range'),
    Column.text('price_unit'),
    Column.text('availability'),
    Column.text('region'),
    Column.integer('negotiable'),
    Column.integer('verified'),
    Column.text('created_at'),
    Column.text('updated_at'),
  ], indexes: [
    Index('idx_services_provider_id', [IndexedColumn('provider_id')]),
    Index('idx_services_category', [IndexedColumn('category')]),
  ]),

  Table('agri_knowledge_base', [
    Column.text('title'),
    Column.text('category'),
    Column.text('crop_name'),
    Column.text('scientific_name'),
    Column.text('overview'),
    Column.text('cultivation_guide'),
    Column.text('video_url'),
    Column.text('thumbnail_url'),
    Column.text('author_name'),
    Column.text('created_at'),
    Column.text('updated_at'),
  ], indexes: [
    Index('idx_knowledge_crop_name', [IndexedColumn('crop_name')]),
  ]),

  // --- CHAT TABLES ---
  Table(
    'chats',
    [
      Column.text('type'),
      Column.text('name'),
      Column.text('avatar'),
      Column.text('description'),
      Column.text('visibility'),
      Column.text('who_can_send'),
      Column.text('who_can_add_members'),
      Column.integer('disappearing_messages'),
      Column.integer('disappearing_duration'),
      Column.integer('total_members'),
      Column.text('last_message_at'),
      Column.text('metadata'), // JSONB
      Column.text('created_by'),
      Column.text('community_id'),
      Column.text('created_at'),
      Column.text('updated_at'),
    ],
    indexes: [
      Index('idx_chats_type', [IndexedColumn('type')]),
      Index('idx_chats_creator', [IndexedColumn('created_by')]),
      Index('idx_chats_last_msg', [IndexedColumn('last_message_at')]),
    ],
  ),

  Table(
    'chat_members',
    [
      Column.text('chat_id'),
      Column.text('user_id'),
      Column.text('role'),
      Column.integer('is_pinned'),
      Column.integer('is_muted'),
      Column.text('mute_until'),
      Column.integer('is_archived'),
      Column.integer('is_blocked'),
      Column.text('last_read_message_id'),
      Column.text('last_read_at'),
      Column.integer('unread_count'),
      Column.integer('unread_mentions'),
      Column.integer('is_active'),
      Column.text('joined_at'),
      Column.text('invited_by'),
      Column.text('notification_level'),
      Column.text('settings'), // JSONB
      Column.text('created_at'),
      Column.text('updated_at'),
    ],
    indexes: [
      Index('idx_chat_members_user', [IndexedColumn('user_id')]),
      Index('idx_chat_members_chat', [IndexedColumn('chat_id')]),
    ],
  ),

  Table(
    'chat_messages',
    [
      Column.text('chat_id'),
      Column.text('sender_id'),
      Column.text('type'),
      Column.text('text_content'),
      Column.text('metadata'), // JSONB
      Column.text('reply_to_id'),
      Column.text('forwarded_from_message_id'),
      Column.integer('forward_count'),
      Column.text('shared_content_type'),
      Column.text('shared_content_id'),
      Column.text('system_event_type'),
      Column.text('system_event_data'), // JSONB
      Column.text('reactions'), // JSONB
      Column.text('mentioned_user_ids'), // JSONB
      Column.integer('is_edited'),
      Column.integer('is_deleted'),
      Column.integer('is_pinned'),
      Column.text('pinned_at'),
      Column.text('pinned_by'),
      Column.text('status'),
      Column.text('sent_at'),
      Column.text('edited_at'),
      Column.text('expires_at'),
      Column.text('created_at'),
      Column.text('updated_at'),
    ],
    indexes: [
      Index('idx_chat_messages_chat', [IndexedColumn('chat_id')]),
      Index('idx_chat_messages_sender', [IndexedColumn('sender_id')]),
      Index('idx_chat_messages_sent', [IndexedColumn('sent_at')]),
    ],
  ),

  Table(
    'chat_message_attachments',
    [
      Column.text('message_id'),
      Column.text('chat_id'),
      Column.text('type'),
      Column.text('url'),
      Column.text('thumbnail_url'),
      Column.text('file_name'),
      Column.integer('file_size'),
      Column.text('mime_type'),
      Column.integer('width'),
      Column.integer('height'),
      Column.integer('duration'),
      Column.integer('sort_order'),
      Column.text('created_at'),
    ],
    indexes: [
      Index('idx_chat_attachments_msg', [IndexedColumn('message_id')]),
      Index('idx_chat_attachments_chat', [IndexedColumn('chat_id')]),
    ],
  ),

  Table(
    'chat_invites',
    [
      Column.text('chat_id'),
      Column.text('code'),
      Column.text('created_by'),
      Column.integer('max_uses'),
      Column.integer('uses_count'),
      Column.text('expires_at'),
      Column.text('invited_role'),
      Column.integer('is_active'),
      Column.integer('is_revoked'),
      Column.text('revoked_by'),
      Column.text('revoked_at'),
      Column.text('created_at'),
    ],
    indexes: [
      Index('idx_chat_invites_chat', [IndexedColumn('chat_id')]),
      Index('idx_chat_invites_code', [IndexedColumn('code')]),
    ],
  ),

  Table(
    'community_reports',
    [
      Column.text('type'),
      Column.text('chat_id'),
      Column.text('content'),
      Column.text('reporter_id'),
      Column.text('reporter_name'),
      Column.text('reported_id'),
      Column.text('reported_name'),
      Column.text('reported_content'),
      Column.text('reason'),
      Column.text('severity'),
      Column.text('action_taken'),
      Column.text('status'),
      Column.text('reviewed_by'),
      Column.text('reviewed_at'),
      Column.text('created_at'),
      Column.text('updated_at'),
    ],
    indexes: [
      Index('idx_community_reports_chat', [IndexedColumn('chat_id')]),
      Index('idx_community_reports_reporter', [IndexedColumn('reporter_id')]),
      Index('idx_community_reports_status', [IndexedColumn('status')]),
    ],
  ),

  // --- SOCIAL & FEED TABLES ---
  Table(
    'posts',
    [
      Column.text('user_id'),
      Column.text('post_type'),
      Column.text('caption'),
      Column.text('media'), //-- JSONB
      Column.integer('media_count'),
      Column.text('source_type'),
      Column.text('source_id'),
      Column.integer('include_calendar'),
      Column.integer('include_gallery'),
      Column.text('article_data'), //-- JSONB
      Column.text('poll_data'), //-- JSONB
      Column.integer('is_sponsored'),
      Column.text('ad_data'), //-- JSONB
      Column.text('ad_metrics'), //-- JSONB
      Column.text('ad_status'),
      Column.text('visibility'),
      Column.text('visible_to'), //-- JSONB
      Column.text('hide_from'), //-- JSONB
      Column.text('reactions_count'), //-- JSONB
      Column.integer('comments_count'),
      Column.integer('reposts_count'),
      Column.integer('saves_count'),
      Column.integer('views_count'),
      Column.integer('shares_count'),
      Column.integer('clicks_count'),
      Column.integer('allow_comments'),
      Column.integer('allow_reactions'),
      Column.integer('allow_reposts'),
      Column.integer('allow_saves'),
      Column.integer('is_pinned'),
      Column.text('created_at'),
      Column.text('published_at'),
      Column.text('updated_at'),
    ],
    indexes: [
      Index('idx_posts_user_id', [IndexedColumn('user_id')]),
      Index('idx_posts_type', [IndexedColumn('post_type')]),
      Index('idx_posts_created', [IndexedColumn('created_at')]),
    ],
  ),

  Table(
    'reactions',
    [
      Column.text('user_id'),
      Column.text('target_type'),
      Column.text('target_id'),
      Column.text('reaction_type'),
      Column.text('created_at'),
      Column.text('updated_at'),
    ],
    indexes: [
      Index('idx_reactions_user_id', [IndexedColumn('user_id')]),
      Index('idx_reactions_target', [IndexedColumn('target_id')]),
    ],
  ),

  Table(
    'comments',
    [
      Column.text('user_id'),
      Column.text('post_id'),
      Column.text('parent_comment_id'),
      Column.text('reply_to_user_id'),
      Column.integer('thread_depth'),
      Column.text('thread_path'),
      Column.text('content'),
      Column.text('content_rendered'),
      Column.text('mentions'), // JSONB
      Column.text('mentioned_usernames'), // JSONB
      Column.text('hashtags'), // JSONB
      Column.text('media'), // JSONB
      Column.text('reactions_count'), // JSONB
      Column.text('liked_by_users'), // UUID[] array
      Column.text('disliked_by_users'), // UUID[] array
      Column.integer('replies_count'),
      Column.integer('is_edited'),
      Column.text('edited_at'),
      Column.integer('is_deleted'),
      Column.integer('is_hidden'),
      Column.integer('is_pinned'),
      Column.integer('is_by_author'),
      Column.text('created_at'),
      Column.text('updated_at'),
    ],
    indexes: [
      Index('idx_comments_post', [IndexedColumn('post_id')]),
      Index('idx_comments_user', [IndexedColumn('user_id')]),
    ],
  ),

  Table(
    'follows',
    [
      Column.text('follower_id'),
      Column.text('following_id'),
      Column.text('status'),
      Column.text('relationship'),
      Column.text('notifications'), // JSONB
      Column.integer('show_in_feed'),
      Column.integer('feed_priority'),
      Column.text('created_at'),
      Column.text('updated_at'),
    ],
    indexes: [
      Index('idx_follows_follower', [IndexedColumn('follower_id')]),
      Index('idx_follows_following', [IndexedColumn('following_id')]),
    ],
  ),

  Table(
    'saves',
    [
      Column.text('user_id'),
      Column.text('post_id'),
      Column.text('collection_name'),
      Column.text('note'),
      Column.text('created_at'),
    ],
    indexes: [
      Index('idx_saves_user', [IndexedColumn('user_id')]),
      Index('idx_saves_post', [IndexedColumn('post_id')]),
    ],
  ),

  Table(
    'post_views',
    [
      Column.text('post_id'),
      Column.text('user_id'),
      Column.text('view_date'),
      Column.text('view_source'),
      Column.integer('view_duration_seconds'),
      Column.integer('view_percent'),
      Column.integer('completed'),
      Column.integer('clicked_cta'),
      Column.text('device_type'),
      Column.text('platform'),
      Column.text('created_at'),
      Column.text('updated_at'),
    ],
    indexes: [
      Index('idx_post_views_post', [IndexedColumn('post_id')]),
      Index('idx_post_views_user', [IndexedColumn('user_id')]),
    ],
  ),
]);


/// Alias for backwards compatibility
const Schema schema = appSchema;
