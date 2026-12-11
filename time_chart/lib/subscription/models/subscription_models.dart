// ============================================================
// FILE: lib/subscription/models/subscription_models.dart
// PURPOSE: Central models for subscription tiers, sachet passes,
//          billing cycles, Razorpay pricing, entitlements, and transactions.
// ============================================================

import 'package:flutter/material.dart';

/// Billing Cycle for recurring plans
enum BillingCycle {
  monthly,
  annual;

  String get displayName =>
      this == BillingCycle.annual ? 'Annual (Best Value)' : 'Monthly';
  String get code => this == BillingCycle.annual ? 'annual' : 'monthly';
}

/// Subscription Tiers
enum SubscriptionTier {
  free,
  pro,
  ultimate,
  creatorVip;

  static SubscriptionTier fromString(String? value) {
    if (value == null) return SubscriptionTier.free;
    switch (value.trim().toLowerCase()) {
      case 'pro':
        return SubscriptionTier.pro;
      case 'ultimate':
      case 'elite':
        return SubscriptionTier.ultimate;
      case 'creator_vip':
      case 'creatorvip':
      case 'vip':
        return SubscriptionTier.creatorVip;
      default:
        return SubscriptionTier.free;
    }
  }

  String get dbValue {
    switch (this) {
      case SubscriptionTier.pro:
        return 'pro';
      case SubscriptionTier.ultimate:
        return 'ultimate';
      case SubscriptionTier.creatorVip:
        return 'creator_vip';
      case SubscriptionTier.free:
        return 'free';
    }
  }

  String get displayName {
    switch (this) {
      case SubscriptionTier.free:
        return 'Free Starter';
      case SubscriptionTier.pro:
        return 'Pro Achiever';
      case SubscriptionTier.ultimate:
        return 'Ultimate Elite';
      case SubscriptionTier.creatorVip:
        return 'Creator & Mentor VIP';
    }
  }

  String get badgeName {
    switch (this) {
      case SubscriptionTier.free:
        return 'Standard';
      case SubscriptionTier.pro:
        return 'Pro Bronze';
      case SubscriptionTier.ultimate:
        return 'Elite Gold Crown';
      case SubscriptionTier.creatorVip:
        return 'Verified Gold';
    }
  }

  Color get badgeColor {
    switch (this) {
      case SubscriptionTier.free:
        return const Color(0xFF94A3B8);
      case SubscriptionTier.pro:
        return const Color(0xFFCD7F32); // Bronze
      case SubscriptionTier.ultimate:
        return const Color(0xFFFFD700); // Gold
      case SubscriptionTier.creatorVip:
        return const Color(0xFF10B981); // Emerald / Verified
    }
  }
}

/// Sachet Passes (Low-budget bite-sized unlocks)
enum SachetPassType {
  crunch24h,
  sprint7d,
  squad;

  /// Backward-compatibility alias
  static const SachetPassType studySquad = squad;

  String get id {
    switch (this) {
      case SachetPassType.crunch24h:
        return 'pass_24h';
      case SachetPassType.sprint7d:
        return 'pass_7d';
      case SachetPassType.squad:
        return 'study_squad';
    }
  }

  String get displayName {
    switch (this) {
      case SachetPassType.crunch24h:
        return '24-Hour Crunch Pass';
      case SachetPassType.sprint7d:
        return '7-Day Sprint Pass';
      case SachetPassType.squad:
        return 'Squad (4 Accounts)';
    }
  }

  int get priceINR {
    switch (this) {
      case SachetPassType.crunch24h:
        return 9;
      case SachetPassType.sprint7d:
        return 19;
      case SachetPassType.squad:
        return 299;
    }
  }

  Duration get duration {
    switch (this) {
      case SachetPassType.crunch24h:
        return const Duration(hours: 24);
      case SachetPassType.sprint7d:
        return const Duration(days: 7);
      case SachetPassType.squad:
        return const Duration(days: 30);
    }
  }
}

/// Sponsored Post & Advertisement Boost Packages
enum BoostPackage {
  basicBoost3d,
  weeklyBoost7d,
  superBoost15d;

  String get id {
    switch (this) {
      case BoostPackage.basicBoost3d:
        return 'boost_basic_3d';
      case BoostPackage.weeklyBoost7d:
        return 'boost_weekly_7d';
      case BoostPackage.superBoost15d:
        return 'boost_super_15d';
    }
  }

  String get title {
    switch (this) {
      case BoostPackage.basicBoost3d:
        return 'Basic Boost';
      case BoostPackage.weeklyBoost7d:
        return 'Weekly Boost';
      case BoostPackage.superBoost15d:
        return 'Super Boost';
    }
  }

  int get priceINR {
    switch (this) {
      case BoostPackage.basicBoost3d:
        return 29;
      case BoostPackage.weeklyBoost7d:
        return 59;
      case BoostPackage.superBoost15d:
        return 99;
    }
  }

  Duration get duration {
    switch (this) {
      case BoostPackage.basicBoost3d:
        return const Duration(days: 3);
      case BoostPackage.weeklyBoost7d:
        return const Duration(days: 7);
      case BoostPackage.superBoost15d:
        return const Duration(days: 15);
    }
  }

  List<String> get perks {
    switch (this) {
      case BoostPackage.basicBoost3d:
        return [
          'Sponsored badge on post card',
          'Algorithmic feed boost in matching tags',
        ];
      case BoostPackage.weeklyBoost7d:
        return [
          'Sponsored badge + Highlighted border outline',
          'Priority insertion in Social Feed and Discover',
        ];
      case BoostPackage.superBoost15d:
        return [
          'Pinned spotlight at top of feed for 48 hours',
          'Custom CTA button (View Profile / External Link)',
          'Real-time impressions & engagement analytics',
        ];
    }
  }
}

/// Centralized Unique Plan IDs & Plan Types
class AppPlanIds {
  static const String free = 'free';
  static const String crunchPass = 'pass_24h';
  static const String sprintPass = 'pass_7d';
  static const String pro = 'pro';
  static const String ultimate = 'ultimate';
  static const String vip = 'creator_vip';
  static const String squad = 'study_squad';

  /// Resolves the plan_type for database transaction recording
  static String resolvePlanType(String planId) {
    final id = planId.toLowerCase().trim();
    if (id == crunchPass ||
        id == sprintPass ||
        id == 'crunch_pass' ||
        id == 'sprint_pass' ||
        id.startsWith('pass_')) {
      return 'pass';
    }
    if (id == squad || id == 'squad') {
      return 'study_squad';
    }
    if (id.startsWith('boost_')) {
      return 'boost';
    }
    return 'subscription';
  }
}

/// Plan Item for UI Presentation & Razorpay Checkout
class PlanCardData {
  final String id;
  final String title;
  final String badgeText;
  final int monthlyPriceINR;
  final int? annualPriceINR;
  final String periodText;
  final String description;
  final List<String> features;
  final List<Color> gradientColors;
  final Color accentColor;
  final IconData icon;
  final bool isPopular;
  final bool isVip;
  final bool isPass;
  final Duration? passDuration;

  const PlanCardData({
    required this.id,
    required this.title,
    required this.badgeText,
    required this.monthlyPriceINR,
    this.annualPriceINR,
    required this.periodText,
    required this.description,
    required this.features,
    required this.gradientColors,
    required this.accentColor,
    required this.icon,
    this.isPopular = false,
    this.isVip = false,
    this.isPass = false,
    this.passDuration,
  });

  /// Price in INR according to selected billing cycle
  int priceInINR(BillingCycle cycle) {
    if (cycle == BillingCycle.annual && annualPriceINR != null) {
      return annualPriceINR!;
    }
    return monthlyPriceINR;
  }

  /// Price in Paise for Razorpay SDK (1 INR = 100 paise)
  int priceInPaise(BillingCycle cycle) => priceInINR(cycle) * 100;

  /// Dynamic Price Display String
  String displayPrice(BillingCycle cycle) {
    final price = priceInINR(cycle);
    return '₹$price';
  }

  /// Dynamic Period Display String
  String displayPeriod(BillingCycle cycle) {
    if (isPass) return periodText;
    if (cycle == BillingCycle.annual && annualPriceINR != null) {
      if (id == 'study_squad') return 'per year (4 Accounts)';
      return 'per year';
    }
    return periodText;
  }

  /// Backward-compatible price text getter
  String get priceText => '₹$monthlyPriceINR';

  /// Calculate Annual Savings Percentage
  int? get annualSavingsPercent {
    if (annualPriceINR == null || monthlyPriceINR == 0) return null;
    final int annualEquivalent = monthlyPriceINR * 12;
    final int diff = annualEquivalent - annualPriceINR!;
    return ((diff / annualEquivalent) * 100).round();
  }

  static PlanCardData? getById(String id) {
    final cleanId = id.trim().toLowerCase();
    final normalized = switch (cleanId) {
      'crunch_pass' || 'pass_24h' || 'crunch' => AppPlanIds.crunchPass,
      'sprint_pass' || 'pass_7d' || 'sprint' => AppPlanIds.sprintPass,
      'pro_achiever' || 'achiever' || 'pro' => AppPlanIds.pro,
      'ultimate_elite' || 'elite' || 'ultimate' => AppPlanIds.ultimate,
      'vip' || 'creator_vip' || 'creator' => AppPlanIds.vip,
      'squad' || 'study_squad' || 'family_pack' || 'family' => AppPlanIds.squad,
      _ => cleanId,
    };
    try {
      return getAllPlans().firstWhere((p) => p.id == normalized);
    } catch (_) {
      return null;
    }
  }

  static List<PlanCardData> getAllPlans() {
    return const [
      // 1. Free Starter
      PlanCardData(
        id: 'free',
        title: 'Free Starter',
        badgeText: 'FREE FOREVER',
        monthlyPriceINR: 0,
        periodText: 'forever',
        description:
            'Essential habit and task tracking for everyday productivity.',
        gradientColors: [Color(0xFF2A2D3A), Color(0xFF1E212D)],
        accentColor: Color(0xFF94A3B8),
        icon: Icons.shield_outlined,
        features: [
          '10 Day Tasks per week',
          'Personal Diary: Up to 15 entries / mo (2 photos, 2 links, AI Insights, 5 AI questions)',
          '1 Active Challenge / Duel (1-on-1)',
          '2 Mentor / Mentee Connections',
          'Create up to 2 Group Chats',
          '1 Active Weekly Task & Long Goal',
          '1 Bucket List item',
          'Basic Leaderboard (Own rank only)',
          '1-on-1 Direct Chat',
          '10,000 Nova AI Tokens/day (Diary AI insights, questions & task captions)',
          '2 Social Posts per day',
        ],
      ),

      // 2. 24-Hr Crunch Pass
      PlanCardData(
        id: 'pass_24h',
        title: 'Crunch Pass',
        badgeText: 'EXAM & DEADLINE SPECIAL',
        monthlyPriceINR: 9,
        periodText: '24 hours',
        isPass: true,
        passDuration: Duration(hours: 24),
        description:
            'Instant Pro unlock for deadline sprints without recurring auto-debit.',
        gradientColors: [Color(0xFFB45309), Color(0xFF78350F)],
        accentColor: Color(0xFFFBBF24),
        icon: Icons.bolt_rounded,
        features: [
          'Full Pro Access for 24 Hours',
          'Unlimited Day Tasks',
          'Personal Diary: Full Access + AI Insights (4 media with video/audio, 5 links, 7 AI questions)',
          'Full Main & Detail Analytics',
          'Group Chats & Community Access',
          'Zero recurring auto-debit risk',
        ],
      ),

      // 3. 7-Day Sprint Pass
      PlanCardData(
        id: 'pass_7d',
        title: 'Sprint Pass',
        badgeText: 'WEEKLY SPRINT',
        monthlyPriceINR: 19,
        periodText: '7 days',
        isPass: true,
        passDuration: Duration(days: 7),
        description:
            '1 full week of Pro power for test runs and high-focus weeks.',
        gradientColors: [Color(0xFF0F766E), Color(0xFF115E59)],
        accentColor: Color(0xFF2DD4BF),
        icon: Icons.timer_outlined,
        features: [
          'Full Pro Access for 7 Days',
          'Unlimited Day Tasks',
          'Personal Diary: Full Access + AI Insights (4 media with video/audio, 5 links, 7 AI questions)',
          '3 Weekly Tasks & 2 Goals',
          'Join & Create 1 Community (50 members)',
          'One-time UPI payment',
        ],
      ),

      // 4. Pro Achiever (Most Popular)
      PlanCardData(
        id: 'pro',
        title: 'Pro Achiever',
        badgeText: 'MOST POPULAR',
        monthlyPriceINR: 49,
        annualPriceINR: 399,
        periodText: 'per month',
        description:
            'The ultimate daily companion for ambitious students and habit builders.',
        gradientColors: [Color(0xFF6366F1), Color(0xFF4338CA)],
        accentColor: Color(0xFF818CF8),
        icon: Icons.workspace_premium_rounded,
        isPopular: true,
        features: [
          'Unlimited Day Tasks',
          '3 Weekly Tasks, 2 Goals, 3 Buckets',
          'Personal Diary: Full Access + AI Insights (4 media with video/audio, 5 links, 7 AI questions)',
          'Up to 3 Active Challenges (2 members/event)',
          'Full Main & Detail Analytics Dashboard',
          '1 Community (Up to 50 members)',
          'Create up to 5 Group Chats',
          '50,000 Nova AI Tokens/day (Auto diary insights, questions & breakdown)',
          'Up to 5 Mentors / Mentees',
          '🥉 Pro Bronze Profile Badge',
        ],
      ),

      // 5. Ultimate Elite
      PlanCardData(
        id: 'ultimate',
        title: 'Ultimate Elite',
        badgeText: 'BEST VALUE & UNLIMITED',
        monthlyPriceINR: 99,
        annualPriceINR: 799,
        periodText: 'per month',
        description:
            'Completely unrestricted power for habit masters, leaders, and power users.',
        gradientColors: [Color(0xFFD97706), Color(0xFF92400E)],
        accentColor: Color(0xFFFBBF24),
        icon: Icons.stars_rounded,
        isVip: true,
        features: [
          'Truly Unlimited Day, Week & Goal Tasks',
          'Unlimited Bucket List',
          'Personal Diary: Full Access + Voice + AI Insights (4 media, unlimited links, 8 AI questions)',
          '2 Communities (Up to 100 members each)',
          'Up to 5 members / event (Unlimited challenges)',
          'Leaderboard: Full global ranks + Expandable cards',
          '150,000 Nova AI Tokens/day (Deep reasoning audits & vision verification)',
          'Up to 10 Mentor & Mentee Connections',
          'Create up to 15 Group Chats',
          '👑 Elite Gold Crown Profile Badge',
        ],
      ),

      // 6. Creator & Mentor VIP
      PlanCardData(
        id: 'creator_vip',
        title: 'Creator & Mentor VIP',
        badgeText: 'FOR INFLUENCERS & MENTORS',
        monthlyPriceINR: 199,
        annualPriceINR: 1599,
        periodText: 'per month',
        description:
            'For educators, coaches, and creators building large thriving communities.',
        gradientColors: [Color(0xFF047857), Color(0xFF064E3B)],
        accentColor: Color(0xFF6EE7B7),
        icon: Icons.verified_rounded,
        isVip: true,
        features: [
          'All Ultimate Plan Features Included',
          'Personal Diary: Full Access + Voice + AI Insights (4 media, unlimited links, 8 AI questions)',
          '3 Communities (Up to 500 members each)',
          'Host Tournaments (Up to 5 members/event)',
          'Unlimited Mentee Connections + Profile Card',
          'Unlimited Group Chats Creation',
          'Leaderboard: Expandable cards + Reward cards shown',
          '500,000 Nova AI Tokens/day (Mentee progress analysis & challenge generation)',
          '1 Free Pinned Social Post every week',
          '🌟 Verified Gold Checkmark on Profile',
        ],
      ),

      // 7. Squad Pack
      PlanCardData(
        id: 'study_squad',
        title: 'Squad',
        badgeText: 'FAMILY & FRIENDS PACK',
        monthlyPriceINR: 299,
        annualPriceINR: 2399,
        periodText: 'per month (4 Accounts)',
        description:
            'Share Ultimate features with 4 friends or family members (~₹75/user).',
        gradientColors: [Color(0xFF7C3AED), Color(0xFF5B21B6)],
        accentColor: Color(0xFFC4B5FD),
        icon: Icons.groups_rounded,
        features: [
          '4 Individual Accounts get Full Ultimate Access',
          'Shared Squad Leaderboard & Progress Sync',
          'Joint Habit & Goal Milestones',
          'Ideal for friend circles, study batches, & family',
        ],
      ),
    ];
  }
}

/// Payment Transaction Record (Synced with database & Razorpay)
class PaymentTransactionRecord {
  final String id;
  final String userId;
  final String? ownName;
  final String planId;
  final String planType;
  final String billingCycle;
  final int amountINR;
  final String razorpayOrderId;
  final String? razorpayPaymentId;
  final String? razorpaySignature;
  final String status; // 'created', 'success', 'failed'
  final Map<String, dynamic> metadata;
  final List<Map<String, dynamic>> squadMembers;
  final DateTime createdAt;

  const PaymentTransactionRecord({
    required this.id,
    required this.userId,
    this.ownName,
    required this.planId,
    this.planType = 'subscription',
    required this.billingCycle,
    required this.amountINR,
    required this.razorpayOrderId,
    this.razorpayPaymentId,
    this.razorpaySignature,
    required this.status,
    this.metadata = const {},
    this.squadMembers = const [],
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    if (ownName != null) 'own_name': ownName,
    'plan_id': planId,
    'plan_type': planType,
    'billing_cycle': billingCycle,
    'amount_inr': amountINR,
    'razorpay_order_id': razorpayOrderId,
    'razorpay_payment_id': razorpayPaymentId,
    'razorpay_signature': razorpaySignature,
    'status': status,
    'metadata': metadata,
    'squad_members': squadMembers,
    'created_at': createdAt.toIso8601String(),
  };

  factory PaymentTransactionRecord.fromJson(Map<String, dynamic> json) =>
      PaymentTransactionRecord(
        id: json['id'] as String? ?? '',
        userId: json['user_id'] as String? ?? '',
        ownName: json['own_name'] as String?,
        planId: json['plan_id'] as String? ?? '',
        planType: json['plan_type'] as String? ?? 'subscription',
        billingCycle: json['billing_cycle'] as String? ?? 'monthly',
        amountINR: (json['amount_inr'] as num?)?.toInt() ?? 0,
        razorpayOrderId: json['razorpay_order_id'] as String? ?? '',
        razorpayPaymentId: json['razorpay_payment_id'] as String?,
        razorpaySignature: json['razorpay_signature'] as String?,
        status: json['status'] as String? ?? 'created',
        metadata: json['metadata'] is Map
            ? Map<String, dynamic>.from(json['metadata'] as Map)
            : const {},
        squadMembers: json['squad_members'] is List
            ? (json['squad_members'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
            : const [],
        createdAt:
            DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.now(),
      );
}

/// User Entitlements Evaluation Model
class UserEntitlements {
  final SubscriptionTier tier;
  final DateTime? expiresAt;
  final bool isPassActive;

  const UserEntitlements({
    required this.tier,
    this.expiresAt,
    this.isPassActive = false,
  });

  factory UserEntitlements.fromProfile({
    required String? tierString,
    String? expiresAtIso,
    DateTime? expiresAt,
  }) {
    final parsedTier = SubscriptionTier.fromString(tierString);
    DateTime? exp = expiresAt;
    if (exp == null && expiresAtIso != null && expiresAtIso.isNotEmpty) {
      exp = DateTime.tryParse(expiresAtIso);
    }

    final now = DateTime.now();
    // 🛡️ Security: Paid tiers MUST have a valid expiration timestamp in the future.
    // Expired or missing expiry timestamps automatically degrade to Free Starter.
    final bool active = parsedTier == SubscriptionTier.free
        ? true
        : (exp != null && exp.isAfter(now));

    return UserEntitlements(
      tier: active ? parsedTier : SubscriptionTier.free,
      expiresAt: exp,
      isPassActive: active && parsedTier != SubscriptionTier.free,
    );
  }

  // Tier checks
  bool get isFree => tier == SubscriptionTier.free;

  bool get isProOrHigher =>
      tier == SubscriptionTier.pro ||
      tier == SubscriptionTier.ultimate ||
      tier == SubscriptionTier.creatorVip;

  bool get isUltimateOrHigher =>
      tier == SubscriptionTier.ultimate || tier == SubscriptionTier.creatorVip;

  bool get isCreatorVip => tier == SubscriptionTier.creatorVip;

  /// Expiry Remaining text helper (e.g. "23 hrs left", "6 days left", "Active until 24 Oct")
  String get remainingTimeText {
    if (tier == SubscriptionTier.free) return 'Free Forever';
    if (expiresAt == null) return 'Lifetime / Active';

    final now = DateTime.now();
    final diff = expiresAt!.difference(now);

    if (diff.isNegative) return 'Expired';
    if (diff.inHours < 24) {
      return '${diff.inHours}h ${diff.inMinutes.remainder(60)}m left';
    }
    if (diff.inDays < 30) {
      return '${diff.inDays} days left';
    }
    return 'Active until ${expiresAt!.day}/${expiresAt!.month}/${expiresAt!.year}';
  }

  // 1. Day Tasks: 10/wk on Free, Unlimited on Pro+
  int get maxDayTasksPerWeek => isProOrHigher ? 999999 : 10;

  // 2. Weekly Tasks: 1 (Free) vs 3 (Pro) vs Unlimited (Ultimate+)
  int get maxWeeklyTasks =>
      isUltimateOrHigher ? 999999 : (isProOrHigher ? 3 : 1);

  // 3. Long Goals: 1 (Free) vs 2 (Pro) vs Unlimited (Ultimate+)
  int get maxLongGoals => isUltimateOrHigher ? 999999 : (isProOrHigher ? 2 : 1);

  // 4. Bucket List: 1 (Free) vs 3 (Pro) vs Unlimited (Ultimate+)
  int get maxBuckets => isUltimateOrHigher ? 999999 : (isProOrHigher ? 3 : 1);

  // 5. Personal Diary Limits & Capabilities
  // - Free: 15 entries/mo, 2 images/entry (no video/audio), 2 item links, AI insights included, up to 5 AI questions
  // - Pro: Unlimited entries, 4 media/entry (video & audio), 5 item links, AI insights included, up to 7 AI questions
  // - Ultimate / VIP: Unlimited entries, 4 media/entry (video & audio), unlimited item links, AI insights included, up to 8 AI questions
  bool get hasDiaryAccess => true;
  bool get hasUnlimitedDiaryAccess => isProOrHigher;
  int get maxDiaryEntriesPerMonth => isProOrHigher ? 999999 : 15;
  bool get hasDiaryMediaAccess => true;
  int get maxDiaryMediaPerEntry => isProOrHigher ? 4 : 2;
  bool get canDiaryAttachVideoAndAudio => isProOrHigher;
  int get maxDiaryLinkedItems =>
      isUltimateOrHigher ? 999999 : (isProOrHigher ? 5 : 2);
  bool get hasDiaryVoiceOrAi => true;
  bool get hasDiaryAiInsights => true;
  int get maxDiaryAiQuestions =>
      isUltimateOrHigher ? 8 : (isProOrHigher ? 7 : 5);
  bool get canUseAiDiaryQuestions => true;

  // 6. Dashboard Analytics: Overview only on Free, Full on Pro+
  bool get hasDashboardDetailAccess => isProOrHigher;

  // 7. Competitions / Challenges:
  // Free: 2 active member (MyCompetitionDataScreen ❌, CompetitionDetailScreen ❌)
  // Pro: Up to 3 active member (MyCompetitionDataScreen ❌, CompetitionDetailScreen ✅)
  // Ultimate: Up to 5 active member (MyCompetitionDataScreen ❌, CompetitionDetailScreen ✅)
  // Creator VIP: Up to 5 active member (MyCompetitionDataScreen ✅, CompetitionDetailScreen ✅)
  int get maxActiveCompetitions {
    switch (tier) {
      case SubscriptionTier.creatorVip:
      case SubscriptionTier.ultimate:
        return 999999;
      case SubscriptionTier.pro:
        return 3;
      case SubscriptionTier.free:
        return 1;
    }
  }

  int get maxCompetitionMembers {
    switch (tier) {
      case SubscriptionTier.creatorVip:
      case SubscriptionTier.ultimate:
        return 5;
      case SubscriptionTier.pro:
        return 3;
      case SubscriptionTier.free:
        return 2;
    }
  }

  bool get hasCompetitionDetailAccess => isProOrHigher;
  bool get hasMyCompetitionDataAccess => isCreatorVip;

  // 8. Leaderboard:
  bool get canExpandLeaderboardCard => isUltimateOrHigher;
  bool get canSeeLeaderboardRewards => isCreatorVip;

  // 9. Mentorship:
  // Free: 2 connections, Overview screens (Dashboard, Today, Streaks), 30 days max
  // Pro: 5 connections, All 10 screens, 6 Months & Always duration
  // Ultimate: 10 connections, Granular Permission Customization
  // Creator VIP: Unlimited mentees, Send Encouragement / Boosts, Mentor Profile Card
  int get maxMentors {
    switch (tier) {
      case SubscriptionTier.creatorVip:
        return 999999;
      case SubscriptionTier.ultimate:
        return 10;
      case SubscriptionTier.pro:
        return 5;
      case SubscriptionTier.free:
        return 2;
    }
  }

  bool get hasMentorshipDetailScreens => isProOrHigher;
  bool get hasPermanentMentorshipDuration => isProOrHigher;
  bool get canCustomizeMentorshipPermissions => isUltimateOrHigher;
  bool get canSendMentorshipEncouragement => isCreatorVip;
  bool get hasMentorProfileCard => isCreatorVip;

  // 10. Social Posts: 2/day (Free), 5/day (Pro), Unlimited (Ultimate+) + 1 Free Pinned Post/week for VIP
  int get maxPostsPerDay =>
      isUltimateOrHigher ? 999999 : (isProOrHigher ? 5 : 2);
  bool get canPinSocialPost => isCreatorVip;
  int get freePinnedPostsPerWeek => isCreatorVip ? 1 : 0;

  // 10b. Chat & Messaging: Group creation limits: Free: 2, Pro: 5, Ultimate: 15, VIP: Unlimited
  bool get canCreateGroupChat => true;
  int get maxGroupsCanCreate {
    switch (tier) {
      case SubscriptionTier.creatorVip:
        return 999999;
      case SubscriptionTier.ultimate:
        return 15;
      case SubscriptionTier.pro:
        return 5;
      case SubscriptionTier.free:
        return 2;
    }
  }

  // 11. Community Creation: 0 (Free), 1 (Pro), 2 (Ultimate), 3 (VIP)
  int get maxCommunitiesCanCreate {
    switch (tier) {
      case SubscriptionTier.creatorVip:
        return 3;
      case SubscriptionTier.ultimate:
        return 2;
      case SubscriptionTier.pro:
        return 1;
      case SubscriptionTier.free:
        return 0;
    }
  }

  int get communityMemberLimit {
    switch (tier) {
      case SubscriptionTier.creatorVip:
        return 500;
      case SubscriptionTier.ultimate:
        return 100;
      case SubscriptionTier.pro:
        return 50;
      case SubscriptionTier.free:
        return 0;
    }
  }

  // 12. Nova AI Token Quota / day
  int get dailyAITokenQuota {
    switch (tier) {
      case SubscriptionTier.creatorVip:
        return 500000;
      case SubscriptionTier.ultimate:
        return 150000;
      case SubscriptionTier.pro:
        return 50000;
      case SubscriptionTier.free:
        return 10000;
    }
  }

  // 12b. Nova AI Tier Capabilities
  String get novaAiCapabilityDescription {
    switch (tier) {
      case SubscriptionTier.creatorVip:
        return 'Mentee progress analysis & challenge generation';
      case SubscriptionTier.ultimate:
        return 'Deep reasoning audits & vision verification';
      case SubscriptionTier.pro:
        return 'Auto diary insights, questions & breakdown';
      case SubscriptionTier.free:
        return 'Diary AI insights, questions & task captions';
    }
  }

  bool get canUseAiAutoDiaryQuestionsAndBreakdown => true;
  bool get canUseAiDeepReasoningAndVision => isUltimateOrHigher;
  bool get canUseAiMenteeAnalysisAndChallenges => isCreatorVip;

  // 13. Academic StudyBook & Everyday Notes:
  // - Free: 1 active subject (full syllabus), 15 everyday notes, blank/ruled canvas, standard PDF export
  // - Pro: 5 active subjects, unlimited everyday notes, all canvas paper templates & placed images, HD multi-page watermark-free PDF export
  // - Ultimate / VIP: Unlimited subjects & notes, Dark Lab canvas, vector-scale PDF export & cloud backup
  int get maxStudySubjects {
    switch (tier) {
      case SubscriptionTier.creatorVip:
      case SubscriptionTier.ultimate:
        return 999999;
      case SubscriptionTier.pro:
        return 5;
      case SubscriptionTier.free:
        return 1;
    }
  }

  int get maxEverydayNotes => isProOrHigher ? 999999 : 15;
  bool get canUsePremiumCanvasTemplates => isProOrHigher;
  bool get canExportWatermarkFreePdf => isProOrHigher;

  // 14. TimePromo: Pomodoro Focus & Timekeeper Smart Alarms:
  // - Free: Standard 25/5 interval, 2 active alarms, basic math challenge
  // - Pro: Custom intervals (10-120 min), 6 focus soundscapes, up to 10 alarms, shake challenge
  // - Ultimate / VIP: Unlimited alarms & sessions, all 16 spatial 8D soundscapes, QR/Barcode scan & step counter challenges
  int get maxActiveAlarms {
    switch (tier) {
      case SubscriptionTier.creatorVip:
      case SubscriptionTier.ultimate:
        return 999999;
      case SubscriptionTier.pro:
        return 10;
      case SubscriptionTier.free:
        return 2;
    }
  }

  bool get canUseCustomPomodoroIntervals => isProOrHigher;
  bool get canUseCustomSoundscapes => isProOrHigher;
  bool get canUseAllSpatialSoundscapes => isUltimateOrHigher;
  bool get canUseShakeChallenge => isProOrHigher;
  bool get canUseQrAndStepChallenges => isUltimateOrHigher;
}

/// Gamified / Free Unlocks Model (Section 3 of Subscription Specs)
class GamifiedRewardInfo {
  final String id;
  final String title;
  final String requirement;
  final String reward;
  final String durationText;
  final IconData icon;
  final Color accentColor;

  const GamifiedRewardInfo({
    required this.id,
    required this.title,
    required this.requirement,
    required this.reward,
    required this.durationText,
    required this.icon,
    required this.accentColor,
  });

  static List<GamifiedRewardInfo> getAllRewards() => const [
    GamifiedRewardInfo(
      id: 'streak_7d',
      title: '7-Day Streak Reward',
      requirement:
          'Complete 7 AI-verified daily tasks, 5 scheduled weekly days & 1 goal checklist with AI verification',
      reward: '15 Days of Pro Free',
      durationText: '15 Days Validity',
      icon: Icons.local_fire_department_rounded,
      accentColor: Color(0xFFF97316),
    ),
    GamifiedRewardInfo(
      id: 'referral_3friends',
      title: 'Referral Reward',
      requirement: 'Invite 3 friends who join Time Chart',
      reward: '1 Month of Pro Free',
      durationText: '30 Days Validity',
      icon: Icons.card_giftcard_rounded,
      accentColor: Color(0xFF10B981),
    ),
  ];
}
