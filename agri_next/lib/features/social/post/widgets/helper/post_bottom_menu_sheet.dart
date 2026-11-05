import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:agri_next/services/powersync_service.dart';
import 'package:agri_next/widgets/app_snackbar.dart';
import 'package:agri_next/widgets/error_handler.dart';
import '../../models/post_model.dart';
import '../../providers/post_provider.dart';
import '../../../follow/providers/follow_provider.dart';

/// Post Bottom Sheet - Handles all post menu options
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
    final isOwnPost = userId == currentUserId;
    final isAd = post?.postType == PostType.advertisement;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.only(top: 8),
              width: 48,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[400],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),

            const Divider(height: 24, thickness: 1, indent: 16, endIndent: 16),

            // Own Post Options
            if (isOwnPost) ...[
              if (isAd)
                _buildMenuItem(
                  context: context,
                  icon: Icons.rocket_launch_rounded,
                  label: (post?.isAdExpired ?? false)
                      ? 'Re-Boost Advertisement'
                      : 'Extend Advertisement Boost',
                  color: const Color(0xFFF59E0B),
                  onTap: () async {
                    Navigator.pop(context);
                    AppSnackbar.info(title: 'Advertisement boosting coming soon');
                  },
                )
              else
                _buildMenuItem(
                  context: context,
                  icon: Icons.rocket_launch_rounded,
                  label: 'Boost Post (Get More Reach)',
                  color: const Color(0xFFF59E0B),
                  onTap: () async {
                    Navigator.pop(context);
                    AppSnackbar.info(title: 'Post boosting coming soon');
                  },
                ),
              _buildMenuItem(
                context: context,
                icon: (post?.isPinned ?? false)
                    ? Icons.push_pin_outlined
                    : Icons.push_pin_rounded,
                label: (post?.isPinned ?? false)
                    ? 'Unpin Post'
                    : 'Pin to Profile & Community',
                color: const Color(0xFF6366F1),
                onTap: () async {
                  Navigator.pop(context);
                  final isCurrentlyPinned = post?.isPinned ?? false;
                  final success =
                      await context.read<PostProvider>().togglePinPost(
                            postId: postId,
                            isPinned: !isCurrentlyPinned,
                          );
                  if (success) {
                    AppSnackbar.success(
                      isCurrentlyPinned
                          ? 'Post unpinned'
                          : 'Post pinned to top of profile & community! 📌',
                    );
                  }
                },
              ),
              _buildMenuItem(
                context: context,
                icon: Icons.edit_rounded,
                label: 'Edit Post',
                onTap: () {
                  Navigator.pop(context);
                  onEdit?.call();
                },
              ),
              _buildMenuItem(
                context: context,
                icon: Icons.delete_rounded,
                label: 'Delete Post',
                color: Colors.red,
                onTap: () async {
                  final confirmed = await ErrorHandler.showConfirmationDialog(
                    context,
                    title: 'Delete Post',
                    message:
                        'Are you sure you want to delete this post? This action cannot be undone.',
                    isDangerous: true,
                  );
                  if (confirmed && context.mounted) {
                    Navigator.pop(context);
                    onDelete?.call();
                  }
                },
              ),
            ],

            // Other User Options
            if (!isOwnPost) ...[
              _buildMenuItem(
                context: context,
                icon: Icons.volume_off_rounded,
                label: username.isNotEmpty ? 'Mute @$username' : 'Mute User',
                onTap: () {
                  Navigator.pop(context);
                  AppSnackbar.info(title: 'Muting coming soon');
                  onMute?.call();
                },
              ),
              _buildMenuItem(
                context: context,
                icon: Icons.subtitles_off_rounded,
                label: 'Mute Words...',
                onTap: () {
                  Navigator.pop(context);
                  AppSnackbar.info(title: 'Muted words coming soon');
                },
              ),
              _buildMenuItem(
                context: context,
                icon: Icons.flag_rounded,
                label: 'Report Post',
                color: Colors.red,
                onTap: () {
                  Navigator.pop(context);
                  if (onReport != null) {
                    onReport.call();
                  } else {
                    PostBottomSheet.showReportDialog(
                      context,
                      onSubmitted: (reason) async {
                        await context.read<PostProvider>().reportPost(
                              postId: postId,
                              reason: reason,
                            );
                      },
                    );
                  }
                },
              ),
              _buildMenuItem(
                context: context,
                icon: Icons.block_rounded,
                label: 'Block User',
                color: Colors.red,
                onTap: () async {
                  final confirmed = await ErrorHandler.showConfirmationDialog(
                    context,
                    title: 'Block User',
                    message:
                        'Block @$username? They won\'t be able to interact with you.',
                    isDangerous: true,
                  );
                  if (confirmed && context.mounted) {
                    Navigator.pop(context);
                    if (onBlock != null) {
                      onBlock.call();
                    } else {
                      await context.read<FollowProvider>().blockUser(userId);
                    }
                  }
                },
              ),
            ],

            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  static Widget _buildMenuItem({
    required BuildContext context,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    return ListTile(
      leading: Icon(
        icon,
        color: color ?? Theme.of(context).colorScheme.onSurface,
      ),
      title: Text(
        label,
        style: TextStyle(
          color: color ?? Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w500,
        ),
      ),
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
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
          return AlertDialog(
            title: const Text('Report Post'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Why are you reporting this post?'),
                const SizedBox(height: 16),
                ...reasons.map(
                  (r) => RadioGroup<String>(
                    groupValue: reason,
                    onChanged: (val) {
                      if (val != null) setState(() => reason = val);
                    },
                    child: RadioListTile<String>(
                      title: Text(r, style: const TextStyle(fontSize: 14)),
                      value: r,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  onSubmitted(reason);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Report'),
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
    if (post.post.postType == PostType.advertisement) {
      AppSnackbar.info(title: 'Advertisement editing coming soon');
      return;
    }

    if (post.post.isShared) {
      dynamic item;
      try {
        final db = PowerSyncService().db;
        final id = post.post.sourceId;
        if (id != null) {
          switch (post.post.postType.name) {
            case 'day_task':
              item = await db.getOptional(
                'SELECT * FROM day_tasks WHERE id = ?',
                [id],
              );
              break;
            case 'weekly_task':
              item = await db.getOptional(
                'SELECT * FROM weekly_tasks WHERE id = ?',
                [id],
              );
              break;
            case 'long_goal':
              item = await db.getOptional(
                'SELECT * FROM long_goals WHERE id = ?',
                [id],
              );
              break;
            case 'bucket_model':
              item = await db.getOptional(
                'SELECT * FROM bucket_models WHERE id = ?',
                [id],
              );
              break;
            case 'diary_entry':
              item = await db.getOptional(
                'SELECT * FROM diary_entries WHERE id = ?',
                [id],
              );
              break;
          }
        }
      } catch (e) {
        // ignore
      }

      if (context.mounted) {
        context.pushNamed(
          'postBGDW',
          extra: {
            'currentUserId': post.post.userId,
            'item': item,
            'postType': post.post.postType.name,
            'editPost': post.post,
          },
        );
      }
    } else {
      if (context.mounted) {
        context.pushNamed(
          'editPost',
          pathParameters: {'postId': post.post.id},
          extra: {'post': post},
        );
      }
    }
  }

  static void handleAdCta(PostModel post) {
    // Handle ad interaction
  }
}
