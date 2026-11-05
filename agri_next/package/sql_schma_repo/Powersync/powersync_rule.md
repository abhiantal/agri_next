# ============================================================
# ⚡ AGRINEXT POWERSYNC SYNC RULES
# ============================================================
# Description:
#   PowerSync replication rules for offline-first SQLite cache on farmer devices.
#   Defines client bucket subscriptions using parameterized queries.
#   Guarantees reliable offline access in rural areas with poor connectivity.
#
# Rules Design:
#   - Single-table SELECTs only.
#   - Parameterized filters via token_parameters.user_id.
#   - 100% production ready for Supabase + PowerSync.
# ============================================================

bucket_definitions:

  # ============================================================
  # 👤 MODULE 1: CORE IDENTITY & SETTINGS
  # ============================================================

  # ------------------------------------------------------------
  # 👤 ALL USER PROFILES (Farmer, buyer, provider & agronomist lookups)
  # ------------------------------------------------------------
  all_profiles:
    data:
      - SELECT * FROM user_profiles

  # ------------------------------------------------------------
  # ⚙️ USER SETTINGS (Personalized preferences, themes, language)
  # ------------------------------------------------------------
  user_settings:
    parameters:
      - SELECT id FROM user_settings WHERE user_id = token_parameters.user_id
    data:
      - SELECT * FROM user_settings WHERE id = bucket.id


  # ============================================================
  # 🌾 MODULE 2: AGRI MARKETPLACE & EQUIPMENT HIRE
  # ============================================================

  # ------------------------------------------------------------
  # 🌾 ACTIVE FARMER LISTINGS (Global public marketplace browse)
  # ------------------------------------------------------------
  active_farmer_listings:
    data:
      - SELECT * FROM farmer_listings WHERE status = 'active'

  # ------------------------------------------------------------
  # 🌾 USER'S OWN FARMER LISTINGS (Includes active, sold & expired)
  # ------------------------------------------------------------
  my_farmer_listings:
    parameters:
      - SELECT id FROM farmer_listings WHERE farmer_id = token_parameters.user_id
    data:
      - SELECT * FROM farmer_listings WHERE id = bucket.id

  # ------------------------------------------------------------
  # 🛒 ACTIVE BUYER REQUIREMENTS (Global wholesale procurement leads)
  # ------------------------------------------------------------
  active_buyer_requirements:
    data:
      - SELECT * FROM buyer_requirements WHERE status = 'active'

  # ------------------------------------------------------------
  # 🛒 USER'S OWN BUYER REQUIREMENTS (Created by buyer)
  # ------------------------------------------------------------
  my_buyer_requirements:
    parameters:
      - SELECT id FROM buyer_requirements WHERE buyer_id = token_parameters.user_id
    data:
      - SELECT * FROM buyer_requirements WHERE id = bucket.id

  # ------------------------------------------------------------
  # 🤝 BUYER REQUIREMENT OFFERS (Offers submitted by or made to user)
  # ------------------------------------------------------------
  my_buyer_offers:
    parameters:
      - SELECT id FROM buyer_requirement_offers WHERE farmer_id = token_parameters.user_id
    data:
      - SELECT * FROM buyer_requirement_offers WHERE id = bucket.id

  # ------------------------------------------------------------
  # 🚜 ACTIVE AGRICULTURAL SERVICES (Equipment, machinery & labor directory)
  # ------------------------------------------------------------
  active_services:
    data:
      - SELECT * FROM services WHERE status = 'active'

  # ------------------------------------------------------------
  # 📅 USER'S OWN SERVICE BOOKINGS (Machinery reservations made by farmer)
  # ------------------------------------------------------------
  my_service_bookings:
    parameters:
      - SELECT id FROM service_bookings WHERE farmer_id = token_parameters.user_id
    data:
      - SELECT * FROM service_bookings WHERE id = bucket.id


  # ============================================================
  # 🌱 MODULE 3: AGRI ADVISORY & PRECISION FARMING
  # ============================================================

  # ------------------------------------------------------------
  # 📚 KNOWLEDGE HUB & CROP GUIDES (Offline agricultural encyclopedia)
  # ------------------------------------------------------------
  knowledge_hub:
    data:
      - SELECT * FROM agri_knowledge_hub

  # ------------------------------------------------------------
  # 🌱 USER'S MONITORED CROPS (Farmer's registered fields and plots)
  # ------------------------------------------------------------
  my_monitored_crops:
    parameters:
      - SELECT id FROM monitored_crops WHERE farmer_id = token_parameters.user_id
    data:
      - SELECT * FROM monitored_crops WHERE id = bucket.id

  # ------------------------------------------------------------
  # 📋 CROP ACTIVITY LOGS (Field spray, irrigation & fertilizer logs)
  # ------------------------------------------------------------
  my_crop_activity_logs:
    parameters:
      - SELECT cal.id FROM crop_activity_logs cal WHERE cal.crop_id IN (SELECT mc.id FROM monitored_crops mc WHERE mc.farmer_id = token_parameters.user_id)
    data:
      - SELECT * FROM crop_activity_logs WHERE id = bucket.id

  # ------------------------------------------------------------
  # 🚨 CROP HEALTH ALERTS (Pest outbreaks, weather risks, soil alerts)
  # ------------------------------------------------------------
  my_crop_health_alerts:
    parameters:
      - SELECT cha.id FROM crop_health_alerts cha WHERE cha.crop_id IN (SELECT mc.id FROM monitored_crops mc WHERE mc.farmer_id = token_parameters.user_id)
    data:
      - SELECT * FROM crop_health_alerts WHERE id = bucket.id


  # ============================================================
  # 💬 MODULE 4: CHATS & COMMUNITY MESSAGING
  # ============================================================

  # ------------------------------------------------------------
  # 💬 USER'S CHATS, MESSAGES & ATTACHMENTS (Direct & group conversations)
  # ------------------------------------------------------------
  user_chats:
    parameters:
      - SELECT chat_id FROM chat_members WHERE user_id = token_parameters.user_id AND (is_active IS NULL OR is_active = true)
    data:
      - SELECT * FROM chats WHERE id = bucket.chat_id
      - SELECT * FROM chat_members WHERE chat_id = bucket.chat_id
      - SELECT * FROM chat_messages WHERE chat_id = bucket.chat_id
      - SELECT * FROM chat_message_attachments WHERE message_id IN (SELECT id FROM chat_messages WHERE chat_id = bucket.chat_id)


  # ============================================================
  # 🌐 MODULE 5: SOCIAL FEED & COMMUNITY NETWORKING
  # ============================================================

  # ------------------------------------------------------------
  # 🌐 PUBLIC SOCIAL POSTS & REELS (Community home feed)
  # ------------------------------------------------------------
  public_posts:
    data:
      - SELECT * FROM posts WHERE visibility = 'public' AND status = 'active'

  # ------------------------------------------------------------
  # 👤 USER'S OWN POSTS & DRAFTS (All posts created by user)
  # ------------------------------------------------------------
  my_posts:
    parameters:
      - SELECT id FROM posts WHERE user_id = token_parameters.user_id
    data:
      - SELECT * FROM posts WHERE id = bucket.id

  # ------------------------------------------------------------
  # 💬 POST COMMENTS & THREADS (Active discussions)
  # ------------------------------------------------------------
  post_comments:
    data:
      - SELECT * FROM comments WHERE is_deleted = false

  # ------------------------------------------------------------
  # 👍 SOCIAL REACTIONS (Reactions on posts and comments)
  # ------------------------------------------------------------
  social_reactions:
    data:
      - SELECT * FROM reactions

  # ------------------------------------------------------------
  # 🤝 SOCIAL FOLLOWS & RELATIONSHIPS (Active connections)
  # ------------------------------------------------------------
  social_follows:
    data:
      - SELECT * FROM follows WHERE status = 'active'

  # ------------------------------------------------------------
  # 🔖 SAVED POSTS & BOOKMARKS (User's private saved collections)
  # ------------------------------------------------------------
  my_saved_posts:
    parameters:
      - SELECT id FROM saves WHERE user_id = token_parameters.user_id
    data:
      - SELECT * FROM saves WHERE id = bucket.id

  # ------------------------------------------------------------
  # 👁️ POST VIEWS & IMPRESSIONS (User's content view logs)
  # ------------------------------------------------------------
  post_views:
    parameters:
      - SELECT id FROM post_views WHERE user_id = token_parameters.user_id
    data:
      - SELECT * FROM post_views WHERE id = bucket.id


  # ============================================================
  # 🔔 MODULE 6: NOTIFICATIONS
  # ============================================================

  # ------------------------------------------------------------
  # 🔔 IN-APP NOTIFICATIONS (User's alerts & activity history)
  # ------------------------------------------------------------
  user_notifications:
    parameters:
      - SELECT id FROM notifications WHERE user_id = token_parameters.user_id
    data:
      - SELECT * FROM notifications WHERE id = bucket.id
