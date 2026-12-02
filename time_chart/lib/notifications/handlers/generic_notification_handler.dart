// ============================================================
// FILE: lib/notifications/handlers/generic_notification_handler.dart
// Generic notification handler
// ============================================================

import 'package:flutter/material.dart';
import '../../widgets/logger.dart';
import '../core/notification_handler_interface.dart';
import '../core/notification_types.dart';
import '../core/notification_text_registry.dart';
import '../core/notification_content_builder.dart';
import '../../core/navigation/notification_navigation_handler.dart';

class GenericNotificationHandler extends NotificationHandler {
  @override
  String get handlerId => 'generic_handler';

  @override
  List<NotificationType> get supportedTypes => NotificationType.values.toList();

  @override
  Future<bool> handleNotificationTap(
    BuildContext context,
    NotificationData data,
  ) async {
    logI('🔔 Notification tapped: ${data.type}');
    await NotificationNavigationHandler.instance.navigateForNotification(
      context,
      data,
    );
    return true;
  }

  @override
  Future<bool> handleForegroundNotification(NotificationData data) async {
    logI('🔔 Notification in foreground: ${data.type}');
    return true;
  }

  @override
  Future<bool> handleBackgroundNotification(NotificationData data) async {
    logI('🔔 Notification in background: ${data.type}');
    return true;
  }

  @override
  Future<Map<String, dynamic>?> customNotificationDisplay(
    NotificationData data,
  ) async {
    try {
      final displayData = NotificationTextRegistry.getDisplayData(
        data.notificationType,
      );
      if (displayData == null) return null;

      final copy = NotificationContentBuilder.buildFromRemoteData(
        typeValue: data.type,
        rawTitle: data.title,
        rawBody: data.body,
        data: data.data,
      );

      return {
        'icon': '@drawable/ic_notification',
        'playSound': true,
        'title': copy.title,
        'body': copy.body,
        'spokenBody': copy.spokenBody,
        'priority': 'high',
        'color': displayData.colorHex,
      };
    } catch (e) {
      logE('❌ Error customizing notification display: $e');
      return null;
    }
  }
}
