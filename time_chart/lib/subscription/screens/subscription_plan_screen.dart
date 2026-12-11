// ============================================================
// FILE: lib/subscription/widgets/subscription_plan_screen.dart
// PURPOSE: Full-screen interactive 3D Card Carousel dialog (L-to-R scroll)
//          with Monthly/Annual toggle and direct Razorpay checkout integration.
// ============================================================

import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../models/subscription_models.dart';
import '../services/subscription_service.dart';
import 'gamified_rewards_plan_screen.dart';
import 'manage_squad_screen.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/logger.dart';
import '../../widgets/futuristic_loading_indicator.dart';

typedef SubscriptionPlanScreen = Plan3dCardCarouselDialog;

class Plan3dCardCarouselDialog extends StatefulWidget {
  final String currentTier;
  final ValueChanged<String>? onPlanSelected;

  const Plan3dCardCarouselDialog({
    super.key,
    this.currentTier = 'free',
    this.onPlanSelected,
  });

  /// Static helper to open the 3D Plan Carousel from anywhere
  static Future<String?> show(
    BuildContext context, {
    String currentTier = 'free',
    ValueChanged<String>? onPlanSelected,
  }) {
    HapticFeedback.mediumImpact();
    return showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'SubscriptionPlans',
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (context, anim1, anim2) {
        return Plan3dCardCarouselDialog(
          currentTier: currentTier,
          onPlanSelected: onPlanSelected,
        );
      },
      transitionBuilder: (context, anim1, anim2, child) {
        final curved = CurvedAnimation(
          parent: anim1,
          curve: Curves.easeOutBack,
        );
        return Transform.scale(
          scale: 0.9 + (0.1 * curved.value),
          child: Opacity(opacity: anim1.value.clamp(0.0, 1.0), child: child),
        );
      },
    );
  }

  @override
  State<Plan3dCardCarouselDialog> createState() =>
      _Plan3dCardCarouselDialogState();
}

class _Plan3dCardCarouselDialogState extends State<Plan3dCardCarouselDialog>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  List<PlanCardData> _plans = [];
  late final AnimationController _shimmerController;

  double _currentPage = 0.0;
  int _currentIndex = 0;
  BillingCycle _selectedCycle = BillingCycle.monthly;
  bool _isProcessing = false;
  PlanCardData? _selectedPlan;
  String _processingMessage = 'Securing transaction...';
  bool _hasObtainedPlan = false;

  String? _safeCurrentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  String? _starterPassesKey() {
    final profile =
        context.read<ProfileProvider>().currentProfile ??
        context.read<ProfileProvider>().myProfile;
    final userId = _safeCurrentUserId() ?? profile?.userId ?? '';
    if (userId.isEmpty) return null;
    return 'has_used_starter_passes_$userId';
  }

  static Color _accessibleAccent(Color color, bool isDark) {
    if (isDark) return color;
    final hsl = HSLColor.fromColor(color);
    if (hsl.lightness > 0.42) {
      return hsl.withLightness(0.32).toColor();
    }
    return color;
  }

  List<PlanCardData> _buildPlansList({required bool hasObtainedPlan}) {
    final all = PlanCardData.getAllPlans();
    if (!hasObtainedPlan) {
      return all;
    }
    // Remove the ₹9 and ₹19 starter options for users who have obtained any plan
    return all.where((p) => p.id != 'pass_24h' && p.id != 'pass_7d').toList();
  }

  @override
  void initState() {
    super.initState();
    final profile =
        context.read<ProfileProvider>().currentProfile ??
        context.read<ProfileProvider>().myProfile;
    final hasActiveTier =
        profile?.subscriptionTier != null &&
        profile!.subscriptionTier != 'free';
    _hasObtainedPlan = widget.currentTier != 'free' || hasActiveTier;
    _plans = _buildPlansList(hasObtainedPlan: _hasObtainedPlan);

    // Focus on currentTier or default to Pro Achiever
    int initialIndex = _plans.indexWhere((p) => p.id == widget.currentTier);
    if (initialIndex < 0) {
      initialIndex = _plans.indexWhere((p) => p.id == 'pro');
      if (initialIndex < 0) initialIndex = 0;
    }
    _currentIndex = initialIndex;
    _currentPage = initialIndex.toDouble();

    _pageController = PageController(
      initialPage: initialIndex,
      viewportFraction: 0.82,
    );

    _pageController.addListener(() {
      if (_pageController.hasClients && _pageController.page != null) {
        final page = _pageController.page!;
        _currentPage = page;
        final nextIndex = page.round().clamp(0, _plans.length - 1);
        if (nextIndex != _currentIndex) {
          setState(() => _currentIndex = nextIndex);
        }
      }
    });

    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );

    _checkFirstTimePlanStatus();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      if (_shimmerController.isAnimating) {
        _shimmerController.stop();
      }
      _shimmerController.value = 0.0;
    } else if (!_shimmerController.isAnimating) {
      _shimmerController.repeat();
    }
  }

  Future<void> _checkFirstTimePlanStatus() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _starterPassesKey();
      final hasUsed = key != null ? (prefs.getBool(key) ?? false) : false;
      bool userHasPlan = _hasObtainedPlan || hasUsed;

      if (!userHasPlan && mounted) {
        final profile =
            context.read<ProfileProvider>().currentProfile ??
            context.read<ProfileProvider>().myProfile;
        if (profile?.subscriptionTier != null &&
            profile!.subscriptionTier != 'free') {
          userHasPlan = true;
        }
      }

      if (userHasPlan && !_hasObtainedPlan && mounted) {
        setState(() {
          _hasObtainedPlan = true;
          _plans = _buildPlansList(hasObtainedPlan: true);
          if (_currentIndex >= _plans.length) {
            _currentIndex = (_plans.length - 1).clamp(0, _plans.length - 1);
          }
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _pageController.dispose();
    _shimmerController.dispose();
    super.dispose();
  }

  Future<void> _handleUnlockPlan(PlanCardData plan) async {
    HapticFeedback.heavyImpact();

    if (plan.id == 'free') {
      Navigator.of(context).pop('free');
      return;
    }

    if (_hasObtainedPlan && (plan.id == 'pass_24h' || plan.id == 'pass_7d')) {
      AppSnackbar.error(
        'Offer Not Available',
        description:
            'The ₹9 and ₹19 starter passes are exclusively for first-time users.',
      );
      return;
    }

    setState(() {
      _selectedPlan = plan;
      _isProcessing = true;
      _processingMessage = 'Opening Razorpay Secure Checkout...';
    });

    try {
      final result = await SubscriptionService().purchasePlan(
        context: context,
        plan: plan,
        billingCycle: _selectedCycle,
      );

      if (!mounted) return;

      if (result.isSuccess) {
        HapticFeedback.mediumImpact();
        try {
          final key = _starterPassesKey();
          if (key != null) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool(key, true);
          }
        } catch (_) {}
        if (mounted) {
          setState(() {
            _hasObtainedPlan = true;
            _plans = _buildPlansList(hasObtainedPlan: true);
          });
        }
        if (!mounted) return;
        if (widget.onPlanSelected != null) {
          widget.onPlanSelected!(plan.id);
        }
        if (plan.id == 'study_squad') {
          Navigator.of(context).pushReplacement(ManageSquadScreen.route());
          return;
        }
        Navigator.of(context).pop(plan.id);
      }
    } catch (e, s) {
      logE('Subscription payment error', error: e, stackTrace: s);
      if (mounted) {
        AppSnackbar.error(
          'Payment Error',
          description:
              'Payment could not be completed. Your account was not charged.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: Colors.transparent,
          resizeToAvoidBottomInset: false,
          body: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                color: isDark
                    ? const Color(0xFF070A13).withValues(alpha: 0.88)
                    : theme.colorScheme.surface,
                child: SafeArea(
                  child: Column(
                    children: [
                      // Top Bar
                      _buildTopBar(theme),

                      // Header Pitch
                      _buildHeaderPitch(theme),

                      const SizedBox(height: 10),

                      // Monthly / Annual Toggle Switch
                      _buildBillingCycleToggle(theme),

                      const SizedBox(height: 12),

                      // 3D Card Carousel (Horizontal Left to Right)
                      Expanded(
                        child: PageView.builder(
                          controller: _pageController,
                          itemCount: _plans.length,
                          physics: const BouncingScrollPhysics(),
                          itemBuilder: (context, index) {
                            return _build3dCardItem(context, index);
                          },
                        ),
                      ),

                      const SizedBox(height: 10),

                      // Animated Dot Indicators
                      _buildPageIndicator(theme),

                      const SizedBox(height: 8),

                      // Gamified Free Rewards Banner (Section 3)
                      _buildGamifiedRewardBanner(theme),

                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // Full Screen Loading / Processing Glassmorphism Overlay (Zero yellow lines, 100% Material compliant)
        if (_isProcessing) _buildProcessingOverlay(),
      ],
    );
  }

  // ------------------------------------------------------------
  // TOP BAR
  // ------------------------------------------------------------
  Widget _buildTopBar(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.15)
                    : theme.colorScheme.outlineVariant,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.auto_awesome,
                  color: Color(0xFFFBBF24),
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  'PLANS & PASSES',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isDark ? Colors.white : theme.colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: () =>
                    Navigator.of(context).push(ManageSquadScreen.route()),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF7C3AED).withValues(alpha: 0.25)
                        : const Color(0xFF7C3AED).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFFA78BFA).withValues(alpha: 0.5)
                          : const Color(0xFF7C3AED).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.groups_rounded,
                        color: isDark
                            ? const Color(0xFFC4B5FD)
                            : const Color(0xFF6D28D9),
                        size: 15,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Squad',
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFFE9D5FF)
                              : const Color(0xFF6D28D9),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : theme.colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.5,
                          ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    color: isDark ? Colors.white : theme.colorScheme.onSurface,
                    size: 20,
                  ),
                ),
                tooltip: 'Close',
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // HEADER PITCH
  // ------------------------------------------------------------
  Widget _buildHeaderPitch(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF6366F1).withValues(alpha: 0.15)
                  : const Color(0xFF6366F1).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF6366F1).withValues(alpha: 0.35)
                    : const Color(0xFF6366F1).withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.auto_awesome,
                  color: isDark
                      ? const Color(0xFF818CF8)
                      : const Color(0xFF4F46E5),
                  size: 14,
                ),
                const SizedBox(width: 6),
                Text(
                  'UNLIMITED ACCESS & MASTERY',
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFFA5B4FC)
                        : const Color(0xFF4338CA),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: isDark
                ? ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [Colors.white, Color(0xFFFDE68A), Colors.white],
                    ).createShader(bounds),
                    child: Text(
                      'Supercharge Your Discipline',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 24,
                        letterSpacing: -0.4,
                      ),
                    ),
                  )
                : Text(
                    'Supercharge Your Discipline',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w900,
                      fontSize: 24,
                      letterSpacing: -0.4,
                    ),
                  ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'Instant 1-Tap UPI • Zero recurring risk on Sachet Passes',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : theme.colorScheme.onSurfaceVariant,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // BILLING CYCLE TOGGLE (MONTHLY vs ANNUAL)
  // ------------------------------------------------------------
  Widget _buildBillingCycleToggle(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final isAnnual = _selectedCycle == BillingCycle.annual;

    final isCompact = MediaQuery.sizeOf(context).width < 360;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: isCompact ? 16 : 28),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          // Monthly
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedCycle = BillingCycle.monthly);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                decoration: BoxDecoration(
                  color: !isAnnual
                      ? const Color(0xFF6366F1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: !isAnnual
                      ? [
                          BoxShadow(
                            color: const Color(
                              0xFF6366F1,
                            ).withValues(alpha: 0.4),
                            blurRadius: 10,
                          ),
                        ]
                      : null,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Monthly Billing',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: !isAnnual
                          ? Colors.white
                          : (isDark
                                ? Colors.white60
                                : theme.colorScheme.onSurfaceVariant),
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Annual (With Discount Pill)
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedCycle = BillingCycle.annual);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                decoration: BoxDecoration(
                  color: isAnnual
                      ? const Color(0xFFD97706)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: isAnnual
                      ? [
                          BoxShadow(
                            color: const Color(
                              0xFFD97706,
                            ).withValues(alpha: 0.4),
                            blurRadius: 10,
                          ),
                        ]
                      : null,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Annual',
                        style: TextStyle(
                          color: isAnnual
                              ? Colors.white
                              : (isDark
                                    ? Colors.white60
                                    : theme.colorScheme.onSurfaceVariant),
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'SAVE ~33%',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // 3D CARD ITEM (Ultra-High Aesthetic, Clear, Visual & Animated)
  // ------------------------------------------------------------
  Widget _build3dCardItem(BuildContext context, int index) {
    final plan = _plans[index];
    final isSelected = plan.id == widget.currentTier;

    return AnimatedBuilder(
      animation: Listenable.merge([_pageController, _shimmerController]),
      builder: (context, child) {
        final livePage =
            (_pageController.hasClients && _pageController.page != null)
            ? _pageController.page!
            : _currentPage;
        double delta = index - livePage;
        double scale = (1.0 - (delta.abs() * 0.08)).clamp(0.90, 1.0);
        double rotationY = (delta * -0.05).clamp(-0.14, 0.14);
        double opacity = (1.0 - (delta.abs() * 0.35)).clamp(0.55, 1.0);
        final isCurrent = delta.abs() < 0.5;

        // Animated breathing glow
        final glowPulse =
            (0.25 + (0.15 * math.sin(_shimmerController.value * 2 * math.pi)))
                .clamp(0.15, 0.45);

        return Transform.scale(
          scale: scale,
          child: Transform(
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY(rotationY),
            alignment: Alignment.center,
            child: Opacity(
              opacity: opacity,
              child: Builder(
                builder: (context) {
                  final isDark =
                      Theme.of(context).brightness == Brightness.dark;
                  final cs = Theme.of(context).colorScheme;
                  return Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      color: isDark
                          ? const Color(0xFF0D111D).withValues(alpha: 0.72)
                          : cs.surfaceContainerHighest.withValues(alpha: 0.55),
                      border: Border.all(
                        color: isCurrent
                            ? plan.accentColor.withValues(alpha: 0.85)
                            : (isDark
                                  ? Colors.white.withValues(alpha: 0.12)
                                  : cs.outlineVariant),
                        width: isCurrent ? 2.0 : 1.2,
                      ),
                      boxShadow: [
                        if (isCurrent)
                          BoxShadow(
                            color: plan.accentColor.withValues(
                              alpha: glowPulse,
                            ),
                            blurRadius: 36,
                            spreadRadius: 2,
                            offset: const Offset(0, 10),
                          ),
                        BoxShadow(
                          color: isDark
                              ? Colors.black.withValues(alpha: 0.65)
                              : Colors.black.withValues(alpha: 0.08),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: Stack(
                        children: [
                          // 1. Ambient Radiant Aura (Top-Right Glow)
                          Positioned(
                            top: -70,
                            right: -50,
                            child: Container(
                              width: 250,
                              height: 250,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    plan.accentColor.withValues(alpha: 0.30),
                                    plan.accentColor.withValues(alpha: 0.06),
                                    Colors.transparent,
                                  ],
                                  stops: const [0.0, 0.5, 1.0],
                                ),
                              ),
                            ),
                          ),

                          // 2. Animated Diagonal Shimmer Gleam (Active Card)
                          if (isCurrent)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment(
                                        -2.5 + (_shimmerController.value * 5.0),
                                        -1.0,
                                      ),
                                      end: Alignment(
                                        -1.5 + (_shimmerController.value * 5.0),
                                        1.0,
                                      ),
                                      colors: [
                                        Colors.transparent,
                                        Colors.white.withValues(alpha: 0.03),
                                        Colors.white.withValues(alpha: 0.08),
                                        Colors.white.withValues(alpha: 0.03),
                                        Colors.transparent,
                                      ],
                                      stops: const [0.0, 0.4, 0.5, 0.6, 1.0],
                                    ),
                                  ),
                                ),
                              ),
                            ),

                          // 3. Subtle Decorative Watermark Icon (Faded in Background)
                          Positioned(
                            right: -15,
                            bottom: 60,
                            child: Opacity(
                              opacity: isDark ? 0.05 : 0.07,
                              child: Icon(
                                plan.icon,
                                size: 190,
                                color: isDark ? Colors.white : cs.onSurface,
                              ),
                            ),
                          ),

                          // 4. Main Foreground Card Content
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: ListView(
                                    physics: const BouncingScrollPhysics(),
                                    padding: EdgeInsets.zero,
                                    children: [
                                      // Badge & Icon Row
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Flexible(
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 11,
                                                    vertical: 6,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: plan.accentColor
                                                    .withValues(alpha: 0.18),
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                border: Border.all(
                                                  color: plan.accentColor
                                                      .withValues(alpha: 0.75),
                                                  width: 1.4,
                                                ),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: plan.accentColor
                                                        .withValues(
                                                          alpha: 0.28,
                                                        ),
                                                    blurRadius: 10,
                                                  ),
                                                ],
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Container(
                                                    width: 7,
                                                    height: 7,
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: plan.accentColor,
                                                      boxShadow: [
                                                        BoxShadow(
                                                          color:
                                                              plan.accentColor,
                                                          blurRadius: 6,
                                                          spreadRadius: 1.5,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Flexible(
                                                    child: Text(
                                                      plan.badgeText,
                                                      style: TextStyle(
                                                        color:
                                                            _accessibleAccent(
                                                              plan.accentColor,
                                                              isDark,
                                                            ),
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        letterSpacing: 0.5,
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.all(9),
                                            decoration: BoxDecoration(
                                              color: plan.accentColor
                                                  .withValues(alpha: 0.16),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: plan.accentColor
                                                    .withValues(alpha: 0.5),
                                                width: 1.2,
                                              ),
                                            ),
                                            child: Icon(
                                              plan.icon,
                                              color: plan.accentColor,
                                              size: 22,
                                            ),
                                          ),
                                        ],
                                      ),

                                      const SizedBox(height: 8),

                                      // Plan Title
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          plan.title,
                                          style: TextStyle(
                                            color: isDark
                                                ? Colors.white
                                                : cs.onSurface,
                                            fontSize: 24,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: -0.4,
                                            height: 1.15,
                                          ),
                                        ),
                                      ),

                                      const SizedBox(height: 8),

                                      // Price Hero Glass Box
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? Colors.white.withValues(
                                                  alpha: 0.08,
                                                )
                                              : cs.surfaceContainerHighest
                                                    .withValues(alpha: 0.5),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          border: Border.all(
                                            color: isDark
                                                ? Colors.white.withValues(
                                                    alpha: 0.14,
                                                  )
                                                : cs.outlineVariant,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: Alignment.centerLeft,
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      plan.displayPrice(
                                                        _selectedCycle,
                                                      ),
                                                      style: TextStyle(
                                                        color: isDark
                                                            ? Colors.white
                                                            : cs.onSurface,
                                                        fontSize: 32,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        letterSpacing: -0.8,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Text(
                                                          '/${plan.displayPeriod(_selectedCycle)}',
                                                          style: TextStyle(
                                                            color: isDark
                                                                ? const Color(
                                                                    0xFFE2E8F0,
                                                                  )
                                                                : cs.onSurfaceVariant,
                                                            fontSize: 15,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                          ),
                                                        ),
                                                        if (_selectedCycle ==
                                                                BillingCycle
                                                                    .annual &&
                                                            plan.annualSavingsPercent !=
                                                                null)
                                                          Container(
                                                            margin:
                                                                const EdgeInsets.only(
                                                                  top: 2,
                                                                ),
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal: 8,
                                                                  vertical: 2.5,
                                                                ),
                                                            decoration: BoxDecoration(
                                                              color:
                                                                  const Color(
                                                                    0xFF10B981,
                                                                  ).withValues(
                                                                    alpha: 0.28,
                                                                  ),
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    6,
                                                                  ),
                                                            ),
                                                            child: Text(
                                                              'Save ${plan.annualSavingsPercent}%',
                                                              style: const TextStyle(
                                                                color: Color(
                                                                  0xFF34D399,
                                                                ),
                                                                fontSize: 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w900,
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            if (plan.isPass) ...[
                                              const SizedBox(width: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 9,
                                                      vertical: 5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFFF59E0B,
                                                  ).withValues(alpha: 0.2),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  border: Border.all(
                                                    color: const Color(
                                                      0xFFF59E0B,
                                                    ).withValues(alpha: 0.5),
                                                  ),
                                                ),
                                                child: const Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.bolt_rounded,
                                                      size: 16,
                                                      color: Color(0xFFFBBF24),
                                                    ),
                                                    SizedBox(width: 3),
                                                    Text(
                                                      '1-Tap UPI',
                                                      style: TextStyle(
                                                        color: Color(
                                                          0xFFFBBF24,
                                                        ),
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),

                                      const SizedBox(height: 6),

                                      // Description
                                      Text(
                                        plan.description,
                                        style: TextStyle(
                                          color: isDark
                                              ? const Color(0xFFE2E8F0)
                                              : cs.onSurfaceVariant,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w500,
                                          height: 1.35,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),

                                      const SizedBox(height: 6),

                                      // Sleek Divider
                                      Container(
                                        height: 1,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [
                                              Colors.transparent,
                                              Colors.white.withValues(
                                                alpha: 0.18,
                                              ),
                                              Colors.transparent,
                                            ],
                                          ),
                                        ),
                                      ),

                                      const SizedBox(height: 6),

                                      // Features List
                                      for (
                                        int fIdx = 0;
                                        fIdx < plan.features.length;
                                        fIdx++
                                      ) ...[
                                        if (fIdx > 0)
                                          const SizedBox(height: 10),
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              margin: const EdgeInsets.only(
                                                top: 2,
                                              ),
                                              padding: const EdgeInsets.all(
                                                3.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: plan.accentColor
                                                    .withValues(alpha: 0.25),
                                                shape: BoxShape.circle,
                                              ),
                                              child: Icon(
                                                Icons.check_rounded,
                                                size: 16,
                                                color: plan.accentColor,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Text(
                                                plan.features[fIdx],
                                                style: TextStyle(
                                                  color: isDark
                                                      ? Colors.white
                                                      : cs.onSurface,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.35,
                                                  letterSpacing: 0.1,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 8),

                                // High-Impact Luminous CTA Button
                                Container(
                                  width: double.infinity,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    gradient: LinearGradient(
                                      colors: isSelected
                                          ? [
                                              Colors.white,
                                              const Color(0xFFCBD5E1),
                                            ]
                                          : plan.id == 'free'
                                          ? [
                                              const Color(0xFF334155),
                                              const Color(0xFF1E293B),
                                            ]
                                          : [
                                              plan.accentColor,
                                              Color.lerp(
                                                plan.accentColor,
                                                const Color(0xFF0F172A),
                                                0.25,
                                              )!,
                                            ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    boxShadow: [
                                      if (!isSelected && plan.id != 'free')
                                        BoxShadow(
                                          color: plan.accentColor.withValues(
                                            alpha: 0.45,
                                          ),
                                          blurRadius: 20,
                                          offset: const Offset(0, 6),
                                        ),
                                    ],
                                  ),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () {
                                        if (plan.id == 'study_squad' &&
                                            isSelected) {
                                          Navigator.of(
                                            context,
                                          ).push(ManageSquadScreen.route());
                                          return;
                                        }
                                        _handleUnlockPlan(plan);
                                      },
                                      borderRadius: BorderRadius.circular(16),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.max,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          if (!isSelected &&
                                              plan.id != 'free') ...[
                                            const Icon(
                                              Icons.bolt_rounded,
                                              size: 24,
                                              color: Colors.white,
                                            ),
                                            const SizedBox(width: 7),
                                          ],
                                          Flexible(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                isSelected
                                                    ? (plan.id == 'study_squad'
                                                          ? 'Manage 4 Accounts →'
                                                          : 'Current Active Plan ✓')
                                                    : plan.id == 'free'
                                                    ? 'Current Starter'
                                                    : 'Unlock Plan • ₹${plan.priceInINR(_selectedCycle)}',
                                                style: TextStyle(
                                                  color: isSelected
                                                      ? const Color(0xFF0F172A)
                                                      : Colors.white,
                                                  fontSize: 16.5,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 0.4,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                if (plan.id == 'study_squad') ...[
                                  const SizedBox(height: 6),
                                  Center(
                                    child: InkWell(
                                      onTap: () => Navigator.of(
                                        context,
                                      ).push(ManageSquadScreen.route()),
                                      borderRadius: BorderRadius.circular(10),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                          horizontal: 6,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.vpn_key_rounded,
                                              size: 14,
                                              color: plan.accentColor,
                                            ),
                                            const SizedBox(width: 5),
                                            Flexible(
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  'Have a Squad Code? Join / Manage Slots',
                                                  style: TextStyle(
                                                    color: plan.accentColor,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    decoration: TextDecoration
                                                        .underline,
                                                    decorationColor:
                                                        plan.accentColor,
                                                  ),
                                                  maxLines: 1,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------
  // PAGE INDICATOR DOTS
  // ------------------------------------------------------------
  Widget _buildPageIndicator(ThemeData theme) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(_plans.length, (i) {
        final isCurrent = i == _currentIndex;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: isCurrent ? 24 : 6,
          height: 6,
          decoration: BoxDecoration(
            color: isCurrent
                ? _plans[i].accentColor
                : Colors.white.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(3),
          ),
        );
      }),
    );
  }

  // ------------------------------------------------------------
  // GAMIFIED REWARDS BANNER (Section 3 of Specs)
  // ------------------------------------------------------------
  Widget _buildGamifiedRewardBanner(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final emeraldIcon = isDark
        ? const Color(0xFF34D399)
        : const Color(0xFF059669);
    final bannerText = isDark
        ? const Color(0xFFE2E8F0)
        : const Color(0xFF065F46);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: InkWell(
        onTap: () => _navigateToGamifiedRewards(context),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: (isDark ? const Color(0xFF10B981) : const Color(0xFF059669))
                .withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color:
                  (isDark ? const Color(0xFF10B981) : const Color(0xFF059669))
                      .withValues(alpha: 0.35),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.card_giftcard_rounded, color: emeraldIcon, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Want Pro for ₹0? Earn via 7-Day Streaks & Referrals',
                  style: TextStyle(
                    color: bannerText,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: emeraldIcon,
                size: 12,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // GAMIFIED REWARDS SCREEN NAVIGATION
  // ------------------------------------------------------------
  void _navigateToGamifiedRewards(BuildContext context) {
    HapticFeedback.lightImpact();
    Navigator.of(context).push(GamifiedRewardsPlanScreen.route());
  }

  // ------------------------------------------------------------
  // HIGH-AESTHETIC PROCESSING OVERLAY
  // ------------------------------------------------------------
  Widget _buildProcessingOverlay() {
    final plan = _selectedPlan ?? _plans[_currentIndex];
    final price = plan.priceInINR(_selectedCycle);

    return Positioned.fill(
      child: Material(
        color: Colors.transparent,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            color: Colors.black.withValues(alpha: 0.72),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: TweenAnimationBuilder<double>(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              tween: Tween(begin: 0.9, end: 1.0),
              builder: (context, scale, child) {
                return Transform.scale(scale: scale, child: child);
              },
              child: Builder(
                builder: (context) {
                  final theme = Theme.of(context);
                  final isDark = theme.brightness == Brightness.dark;
                  final cs = theme.colorScheme;
                  final accent = _accessibleAccent(plan.accentColor, isDark);
                  return Container(
                    constraints: const BoxConstraints(maxWidth: 340),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 26,
                    ),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF131722) : cs.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: isDark ? 0.25 : 0.14),
                          blurRadius: 36,
                          spreadRadius: 2,
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.6 : 0.15,
                          ),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Concentric Circular Loader with Lock Icon
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            FuturisticLoadingIndicator(
                              color: accent,
                              strokeWidth: 3.5,
                              radius: 32,
                            ),
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: accent.withValues(alpha: 0.15),
                              ),
                              child: Icon(
                                Icons.lock_rounded,
                                color: accent,
                                size: 22,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // Title
                        Text(
                          'Opening Secure Gateway',
                          style: TextStyle(
                            color: isDark ? Colors.white : cs.onSurface,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            decoration: TextDecoration.none,
                          ),
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: 6),

                        // Subtitle / dynamic message
                        Text(
                          _processingMessage,
                          style: TextStyle(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.7)
                                : cs.onSurfaceVariant,
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            decoration: TextDecoration.none,
                          ),
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: 16),

                        // Plan summary pill
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.06)
                                : cs.surfaceContainerHighest.withValues(
                                    alpha: 0.55,
                                  ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.1)
                                  : cs.outlineVariant,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.stars_rounded,
                                color: accent,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  plan.title,
                                  style: TextStyle(
                                    color: isDark ? Colors.white : cs.onSurface,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.none,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                width: 4,
                                height: 4,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isDark
                                      ? Colors.white38
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                '₹$price',
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),

                        // Supported modes badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF10B981,
                            ).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(
                                0xFF10B981,
                              ).withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.bolt_rounded,
                                size: 14,
                                color: isDark
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF047857),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'Instant 1-Tap UPI • Cards • NetBanking',
                                  style: TextStyle(
                                    color: isDark
                                        ? const Color(0xFF34D399)
                                        : const Color(0xFF047857),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.none,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),

                        // Security compliance note
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.shield_rounded,
                              size: 13,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.4)
                                  : cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                '256-Bit SSL Encrypted • Powered by Razorpay',
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.4)
                                      : cs.onSurfaceVariant,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  decoration: TextDecoration.none,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
