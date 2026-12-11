// ============================================================
// FILE: lib/subscription/widgets/post_advertisement_plan_screen.dart
// PURPOSE: Ultra-premium full-screen Boost Packages screen.
//          Full-screen obsidian/glass aesthetic matching subscription_plan_screen.
// ============================================================

import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/subscription_models.dart';
import '../services/subscription_service.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/logger.dart';
import '../../widgets/futuristic_loading_indicator.dart';

typedef PostAdvertisementBottomSheet = PostAdvertisementPlanScreen;

class PostAdvertisementPlanScreen extends StatefulWidget {
  final String? targetId;
  final String targetTitle;
  final ValueChanged<String>? onBoostPurchased;

  const PostAdvertisementPlanScreen({
    super.key,
    this.targetId,
    required this.targetTitle,
    this.onBoostPurchased,
  });

  /// Opens the screen as a full-screen push route.
  static Future<String?> show(
    BuildContext context, {
    String? targetId,
    required String targetTitle,
    ValueChanged<String>? onBoostPurchased,
  }) {
    HapticFeedback.mediumImpact();
    return Navigator.of(context).push<String>(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (context, animation, secondaryAnimation) =>
            PostAdvertisementPlanScreen(
              targetId: targetId,
              targetTitle: targetTitle,
              onBoostPurchased: onBoostPurchased,
            ),
        transitionsBuilder: (context, anim, secondaryAnim, child) {
          final curved = CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutBack,
          );
          return Transform.scale(
            scale: 0.92 + (0.08 * curved.value),
            child: Opacity(opacity: anim.value.clamp(0.0, 1.0), child: child),
          );
        },
      ),
    );
  }

  @override
  State<PostAdvertisementPlanScreen> createState() =>
      _PostAdvertisementPlanScreenState();
}

class _PostAdvertisementPlanScreenState
    extends State<PostAdvertisementPlanScreen>
    with TickerProviderStateMixin {
  BoostPackage _selectedPackage = BoostPackage.weeklyBoost7d;
  bool _isProcessing = false;

  late final AnimationController _shimmerController;
  late final AnimationController _pulseController;

  final List<BoostPackage> _packages = const [
    BoostPackage.basicBoost3d,
    BoostPackage.weeklyBoost7d,
    BoostPackage.superBoost15d,
  ];

  // ── Design tokens ─────────────────────────────────────────────────
  static const _cardBg = Color(0xAD0D1220);
  static const _surfaceBg = Color(0x8C0F1424);
  static const _amber = Color(0xFFF59E0B);
  static const _amberLight = Color(0xFFFBBF24);
  static const _amberDeep = Color(0xFFD97706);
  static const _emerald = Color(0xFF10B981);
  static const _emeraldLight = Color(0xFF34D399);
  static const _indigo = Color(0xFF6366F1);
  static const _indigoLight = Color(0xFFA5B4FC);

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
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

  @override
  void dispose() {
    _shimmerController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _handlePurchaseBoost() async {
    HapticFeedback.heavyImpact();
    setState(() => _isProcessing = true);
    try {
      final res = await SubscriptionService().purchaseBoostPackage(
        context: context,
        boost: _selectedPackage,
      );
      if (!mounted) return;
      if (res.isSuccess) {
        widget.onBoostPurchased?.call(_selectedPackage.id);
        Navigator.of(context).pop(_selectedPackage.id);
      }
    } catch (e, s) {
      logE('Boost purchase error', error: e, stackTrace: s);
      if (mounted) {
        AppSnackbar.error(
          'Boost Purchase Error',
          description:
              'Payment could not be completed. Your card was not charged.',
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  // ── MAIN BUILD ──────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            color: isDark
                ? const Color(0xFF070A13).withValues(alpha: 0.88)
                : cs.surface,
            child: AnimatedBuilder(
              animation: Listenable.merge([
                _shimmerController,
                _pulseController,
              ]),
              builder: (context, _) {
                final glowPulse =
                    (0.22 +
                            (0.18 *
                                math.sin(
                                  _shimmerController.value * 2 * math.pi,
                                )))
                        .clamp(0.12, 0.45);
                final shimmerOffset = _shimmerController.value * 5.0;

                return Stack(
                  children: [
                    // ── Main content ────────────────────────────────────
                    SafeArea(
                      child: Column(
                        children: [
                          // Top bar
                          _buildTopBar(),

                          // Hero header
                          _buildHeroHeader(),

                          const SizedBox(height: 16),

                          // Scrollable content
                          Expanded(
                            child: SingleChildScrollView(
                              physics: const BouncingScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                0,
                                16,
                                120,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Section header
                                  _buildSectionHeader(
                                    icon: Icons.dashboard_customize_rounded,
                                    label: 'Select Boost Package',
                                    color: _amberLight,
                                  ),
                                  const SizedBox(height: 14),

                                  // Package cards
                                  ..._packages.map(
                                    (pkg) => _buildPackageCard(
                                      pkg,
                                      glowPulse,
                                      shimmerOffset,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // ── Pinned bottom CTA ───────────────────────────────
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: _buildBottomCTA(),
                    ),

                    // ── Processing overlay ──────────────────────────────
                    if (_isProcessing) _buildProcessingOverlay(),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // ── Top bar ────────────────────────────────────────────────────────
  Widget _buildTopBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Back button
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).pop();
            },
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : cs.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: isDark ? Colors.white : cs.onSurface,
                size: 18,
              ),
            ),
          ),

          // Centre badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: _amber.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: _amberLight.withValues(alpha: 0.5),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: _amber.withValues(alpha: 0.22),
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
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark ? _amberLight : _amberDeep,
                    boxShadow: [
                      BoxShadow(
                        color: isDark ? _amberLight : _amberDeep,
                        blurRadius: 6,
                        spreadRadius: 1.5,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'SPONSORED BOOST',
                  style: TextStyle(
                    color: isDark ? _amberLight : _amberDeep,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
          ),

          // Close button
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : cs.surfaceContainerHighest.withValues(alpha: 0.5),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : cs.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Icon(
                Icons.close_rounded,
                color: isDark ? Colors.white : cs.onSurface,
                size: 18,
              ),
            ),
          ),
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
          // Title
          FittedBox(
            fit: BoxFit.scaleDown,
            child: ShaderMask(
              shaderCallback: (bounds) => LinearGradient(
                colors: isDark
                    ? const [Colors.white, _amberLight, Colors.white]
                    : const [_amberDeep, Color(0xFF0F172A), _amberDeep],
              ).createShader(bounds),
              child: Text(
                'Supercharge Your Post',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isDark ? Colors.white : cs.onSurface,
                  fontWeight: FontWeight.w900,
                  fontSize: 26,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'Promote "${widget.targetTitle}" across Social Feeds & Explore for guaranteed reach and engagement.',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark ? const Color(0xFFCBD5E1) : cs.onSurfaceVariant,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Section header ─────────────────────────────────────────────────
  Widget _buildSectionHeader({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, color: color, size: 18),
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

  // ── Package card ───────────────────────────────────────────────────
  Widget _buildPackageCard(
    BoostPackage pkg,
    double glowPulse,
    double shimmerOffset,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final isSelected = pkg == _selectedPackage;

    // Per-package accent colours
    final Color accent;
    final Color accentLight;
    final String badge;

    switch (pkg) {
      case BoostPackage.basicBoost3d:
        accent = _indigo;
        accentLight = _indigoLight;
        badge = 'STARTER';
      case BoostPackage.weeklyBoost7d:
        accent = _amber;
        accentLight = _amberLight;
        badge = 'POPULAR';
      case BoostPackage.superBoost15d:
        accent = _emerald;
        accentLight = _emeraldLight;
        badge = 'MAX REACH';
    }

    final displayAccent = isDark
        ? accentLight
        : (accent == _amber ? _amberDeep : accent);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _selectedPackage = pkg);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            color: isSelected
                ? (isDark ? _cardBg : Colors.white)
                : (isDark
                      ? _surfaceBg.withValues(alpha: 0.75)
                      : const Color(0xFFF8FAFC)),
            border: Border.all(
              color: isSelected
                  ? (isDark ? accentLight : accent)
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : cs.outlineVariant.withValues(alpha: 0.5)),
              width: isSelected ? 2.0 : 1.0,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: accent.withValues(
                        alpha: isDark ? glowPulse : 0.14,
                      ),
                      blurRadius: 26,
                      spreadRadius: 1,
                      offset: const Offset(0, 5),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.5 : 0.05,
                      ),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.35 : 0.03,
                      ),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: Stack(
              children: [
                // Shimmer sweep on selected
                if (isSelected)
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
                              Colors.white.withValues(alpha: 0.08),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // Top edge highlight
                if (isSelected && isDark)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 1.5,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            Colors.white.withValues(alpha: 0.3),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),

                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                // Radio indicator
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isSelected
                                        ? displayAccent.withValues(
                                            alpha: isDark ? 0.2 : 0.12,
                                          )
                                        : Colors.transparent,
                                    border: Border.all(
                                      color: isSelected
                                          ? displayAccent
                                          : (isDark
                                                ? Colors.white.withValues(
                                                    alpha: 0.3,
                                                  )
                                                : cs.outlineVariant),
                                      width: isSelected ? 2.0 : 1.5,
                                    ),
                                  ),
                                  child: isSelected
                                      ? Center(
                                          child: Container(
                                            width: 10,
                                            height: 10,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: displayAccent,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: displayAccent,
                                                  blurRadius: 8,
                                                  spreadRadius: 1,
                                                ),
                                              ],
                                            ),
                                          ),
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Flexible(
                                  child: Text(
                                    pkg.title,
                                    style: TextStyle(
                                      color: isSelected
                                          ? (isDark
                                                ? Colors.white
                                                : cs.onSurface)
                                          : (isDark
                                                ? const Color(0xFFCBD5E1)
                                                : cs.onSurfaceVariant),
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // Badge pill
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(
                                      alpha: isDark ? 0.22 : 0.12,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: accent.withValues(
                                        alpha: isDark ? 0.55 : 0.4,
                                      ),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Text(
                                    badge,
                                    style: TextStyle(
                                      color: displayAccent,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Price
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '₹${pkg.priceINR}',
                                style: TextStyle(
                                  color: displayAccent,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                '/ ${pkg.duration.inDays} days',
                                style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : cs.outline,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Divider
                      Container(
                        height: 1,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.transparent,
                              isSelected
                                  ? accent.withValues(alpha: 0.4)
                                  : (isDark
                                        ? Colors.white.withValues(alpha: 0.08)
                                        : cs.outlineVariant.withValues(
                                            alpha: 0.3,
                                          )),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      // Perks list
                      ...pkg.perks.map(
                        (perk) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                margin: const EdgeInsets.only(top: 1),
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: displayAccent.withValues(alpha: 0.15),
                                ),
                                child: Icon(
                                  Icons.check_rounded,
                                  size: 12,
                                  color: displayAccent,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  perk,
                                  style: TextStyle(
                                    color: isDark
                                        ? const Color(0xFFCBD5E1)
                                        : cs.onSurface,
                                    fontSize: 13,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // 1-Tap UPI chip
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  accent.withValues(
                                    alpha: isDark ? 0.22 : 0.12,
                                  ),
                                  accent.withValues(
                                    alpha: isDark ? 0.08 : 0.04,
                                  ),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: accent.withValues(
                                  alpha: isDark ? 0.5 : 0.35,
                                ),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.bolt_rounded,
                                  size: 13,
                                  color: displayAccent,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '1-Tap UPI  •  Instant Activation',
                                  style: TextStyle(
                                    color: displayAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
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

  // ── Bottom CTA ─────────────────────────────────────────────────────
  Widget _buildBottomCTA() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: EdgeInsets.fromLTRB(
            16,
            14,
            16,
            MediaQuery.of(context).padding.bottom + 14,
          ),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF070A13).withValues(alpha: 0.88)
                : Colors.white.withValues(alpha: 0.95),
            border: Border(
              top: BorderSide(
                color: _amber.withValues(alpha: 0.35),
                width: 1.2,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: _amber.withValues(alpha: isDark ? 0.15 : 0.08),
                blurRadius: 24,
                offset: const Offset(0, -8),
              ),
            ],
          ),
          child: AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              final glow = 0.35 + (0.15 * _pulseController.value);
              return SizedBox(
                width: double.infinity,
                height: 56,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: _isProcessing
                        ? null
                        : const LinearGradient(
                            colors: [_amber, _amberDeep],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                    color: _isProcessing
                        ? (isDark ? Colors.white12 : cs.surfaceContainerHighest)
                        : null,
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.3)
                          : _amber.withValues(alpha: 0.5),
                      width: 1.2,
                    ),
                    boxShadow: _isProcessing
                        ? null
                        : [
                            BoxShadow(
                              color: _amber.withValues(alpha: glow),
                              blurRadius: 24,
                              spreadRadius: 1,
                              offset: const Offset(0, 5),
                            ),
                          ],
                  ),
                  child: ElevatedButton.icon(
                    onPressed: _isProcessing ? null : _handlePurchaseBoost,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: Colors.black87,
                      disabledForegroundColor: isDark
                          ? Colors.white38
                          : cs.onSurfaceVariant,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    icon: _isProcessing
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: FuturisticLoadingIndicator(
                              strokeWidth: 2.5,
                              radius: 10,
                              color: Colors.black,
                            ),
                          )
                        : const Icon(
                            Icons.rocket_launch_rounded,
                            size: 22,
                            color: Colors.black87,
                          ),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _isProcessing
                            ? 'Opening Secure Checkout...'
                            : 'Boost Post Now  •  ₹${_selectedPackage.priceINR} (${_selectedPackage.duration.inDays} Days)',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          color: Colors.black87,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // HIGH-AESTHETIC PROCESSING OVERLAY
  // ------------------------------------------------------------
  Widget _buildProcessingOverlay() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final pkg = _selectedPackage;
    final price = pkg.priceINR;

    final Color accent;
    switch (pkg) {
      case BoostPackage.basicBoost3d:
        accent = _indigo;
      case BoostPackage.weeklyBoost7d:
        accent = _amber;
      case BoostPackage.superBoost15d:
        accent = _emerald;
    }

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
              child: Container(
                constraints: const BoxConstraints(maxWidth: 340),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 26,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF131722)
                      : cs.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.4),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.25),
                      blurRadius: 36,
                      spreadRadius: 2,
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.6),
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
                      'Connecting to Razorpay Secure Gateway...',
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
                            : cs.surfaceContainerHighest,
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
                          Icon(Icons.stars_rounded, color: accent, size: 16),
                          const SizedBox(width: 6),
                          Text(
                            pkg.title,
                            style: TextStyle(
                              color: isDark ? Colors.white : cs.onSurface,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.none,
                            ),
                          ),
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 8),
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark ? Colors.white38 : cs.outline,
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
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(
                            0xFF10B981,
                          ).withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.bolt_rounded,
                            size: 14,
                            color: Color(0xFF10B981),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Instant 1-Tap UPI • Cards • NetBanking',
                            style: TextStyle(
                              color: Color(0xFF34D399),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.none,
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
                              : cs.outline,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '256-Bit SSL Encrypted • Powered by Razorpay',
                          style: TextStyle(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.4)
                                : cs.outline,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
