import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/bucket_model/providers/bucket_provider.dart';
import 'package:time_chart/widgets/feature_info_widgets.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/features/chats/bottom_sheets/chat_picker_bottom_sheet.dart';
import 'package:time_chart/features/personal/bucket_model/widgets/bucket_calendar_widget.dart';
import 'package:time_chart/features/personal/shared_widgets/media_gallery/item_media_gallery_sheet.dart';

/// Shows a popup menu with options for managing a bucket
Future<void> showBucketOptionsMenu({
  required BuildContext context,
  required BucketModel bucket,
  required Offset position,
}) async {
  final currentUserId = Supabase.instance.client.auth.currentUser?.id;
  if (currentUserId == null || bucket.userId != currentUserId) {
    return; // Only owner can access bucket options menu
  }

  final theme = Theme.of(context);

  // 1. Check if posted (fresh from DB)
  bool isPostedRaw = bucket.socialInfo.isPosted;
  try {
    final postRepo = PostRepository();
    isPostedRaw = await postRepo.isSourcePosted(
      postType: 'bucket_model',
      sourceId: bucket.bucketId,
    );
  } catch (e) {
    logW('Failed to check bucket post status: $e');
  }

  if (!context.mounted) return;

  // Update bucket with fresh status
  final updatedBucket = bucket.copyWith(
    socialInfo: BucketSocialInfo(
      isPosted: isPostedRaw,
      visibility: bucket.socialInfo.visibility,
      postId: bucket.socialInfo.postId,
      likesCount: bucket.socialInfo.likesCount,
      commentsCount: bucket.socialInfo.commentsCount,
      sharesCount: bucket.socialInfo.sharesCount,
      postedAt: bucket.socialInfo.postedAt,
    ),
  );

  final overlayState = Overlay.maybeOf(context);
  final RenderBox? overlay = (overlayState != null && overlayState.mounted)
      ? overlayState.context.findRenderObject() as RenderBox?
      : null;
  final pos = overlay != null
      ? RelativeRect.fromLTRB(
          position.dx,
          position.dy,
          overlay.size.width - position.dx,
          overlay.size.height - position.dy,
        )
      : RelativeRect.fromLTRB(position.dx, position.dy, 0, 0);

  final value = await showMenu<String>(
    context: context,
    color: theme.colorScheme.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    position: pos,
    items: _buildMenuItems(context, updatedBucket, theme),
  );
  if (value != null && context.mounted) {
    await _handleMenuAction(context, value, updatedBucket);
  }
}

/// Widget that displays a popup menu button for bucket options
class BucketOptionsMenu extends StatelessWidget {
  final BucketModel bucket;

  const BucketOptionsMenu({super.key, required this.bucket});

  /// Builds the popup menu button
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert_rounded, color: theme.colorScheme.primary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 8,
      onSelected: (value) async => await _handleMenuAction(context, value, bucket),
      itemBuilder: (ctx) => _buildMenuItems(ctx, bucket, theme),
    );
  }
}

/// Builds the list of menu items based on the bucket state
List<PopupMenuEntry<String>> _buildMenuItems(
  BuildContext context,
  BucketModel bucket,
  ThemeData theme,
) {
  return [
    PopupMenuItem<String>(
      enabled: false,
      height: 40,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.flag_rounded,
              color: theme.colorScheme.primary,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              bucket.title,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ),

    const PopupMenuDivider(height: 8),

    _item(
      'calendar',
      Icons.calendar_today_rounded,
      'View Calendar',
      theme.colorScheme.primary,
    ),
    _item(
      'detail',
      Icons.visibility_rounded,
      'View Details',
      theme.colorScheme.primary,
    ),
    _item(
      'gallery',
      Icons.photo_library_outlined,
      'View Gallery',
      theme.colorScheme.secondary,
    ),

    const PopupMenuDivider(height: 8),

    if (bucket.metadata.bucketInsights == null) ...[
      _item(
        'finalise',
        Icons.fact_check_rounded,
        'Finalise & Evaluate',
        Colors.purpleAccent,
      ),
      const PopupMenuDivider(height: 8),
    ],

    if (!(bucket.socialInfo.isPosted)) ...[
      _item('post', Icons.public_rounded, 'Post Bucket', Colors.blue),
    ] else ...[
      _item('view_post', Icons.public_rounded, 'Show Post', Colors.blue),
      _item(
        'delete_post',
        Icons.remove_circle_outline,
        'Remove Post',
        Colors.orange,
      ),
    ],

    const PopupMenuDivider(height: 8),
    _item('share', Icons.share_rounded, 'Share Bucket', Colors.teal),

    const PopupMenuDivider(height: 8),
    _item('edit', Icons.edit_outlined, 'Edit Bucket', Colors.amber),

    const PopupMenuDivider(height: 8),
    _item('delete', Icons.delete_outline, 'Delete Bucket', Colors.red),

    const PopupMenuDivider(height: 8),
    _item(
      'how_it_works',
      Icons.help_outline_rounded,
      'How it Works',
      theme.colorScheme.tertiary,
    ),
  ];
}

/// Creates a standardized popup menu item
PopupMenuItem<String> _item(
  String value,
  IconData icon,
  String label,
  Color iconColor, {
  Color? textColor,
}) {
  return PopupMenuItem<String>(
    value: value,
    height: 44,
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: iconColor, size: 18),
        ),
        const SizedBox(width: 12),
        Text(
          label,
          style: TextStyle(
            color: textColor,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

/// Handles the selected menu action
Future<void> _handleMenuAction(
  BuildContext context,
  String action,
  BucketModel bucket,
) async {
  switch (action) {
    case 'calendar':
      _handleViewCalendar(context, bucket);
      break;
    case 'detail':
      context.pushNamed(
        'bucketDetailScreen',
        pathParameters: {'bucketId': bucket.id},
        extra: bucket,
      );
      break;
    case 'gallery':
      ItemMediaGallerySheet.show(context, bucket: bucket);
      break;
    case 'analysis':
      ErrorHandler.showInfoSnackbar('Analysis is coming soon', title: 'Info');
      break;
    case 'finalise':
      await _handleFinaliseBucket(context, bucket);
      break;
    case 'post':
      _handlePost(context, bucket);
      break;
    case 'view_post':
      _handleViewPost(context, bucket);
      break;
    case 'delete_post':
      _handleDeletePost(context, bucket);
      break;
    case 'share':
      _openShareScreen(context, bucket, 'Bucket');
      break;
    case 'view_share':
      _handleViewShare(context, bucket);
      break;
    case 'unshare':
      _handleUnshare(context, bucket);
      break;
    case 'edit':
      await context.pushNamed(
        'editBucketPage',
        pathParameters: {'bucketId': bucket.bucketId},
        extra: bucket,
      );
      if (context.mounted) {
        final userId = bucket.userId.isNotEmpty
            ? bucket.userId
            : (Supabase.instance.client.auth.currentUser?.id ?? '');
        if (userId.isNotEmpty) {
          await context.read<BucketProvider>().loadBuckets(userId);
        }
      }
      break;
    case 'delete':
      _handleDeleteBucket(context, bucket);
      break;
    case 'how_it_works':
      FeatureInfoCard.showEliteDialog(context, EliteFeatures.buckets);
      break;
  }
}

/// Handles finalising and evaluating the bucket
Future<void> _handleFinaliseBucket(
  BuildContext context,
  BucketModel bucket,
) async {
  final provider = context.read<BucketProvider>();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.purple.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.fact_check_rounded, color: Colors.purple),
          ),
          const SizedBox(width: 12),
          const Text('Finalise Bucket'),
        ],
      ),
      content: const Text(
        'Finalising this bucket will lock completion status, evaluate overall bucket insights, and calculate final scores and reward tier. Do you want to proceed?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.purple,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Finalise'),
        ),
      ],
    ),
  );

  if (confirmed == true && context.mounted) {
    AppSnackbar.info(title: 'Finalising bucket and running evaluation...');
    final result = await provider.finaliseBucket(bucket.bucketId);
    if (context.mounted) {
      if (result != null) {
        AppSnackbar.success('Bucket finalised with points: ${result.metadata.netTotalPoints}');
      } else {
        AppSnackbar.error('Failed to finalise bucket');
      }
    }
  }
}

/// Shows a dialog with the bucket's timeline calendar details
Future<void> _handleViewCalendar(
  BuildContext context,
  BucketModel bucket,
) async {
  await BucketCalendarWidget.show(context, bucket: bucket);
}

/// Handles posting the bucket to social media (live or snapshot)
Future<void> _handlePost(BuildContext context, BucketModel bucket) async {
  final currentUserId = Supabase.instance.client.auth.currentUser?.id;
  if (currentUserId == null) {
    ErrorHandler.showErrorSnackbar('Login required to post', title: 'Auth');
    return;
  }

  final result = await context.pushNamed(
    'postBGDW',
    extra: {
      'currentUserId': currentUserId,
      'item': bucket,
      'postType': 'bucket_model',
    },
  );
  if (result != null && context.mounted) {
    final userId = bucket.userId.isNotEmpty ? bucket.userId : currentUserId;
    await context.read<BucketProvider>().loadBuckets(userId);
  }
}

/// Handles viewing the posted bucket
Future<void> _handleViewPost(BuildContext context, BucketModel bucket) async {
  String? postId = bucket.socialInfo.postId;
  final currentUserId = Supabase.instance.client.auth.currentUser?.id;
  if (currentUserId == null) {
    ErrorHandler.showErrorSnackbar('User not authenticated', title: 'Error');
    return;
  }
  if (postId == null || postId.isEmpty) {
    final post = await PostRepository().getPostBySource(
      postType: 'bucket_model',
      sourceId: bucket.bucketId,
    );
    postId = post?.id;
  }
  if (postId != null && postId.isNotEmpty && context.mounted) {
    context.pushNamed(
      'userPostFeed',
      extra: {'userId': currentUserId, 'initialPostId': postId},
    );
  } else if (context.mounted) {
    ErrorHandler.showErrorSnackbar('Post not found', title: 'Error');
  }
}

/// Shows a confirmation dialog and deletes the post
Future<void> _handleDeletePost(BuildContext context, BucketModel bucket) async {
  final provider = context.read<BucketProvider>();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.warning_rounded, color: Colors.orange),
          ),
          const SizedBox(width: 12),
          const Text('Remove Post'),
        ],
      ),
      content: Text(
        'Are you sure you want to remove this post from your goal feed?',
        style: TextStyle(color: Colors.grey.shade700),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.orange,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Remove'),
        ),
      ],
    ),
  );

  if (confirmed == true && context.mounted) {
    final success = await provider.removePost(bucket.bucketId);
    if (context.mounted) {
      if (success) {
        AppSnackbar.success('Post removed from feed');
      } else {
        ErrorHandler.showErrorSnackbar('Failed to remove post', title: 'Error');
      }
    }
  }
}

/// Shows info message about sharing
Future<void> _openShareScreen(
  BuildContext context,
  BucketModel bucket,
  String shareType,
) async {
  final chatIds = await showChatPicker(
    context,
    title: 'Share $shareType Bucket...',
    multiSelect: true,
  );

  if (chatIds != null && chatIds.isNotEmpty && context.mounted) {
    final provider = context.read<BucketProvider>();
    bool allSuccess = true;
    for (final chatId in chatIds) {
      final success = await provider.shareBucketViaChat(
        bucketId: bucket.bucketId,
        chatId: chatId,
      );
      if (!success) allSuccess = false;
    }

      final userId = bucket.userId.isNotEmpty
          ? bucket.userId
          : (Supabase.instance.client.auth.currentUser?.id ?? '');
      if (allSuccess) {
        ErrorHandler.showSuccessSnackbar(
          'Bucket shared to ${chatIds.length} chat(s)',
          title: 'Shared',
        );
        if (context.mounted && userId.isNotEmpty) {
          await provider.loadBuckets(userId);
        }
      } else {
        ErrorHandler.showErrorSnackbar(
          'Failed to share to some chats',
          title: 'Error',
        );
        if (context.mounted && userId.isNotEmpty) {
          await provider.loadBuckets(userId);
        }
      }
  }
}

/// Displays information about who the bucket is shared with
void _handleViewShare(BuildContext context, BucketModel bucket) {
  final info = bucket.shareInfo;
  if (!info.isShared) {
    ErrorHandler.showInfoSnackbar('No share info available', title: 'Info');
    return;
  }
  final withList =
      info.shareAnalytics?.sharedWithUsers?.map((e) => e.userId).toList() ?? [];
  ErrorHandler.showInfoSnackbar(
    'Shared with: ${withList.join(", ")}',
    title: 'Share Info',
  );
}

/// Unshares the bucket
Future<void> _handleUnshare(BuildContext context, BucketModel bucket) async {
  final provider = context.read<BucketProvider>();
  final updated = bucket.copyWith(
    shareInfo: const BucketShareInfo(isShared: false),
  );
  final success = await provider.updateBucket(updated);
  if (success) {
    ErrorHandler.showSuccessSnackbar('Unshared successfully', title: 'Unshare');
  }
}

/// Deletes the bucket
Future<void> _handleDeleteBucket(
  BuildContext context,
  BucketModel bucket,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.delete_outline, color: Colors.red),
          ),
          const SizedBox(width: 12),
          const Text('Delete Bucket'),
        ],
      ),
      content: const Text(
        'Are you sure you want to delete this bucket? This action cannot be undone and will delete all associated media, posts, and chat shares.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Delete'),
        ),
      ],
    ),
  );

  if (confirmed == true && context.mounted) {
    final provider = context.read<BucketProvider>();
    final success = await provider.deleteBucket(bucket.bucketId);

    if (context.mounted) {
      if (success) {
        AppSnackbar.success('Bucket deleted successfully');
        if (ModalRoute.of(context)?.settings.name != null ||
            Navigator.canPop(context)) {
          Navigator.popUntil(context, (route) => route.isFirst);
        }
      } else {
        AppSnackbar.error('Failed to delete bucket');
      }
    }
  }
}
