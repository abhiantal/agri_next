// lib/features/personal/task_model/week_task/widgets/weekly_task_options_menu.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../../../widgets/app_snackbar.dart';
import '../../../../../../widgets/logger.dart';
import '../../../../../../widgets/feature_info_widgets.dart';
import '../providers/week_task_provider.dart';
import '../models/week_task_model.dart';
import '../widgets/week_task_calendar_widget.dart';
import '../../../../chats/bottom_sheets/chat_picker_bottom_sheet.dart';
import '../../../../../../features/social/post/repositories/post_repository.dart';
import '../bottom_sheets/add_feedback_bottom_sheet.dart';
import 'package:time_chart/features/personal/shared_widgets/media_gallery/item_media_gallery_sheet.dart';

class WeeklyTaskOptionsMenu {
  WeeklyTaskOptionsMenu._();

  static String? _safeCurrentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  static Future<void> show({
    required BuildContext context,
    required WeekTaskModel task,
    Offset? position,
    DateTime? selectedDate,
    bool popScreenOnDelete = false,
  }) async {
    final currentUserId = _safeCurrentUserId();
    if (currentUserId == null || task.userId != currentUserId) {
      return; // Only owner can access weekly task options menu
    }

    // Check if posted (fresh from DB)
    bool isPostedRaw = task.socialInfo?.isPosted ?? false;
    final overlay =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;

    if (task.id != null && task.id!.isNotEmpty) {
      try {
        final postRepo = PostRepository();
        isPostedRaw = await postRepo.isSourcePosted(
          postType: 'weekly_task',
          sourceId: task.id!,
        );
      } catch (e) {
        logW('Failed to check weekly task post status: $e');
      }
    }

    if (!context.mounted || overlay == null) return;

    final pos = position != null
        ? RelativeRect.fromLTRB(
            position.dx,
            position.dy,
            overlay.size.width - position.dx,
            overlay.size.height - position.dy,
          )
        : RelativeRect.fromLTRB(
            overlay.size.width / 2 - 100,
            overlay.size.height / 2 - 150,
            overlay.size.width / 2 - 100,
            overlay.size.height / 2 - 150,
          );

    final theme = Theme.of(context);
    final updatedTask = task.copyWith(
      socialInfo: task.socialInfo?.copyWith(isPosted: isPostedRaw),
    );

    final value = await showMenu<String>(
      context: context,
      position: pos,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 8,
      items: _buildMenuItems(context, updatedTask, theme, selectedDate),
    );
    if (value != null && context.mounted) {
      await _handleMenuAction(
        context,
        value,
        updatedTask,
        selectedDate,
        popScreenOnDelete: popScreenOnDelete,
      );
    }
  }

  static void showFromContext({
    required BuildContext context,
    required WeekTaskModel task,
    DateTime? selectedDate,
    bool popScreenOnDelete = false,
  }) {
    final ro = context.findRenderObject();
    Offset? position;
    if (ro is RenderBox) {
      final offset = ro.localToGlobal(Offset.zero);
      final size = ro.size;
      position = Offset(
        offset.dx + size.width / 2,
        offset.dy + size.height / 2,
      );
    }
    show(
      context: context,
      task: task,
      position: position,
      selectedDate: selectedDate,
      popScreenOnDelete: popScreenOnDelete,
    );
  }

  static List<PopupMenuEntry<String>> _buildMenuItems(
    BuildContext context,
    WeekTaskModel task,
    ThemeData theme,
    DateTime? selectedDate,
  ) {
    final authUserId = _safeCurrentUserId();
    final isOwner = authUserId != null && task.userId == authUserId;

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
                Icons.task_alt_rounded,
                color: theme.colorScheme.primary,
                size: 16,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                task.aboutTask?.taskName ?? 'Weekly Task',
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
      _buildMenuItem(
        value: 'detail',
        icon: Icons.visibility_rounded,
        label: 'View Details',
        iconColor: theme.colorScheme.primary,
      ),
      _buildMenuItem(
        value: 'gallery',
        icon: Icons.photo_library_outlined,
        label: 'View Gallery',
        iconColor: theme.colorScheme.secondary,
      ),
      _buildMenuItem(
        value: 'calendar',
        icon: Icons.calendar_month_rounded,
        label: 'View Calendar',
        iconColor: theme.colorScheme.primary,
      ),
      if (isOwner &&
          _canAddFeedbackToday(task, selectedDate: selectedDate)) ...[
        _buildMenuItem(
          value: 'feedback',
          icon: Icons.comment_outlined,
          label: 'Add Feedback',
          iconColor: theme.colorScheme.tertiary,
        ),
        _buildMenuItem(
          value: 'complete_day',
          icon: Icons.check_circle_outline_rounded,
          label: 'Complete Day Session',
          iconColor: Colors.teal,
        ),
      ],
      if (isOwner) ...[
        const PopupMenuDivider(height: 8),
        if (!(task.socialInfo?.isPosted ?? false)) ...[
          _buildMenuItem(
            value: 'post',
            icon: Icons.public_rounded,
            label: 'Post Task',
            iconColor: Colors.blue,
          ),
        ] else ...[
          _buildMenuItem(
            value: 'view_post',
            icon: Icons.public_rounded,
            label: 'Show Post',
            iconColor: Colors.blue,
          ),
          _buildMenuItem(
            value: 'delete_post',
            icon: Icons.remove_circle_outline,
            label: 'Remove Post',
            iconColor: Colors.orange,
          ),
        ],
      ],
      const PopupMenuDivider(height: 8),
      _buildMenuItem(
        value: 'share',
        icon: Icons.share_rounded,
        label: 'Share Task',
        iconColor: Colors.teal,
      ),
      if (isOwner && task.indicators?.status?.toLowerCase() != 'completed') ...[
        const PopupMenuDivider(height: 8),
        _buildMenuItem(
          value: 'skip',
          icon: Icons.skip_next_rounded,
          label: 'Skip Task',
          iconColor: Colors.blueGrey,
        ),
      ],
      if (isOwner) ...[
        const PopupMenuDivider(height: 8),
        _buildMenuItem(
          value: 'edit',
          icon: Icons.edit_outlined,
          label: 'Edit Task',
          iconColor: Colors.amber,
        ),
        const PopupMenuDivider(height: 8),
        _buildMenuItem(
          value: 'delete',
          icon: Icons.delete_outline,
          label: 'Delete Task',
          iconColor: Colors.red,
        ),
      ],
      const PopupMenuDivider(height: 8),
      _buildMenuItem(
        value: 'how_it_works',
        icon: Icons.help_outline_rounded,
        label: 'How it Works',
        iconColor: theme.colorScheme.tertiary,
      ),
    ];
  }

  static PopupMenuItem<String> _buildMenuItem({
    required String value,
    required IconData icon,
    required String label,
    required Color iconColor,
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

  static Future<void> _handleMenuAction(
    BuildContext context,
    String action,
    WeekTaskModel task,
    DateTime? selectedDate, {
    bool popScreenOnDelete = false,
  }) async {
    switch (action) {
      case 'detail':
        await _handleViewDetail(context, task);
        break;
      case 'gallery':
      case 'analysis':
        ItemMediaGallerySheet.show(context, weekTask: task);
        break;
      case 'calendar':
        _handleViewCalendar(context, task);
        break;
      case 'feedback':
        await _handleAddFeedback(context, task, selectedDate);
        break;
      case 'complete_day':
        await _handleCompleteDay(context, task, selectedDate);
        break;
      case 'skip':
        await _handleSkipTask(context, task, selectedDate);
        break;
      case 'post':
        await _handlePost(context, task);
        break;
      case 'view_post':
        await _handleViewPost(context, task);
        break;
      case 'delete_post':
        await _handleDeletePost(context, task);
        break;
      case 'share':
        await _openShareScreen(context, task, 'Task');
        break;
      case 'edit':
        await _handleEdit(context, task);
        break;
      case 'delete':
        await _handleDeleteTask(
          context,
          task,
          popScreenOnDelete: popScreenOnDelete,
        );
        break;
      case 'how_it_works':
        FeatureInfoCard.showEliteDialog(context, EliteFeatures.weekTasks);
        break;
    }
  }

  static Future<void> _handleViewDetail(
    BuildContext context,
    WeekTaskModel task,
  ) async {
    if (task.id == null || task.id!.isEmpty) return;
    await context.pushNamed(
      'weekTaskDetailScreen',
      pathParameters: {'taskId': task.id!},
      extra: task,
    );
    if (context.mounted) {
      Provider.of<WeekTaskProvider>(context, listen: false).loadTasks();
    }
  }

  static Future<void> _handleAddFeedback(
    BuildContext context,
    WeekTaskModel task,
    DateTime? selectedDate,
  ) async {
    final currentUid = _safeCurrentUserId();
    if (currentUid == null || task.userId != currentUid) {
      AppSnackbar.error('Only the owner can add feedback to this task');
      return;
    }
    final now = selectedDate ?? DateTime.now();
    await WeeklyFeedbackAddDialog.show(context, task: task, selectedDate: now);
    if (context.mounted) {
      Provider.of<WeekTaskProvider>(context, listen: false).loadTasks();
    }
  }

  static Future<void> _handleCompleteDay(
    BuildContext context,
    WeekTaskModel task,
    DateTime? selectedDate,
  ) async {
    final currentUid = _safeCurrentUserId();
    if (currentUid == null || task.userId != currentUid) {
      AppSnackbar.error('Only the owner can complete day sessions');
      return;
    }
    final now = selectedDate ?? DateTime.now();
    final provider = Provider.of<WeekTaskProvider>(context, listen: false);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.teal),
            SizedBox(width: 8),
            Flexible(child: Text('Complete Day Session')),
          ],
        ),
        content: const Text(
          'Mark today\'s scheduled working session as completed? This will trigger AI verification and generate your Day Insights strictly once.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.teal),
            child: const Text('Complete Session'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final success = await provider.completeDaySession(
        taskId: task.id ?? '',
        date: now,
      );

      if (context.mounted) {
        if (success) {
          AppSnackbar.success(
            'Day session completed! 🎉',
            description:
                'AI verification & Day Insights initiated strictly once.',
          );
          await provider.loadTasks();
        } else {
          AppSnackbar.error('Could not complete day session');
        }
      }
    }
  }

  static bool _canAddFeedbackToday(
    WeekTaskModel task, {
    DateTime? selectedDate,
  }) {
    final status = task.indicators?.status?.toLowerCase() ?? '';
    if (status.contains('completed') || status.contains('hold')) return false;

    final now = DateTime.now();
    final targetDate = selectedDate ?? now;
    final DateFormat formatter = DateFormat('yyyy-MM-dd');

    // Only allow for today
    if (formatter.format(targetDate) != formatter.format(now)) return false;

    // Check if task is locked/ended (allow feedback through 23:59:59 of endDate)
    final endStr = task.timeline?.endDate;
    if (endStr != null) {
      final end = DateTime.tryParse(endStr);
      if (end != null) {
        final deadline = DateTime(
          end.year,
          end.month,
          end.day,
          23,
          59,
          59,
          999,
        );
        if (now.isAfter(deadline)) return false;
      }
    }

    // Check if today is a scheduled working day
    final timeline = task.timeline;
    final workDays = timeline?.workingDays ?? [];
    final dayName = DateFormat('EEEE').format(now).toLowerCase();
    if (!workDays.map((d) => d.toLowerCase()).contains(dayName)) return false;

    // Check if current time is within the daily time slot
    final slot = timeline?.dailyTimeSlot;
    if (slot == null) return false;

    final nowMins = now.hour * 60 + now.minute;
    final startParts = slot.startTime?.split(':') ?? ['08', '00'];
    final endParts = slot.endTime?.split(':') ?? ['22', '00'];
    final startMins =
        (int.tryParse(startParts[0]) ?? 8) * 60 +
        (int.tryParse(startParts[1]) ?? 0);
    final endMins =
        (int.tryParse(endParts[0]) ?? 22) * 60 +
        (int.tryParse(endParts[1]) ?? 0);

    if (startMins <= endMins) {
      return nowMins >= startMins && nowMins <= endMins;
    } else {
      // Handles overnight slots spanning across midnight
      return nowMins >= startMins || nowMins <= endMins;
    }
  }

  static void _handleViewCalendar(BuildContext context, WeekTaskModel task) {
    final currentUid = _safeCurrentUserId();
    final isOwner = currentUid != null && task.userId == currentUid;
    WeekTaskCalendarWidget.show(
      context,
      task: task,
      onAddFeedback: isOwner
          ? (date) => _handleAddFeedback(context, task, date)
          : null,
    );
  }

  static Future<void> _handleSkipTask(
    BuildContext context,
    WeekTaskModel task,
    DateTime? selectedDate,
  ) async {
    final currentUid = _safeCurrentUserId();
    if (currentUid == null || task.userId != currentUid) {
      AppSnackbar.error('Only the owner can skip tasks');
      return;
    }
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
              child: const Icon(
                Icons.skip_next_rounded,
                color: Colors.blueGrey,
              ),
            ),
            const SizedBox(width: 12),
            const Flexible(child: Text('Skip Day')),
          ],
        ),
        content: const Text(
          'Are you sure you want to skip this task for today?',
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
    if (confirmed == true) {
      if (!context.mounted) return;
      final provider = Provider.of<WeekTaskProvider>(context, listen: false);
      final dateToSkip = selectedDate ?? DateTime.now();
      final success = await provider.skipDay(task.id!, dateToSkip);
      if (success) {
        AppSnackbar.success('Day skipped successfully');
      } else {
        AppSnackbar.error('Failed to skip day');
      }
    }
  }

  static Future<void> _handlePost(
    BuildContext context,
    WeekTaskModel task,
  ) async {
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
        'postType': 'weekly_task',
      },
    );
    if (result != null && context.mounted) {
      await context.read<WeekTaskProvider>().refresh();
    }
  }

  static Future<void> _handleViewPost(
    BuildContext context,
    WeekTaskModel task,
  ) async {
    String? postId = task.socialInfo?.postId;
    final currentUserId = _safeCurrentUserId();
    if (currentUserId == null) {
      AppSnackbar.error('User not authenticated');
      return;
    }
    if ((postId == null || postId.isEmpty) && task.id != null) {
      final post = await PostRepository().getPostBySource(
        postType: 'weekly_task',
        sourceId: task.id!,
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

  static Future<void> _handleDeletePost(
    BuildContext context,
    WeekTaskModel task,
  ) async {
    String? postId = task.socialInfo?.postId;
    if ((postId == null || postId.isEmpty) && task.id != null) {
      final post = await PostRepository().getPostBySource(
        postType: 'weekly_task',
        sourceId: task.id!,
      );
      postId = post?.id;
    }
    if (!context.mounted) return;
    if (postId == null) {
      AppSnackbar.error('Post not found');
      return;
    }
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
        content: const Text(
          'Are you sure you want to remove this post from your feed?',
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
    if (confirmed == true) {
      if (!context.mounted) return;
      final provider = Provider.of<WeekTaskProvider>(context, listen: false);
      final success = await provider.deletePost(postId, task.id!);
      if (success) {
        AppSnackbar.success('Post removed');
      } else {
        AppSnackbar.error('Failed to remove post');
      }
    }
  }

  static Future<void> _openShareScreen(
    BuildContext context,
    WeekTaskModel task,
    String shareType,
  ) async {
    final chatIds = await showChatPicker(
      context,
      title: 'Share $shareType Task...',
      multiSelect: true,
    );
    if (chatIds != null && chatIds.isNotEmpty && context.mounted) {
      final provider = context.read<WeekTaskProvider>();
      bool allSuccess = true;
      for (final chatId in chatIds) {
        final success = await provider.shareTaskViaChat(
          taskId: task.id ?? '',
          chatId: chatId,
        );
        if (!success) allSuccess = false;
      }
      if (allSuccess) {
        AppSnackbar.success('Task shared to ${chatIds.length} chat(s)');
        if (context.mounted) {
          await provider.refresh();
        }
      } else {
        AppSnackbar.error('Failed to share to some chats');
        if (context.mounted) {
          await provider.refresh();
        }
      }
    }
  }

  static Future<void> _handleEdit(
    BuildContext context,
    WeekTaskModel task,
  ) async {
    await context.pushNamed('addWeeklyTask', extra: {'existingTask': task});
    if (context.mounted) {
      await Provider.of<WeekTaskProvider>(context, listen: false).refresh();
    }
  }

  static Future<void> _handleDeleteTask(
    BuildContext context,
    WeekTaskModel task, {
    bool popScreenOnDelete = false,
  }) async {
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
            const Flexible(child: Text('Delete Task')),
          ],
        ),
        content: const Text(
          'Are you sure you want to delete this weekly task? This action cannot be undone and will delete all associated media, posts, and chat shares.',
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

    if (confirmed == true && context.mounted && task.id != null) {
      final provider = context.read<WeekTaskProvider>();
      final success = await provider.deleteWeekTask(task.id!);

      if (context.mounted) {
        if (success) {
          AppSnackbar.success('Weekly task deleted successfully');
          if (popScreenOnDelete) {
            final router = GoRouter.maybeOf(context);
            if (router != null && router.canPop()) {
              router.pop();
            } else if (Navigator.canPop(context)) {
              Navigator.of(context).pop();
            }
          }
        } else {
          AppSnackbar.error('Failed to delete weekly task');
        }
      }
    }
  }
}
