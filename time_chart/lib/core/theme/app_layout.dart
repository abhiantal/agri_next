import 'package:flutter/material.dart';

/// 8-Point Grid System & Breakpoint Tokens used across Time Chart
class AppLayout {
  AppLayout._();

  // Spacing Tokens (Based on 8-point grid)
  static const double space2xs = 2.0;
  static const double spaceXs = 4.0;
  static const double spaceSm = 8.0;
  static const double spaceMd = 12.0;
  static const double spaceLg = 16.0;
  static const double spaceXl = 24.0;
  static const double space2xl = 32.0;
  static const double space3xl = 48.0;

  // Standard Gaps (Optimized instances)
  static const SizedBox gapXs = SizedBox(width: spaceXs, height: spaceXs);
  static const SizedBox gapSm = SizedBox(width: spaceSm, height: spaceSm);
  static const SizedBox gapMd = SizedBox(width: spaceMd, height: spaceMd);
  static const SizedBox gapLg = SizedBox(width: spaceLg, height: spaceLg);
  static const SizedBox gapXl = SizedBox(width: spaceXl, height: spaceXl);
  static const SizedBox gap2xl = SizedBox(width: space2xl, height: space2xl);

  // Standard Screen Width Breakpoints
  static const double compactWidth = 360.0; // Small budget phones, iPhone SE
  static const double standardWidth = 412.0; // Standard flagship smartphones
  static const double tabletWidth = 600.0; // Foldables unfolded & tablets
}

/// Helpful context extensions for clean, readable responsive code
extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;
  double get screenHeight => MediaQuery.sizeOf(this).height;

  bool get isCompact => screenWidth < AppLayout.compactWidth;
  bool get isTablet => screenWidth >= AppLayout.tabletWidth;

  /// Returns responsive value based on current device width
  T responsive<T>({required T standard, T? compact, T? tablet}) {
    if (isTablet && tablet != null) return tablet;
    if (isCompact && compact != null) return compact;
    return standard;
  }

  /// Safe horizontal padding adaptive to screen width
  EdgeInsets get pagePadding => EdgeInsets.symmetric(
    horizontal: responsive(standard: 16.0, compact: 12.0, tablet: 24.0),
    vertical: 16.0,
  );
}
