// ============================================================
// FILE: lib/user_profile/view_profile/widgets/profile_badge_widget.dart
// PURPOSE: Executive Profile Badge Icons (Avatar Overlay & Inline)
//
// Tiers:
//   1. none          -- Standard Member (renders nothing)
//   2. bronze        -- TimeChart Pro (Brushed Bronze Executive Icon)
//   3. goldCrown     -- Elite Executive (Imperial Gold Prestige Emblem)
//   4. verifiedCheck -- Verified VIP (Official Certified Gold Checkmark)
// ============================================================

import 'package:flutter/material.dart';
import '../../create_edit_profile/profile_models.dart';

/// Enum representing the official profile badges.
enum ProfileBadgeType {
  none,
  bronze, // Pro Tier (Brushed Bronze Executive Badge)
  goldCrown, // Elite Executive (Imperial Gold Prestige Badge)
  verifiedCheck, // Verified VIP (Official Certified Gold Checkmark)
}

/// Presentation mode for the badge icon.
enum BadgeDisplayVariant {
  avatarOverlay,
  inline,
  pill,
  card,
}

/// Metadata and visual properties for a profile badge icon.
class ProfileBadgeInfo {
  final ProfileBadgeType type;
  final String title;
  final IconData icon;
  final List<Color> gradientColors;
  final Color accentColor;
  final Color borderColor;
  final Color glowColor;

  const ProfileBadgeInfo({
    required this.type,
    required this.title,
    required this.icon,
    required this.gradientColors,
    required this.accentColor,
    required this.borderColor,
    required this.glowColor,
  });

  static ProfileBadgeInfo forType(ProfileBadgeType type, bool isDark) {
    switch (type) {
      case ProfileBadgeType.bronze:
        return ProfileBadgeInfo(
          type: type,
          title: 'TimeChart Pro',
          icon: Icons.bolt_rounded,
          gradientColors: isDark
              ? const [Color(0xFFE58E58), Color(0xFFC8672D), Color(0xFFA64A17)]
              : const [Color(0xFFD47A3B), Color(0xFFB5581F), Color(0xFF8F3F10)],
          accentColor: const Color(0xFFD47A3B),
          borderColor: isDark
              ? const Color(0xFFF3B48B).withValues(alpha: 0.7)
              : const Color(0xFFD47A3B).withValues(alpha: 0.6),
          glowColor: const Color(0xFFD47A3B).withValues(alpha: 0.35),
        );

      case ProfileBadgeType.goldCrown:
        return ProfileBadgeInfo(
          type: type,
          title: 'Elite Executive',
          icon: Icons.workspace_premium_rounded,
          gradientColors: isDark
              ? const [Color(0xFFFFDF79), Color(0xFFFFB300), Color(0xFFD97706)]
              : const [Color(0xFFFFD54F), Color(0xFFFFA000), Color(0xFFB45309)],
          accentColor: const Color(0xFFFFB300),
          borderColor: isDark
              ? const Color(0xFFFFE082).withValues(alpha: 0.8)
              : const Color(0xFFFFB300).withValues(alpha: 0.65),
          glowColor: const Color(0xFFFFB300).withValues(alpha: 0.4),
        );

      case ProfileBadgeType.verifiedCheck:
        return ProfileBadgeInfo(
          type: type,
          title: 'Verified VIP',
          icon: Icons.verified_rounded,
          gradientColors: isDark
              ? const [Color(0xFFFFF59D), Color(0xFFFFD54F), Color(0xFFFFB300)]
              : const [Color(0xFFFFE082), Color(0xFFFFB300), Color(0xFFF57C00)],
          accentColor: const Color(0xFFFFB300),
          borderColor: isDark
              ? const Color(0xFFFFF176).withValues(alpha: 0.8)
              : const Color(0xFFFFB300).withValues(alpha: 0.6),
          glowColor: const Color(0xFFFFB300).withValues(alpha: 0.45),
        );

      case ProfileBadgeType.none:
        return ProfileBadgeInfo(
          type: ProfileBadgeType.none,
          title: 'Member',
          icon: Icons.shield_outlined,
          gradientColors: isDark
              ? const [Color(0xFF475569), Color(0xFF334155), Color(0xFF1E293B)]
              : const [Color(0xFF94A3B8), Color(0xFF64748B), Color(0xFF475569)],
          accentColor: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          borderColor: isDark
              ? const Color(0xFF64748B).withValues(alpha: 0.7)
              : const Color(0xFF94A3B8).withValues(alpha: 0.6),
          glowColor: const Color(0xFF64748B).withValues(alpha: 0.2),
        );
    }
  }

  /// Resolves the user's active badge based on both explicit badge_type and subscription_tier.
  static ProfileBadgeType resolve(UserProfile profile) {
    // 1. Expiration check
    final isLifetime = profile.subscriptionStatus?.toLowerCase() == 'lifetime';
    final isExpired = !isLifetime &&
        profile.subscriptionExpiresAt != null &&
        profile.subscriptionExpiresAt!.isBefore(DateTime.now());

    if (isExpired) {
      return ProfileBadgeType.none;
    }

    // 2. Direct badgeType check from database
    final rawBadge = profile.badgeType?.trim().toLowerCase();
    if (rawBadge != null && rawBadge.isNotEmpty && rawBadge != 'none' && rawBadge != 'null') {
      if (rawBadge.contains('crown') ||
          rawBadge.contains('gold') ||
          rawBadge.contains('elite')) {
        return ProfileBadgeType.goldCrown;
      }
      if (rawBadge.contains('verif') ||
          rawBadge.contains('vip') ||
          rawBadge.contains('check')) {
        return ProfileBadgeType.verifiedCheck;
      }
      if (rawBadge.contains('bronze') || rawBadge.contains('pro')) {
        return ProfileBadgeType.bronze;
      }
    }

    // 3. Fallback to subscriptionTier
    return resolveFromTier(profile.subscriptionTier);
  }

  /// Resolves the badge type directly from a tier string
  static ProfileBadgeType resolveFromTier(String? tierString) {
    if (tierString == null || tierString.isEmpty) return ProfileBadgeType.none;
    final rawTier = tierString.trim().toLowerCase();
    switch (rawTier) {
      case 'vip':
      case 'creator_vip':
      case 'creatorvip':
      case 'mentor':
        return ProfileBadgeType.verifiedCheck;
      case 'ultimate':
      case 'ultimate_elite':
      case 'elite':
      case 'squad':
      case 'study_squad':
        return ProfileBadgeType.goldCrown;
      case 'pro':
      case 'pro_achiever':
      case 'crunch':
      case 'sprint':
      case 'pass_24h':
      case 'pass_7d':
        return ProfileBadgeType.bronze;
      default:
        return ProfileBadgeType.none;
    }
  }
}

/// Lightweight, executive Profile Badge Icon widget.
/// Renders an official badge icon on user avatars and next to profile display names.
class ProfileBadgeWidget extends StatelessWidget {
  final UserProfile? profile;
  final ProfileBadgeType badgeType;
  final BadgeDisplayVariant variant;
  final double size;
  final bool showNone;

  const ProfileBadgeWidget._({
    super.key,
    this.profile,
    required this.badgeType,
    required this.variant,
    this.size = 18,
    this.showNone = true,
  });

  /// Inline verified icon emblem constructed directly from subscription tier string
  factory ProfileBadgeWidget.fromTier({
    Key? key,
    required String? tier,
    double size = 18,
    bool showNone = true,
  }) {
    final badgeType = ProfileBadgeInfo.resolveFromTier(tier);
    return ProfileBadgeWidget._(
      key: key,
      profile: null,
      badgeType: badgeType,
      variant: BadgeDisplayVariant.inline,
      size: size,
      showNone: showNone,
    );
  }

  /// Badge icon overlay positioned on the profile user image / avatar
  factory ProfileBadgeWidget.avatarOverlay({
    Key? key,
    required UserProfile profile,
    double size = 24,
    bool interactive = false,
    bool isOwnProfile = false,
    bool showNone = true,
  }) {
    return ProfileBadgeWidget._(
      key: key,
      profile: profile,
      badgeType: ProfileBadgeInfo.resolve(profile),
      variant: BadgeDisplayVariant.avatarOverlay,
      size: size,
      showNone: showNone,
    );
  }

  /// Inline verified icon emblem (renders next to display names)
  factory ProfileBadgeWidget.inline({
    Key? key,
    required UserProfile profile,
    double size = 18,
    bool interactive = false,
    bool isOwnProfile = false,
    bool showNone = true,
  }) {
    return ProfileBadgeWidget._(
      key: key,
      profile: profile,
      badgeType: ProfileBadgeInfo.resolve(profile),
      variant: BadgeDisplayVariant.inline,
      size: size,
      showNone: showNone,
    );
  }

  /// Backwards-compatibility constructor: renders inline icon
  factory ProfileBadgeWidget.pill({
    Key? key,
    required UserProfile profile,
    double size = 14,
    bool interactive = false,
    bool isOwnProfile = false,
    bool showNone = true,
  }) {
    return ProfileBadgeWidget.inline(
      key: key,
      profile: profile,
      size: size,
      showNone: showNone,
    );
  }

  /// Backwards-compatibility constructor: returns empty box when none
  factory ProfileBadgeWidget.card({
    Key? key,
    required UserProfile profile,
    bool isOwnProfile = false,
    bool showNone = true,
  }) {
    return ProfileBadgeWidget._(
      key: key,
      profile: profile,
      badgeType: ProfileBadgeInfo.resolve(profile),
      variant: BadgeDisplayVariant.card,
      showNone: showNone,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!showNone && badgeType == ProfileBadgeType.none) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final info = ProfileBadgeInfo.forType(badgeType, isDark);

    switch (variant) {
      case BadgeDisplayVariant.avatarOverlay:
        return _buildAvatarOverlay(context, info);
      case BadgeDisplayVariant.inline:
      case BadgeDisplayVariant.pill:
        return _buildInline(context, info);
      case BadgeDisplayVariant.card:
        return const SizedBox.shrink();
    }
  }

  /// Pinned badge icon on the profile user image / avatar with clean surface boundary ring
  Widget _buildAvatarOverlay(BuildContext context, ProfileBadgeInfo info) {
    final theme = Theme.of(context);
    final isVerified = info.type == ProfileBadgeType.verifiedCheck;

    Widget badgeContent;
    if (isVerified) {
      // Official multi-point verified seal with crisp white checkmark cut-out
      badgeContent = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: info.glowColor,
              blurRadius: 4,
              spreadRadius: 0.5,
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: size * 0.52,
              height: size * 0.52,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
              ),
            ),
            Icon(
              Icons.verified_rounded,
              size: size,
              color: info.accentColor,
            ),
          ],
        ),
      );
    } else {
      // Executive circular metallic medallion (Elite / Pro)
      badgeContent = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: info.gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: info.borderColor,
            width: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: info.glowColor,
              blurRadius: 5,
              spreadRadius: 0.5,
            ),
          ],
        ),
        child: Center(
          child: Icon(
            info.icon,
            size: size * 0.60,
            color: Colors.white,
          ),
        ),
      );
    }

    // Outer surface border ring to cleanly separate the icon from the user image
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 4,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      child: Tooltip(
        message: info.title,
        child: badgeContent,
      ),
    );
  }

  /// Inline verified icon emblem (renders next to display names)
  Widget _buildInline(BuildContext context, ProfileBadgeInfo info) {
    final isVerified = info.type == ProfileBadgeType.verifiedCheck;

    Widget emblem;
    if (isVerified) {
      emblem = SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: size * 0.52,
              height: size * 0.52,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
              ),
            ),
            Icon(
              Icons.verified_rounded,
              size: size,
              color: info.accentColor,
            ),
          ],
        ),
      );
    } else {
      emblem = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: info.gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: info.borderColor,
            width: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: info.glowColor,
              blurRadius: 4,
              spreadRadius: 0.5,
            ),
          ],
        ),
        child: Center(
          child: Icon(
            info.icon,
            size: size * 0.60,
            color: Colors.white,
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: 5),
      child: Tooltip(
        message: info.title,
        child: emblem,
      ),
    );
  }
}

/// Top-level helper function to build the profile badge icon.
/// Supports both inline display (next to names) and avatar overlay (on user photo).
Widget buildProfileBadgeIcon(
  UserProfile profile, {
  double size = 18,
  bool isAvatar = false,
  BuildContext? context,
  bool isOwnProfile = false,
  bool showNone = true,
}) {
  if (isAvatar) {
    return ProfileBadgeWidget.avatarOverlay(
      profile: profile,
      size: size,
      isOwnProfile: isOwnProfile,
      showNone: showNone,
    );
  }
  return ProfileBadgeWidget.inline(
    profile: profile,
    size: size,
    isOwnProfile: isOwnProfile,
    showNone: showNone,
  );
}

