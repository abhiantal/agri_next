// ============================================================
// FILE: lib/subscription/widgets/gamified_rewards_plan_screen.dart
// PURPOSE: Ultra-premium full-screen Gamified Rewards hub —
//          7-Day AI-Verified Streak (15 Days Pro) &
//          3-Friend Referral (30 Days Pro).
//          Matches subscription_plan_screen obsidian/glass aesthetic.
// ============================================================

import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../models/subscription_models.dart';
import '../services/gamified_reward_service.dart';
import '../../widgets/app_snackbar.dart';
import 'subscription_plan_screen.dart';
import '../../widgets/futuristic_loading_indicator.dart';

typedef GamifiedRewardsScreen = GamifiedRewardsPlanScreen;

class GamifiedRewardsPlanScreen extends StatefulWidget {
  const GamifiedRewardsPlanScreen({super.key});

  static Route<void> route() {
    return PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) =>
          const GamifiedRewardsPlanScreen(),
      transitionsBuilder: (context, anim, secondaryAnim, child) {
        return FadeTransition(opacity: anim, child: child);
      },
    );
  }

  @override
  State<GamifiedRewardsPlanScreen> createState() =>
      _GamifiedRewardsPlanScreenState();
}

class _GamifiedRewardsPlanScreenState extends State<GamifiedRewardsPlanScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  late final AnimationController _shimmerController;
  late final AnimationController _pulseController;

  StreakProgress _streakProgress = const StreakProgress();
  ReferralStats _referralStats = const ReferralStats(
    totalInvited: 0,
    friendsNeededForNext: 3,
    isRewardActive: false,
  );

  bool _isLoading = true;
  bool _isClaiming = false;

  // ── Design tokens (mirrors subscription_plan_screen) ──────────────
  // NOTE: _cardBg and _surfaceBg are dark-mode specific; use themeCardBg(context)
  static const _cardBg = Color(0xAD0D1220);
  static const _surfaceBg = Color(0x8C0F1424);
  static const _emerald = Color(0xFF10B981);
  static const _emeraldLight = Color(0xFF34D399);
  static const _indigo = Color(0xFF6366F1);
  static const _indigoLight = Color(0xFFA5B4FC);
  static const _amber = Color(0xFFF59E0B);
  static const _amberLight = Color(0xFFFBBF24);

  Color _themeCardBg(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? _cardBg : Colors.white;
  }

  Color _themeSurfaceBg(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? _surfaceBg : Colors.white;
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _loadAllData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      if (_shimmerController.isAnimating) _shimmerController.stop();
      if (_pulseController.isAnimating) _pulseController.stop();
      _shimmerController.value = 0.0;
      _pulseController.value = 0.0;
    } else {
      if (!_shimmerController.isAnimating) _shimmerController.repeat();
      if (!_pulseController.isAnimating) _pulseController.repeat(reverse: true);
    }
  }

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

  @override
  void dispose() {
    _tabController.dispose();
    _shimmerController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  // ── Data loading ───────────────────────────────────────────────────
  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    try {
      final streak = await GamifiedRewardService.checkStreakProgress();
      final referral = await GamifiedRewardService.getReferralStats();
      if (mounted) {
        setState(() {
          _streakProgress = streak;
          _referralStats = referral;
          _isLoading = false;
        });
        if (streak.alreadyClaimed || referral.isRewardActive) {
          try {
            final key = _starterPassesKey();
            if (key != null) {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool(key, true);
            }
          } catch (_) {}
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Streak claim ───────────────────────────────────────────────────
  Future<void> _handleClaimStreak() async {
    HapticFeedback.heavyImpact();
    setState(() => _isClaiming = true);

    final res = await GamifiedRewardService.claimStreakReward();
    if (!mounted) return;
    setState(() => _isClaiming = false);

    final success = res['success'] == true;
    final message =
        res['message'] as String? ??
        (res['error'] as String? ?? 'Could not claim reward.');

    if (success) {
      try {
        final key = _starterPassesKey();
        if (key != null) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(key, true);
        }
        if (mounted) {
          await context.read<ProfileProvider>().loadProfile();
        }
      } catch (_) {}
      if (!mounted) return;
      _showClaimSuccessDialog(message);
      _loadAllData();
    } else {
      AppSnackbar.error(message);
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────
  void _showClaimSuccessDialog(String message) {
    showDialog(
      context: context,
      builder: (ctx) {
        final dialogTheme = Theme.of(ctx);
        final isDark = dialogTheme.brightness == Brightness.dark;
        final cs = dialogTheme.colorScheme;
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: AlertDialog(
            backgroundColor: isDark ? const Color(0xFF0F1424) : cs.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
              side: BorderSide(
                color: _emerald.withValues(alpha: 0.6),
                width: 1.5,
              ),
            ),
            contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const RadialGradient(
                      colors: [_emerald, Color(0xFF059669)],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: _emerald.withValues(alpha: 0.45),
                        blurRadius: 28,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.celebration_rounded,
                    color: Colors.white,
                    size: 44,
                  ),
                ),
                const SizedBox(height: 20),
                if (isDark)
                  ShaderMask(
                    shaderCallback: (b) => const LinearGradient(
                      colors: [Colors.white, Color(0xFFA7F3D0)],
                    ).createShader(b),
                    child: const Text(
                      '15 Days Pro Activated!',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                        color: Colors.white,
                        letterSpacing: -0.4,
                      ),
                    ),
                  )
                else
                  Text(
                    '15 Days Pro Activated!',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 22,
                      color: cs.onSurface,
                      letterSpacing: -0.4,
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : cs.onSurfaceVariant,
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 0, 0, 8),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: const LinearGradient(
                        colors: [_emerald, Color(0xFF059669)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _emerald.withValues(alpha: 0.4),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'Continue with Pro',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _copyToClipboard(String text, String label) {
    HapticFeedback.lightImpact();
    Clipboard.setData(ClipboardData(text: text));
    AppSnackbar.success(
      '$label Copied!',
      description: '$text copied to clipboard',
    );
  }

  /// Triggers the native OS share sheet. Falls back to clipboard copy on error.
  Future<void> _shareContent(
    String text, {
    String subject = 'Join me on Time Chart!',
  }) async {
    HapticFeedback.mediumImpact();
    try {
      // ignore: deprecated_member_use
      await Share.share(text, subject: subject);
    } catch (e) {
      // Fallback: copy to clipboard if share sheet fails
      Clipboard.setData(ClipboardData(text: text));
      AppSnackbar.success(
        'Copied to clipboard!',
        description: 'Share your invite with friends.',
      );
    }
  }

  // ── MAIN BUILD ──────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final userProfileProvider = context.watch<ProfileProvider>();
    final profile =
        userProfileProvider.currentProfile ?? userProfileProvider.myProfile;
    final currentTier = SubscriptionTier.fromString(profile?.subscriptionTier);

    final resolvedUsername =
        _streakProgress.username ??
        _referralStats.username ??
        profile?.username ??
        'User';

    final resolvedDisplayName =
        _referralStats.displayName ??
        _streakProgress.displayName ??
        profile?.displayName ??
        resolvedUsername;

    final String rawCandidateCode = _referralStats.referralCode ?? '';
    final String referralCode =
        ReferralCodeGenerator.isValidCode(
          rawCandidateCode,
          username: resolvedUsername,
          displayName: resolvedDisplayName,
        )
        ? rawCandidateCode.toUpperCase()
        : ((profile?.userId != null && profile!.userId.isNotEmpty)
              ? ReferralCodeGenerator.generateFromUserId(profile.userId)
              : ReferralCodeGenerator.generateRandomCode());

    final referralLink =
        _referralStats.referralLink ??
        GamifiedRewardService.generateInviteLink(referralCode);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF070A13).withValues(alpha: 0.88)
                : Theme.of(context).colorScheme.surface,
            child: Stack(
              children: [
                // ── Cosmic ambient orbs ───────────────────────────────────
                _buildCosmicBackground(),

                // ── Main content ──────────────────────────────────────────
                SafeArea(
                  child: Column(
                    children: [
                      _buildTopBar(),
                      _buildHeroHeader(),
                      const SizedBox(height: 10),
                      _buildCyberTabBar(),
                      Expanded(
                        child: _isLoading
                            ? _buildLoadingState()
                            : RefreshIndicator(
                                onRefresh: _loadAllData,
                                color: _emerald,
                                backgroundColor: _themeSurfaceBg(context),
                                child: TabBarView(
                                  controller: _tabController,
                                  children: [
                                    _buildStreakTab(context, currentTier),
                                    _buildReferralTab(
                                      context,
                                      referralCode,
                                      referralLink,
                                      resolvedUsername,
                                      resolvedDisplayName,
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Cosmic background ──────────────────────────────────────────────
  Widget _buildCosmicBackground() {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        final pulse = 0.8 + (0.2 * _pulseController.value);
        return Stack(
          children: [
            Positioned(
              top: -80,
              right: -60,
              child: Container(
                width: 300 * pulse,
                height: 300 * pulse,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Color(0x2D10B981),
                      Color(0x0A10B981),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 80,
              left: -80,
              child: Container(
                width: 320,
                height: 320,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Color(0x226366F1),
                      Color(0x086366F1),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -60,
              right: 60,
              child: Container(
                width: 200,
                height: 200,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color(0x18F59E0B), Colors.transparent],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ── Top bar (matches subscription_plan_screen) ─────────────────────
  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Back button
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).pop();
            },
            child: Builder(
              builder: (ctx) {
                final isDark = Theme.of(ctx).brightness == Brightness.dark;
                final cs = Theme.of(ctx).colorScheme;
                return Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : cs.outlineVariant,
                    ),
                  ),
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: isDark ? Colors.white : cs.onSurface,
                    size: 18,
                  ),
                );
              },
            ),
          ),

          // Centre badge
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: _emerald.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: _emerald.withValues(alpha: 0.5),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _emerald.withValues(alpha: 0.22),
                    blurRadius: 14,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: _emeraldLight,
                      boxShadow: [
                        BoxShadow(
                          color: _emeraldLight,
                          blurRadius: 6,
                          spreadRadius: 1.5,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'GAMIFIED REWARDS',
                    style: TextStyle(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? _emeraldLight
                          : _emerald,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),

          // Balance space for centered badge
          const SizedBox(width: 36),
        ],
      ),
    );
  }

  // ── Hero header ────────────────────────────────────────────────────
  Widget _buildHeroHeader() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          // Subtitle badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: _emerald.withValues(alpha: isDark ? 0.12 : 0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _emerald.withValues(alpha: isDark ? 0.3 : 0.4),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.auto_awesome,
                  color: isDark ? _emeraldLight : _emerald,
                  size: 14,
                ),
                const SizedBox(width: 6),
                Text(
                  'EARN PRO — COMPLETELY FREE',
                  style: TextStyle(
                    color: isDark ? _emeraldLight : _emerald,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                colors: isDark
                    ? const [Colors.white, Color(0xFFA7F3D0), Colors.white]
                    : const [_emerald, Color(0xFF0F172A), _emerald],
              ).createShader(bounds),
              child: Text(
                'Streak & Referral Rewards',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isDark ? Colors.white : cs.onSurface,
                  fontWeight: FontWeight.w900,
                  fontSize: 24,
                  letterSpacing: -0.4,
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '7-Day Streak = 15 Days Pro  •  3 Friends = 30 Days Pro',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? const Color(0xFFCBD5E1) : cs.onSurfaceVariant,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Tab bar ────────────────────────────────────────────────────────
  Widget _buildCyberTabBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? _surfaceBg
            : cs.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : cs.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: TabBar(
        controller: _tabController,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        indicator: BoxDecoration(
          gradient: const LinearGradient(colors: [_emerald, Color(0xFF059669)]),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: _emerald.withValues(alpha: 0.35), blurRadius: 14),
          ],
        ),
        labelColor: Colors.white,
        unselectedLabelColor: isDark
            ? const Color(0xFF94A3B8)
            : const Color(0xFF475569),
        labelStyle: const TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: 12.5,
        ),
        tabs: const [
          Tab(
            iconMargin: EdgeInsets.zero,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.local_fire_department_rounded, size: 15),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    '7-Day Streak (15d)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Tab(
            iconMargin: EdgeInsets.zero,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.people_alt_rounded, size: 15),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Invite Friends (30d)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Loading state ──────────────────────────────────────────────────
  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _themeCardBg(context),
              shape: BoxShape.circle,
              border: Border.all(color: _emerald.withValues(alpha: 0.4)),
              boxShadow: [
                BoxShadow(
                  color: _emerald.withValues(alpha: 0.25),
                  blurRadius: 24,
                ),
              ],
            ),
            child: const FuturisticLoadingIndicator(
              color: _emeraldLight,
              strokeWidth: 3,
              radius: 18,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Loading your rewards...',
            style: TextStyle(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF94A3B8)
                  : Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════
  // TAB 1: 7-DAY STREAK
  // ══════════════════════════════════════════════════════════════════
  Widget _buildStreakTab(BuildContext context, SubscriptionTier currentTier) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final progress = _streakProgress;
    final isEligible = progress.isEligible;
    final alreadyClaimed = progress.alreadyClaimed;

    return AnimatedBuilder(
      animation: _shimmerController,
      builder: (context, _) {
        final glowPulse =
            (0.22 + (0.18 * math.sin(_shimmerController.value * 2 * math.pi)))
                .clamp(0.12, 0.45);
        final shimmerOffset = _shimmerController.value * 5.0;

        return ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
          children: [
            // ── Hero Hologram Card ────────────────────────────────
            _buildGlossyCard(
              accentColor: _emerald,
              glowPulse: glowPulse,
              shimmerOffset: shimmerOffset,
              watermarkIcon: Icons.workspace_premium_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top badges row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: _buildBadge(
                          '⚡ 15 DAYS PRO • ₹0',
                          textColor: isDark ? _emeraldLight : _emerald,
                          bgColor: _emerald.withValues(
                            alpha: isDark ? 0.18 : 0.1,
                          ),
                          borderColor: isDark
                              ? _emerald
                              : _emerald.withValues(alpha: 0.4),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildStatusBadge(alreadyClaimed, isEligible),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Icon + title row
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_emerald, Color(0xFF059669)],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: _emerald.withValues(alpha: 0.45),
                              blurRadius: 18,
                              spreadRadius: 1,
                              offset: const Offset(0, 4),
                            ),
                          ],
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.3),
                            width: 1.2,
                          ),
                        ),
                        child: const Icon(
                          Icons.local_fire_department_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '7-Day AI-Verified Streak',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 20,
                                color: isDark ? Colors.white : cs.onSurface,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Complete habits & milestones\nwith AI proof over 7 days.',
                              style: TextStyle(
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : cs.onSurfaceVariant,
                                fontSize: 12.5,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  // Claim Button
                  _buildClaimButton(isEligible, alreadyClaimed),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── Section header ────────────────────────────────────
            _buildSectionHeader(
              icon: Icons.checklist_rounded,
              label: 'Verification Checklist',
              color: _emeraldLight,
            ),
            const SizedBox(height: 12),

            // ── Progress tiles ────────────────────────────────────
            _buildProgressTile(
              icon: Icons.check_box_outlined,
              title: 'Day Tasks Consistency',
              subtitle: 'Max 10 tasks / week  •  AI verification required',
              current: progress.dayTasksCompleted,
              target: progress.dayTasksTarget,
              unit: 'tasks',
              accentColor: _emerald,
            ),
            const SizedBox(height: 12),
            _buildProgressTile(
              icon: Icons.calendar_view_week_rounded,
              title: 'Weekly Task Consistency',
              subtitle: '1 active task  •  5 scheduled days w/ AI proof',
              current: progress.weeklyDaysCompleted,
              target: progress.weeklyDaysTarget,
              unit: 'days',
              accentColor: _indigo,
            ),
            const SizedBox(height: 12),
            _buildProgressTile(
              icon: Icons.flag_circle_outlined,
              title: 'Goals & Bucket Milestones',
              subtitle: '1 active goal  •  3 checklist items + 1 AI completion',
              current: progress.goalsCompleted,
              target: progress.goalsTarget,
              unit: 'goals',
              accentColor: _amber,
            ),

            const SizedBox(height: 28),

            // ── CTA to plans ──────────────────────────────────────
            _buildPlansCta(currentTier),
          ],
        );
      },
    );
  }

  // ══════════════════════════════════════════════════════════════════
  // TAB 2: REFERRAL
  // ══════════════════════════════════════════════════════════════════
  Widget _buildReferralTab(
    BuildContext context,
    String referralCode,
    String referralLink,
    String username,
    String displayName,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final stats = _referralStats;
    final invitedCount = stats.totalInvited;
    final needed = stats.friendsNeededForNext;
    final friendsModulo = invitedCount % 3;

    return AnimatedBuilder(
      animation: _shimmerController,
      builder: (context, _) {
        final glowPulse =
            (0.22 + (0.18 * math.sin(_shimmerController.value * 2 * math.pi)))
                .clamp(0.12, 0.45);
        final shimmerOffset = _shimmerController.value * 5.0;

        return ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
          children: [
            // ── Hero Hologram Card ────────────────────────────────
            _buildGlossyCard(
              accentColor: _indigo,
              glowPulse: glowPulse,
              shimmerOffset: shimmerOffset,
              watermarkIcon: Icons.people_alt_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: _buildBadge(
                          '🎁 30 DAYS PRO • ₹0',
                          textColor: isDark ? _indigoLight : _indigo,
                          bgColor: _indigo.withValues(
                            alpha: isDark ? 0.18 : 0.1,
                          ),
                          borderColor: isDark
                              ? _indigo
                              : _indigo.withValues(alpha: 0.4),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '$invitedCount Friends Joined',
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : cs.onSurfaceVariant,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_indigo, Color(0xFF4F46E5)],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: _indigo.withValues(alpha: 0.45),
                              blurRadius: 18,
                              spreadRadius: 1,
                              offset: const Offset(0, 4),
                            ),
                          ],
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.3),
                            width: 1.2,
                          ),
                        ),
                        child: const Icon(
                          Icons.group_add_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Invite 3 Friends, Get 30 Days Pro',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 18,
                                color: isDark ? Colors.white : cs.onSurface,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Every 3 friends that join\nunlocks 30 days of Pro free.',
                              style: TextStyle(
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : cs.onSurfaceVariant,
                                fontSize: 12.5,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  // 3-Friend Step Tracker
                  Row(
                    children: List.generate(3, (index) {
                      final isStepDone =
                          (friendsModulo > index) ||
                          (invitedCount > 0 && friendsModulo == 0);
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: index < 2 ? 8 : 0),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              vertical: 6,
                              horizontal: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isStepDone
                                  ? _emerald.withValues(
                                      alpha: isDark ? 0.2 : 0.15,
                                    )
                                  : (isDark
                                        ? const Color(0xFF161C2C)
                                        : const Color(0xFFF1F5F9)),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isStepDone
                                    ? _emeraldLight
                                    : (isDark
                                          ? Colors.white.withValues(alpha: 0.15)
                                          : cs.outlineVariant),
                                width: isStepDone ? 1.5 : 1,
                              ),
                              boxShadow: isStepDone
                                  ? [
                                      BoxShadow(
                                        color: _emerald.withValues(alpha: 0.25),
                                        blurRadius: 10,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isStepDone
                                        ? Icons.check_circle_rounded
                                        : Icons.person_outline_rounded,
                                    size: 18,
                                    color: isStepDone
                                        ? (isDark ? _emeraldLight : _emerald)
                                        : const Color(0xFF64748B),
                                  ),
                                  const SizedBox(height: 2),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'Friend ${index + 1}',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: isStepDone
                                            ? (isDark
                                                  ? _emeraldLight
                                                  : _emerald)
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      needed == 3
                          ? 'Invite 3 friends to claim your next 30 Days Pro.'
                          : '$needed more friend${needed == 1 ? '' : 's'} needed for next 30 Days Pro.',
                      style: TextStyle(
                        color: isDark ? _indigoLight : _indigo,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── Referral credentials — combined code + link card ──
            _buildSectionHeader(
              icon: Icons.terminal_rounded,
              label: 'Your Referral Credentials',
              color: _indigoLight,
            ),
            const SizedBox(height: 14),

            // Single combined card — shows code AND link together
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _themeSurfaceBg(context),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: _indigo.withValues(alpha: 0.35),
                  width: 1.3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _indigo.withValues(alpha: 0.12),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Code row ────────────────────────────────
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _indigo.withValues(alpha: isDark ? 0.15 : 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _indigo.withValues(
                              alpha: isDark ? 0.4 : 0.25,
                            ),
                          ),
                        ),
                        child: Icon(
                          Icons.tag_rounded,
                          size: 16,
                          color: isDark ? _indigoLight : _indigo,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'REFERRAL CODE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              referralCode,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: isDark ? _indigoLight : cs.onSurface,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // ── Divider ─────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 1,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.07)
                                : cs.outlineVariant.withValues(alpha: 0.5),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            '+ LINK',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.35)
                                  : cs.onSurfaceVariant.withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Container(
                            height: 1,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.07)
                                : cs.outlineVariant.withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ── Link row ────────────────────────────────
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF2563EB,
                          ).withValues(alpha: isDark ? 0.2 : 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(
                              0xFF2563EB,
                            ).withValues(alpha: isDark ? 0.45 : 0.25),
                          ),
                        ),
                        child: Icon(
                          Icons.link_rounded,
                          size: 16,
                          color: isDark
                              ? const Color(0xFF60A5FA)
                              : const Color(0xFF2563EB),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'INVITE LINK',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            InkWell(
                              onTap: () =>
                                  _copyToClipboard(referralLink, 'Invite link'),
                              borderRadius: BorderRadius.circular(4),
                              child: Text(
                                referralLink,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? const Color(0xFF60A5FA)
                                      : const Color(0xFF2563EB),
                                  decoration: TextDecoration.underline,
                                  decorationColor:
                                      (isDark
                                              ? const Color(0xFF60A5FA)
                                              : const Color(0xFF2563EB))
                                          .withValues(alpha: 0.5),
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // ── Action buttons — Copy All + Share All ───
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            final msg =
                                GamifiedRewardService.generateShareMessage(
                                  referralCode,
                                  displayName: displayName,
                                );
                            _copyToClipboard(msg, 'Invite message');
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isDark ? _indigoLight : _indigo,
                            side: BorderSide(
                              color: _indigo.withValues(
                                alpha: isDark ? 0.5 : 0.4,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.copy_all_rounded, size: 16),
                          label: const Text(
                            'Copy All',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildGradientButton(
                          label: 'Share All',
                          icon: Icons.ios_share_rounded,
                          gradient: const LinearGradient(
                            colors: [_indigo, Color(0xFF4F46E5)],
                          ),
                          glowColor: _indigo,
                          onTap: () {
                            final msg =
                                GamifiedRewardService.generateShareMessage(
                                  referralCode,
                                  displayName: displayName,
                                );
                            _shareContent(
                              msg,
                              subject: 'Join me on Time Chart!',
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // ══════════════════════════════════════════════════════════════════
  // SHARED WIDGET BUILDERS
  // ══════════════════════════════════════════════════════════════════

  Widget _buildGlossyCard({
    required Color accentColor,
    required double glowPulse,
    required double shimmerOffset,
    required IconData watermarkIcon,
    required Widget child,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        color: isDark ? _cardBg : Colors.white,
        border: Border.all(
          color: isDark
              ? accentColor.withValues(alpha: 0.75)
              : accentColor.withValues(alpha: 0.35),
          width: 1.8,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: isDark ? glowPulse : 0.1),
            blurRadius: isDark ? 40 : 20,
            spreadRadius: isDark ? 2 : 0,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.65)
                : Colors.black.withValues(alpha: 0.05),
            blurRadius: isDark ? 24 : 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            // Diagonal shimmer sweep (only dark)
            if (isDark)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(-2.5 + shimmerOffset, -1.0),
                        end: Alignment(-1.5 + shimmerOffset, 1.0),
                        colors: [
                          Colors.transparent,
                          Colors.white.withValues(alpha: 0.02),
                          Colors.white.withValues(alpha: 0.09),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // Watermark icon
            Positioned(
              right: -20,
              bottom: -20,
              child: Opacity(
                opacity: isDark ? 0.04 : 0.03,
                child: Icon(
                  watermarkIcon,
                  size: 200,
                  color: isDark ? Colors.white : accentColor,
                ),
              ),
            ),
            // Glossy top-left highlight (dark only)
            if (isDark)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  height: 1.5,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.0),
                        Colors.white.withValues(alpha: 0.25),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            Padding(padding: const EdgeInsets.all(20), child: child),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(
    String text, {
    required Color textColor,
    required Color bgColor,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w900,
          fontSize: 11,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildStatusBadge(bool alreadyClaimed, bool isEligible) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final label = alreadyClaimed
        ? 'ACTIVE'
        : (isEligible ? 'READY' : 'IN PROGRESS');
    final color = alreadyClaimed
        ? (isDark ? _emeraldLight : _emerald)
        : (isEligible
              ? (isDark ? _amberLight : _amber)
              : const Color(0xFF64748B));
    final bg = alreadyClaimed
        ? _emerald.withValues(alpha: isDark ? 0.18 : 0.1)
        : (isEligible
              ? _amber.withValues(alpha: isDark ? 0.2 : 0.12)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.07)
                    : Theme.of(context).colorScheme.surfaceContainerHighest));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.6), width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _buildClaimButton(bool isEligible, bool alreadyClaimed) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final canClaim = isEligible && !alreadyClaimed && !_isClaiming;
    final label = alreadyClaimed
        ? '15-Day Pro Currently Active'
        : (isEligible
              ? 'Claim 15 Days Pro  •  ₹0 Free'
              : 'Complete Checklist Below');
    final icon = alreadyClaimed
        ? Icons.check_circle_rounded
        : (isEligible ? Icons.bolt_rounded : Icons.lock_clock_rounded);

    return SizedBox(
      width: double.infinity,
      height: 54,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: canClaim
              ? const LinearGradient(
                  colors: [_emerald, Color(0xFF059669)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: canClaim
              ? null
              : (isDark ? const Color(0xFF161C2C) : cs.surfaceContainerHighest),
          border: Border.all(
            color: canClaim
                ? Colors.white.withValues(alpha: 0.3)
                : (isDark
                      ? Colors.white12
                      : cs.outlineVariant.withValues(alpha: 0.5)),
            width: 1.2,
          ),
          boxShadow: canClaim
              ? [
                  BoxShadow(
                    color: _emerald.withValues(alpha: 0.45),
                    blurRadius: 20,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
        ),
        child: ElevatedButton.icon(
          onPressed: canClaim ? _handleClaimStreak : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: Colors.white,
            disabledForegroundColor: isDark
                ? Colors.white38
                : cs.onSurfaceVariant.withValues(alpha: 0.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          icon: _isClaiming
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: FuturisticLoadingIndicator(
                    strokeWidth: 2.2,
                    radius: 9,
                    color: Colors.white,
                  ),
                )
              : Icon(
                  icon,
                  size: 22,
                  color: alreadyClaimed
                      ? (isDark ? _emeraldLight : _emerald)
                      : (canClaim
                            ? Colors.white
                            : (isDark ? Colors.white38 : cs.onSurfaceVariant)),
                ),
          label: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 14.5,
              color: alreadyClaimed
                  ? (isDark ? _emeraldLight : _emerald)
                  : (canClaim
                        ? Colors.white
                        : (isDark ? Colors.white38 : cs.onSurfaceVariant)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, color: isDark ? color : _indigo, size: 18),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15.5,
            color: isDark ? Colors.white : cs.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _buildProgressTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required int current,
    required int target,
    required String unit,
    required Color accentColor,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final isDone = current >= target;
    final fraction = target == 0 ? 0.0 : (current / target).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? _surfaceBg : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDone
              ? accentColor.withValues(alpha: 0.55)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : cs.outlineVariant.withValues(alpha: 0.5)),
          width: isDone ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: isDone
                ? accentColor.withValues(alpha: isDark ? 0.18 : 0.1)
                : Colors.black.withValues(alpha: isDark ? 0.0 : 0.03),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.15 : 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.4),
                    width: 1,
                  ),
                ),
                child: Icon(
                  icon,
                  color: isDark
                      ? accentColor
                      : (accentColor == _emerald
                            ? const Color(0xFF059669)
                            : accentColor),
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: isDark ? Colors.white : cs.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isDone
                                ? accentColor.withValues(
                                    alpha: isDark ? 0.18 : 0.12,
                                  )
                                : (isDark
                                      ? Colors.white.withValues(alpha: 0.07)
                                      : cs.surfaceContainerHighest),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$current / $target $unit',
                              style: TextStyle(
                                color: isDone
                                    ? (isDark
                                          ? accentColor
                                          : const Color(0xFF059669))
                                    : (isDark
                                          ? const Color(0xFF94A3B8)
                                          : cs.onSurfaceVariant),
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: isDark
                            ? const Color(0xFF64748B)
                            : cs.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FuturisticLinearLoadingIndicator(
            value: fraction,
            minHeight: 8,
            backgroundColor: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : cs.surfaceContainerHighest,
            color: accentColor,
            borderRadius: BorderRadius.circular(8),
          ),
        ],
      ),
    );
  }

  Widget _buildGradientButton({
    required String label,
    required IconData icon,
    required Gradient gradient,
    required Color glowColor,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: gradient,
        boxShadow: [
          BoxShadow(
            color: glowColor.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ElevatedButton.icon(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: Icon(icon, size: 16),
        label: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
      ),
    );
  }

  Widget _buildPlansCta(SubscriptionTier currentTier) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: isDark ? null : Colors.white,
        gradient: isDark
            ? LinearGradient(
                colors: [
                  _amber.withValues(alpha: 0.12),
                  _amberLight.withValues(alpha: 0.06),
                ],
              )
            : null,
        border: Border.all(
          color: isDark
              ? _amber.withValues(alpha: 0.35)
              : _amber.withValues(alpha: 0.5),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: _amber.withValues(alpha: isDark ? 0.08 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: InkWell(
        onTap: () => Plan3dCardCarouselDialog.show(
          context,
          currentTier: currentTier.dbValue,
        ),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _amber.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.bolt_rounded,
                  color: isDark ? _amberLight : _amber,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Explore Instant Passes & Plans',
                      style: TextStyle(
                        color: isDark ? Colors.white : cs.onSurface,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'From ₹9 • 1-Tap UPI Checkout',
                      style: TextStyle(
                        color: isDark ? _amberLight : const Color(0xFFD97706),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: isDark ? _amberLight : const Color(0xFFD97706),
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
