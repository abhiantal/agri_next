# ============================================================
# PowerSync Sync Streams (edition: 3)
# Modern PowerSync format replacing legacy bucket_definitions.
#
# HOW SYNCING WORKS (LOCAL vs REMOTE DATA):
# - Every query defined below determines what data gets synced to the user's LOCAL database on their device.
# - If data is returned by these queries, it will be downloaded and available offline.
# - If data is NOT returned by these queries, it stays on the remote server and cannot be accessed offline.
# ============================================================

config:
  edition: 3

streams:
  # ============================================================
  # 👤 ALL USER PROFILES (feed author info + chat participants)
  # ============================================================
  # LOCAL: Syncs the entire user_profiles table to all devices (Global Search).
  all_profiles:
    auto_subscribe: true
    query: SELECT * FROM user_profiles

  # ============================================================
  # ⚙️ USER SETTINGS
  # ============================================================
  # LOCAL: Syncs only the user's own settings.
  user_settings:
    auto_subscribe: true
    query: SELECT * FROM user_settings WHERE user_id = auth.user_id()

  # ============================================================
  # 📁 GLOBAL CATEGORIES
  # ============================================================
  # LOCAL: Syncs all categories marked as global to all devices.
  global_categories:
    auto_subscribe: true
    query: SELECT * FROM categories WHERE is_global = true

  # ============================================================
  # 👤 USER CATEGORIES
  # ============================================================
  # LOCAL: Syncs only the categories created by the logged-in user.
  user_categories:
    auto_subscribe: true
    query: SELECT * FROM categories WHERE user_id = auth.user_id()

  # ============================================================
  # 🗂️ USER BUCKET MODELS
  # ============================================================
  # LOCAL: Syncs only the bucket models owned by the logged-in user.
  user_buckets:
    auto_subscribe: true
    query: SELECT * FROM bucket_models WHERE user_id = auth.user_id()

  # ============================================================
  # 📅 USER DAY TASKS
  # ============================================================
  # LOCAL: Syncs only the day tasks belonging to the logged-in user.
  user_day_tasks:
    auto_subscribe: true
    query: SELECT * FROM day_tasks WHERE user_id = auth.user_id()

  # ============================================================
  # 📆 USER WEEKLY TASKS
  # ============================================================
  # LOCAL: Syncs only the weekly tasks belonging to the logged-in user.
  user_weekly_tasks:
    auto_subscribe: true
    query: SELECT * FROM weekly_tasks WHERE user_id = auth.user_id()

  # ============================================================
  # 🎯 USER LONG GOALS
  # ============================================================
  # LOCAL: Syncs only the long goals belonging to the logged-in user.
  user_long_goals:
    auto_subscribe: true
    query: SELECT * FROM long_goals WHERE user_id = auth.user_id()

  # ============================================================
  # 📔 USER DIARY ENTRIES
  # ============================================================
  # LOCAL: Syncs only the diary entries belonging to the logged-in user.
  user_diary_entries:
    auto_subscribe: true
    query: SELECT * FROM diary_entries WHERE user_id = auth.user_id()

  # ============================================================
  # 📝 USER STUDY NOTES (Unified Academic & Personal Notes)
  # ============================================================
  # LOCAL: Syncs only the study notes belonging to the logged-in user.
  user_study_notes:
    auto_subscribe: true
    query: SELECT * FROM study_notes WHERE user_id = auth.user_id()

  # ============================================================
  # 📚 USER STUDY SUBJECTS (Courses & Syllabus Trees)
  # ============================================================
  # LOCAL: Syncs courses, semesters, subjects, and full syllabus trees for the logged-in user.
  user_study_subjects:
    auto_subscribe: true
    query: SELECT * FROM study_subjects WHERE user_id = auth.user_id()

  # ============================================================
  # 📱 OWN POSTS (Offline-enabled)
  # ============================================================
  # LOCAL: Syncs only the posts created by the logged-in user.
  user_posts:
    auto_subscribe: true
    query: SELECT * FROM posts WHERE user_id = auth.user_id()

  # ============================================================
  # 📱 POSTS FROM PEOPLE YOU FOLLOW (Instagram Home Feed)
  # ============================================================
  # LOCAL: Syncs posts from creators and friends you follow so your home feed is offline-ready.
  followed_users_posts:
    auto_subscribe: true
    query: |
      SELECT * FROM posts 
      WHERE user_id IN (SELECT following_id FROM follows WHERE follower_id = auth.user_id() AND status = 'active')
      AND (visibility = 'public' OR visibility = 'followers' OR visibility = 'friends')

  # ============================================================
  # 🔖 SAVED POSTS CONTENT (Offline-enabled)
  # ============================================================
  # LOCAL: Syncs the content of any posts the user has saved.
  saved_posts_content:
    auto_subscribe: true
    query: |
      SELECT * FROM posts 
      WHERE id IN (SELECT post_id FROM saves WHERE user_id = auth.user_id())

  # ============================================================
  # 📢 GLOBAL ADVERTISEMENTS
  # All devices sync active ads for offline visibility
  # ============================================================
  # LOCAL: Syncs all approved sponsored posts to all devices.
  global_advertisements:
    auto_subscribe: true
    query: SELECT * FROM posts WHERE is_sponsored = true AND ad_status = 'approved'

  # ============================================================
  # ❤️ OWN REACTIONS
  # ============================================================
  # LOCAL: Syncs only the reactions made by the logged-in user.
  user_reactions:
    auto_subscribe: true
    query: SELECT * FROM reactions WHERE user_id = auth.user_id()

  # ============================================================
  # ❤️ COMMENTS & REACTIONS ON ACCESSIBLE POSTS
  # ============================================================
  # LOCAL: Syncs all comments on posts created by the logged-in user.
  own_posts_comments:
    auto_subscribe: true
    query: |
      SELECT * FROM comments 
      WHERE post_id IN (SELECT id FROM posts WHERE user_id = auth.user_id())

  # LOCAL: Syncs all reactions on posts created by the logged-in user.
  own_posts_reactions:
    auto_subscribe: true
    query: |
      SELECT * FROM reactions 
      WHERE target_id IN (SELECT id FROM posts WHERE user_id = auth.user_id()) AND target_type = 'post'

  # LOCAL: Syncs all reactions on comments made by the logged-in user.
  own_comments_reactions:
    auto_subscribe: true
    query: |
      SELECT * FROM reactions 
      WHERE target_id IN (SELECT id FROM comments WHERE user_id = auth.user_id()) AND target_type = 'comment'

  # LOCAL: Syncs all comments on posts the user has saved.
  saved_posts_comments:
    auto_subscribe: true
    query: |
      SELECT * FROM comments 
      WHERE post_id IN (SELECT post_id FROM saves WHERE user_id = auth.user_id())

  # LOCAL: Syncs all reactions on posts the user has saved.
  saved_posts_reactions:
    auto_subscribe: true
    query: |
      SELECT * FROM reactions 
      WHERE target_id IN (SELECT post_id FROM saves WHERE user_id = auth.user_id()) AND target_type = 'post'

  # ============================================================
  # 💬 OWN COMMENTS
  # ============================================================
  # LOCAL: Syncs only the comments made by the logged-in user.
  user_comments:
    auto_subscribe: true
    query: SELECT * FROM comments WHERE user_id = auth.user_id()

  # ============================================================
  # 💬 REPLIES TO USER (comments where reply_to_user_id = me)
  # ============================================================
  # LOCAL: Syncs any comments that are direct replies to the logged-in user.
  replies_to_user:
    auto_subscribe: true
    query: SELECT * FROM comments WHERE reply_to_user_id = auth.user_id()

  # ============================================================
  # 👥 USER FOLLOWING
  # ============================================================
  # LOCAL: Syncs the user's outgoing follows.
  user_following:
    auto_subscribe: true
    query: SELECT * FROM follows WHERE follower_id = auth.user_id()

  # ============================================================
  # 👥 USER FOLLOWERS
  # ============================================================
  # LOCAL: Syncs the user's incoming followers.
  user_followers:
    auto_subscribe: true
    query: SELECT * FROM follows WHERE following_id = auth.user_id()

  # ============================================================
  # 🔖 USER SAVES
  # ============================================================
  # LOCAL: Syncs the user's save records.
  user_saves:
    auto_subscribe: true
    query: SELECT * FROM saves WHERE user_id = auth.user_id()

  # ============================================================
  # 👁️ USER POST VIEWS
  # ============================================================
  # LOCAL: Syncs the user's post view history.
  user_post_views:
    auto_subscribe: true
    query: SELECT * FROM post_views WHERE user_id = auth.user_id()

  # ============================================================
  # 🔁 USER POST REPOSTS
  # ============================================================
  # LOCAL: Syncs the user's post reposts.
  user_reposts:
    auto_subscribe: true
    query: SELECT * FROM post_reposts WHERE user_id = auth.user_id()

  # ============================================================
  # 🔔 USER NOTIFICATIONS
  # ============================================================
  # LOCAL: Syncs only the notifications targeted at the logged-in user.
  user_notifications:
    auto_subscribe: true
    query: SELECT * FROM notifications WHERE user_id = auth.user_id()

  # ============================================================
  # 💬 PUBLIC COMMUNITIES & GROUPS (Discovery / Global Search)
  # ============================================================
  # LOCAL: Syncs all public communities and groups so users can discover/preview them offline.
  public_chats:
    auto_subscribe: true
    query: SELECT * FROM chats WHERE visibility = 'public'

  # ============================================================
  # 💬 CHAT: User's own memberships
  # ============================================================
  # LOCAL: Syncs the user's own chat membership records.
  user_chat_memberships:
    auto_subscribe: true
    query: SELECT * FROM chat_members WHERE user_id = auth.user_id()

  # ============================================================
  # 💬 CHAT: Chats user belongs to
  # ============================================================
  # LOCAL: Syncs chat metadata for chats where the user is an active member or direct 1:1 participant.
  user_chats:
    auto_subscribe: true
    query: |
      SELECT * FROM chats 
      WHERE id IN (SELECT chat_id FROM chat_members WHERE user_id = auth.user_id() AND (is_active = true OR is_active IS NULL))
         OR (type = 'one_on_one' AND (created_by = auth.user_id() OR metadata->>'user1_id' = auth.user_id()::text OR metadata->>'user2_id' = auth.user_id()::text OR metadata->>'other_user_id' = auth.user_id()::text))

  # ============================================================
  # 💬 CHAT: All members of user's chats
  # ============================================================
  # LOCAL: Syncs all members of the chats the user belongs to.
  chat_all_members:
    auto_subscribe: true
    query: |
      SELECT * FROM chat_members 
      WHERE chat_id IN (
        SELECT id FROM chats 
        WHERE id IN (SELECT chat_id FROM chat_members WHERE user_id = auth.user_id() AND (is_active = true OR is_active IS NULL))
           OR (type = 'one_on_one' AND (created_by = auth.user_id() OR metadata->>'user1_id' = auth.user_id()::text OR metadata->>'user2_id' = auth.user_id()::text OR metadata->>'other_user_id' = auth.user_id()::text))
      )

  # ============================================================
  # 💬 CHAT: Messages in user's chats
  # ============================================================
  # LOCAL: Syncs all messages in the chats the user belongs to.
  chat_messages:
    auto_subscribe: true
    query: |
      SELECT * FROM chat_messages 
      WHERE chat_id IN (
        SELECT id FROM chats 
        WHERE id IN (SELECT chat_id FROM chat_members WHERE user_id = auth.user_id() AND (is_active = true OR is_active IS NULL))
           OR (type = 'one_on_one' AND (created_by = auth.user_id() OR metadata->>'user1_id' = auth.user_id()::text OR metadata->>'user2_id' = auth.user_id()::text OR metadata->>'other_user_id' = auth.user_id()::text))
      )

  # ============================================================
  # 💬 CHAT: Attachments in user's chats
  # ============================================================
  # LOCAL: Syncs all attachments in the chats the user belongs to.
  chat_attachments:
    auto_subscribe: true
    query: |
      SELECT * FROM chat_message_attachments 
      WHERE chat_id IN (SELECT chat_id FROM chat_members WHERE user_id = auth.user_id() AND is_active = true)

  # ============================================================
  # 💬 CHAT: Invites (owner & admin)
  # ============================================================
  # LOCAL: Syncs active invites for chats where the user is an owner or admin.
  chat_invites:
    auto_subscribe: true
    query: |
      SELECT * FROM chat_invites 
      WHERE chat_id IN (
        SELECT chat_id FROM chat_members 
        WHERE user_id = auth.user_id() AND is_active = true AND (role = 'owner' OR role = 'admin')
      )
      AND is_active = true

  # ============================================================
  # 📞 CALL SESSIONS
  # ============================================================
  # LOCAL: Syncs WebRTC voice and video call records for caller or receiver.
  user_call_sessions:
    auto_subscribe: true
    query: |
      SELECT * FROM call_sessions 
      WHERE caller_id = auth.user_id() OR receiver_id = auth.user_id()

  # ============================================================
  # 🛡️ COMMUNITY REPORTS (Submitted by user)
  # ============================================================
  # LOCAL: Syncs reports created by the logged-in user.
  user_submitted_reports:
    auto_subscribe: true
    query: SELECT * FROM community_reports WHERE reporter_id = auth.user_id()

  # ============================================================
  # 🛡️ COMMUNITY REPORTS (Moderator / Admin view)
  # ============================================================
  # LOCAL: Syncs all reports for communities where the user is an owner or admin.
  admin_community_reports:
    auto_subscribe: true
    query: |
      SELECT * FROM community_reports 
      WHERE chat_id IN (
        SELECT chat_id FROM chat_members 
        WHERE user_id = auth.user_id() AND is_active = true AND (role = 'owner' OR role = 'admin')
      )

  # ============================================================
  # 📊 PERFORMANCE ANALYTICS
  # ============================================================
  # LOCAL: Syncs only the analytics data for the logged-in user.
  user_performance_analytics:
    auto_subscribe: true
    query: SELECT * FROM performance_analytics WHERE user_id = auth.user_id()

  # ============================================================
  # ⚔️ BATTLE CHALLENGES
  # ============================================================
  # LOCAL: Syncs battle challenges where the user is the creator.
  user_battles:
    auto_subscribe: true
    query: SELECT * FROM battle_challenges WHERE user_id = auth.user_id()

  # ============================================================
  # 🤝 MENTORSHIP CONNECTIONS (as owner)
  # ============================================================
  # LOCAL: Syncs mentorship connections where the user is the owner.
  user_mentorships_owner:
    auto_subscribe: true
    query: SELECT * FROM mentorship_connections WHERE owner_id = auth.user_id()

  # ============================================================
  # 🤝 MENTORSHIP CONNECTIONS (as mentor)
  # ============================================================
  # LOCAL: Syncs mentorship connections where the user is the mentor.
  user_mentorships_mentor:
    auto_subscribe: true
    query: SELECT * FROM mentorship_connections WHERE mentor_id = auth.user_id()