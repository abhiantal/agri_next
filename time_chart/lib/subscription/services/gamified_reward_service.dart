// ============================================================
// FILE: lib/subscription/services/gamified_reward_service.dart
// PURPOSE: Complete service for gamified free subscription unlocks:
//          1. 7-Day AI-Verified Streak Consistency (15 Days Pro Free)
//          2. 3-Friend Referral Community Growth (30 Days Pro Free)
// ============================================================

import 'dart:convert';
import 'dart:math' as math;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/core/constants/app_links.dart';
import '../../widgets/logger.dart';

// ============================================================
// REFERRAL CODE GENERATOR
// ============================================================

/// Generates and validates random 6-character alphanumeric referral codes
/// consisting of uppercase capital letters (A-Z) and numbers (0-9).
/// Explicitly ensures the referral code is random and NOT derived from
/// the user's username or display name.
class ReferralCodeGenerator {
  ReferralCodeGenerator._();

  // Exclude easily confused characters like 'O' vs '0', 'I' vs '1' for premium readability
  static const String _letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  static const String _digits = '23456789';
  static const String _allChars = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  /// Validates whether a code is a random 6-character alphanumeric uppercase code
  /// containing both numbers and letters, and NOT the username or display name.
  static bool isValidCode(
    String? code, {
    String? username,
    String? displayName,
  }) {
    if (code == null) return false;
    final clean = code.trim().toUpperCase();
    if (clean.length != 6) return false;

    // Must NOT be username or display name
    if (username != null &&
        username.trim().isNotEmpty &&
        clean == username.trim().toUpperCase()) {
      return false;
    }
    if (displayName != null &&
        displayName.trim().isNotEmpty &&
        clean == displayName.trim().toUpperCase()) {
      return false;
    }

    // Must contain only uppercase alphanumeric characters
    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(clean)) return false;

    // Must have at least one capital letter AND at least one number
    final hasLetter = RegExp(r'[A-Z]').hasMatch(clean);
    final hasDigit = RegExp(r'[0-9]').hasMatch(clean);
    return hasLetter && hasDigit;
  }

  /// Generates a purely random 6-character code with capital letters and numbers (e.g. "K7M2X9")
  static String generateRandomCode() {
    final random = math.Random.secure();
    final chars = <String>[];
    // Guarantee at least 1 capital letter and 1 digit
    chars.add(_letters[random.nextInt(_letters.length)]);
    chars.add(_digits[random.nextInt(_digits.length)]);
    for (int i = 0; i < 4; i++) {
      chars.add(_allChars[random.nextInt(_allChars.length)]);
    }
    chars.shuffle(random);
    return chars.join();
  }

  /// Deterministically derives a 6-character random-styled uppercase alphanumeric code
  /// seeded by userId to guarantee consistent code generation even when offline.
  static String generateFromUserId(String userId) {
    if (userId.trim().isEmpty) return generateRandomCode();
    final bytes = utf8.encode(userId.trim());
    int seed = 0;
    for (final b in bytes) {
      seed = (seed * 31 + b) & 0x7FFFFFFF;
    }
    final random = math.Random(seed);
    final chars = <String>[];
    chars.add(_letters[random.nextInt(_letters.length)]);
    chars.add(_digits[random.nextInt(_digits.length)]);
    for (int i = 0; i < 4; i++) {
      chars.add(_allChars[random.nextInt(_allChars.length)]);
    }
    chars.shuffle(random);
    return chars.join();
  }
}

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
      weeklyDaysCompleted:
          (json['weekly_days_completed'] as num?)?.toInt() ?? 0,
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
  static SupabaseClient get _supabase => Supabase.instance.client;

  // Helper to determine if an error is due to undeployed backend schema
  static bool _isUndeployedSchemaError(dynamic error) {
    if (error is PostgrestException) {
      final code = error.code;
      final msg = error.message.toLowerCase();
      if (code == 'PGRST202' ||
          code == 'PGRST205' ||
          code == '42P01' ||
          code == '42501' ||
          msg.contains('schema cache') ||
          msg.contains('row-level security')) {
        return true;
      }
    }
    final str = error.toString().toLowerCase();
    return str.contains('schema cache') ||
        str.contains('pgrst202') ||
        str.contains('pgrst205') ||
        str.contains('42501');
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
      final res = await _supabase.rpc(
        'fn_apply_referral_code',
        params: {'p_referral_code': clean},
      );

      if (res is Map<String, dynamic>) {
        return res;
      }
      return {'success': true, 'data': res};
    } catch (e) {
      if (_isUndeployedSchemaError(e)) {
        logD(
          'GamifiedRewardService.applyReferralCode: backend function not yet deployed.',
        );
        return {
          'success': false,
          'error':
              'Referral rewards will be activated in the next server update.',
        };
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
        logD(
          'GamifiedRewardService.checkStreakProgress: backend function not yet deployed.',
        );
        // Return default progress with user details if available
        final user = _supabase.auth.currentUser;
        final uname = user?.userMetadata?['username'] as String?;
        final dname =
            user?.userMetadata?['display_name'] as String? ??
            user?.userMetadata?['full_name'] as String?;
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
        logD(
          'GamifiedRewardService.claimStreakReward: backend function not yet deployed.',
        );
        return {
          'success': false,
          'error':
              'Rewards system backend update pending. Please try again shortly.',
        };
      }
      logE('GamifiedRewardService.claimStreakReward error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  // ------------------------------------------------------------
  // 4. GET REFERRAL STATS & INFO
  // ------------------------------------------------------------

  /// Resolves or generates a persistent 6-character random uppercase alphanumeric referral code
  /// containing both letters and numbers, ensuring it is NOT the username or display name.
  static Future<String> resolveValidReferralCode(
    String? candidateCode, {
    String? userId,
    String? username,
    String? displayName,
  }) async {
    // 1. If candidate is already a valid 6-char random code (not username/display name), use it!
    if (ReferralCodeGenerator.isValidCode(
      candidateCode,
      username: username,
      displayName: displayName,
    )) {
      return candidateCode!.trim().toUpperCase();
    }

    // 2. Check local persistent storage for this user
    if (userId != null && userId.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final cached = prefs.getString('tc_referral_code_$userId');
        if (ReferralCodeGenerator.isValidCode(
          cached,
          username: username,
          displayName: displayName,
        )) {
          return cached!.trim().toUpperCase();
        }
      } catch (_) {}
    }

    // 3. Generate a fresh 6-character random uppercase alphanumeric code (e.g. 'K7M2X9')
    final newCode = (userId != null && userId.isNotEmpty)
        ? ReferralCodeGenerator.generateFromUserId(userId)
        : ReferralCodeGenerator.generateRandomCode();

    // 4. Save to local storage for fast persistent offline retrieval
    if (userId != null && userId.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('tc_referral_code_$userId', newCode);
      } catch (_) {}
    }

    return newCode;
  }

  static Future<ReferralStats> getReferralStats() async {
    final user = _supabase.auth.currentUser;
    final userId = user?.id;
    final username =
        (user?.userMetadata?['username'] as String?) ??
        (user?.email?.split('@').first) ??
        '';
    final displayName =
        (user?.userMetadata?['display_name'] as String?) ??
        (user?.userMetadata?['full_name'] as String?) ??
        username;

    // 1. Try RPC first
    try {
      final res = await _supabase.rpc('fn_get_referral_info');
      if (res is Map<String, dynamic> && res['success'] == true) {
        final rawCode = res['referral_code'] as String?;
        final code = await resolveValidReferralCode(
          rawCode,
          userId: userId,
          username: username,
          displayName: displayName,
        );
        final link = AppLinks.referralInviteUrl(code);
        return ReferralStats(
          totalInvited: (res['total_referrals'] as num?)?.toInt() ?? 0,
          friendsNeededForNext:
              (res['friends_needed_for_next'] as num?)?.toInt() ?? 3,
          isRewardActive: res['is_reward_active'] as bool? ?? false,
          username: res['username'] as String? ?? username,
          displayName: res['display_name'] as String? ?? displayName,
          referralCode: code,
          referralLink: link,
        );
      }
    } catch (e) {
      if (!_isUndeployedSchemaError(e)) {
        logD('GamifiedRewardService.getReferralStats RPC error: $e');
      }
    }

    // 2. Direct query on user_gamified_rewards (pro_type = 'Referral Reward')
    if (userId != null) {
      try {
        final rewardRow = await _supabase
            .from('user_gamified_rewards')
            .select('metadata')
            .eq('user_id', userId)
            .eq('pro_type', 'Referral Reward')
            .maybeSingle();

        if (rewardRow != null) {
          final meta = (rewardRow['metadata'] as Map<dynamic, dynamic>? ?? {})
              .cast<String, dynamic>();
          final count = (meta['total_referrals'] as num?)?.toInt() ?? 0;
          final friendsNeeded =
              (meta['friends_needed_for_next'] as num?)?.toInt() ?? 3;
          final isRewardActive =
              ((meta['rewards_unlocked_count'] as num?)?.toInt() ?? 0) > 0;
          final rawCode = meta['referral_code'] as String?;
          final code = await resolveValidReferralCode(
            rawCode,
            userId: userId,
            username: username,
            displayName: displayName,
          );
          final link = AppLinks.referralInviteUrl(code);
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
    }

    // 3. Fallback to local user context with guaranteed 6-char random code
    final code = await resolveValidReferralCode(
      null,
      userId: userId,
      username: username,
      displayName: displayName,
    );
    final link = AppLinks.referralInviteUrl(code);

    return ReferralStats(
      totalInvited: 0,
      friendsNeededForNext: 3,
      isRewardActive: false,
      username: username,
      displayName: displayName,
      referralCode: code,
      referralLink: link,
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
  static String generateInviteLink(String referralCode) {
    final cleanCode = referralCode.trim().toUpperCase();
    return AppLinks.referralInviteUrl(cleanCode);
  }

  static String generateShareMessage(
    String referralCode, {
    String? displayName,
  }) {
    final code = referralCode.trim().toUpperCase();
    final senderName = (displayName?.trim().isNotEmpty == true)
        ? displayName!.trim()
        : null;
    return AppLinks.referralInviteMessage(
      referralCode: code,
      senderName: senderName,
    );
  }
}
