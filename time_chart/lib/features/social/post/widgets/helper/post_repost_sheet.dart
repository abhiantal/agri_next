import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../../models/post_model.dart';
import '../../providers/post_provider.dart';
import '../../bottom_sheets/quote_composer_bottom_sheet.dart';

class PostRepostSheet {
  /// Displays the Repost / Quote Repost interactive bottom sheet
  static void show(BuildContext context, FeedPost feedPost) {
    HapticFeedback.lightImpact();
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final postProvider = context.read<PostProvider>();
    final currentPost =
        postProvider.getPostById(feedPost.post.id) ?? feedPost.post;
    final hasReposted = currentPost.hasReposted;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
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
                    title: 'Repost to Timeline',
                    subtitle: hasReposted
                        ? 'Manage your repost or edit quote commentary'
                        : 'Share this moment with your followers and network',
                    icon: Icons.repeat_rounded,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Actions List
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Column(
                      children: [
                        if (hasReposted) ...[
                          // Undo Repost
                          _buildOptionTile(
                            context: sheetContext,
                            icon: Icons.remove_circle_outline_rounded,
                            iconColor: colorScheme.error,
                            iconBgColor: colorScheme.errorContainer,
                            title: 'Undo Repost',
                            subtitle:
                                'Remove this post from your profile and timeline',
                            isDestructive: true,
                            onTap: () async {
                              Navigator.pop(sheetContext);
                              HapticFeedback.mediumImpact();
                              final ok = await postProvider.toggleRepost(
                                currentPost.id,
                              );
                              if (ok) {
                                AppSnackbar.info(
                                  title: 'Repost Removed',
                                  message: 'Removed from your Action Timeline.',
                                );
                              } else {
                                AppSnackbar.error('Could not remove repost');
                              }
                            },
                          ),
                          const SizedBox(height: 8),

                          // Edit Commentary
                          _buildOptionTile(
                            context: sheetContext,
                            icon: Icons.edit_note_rounded,
                            iconColor: colorScheme.secondary,
                            iconBgColor: colorScheme.secondaryContainer,
                            title: 'Edit Quote Commentary',
                            subtitle:
                                'Update your thoughts attached to this repost',
                            badge: 'EDIT',
                            onTap: () {
                              Navigator.pop(sheetContext);
                              showQuoteModal(
                                context,
                                feedPost,
                                initialQuote: currentPost.repostQuote,
                              );
                            },
                          ),
                        ] else ...[
                          // 1-Tap Instant Repost
                          _buildOptionTile(
                            context: sheetContext,
                            icon: Icons.bolt_rounded,
                            iconColor: colorScheme.primary,
                            iconBgColor: colorScheme.primaryContainer,
                            title: 'Instant Repost',
                            subtitle:
                                'Instantly share this post to your followers\' feed',
                            badge: '1-TAP',
                            onTap: () async {
                              Navigator.pop(sheetContext);
                              HapticFeedback.mediumImpact();
                              final ok = await postProvider.toggleRepost(
                                currentPost.id,
                              );
                              if (ok) {
                                AppSnackbar.success(
                                  'Reposted to Timeline',
                                  description:
                                      'Shared with your followers and network.',
                                );
                              } else {
                                AppSnackbar.error('Could not repost');
                              }
                            },
                          ),
                          const SizedBox(height: 8),

                          // Quote Repost with Commentary
                          _buildOptionTile(
                            context: sheetContext,
                            icon: Icons.format_quote_rounded,
                            iconColor: colorScheme.tertiary,
                            iconBgColor: colorScheme.tertiaryContainer,
                            title: 'Quote Repost',
                            subtitle:
                                'Add your personal thoughts, insights, or reaction',
                            badge: 'COMMENTARY',
                            onTap: () {
                              Navigator.pop(sheetContext);
                              showQuoteModal(context, feedPost);
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _buildOptionTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String subtitle,
    String? badge,
    bool isDestructive = false,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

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
          onTap();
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
                              color: colorScheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badge,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                                color: colorScheme.onSecondaryContainer,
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
                    ? colorScheme.error.withValues(alpha: 0.6)
                    : colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Displays the Quote Repost modal composer
  static void showQuoteModal(
    BuildContext context,
    FeedPost feedPost, {
    String? initialQuote,
  }) {
    QuoteComposerBottomSheet.show(
      context: context,
      feedPost: feedPost,
      initialQuote: initialQuote,
    );
  }
}
