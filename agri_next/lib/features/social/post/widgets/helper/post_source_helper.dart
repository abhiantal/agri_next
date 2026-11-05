import 'package:flutter/material.dart';
import 'package:agri_next/widgets/app_snackbar.dart';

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
    AppSnackbar.info(title: 'Source detail: $sourceRaw');
  }

  static Future<void> showCalendarPopup(
    BuildContext context,
    String source,
    String sourceId,
  ) async {
    AppSnackbar.info(title: 'Calendar view not available for this item');
  }

  static void showItemMediaGallerySheet(
    BuildContext context, {
    required String itemId,
    required String itemType,
  }) {
    AppSnackbar.info(title: 'No media gallery available for this item');
  }

  static void showMediaGalleryPopup(
    BuildContext context,
    String source,
    String sourceId,
  ) {
    AppSnackbar.info(title: 'Media gallery not available for this item');
  }
}
