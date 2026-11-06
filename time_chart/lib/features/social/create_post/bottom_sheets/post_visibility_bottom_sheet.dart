import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';

/// Reusable modal bottom sheet to select post audience visibility using app theme.
class PostVisibilityBottomSheet extends StatelessWidget {
  final PostVisibility selectedVisibility;

  const PostVisibilityBottomSheet({
    super.key,
    required this.selectedVisibility,
  });

  /// Static helper to display the bottom sheet and return the chosen [PostVisibility].
  static Future<PostVisibility?> show(
    BuildContext context, {
    required PostVisibility selectedVisibility,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<PostVisibility>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) =>
          PostVisibilityBottomSheet(selectedVisibility: selectedVisibility),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final options = [
      _VisibilityOption(
        visibility: PostVisibility.public,
        title: 'Public',
        subtitle: 'Anyone on or off TimeChart can view and discover this post',
        icon: Icons.public_rounded,
        iconColor: colorScheme.primary,
        iconBgColor: colorScheme.primaryContainer,
      ),
      _VisibilityOption(
        visibility: PostVisibility.followers,
        title: 'Followers Only',
        subtitle: 'Only confirmed followers can view this in their feed',
        icon: Icons.people_alt_rounded,
        iconColor: colorScheme.secondary,
        iconBgColor: colorScheme.secondaryContainer,
      ),
      _VisibilityOption(
        visibility: PostVisibility.following,
        title: 'People You Follow',
        subtitle: 'Only accounts that you are actively following can view this',
        icon: Icons.person_pin_rounded,
        iconColor: colorScheme.tertiary,
        iconBgColor: colorScheme.tertiaryContainer,
      ),
      _VisibilityOption(
        visibility: PostVisibility.private,
        title: 'Only Me (Private)',
        subtitle: 'Only visible to you in your personal private archive',
        icon: Icons.lock_rounded,
        iconColor: colorScheme.onSurfaceVariant,
        iconBgColor: colorScheme.surfaceContainerHighest,
      ),
    ];

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Material(
        color: colorScheme.surface,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Standard Header
              StandardBottomSheetHeader(
                title: 'Post Audience',
                subtitle: 'Choose who can discover and see this post',
                icon: Icons.visibility_rounded,
                showDragHandle: true,
                showDivider: true,
              ),

              // Options List
              Flexible(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Column(
                    children: options.map((opt) {
                      final isSelected = selectedVisibility == opt.visibility;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? colorScheme.primaryContainer.withValues(
                                  alpha: 0.35,
                                )
                              : colorScheme.surfaceContainerHighest.withValues(
                                  alpha: 0.5,
                                ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected
                                ? colorScheme.primary
                                : colorScheme.outlineVariant.withValues(
                                    alpha: 0.6,
                                  ),
                            width: isSelected ? 1.5 : 1,
                          ),
                        ),
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.pop(context, opt.visibility);
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: opt.iconBgColor,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    opt.icon,
                                    color: opt.iconColor,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        opt.title,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.w600,
                                          color: isSelected
                                              ? colorScheme.primary
                                              : colorScheme.onSurface,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        opt.subtitle,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (isSelected)
                                  Icon(
                                    Icons.check_circle_rounded,
                                    color: colorScheme.primary,
                                    size: 22,
                                  )
                                else
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: colorScheme.outlineVariant,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _VisibilityOption {
  final PostVisibility visibility;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color iconBgColor;

  _VisibilityOption({
    required this.visibility,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.iconBgColor,
  });
}
