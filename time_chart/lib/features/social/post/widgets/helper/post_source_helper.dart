import 'package:time_chart/features/personal/shared_widgets/media_gallery/item_media_gallery_sheet.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import 'package:time_chart/widgets/app_snackbar.dart';

import 'package:time_chart/features/personal/task_model/week_task/providers/week_task_provider.dart';
import 'package:time_chart/features/personal/task_model/week_task/widgets/week_task_calendar_widget.dart';

import 'package:time_chart/features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import 'package:time_chart/features/personal/task_model/long_goal/widgets/long_goal_calendar_widget.dart';

import 'package:time_chart/features/personal/bucket_model/providers/bucket_provider.dart';
import 'package:time_chart/features/personal/bucket_model/widgets/bucket_calendar_widget.dart';

class PostSourceHelper {
  static bool isWeekTask(String s) {
    final clean = s.toLowerCase().replaceAll('_', '').replaceAll(' ', '');
    return clean == 'week' ||
        clean == 'weekly' ||
        clean == 'weektask' ||
        clean == 'weeklytask';
  }

  static bool isDayTask(String s) {
    final clean = s.toLowerCase().replaceAll('_', '').replaceAll(' ', '');
    return clean == 'day' ||
        clean == 'daily' ||
        clean == 'daytask' ||
        clean == 'dailytask';
  }

  static bool isLongGoal(String s) {
    final clean = s.toLowerCase().replaceAll('_', '').replaceAll(' ', '');
    return clean == 'goal' ||
        clean == 'goals' ||
        clean == 'longgoal' ||
        clean == 'longgoals';
  }

  static bool isBucket(String s) {
    final clean = s.toLowerCase().replaceAll('_', '').replaceAll(' ', '');
    return clean == 'bucket' ||
        clean == 'bucketlist' ||
        clean == 'bucketmodel';
  }

  static bool isDiary(String s) {
    final clean = s.toLowerCase().replaceAll('_', '').replaceAll(' ', '');
    return clean == 'diary' ||
        clean == 'diaryentry' ||
        clean == 'diarymodel';
  }

  static void navigateToSourceDetail(
    BuildContext context,
    String sourceRaw,
    String sourceId, {
    dynamic extra,
  }) {
    if (isBucket(sourceRaw)) {
      context.pushNamed(
        'bucketDetailScreen',
        pathParameters: {'bucketId': sourceId},
        extra: extra,
      );
    } else if (isLongGoal(sourceRaw)) {
      context.pushNamed(
        'longGoalDetailScreen',
        pathParameters: {'goalId': sourceId},
        extra: extra,
      );
    } else if (isWeekTask(sourceRaw)) {
      context.pushNamed(
        'weekTaskDetailScreen',
        pathParameters: {'taskId': sourceId},
        extra: extra,
      );
    } else if (isDayTask(sourceRaw)) {
      context.pushNamed(
        'dayTaskDetailScreen',
        pathParameters: {'taskId': sourceId},
        extra: extra,
      );
    } else if (isDiary(sourceRaw)) {
      context.pushNamed(
        'diaryEntryDetailScreen',
        pathParameters: {'entryId': sourceId},
        extra: extra,
      );
    }
  }

  static Future<void> showCalendarPopup(
    BuildContext context,
    String source,
    String sourceId,
  ) async {
    try {
      if (isWeekTask(source)) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const Center(child: FuturisticLoadingIndicator()),
        );

        final task = await context.read<WeekTaskProvider>().getTaskByIdAsync(
          sourceId,
        );

        if (context.mounted) {
          Navigator.pop(context);
          if (task != null) {
            WeekTaskCalendarWidget.show(context, task: task);
          } else {
            AppSnackbar.error('Could not load weekly task data.');
          }
        }
        return;
      }

      if (isLongGoal(source)) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const Center(child: FuturisticLoadingIndicator()),
        );

        final goal = await context.read<LongGoalsProvider>().getLongGoal(
          sourceId,
        );

        if (context.mounted) {
          Navigator.pop(context);
          if (goal != null) {
            LongGoalCalendarWidget.show(context, goal: goal);
          } else {
            AppSnackbar.error('Could not load long goal data.');
          }
        }
        return;
      }

      if (isBucket(source)) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const Center(child: FuturisticLoadingIndicator()),
        );

        // Uses refreshBucket to fetch from database if missing locally
        final bucket = await context.read<BucketProvider>().refreshBucket(
          sourceId,
        );

        if (context.mounted) {
          Navigator.pop(context);
          if (bucket != null) {
            BucketCalendarWidget.show(context, bucket: bucket);
          } else {
            AppSnackbar.error('Could not load bucket list data.');
          }
        }
        return;
      }

      AppSnackbar.info(title: 'No calendar available for this post type');
    } catch (e) {
      AppSnackbar.error('Error opening calendar');
    }
  }

  static Future<void> showMediaGalleryPopup(
    BuildContext context,
    String source,
    String sourceId,
  ) async {
    try {
      if (isWeekTask(source)) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const Center(child: FuturisticLoadingIndicator()),
        );

        final task = await context.read<WeekTaskProvider>().getTaskByIdAsync(
          sourceId,
        );

        if (context.mounted) {
          Navigator.pop(context);
          if (task != null) {
            ItemMediaGallerySheet.show(context, weekTask: task);
          } else {
            AppSnackbar.error('Could not load weekly task media.');
          }
        }
        return;
      }

      if (isLongGoal(source)) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const Center(child: FuturisticLoadingIndicator()),
        );

        final goal = await context.read<LongGoalsProvider>().getLongGoal(
          sourceId,
        );

        if (context.mounted) {
          Navigator.pop(context);
          if (goal != null) {
            ItemMediaGallerySheet.show(context, longGoal: goal);
          } else {
            AppSnackbar.error('Could not load long goal media.');
          }
        }
        return;
      }

      if (isBucket(source)) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const Center(child: FuturisticLoadingIndicator()),
        );

        final bucket = await context.read<BucketProvider>().refreshBucket(
          sourceId,
        );

        if (context.mounted) {
          Navigator.pop(context);
          if (bucket != null) {
            ItemMediaGallerySheet.show(context, bucket: bucket);
          } else {
            AppSnackbar.error('Could not load bucket list media.');
          }
        }
        return;
      }

      AppSnackbar.info(title: 'No media gallery available for this post type');
    } catch (e) {
      AppSnackbar.error('Error opening media gallery');
    }
  }
}
