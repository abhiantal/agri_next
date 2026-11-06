// ============================================================
// FILE: lib/features/social/stories/bottom_sheets/story_options_bottom_sheet.dart
// PURPOSE: Reusable modern modal bottom sheet for Story Options & Management
// Conforms to app-standard bottom sheet design (PostBottomSheet style)
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../models/action_story_model.dart';

enum StoryOptionAction {
  addStory,
  viewAnalytics,
  copyLink,
  shareStory,
  muteUser,
  reportStory,
  deleteStory,
}

class StoryOptionsBottomSheet extends StatelessWidget {
  final ActionStoryItem story;
  final UserStoryGroup group;
  final bool isOwner;

  const StoryOptionsBottomSheet({
    super.key,
    required this.story,
    required this.group,
    required this.isOwner,
  });

  /// Static helper to display the bottom sheet and return the chosen [StoryOptionAction].
  static Future<StoryOptionAction?> show(
    BuildContext context, {
    required ActionStoryItem story,
    required UserStoryGroup group,
    required bool isOwner,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<StoryOptionAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (sheetContext) =>
          StoryOptionsBottomSheet(story: story, group: group, isOwner: isOwner),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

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
                title: isOwner ? 'Story Controls' : 'Story Options',
                subtitle: isOwner
                    ? 'Manage active story, radar telemetry & proof'
                    : 'Options & actions for @${group.username}',
                icon: isOwner ? Icons.tune_rounded : Icons.more_horiz_rounded,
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
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isOwner) ...[
                        // Add Another Story
                        _buildActionTile(
                          context: context,
                          theme: theme,
                          colorScheme: colorScheme,
                          icon: Icons.add_photo_alternate_rounded,
                          iconColor: colorScheme.primary,
                          iconBgColor: colorScheme.primaryContainer,
                          title: 'Add Another Story',
                          subtitle:
                              'Post a new photo, video, or proof of action',
                          badge: 'NEW',
                          action: StoryOptionAction.addStory,
                        ),
                        const SizedBox(height: 8),

                        // View Activity & Telemetry
                        _buildActionTile(
                          context: context,
                          theme: theme,
                          colorScheme: colorScheme,
                          icon: Icons.remove_red_eye_rounded,
                          iconColor: const Color(0xFF0284C7),
                          iconBgColor: const Color(
                            0xFF0284C7,
                          ).withValues(alpha: 0.15),
                          title: 'Viewers & Activity Radar',
                          subtitle:
                              '${story.viewsCount} viewers • Inspect real-time engagement',
                          badge: 'LIVE',
                          action: StoryOptionAction.viewAnalytics,
                        ),
                        const SizedBox(height: 8),

                        // Copy Link
                        _buildActionTile(
                          context: context,
                          theme: theme,
                          colorScheme: colorScheme,
                          icon: Icons.link_rounded,
                          iconColor: colorScheme.secondary,
                          iconBgColor: colorScheme.secondaryContainer,
                          title: 'Copy Story Link',
                          subtitle: 'Copy link to share anywhere',
                          action: StoryOptionAction.copyLink,
                        ),
                        const SizedBox(height: 8),

                        // Share Story
                        _buildActionTile(
                          context: context,
                          theme: theme,
                          colorScheme: colorScheme,
                          icon: Icons.share_rounded,
                          iconColor: colorScheme.tertiary,
                          iconBgColor: colorScheme.tertiaryContainer,
                          title: 'Share Story',
                          subtitle: 'Send this story to chats or external apps',
                          action: StoryOptionAction.shareStory,
                        ),
                        const SizedBox(height: 8),

                        // Delete Story (Destructive)
                        _buildActionTile(
                          context: context,
                          theme: theme,
                          colorScheme: colorScheme,
                          icon: Icons.delete_outline_rounded,
                          iconColor: colorScheme.error,
                          iconBgColor: colorScheme.errorContainer,
                          title: 'Delete Story',
                          subtitle:
                              'Permanently remove this story from profile & feed',
                          isDestructive: true,
                          action: StoryOptionAction.deleteStory,
                        ),
                      ] else ...[
                        // Share Story
                        _buildActionTile(
                          context: context,
                          theme: theme,
                          colorScheme: colorScheme,
                          icon: Icons.share_rounded,
                          iconColor: colorScheme.primary,
                          iconBgColor: colorScheme.primaryContainer,
                          title: 'Share Story',
                          subtitle: 'Send this story to your friends in chats',
                          action: StoryOptionAction.shareStory,
                        ),
                        const SizedBox(height: 8),

                        // Copy Link
                        _buildActionTile(
                          context: context,
                          theme: theme,
                          colorScheme: colorScheme,
                          icon: Icons.link_rounded,
                          iconColor: colorScheme.secondary,
                          iconBgColor: colorScheme.secondaryContainer,
                          title: 'Copy Story Link',
                          subtitle: 'Copy link to share outside',
                          action: StoryOptionAction.copyLink,
                        ),
                        const SizedBox(height: 8),

                        // Mute Story
                        _buildActionTile(
                          context: context,
                          theme: theme,
                          colorScheme: colorScheme,
                          icon: Icons.volume_off_rounded,
                          iconColor: colorScheme.secondary,
                          iconBgColor: colorScheme.secondaryContainer,
                          title: 'Mute @${group.username}',
                          subtitle: 'Stop seeing stories from this creator',
                          action: StoryOptionAction.muteUser,
                        ),
                        const SizedBox(height: 8),

                        // Report Story (Destructive)
                        _buildActionTile(
                          context: context,
                          theme: theme,
                          colorScheme: colorScheme,
                          icon: Icons.flag_rounded,
                          iconColor: colorScheme.error,
                          iconBgColor: colorScheme.errorContainer,
                          title: 'Report Story',
                          subtitle:
                              'Flag inappropriate, spam, or abusive content',
                          isDestructive: true,
                          action: StoryOptionAction.reportStory,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionTile({
    required BuildContext context,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String subtitle,
    required StoryOptionAction action,
    String? badge,
    bool isDestructive = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDestructive
            ? colorScheme.errorContainer.withValues(alpha: 0.25)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDestructive
              ? colorScheme.error.withValues(alpha: 0.35)
              : colorScheme.outlineVariant.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.pop(context, action);
        },
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: isDestructive
                                  ? colorScheme.error
                                  : colorScheme.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isDestructive
                                  ? colorScheme.errorContainer
                                  : colorScheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badge,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                                color: isDestructive
                                    ? colorScheme.onErrorContainer
                                    : colorScheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDestructive
                            ? colorScheme.error.withValues(alpha: 0.8)
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: isDestructive
                    ? colorScheme.error
                    : colorScheme.onSurfaceVariant,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
