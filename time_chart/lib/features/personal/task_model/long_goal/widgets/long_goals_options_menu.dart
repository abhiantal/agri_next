import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/personal/task_model/long_goal/providers/long_goals_provider.dart';

import 'package:time_chart/widgets/app_snackbar.dart';
import '../models/long_goal_model.dart';
import 'long_goal_calendar_widget.dart';
import '../../../../chats/bottom_sheets/chat_picker_bottom_sheet.dart';
import 'package:time_chart/features/personal/shared_widgets/media_gallery/item_media_gallery_sheet.dart';
import '../bottom_sheets/add_feedback_bottom_sheet.dart';
import 'package:go_router/go_router.dart';
import '../../../../../../widgets/feature_info_widgets.dart';
import '../../../../../../features/social/post/repositories/post_repository.dart';

/// Long Goals Options Menu – v2.0 compatible
class LongGoalsOptionsMenu {
  LongGoalsOptionsMenu._();

  static String? _safeCurrentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  static Future<void> show({
    required BuildContext context,
    required LongGoalModel goal,
    Offset? position,
    bool popScreenOnDelete = false,
  }) async {
    final currentUserId = _safeCurrentUserId();
    if (currentUserId == null || goal.userId != currentUserId) {
      return; // Only owner can access long goal options menu
    }

    // Check if posted (fresh from DB)
    bool isPostedRaw = goal.socialInfo?.isPosted ?? false;
    if (goal.id != null && goal.id!.isNotEmpty) {
      try {
        final postRepo = PostRepository();
        isPostedRaw = await postRepo.isSourcePosted(
          postType: 'long_goal',
          sourceId: goal.id!,
        );
      } catch (_) {}
    }

    if (!context.mounted) return;

    final overlayState = Overlay.maybeOf(context);
    final RenderBox? overlay = (overlayState != null && overlayState.mounted)
        ? overlayState.context.findRenderObject() as RenderBox?
        : null;
    if (overlay == null) return;

    final RelativeRect pos = position != null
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
    final updatedGoal = goal.copyWith(
      socialInfo: (goal.socialInfo ?? const LongGoalSocialInfo()).copyWith(
        isPosted: isPostedRaw,
      ),
    );

    final value = await showMenu<String>(
      context: context,
      position: pos,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 8,
      items: _buildMenuItems(context, updatedGoal, theme),
    );

    if (value != null && context.mounted) {
      await _handleMenuAction(
        context,
        value,
        updatedGoal,
        popScreenOnDelete: popScreenOnDelete,
      );
    }
  }

  static Future<void> showFromContext({
    required BuildContext context,
    required LongGoalModel goal,
    bool popScreenOnDelete = false,
  }) async {
    final ro = context.findRenderObject();
    if (ro is RenderBox) {
      final Offset offset = ro.localToGlobal(Offset.zero);
      final Size size = ro.size;
      final position = Offset(
        offset.dx + size.width / 2,
        offset.dy + size.height / 2,
      );
      await show(
        context: context,
        goal: goal,
        position: position,
        popScreenOnDelete: popScreenOnDelete,
      );
      return;
    }
    final RenderBox? overlay =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    if (overlay != null) {
      final center = Offset(overlay.size.width / 2, overlay.size.height / 2);
      await show(
        context: context,
        goal: goal,
        position: center,
        popScreenOnDelete: popScreenOnDelete,
      );
    } else {
      await show(
        context: context,
        goal: goal,
        popScreenOnDelete: popScreenOnDelete,
      );
    }
  }

  static List<PopupMenuEntry<String>> _buildMenuItems(
    BuildContext context,
    LongGoalModel goal,
    ThemeData theme,
  ) {
    final isPosted = goal.socialInfo?.isPosted ?? false;
    final authUserId = _safeCurrentUserId();
    final isOwner = authUserId != null && goal.userId == authUserId;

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
                goal.title ?? '',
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

      if (isOwner && goal.isWithinActivePeriod) ...[
        _item(
          'add_feedback',
          Icons.add_task_rounded,
          'Add Feedback',
          theme.colorScheme.primary,
        ),
        _item(
          'complete_day',
          Icons.check_circle_outline_rounded,
          'Complete Day Session',
          Colors.green,
        ),
      ],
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

      if (isOwner) ...[
        const PopupMenuDivider(height: 8),
        if (!isPosted) ...[
          _item('post', Icons.public_rounded, 'Post Goal', Colors.blue),
        ] else ...[
          _item('view_post', Icons.public_rounded, 'Show Post', Colors.blue),
          _item(
            'delete_post',
            Icons.remove_circle_outline,
            'Remove Post',
            Colors.orange,
          ),
        ],
      ],

      const PopupMenuDivider(height: 8),
      _item('share', Icons.share_rounded, 'Share Goal', Colors.teal),

      if (isOwner) ...[
        const PopupMenuDivider(height: 8),
        _item('edit', Icons.edit_outlined, 'Edit Goal', Colors.amber),
        const PopupMenuDivider(height: 8),
        _item('delete', Icons.delete_outline, 'Delete Goal', Colors.red),
      ],

      const PopupMenuDivider(height: 8),
      _item(
        'how_it_works',
        Icons.help_outline_rounded,
        'How it Works',
        theme.colorScheme.tertiary,
      ),
    ];
  }

  static PopupMenuItem<String> _item(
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

  static Future<void> _handleMenuAction(
    BuildContext context,
    String action,
    LongGoalModel goal, {
    bool popScreenOnDelete = false,
  }) async {
    switch (action) {
      case 'add_feedback':
        navigateToAddFeedback(context, goal);
        break;
      case 'complete_day':
        await _handleCompleteDay(context, goal);
        break;
      case 'calendar':
        await _handleViewCalendar(context, goal);
        break;
      case 'detail':
        context.pushNamed(
          'longGoalDetailScreen',
          pathParameters: {'goalId': goal.id ?? ''},
        );
        break;
      case 'gallery':
      case 'weekly_metrics':
        await ItemMediaGallerySheet.show(context, longGoal: goal);
        break;

      case 'analysis':
        AppSnackbar.info(title: 'Info', message: 'Analysis is coming soon');
        break;
      case 'post':
        _handlePost(context, goal);
        break;
      case 'view_post':
        _handleViewPost(context, goal);
        break;
      case 'delete_post':
        _handleDeletePost(context, goal);
        break;
      case 'share':
        _openShareScreen(context, goal, 'Goal');
        break;
      case 'edit':
        await context.pushNamed('AddEditLongGoalScreen', extra: goal);
        if (context.mounted) {
          await context.read<LongGoalsProvider>().refresh();
        }
        break;
      case 'delete':
        await _handleDeleteGoal(
          context,
          goal,
          popScreenOnDelete: popScreenOnDelete,
        );
        break;

      case 'how_it_works':
        FeatureInfoCard.showEliteDialog(context, EliteFeatures.longGoals);
        break;
    }
  }

  // --------------------------------------------------------------------------
  // Calendar View
  // --------------------------------------------------------------------------

  static Future<void> _handleViewCalendar(
    BuildContext context,
    LongGoalModel goal,
  ) async {
    final authUserId = _safeCurrentUserId();
    final isOwner =
        goal.userId == null ||
        goal.userId!.isEmpty ||
        goal.userId == authUserId;

    await showDialog(
      context: context,
      builder: (dialogContext) => LongGoalCalendarWidget(
        goal: goal,
        onAddFeedback: (isOwner && goal.isWithinActivePeriod)
            ? (date) => navigateToAddFeedback(dialogContext, goal, date: date)
            : null,
      ),
    );
  }

  static Future<void> _handleCompleteDay(
    BuildContext context,
    LongGoalModel goal,
  ) async {
    final now = DateTime.now();
    final dateStr = DateFormat('yyyyMMdd').format(now);
    final altDayId = 'day_${now.year}_${now.month}_${now.day}';

    String? targetWeekId;
    String? targetDayId;

    for (final log in goal.feedback?.weeklyLogs ?? []) {
      for (final day in log.dailyFeedbacks ?? []) {
        if (day.dayId == dateStr ||
            day.dayId == altDayId ||
            (day.feedbackDate != null &&
                day.feedbackDate!.startsWith(
                  DateFormat('yyyy-MM-dd').format(now),
                ))) {
          targetWeekId = log.weekId;
          targetDayId = day.dayId;
          break;
        }
      }
      if (targetDayId != null) break;
    }

    if (targetDayId == null || targetWeekId == null) {
      // Find today's week from weeklyInfo
      for (final week in goal.weeklyInfo?.weeks ?? []) {
        final start = DateTime.tryParse(week.startDate ?? '');
        final end = DateTime.tryParse(week.endDate ?? '');
        if (start != null &&
            end != null &&
            now.isAfter(start.subtract(const Duration(days: 1))) &&
            now.isBefore(end.add(const Duration(days: 1)))) {
          targetWeekId = week.weekId;
          targetDayId = dateStr;
          break;
        }
      }
    }

    if (targetWeekId == null || targetDayId == null) {
      AppSnackbar.warning('No active scheduled session found for today.');
      return;
    }

    try {
      final provider = context.read<LongGoalsProvider>();
      final updated = await provider.completeDaySession(
        goalId: goal.id ?? '',
        weekId: targetWeekId,
        dayId: targetDayId,
      );

      if (updated != null) {
        AppSnackbar.success(
          'Day session completed! AI evaluation & insights generated.',
        );
      } else {
        AppSnackbar.error('Failed to complete day session');
      }
    } catch (e) {
      AppSnackbar.error(
        'An error occurred while completing the session. Please try again.',
      );
    }
  }

  // --------------------------------------------------------------------------
  // Navigation to Add Feedback Screen
  // --------------------------------------------------------------------------

  static void navigateToAddFeedback(
    BuildContext context,
    LongGoalModel goal, {
    DateTime? date,
  }) {
    final authUserId = _safeCurrentUserId();
    final isOwner = authUserId != null && goal.userId == authUserId;
    if (!isOwner) {
      AppSnackbar.error('Only the owner can add feedback to this goal');
      return;
    }

    final weeks = goal.weeklyInfo?.weeks ?? [];
    if (weeks.isEmpty) {
      AppSnackbar.warning(
        'No weekly plan generated yet. Please generate a plan first.',
      );
      return;
    }

    final selectedDate = date ?? DateTime.now();

    // Block future dates
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    );
    if (targetDay.isAfter(today)) {
      AppSnackbar.warning('Cannot add feedback for future dates.');
      return;
    }

    // Find the week that contains selectedDate
    Weeks? targetWeek;
    for (final week in weeks) {
      final start = DateTime.tryParse(week.startDate ?? '');
      final end = DateTime.tryParse(week.endDate ?? '');
      if (start != null &&
          end != null &&
          selectedDate.isAfter(start.subtract(const Duration(days: 1))) &&
          selectedDate.isBefore(end.add(const Duration(days: 1)))) {
        targetWeek = week;
        break;
      }
    }
    targetWeek ??= weeks.last;

    final weekId = targetWeek.weekId ?? 'week_${targetWeek.weekNumber}';
    final weeklyGoalText =
        targetWeek.weeklyGoal ?? 'Work on this week\'s tasks';

    LongGoalFeedbackAddDialog.show(
      context,
      goalId: goal.id ?? '',
      weekId: weekId,
      feedbackDate: selectedDate,
      goalTitle: goal.title ?? 'Long Goal',
      weeklyGoal: weeklyGoalText,
    );
  }

  // --------------------------------------------------------------------------
  // Share via Chat
  // --------------------------------------------------------------------------

  static Future<void> _openShareScreen(
    BuildContext context,
    LongGoalModel goal,
    String shareType,
  ) async {
    final chatIds = await showChatPicker(
      context,
      title: 'Share $shareType Goal...',
      multiSelect: true,
    );

    if (chatIds != null && chatIds.isNotEmpty && context.mounted) {
      final provider = context.read<LongGoalsProvider>();
      bool allSuccess = true;
      for (final chatId in chatIds) {
        final success = await provider.shareGoalViaChat(
          goalId: goal.id ?? '',
          chatId: chatId,
        );
        if (!success) allSuccess = false;
      }

      if (allSuccess) {
        AppSnackbar.success(
          'Shared',
          description: 'Goal shared to ${chatIds.length} chat(s)',
        );
        if (context.mounted) {
          await provider.refresh();
        }
      } else {
        AppSnackbar.error(
          'Error',
          description: 'Failed to share to some chats',
        );
        if (context.mounted) {
          await provider.refresh();
        }
      }
    }
  }

  // --------------------------------------------------------------------------
  // Post to Feed (Live / Snapshot)
  // --------------------------------------------------------------------------

  static Future<void> _handlePost(
    BuildContext context,
    LongGoalModel goal,
  ) async {
    final currentUserId = _safeCurrentUserId();
    if (currentUserId == null) {
      AppSnackbar.error('Auth', description: 'Login required to post');
      return;
    }

    final result = await context.pushNamed(
      'postBGDW',
      extra: {
        'currentUserId': currentUserId,
        'item': goal,
        'postType': 'long_goal',
      },
    );
    if (result != null && context.mounted) {
      await context.read<LongGoalsProvider>().refresh();
    }
  }

  static Future<void> _handleViewPost(
    BuildContext context,
    LongGoalModel goal,
  ) async {
    String? postId = goal.socialInfo?.postId;
    final currentUserId = _safeCurrentUserId();
    if (currentUserId == null) {
      AppSnackbar.error('Error', description: 'User not authenticated');
      return;
    }
    if ((postId == null || postId.isEmpty) && goal.id != null) {
      final post = await PostRepository().getPostBySource(
        postType: 'long_goal',
        sourceId: goal.id!,
      );
      postId = post?.id;
    }
    if (postId != null && postId.isNotEmpty && context.mounted) {
      context.pushNamed(
        'userPostFeed',
        extra: {'userId': currentUserId, 'initialPostId': postId},
      );
    } else if (context.mounted) {
      AppSnackbar.error('Error', description: 'Post not found');
    }
  }

  static Future<void> _handleDeletePost(
    BuildContext context,
    LongGoalModel goal,
  ) async {
    final provider = context.read<LongGoalsProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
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
            const Expanded(
              child: Text('Remove Post', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to remove this post from your goal feed?',
          style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
            color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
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

    if (confirmed == true && goal.id != null) {
      final success = await provider.deletePost(goal.id!);
      if (success) {
        AppSnackbar.success('Post removed from feed');
      } else {
        AppSnackbar.error('Failed to remove post');
      }
    }
  }

  // --------------------------------------------------------------------------
  // Delete Goal
  // --------------------------------------------------------------------------

  static Future<void> _handleDeleteGoal(
    BuildContext context,
    LongGoalModel goal, {
    bool popScreenOnDelete = false,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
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
            const Expanded(
              child: Text('Delete Goal', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        content: const Text(
          'Are you sure you want to delete this long term goal? This action cannot be undone and will delete all associated media, posts, and chat shares.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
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

    if (confirmed == true && context.mounted && goal.id != null) {
      final provider = context.read<LongGoalsProvider>();
      final success = await provider.deleteLongGoal(goal.id!);

      if (context.mounted) {
        if (success) {
          AppSnackbar.success('Goal deleted successfully');
          if (popScreenOnDelete) {
            final router = GoRouter.maybeOf(context);
            if (router != null && router.canPop()) {
              router.pop();
            } else if (Navigator.canPop(context)) {
              Navigator.of(context).pop();
            }
          }
        } else {
          AppSnackbar.error('Failed to delete goal');
        }
      }
    }
  }
}
