import 'dart:math' as math;
import 'package:flutter/material.dart';

/// ============================================================
/// AgriNext Bulletproof Responsive Design System
/// Ensures zero-overflow layouts across all device sizes:
/// Small budget phones, standard flagships, foldables & tablets.
/// ============================================================
class AppLayout {
  AppLayout._();

  // 8-Point Grid Spacing Tokens
  static const double space3xs = 2.0;
  static const double space2xs = 4.0;
  static const double spaceXs = 6.0;
  static const double spaceSm = 8.0;
  static const double spaceMd = 12.0;
  static const double spaceLg = 16.0;
  static const double spaceXl = 20.0;
  static const double space2xl = 24.0;
  static const double space3xl = 32.0;
  static const double space4xl = 48.0;

  // Optimized Gap Instances
  static const SizedBox gap2xs = SizedBox(width: space2xs, height: space2xs);
  static const SizedBox gapXs = SizedBox(width: spaceXs, height: spaceXs);
  static const SizedBox gapSm = SizedBox(width: spaceSm, height: spaceSm);
  static const SizedBox gapMd = SizedBox(width: spaceMd, height: spaceMd);
  static const SizedBox gapLg = SizedBox(width: spaceLg, height: spaceLg);
  static const SizedBox gapXl = SizedBox(width: spaceXl, height: spaceXl);
  static const SizedBox gap2xl = SizedBox(width: space2xl, height: space2xl);
  static const SizedBox gap3xl = SizedBox(width: space3xl, height: space3xl);

  // Border Radii
  static const double radiusXs = 6.0;
  static const double radiusSm = 10.0;
  static const double radiusMd = 14.0;
  static const double radiusLg = 18.0;
  static const double radiusXl = 24.0;
  static const double radiusFull = 999.0;

  // Width Breakpoints
  static const double breakpointUltraCompact = 340.0; // Small budget Androids
  static const double breakpointCompact = 380.0;      // iPhone SE / small screens
  static const double breakpointStandard = 430.0;     // Standard flagships
  static const double breakpointTablet = 600.0;       // Foldables unfolded & tablets
  static const double breakpointLargeTablet = 840.0;  // 10-12" tablets
  static const double breakpointDesktop = 1200.0;     // Large desktop screens

  // Card Aspect Ratios (Safe for zero-overflow)
  static const double cardAspectCompact = 1.35;
  static const double cardAspectStandard = 1.45;
  static const double cardAspectTablet = 1.60;
}

/// Responsive Context Extensions
extension ResponsiveContext on BuildContext {
  MediaQueryData get mq => MediaQuery.of(this);
  double get screenWidth => mq.size.width;
  double get screenHeight => mq.size.height;

  // Screen Category Checkers
  bool get isUltraCompact => screenWidth < AppLayout.breakpointUltraCompact;
  bool get isCompact => screenWidth < AppLayout.breakpointCompact;
  bool get isStandard =>
      screenWidth >= AppLayout.breakpointCompact &&
      screenWidth < AppLayout.breakpointTablet;
  bool get isTablet =>
      screenWidth >= AppLayout.breakpointTablet &&
      screenWidth < AppLayout.breakpointDesktop;
  bool get isDesktop => screenWidth >= AppLayout.breakpointDesktop;

  /// Safe clamped text scale factor (prevents extreme accessibility zoom from breaking cards)
  double get safeTextScale => math.min(mq.textScaler.scale(1.0), 1.35);

  /// Return value adaptively based on device width
  T responsive<T>({
    required T standard,
    T? compact,
    T? ultraCompact,
    T? tablet,
    T? desktop,
  }) {
    if (isDesktop && desktop != null) return desktop;
    if (isTablet && tablet != null) return tablet;
    if (isUltraCompact && ultraCompact != null) return ultraCompact;
    if (isCompact && compact != null) return compact;
    return standard;
  }

  /// Adaptive safe page horizontal padding
  EdgeInsets get pagePadding => EdgeInsets.symmetric(
        horizontal: responsive(
          standard: 16.0,
          compact: 12.0,
          ultraCompact: 8.0,
          tablet: 24.0,
          desktop: 32.0,
        ),
        vertical: responsive(
          standard: 16.0,
          compact: 12.0,
          ultraCompact: 8.0,
          tablet: 20.0,
        ),
      );

  /// Safe Grid Column Calculation for Zero Overflow
  /// Dynamically determines column count based on available screen width
  int responsiveGridColumns({double minTileWidth = 160.0}) {
    final availableWidth = screenWidth - (pagePadding.horizontal);
    final count = (availableWidth / minTileWidth).floor();
    return math.max(1, count);
  }

  /// Safe Card Aspect Ratio
  double get safeCardAspectRatio => responsive(
        standard: AppLayout.cardAspectStandard,
        compact: AppLayout.cardAspectCompact,
        ultraCompact: 1.25,
        tablet: AppLayout.cardAspectTablet,
      );
}

/// ============================================================
/// Zero-Overflow Safe Responsive UI Helpers
/// ============================================================

/// Safe Responsive Scrollable Shell
/// Wraps page content with zero-overflow guarantees on small screens
class ResponsivePageShell extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool scrollable;

  const ResponsivePageShell({
    super.key,
    required this.child,
    this.padding,
    this.scrollable = true,
  });

  @override
  Widget build(BuildContext context) {
    final effectivePadding = padding ?? context.pagePadding;

    if (!scrollable) {
      return SafeArea(
        child: Padding(
          padding: effectivePadding,
          child: child,
        ),
      );
    }

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight,
              ),
              child: Padding(
                padding: effectivePadding,
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Adaptive Row-to-Column Flex
/// Automatically displays children in a Row when space allows,
/// but falls back to Column if constrained to prevent RenderFlex overflow.
class AdaptiveFlex extends StatelessWidget {
  final List<Widget> children;
  final double breakpoint;
  final MainAxisAlignment mainAxisAlignment;
  final CrossAxisAlignment crossAxisAlignment;
  final double spacing;

  const AdaptiveFlex({
    super.key,
    required this.children,
    this.breakpoint = AppLayout.breakpointCompact,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.spacing = 8.0,
  });

  @override
  Widget build(BuildContext context) {
    final isConstrained = MediaQuery.of(context).size.width < breakpoint;

    if (isConstrained) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children
            .expand((widget) => [widget, SizedBox(height: spacing)])
            .toList()
          ..removeLast(),
      );
    }

    return Row(
      mainAxisAlignment: mainAxisAlignment,
      crossAxisAlignment: crossAxisAlignment,
      children: children
          .expand((widget) => [Expanded(child: widget), SizedBox(width: spacing)])
          .toList()
        ..removeLast(),
    );
  }
}
