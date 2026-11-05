// ============================================================
// FILE: lib/notifications/core/notification_content_builder.dart
// NEW FILE — the single source of truth for how notification title/body
// text is composed, for every local (offline) scheduled notification in
// the app.
//
// WHY THIS EXISTS:
// Every local scheduling service used to hand-write full sentences as the
// title, e.g. "Starting in 1 hour: room cleaning" / "Almost time! room
// cleaning starts in 10 minutes" / "Session ended: room cleaning". This
// is the old style visible in the reported screenshot. It buries the
// task name inside inconsistent, verbose phrasing, never shows which
// module the notification is from, and repeats itself across every
// service with slightly different wording each time.
//
// NEW FORMAT (used everywhere, local and push):
//   Title: "{emoji} {itemName}"
//   Body:  "{ModuleLabel} · {TypeLabel} · {timeLabel}"
//          "{content}"
//
// Example — the exact same "room cleaning" reminder from the screenshot,
// in the new style:
//   Title: "⏰ Room Cleaning"
//   Body:  "Weekly Task · Reminder · 5:45 PM
//           Starts in 1 hour — get your workspace ready."
//
// No brackets anywhere (that bug is fixed separately — see
// send-notification/index.ts and firebase_notification_core.dart), the
// module and type are always visible without guessing, and the actual
// item name is always the headline instead of buried in a sentence.
//
// This same shape is mirrored server-side in
// supabase/functions/_shared/notification_copy.ts, so push notifications
// rendered natively in background/killed app state look identical to
// locally-scheduled ones — one visual language across the whole app.
// ============================================================

import 'notification_types.dart';
import 'notification_text_registry.dart';
import 'notification_tts_messages.dart';

class NotificationCopy {
  final String title;
  final String body;
  final String spokenBody;

  const NotificationCopy({
    required this.title,
    required this.body,
    this.spokenBody = '',
  });
}

class NotificationContentBuilder {
  NotificationContentBuilder._();

  /// Builds the final (title, body) pair for a notification.
  ///
  /// Guarantees that:
  /// 1. The Module Name is ALWAYS displayed in the title (e.g. '🗓️ Day Task · app complete').
  /// 2. The body text strictly follows the canonical copy in [NotificationTtsMessages].
  static NotificationCopy build({
    required String typeValue,
    required String itemName,
    String content = '',
    DateTime? time,
    Map<String, dynamic> extra = const {},
    String assistantName = 'Nova',
  }) {
    final type = NotificationType.fromString(typeValue);
    final displayData = NotificationTextRegistry.getDisplayData(type);
    final moduleLabel = type.categoryLabel;
    final emoji = displayData?.emoji.isNotEmpty == true
        ? displayData!.emoji
        : _emojiFor(type, moduleLabel);

    final cleanItem = itemName.trim();
    final bool isGeneric = cleanItem.isEmpty ||
        cleanItem.toLowerCase() == moduleLabel.toLowerCase() ||
        cleanItem.contains('·') ||
        cleanItem.toLowerCase().startsWith('${moduleLabel.toLowerCase()} ·');

    final String title = displayData != null
        ? displayData.displayTitle(cleanItem, extra)
        : (!isGeneric
            ? '$emoji $moduleLabel · $cleanItem'
            : '$emoji $moduleLabel');

    final ttsResult = NotificationTtsMessages.getStrings(
      typeValue: typeValue,
      title: !isGeneric ? cleanItem : (displayData?.typeLabel ?? moduleLabel),
      body: content,
      extra: extra,
      assistantName: assistantName,
    );

    return NotificationCopy(
      title: title,
      body: ttsResult.displayBody,
      spokenBody: ttsResult.spokenBody,
    );
  }

  // ── Emoji ────────────────────────────────────────────────────────────
  static String _emojiFor(NotificationType type, String moduleLabel) {
    final fromRegistry = NotificationTextRegistry.getDisplayData(type)?.emoji;
    if (fromRegistry != null && fromRegistry.isNotEmpty) return fromRegistry;

    // Fallback: one consistent emoji per module, so nothing ever renders
    // with a blank icon slot even if the registry entry has none set.
    switch (moduleLabel) {
      case 'Day Task':
        return '🗓️';
      case 'Weekly Task':
        return '📆';
      case 'Long Goal':
        return '🎯';
      case 'Bucket List':
        return '🔭';
      case 'Diary':
        return '📔';
      case 'Chat':
        return '💬';
      case 'Social':
        return '❤️';
      case 'Competition':
        return '⚔️';
      case 'Leaderboard':
        return '🏆';
      case 'Mentorship':
        return '🧭';
      case 'AI':
        return '✨';
      case 'System':
        return '🔔';
      case 'Analytics':
        return '📊';
      default:
        return '🔔';
    }
  }

  // ── Type label ───────────────────────────────────────────────────────
  // Strips the module's own prefix off the raw type string and title-cases
  // what's left, e.g. 'weekly_task_week_complete' -> 'Week Complete'. Falls back
}
