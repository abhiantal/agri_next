import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../../../../../services/powersync_service.dart';
import '../../../../../widgets/app_snackbar.dart';
import '../../../../../widgets/error_handler.dart';
import '../../models/post_model.dart';
import '../../providers/post_provider.dart';
import '../../../../../subscription/models/subscription_models.dart';
import '../../../../../subscription/screens/post_advertisement_plan_screen.dart';
import '../../../../../subscription/services/entitlement_guard.dart';
import '../../../../../user_settings/providers/settings_provider.dart';
import '../../../../../user_settings/bottom_sheets/muted_words_bottom_sheet.dart';
import '../../../follow/providers/follow_provider.dart';
import '../../../../../widgets/logger.dart';

/// Post Bottom Sheet - Handles all post menu options with app-standard design.
class PostBottomSheet {
  static void show({
    required BuildContext context,
    required String postId,
    required String userId,
    required String currentUserId,
    required String username,
    PostModel? post,
    required VoidCallback? onEdit,
    required VoidCallback? onDelete,
    required VoidCallback? onShare,
    required VoidCallback? onReport,
    required VoidCallback? onBlock,
    required VoidCallback? onCopyLink,
    VoidCallback? onMute,
  }) {
    HapticFeedback.lightImpact();
    final isOwnPost = userId == currentUserId;
    final isAd = post?.postType == PostType.advertisement;
    final settings = context.read<SettingsProvider>();
    final isMuted =
        settings.isAccountMuted(username) || settings.isAccountMuted(userId);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (sheetContext) => ClipRRect(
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
                  title: 'Post Options',
                  subtitle: isOwnPost
                      ? 'Manage your post settings & promotion'
                      : 'Actions & moderation for @$username',
                  icon: Icons.more_horiz_rounded,
                  showDragHandle: true,
                  showDivider: true,
                ),

                // Menu items list
                Flexible(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Column(
                      children: [
                        // Own Post Options
                        if (isOwnPost) ...[
                          if (isAd)
                            _buildActionTile(
                              context: sheetContext,
                              icon: Icons.rocket_launch_rounded,
                              iconColor: colorScheme.tertiary,
                              iconBgColor: colorScheme.tertiaryContainer,
                              title: (post?.isAdExpired ?? false)
                                  ? 'Re-Boost Advertisement'
                                  : 'Extend Advertisement Boost',
                              subtitle: 'Promote this ad to more members',
                              badge: 'BOOST',
                              onTap: () async {
                                Navigator.pop(sheetContext);
                                final boostId =
                                    await PostAdvertisementBottomSheet.show(
                                      context,
                                      targetId: postId,
                                      targetTitle:
                                          post?.caption ?? 'Post Advertisement',
                                    );
                                if (boostId != null && context.mounted) {
                                  final pkg = BoostPackage.values.firstWhere(
                                    (b) => b.id == boostId,
                                    orElse: () => BoostPackage.weeklyBoost7d,
                                  );
                                  final newExpiry = DateTime.now().add(
                                    pkg.duration,
                                  );
                                  final updatedAd = AdData(
                                    id: post?.adData?.id ?? const Uuid().v4(),
                                    title: post?.caption ?? '',
                                    advertiserName:
                                        post?.adData?.advertiserName,
                                    ctaText: post?.adData?.ctaText,
                                    ctaUrl: post?.adData?.ctaUrl,
                                    expiresAt: newExpiry,
                                    boostPackageId: boostId,
                                  );
                                  final ok = await context
                                      .read<PostProvider>()
                                      .updatePost(
                                        postId: postId,
                                        adData: updatedAd,
                                        visibility: PostVisibility.public,
                                      );
                                  if (ok) {
                                    AppSnackbar.success(
                                      'Advertisement boosted for ${pkg.duration.inDays} days!',
                                    );
                                  } else {
                                    AppSnackbar.error(
                                      'Could not boost advertisement',
                                    );
                                  }
                                }
                              },
                            )
                          else
                            _buildActionTile(
                              context: sheetContext,
                              icon: Icons.rocket_launch_rounded,
                              iconColor: colorScheme.tertiary,
                              iconBgColor: colorScheme.tertiaryContainer,
                              title: 'Boost Post (Get More Reach)',
                              subtitle: 'Feature this post to wider audience',
                              badge: 'REACH',
                              onTap: () async {
                                Navigator.pop(sheetContext);
                                final boostId =
                                    await PostAdvertisementBottomSheet.show(
                                      context,
                                      targetId: postId,
                                      targetTitle:
                                          post?.caption ?? 'Post Advertisement',
                                    );
                                if (boostId != null && context.mounted) {
                                  final pkg = BoostPackage.values.firstWhere(
                                    (b) => b.id == boostId,
                                    orElse: () => BoostPackage.weeklyBoost7d,
                                  );
                                  final newExpiry = DateTime.now().add(
                                    pkg.duration,
                                  );
                                  final updatedAd = AdData(
                                    id: const Uuid().v4(),
                                    title: post?.caption ?? '',
                                    advertiserName: username,
                                    expiresAt: newExpiry,
                                    boostPackageId: boostId,
                                  );
                                  final ok = await context
                                      .read<PostProvider>()
                                      .updatePost(
                                        postId: postId,
                                        adData: updatedAd,
                                        visibility: PostVisibility.public,
                                      );
                                  if (ok) {
                                    AppSnackbar.success(
                                      'Post boosted successfully for ${pkg.duration.inDays} days! 🚀',
                                    );
                                  } else {
                                    AppSnackbar.error('Could not boost post');
                                  }
                                }
                              },
                            ),
                          const SizedBox(height: 8),

                          _buildActionTile(
                            context: sheetContext,
                            icon: (post?.isPinned ?? false)
                                ? Icons.push_pin_outlined
                                : Icons.push_pin_rounded,
                            iconColor: colorScheme.primary,
                            iconBgColor: colorScheme.primaryContainer,
                            title: (post?.isPinned ?? false)
                                ? 'Unpin Post'
                                : 'Pin to Profile & Community',
                            subtitle: (post?.isPinned ?? false)
                                ? 'Remove from top of profile'
                                : 'Keep post featured at the very top',
                            onTap: () async {
                              Navigator.pop(sheetContext);
                              final isCurrentlyPinned = post?.isPinned ?? false;
                              if (!isCurrentlyPinned) {
                                if (!EntitlementGuard.canPinSocialPost(
                                  context: context,
                                )) {
                                  return;
                                }
                              }
                              final success = await context
                                  .read<PostProvider>()
                                  .togglePinPost(
                                    postId: postId,
                                    isPinned: !isCurrentlyPinned,
                                  );
                              if (success) {
                                AppSnackbar.success(
                                  isCurrentlyPinned
                                      ? 'Post unpinned'
                                      : 'Post pinned to top of profile! 📌',
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 8),

                          _buildActionTile(
                            context: sheetContext,
                            icon: Icons.edit_note_rounded,
                            iconColor: colorScheme.secondary,
                            iconBgColor: colorScheme.secondaryContainer,
                            title: 'Edit Post',
                            subtitle: 'Modify caption, visibility, or content',
                            onTap: () {
                              Navigator.pop(sheetContext);
                              onEdit?.call();
                            },
                          ),
                          const SizedBox(height: 8),

                          if (onCopyLink != null) ...[
                            _buildActionTile(
                              context: sheetContext,
                              icon: Icons.link_rounded,
                              iconColor: colorScheme.primary,
                              iconBgColor: colorScheme.primaryContainer,
                              title: 'Copy Post Link',
                              subtitle: 'Copy link to clipboard',
                              onTap: () {
                                Navigator.pop(sheetContext);
                                onCopyLink.call();
                              },
                            ),
                            const SizedBox(height: 8),
                          ],

                          if (onShare != null) ...[
                            _buildActionTile(
                              context: sheetContext,
                              icon: Icons.share_rounded,
                              iconColor: colorScheme.secondary,
                              iconBgColor: colorScheme.secondaryContainer,
                              title: 'Share Post',
                              subtitle: 'Send to direct message or other apps',
                              onTap: () {
                                Navigator.pop(sheetContext);
                                onShare.call();
                              },
                            ),
                            const SizedBox(height: 8),
                          ],

                          _buildActionTile(
                            context: sheetContext,
                            icon: Icons.delete_outline_rounded,
                            iconColor: colorScheme.error,
                            iconBgColor: colorScheme.errorContainer,
                            title: 'Delete Post',
                            subtitle: 'Permanently remove this post',
                            isDestructive: true,
                            onTap: () async {
                              final confirmed =
                                  await ErrorHandler.showConfirmationDialog(
                                    context,
                                    title: 'Delete Post',
                                    message:
                                        'Are you sure you want to delete this post? This action cannot be undone.',
                                    isDangerous: true,
                                  );
                              if (confirmed && context.mounted) {
                                Navigator.pop(sheetContext);
                                onDelete?.call();
                              }
                            },
                          ),
                        ],

                        // Other User Options
                        if (!isOwnPost) ...[
                          _buildActionTile(
                            context: sheetContext,
                            icon: isMuted
                                ? Icons.volume_up_rounded
                                : Icons.volume_off_rounded,
                            iconColor: colorScheme.secondary,
                            iconBgColor: colorScheme.secondaryContainer,
                            title: isMuted
                                ? (username.isNotEmpty
                                      ? 'Unmute @$username'
                                      : 'Unmute User')
                                : (username.isNotEmpty
                                      ? 'Mute @$username'
                                      : 'Mute User'),
                            subtitle: isMuted
                                ? 'Resume seeing posts from this creator'
                                : 'Hide posts from this creator in your feed',
                            onTap: () async {
                              Navigator.pop(sheetContext);
                              final accToMute = username.isNotEmpty
                                  ? username
                                  : userId;
                              if (isMuted) {
                                await settings.unmuteAccount(accToMute);
                                AppSnackbar.success('Unmuted @$accToMute');
                              } else {
                                await settings.muteAccount(accToMute);
                                AppSnackbar.success(
                                  'Muted @$accToMute',
                                  description:
                                      'Posts from this account will no longer appear in your feed.',
                                );
                              }
                              onMute?.call();
                            },
                          ),
                          const SizedBox(height: 8),

                          _buildActionTile(
                            context: sheetContext,
                            icon: Icons.subtitles_off_rounded,
                            iconColor: colorScheme.tertiary,
                            iconBgColor: colorScheme.tertiaryContainer,
                            title: 'Mute Words...',
                            subtitle: 'Filter out specific topics and keywords',
                            onTap: () {
                              Navigator.pop(sheetContext);
                              MutedWordsBottomSheet.show(context);
                            },
                          ),
                          const SizedBox(height: 8),

                          if (onCopyLink != null) ...[
                            _buildActionTile(
                              context: sheetContext,
                              icon: Icons.link_rounded,
                              iconColor: colorScheme.primary,
                              iconBgColor: colorScheme.primaryContainer,
                              title: 'Copy Post Link',
                              subtitle: 'Copy link to clipboard',
                              onTap: () {
                                Navigator.pop(sheetContext);
                                onCopyLink.call();
                              },
                            ),
                            const SizedBox(height: 8),
                          ],

                          if (onShare != null) ...[
                            _buildActionTile(
                              context: sheetContext,
                              icon: Icons.share_rounded,
                              iconColor: colorScheme.secondary,
                              iconBgColor: colorScheme.secondaryContainer,
                              title: 'Share Post',
                              subtitle: 'Send to direct message or other apps',
                              onTap: () {
                                Navigator.pop(sheetContext);
                                onShare.call();
                              },
                            ),
                            const SizedBox(height: 8),
                          ],

                          _buildActionTile(
                            context: sheetContext,
                            icon: Icons.flag_rounded,
                            iconColor: colorScheme.error,
                            iconBgColor: colorScheme.errorContainer,
                            title: 'Report Post',
                            subtitle:
                                'Flag inappropriate, spam, or abusive content',
                            isDestructive: true,
                            onTap: () {
                              Navigator.pop(sheetContext);
                              if (onReport != null) {
                                onReport.call();
                              } else {
                                PostBottomSheet.showReportDialog(
                                  context,
                                  onSubmitted: (reason) async {
                                    await context
                                        .read<PostProvider>()
                                        .reportPost(
                                          postId: postId,
                                          reason: reason,
                                        );
                                  },
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 8),

                          _buildActionTile(
                            context: sheetContext,
                            icon: Icons.block_rounded,
                            iconColor: colorScheme.error,
                            iconBgColor: colorScheme.errorContainer,
                            title: 'Block User',
                            subtitle:
                                'Prevent @$username from interacting with you',
                            isDestructive: true,
                            onTap: () async {
                              final confirmed =
                                  await ErrorHandler.showConfirmationDialog(
                                    context,
                                    title: 'Block User',
                                    message:
                                        'Block @$username? They won\'t be able to interact with you.',
                                    isDangerous: true,
                                  );
                              if (confirmed && context.mounted) {
                                Navigator.pop(sheetContext);
                                if (onBlock != null) {
                                  onBlock.call();
                                } else {
                                  await context
                                      .read<FollowProvider>()
                                      .blockUser(userId);
                                }
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _buildActionTile({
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

  static void showReportDialog(
    BuildContext context, {
    required void Function(String) onSubmitted,
  }) {
    String reason = 'Spam or misleading';
    final reasons = [
      'Spam or misleading',
      'Inappropriate content',
      'Harassment or hate speech',
      'Violence or dangerous intent',
    ];
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final theme = Theme.of(context);
          return AlertDialog(
            backgroundColor: theme.colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text('Report Post'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Why are you reporting this post?',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                RadioGroup<String>(
                  groupValue: reason,
                  onChanged: (val) {
                    if (val != null) setState(() => reason = val);
                  },
                  child: Column(
                    children: reasons
                        .map(
                          (r) => RadioListTile<String>(
                            title: Text(
                              r,
                              style: const TextStyle(fontSize: 14),
                            ),
                            value: r,
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  onSubmitted(reason);
                },
                child: const Text('Submit Report'),
              ),
            ],
          );
        },
      ),
    );
  }

  static Future<void> navigateToEditPost(
    BuildContext context,
    FeedPost post,
  ) async {
    if (post.post.postType == PostType.advertisement && post.post.isAdExpired) {
      final boostId = await PostAdvertisementBottomSheet.show(
        context,
        targetId: post.post.id,
        targetTitle: post.post.caption ?? 'Advertisement',
      );
      if (boostId == null) {
        return; // User cancelled boost selection / payment
      }
      final pkg = BoostPackage.values.firstWhere(
        (b) => b.id == boostId,
        orElse: () => BoostPackage.weeklyBoost7d,
      );
      final newExpiry = DateTime.now().add(pkg.duration);
      final updatedAd = AdData(
        id: post.post.adData?.id ?? const Uuid().v4(),
        title: post.post.caption ?? '',
        advertiserName: post.post.adData?.advertiserName,
        ctaText: post.post.adData?.ctaText,
        ctaUrl: post.post.adData?.ctaUrl,
        expiresAt: newExpiry,
        boostPackageId: boostId,
      );
      if (context.mounted) {
        final updated = await context.read<PostProvider>().updatePost(
          postId: post.post.id,
          adData: updatedAd,
          visibility: PostVisibility.public,
        );
        if (!context.mounted) return;
        if (updated) {
          AppSnackbar.success(
            'Advertisement renewed & boosted for ${pkg.duration.inDays} days!',
          );
        } else {
          AppSnackbar.error('Failed to renew advertisement boost');
        }
      }
      return;
    }

    // If it's a shared BGDW item (task, goal, bucket) and source item exists locally, open PostBGDWScreen
    if (post.post.sourceId != null &&
        [
          PostType.day_task,
          PostType.weekly_task,
          PostType.long_goal,
          PostType.bucket_model,
        ].contains(post.post.postType)) {
      dynamic item;
      try {
        if (!PowerSyncService().isReady) {
          await PowerSyncService().waitForReady();
        }
        final db = PowerSyncService().db;
        final id = post.post.sourceId;
        if (id != null) {
          switch (post.post.postType) {
            case PostType.day_task:
              item = await db.getOptional(
                'SELECT * FROM day_tasks WHERE id = ?',
                [id],
              );
              break;
            case PostType.weekly_task:
              item = await db.getOptional(
                'SELECT * FROM weekly_tasks WHERE id = ?',
                [id],
              );
              break;
            case PostType.long_goal:
              item = await db.getOptional(
                'SELECT * FROM long_goals WHERE id = ?',
                [id],
              );
              break;
            case PostType.bucket_model:
              item = await db.getOptional(
                'SELECT * FROM bucket_models WHERE id = ?',
                [id],
              );
              break;
            default:
              break;
          }
        }
      } catch (e) {
        logE('Error fetching shared item', error: e);
      }

      if (item != null && context.mounted) {
        context.pushNamed(
          'postBGDW',
          extra: {
            'currentUserId': post.post.userId,
            'item': item,
            'postType': post.post.postType.name,
            'editPost': post.post,
          },
        );
        return;
      }
    }

    if (context.mounted) {
      context.push(
        '/create-post',
        extra: {'post': post.post, 'currentUserId': post.post.userId},
      );
    }
  }
}
