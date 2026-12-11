# Database Schema Documentation

Auto-generated schema details for all tables, functions, triggers, and RLS policies.

### File: $(battle_challenges.sql.Name) 

**Tables:**
- $(battle_challenges) 

**RLS Policies:**
- bc_participant_select
- bc_creator_insert
- bc_creator_update
- bc_creator_delete

**Functions:**
- internal.calc_battle_member_stats
- internal._update_competition_ranks
- internal.refresh_battle_stats_for_user
- public.toggle_battle_competitor
- public.get_battle
- internal.trigger_battle_stats_refresh
- public.trigger_battle_updated_at

**Triggers:**
- trg_battle_stats_refresh
- trg_battle_updated_at

---

### File: $(mentorship_connections.sql.Name) 

**Tables:**
- $(mentorship_connections) 

**RLS Policies:**
- mentorship_owner_select
- mentorship_mentor_select
- mentorship_owner_insert
- mentorship_mentor_insert
- mentorship_owner_update
- mentorship_mentor_update
- mentorship_owner_delete
- mentorship_mentor_delete

**Functions:**
- internal.update_mentorship_updated_at
- public.approve_mentorship
- public.reject_mentorship
- public.revoke_mentorship
- public.toggle_mentorship_pause
- public.log_mentorship_view
- public.update_mentorship_snapshot
- public.extend_mentorship
- public.send_mentorship_encouragement
- internal.check_mentorship_expirations
- public.get_mentorship_stats
- internal.can_mentor_view_screen

**Triggers:**
- trigger_mentorship_updated_at

---

### File: $(performance_analytics.sql.Name) 

**Tables:**
- $(performance_analytics) 

**RLS Policies:**
- pa_select_own
- pa_insert_own
- pa_update_own
- pa_select_mentors
- pa_select_leaderboard

**Functions:**
- internal.calc_total_points
- internal.calc_overview
- internal.calc_today
- internal.calc_active_items
- internal.calc_progress_history
- internal.calc_weekly_history
- internal.calc_category_stats
- internal.calc_rewards
- internal.calc_mood
- internal.calc_streaks
- internal.calc_recent_activity
- public.refresh_performance_analytics
- public.get_dashboard
- internal.trigger_refresh_analytics
- public.ensure_user_analytics
- internal.refresh_all_analytics
- internal.on_user_profile_created_init_analytics
- internal.on_auth_user_created_init_analytics
- internal.fn_sync_mentorship_snapshots

**Triggers:**
- trg_day_task_analytics
- trg_weekly_task_analytics
- trg_long_goal_analytics
- trg_bucket_analytics
- trg_diary_analytics
- trigger_init_analytics_on_profile_creation
- trigger_init_analytics_on_auth_user
- trg_sync_mentorship_snapshots

---

### File: $(USER_DELETION-CLEANUP.sql.Name) 

**Functions:**
- internal.run_daily_maintenance

---

### File: $(chats.sql.Name) 

**Tables:**
- $(chats) 

**RLS Policies:**
- chats_creator_all
- chats_member_select
- chats_public_select

**Functions:**
- internal.get_or_create_direct_chat
- public.get_or_create_direct_chat
- internal.is_chat_member
- public.mark_chat_as_read
- public.create_group_chat
- public.get_user_chats
- public.delete_chat

**Triggers:**
- update_chats_updated_at

---

### File: $(chat_invites.sql.Name) 

**Tables:**
- $(chat_invites) 

**RLS Policies:**
- chat_invites_creator_all
- chat_invites_admin_select

**Functions:**
- internal.generate_chat_invite_code
- public.create_chat_invite
- public.join_chat_via_invite
- public.revoke_chat_invite
- public.get_invite_info

---

### File: $(chat_members.sql.Name) 

**Tables:**
- $(chat_members) 

**RLS Policies:**
- chat_members_own_select
- chat_members_own_update
- chat_members_own_delete
- chat_members_own_insert
- chat_members_creator_manage
- chat_members_read_same_chat

**Functions:**
- internal.update_chat_member_count
- public.get_chat_member_role

**Triggers:**
- update_chat_members_updated_at
- trigger_update_member_count

---

### File: $(chat_messages.sql.Name) 

**Tables:**
- $(chat_messages) 

**RLS Policies:**
- chat_messages_sender_all
- chat_messages_member_select
- chat_messages_member_update

**Functions:**
- internal.acknowledge_message_receipt
- internal.on_chat_message_change
- internal.toggle_message_reaction
- public.toggle_message_reaction
- public.get_chat_messages
- public.cleanup_disappearing_messages
- internal.search_chat_messages
- public.search_chat_messages

**Triggers:**
- update_chat_messages_updated_at
- trg_acknowledge_message_receipt
- trg_chat_message_change

---

### File: $(chat_message_attachments.sql.Name) 

**Tables:**
- $(chat_message_attachments) 

**RLS Policies:**
- chat_attachments_sender_all
- chat_attachments_member_select

**Functions:**
- public.set_attachment_chat_id
- public.get_chat_media_gallery

**Triggers:**
- trigger_set_attachment_chat_id

---

### File: $(communities.sql.Name) 

**Tables:**
- $(communities) 
- $(community_members) 

**RLS Policies:**
- communities_public_select
- communities_creator_all
- community_members_own_select
- community_members_own_update
- community_members_own_delete
- community_members_own_insert
- community_members_creator_manage
- community_members_public_select

**Triggers:**
- update_community_members_updated_at
- update_communities_updated_at

---

### File: $(categories.sql.Name) 

**Tables:**
- $(categories) 

**RLS Policies:**
- categories_select_global_own
- categories_insert_own
- categories_update_own
- categories_delete_own

**Functions:**
- public.update_updated_at_column
- public.get_categories_for_type

**Triggers:**
- update_categories_updated_at

---

### File: $(global_categories_data.sql.Name) 

---

### File: $(user_profiles.sql.Name) 

**Tables:**
- $(user_profiles) 

**RLS Policies:**
- user_profiles_select_own
- user_profiles_insert_own
- user_profiles_update_own
- user_profiles_delete_own
- user_profiles_select_public
- Squad owner can revert removed member subscription
- Referral reward can upgrade referrer profile

**Functions:**
- internal.handle_new_user

**Triggers:**
- update_user_profiles_updated_at
- on_auth_user_created

---

### File: $(user_settings.sql.Name) 

**Tables:**
- $(user_settings) 

**RLS Policies:**
- user_settings_select_own
- user_settings_insert_own
- user_settings_update_own
- user_settings_delete_own

**Functions:**
- public.initialize_user_settings
- public.get_user_setting
- public.update_user_setting
- public.reset_user_settings
- public.should_send_notification
- public.export_user_settings
- public.import_user_settings

**Triggers:**
- update_user_settings_updated_at
- create_user_settings_on_signup

---

### File: $(payment_transactions.sql.Name) 

**Tables:**
- $(payment_transactions) 

**RLS Policies:**
- Users can view own or squad payment transactions
- Users can insert own payment transactions
- Users can update own payment transactions
- Users can find active squad by invite code
- Users can join active squad
- Service role has full access to payment transactions

**Functions:**
- public.update_updated_at_column
- public.fn_handle_successful_payment
- public.fn_join_squad_by_code
- public.fn_remove_squad_member
- public.fn_is_user_in_any_squad

**Triggers:**
- trg_payment_transactions_updated_at
- trg_on_payment_success_sync_profile

---

### File: $(gamified_rewards.sql.Name) 

**Tables:**
- $(user_gamified_rewards) 

**RLS Policies:**
- Users can view their own gamified rewards
- Users can insert their own gamified rewards
- Users can update their own gamified rewards
- Authenticated users can lookup referral rewards
- Users can credit referral reward
- Service role has full access to gamified rewards

**Functions:**
- public.update_updated_at_column
- public.fn_get_referral_info
- public.fn_apply_referral_code
- public.fn_check_streak_progress
- public.fn_claim_streak_reward
- public.fn_get_gamified_rewards_info

**Triggers:**
- trg_user_gamified_rewards_updated_at

---

### File: $(app_feedback.sql.Name) 

**Tables:**
- $(app_feedback) 

**Functions:**
- public.submit_web_feedback

**RLS Policies:**
- Users can insert their own feedback
- Users can view their own feedback
- service_role_feedback_all

---

### File: $(clear_user_data.sql.Name) 

**Functions:**
- internal.clear_user_data
- public.clear_user_data

---

### File: $(delete_own_account.sql.Name) 

**Functions:**
- internal.cleanup_on_user_deletion
- internal.delete_own_account_internal
- public.delete_own_account

**Triggers:**
- cleanup_user_data_on_deletion

---

### File: $(selective_storage_cleanup.sql.Name) 

**Functions:**
- internal.delete_storage_object
- public.delete_storage_object
- public.handle_post_media_cleanup
- public.handle_task_media_cleanup
- public.handle_user_profile_cleanup
- public.handle_chat_attachment_cleanup

**Triggers:**
- cleanup_post_media_trigger
- cleanup_day_task_media_trigger
- cleanup_weekly_task_media_trigger
- cleanup_long_goal_media_trigger
- cleanup_bucket_model_media_trigger
- cleanup_user_profile_trigger
- cleanup_chat_attachment_trigger

---

### File: $(ai_history.sql.Name) 

**Tables:**
- $(ai_history) 

**RLS Policies:**
- ai_history_select_own
- ai_history_insert_own
- ai_history_delete_old

**Functions:**
- public.log_ai_usage
- public.get_ai_usage_stats

**Triggers:**
- update_ai_history_updated_at

---

### File: $(fcm_tokens.sql.Name) 

**Tables:**
- $(fcm_tokens) 

**RLS Policies:**
- fcm_tokens_all_own
- service_role_all_fcm_tokens

**Functions:**
- public.upsert_fcm_token
- public.remove_fcm_token
- public.get_user_fcm_tokens

**Triggers:**
- trg_update_fcm_tokens_updated_at

---

### File: $(notifications.sql.Name) 

**Tables:**
- $(notifications) 

**RLS Policies:**
- notifications_select_own
- notifications_insert_system
- notifications_update_own
- notifications_delete_own

**Functions:**
- public.create_notification
- public.mark_notification_read
- public.mark_all_notifications_read
- public.get_unread_notification_count
- public.fn_delete_user_notification

**Triggers:**
- update_notifications_updated_at

---

### File: $(notification_queue.sql.Name) 

**Tables:**
- $(notification_queue) 

**RLS Policies:**
- service_role_all
- user_view_own
- user_delete_own

**Functions:**
- internal.handle_new_chat_message_notification
- internal.notify_on_new_like
- internal.notify_on_new_comment
- internal.notify_on_new_follow
- internal.notify_on_ai_usage

**Triggers:**
- trg_chat_notification
- on_new_like
- on_new_comment
- on_new_follow
- on_ai_usage

---

### File: $(competition_notifications.sql.Name) 

**Functions:**
- internal.fn_cast_to_timestamptz
- internal.trg_notify_competition_added
- internal.fn_notify_competition_no_opponents
- internal.fn_notify_competition_empty_slots
- internal.trg_notify_competition_rank_changed
- internal.fn_notify_competition_outcomes

**Triggers:**
- trg_notify_competition_added
- trg_notify_competition_rank_changed

---

### File: $(dashboard_notifications.sql.Name) 

**Functions:**
- internal.fn_cast_to_timestamptz
- internal.handle_reward_notification
- internal.fn_notify_no_tasks_morning
- internal.fn_notify_streak_risk_evening
- internal.fn_notify_monthly_report_morning

**Triggers:**
- trg_pa_reward_notification

---

### File: $(leaderboard_notifications.sql.Name) 

**Functions:**
- internal.handle_rank_notification

**Triggers:**
- trg_pa_rank_notification

---

### File: $(mentorship_notifications.sql.Name) 

**Functions:**
- internal.fn_notify_mentorship_request
- internal.fn_notify_mentorship_response
- internal.fn_notify_mentorship_encouragement
- internal.fn_notify_mentor_on_mentee_milestone
- internal.fn_process_mentorship_expirations

**Triggers:**
- trg_notify_mentorship_request
- trg_notify_mentorship_response
- trg_notify_mentorship_encouragement
- trg_notify_mentor_on_mentee_milestone

---

### File: $(bucket_notifications.sql.Name) 

**Functions:**
- internal.fn_cast_to_timestamptz
- internal.fn_notify_bucket_morning
- internal.fn_notify_bucket_deadlines
- internal.trg_notify_bucket_milestones
- internal.fn_notify_bucket_status

**Triggers:**
- trg_notify_bucket_milestones

---

### File: $(day_task_notifications.sql.Name) 

**Functions:**
- internal.fn_cast_to_timestamptz
- internal.fn_process_day_task_reminders
- internal.fn_notify_day_task_feedback
- internal.fn_notify_day_task_overdue_hourly
- internal.fn_notify_day_task_status

---

### File: $(diary_notifications.sql.Name) 

**Functions:**
- internal.fn_cast_to_timestamptz
- internal.fn_notify_diary_evening_reminder
- internal.trg_notify_diary_milestone

**Triggers:**
- trg_notify_diary_milestone

---

### File: $(long_goal_notifications.sql.Name) 

**Functions:**
- internal.fn_cast_to_timestamptz
- internal.fn_notify_long_goal_deadlines
- internal.trg_notify_long_goal_milestones
- internal.fn_process_long_goal_reminders
- internal.fn_notify_long_goal_feedback
- internal.fn_notify_long_goal_overdue_daily
- internal.fn_notify_long_goal_status

**Triggers:**
- trg_notify_long_goal_milestones

---

### File: $(weekly_task_notifications.sql.Name) 

**Functions:**
- internal.fn_cast_to_timestamptz
- internal.fn_process_weekly_task_reminders
- internal.fn_notify_weekly_task_feedback
- internal.fn_notify_weekly_task_deadlines
- internal.fn_notify_weekly_task_status

---

### File: $(chat_notifications.sql.Name) 

**Functions:**
- internal.trg_notify_chat_invite_modular
- internal.trg_notify_chat_mention_modular

**Triggers:**
- trg_chat_invite_modular
- trg_chat_mention_modular

---

### File: $(social_notifications.sql.Name) 

---

### File: $(ai_notifications.sql.Name) 

**Functions:**
- internal.fn_send_ai_token_warning
- internal.fn_send_ai_token_limit

---

### File: $(notification_orchestrator.sql.Name) 

**Functions:**
- public.fn_run_notification_engines

---

### File: $(system_notifications.sql.Name) 

**Functions:**
- internal.fn_send_system_alert
- internal.fn_send_system_update
- internal.fn_send_maintenance
- internal.fn_send_announcement

---

### File: $(comments.sql.Name) 

**Tables:**
- $(comments) 

**RLS Policies:**
- comments_select_post_visible
- comments_select_own
- comments_insert_own
- comments_update_own
- comments_delete_own
- comments_update_counters

**Functions:**
- internal.fn_set_comment_thread_path
- internal.fn_set_comment_is_by_author
- internal.fn_update_post_comment_count
- internal.fn_update_parent_replies_count
- public.add_comment
- public.get_post_comments
- public.edit_comment
- public.delete_comment
- public.toggle_pin_comment
- public.hide_comment

**Triggers:**
- trg_set_comment_thread_path
- trg_set_comment_is_by_author
- trg_update_post_comment_count
- trg_update_parent_replies_count
- trg_update_comments_updated_at

---

### File: $(follows.sql.Name) 

**Tables:**
- $(follows) 

**RLS Policies:**
- follows_select_own
- follows_select_public_active
- follows_insert_own
- follows_update_own
- follows_delete_own

**Functions:**
- internal.fn_update_user_follow_counts
- public.toggle_follow
- public.respond_follow_request
- public.update_follow_relationship
- public.block_user
- public.unblock_user
- public.get_followers
- public.get_following
- public.check_follow_status
- public.get_follow_suggestions

**Triggers:**
- trg_update_follows_updated_at
- trg_update_user_follow_counts

---

### File: $(posts.sql.Name) 
**Purpose/Usage**: POSTS TABLE (Simplified) 

**Tables:**
- $(posts) 

**RLS Policies:**
- posts_select_own
- posts_select_public
- posts_select_followers
- posts_select_following
- posts_insert_own
- posts_update_own
- posts_delete_own
- posts_update_counters

**Functions:**
- public.create_post
- public.share_source_as_post
- public.get_shared_content_data
- public.get_home_feed
- public.vote_poll
- public.delete_post
- internal.fn_update_user_post_counts

**Triggers:**
- trg_update_user_post_counts

---

### File: $(post_views.sql.Name) 

**Tables:**
- $(post_views) 

**RLS Policies:**
- post_views_select_post_owner
- post_views_select_own_views
- post_views_insert_authenticated
- post_views_update_own

**Functions:**
- internal.fn_update_post_view_count
- internal.record_view
- public.record_view
- internal.record_ad_click
- public.record_ad_click
- public.get_post_analytics
- public.get_story_viewers
- public.update_view_progress

**Triggers:**
- trg_update_post_view_count

---

### File: $(reactions.sql.Name) 

**Tables:**
- $(reactions) 

**RLS Policies:**
- reactions_select_all
- reactions_insert_own
- reactions_update_own
- reactions_delete_own

**Functions:**
- public.toggle_reaction
- internal.update_post_reaction_counts
- internal.update_comment_reaction_counts
- public.get_reaction_users
- internal.fn_on_reaction_change

**Triggers:**
- trg_on_reaction_change
- update_reactions_updated_at

---

### File: $(saves.sql.Name) 

**Tables:**
- $(saves) 

**RLS Policies:**
- saves_select_own
- saves_insert_own
- saves_update_own
- saves_delete_own

**Functions:**
- internal.fn_update_post_save_count
- public.toggle_save
- public.get_saved_posts
- public.get_user_collections
- public.move_save_to_collection
- public.update_save_note
- public.rename_collection
- public.delete_collection

**Triggers:**
- trg_update_post_save_count

---

### File: $(storage_buckets_policies.sql.Name) 

**RLS Policies:**
- storage_insert_own_folder
- storage_update_own_files
- storage_delete_own_files
- storage_avatars_select
- storage_bucket_media_read
- storage_daily_task_media_read
- storage_weekly_task_media_read
- storage_long_goals_media_read
- storage_social_media_read
- storage_chat_media_read
- storage_diary_media_read

**Functions:**
- internal.is_chat_member
- public.get_user_storage_usage
- internal.cleanup_orphaned_files

---

### File: $(bucket_models.sql.Name) 

**Tables:**
- $(bucket_models) 

**RLS Policies:**
- bucket_models_select_own
- bucket_models_insert_own
- bucket_models_update_own
- bucket_models_delete_own

**Triggers:**
- update_bucket_models_updated_at

---

### File: $(day_tasks.sql.Name) 

**Tables:**
- $(day_tasks) 

**RLS Policies:**
- day_tasks_select_own
- day_tasks_insert_own
- day_tasks_update_own
- day_tasks_delete_own
- day_tasks_select_shared

**Triggers:**
- update_day_tasks_updated_at

---

### File: $(diary_entries.sql.Name) 

**Tables:**
- $(diary_entries) 

**RLS Policies:**
- diary_entries_select_own
- diary_entries_insert_own
- diary_entries_select_shared

**Functions:**
- public.calculate_diary_metadata

**Triggers:**
- update_diary_entries_updated_at
- calculate_diary_metadata_trigger

---

### File: $(long_goals.sql.Name) 

**Tables:**
- $(long_goals) 

**RLS Policies:**
- long_goals_select_own
- long_goals_insert_own
- long_goals_update_own
- long_goals_delete_own
- long_goals_select_shared

**Triggers:**
- update_long_goals_updated_at

---

### File: $(SHARED_FUNCTIONS.sql.Name) 

**Functions:**
- internal.delete_user_media_on_task_delete
- internal.handle_task_change_analytics

**Triggers:**
- cleanup_bucket_media
- cleanup_day_task_media
- cleanup_weekly_task_media
- cleanup_long_goal_media
- analytics_on_bucket_models_change
- analytics_on_day_tasks_change
- analytics_on_weekly_tasks_change
- analytics_on_long_goals_change
- analytics_on_diary_entries_change

---

### File: $(weekly_tasks.sql.Name) 

**Tables:**
- $(weekly_tasks) 

**RLS Policies:**
- weekly_tasks_select_own
- weekly_tasks_insert_own
- weekly_tasks_update_own
- weekly_tasks_delete_own
- weekly_tasks_select_shared

**Triggers:**
- update_weekly_tasks_updated_at

---

### File: $(call_sessions.sql.Name)

**Tables:**
- $(call_sessions)

**RLS Policies:**
- call_participants_select
- caller_insert_call
- call_participants_update

---

### File: study_notes.sql

**Tables:**
- study_notes

**RLS Policies:**
- Users can view their own study notes
- Users can insert their own study notes
- Users can update their own study notes
- Users can delete their own study notes

---

### File: $(post_reposts.sql.Name)

**Tables:**
- $(post_reposts)

**Triggers:**
- trg_update_post_reposts_count

**RLS Policies:**
- Anyone can view reposts
- Authenticated users can repost
- Users can remove their own repost

---

### File: public_web_grants.sql

**Purpose:**
- Restores `EXECUTE` grants on audited `SECURITY DEFINER` public web RPCs (`public.check_username_available`, `public.suggest_usernames`, `public.submit_web_feedback`) at the end of `deploy_sql_supabase.ps1`.




