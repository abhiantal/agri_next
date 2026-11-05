// ============================================================
// FILE: lib/subscription/services/gamified_reward_service.dart
// PURPOSE: Complete service for gamified free subscription unlocks:
//          1. 7-Day AI-Verified Streak Consistency (15 Days Pro Free)
//          2. 3-Friend Referral Community Growth (30 Days Pro Free)
// ============================================================

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/core/constants/app_links.dart';
import '../../widgets/logger.dart';

/// Real-time progress towards the 7-day streak reward
class StreakProgress {
  final int dayTasksCompleted;
  final int dayTasksTarget;
  final int weeklyDaysCompleted;
  final int weeklyDaysTarget;
  final int goalsCompleted;
  final int goalsTarget;
  final bool isEligible;
  final bool alreadyClaimed;
  final DateTime? lastClaimedAt;
  final String? username;
  final String? displayName;
  final int claimedCount;
  final DateTime? streakStart;
  final DateTime? streakEnd;

  const StreakProgress({
    this.dayTasksCompleted = 0,
    this.dayTasksTarget = 7,
    this.weeklyDaysCompleted = 0,
    this.weeklyDaysTarget = 5,
    this.goalsCompleted = 0,
    this.goalsTarget = 1,
    this.isEligible = false,
    this.alreadyClaimed = false,
    this.lastClaimedAt,
    this.username,
    this.displayName,
    this.claimedCount = 0,
    this.streakStart,
    this.streakEnd,
  });

  factory StreakProgress.fromJson(Map<String, dynamic> json) {
    return StreakProgress(
      dayTasksCompleted: (json['day_tasks_completed'] as num?)?.toInt() ?? 0,
      dayTasksTarget: (json['day_tasks_target'] as num?)?.toInt() ?? 7,
      weeklyDaysCompleted: (json['weekly_days_completed'] as num?)?.toInt() ?? 0,
      weeklyDaysTarget: (json['weekly_days_target'] as num?)?.toInt() ?? 5,
      goalsCompleted: (json['goals_completed'] as num?)?.toInt() ?? 0,
      goalsTarget: (json['goals_target'] as num?)?.toInt() ?? 1,
      isEligible: json['is_eligible'] as bool? ?? false,
      alreadyClaimed: json['already_claimed'] as bool? ?? false,
      lastClaimedAt: json['last_claimed_at'] != null
          ? DateTime.tryParse(json['last_claimed_at'].toString())
          : null,
      username: json['username'] as String?,
      displayName: json['display_name'] as String?,
      claimedCount: (json['claimed_count'] as num?)?.toInt() ?? 0,
      streakStart: json['streak_start'] != null
          ? DateTime.tryParse(json['streak_start'].toString())
          : null,
      streakEnd: json['streak_end'] != null
          ? DateTime.tryParse(json['streak_end'].toString())
          : null,
    );
  }
}

/// Statistics for user's referral invitations
class ReferralStats {
  final int totalInvited;
  final int friendsNeededForNext;
  final bool isRewardActive;
  final String? username;
  final String? displayName;
  final String? referralCode;
  final String? referralLink;

  const ReferralStats({
    required this.totalInvited,
    required this.friendsNeededForNext,
    required this.isRewardActive,
    this.username,
    this.displayName,
    this.referralCode,
    this.referralLink,
  });
}

class GamifiedRewardService {
  GamifiedRewardService._();
  static final SupabaseClient _supabase = Supabase.instance.client;

  // Helper to determine if an error is due to undeployed backend schema
  static bool _isUndeployedSchemaError(dynamic error) {
    if (error is PostgrestException) {
      final code = error.code;
      final msg = error.message.toLowerCase();
      if (code == 'PGRST202' || code == 'PGRST205' || code == '42P01' || code == '42501' || msg.contains('schema cache') || msg.contains('row-level security')) {
        return true;
      }
    }
    final str = error.toString().toLowerCase();
    return str.contains('schema cache') || str.contains('pgrst202') || str.contains('pgrst205') || str.contains('42501');
  }

  // ------------------------------------------------------------
  // 1. APPLY REFERRAL CODE (Called on Signup / Profile Onboarding)
  // ------------------------------------------------------------
  static Future<Map<String, dynamic>> applyReferralCode(String code) async {
    final clean = code.trim().toLowerCase();
    if (clean.isEmpty) {
      return {'success': false, 'error': 'Referral code cannot be empty'};
    }

    try {
      final res = await _supabase.rpc('fn_apply_referral_code', params: {
        'p_referral_code': clean,
      });

      if (res is Map<String, dynamic>) {
        return res;
      }
      return {'success': true, 'data': res};
    } catch (e) {
      if (_isUndeployedSchemaError(e)) {
        logD('GamifiedRewardService.applyReferralCode: backend function not yet deployed.');
        return {'success': false, 'error': 'Referral rewards will be activated in the next server update.'};
      }
      logE('GamifiedRewardService.applyReferralCode error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  // ------------------------------------------------------------
  // 2. CHECK 7-DAY STREAK PROGRESS
  // ------------------------------------------------------------
  static Future<StreakProgress> checkStreakProgress() async {
    try {
      final res = await _supabase.rpc('fn_check_streak_progress');
      if (res is Map<String, dynamic>) {
        return StreakProgress.fromJson(res);
      }
      return const StreakProgress();
    } catch (e) {
      if (_isUndeployedSchemaError(e)) {
        logD('GamifiedRewardService.checkStreakProgress: backend function not yet deployed.');
        // Return default progress with user details if available
        final user = _supabase.auth.currentUser;
        final uname = user?.userMetadata?['username'] as String?;
        final dname = user?.userMetadata?['display_name'] as String? ?? user?.userMetadata?['full_name'] as String?;
        return StreakProgress(
          username: uname,
          displayName: dname,
          dayTasksCompleted: 0,
          dayTasksTarget: 7,
          weeklyDaysCompleted: 0,
          weeklyDaysTarget: 5,
          goalsCompleted: 0,
          goalsTarget: 1,
          isEligible: false,
          alreadyClaimed: false,
          claimedCount: 0,
          streakStart: DateTime.now().subtract(const Duration(days: 7)),
          streakEnd: DateTime.now(),
        );
      }
      logE('GamifiedRewardService.checkStreakProgress error: $e');
      return const StreakProgress();
    }
  }

  // ------------------------------------------------------------
  // 3. CLAIM 15-DAY PRO STREAK REWARD
  // ------------------------------------------------------------
  static Future<Map<String, dynamic>> claimStreakReward() async {
    try {
      final res = await _supabase.rpc('fn_claim_streak_reward');
      if (res is Map<String, dynamic>) {
        return res;
      }
      return {'success': true, 'data': res};
    } catch (e) {
      if (_isUndeployedSchemaError(e)) {
        logD('GamifiedRewardService.claimStreakReward: backend function not yet deployed.');
        return {
          'success': false,
          'error': 'Rewards system backend update pending. Please try again shortly.',
        };
      }
      logE('GamifiedRewardService.claimStreakReward error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  // ------------------------------------------------------------
  // 4. GET REFERRAL STATS & INFO
  // ------------------------------------------------------------
  static Future<ReferralStats> getReferralStats() async {
    // 1. Try RPC first
    try {
      final res = await _supabase.rpc('fn_get_referral_info');
      if (res is Map<String, dynamic> && res['success'] == true) {
        final code = (res['referral_code'] as String?) ?? (res['username'] as String?) ?? '';
        final link = code.isNotEmpty
            ? AppLinks.referralInviteUrl(code.toLowerCase())
            : (res['referral_link'] as String?);
        return ReferralStats(
          totalInvited: (res['total_referrals'] as num?)?.toInt() ?? 0,
          friendsNeededForNext: (res['friends_needed_for_next'] as num?)?.toInt() ?? 3,
          isRewardActive: res['is_reward_active'] as bool? ?? false,
          username: res['username'] as String?,
          displayName: res['display_name'] as String?,
          referralCode: code.isNotEmpty ? code : (res['referral_code'] as String?),
          referralLink: link,
        );
      }
    } catch (e) {
      if (!_isUndeployedSchemaError(e)) {
        logD('GamifiedRewardService.getReferralStats RPC error: $e');
      }
    }

    // 2. Fallback to direct query or local user context
    final user = _supabase.auth.currentUser;
    final userId = user?.id;
    final username = (user?.userMetadata?['username'] as String?) ??
        (user?.email?.split('@').first) ??
        '';
    final displayName = (user?.userMetadata?['display_name'] as String?) ??
        (user?.userMetadata?['full_name'] as String?) ??
        username;
    final referralCode = username.isNotEmpty ? username : (userId ?? '');
    final referralLink = referralCode.isNotEmpty ? AppLinks.referralInviteUrl(referralCode.toLowerCase()) : null;

    if (userId == null) {
      return ReferralStats(
        totalInvited: 0,
        friendsNeededForNext: 3,
        isRewardActive: false,
        username: username,
        displayName: displayName,
        referralCode: referralCode,
        referralLink: referralLink,
      );
    }

    // 1. Try fn_get_referral_info RPC first
    try {
      final rpcRes = await _supabase.rpc('fn_get_referral_info');
      if (rpcRes is Map) {
        final count = (rpcRes['total_referrals'] as num?)?.toInt() ?? 0;
        final friendsNeeded = (rpcRes['friends_needed_for_next'] as num?)?.toInt() ?? 3;
        final isRewardActive = ((rpcRes['rewards_unlocked_count'] as num?)?.toInt() ?? 0) > 0;
        final code = (rpcRes['referral_code'] as String?) ?? (rpcRes['username'] as String?) ?? referralCode;
        final link = code.isNotEmpty ? AppLinks.referralInviteUrl(code.toLowerCase()) : referralLink;
        return ReferralStats(
          totalInvited: count,
          friendsNeededForNext: friendsNeeded,
          isRewardActive: isRewardActive,
          username: (rpcRes['username'] as String?) ?? username,
          displayName: (rpcRes['display_name'] as String?) ?? displayName,
          referralCode: code,
          referralLink: link,
        );
      }
    } catch (_) {}

    // 2. Direct query on user_gamified_rewards (pro_type = 'Referral Reward')
    try {
      final rewardRow = await _supabase
          .from('user_gamified_rewards')
          .select('metadata')
          .eq('user_id', userId)
          .eq('pro_type', 'Referral Reward')
          .maybeSingle();

      if (rewardRow != null) {
        final meta = (rewardRow['metadata'] as Map<dynamic, dynamic>? ?? {}).cast<String, dynamic>();
        final count = (meta['total_referrals'] as num?)?.toInt() ?? 0;
        final friendsNeeded = (meta['friends_needed_for_next'] as num?)?.toInt() ?? 3;
        final isRewardActive = ((meta['rewards_unlocked_count'] as num?)?.toInt() ?? 0) > 0;
        final code = (meta['referral_code'] as String?) ?? (meta['username'] as String?) ?? referralCode;
        final link = code.isNotEmpty ? AppLinks.referralInviteUrl(code.toLowerCase()) : referralLink;
        return ReferralStats(
          totalInvited: count,
          friendsNeededForNext: friendsNeeded,
          isRewardActive: isRewardActive,
          username: (meta['username'] as String?) ?? username,
          displayName: (meta['display_name'] as String?) ?? displayName,
          referralCode: code,
          referralLink: link,
        );
      }
    } catch (e) {
      logD('GamifiedRewardService.getReferralStats query notice: $e');
    }

    return ReferralStats(
      totalInvited: 0,
      friendsNeededForNext: 3,
      isRewardActive: false,
      username: username,
      displayName: displayName,
      referralCode: referralCode,
      referralLink: referralLink,
    );
  }

  // ------------------------------------------------------------
  // 5. GET UNIFIED GAMIFIED REWARDS INFO (Referral + Streak)
  // ------------------------------------------------------------
  static Future<Map<String, dynamic>> getGamifiedRewardsInfo() async {
    try {
      final res = await _supabase.rpc('fn_get_gamified_rewards_info');
      if (res is Map<String, dynamic>) {
        return res;
      }
    } catch (e) {
      if (!_isUndeployedSchemaError(e)) {
        logD('GamifiedRewardService.getGamifiedRewardsInfo RPC error: $e');
      }
    }

    // Graceful fallback combining the two client queries
    final streak = await checkStreakProgress();
    final ref = await getReferralStats();
    return {
      'success': true,
      'user_id': _supabase.auth.currentUser?.id,
      'username': streak.username ?? ref.username,
      'display_name': streak.displayName ?? ref.displayName,
      'streak': streak,
      'referral': ref,
    };
  }

  // ------------------------------------------------------------
  // 6. GENERATE INVITE LINK & TEXT
  // ------------------------------------------------------------
  static String generateInviteLink(String username) {
    final cleanUser = username.trim().toLowerCase();
    return AppLinks.referralInviteUrl(cleanUser);
  }

  static String generateShareMessage(
    String username, {
    String? displayName,
  }) {
    final code = username.trim();
    final senderName =
        (displayName?.trim().isNotEmpty == true) ? displayName!.trim() : code;
    return AppLinks.referralInviteMessage(
      referralCode: code,
      senderName: senderName,
    );
  }
}

