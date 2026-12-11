// ============================================================
// FILE: lib/user_profile/view_profile/widgets/user_profile_card.dart
// PURPOSE: Futuristic Executive User Profile Card (All Data Display)
// ============================================================

import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../../create_edit_profile/profile_models.dart';
import '../../../media_utility/media_display.dart';
import '../../../media_utility/universal_media_service.dart';
import '../../../widgets/futuristic_loading_indicator.dart';
import '../../../widgets/app_snackbar.dart';
import '../../../widgets/logger.dart';
import 'profile_badge_widget.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/providers/week_task_provider.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/ai_services/features/analytics/profile_action_skills_ai_service.dart';

/// A futuristic, glassmorphic profile card displaying all user profile data fields.
class UserProfileCard extends StatelessWidget {
  final UserProfile profile;
  final String? validAvatarUrl;
  final bool isOwnProfile;
  final VoidCallback? onEdit;
  final VoidCallback? onAvatarTap;
  final VoidCallback? onClose;
  final EdgeInsetsGeometry? margin;

  const UserProfileCard({
    super.key,
    required this.profile,
    this.validAvatarUrl,
    this.isOwnProfile = false,
    this.onEdit,
    this.onAvatarTap,
    this.onClose,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: margin ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          colors: isDark
              ? [
                  Color.alphaBlend(
                    colorScheme.primary.withValues(alpha: 0.10),
                    colorScheme.surface,
                  ),
                  colorScheme.surface,
                  Color.alphaBlend(
                    colorScheme.secondary.withValues(alpha: 0.05),
                    colorScheme.surface,
                  ),
                ]
              : [
                  Colors.white,
                  Color.alphaBlend(
                    colorScheme.primary.withValues(alpha: 0.03),
                    Colors.white,
                  ),
                  Color.alphaBlend(
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.50),
                    Colors.white,
                  ),
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: isDark
              ? colorScheme.primary.withValues(alpha: 0.35)
              : colorScheme.outlineVariant.withValues(alpha: 0.85),
          width: 1.2,
        ),
        boxShadow: [
          // 3D Deep Physical Drop Shadow
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.65 : 0.14),
            blurRadius: 36,
            offset: const Offset(0, 18),
            spreadRadius: -2,
          ),
          // 3D Contact Shadow
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.40 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
          // 3D Dynamic Theme Underglow (bounces light matching the active app theme!)
          BoxShadow(
            color: colorScheme.primary.withValues(alpha: isDark ? 0.28 : 0.14),
            blurRadius: 40,
            offset: const Offset(0, 22),
            spreadRadius: -4,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Futuristic 3D Cyber Banner & Hologram Avatar
                _buildCyberHeroBanner(context, isDark),

                // 2. Data Block & Profile Details
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Section 1: Account & Core Data Matrix
                      _buildSectionHeader(
                        context,
                        icon: Icons.account_circle_outlined,
                        title: 'ACCOUNT & IDENTITY DATA',
                        color: colorScheme.primary,
                      ),
                      const SizedBox(height: 12),
                      _buildAccountDataMatrix(context, isDark),
                      const SizedBox(height: 22),

                      // Section 2: Organization & Role
                      _buildSectionHeader(
                        context,
                        icon: Icons.hub_rounded,
                        title: 'ORGANIZATION & AFFILIATION',
                        color: colorScheme.secondary,
                      ),
                      const SizedBox(height: 12),
                      _buildAffiliationCard(context, isDark),
                      const SizedBox(height: 22),

                      // Section 3: Settings & System Data
                      _buildSectionHeader(
                        context,
                        icon: Icons.satellite_alt_rounded,
                        title: 'SYSTEM & ENVIRONMENT DATA',
                        color: colorScheme.tertiary,
                      ),
                      const SizedBox(height: 12),
                      _buildSystemDataMatrix(context, isDark),

                      // Edit Profile Button (if own profile)
                      if (isOwnProfile && onEdit != null) ...[
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: colorScheme.primary.withValues(
                                    alpha: isDark ? 0.40 : 0.30,
                                  ),
                                  blurRadius: 14,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: FilledButton.icon(
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                onEdit!();
                              },
                              icon: const Icon(Icons.tune_rounded, size: 18),
                              label: const Text(
                                'CUSTOMIZE PROFILE MATRIX',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  fontSize: 13,
                                ),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: colorScheme.primary,
                                foregroundColor: colorScheme.onPrimary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                elevation: 0,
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
        ),
      ),
    );
  }

  /// Builds the top holographic 3D cyber hero header with display name on top of image,
  /// 3D avatar with badge on the left, pure bio without container on the right, and 3D close button.
  Widget _buildCyberHeroBanner(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  Color.alphaBlend(
                    colorScheme.primary.withValues(alpha: 0.22),
                    colorScheme.surface,
                  ),
                  Color.alphaBlend(
                    colorScheme.secondary.withValues(alpha: 0.12),
                    colorScheme.surface,
                  ),
                  colorScheme.surface,
                ]
              : [
                  Color.alphaBlend(
                    colorScheme.primary.withValues(alpha: 0.12),
                    Colors.white,
                  ),
                  Color.alphaBlend(
                    colorScheme.secondary.withValues(alpha: 0.08),
                    Colors.white,
                  ),
                  Colors.white,
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          // Subtle Theme-Matching Grid Scanlines
          Positioned.fill(
            child: CustomPaint(
              painter: _CyberGridPainter(
                lineColor: colorScheme.primary.withValues(
                  alpha: isDark ? 0.08 : 0.04,
                ),
              ),
            ),
          ),
          // Top Right 3D Theme Hologram Flare
          Positioned(
            top: -24,
            right: -24,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    colorScheme.primary.withValues(alpha: isDark ? 0.32 : 0.18),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Hero Content
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Display Name ON TOP OF IMAGE & 3D Close Button
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  profile.displayName,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 22,
                                        letterSpacing: 0.3,
                                        color: colorScheme.onSurface,
                                      ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              ProfileBadgeWidget.inline(
                                profile: profile,
                                size: 20,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 5,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              // 3D Username Chip
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      colorScheme.primary.withValues(
                                        alpha: isDark ? 0.22 : 0.12,
                                      ),
                                      colorScheme.primary.withValues(
                                        alpha: isDark ? 0.10 : 0.05,
                                      ),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.45,
                                    ),
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: colorScheme.primary.withValues(
                                        alpha: isDark ? 0.20 : 0.10,
                                      ),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  '@${profile.username}',
                                  style: TextStyle(
                                    color: colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),

                              // 3D Live Node Chip
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFF10B981,
                                  ).withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: const Color(
                                      0xFF10B981,
                                    ).withValues(alpha: 0.40),
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(
                                        0xFF10B981,
                                      ).withValues(alpha: 0.20),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Color(0xFF10B981),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Color(0xFF10B981),
                                            blurRadius: 5,
                                            spreadRadius: 1,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    const Text(
                                      'ONLINE NODE',
                                      style: TextStyle(
                                        color: Color(0xFF10B981),
                                        fontWeight: FontWeight.w800,
                                        fontSize: 10,
                                        letterSpacing: 0.6,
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
                    if (onClose != null) ...[
                      const SizedBox(width: 10),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () {
                            HapticFeedback.lightImpact();
                            onClose!();
                          },
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: isDark
                                    ? [
                                        Color.alphaBlend(
                                          colorScheme.surfaceContainerHighest,
                                          colorScheme.surface,
                                        ),
                                        colorScheme.surface,
                                      ]
                                    : [
                                        Colors.white,
                                        colorScheme.surfaceContainerHighest,
                                      ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              border: Border.all(
                                color: colorScheme.primary.withValues(
                                  alpha: 0.50,
                                ),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: isDark ? 0.45 : 0.12,
                                  ),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                                BoxShadow(
                                  color: colorScheme.primary.withValues(
                                    alpha: 0.30,
                                  ),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: Center(
                              child: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),

                // 2. Avatar on left + Bio (WITHOUT CONTAINER) beside image
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 3D Avatar with Multi-Ring Hologram & Shield Badge
                    GestureDetector(
                      onTap: onAvatarTap,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 82,
                            height: 82,
                            padding: const EdgeInsets.all(3.0),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [
                                  colorScheme.primary,
                                  colorScheme.secondary,
                                  colorScheme.tertiary,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              boxShadow: [
                                // 3D Holographic Outer Glow
                                BoxShadow(
                                  color: colorScheme.primary.withValues(
                                    alpha: 0.50,
                                  ),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                  spreadRadius: 1,
                                ),
                                BoxShadow(
                                  color: colorScheme.secondary.withValues(
                                    alpha: 0.35,
                                  ),
                                  blurRadius: 12,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: colorScheme.surface,
                                boxShadow: [
                                  // 3D Inner Bezel Rim Shadow
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: isDark ? 0.5 : 0.15,
                                    ),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              padding: const EdgeInsets.all(2.5),
                              child: ClipOval(
                                child: validAvatarUrl != null
                                    ? Builder(
                                        builder: (context) {
                                          final url = validAvatarUrl!;
                                          return ResolvedMediaWidget(
                                            pathOrUrl: url,
                                            bucket: MediaBucket.userAvatars,
                                            builder: (resolvedUrl, isLocal) {
                                              return Image(
                                                image: isLocal
                                                    ? FileImage(
                                                            File(resolvedUrl),
                                                          )
                                                          as ImageProvider
                                                    : CachedNetworkImageProvider(
                                                        resolvedUrl,
                                                      ),
                                                width: 72,
                                                height: 72,
                                                fit: BoxFit.cover,
                                                errorBuilder:
                                                    (
                                                      context,
                                                      error,
                                                      stackTrace,
                                                    ) => _avatarFallback(
                                                      context,
                                                      isDark,
                                                    ),
                                              );
                                            },
                                            loadingBuilder: () => const Center(
                                              child: SizedBox(
                                                width: 22,
                                                height: 22,
                                                child:
                                                    FuturisticLoadingIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              ),
                                            ),
                                            errorBuilder: () => _avatarFallback(
                                              context,
                                              isDark,
                                            ),
                                          );
                                        },
                                      )
                                    : _avatarFallback(context, isDark),
                              ),
                            ),
                          ),

                          // Official Profile Badge Icon Overlay (Pinned bottom-right)
                          Positioned(
                            bottom: -1,
                            right: -1,
                            child: ProfileBadgeWidget.avatarOverlay(
                              profile: profile,
                              size: 26,
                              isOwnProfile: isOwnProfile,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Bio WITHOUT Container (Pure text with active theme color)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          (profile.about != null &&
                                  profile.about!.trim().isNotEmpty)
                              ? profile.about!
                              : 'No bio transmission provided.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.45,
                            color: isDark
                                ? colorScheme.onSurface.withValues(alpha: 0.90)
                                : colorScheme.onSurface.withValues(alpha: 0.85),
                            fontStyle:
                                (profile.about != null &&
                                    profile.about!.trim().isNotEmpty)
                                ? FontStyle.normal
                                : FontStyle.italic,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _avatarFallback(BuildContext context, bool isDark) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: 74,
      height: 74,
      color: isDark
          ? colorScheme.surfaceContainerHighest
          : const Color(0xFFE2E8F0),
      child: Icon(
        Icons.person_rounded,
        size: 38,
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }

  /// Section Header with 3D Cyber Accents
  Widget _buildSectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Color color,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxTitleWidth = (constraints.maxWidth - 52).clamp(
          40.0,
          constraints.maxWidth,
        );
        return Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.12),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Icon(icon, size: 15, color: color),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxTitleWidth),
              child: Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                  letterSpacing: 1.0,
                  color: color,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                height: 1.2,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color.withValues(alpha: 0.5), Colors.transparent],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Builds the Account & Identity Data Matrix with 3D tactile elevation
  Widget _buildAccountDataMatrix(BuildContext context, bool isDark) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark
            ? Color.alphaBlend(
                colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
                colorScheme.surface,
              )
            : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? colorScheme.outline.withValues(alpha: 0.25)
              : colorScheme.outlineVariant.withValues(alpha: 0.80),
          width: 1.0,
        ),
        boxShadow: [
          // 3D tactile elevation shadow
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.40 : 0.07),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: colorScheme.primary.withValues(alpha: isDark ? 0.08 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Username
          _buildDataRow(
            context,
            icon: Icons.alternate_email_rounded,
            label: 'USERNAME',
            value: '@${profile.username}',
            accentColor: colorScheme.primary,
            isDark: isDark,
            canCopy: true,
          ),

          // Email (private: shown and copyable only on the owner's own profile)
          if (isOwnProfile && profile.email.trim().isNotEmpty) ...[
            _buildInnerDivider(context, isDark),
            _buildDataRow(
              context,
              icon: Icons.email_outlined,
              label: 'EMAIL ADDRESS',
              value: profile.email,
              accentColor: colorScheme.primary,
              isDark: isDark,
              canCopy: true,
            ),
          ],
          _buildInnerDivider(context, isDark),

          // Address / Location
          _buildDataRow(
            context,
            icon: Icons.location_on_outlined,
            label: 'GEO ADDRESS',
            value:
                (profile.address != null && profile.address!.trim().isNotEmpty)
                ? profile.address!
                : 'Not Set',
            accentColor: colorScheme.secondary,
            isDark: isDark,
          ),
          _buildInnerDivider(context, isDark),

          // Subscription Tier (Public Badge Display)
          _buildDataRow(
            context,
            icon: Icons.workspace_premium_outlined,
            label: 'SUBSCRIPTION TIER',
            value: profile.subscriptionTier.toUpperCase(),
            accentColor: colorScheme.tertiary,
            isDark: isDark,
            trailing: ProfileBadgeWidget.fromTier(
              tier: profile.subscriptionTier,
              size: 16,
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the Organization & Affiliation Data Card with 3D tactile elevation
  Widget _buildAffiliationCard(BuildContext context, bool isDark) {
    final colorScheme = Theme.of(context).colorScheme;

    final hasOrg =
        profile.organizationName != null &&
        profile.organizationName!.trim().isNotEmpty;
    final hasRole =
        profile.organizationRole != null &&
        profile.organizationRole!.trim().isNotEmpty;
    final hasLoc =
        profile.organizationLocation != null &&
        profile.organizationLocation!.trim().isNotEmpty;

    final rows = <Widget>[];

    if (profile.isIndividual) {
      // Independent / Individual User
      rows.add(
        _buildDataRow(
          context,
          icon: Icons.person_pin_rounded,
          label: 'AFFILIATION STATUS',
          value: 'Independent Member (No Org)',
          accentColor: colorScheme.primary,
          isDark: isDark,
        ),
      );

      if (hasRole) {
        rows.add(_buildInnerDivider(context, isDark));
        rows.add(
          _buildDataRow(
            context,
            icon: Icons.tag_rounded,
            label: 'HEADLINE / FOCUS',
            value: profile.organizationRole!,
            accentColor: colorScheme.secondary,
            isDark: isDark,
          ),
        );
      } else if (isOwnProfile) {
        rows.add(_buildInnerDivider(context, isDark));
        rows.add(
          _buildDataRow(
            context,
            icon: Icons.info_outline_rounded,
            label: 'ACCOUNT TYPE',
            value: 'Personal Account',
            accentColor: colorScheme.tertiary,
            isDark: isDark,
          ),
        );
      }
    } else if (profile.isFreelancer) {
      // Freelancer / Self-Employed
      rows.add(
        _buildDataRow(
          context,
          icon: Icons.work_outline_rounded,
          label: 'AFFILIATION STATUS',
          value: 'Freelancer / Self-Employed',
          accentColor: colorScheme.secondary,
          isDark: isDark,
        ),
      );
      rows.add(_buildInnerDivider(context, isDark));
      rows.add(
        _buildDataRow(
          context,
          icon: Icons.badge_outlined,
          label: 'PROFESSIONAL SPECIALTY',
          value: hasRole ? profile.organizationRole! : 'Independent Specialist',
          accentColor: colorScheme.primary,
          isDark: isDark,
        ),
      );
      if (hasOrg) {
        rows.add(_buildInnerDivider(context, isDark));
        rows.add(
          _buildDataRow(
            context,
            icon: Icons.business_outlined,
            label: 'STUDIO / BRAND',
            value: profile.organizationName!,
            accentColor: colorScheme.secondary,
            isDark: isDark,
          ),
        );
      }
      if (hasLoc) {
        rows.add(_buildInnerDivider(context, isDark));
        rows.add(
          _buildDataRow(
            context,
            icon: Icons.near_me_outlined,
            label: 'BASE LOCATION',
            value: profile.organizationLocation!,
            accentColor: colorScheme.tertiary,
            isDark: isDark,
          ),
        );
      }
    } else if (profile.isCreator) {
      // Solo Creator / Founder
      rows.add(
        _buildDataRow(
          context,
          icon: Icons.rocket_launch_rounded,
          label: 'AFFILIATION STATUS',
          value: 'Solo Creator / Founder',
          accentColor: colorScheme.secondary,
          isDark: isDark,
        ),
      );
      rows.add(_buildInnerDivider(context, isDark));
      rows.add(
        _buildDataRow(
          context,
          icon: Icons.auto_awesome_rounded,
          label: 'CREATOR FOCUS',
          value: hasRole ? profile.organizationRole! : 'Indie Creator',
          accentColor: colorScheme.primary,
          isDark: isDark,
        ),
      );
      if (hasOrg) {
        rows.add(_buildInnerDivider(context, isDark));
        rows.add(
          _buildDataRow(
            context,
            icon: Icons.hub_rounded,
            label: 'PROJECT / STUDIO',
            value: profile.organizationName!,
            accentColor: colorScheme.secondary,
            isDark: isDark,
          ),
        );
      }
      if (hasLoc) {
        rows.add(_buildInnerDivider(context, isDark));
        rows.add(
          _buildDataRow(
            context,
            icon: Icons.near_me_outlined,
            label: 'LOCATION',
            value: profile.organizationLocation!,
            accentColor: colorScheme.tertiary,
            isDark: isDark,
          ),
        );
      }
    } else if (profile.isStudent) {
      // Student / Learner
      rows.add(
        _buildDataRow(
          context,
          icon: Icons.school_rounded,
          label: 'AFFILIATION STATUS',
          value: 'Student / Learner',
          accentColor: colorScheme.secondary,
          isDark: isDark,
        ),
      );
      rows.add(_buildInnerDivider(context, isDark));
      rows.add(
        _buildDataRow(
          context,
          icon: Icons.menu_book_rounded,
          label: 'FIELD OF STUDY',
          value: hasRole ? profile.organizationRole! : 'Student',
          accentColor: colorScheme.primary,
          isDark: isDark,
        ),
      );
      if (hasOrg) {
        rows.add(_buildInnerDivider(context, isDark));
        rows.add(
          _buildDataRow(
            context,
            icon: Icons.account_balance_rounded,
            label: 'INSTITUTION',
            value: profile.organizationName!,
            accentColor: colorScheme.secondary,
            isDark: isDark,
          ),
        );
      }
      if (hasLoc) {
        rows.add(_buildInnerDivider(context, isDark));
        rows.add(
          _buildDataRow(
            context,
            icon: Icons.near_me_outlined,
            label: 'CAMPUS LOCATION',
            value: profile.organizationLocation!,
            accentColor: colorScheme.tertiary,
            isDark: isDark,
          ),
        );
      }
    } else {
      // Standard Company / Institution
      rows.add(
        _buildDataRow(
          context,
          icon: Icons.business_outlined,
          label: 'ORGANIZATION',
          value: hasOrg ? profile.organizationName! : 'Independent / None',
          accentColor: colorScheme.secondary,
          isDark: isDark,
        ),
      );
      rows.add(_buildInnerDivider(context, isDark));
      rows.add(
        _buildDataRow(
          context,
          icon: Icons.badge_outlined,
          label: 'ORGANIZATION ROLE',
          value: hasRole
              ? profile.organizationRole!
              : (hasOrg ? 'Member' : 'Independent'),
          accentColor: colorScheme.primary,
          isDark: isDark,
        ),
      );
      if (hasLoc || hasOrg) {
        rows.add(_buildInnerDivider(context, isDark));
        rows.add(
          _buildDataRow(
            context,
            icon: Icons.near_me_outlined,
            label: 'OFFICE / CAMPUS LOCATION',
            value: hasLoc ? profile.organizationLocation! : 'Not Specified',
            accentColor: colorScheme.secondary,
            isDark: isDark,
          ),
        );
      }
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark
            ? Color.alphaBlend(
                colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
                colorScheme.surface,
              )
            : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? colorScheme.outline.withValues(alpha: 0.25)
              : colorScheme.outlineVariant.withValues(alpha: 0.80),
          width: 1.0,
        ),
        boxShadow: [
          // 3D tactile elevation shadow
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.40 : 0.07),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: colorScheme.secondary.withValues(
              alpha: isDark ? 0.08 : 0.03,
            ),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          ...rows,
          _buildInnerDivider(context, isDark),

          // Verified Skills & Action Portfolio (Derived from real completed goals & tasks)
          VerifiedActionSkillsSection(
            profile: profile,
            isOwnProfile: isOwnProfile,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  /// Builds System & Environment Data Matrix with 3D tactile elevation
  Widget _buildSystemDataMatrix(BuildContext context, bool isDark) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark
            ? Color.alphaBlend(
                colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
                colorScheme.surface,
              )
            : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? colorScheme.outline.withValues(alpha: 0.25)
              : colorScheme.outlineVariant.withValues(alpha: 0.80),
          width: 1.0,
        ),
        boxShadow: [
          // 3D tactile elevation shadow
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.40 : 0.07),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: colorScheme.tertiary.withValues(alpha: isDark ? 0.08 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Timezone
          _buildDataRow(
            context,
            icon: Icons.schedule_rounded,
            label: 'TIMEZONE',
            value: profile.timezone ?? 'Not Set',
            accentColor: colorScheme.tertiary,
            isDark: isDark,
          ),
          _buildInnerDivider(context, isDark),

          // Profile Visibility
          _buildDataRow(
            context,
            icon: Icons.visibility_outlined,
            label: 'VISIBILITY STATE',
            value: profile.isProfilePublic
                ? 'Public Profile'
                : 'Private Profile',
            accentColor: profile.isProfilePublic
                ? const Color(0xFF10B981)
                : const Color(0xFFF59E0B),
            isDark: isDark,
          ),
          _buildInnerDivider(context, isDark),

          // Direct Messaging Status
          _buildDataRow(
            context,
            icon: Icons.chat_bubble_outline_rounded,
            label: 'DIRECT CHAT ACCESS',
            value: profile.openToChat ? 'Available / Open' : 'Restricted',
            accentColor: profile.openToChat
                ? const Color(0xFF10B981)
                : colorScheme.error,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  /// Helper to build a 3D tactile data row tile with icon pill, micro-label, value, and optional copy
  Widget _buildDataRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required Color accentColor,
    required bool isDark,
    bool canCopy = false,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final effectiveOnTap =
        onTap ??
        (canCopy && value != 'Not Set'
            ? () {
                Clipboard.setData(
                  ClipboardData(text: value.replaceFirst('@', '')),
                );
                HapticFeedback.lightImpact();
                AppSnackbar.success('$label copied to clipboard');
              }
            : null);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: effectiveOnTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            // 3D Embossed Icon Pill
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    accentColor.withValues(alpha: isDark ? 0.25 : 0.18),
                    accentColor.withValues(alpha: isDark ? 0.10 : 0.06),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.40),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: accentColor.withValues(alpha: isDark ? 0.30 : 0.18),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Center(child: Icon(icon, size: 16, color: accentColor)),
            ),
            const SizedBox(width: 12),

            // Label & Value
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing,
            ] else if (canCopy && value != 'Not Set') ...[
              const SizedBox(width: 8),
              Icon(
                Icons.copy_rounded,
                size: 14,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInnerDivider(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    return Divider(
      height: 1,
      thickness: 0.6,
      indent: 56,
      endIndent: 14,
      color: theme.colorScheme.outlineVariant.withValues(
        alpha: isDark ? 0.30 : 0.50,
      ),
    );
  }
}

/// Custom painter for subtle cyber grid background lines
class _CyberGridPainter extends CustomPainter {
  final Color lineColor;

  const _CyberGridPainter({required this.lineColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.0;

    const spacing = 18.0;

    // Horizontal lines
    for (double y = 0; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }

    // Vertical lines
    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CyberGridPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}

// ============================================================
// VERIFIED ACTION SKILLS & EXPERTISE WIDGET
// ============================================================

class VerifiedActionSkillsSection extends StatefulWidget {
  final UserProfile profile;
  final bool isOwnProfile;
  final bool isDark;

  const VerifiedActionSkillsSection({
    super.key,
    required this.profile,
    required this.isOwnProfile,
    required this.isDark,
  });

  @override
  State<VerifiedActionSkillsSection> createState() =>
      _VerifiedActionSkillsSectionState();
}

class _VerifiedActionSkillsSectionState
    extends State<VerifiedActionSkillsSection> {
  final ProfileActionSkillsAIService _skillsService =
      ProfileActionSkillsAIService();

  List<VerifiedActionSkill> _aiSkills = [];
  bool _isAiLoading = false;

  @override
  void initState() {
    super.initState();
    _loadCachedSkills();
  }

  Future<void> _loadCachedSkills() async {
    final cached = await _skillsService.getCachedSkills(widget.profile.userId);
    if (mounted && cached.isNotEmpty) {
      setState(() {
        _aiSkills = cached;
      });
    }
  }

  Future<void> _identifySkillsWithAI({
    required List<LongGoalModel> goals,
    required List<DayTaskModel> dayTasks,
    required List<WeekTaskModel> weekTasks,
  }) async {
    if (goals.isEmpty && dayTasks.isEmpty && weekTasks.isEmpty) {
      AppSnackbar.warning(
        'Complete at least one task or goal to let Nova AI verify your skills.',
      );
      return;
    }

    setState(() => _isAiLoading = true);

    try {
      final skills = await _skillsService.identifySkillsWithAI(
        userId: widget.profile.userId,
        goals: goals,
        dayTasks: dayTasks,
        weekTasks: weekTasks,
      );

      if (mounted) {
        if (skills.isNotEmpty) {
          setState(() {
            _aiSkills = skills;
          });
          AppSnackbar.success(
            'Nova AI verified ${skills.length} skills from your completed proof of work!',
          );
        } else {
          AppSnackbar.error(
            'Unable to identify skills automatically. Please try again.',
          );
        }
      }
    } catch (e) {
      logE('Failed to identify skills with AI: $e');
      AppSnackbar.warning(
        'AI skill verification encountered an issue. Real skills are displayed from your tasks.',
      );
    } finally {
      if (mounted) {
        setState(() => _isAiLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    List<LongGoalModel> completedGoals = [];
    List<DayTaskModel> completedTasks = [];
    List<WeekTaskModel> completedWeekTasks = [];

    if (widget.isOwnProfile) {
      try {
        final longProvider = Provider.of<LongGoalsProvider>(
          context,
          listen: true,
        );
        completedGoals = longProvider.completedGoals;
      } catch (_) {}
      try {
        final dayProvider = Provider.of<DayTaskProvider>(context, listen: true);
        completedTasks = dayProvider.completedTasks;
      } catch (_) {}
      try {
        final weekProvider = Provider.of<WeekTaskProvider>(
          context,
          listen: true,
        );
        completedWeekTasks = weekProvider.completedTasks;
      } catch (_) {}
    }

    final hasCompletedItems =
        completedGoals.isNotEmpty ||
        completedTasks.isNotEmpty ||
        completedWeekTasks.isNotEmpty;

    // Determine skills to display
    List<VerifiedActionSkill> displayedSkills = [];
    if (_aiSkills.isNotEmpty) {
      displayedSkills = _aiSkills;
    } else if (hasCompletedItems) {
      displayedSkills = _skillsService.extractSkillsFromCompletedActions(
        completedGoals: completedGoals,
        completedTasks: completedTasks,
        completedWeekTasks: completedWeekTasks,
      );
    } else if (!widget.isOwnProfile) {
      // For other users, check if public profile carries score or badgeType
      if (widget.profile.score > 0) {
        displayedSkills.add(
          VerifiedActionSkill(
            title: 'Action Score',
            badge: '${widget.profile.score} XP Verified',
            accentColor: const Color(0xFF10B981),
          ),
        );
      }
      if (widget.profile.badgeType != null &&
          widget.profile.badgeType!.isNotEmpty) {
        displayedSkills.add(
          VerifiedActionSkill(
            title: 'Tier Badge',
            badge: widget.profile.badgeType!.toUpperCase(),
            accentColor: const Color(0xFF8B5CF6),
          ),
        );
      }
      if (widget.profile.organizationRole != null &&
          widget.profile.organizationRole!.isNotEmpty) {
        displayedSkills.add(
          VerifiedActionSkill(
            title: widget.profile.organizationRole!,
            badge: 'Verified Role',
            accentColor: const Color(0xFF6366F1),
          ),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.military_tech_rounded,
                size: 16,
                color: Color(0xFF6366F1),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'VERIFIED ACTION SKILLS & EXPERTISE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_isAiLoading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF6366F1),
                  ),
                )
              else if (widget.isOwnProfile && hasCompletedItems)
                InkWell(
                  onTap: () => _identifySkillsWithAI(
                    goals: completedGoals,
                    dayTasks: completedTasks,
                    weekTasks: completedWeekTasks,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.3),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          size: 10,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _aiSkills.isNotEmpty ? 'Refresh AI' : 'Scan with AI',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (displayedSkills.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: displayedSkills
                  .map(
                    (skill) => _buildSkillPill(
                      context,
                      title: skill.title,
                      badge: skill.badge,
                      accentColor: skill.accentColor,
                      isDark: widget.isDark,
                      isAi: skill.isAi,
                    ),
                  )
                  .toList(),
            )
          else
            _buildEmptyState(context, colorScheme, widget.isDark),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.07),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF6366F1).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.verified_user_outlined,
              size: 18,
              color: Color(0xFF6366F1),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Proof-of-Action Verification Active',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'No completed actions detected yet. Complete day tasks and goals to automatically mint verified skill badges.',
                  style: TextStyle(
                    fontSize: 10,
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSkillPill(
    BuildContext context, {
    required String title,
    required String badge,
    required Color accentColor,
    required bool isDark,
    bool isAi = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isDark
            ? Color.alphaBlend(
                accentColor.withValues(alpha: 0.12),
                const Color(0xFF1E293B),
              )
            : Color.alphaBlend(
                accentColor.withValues(alpha: 0.08),
                Colors.grey.shade100,
              ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.4 : 0.3),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isAi ? Icons.auto_awesome_rounded : Icons.verified_rounded,
            size: 11,
            color: accentColor,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: isDark ? 0.25 : 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badge,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
