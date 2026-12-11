import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/bar_progress_indicator.dart';
// ============================================================
// FILE: lib/user_profile/profile_widgets.dart
// Reusable UI components for profile system
// Includes: Avatar, Chips, Cards, Selectors, Progress, Forms
// ============================================================

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'profile_repository.dart';
import 'package:time_chart/widgets/logger.dart';

import 'profile_models.dart';

// ============================================================
// PROFILE AVATAR
// ============================================================

class ProfileAvatar extends StatefulWidget {
  final String? imageUrl;
  final String? fallbackText;
  final double size;
  final bool showEditButton;
  final bool isLoading;
  final double? uploadProgress;
  final VoidCallback? onTap;
  final VoidCallback? onEditTap;
  final Color? borderColor;
  final double borderWidth;
  final BoxFit fit;
  final String? userId;

  const ProfileAvatar({
    super.key,
    this.imageUrl,
    this.fallbackText,
    this.size = 100,
    this.showEditButton = false,
    this.isLoading = false,
    this.uploadProgress,
    this.onTap,
    this.onEditTap,
    this.borderColor,
    this.borderWidth = 3,
    this.fit = BoxFit.cover,
    this.userId,
  });

  /// Small avatar for lists
  factory ProfileAvatar.small({
    String? imageUrl,
    String? fallbackText,
    VoidCallback? onTap,
    String? userId,
  }) {
    return ProfileAvatar(
      imageUrl: imageUrl,
      fallbackText: fallbackText,
      size: 40,
      onTap: onTap,
      userId: userId,
    );
  }

  /// Medium avatar for cards
  factory ProfileAvatar.medium({
    String? imageUrl,
    String? fallbackText,
    VoidCallback? onTap,
    String? userId,
  }) {
    return ProfileAvatar(
      imageUrl: imageUrl,
      fallbackText: fallbackText,
      size: 64,
      onTap: onTap,
      userId: userId,
    );
  }

  /// Large avatar for profile pages
  factory ProfileAvatar.large({
    String? imageUrl,
    String? fallbackText,
    bool showEditButton = false,
    VoidCallback? onTap,
    VoidCallback? onEditTap,
    String? userId,
  }) {
    return ProfileAvatar(
      imageUrl: imageUrl,
      fallbackText: fallbackText,
      size: 120,
      showEditButton: showEditButton,
      onTap: onTap,
      onEditTap: onEditTap,
      userId: userId,
    );
  }

  /// Extra large avatar for onboarding
  factory ProfileAvatar.hero({
    String? imageUrl,
    XFile? localImage,
    String? fallbackText,
    bool isLoading = false,
    double? uploadProgress,
    VoidCallback? onTap,
    String? userId,
  }) {
    return ProfileAvatar(
      imageUrl: localImage != null ? localImage.path : imageUrl,
      fallbackText: fallbackText,
      size: 180,
      showEditButton: true,
      isLoading: isLoading,
      uploadProgress: uploadProgress,
      onTap: onTap,
      onEditTap: onTap,
      userId: userId,
    );
  }

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveBorderColor =
        widget.borderColor ?? theme.colorScheme.primary;

    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(
        children: [
          // Main Avatar Container
          Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: effectiveBorderColor,
                width: widget.borderWidth,
              ),
              boxShadow: [
                BoxShadow(
                  color: effectiveBorderColor.withValues(alpha: 0.3),
                  blurRadius: 12,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: ClipOval(
              child: IgnorePointer(child: _buildAvatarContent(context)),
            ),
          ),

          // Loading Overlay
          if (widget.isLoading ||
              (widget.uploadProgress != null && widget.uploadProgress! < 1.0))
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.5),
                ),
                child: Center(
                  child: widget.uploadProgress != null
                      ? FuturisticLoadingIndicator(
                          value: widget.uploadProgress,
                          strokeWidth: 3,
                          color: Colors.white,
                        )
                      : const FuturisticLoadingIndicator(
                          strokeWidth: 3,
                          color: Colors.white,
                        ),
                ),
              ),
            ),

          // Edit Button
          if (widget.showEditButton && !widget.isLoading)
            Positioned(
              bottom: 0,
              right: 0,
              child: GestureDetector(
                onTap: widget.onEditTap ?? widget.onTap,
                child: Container(
                  padding: EdgeInsets.all(widget.size * 0.08),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: theme.colorScheme.surface,
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.camera_alt_rounded,
                    size: widget.size * 0.15,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAvatarContent(BuildContext context) {
    return FutureBuilder<String?>(
      future: _resolveAvatarUrl(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return _buildFallback(context);
        if (snapshot.connectionState == ConnectionState.done &&
            snapshot.hasData &&
            snapshot.data != null &&
            snapshot.data!.isNotEmpty) {
          final url = snapshot.data!;
          return EnhancedMediaDisplay(
            mediaFiles: [EnhancedMediaFile.fromUrl(id: 'avatar', url: url)],
            config: MediaDisplayConfig(
              layoutMode: MediaLayoutMode.single,
              mediaBucket: MediaBucket.userAvatars,
              showDate: false,
              showFileName: false,
              showFileSize: false,
              allowDelete: false,
              allowFullScreen: false,
              enableAnimations: false,
              borderRadius: 0,
              transparentBackground: true,
            ),
          );
        }
        return _buildFallback(context);
      },
    );
  }

  Future<String?> _resolveAvatarUrl() async {
    String? url;
    if (widget.userId != null) {
      try {
        final profile = await ProfileRepository().getProfileById(
          widget.userId!,
        );
        if (profile != null &&
            profile.profileUrl != null &&
            profile.profileUrl!.isNotEmpty) {
          url = profile.profileUrl;
        }
      } catch (e) {
        logE(
          'Failed to resolve avatar url from userId in ProfileAvatar: ${widget.userId}',
          error: e,
        );
      }
    }
    if (url == null || url.isEmpty) {
      url = widget.imageUrl;
    }
    if (url == null || url.isEmpty) return null;
    return UniversalMediaService().getValidAvatarUrl(url);
  }

  Widget _buildFallback(BuildContext context) {
    final theme = Theme.of(context);
    final initials = _getInitials();

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [theme.colorScheme.primary, theme.colorScheme.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          initials,
          style: TextStyle(
            fontSize: widget.size * 0.35,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  String _getInitials() {
    if (widget.fallbackText == null || widget.fallbackText!.isEmpty) return '?';
    final parts = widget.fallbackText!.split(RegExp(r'[_\s]'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return widget.fallbackText!
        .substring(0, widget.fallbackText!.length >= 2 ? 2 : 1)
        .toUpperCase();
  }
}

// ============================================================
// PROFILE COMPLETION CARD
// ============================================================

/// Shows profile completion progress with suggestions
class ProfileCompletionCard extends StatelessWidget {
  final double completionPercentage;
  final VoidCallback? onTap;
  final bool showSuggestions;
  final UserProfile? profile;

  const ProfileCompletionCard({
    super.key,
    required this.completionPercentage,
    this.onTap,
    this.showSuggestions = true,
    this.profile,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percentage = (completionPercentage * 100).toInt();
    final isComplete = percentage >= 100;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isComplete
                ? [theme.colorScheme.primary, theme.colorScheme.secondary]
                : [
                    theme.colorScheme.primaryContainer,
                    theme.colorScheme.secondaryContainer,
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.primary.withValues(alpha: 0.2),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color:
                        (isComplete ? Colors.white : theme.colorScheme.primary)
                            .withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isComplete
                        ? Icons.check_circle_rounded
                        : Icons.person_outline_rounded,
                    color: isComplete
                        ? Colors.white
                        : theme.colorScheme.primary,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isComplete
                            ? 'Profile Complete!'
                            : 'Complete Your Profile',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isComplete
                              ? Colors.white
                              : theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isComplete
                            ? 'Great job! Your profile is fully set up.'
                            : 'Add more details to stand out',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color:
                              (isComplete
                                      ? Colors.white
                                      : theme.colorScheme.onPrimaryContainer)
                                  .withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isComplete)
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
              ],
            ),

            const SizedBox(height: 20),

            // Progress Bar
            CustomProgressIndicator(
              progress: completionPercentage,
              orientation: ProgressOrientation.horizontal,
              width: double.infinity,
              baseHeight: 12,
              maxHeightIncrease: 6,
              gradientColors: isComplete
                  ? [Colors.white, Colors.white70]
                  : [theme.colorScheme.primary, theme.colorScheme.secondary],
              borderRadius: 8,
              backgroundColor:
                  (isComplete
                          ? Colors.white
                          : theme.colorScheme.onPrimaryContainer)
                      .withValues(alpha: 0.2),
              progressBarName: '',
              progressLabelDisplay: ProgressLabelDisplay.box,
              customProgressLabel: '$percentage%',
              progressLabelBackgroundColor: isComplete
                  ? Colors.white
                  : theme.colorScheme.primary,
              progressLabelStyle: TextStyle(
                color: isComplete ? theme.colorScheme.primary : Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
              animateProgressLabel: true,
              animated: true,
            ),

            // Suggestions
            if (showSuggestions && !isComplete && profile != null) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _buildSuggestions(context),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSuggestions(BuildContext context) {
    final theme = Theme.of(context);
    final suggestions = <String>[];

    if (profile == null) return [];

    if (profile!.profileUrl == null || profile!.profileUrl!.isEmpty) {
      suggestions.add('Add photo');
    }
    if (profile!.address == null || profile!.address!.isEmpty) {
      suggestions.add('Add location');
    }
    if (!profile!.hasOrganization) {
      suggestions.add('Add organization');
    }
    if (!profile!.hasAbout) {
      suggestions.add('Add about me');
    }

    return suggestions.take(3).map((suggestion) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.primary.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: theme.colorScheme.primary.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.add_circle_outline_rounded,
              size: 14,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 6),
            Text(
              suggestion,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }).toList();
  }
}

// ============================================================
// TOGGLE CARD
// ============================================================

/// Card with toggle switch for boolean settings
class ToggleCard extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color? activeColor;
  final bool enabled;

  const ToggleCard({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.value,
    required this.onChanged,
    this.activeColor,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveActiveColor = activeColor ?? theme.colorScheme.primary;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: value
            ? effectiveActiveColor.withValues(alpha: 0.1)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: value
              ? effectiveActiveColor.withValues(alpha: 0.3)
              : theme.colorScheme.outline.withValues(alpha: 0.1),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          // Icon
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: value
                  ? effectiveActiveColor.withValues(alpha: 0.2)
                  : theme.colorScheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: value
                  ? effectiveActiveColor
                  : theme.colorScheme.onSurfaceVariant,
              size: 26,
            ),
          ),
          const SizedBox(width: 16),

          // Text
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: enabled
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),

          // Switch
          Switch.adaptive(
            value: value,
            onChanged: enabled ? onChanged : null,
            activeTrackColor: effectiveActiveColor,
          ),
        ],
      ),
    );
  }
}

// ============================================================
// SUBSCRIPTION TIER CARD
// ============================================================

/// Card for subscription tier selection
class SubscriptionTierCard extends StatelessWidget {
  final String tier;
  final String title;
  final String price;
  final List<String> features;
  final bool isSelected;
  final VoidCallback onTap;
  final String? badge;
  final IconData icon;

  const SubscriptionTierCard({
    super.key,
    required this.tier,
    required this.title,
    required this.price,
    required this.features,
    required this.isSelected,
    required this.onTap,
    this.badge,
    this.icon = Icons.star_outline_rounded,
  });

  /// Free tier
  factory SubscriptionTierCard.free({
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return SubscriptionTierCard(
      tier: 'free',
      title: 'Free',
      price: '\$0/month',
      features: const [
        'Basic task management',
        '5 user comparisons',
        'Basic analytics',
        'Community access',
      ],
      isSelected: isSelected,
      onTap: onTap,
      icon: Icons.person_outline_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(
                  colors: [
                    theme.colorScheme.primaryContainer,
                    theme.colorScheme.secondaryContainer,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected
              ? null
              : theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? theme.colorScheme.primary
                : theme.colorScheme.outline.withValues(alpha: 0.2),
            width: isSelected ? 2.5 : 1.5,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: theme.colorScheme.primary.withValues(alpha: 0.2),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                // Icon
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    color: isSelected
                        ? Colors.white
                        : theme.colorScheme.primary,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),

                // Title & Price
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (badge != null) ...[
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    theme.colorScheme.primary,
                                    theme.colorScheme.secondary,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badge!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        price,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),

                // Checkmark
                if (isSelected)
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 20),

            // Features
            ...features.map(
              (feature) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        feature,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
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
    );
  }
}

// ============================================================
// PROFILE INFO CARD
// ============================================================

/// Card displaying profile information section
class ProfileInfoCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<ProfileInfoItem> items;
  final VoidCallback? onEditTap;

  const ProfileInfoCard({
    super.key,
    required this.title,
    required this.icon,
    required this.items,
    this.onEditTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: theme.colorScheme.primary, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (onEditTap != null)
                IconButton(
                  onPressed: onEditTap,
                  icon: const Icon(Icons.edit_rounded),
                  iconSize: 20,
                  color: theme.colorScheme.primary,
                ),
            ],
          ),

          if (items.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 16),

            // Items
            ...items.asMap().entries.map((entry) {
              final isLast = entry.key == items.length - 1;
              return Padding(
                padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
                child: entry.value,
              );
            }),
          ],
        ],
      ),
    );
  }
}

/// Single info item for ProfileInfoCard
class ProfileInfoItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final Color? valueColor;

  const ProfileInfoItem({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: valueColor ?? theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================
// FEATURE ITEM
// ============================================================

/// Feature highlight item for welcome/info screen
class FeatureItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final Color? iconColor;

  const FeatureItem({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveIconColor = iconColor ?? theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: effectiveIconColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: effectiveIconColor, size: 28),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// SECTION HEADER
// ============================================================

/// Section header with optional action button
class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onActionTap;
  final IconData? actionIcon;

  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onActionTap,
    this.actionIcon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (actionLabel != null || actionIcon != null)
            TextButton.icon(
              onPressed: onActionTap,
              icon: Icon(actionIcon ?? Icons.arrow_forward_rounded, size: 18),
              label: Text(actionLabel ?? ''),
            ),
        ],
      ),
    );
  }
}

// ============================================================
// EMPTY STATE
// ============================================================

/// Empty state placeholder
class ProfileEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onActionTap;

  const ProfileEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onActionTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(
                  alpha: 0.5,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 64, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              description,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null && onActionTap != null) ...[
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: onActionTap,
                icon: const Icon(Icons.add_rounded),
                label: Text(actionLabel!),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
// PROFILE BADGE
// ============================================================

/// Badge for subscription tier or special status
class ProfileBadge extends StatelessWidget {
  final String label;
  final Color? backgroundColor;
  final Color? textColor;
  final IconData? icon;
  final double fontSize;

  const ProfileBadge({
    super.key,
    required this.label,
    this.backgroundColor,
    this.textColor,
    this.icon,
    this.fontSize = 10,
  });

  factory ProfileBadge.free() {
    return const ProfileBadge(
      label: 'FREE',
      backgroundColor: Colors.grey,
      textColor: Colors.white,
    );
  }

  factory ProfileBadge.pro() {
    return const ProfileBadge(
      label: 'PRO',
      backgroundColor: Color(0xFF6366F1),
      textColor: Colors.white,
      icon: Icons.star_rounded,
    );
  }

  factory ProfileBadge.elite() {
    return const ProfileBadge(
      label: 'ELITE',
      backgroundColor: Color(0xFFF59E0B),
      textColor: Colors.white,
      icon: Icons.diamond_rounded,
    );
  }

  factory ProfileBadge.influencer() {
    return const ProfileBadge(
      label: 'INFLUENCER',
      backgroundColor: Color(0xFFEC4899),
      textColor: Colors.white,
      icon: Icons.verified_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bgColor = backgroundColor ?? theme.colorScheme.primary;
    final fgColor = textColor ?? Colors.white;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
            color: bgColor.withValues(alpha: 0.3),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: fontSize + 2, color: fgColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: fgColor,
              fontSize: fontSize,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// LOADING SKELETON
// ============================================================

/// Shimmer loading skeleton for profile
class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // Avatar skeleton
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(height: 24),

          // Name skeleton
          Container(
            width: 160,
            height: 24,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 12),

          // Email skeleton
          Container(
            width: 200,
            height: 16,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          const SizedBox(height: 32),

          // Card skeletons
          for (int i = 0; i < 3; i++) ...[
            Container(
              width: double.infinity,
              height: 100,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}
