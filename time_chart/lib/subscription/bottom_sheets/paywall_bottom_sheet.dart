// ============================================================
// FILE: lib/subscription/widgets/paywall_bottom_sheet.dart
// PURPOSE: Contextual, ultra-premium tiered frosted glass paywall bottom sheet.
//          Intelligently adapts to user's current subscription tier:
//          • Free User  -> Targets PRO Achiever (₹49/mo or ₹399/yr) + Sachet Passes (₹9/₹19) + Gamified Streak
//          • Pro User   -> Targets ULTIMATE Elite (₹99/mo or ₹799/yr)
//          • Ultimate   -> Targets CREATOR & MENTOR VIP (₹199/mo or ₹1,599/yr)
//          • VIP User   -> Targets SQUAD Pack (₹299/mo) or Renewal
//          Features billing cycle toggle (Monthly vs Annual ~33% off),
//          feature comparison bullet points, and direct Razorpay checkout.
// ============================================================

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../models/subscription_models.dart';
import '../services/subscription_service.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/logger.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import '../screens/subscription_plan_screen.dart';
import '../screens/gamified_rewards_plan_screen.dart';
import '../../widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class PaywallBottomSheet extends StatefulWidget {
  final String featureName;
  final String description;
  final String currentTier;
  final ValueChanged<String>? onPlanSelected;

  const PaywallBottomSheet({
    super.key,
    required this.featureName,
    required this.description,
    this.currentTier = 'free',
    this.onPlanSelected,
  });

  /// Static helper to display the Paywall Bottom Sheet
  static Future<String?> show(
    BuildContext context, {
    required String featureName,
    required String description,
    String currentTier = 'free',
    ValueChanged<String>? onPlanSelected,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.40),
      builder: (ctx) {
        return PaywallBottomSheet(
          featureName: featureName,
          description: description,
          currentTier: currentTier,
          onPlanSelected: onPlanSelected,
        );
      },
    );
  }

  @override
  State<PaywallBottomSheet> createState() => _PaywallBottomSheetState();
}

class _PaywallBottomSheetState extends State<PaywallBottomSheet> {
  bool _isPurchasing = false;
  BillingCycle _selectedCycle = BillingCycle.monthly;

  @override
  void initState() {
    super.initState();
  }

  /// Resolves the actual user's current subscription tier, inspecting active profile & expiry
  SubscriptionTier _resolveUserTier() {
    try {
      final profile =
          context.read<ProfileProvider>().currentProfile ??
          context.read<ProfileProvider>().myProfile;
      if (profile != null) {
        final tierString = profile.subscriptionTier;
        final expiresAt = profile.subscriptionExpiresAt;
        final ent = UserEntitlements.fromProfile(
          tierString: tierString,
          expiresAt: expiresAt,
        );
        return ent.tier;
      }
    } catch (_) {}

    return SubscriptionTier.fromString(widget.currentTier);
  }

  /// Resolves the next progressive target tier based on current tier:
  /// Free -> Pro -> Ultimate -> VIP
  SubscriptionTier _resolveTargetTier(SubscriptionTier current) {
    switch (current) {
      case SubscriptionTier.free:
        return SubscriptionTier.pro;
      case SubscriptionTier.pro:
        return SubscriptionTier.ultimate;
      case SubscriptionTier.ultimate:
        return SubscriptionTier.creatorVip;
      case SubscriptionTier.creatorVip:
        return SubscriptionTier.creatorVip;
    }
  }

  /// Resolves PlanCardData for the target tier
  PlanCardData _resolveTargetPlan(SubscriptionTier target) {
    switch (target) {
      case SubscriptionTier.free:
      case SubscriptionTier.pro:
        return PlanCardData.getById(AppPlanIds.pro) ??
            PlanCardData.getAllPlans()[3];
      case SubscriptionTier.ultimate:
        return PlanCardData.getById(AppPlanIds.ultimate) ??
            PlanCardData.getAllPlans()[4];
      case SubscriptionTier.creatorVip:
        return PlanCardData.getById(AppPlanIds.vip) ??
            PlanCardData.getAllPlans()[5];
    }
  }

  /// Highlight perks specific to the upgrade
  List<String> _getHighlightPerks(SubscriptionTier target) {
    switch (target) {
      case SubscriptionTier.free:
      case SubscriptionTier.pro:
        return const [
          'Unlimited Day Tasks (No 10/wk cap)',
          'Personal Diary with Video & Audio attachments',
          'Create 1 Community (up to 50 members)',
          '50,000 Nova AI Tokens/day & 🥉 Pro Bronze Badge',
        ];
      case SubscriptionTier.ultimate:
        return const [
          'Truly Unlimited Day, Weekly Tasks & Goals',
          'Create 2 Communities (up to 100 members each)',
          'Unlimited Diary Item Links & 8 AI Reflection Questions',
          '150,000 Nova AI Tokens/day & 👑 Gold Crown Badge',
        ];
      case SubscriptionTier.creatorVip:
        return const [
          'Create 3 Communities (up to 500 members each)',
          'Host Tournaments & Custom Leaderboard Duels',
          'Unlimited Mentees + Dedicated Mentor Profile Card',
          '500,000 Nova AI Tokens/day & 🌟 Verified Gold Checkmark',
        ];
    }
  }

  Future<void> _handleDirectPurchase(PlanCardData plan) async {
    HapticFeedback.mediumImpact();
    setState(() => _isPurchasing = true);
    final parentContext = Navigator.of(context).context;

    try {
      final res = await SubscriptionService().purchasePlan(
        context: parentContext,
        plan: plan,
        billingCycle: _selectedCycle,
      );
      if (res.isSuccess) {
        if (!mounted) return;
        if (widget.onPlanSelected != null) {
          widget.onPlanSelected!(plan.id);
        }
        Navigator.of(context).pop(plan.id);
        return;
      }
    } catch (e, s) {
      logE('Paywall direct purchase error', error: e, stackTrace: s);
      if (mounted) {
        AppSnackbar.error(
          'Purchase Failed',
          description: 'Could not complete the transaction. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPurchasing = false);
      }
    }
  }

  static Color _accessibleAccent(Color color, bool isDark) {
    if (isDark) return color;
    final hsl = HSLColor.fromColor(color);
    if (hsl.lightness > 0.42) {
      return hsl.withLightness(0.32).toColor();
    }
    return color;
  }

  Future<void> _handleBuyPass(String passId) async {
    HapticFeedback.mediumImpact();
    setState(() => _isPurchasing = true);
    final parentContext = Navigator.of(context).context;

    try {
      final passType = passId == 'pass_24h'
          ? SachetPassType.crunch24h
          : SachetPassType.sprint7d;
      final res = await SubscriptionService().purchaseSachetPass(
        context: parentContext,
        passType: passType,
      );
      if (res.isSuccess) {
        if (!mounted) return;
        if (widget.onPlanSelected != null) {
          widget.onPlanSelected!(passId);
        }
        Navigator.of(context).pop(passId);
        return;
      }
    } catch (e, s) {
      logE('Paywall pass purchase error', error: e, stackTrace: s);
      if (mounted) {
        AppSnackbar.error(
          'Purchase Failed',
          description: 'Could not complete the purchase. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPurchasing = false);
      }
    }
  }

  Future<void> _handleBuy24hPass() => _handleBuyPass('pass_24h');
  Future<void> _handleBuy7dPass() => _handleBuyPass('pass_7d');

  IconData _getFeatureIcon() {
    final name = widget.featureName.toLowerCase();
    if (name.contains('ai') || name.contains('nova')) {
      return Icons.auto_awesome_rounded;
    }
    if (name.contains('analytics') ||
        name.contains('dashboard') ||
        name.contains('pdf')) {
      return Icons.insights_rounded;
    }
    if (name.contains('diary') || name.contains('journal')) {
      return Icons.menu_book_rounded;
    }
    if (name.contains('task') ||
        name.contains('goal') ||
        name.contains('bucket')) {
      return Icons.workspace_premium_rounded;
    }
    if (name.contains('leaderboard') ||
        name.contains('competition') ||
        name.contains('duel')) {
      return Icons.emoji_events_rounded;
    }
    if (name.contains('chat') || name.contains('community')) {
      return Icons.forum_rounded;
    }
    if (name.contains('mentor') || name.contains('creator')) {
      return Icons.verified_rounded;
    }
    return Icons.lock_open_rounded;
  }

  void _open3dPlans(String targetPlanId) async {
    final parentContext = Navigator.of(context).context;
    Navigator.of(context).pop();
    final chosenPlan = await Plan3dCardCarouselDialog.show(
      parentContext,
      currentTier: targetPlanId,
      onPlanSelected: widget.onPlanSelected,
    );
    if (chosenPlan != null && widget.onPlanSelected != null) {
      widget.onPlanSelected!(chosenPlan);
    }
  }

  void _openGamifiedRewards() {
    final parentContext = Navigator.of(context).context;
    Navigator.of(context).pop();
    Navigator.of(parentContext).push(GamifiedRewardsPlanScreen.route());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final userTier = _resolveUserTier();
    final targetTier = _resolveTargetTier(userTier);
    final targetPlan = _resolveTargetPlan(targetTier);
    final perks = _getHighlightPerks(targetTier);

    // Color accents based on target plan
    final primaryColor = targetPlan.gradientColors.first;
    final secondaryColor = targetPlan.gradientColors.last;
    final accentColor = targetPlan.accentColor;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          constraints: BoxConstraints(maxHeight: context.screenHeight * 0.90),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(
              color: isDark
                  ? accentColor.withValues(alpha: 0.22)
                  : theme.colorScheme.outlineVariant,
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: primaryColor.withValues(alpha: isDark ? 0.25 : 0.12),
                blurRadius: 36,
                offset: const Offset(0, -6),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.1),
                blurRadius: 28,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StandardBottomSheetHeader(
                  title: 'Unlock ${widget.featureName}',
                  subtitle: widget.description,
                  icon: _getFeatureIcon(),
                  showDragHandle: true,
                ),
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Header Badge with glowing target feature icon
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [primaryColor, secondaryColor],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryColor.withValues(alpha: 0.5),
                                  blurRadius: 24,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Icon(
                              _getFeatureIcon(),
                              color: Colors.white,
                              size: 32,
                            ),
                          ),
                        ),

                        const SizedBox(height: 14),

                        // Current Tier -> Target Tier Stepper Pill
                        Center(
                          child: _buildTierTransitionPill(
                            userTier: userTier,
                            targetTier: targetTier,
                            accentColor: accentColor,
                            isDark: isDark,
                            theme: theme,
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Feature Title
                        Text(
                          'Unlock ${widget.featureName}',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                            fontSize: 22,
                            letterSpacing: -0.4,
                            color: isDark
                                ? Colors.white
                                : theme.colorScheme.onSurface,
                          ),
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: 8),

                        // Description
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            widget.description,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : theme.colorScheme.onSurfaceVariant,
                              fontSize: 13.5,
                              height: 1.45,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),

                        const SizedBox(height: 16),

                        // Billing Cycle Toggle (Monthly vs Annual)
                        _buildBillingCycleToggle(isDark: isDark, theme: theme),

                        const SizedBox(height: 14),

                        // Dynamic Target Tier Offer Card
                        _buildTargetOfferCard(
                          targetPlan: targetPlan,
                          perks: perks,
                          isDark: isDark,
                          theme: theme,
                          userTier: userTier,
                        ),

                        const SizedBox(height: 16),

                        // Action Buttons:
                        // If Free User: Show ₹9 Crunch & ₹19 Sprint Passes + Upgrade to Pro
                        if (userTier == SubscriptionTier.free) ...[
                          // Sachet Pass Row (₹9 / ₹19)
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 48,
                                  child: ElevatedButton.icon(
                                    onPressed: _isPurchasing
                                        ? null
                                        : _handleBuy24hPass,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFF59E0B),
                                      foregroundColor: const Color(0xFF0F172A),
                                      elevation: 3,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.bolt_rounded,
                                      size: 20,
                                    ),
                                    label: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'Crunch Pass ₹9\n24 Hours',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w900,
                                          height: 1.15,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: SizedBox(
                                  height: 48,
                                  child: ElevatedButton.icon(
                                    onPressed: _isPurchasing
                                        ? null
                                        : _handleBuy7dPass,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF0F766E),
                                      foregroundColor: Colors.white,
                                      elevation: 3,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.timer_outlined,
                                      size: 20,
                                    ),
                                    label: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'Sprint Pass ₹19\n7 Days',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w900,
                                          height: 1.15,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],

                        // Primary Upgrade Button (Direct Checkout for targetPlan)
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _isPurchasing
                                ? null
                                : () => _handleDirectPurchase(targetPlan),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor,
                              foregroundColor: Colors.white,
                              elevation: 5,
                              shadowColor: primaryColor.withValues(alpha: 0.5),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                            ),
                            child: _isPurchasing
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: FuturisticLoadingIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(targetPlan.icon, size: 22),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          _buildPrimaryButtonLabel(targetPlan),
                                          style: const TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.2,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),

                        const SizedBox(height: 10),

                        // Secondary Button: Compare All Plans
                        SizedBox(
                          height: 46,
                          child: OutlinedButton.icon(
                            onPressed: () => _open3dPlans(targetPlan.id),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: isDark
                                  ? Colors.white
                                  : theme.colorScheme.onSurface,
                              side: BorderSide(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.2)
                                    : theme.colorScheme.outlineVariant,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              backgroundColor: isDark
                                  ? Colors.white.withValues(alpha: 0.04)
                                  : theme.colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.35),
                            ),
                            icon: Icon(
                              Icons.style_rounded,
                              size: 18,
                              color: accentColor,
                            ),
                            label: Text(
                              userTier == SubscriptionTier.free
                                  ? 'Compare All Plans (Ultimate & VIP)'
                                  : userTier == SubscriptionTier.pro
                                  ? 'Compare All Plans (VIP & Squad)'
                                  : 'Compare All Plans & Family Pack',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),

                        // Free Gamified Unlock Alternative CTA (Only for Free Users)
                        if (userTier == SubscriptionTier.free) ...[
                          const SizedBox(height: 12),
                          InkWell(
                            onTap: _openGamifiedRewards,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF10B981,
                                ).withValues(alpha: isDark ? 0.08 : 0.12),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(
                                    0xFF10B981,
                                  ).withValues(alpha: isDark ? 0.25 : 0.35),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.card_giftcard_rounded,
                                    color: Color(0xFF10B981),
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Want free Pro? Maintain a 7-day streak or invite 3 friends',
                                      style: TextStyle(
                                        color: isDark
                                            ? const Color(0xFFE2E8F0)
                                            : const Color(0xFF065F46),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    size: 12,
                                    color: Color(0xFF10B981),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 8),

                        // Maybe Later
                        Center(
                          child: TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(
                              'Maybe Later',
                              style: TextStyle(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.5)
                                    : theme.colorScheme.onSurfaceVariant,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // TIER TRANSITION BADGE PILL
  // ------------------------------------------------------------
  Widget _buildTierTransitionPill({
    required SubscriptionTier userTier,
    required SubscriptionTier targetTier,
    required Color accentColor,
    required bool isDark,
    required ThemeData theme,
  }) {
    String currentBadge = switch (userTier) {
      SubscriptionTier.free => 'Free Starter',
      SubscriptionTier.pro => 'Pro Achiever 🥉',
      SubscriptionTier.ultimate => 'Ultimate Elite 👑',
      SubscriptionTier.creatorVip => 'Creator VIP 🌟',
    };

    String targetBadge = switch (targetTier) {
      SubscriptionTier.free => 'Pro Achiever',
      SubscriptionTier.pro => 'Pro Achiever',
      SubscriptionTier.ultimate => 'Ultimate Elite',
      SubscriptionTier.creatorVip => 'Creator & Mentor VIP',
    };

    final readableAccent = _accessibleAccent(accentColor, isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.35 : 0.30),
          width: 1,
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(
            currentBadge,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? const Color(0xFF94A3B8)
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Icon(Icons.arrow_forward_rounded, size: 13, color: readableAccent),
          Text(
            'Upgrade to $targetBadge',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.2,
              color: readableAccent,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // BILLING CYCLE TOGGLE (MONTHLY VS ANNUAL)
  // ------------------------------------------------------------
  Widget _buildBillingCycleToggle({
    required bool isDark,
    required ThemeData theme,
  }) {
    final toggleDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF131722)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedCycle = BillingCycle.monthly);
              },
              child: AnimatedContainer(
                duration: toggleDuration,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: _selectedCycle == BillingCycle.monthly
                      ? (isDark ? const Color(0xFF262B3A) : Colors.white)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: _selectedCycle == BillingCycle.monthly
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.1),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : [],
                ),
                child: Center(
                  child: Text(
                    'Monthly Billing',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: _selectedCycle == BillingCycle.monthly
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: _selectedCycle == BillingCycle.monthly
                          ? (isDark
                                ? Colors.white
                                : theme.colorScheme.onSurface)
                          : (isDark
                                ? Colors.white54
                                : theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedCycle = BillingCycle.annual);
              },
              child: AnimatedContainer(
                duration: toggleDuration,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: _selectedCycle == BillingCycle.annual
                      ? (isDark ? const Color(0xFF262B3A) : Colors.white)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: _selectedCycle == BillingCycle.annual
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.1),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : [],
                ),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Text(
                      'Annual',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _selectedCycle == BillingCycle.annual
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: _selectedCycle == BillingCycle.annual
                            ? (isDark
                                  ? Colors.white
                                  : theme.colorScheme.onSurface)
                            : (isDark
                                  ? Colors.white54
                                  : theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'SAVE ~33%',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: isDark
                              ? const Color(0xFF10B981)
                              : const Color(0xFF047857),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // DYNAMIC TARGET TIER OFFER CARD
  // ------------------------------------------------------------
  Widget _buildTargetOfferCard({
    required PlanCardData targetPlan,
    required List<String> perks,
    required bool isDark,
    required ThemeData theme,
    required SubscriptionTier userTier,
  }) {
    final accentColor = targetPlan.accentColor;
    final readableAccent = _accessibleAccent(accentColor, isDark);
    final isAnnual = _selectedCycle == BillingCycle.annual;
    final priceText = isAnnual && targetPlan.annualPriceINR != null
        ? '₹${targetPlan.annualPriceINR} / year'
        : '₹${targetPlan.monthlyPriceINR} / month';
    final subtitleText = isAnnual && targetPlan.annualPriceINR != null
        ? 'Equal to ~₹${(targetPlan.annualPriceINR! / 12).round()}/mo • Billed annually'
        : 'Flexible monthly renewal • Cancel anytime';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF101524).withValues(alpha: 0.85)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.35 : 0.40),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: isDark ? 0.12 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Plan Title + Price Tag
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: targetPlan.gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(targetPlan.icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Text(
                          targetPlan.title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: isDark
                                ? Colors.white
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            targetPlan.badgeText,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: readableAccent,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      priceText,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: readableAccent,
                      ),
                    ),
                    Text(
                      subtitleText,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),

          // Perks list
          ...perks.map((perk) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: accentColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      perk,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        color: isDark
                            ? const Color(0xFFE2E8F0)
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  String _buildPrimaryButtonLabel(PlanCardData targetPlan) {
    final isAnnual = _selectedCycle == BillingCycle.annual;
    if (isAnnual && targetPlan.annualPriceINR != null) {
      return 'Upgrade to ${targetPlan.title} (₹${targetPlan.annualPriceINR}/yr)';
    }
    return 'Upgrade to ${targetPlan.title} (₹${targetPlan.monthlyPriceINR}/mo)';
  }
}
