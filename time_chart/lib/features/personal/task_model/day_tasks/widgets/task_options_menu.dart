// lib/features/day_task/screens_widgets/task_options_menu.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import '../../../../../widgets/error_handler.dart';
import '../../../../../../widgets/logger.dart';
import '../../../../../../widgets/app_snackbar.dart';
import '../models/day_task_model.dart';
import '../bottom_sheets/add_feedback_bottom_sheet.dart';
import '../screens/add_edit_day_task_screen.dart';
import '../../../../chats/bottom_sheets/chat_picker_bottom_sheet.dart';
import '../../../../../../features/social/post/repositories/post_repository.dart';
import '../../../../../../widgets/feature_info_widgets.dart';
import '../../../shared_widgets/media_gallery/item_media_gallery_sheet.dart';

String? _safeCurrentUserId() {
  try {
    return Supabase.instance.client.auth.currentUser?.id;
  } catch (_) {
    return null;
  }
}

/// Show popup menu for a task (matches weekly menu style)
Future<void> showTaskOptionsMenu(
  BuildContext context,
  DayTaskModel task, {
  Offset? position,
  bool popScreenOnDelete = false,
}) async {
  final currentUserId = _safeCurrentUserId();
  if (currentUserId == null || task.userId != currentUserId) {
    return; // Only owner can access task options menu
  }

  final RenderBox? overlay =
      Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
  final RelativeRect pos = (overlay != null && position != null)
      ? RelativeRect.fromLTRB(
          position.dx,
          position.dy,
          overlay.size.width - position.dx,
          overlay.size.height - position.dy,
        )
      : (overlay != null
            ? RelativeRect.fromLTRB(
                overlay.size.width / 2 - 100,
                overlay.size.height / 2 - 150,
                overlay.size.width / 2 - 100,
                overlay.size.height / 2 - 150,
              )
            : const RelativeRect.fromLTRB(100, 100, 0, 0));

  final theme = Theme.of(context);

  bool isPostedRaw = task.socialInfo.isPosted;
  try {
    final postRepo = PostRepository();
    isPostedRaw = await postRepo.isSourcePosted(
      postType: 'day_task',
      sourceId: task.id,
    );
  } catch (e) {
    logW('Failed to check task post status: $e');
  }

  if (!context.mounted) return;

  final authUserId = _safeCurrentUserId();
  final isOwner = task.userId.isEmpty || task.userId == authUserId;

  final updatedTask = task.copyWith(
    socialInfo: task.socialInfo.copyWith(isPosted: isPostedRaw),
  );

  final value = await showMenu<String>(
    context: context,
    position: pos,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    elevation: 8,
    items: [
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
                Icons.task_alt_rounded,
                color: theme.colorScheme.primary,
                size: 16,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                updatedTask.aboutTask.taskName,
                style: const TextStyle(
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
      _popupItem(
        'analysis',
        Icons.analytics_rounded,
        'View Analysis',
        theme.colorScheme.primary,
      ),
      if (FeedbackMediaExtractor.extractFromDayTask(updatedTask).isNotEmpty)
        _popupItem(
          'gallery',
          Icons.photo_library_outlined,
          'Media & Notes Gallery',
          Colors.purpleAccent,
        ),
      if (isOwner && _canAddFeedback(updatedTask))
        _popupItem(
          'feedback',
          Icons.rate_review_outlined,
          'Add Feedback',
          theme.colorScheme.secondary,
        ),
      if (isOwner &&
          !updatedTask.metadata.isComplete &&
          updatedTask.feedbackCount > 0)
        _popupItem(
          'complete',
          Icons.check_circle_outline_rounded,
          'Complete Task',
          Colors.green,
        ),
      if (isOwner &&
          !updatedTask.metadata.isComplete &&
          updatedTask.indicators.status.toLowerCase() != 'skipped')
        _popupItem(
          'skip',
          Icons.skip_next_rounded,
          'Skip Task',
          Colors.blueGrey,
        ),
      const PopupMenuDivider(height: 8),
      if (isOwner) ...[
        if (!isPostedRaw)
          _popupItem('post', Icons.public_outlined, 'Post to Feed', Colors.blue)
        else ...[
          _popupItem(
            'view_post',
            Icons.visibility_outlined,
            'View Post',
            Colors.cyan,
          ),
          _popupItem(
            'delete_post',
            Icons.delete_sweep_outlined,
            'Remove Post',
            Colors.orange,
          ),
        ],
      ],
      _popupItem('share', Icons.share_outlined, 'Share via Chat', Colors.teal),
      if (isOwner) ...[
        const PopupMenuDivider(height: 8),
        _popupItem('edit', Icons.edit_outlined, 'Edit Task', Colors.amber),
        _popupItem('delete', Icons.delete_outline, 'Delete Task', Colors.red),
      ],
      const PopupMenuDivider(height: 8),
      _popupItem(
        'how_it_works',
        Icons.help_outline_rounded,
        'How it Works',
        theme.colorScheme.tertiary,
      ),
    ],
  );

  if (!context.mounted || value == null) return;
  switch (value) {
    case 'analysis':
      context.pushNamed(
        'dayTaskDetailScreen',
        pathParameters: {'taskId': updatedTask.id},
        extra: updatedTask,
      );
      break;
    case 'gallery':
      await ItemMediaGallerySheet.show(context, dayTask: updatedTask);
      break;
    case 'feedback':
      await DayTaskFeedbackAddDialog.show(
        context,
        task: updatedTask,
        selectedDate: updatedTask.scheduledDate,
      );
      if (context.mounted) {
        Provider.of<DayTaskProvider>(context, listen: false).loadTasks();
      }
      break;
    case 'complete':
      final success = await Provider.of<DayTaskProvider>(
        context,
        listen: false,
      ).completeTaskManually(updatedTask.id);
      if (context.mounted && success) {
        AppSnackbar.success(
          'Task Completed',
          description: 'Session finished and AI evaluation scheduled.',
        );
      }
      break;
    case 'skip':
      await _handleSkipTask(context, updatedTask);
      break;
    case 'post':
      _handlePost(context, updatedTask);
      break;
    case 'view_post':
      _handleViewPost(context, updatedTask);
      break;
    case 'delete_post':
      _handleDeletePost(context, updatedTask);
      break;
    case 'share':
      _openShareScreen(context, updatedTask, 'Task');
      break;
    case 'edit':
      await _editTask(context, updatedTask);
      break;
    case 'delete':
      _handleDeleteTask(
        context,
        updatedTask,
        popScreenOnDelete: popScreenOnDelete,
      );
      break;
    case 'how_it_works':
      FeatureInfoCard.showEliteDialog(context, EliteFeatures.dayTasks);
      break;
  }
}

// ============================================================
// POPUP ITEM BUILDER
// ============================================================
PopupMenuItem<String> _popupItem(
  String value,
  IconData icon,
  String label,
  Color iconColor, {
  Color? textColor,
  bool enabled = true,
}) {
  return PopupMenuItem<String>(
    value: value,
    enabled: enabled,
    height: 44,
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: enabled
                ? iconColor.withValues(alpha: 0.1)
                : Colors.grey.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: enabled ? iconColor : Colors.grey, size: 18),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: enabled ? textColor : Colors.grey,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

bool _canAddFeedback(DayTaskModel task) {
  // Non-feedback statuses
  const nonAddableStatuses = [
    'cancelled',
    'skipped',
    'failed',
    'missed',
    'hold',
  ];
  if (nonAddableStatuses.contains(task.indicators.status)) {
    return false;
  }

  final now = DateTime.now();
  final start = task.timeline.startingTime.toLocal();
  final taskDate = task.scheduledDate;
  final endOfDay = DateTime(
    taskDate.year,
    taskDate.month,
    taskDate.day,
    23,
    59,
    59,
    999,
  );

  // 1. Locked after midnight
  if (now.isAfter(endOfDay)) return false;

  // 2. Not allowed before starting time
  if (now.isBefore(start)) return false;

  // 3. Locked if task is completed AND session has already concluded
  if ((task.metadata.isComplete || task.indicators.status == 'completed') &&
      now.isAfter(task.timeline.endingTime.toLocal())) {
    return false;
  }

  return true;
}

// ============================================================
// HANDLE POST
// ============================================================
Future<void> _handlePost(BuildContext context, DayTaskModel task) async {
  final currentUserId = _safeCurrentUserId();
  if (currentUserId == null) {
    AppSnackbar.error('Login required to post');
    return;
  }

  final result = await context.pushNamed(
    'postBGDW',
    extra: {
      'currentUserId': currentUserId,
      'item': task,
      'postType': 'day_task',
    },
  );
  if (result != null && context.mounted) {
    await context.read<DayTaskProvider>().loadTasks();
  }
}

Future<void> _handleViewPost(BuildContext context, DayTaskModel task) async {
  String? postId = task.socialInfo.postId;
  final currentUserId = _safeCurrentUserId();
  if (currentUserId == null) {
    AppSnackbar.error('User not authenticated');
    return;
  }
  if (postId == null || postId.isEmpty) {
    final post = await PostRepository().getPostBySource(
      postType: 'day_task',
      sourceId: task.id,
    );
    postId = post?.id;
  }
  if (postId != null && postId.isNotEmpty && context.mounted) {
    context.pushNamed(
      'userPostFeed',
      extra: {'userId': currentUserId, 'initialPostId': postId},
    );
  } else if (context.mounted) {
    AppSnackbar.error('Post not found');
  }
}

// ============================================================
// HANDLE DELETE POST
// ============================================================
Future<void> _handleDeletePost(BuildContext context, DayTaskModel task) async {
  final confirmed = await ErrorHandler.showConfirmationDialog(
    context,
    title: 'Remove Post',
    message: 'Are you sure you want to remove this post from the feed?',
  );

  if (confirmed && context.mounted) {
    final provider = context.read<DayTaskProvider>();
    final success = await provider.removePost(task.id);
    if (success) {
      AppSnackbar.success('Post removed');
    } else {
      AppSnackbar.error('Failed to remove post');
    }
  }
}

// ============================================================
// OPEN SHARE SCREEN
// ============================================================
void _openShareScreen(
  BuildContext context,
  DayTaskModel task,
  String shareType,
) async {
  final chatIds = await showChatPicker(
    context,
    title: 'Share $shareType Task...',
    multiSelect: true,
  );

  if (chatIds != null && chatIds.isNotEmpty && context.mounted) {
    final provider = context.read<DayTaskProvider>();
    bool allSuccess = true;
    for (final chatId in chatIds) {
      final success = await provider.shareTaskViaChat(
        taskId: task.id,
        chatId: chatId,
        messageText: '',
      );
      if (!success) allSuccess = false;
    }

    if (allSuccess) {
      AppSnackbar.success('Task shared to ${chatIds.length} chat(s)');
      if (context.mounted) {
        await provider.loadTasks();
      }
    } else {
      AppSnackbar.error('Failed to share to some chats');
      if (context.mounted) {
        await provider.loadTasks();
      }
    }
  }
}

// ============================================================
// EDIT TASK
// ============================================================
Future<void> _editTask(BuildContext context, DayTaskModel task) async {
  try {
    logI('✏️ Opening edit task for: ${task.id}');
    await AddEditDayTaskScreen.showEditTask(context, task);
    if (context.mounted) {
      await Provider.of<DayTaskProvider>(context, listen: false).loadTasks();
    }
  } catch (e, stack) {
    ErrorHandler.handleError(e, stack, 'Edit Task');
    if (context.mounted) {
      AppSnackbar.error('Failed to open edit form. Please try again.');
    }
  }
}

// ============================================================
// DELETE TASK
// ============================================================
Future<void> _handleDeleteTask(
  BuildContext context,
  DayTaskModel task, {
  bool popScreenOnDelete = false,
}) async {
  final confirmed = await ErrorHandler.showConfirmationDialog(
    context,
    title: 'Delete Task',
    message:
        'Are you sure you want to delete this task? This action cannot be undone and will delete all associated media, posts, and chat shares.',
  );

  if (confirmed && context.mounted) {
    final provider = context.read<DayTaskProvider>();
    final success = await provider.deleteDayTask(task.id);

    if (context.mounted) {
      if (success) {
        AppSnackbar.success('Task deleted successfully');
        if (popScreenOnDelete && Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      } else {
        AppSnackbar.error('Failed to delete task');
      }
    }
  }
}

// ============================================================
// SKIP TASK
// ============================================================
Future<void> _handleSkipTask(BuildContext context, DayTaskModel task) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.blueGrey.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.skip_next_rounded, color: Colors.blueGrey),
          ),
          const SizedBox(width: 12),
          const Flexible(child: Text('Skip Task')),
        ],
      ),
      content: const Text(
        'Are you sure you want to skip this task? Skipping will not penalize your points or break your streak.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blueGrey,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Skip'),
        ),
      ],
    ),
  );

  if (confirmed == true && context.mounted) {
    final success = await Provider.of<DayTaskProvider>(
      context,
      listen: false,
    ).skipTask(task.id);
    if (context.mounted && success) {
      AppSnackbar.success(
        'Task Skipped',
        description: 'Task skipped without calculation penalty.',
      );
    }
  }
}
