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

import 'package:intl/intl.dart';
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

  static final RegExp _leadingEmojiOrSpace = RegExp(
    r'^[\s\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]+',
    unicode: true,
  );
  static final RegExp _bracketPrefix = RegExp(r'^\[[^\]]+\]\s*');
  static final RegExp _eyebrowPrefix = RegExp(
    r'^([^\n]+?[·•][^\n]+?)(?:\r?\n|$)',
  );
  static final RegExp _selfQuotedHeaderBody = RegExp(
    r"""^['"\u2018\u2019\u201C\u201D][^'"\u2018\u2019\u201C\u201D]*[·•][^'"\u2018\u2019\u201C\u201D]*['"\u2018\u2019\u201C\u201D](?:\s|$)""",
  );
  static final RegExp _quotedItemPattern = RegExp(
    r"""['"\u2018\u2019\u201C\u201D]([^'"\u2018\u2019\u201C\u201D]{2,80})['"\u2018\u2019\u201C\u201D]""",
  );

  static const Set<String> _knownModuleHeaders = {
    'bucket list',
    'day task',
    'weekly task',
    'long goal',
    'diary',
    'chat',
    'social',
    'stories',
    'system',
    'analytics',
    'dashboard',
    'competition',
    'leaderboard',
    'mentorship',
    'weekend pass',
    'trial pass',
    'upgrade',
    'streak',
    'reward',
    'subscription',
    'boost',
    'notification',
    'pomodoro',
    'timepromo',
    'timekeeper',
    'focus',
    'studybook',
  };

  static const Set<String> _genericPlaceholders = {
    '',
    'notification',
    'no title',
    'this item',
    'update',
    'reminder',
    'started',
    'overdue',
    'status',
    'status summary',
    'status review',
    'feedback check',
    'progress check',
    'midpoint check',
    'deadline approaching',
    'streak status',
  };

  static String stripLeadingEmoji(String text) {
    return text.replaceFirst(_leadingEmojiOrSpace, '').trim();
  }

  /// Returns true when [candidate] is empty, a generic placeholder, or an
  /// already-formatted `{emoji} {Module} · {TypeLabel}` header.
  static bool isHeaderOrPlaceholder(
    String candidate, {
    NotificationType? type,
  }) {
    final trimmed = candidate.trim();
    if (trimmed.isEmpty) return true;
    final clean = stripLeadingEmoji(
      trimmed,
    ).replaceFirst(_bracketPrefix, '').trim();
    final lower = clean.toLowerCase();
    if (_genericPlaceholders.contains(lower)) return true;

    if (type != null && type != NotificationType.defaultType) {
      final moduleLower = type.categoryLabel.toLowerCase();
      if (lower == moduleLower) return true;
      final reg = NotificationTextRegistry.getDisplayData(type);
      if (reg != null) {
        if (lower == reg.module.toLowerCase() ||
            lower == reg.typeLabel.toLowerCase()) {
          return true;
        }
        if (lower ==
                '${reg.module.toLowerCase()} · ${reg.typeLabel.toLowerCase()}' ||
            lower ==
                '${reg.module.toLowerCase()} • ${reg.typeLabel.toLowerCase()}') {
          return true;
        }
      }
    }

    if (clean.contains('·') || clean.contains('•')) {
      final parts = clean.split(RegExp(r'\s*[·•]\s*'));
      if (parts.isNotEmpty &&
          _knownModuleHeaders.contains(parts.first.trim().toLowerCase())) {
        return true;
      }
    }
    return false;
  }

  /// Extracts a real entity or person name from raw title / payload / legacy body,
  /// never returning formatted headers like "📅 Day Task · Reminder".
  static String extractCleanItemName({
    String rawTitle = '',
    Map<String, dynamic> extra = const {},
    String typeValue = '',
    String bodyHint = '',
  }) {
    final type = typeValue.isNotEmpty
        ? NotificationType.fromString(typeValue)
        : null;

    final candidates = <dynamic>[
      rawTitle,
      extra['item_name'],
      extra['itemName'],
      extra['task_name'],
      extra['taskName'],
      extra['goal_name'],
      extra['goalName'],
      extra['bucket_name'],
      extra['bucketName'],
      extra['sender_name'],
      extra['senderName'],
      extra['actor_name'],
      extra['actorName'],
      extra['partner_name'],
      extra['partnerName'],
      extra['mentor_name'],
      extra['mentorName'],
      extra['mentee_name'],
      extra['menteeName'],
      extra['group_name'],
      extra['groupName'],
      extra['community_name'],
      extra['communityName'],
      extra['battle_name'],
      extra['battleName'],
      extra['competition_name'],
      extra['competitionName'],
      extra['reward'],
      extra['name'],
      extra['title'],
    ];

    for (final raw in candidates) {
      if (raw == null) continue;
      final str = stripLeadingEmoji(raw.toString()).trim();
      if (str.isNotEmpty && !isHeaderOrPlaceholder(str, type: type)) {
        return str;
      }
    }

    // Legacy fallback: recover quoted entity name like "'room cleaning' is now underway"
    // or "Session concluded for 'room cleaning'." while rejecting quoted headers.
    if (bodyHint.isNotEmpty) {
      final match = _quotedItemPattern.firstMatch(bodyHint);
      if (match != null) {
        final quoted = stripLeadingEmoji(match.group(1) ?? '').trim();
        if (quoted.isNotEmpty && !isHeaderOrPlaceholder(quoted, type: type)) {
          return quoted;
        }
      }
    }

    // Special streak-days enrichment for analytics streak notifications
    if (typeValue == 'dashboard_streak_status' ||
        typeValue == 'subscription_streak_nudge') {
      final days = int.tryParse((extra['streak_days'] ?? '').toString());
      if (days != null && days >= 2) {
        return '$days-Day Streak';
      }
    }

    return '';
  }

  /// Cleans legacy eyebrow prefixes and corrupted self-quoted headers from incoming body text.
  static String sanitizeContent(String rawBody) {
    var text = rawBody.trim();
    if (text.isEmpty) return '';

    // Drop multi-line eyebrow ("Day Task · Reminder · 5:45 PM\n...")
    final multiLineEyebrow = RegExp(
      r'^[^\n]{2,80}[·•][^\n]{2,80}\r?\n',
    ).firstMatch(text);
    if (multiLineEyebrow != null) {
      text = text.substring(multiLineEyebrow.end).trim();
    }

    // Drop broken self-quoted header bodies like "'📅 Day Task · Reminder' starts in 10 minutes."
    if (_selfQuotedHeaderBody.hasMatch(text)) {
      return '';
    }

    final leadingQuotedMatch = _quotedItemPattern.matchAsPrefix(text);
    if (leadingQuotedMatch != null) {
      final quotedHeader = (leadingQuotedMatch.group(1) ?? '').trim();
      if (isHeaderOrPlaceholder(quotedHeader)) {
        return '';
      }
    }

    return text;
  }

  /// Builds the canonical headline title (`{emoji} {itemName}` or `{emoji} {Module} · {TypeLabel}`).
  static String formatTitle({
    required String typeValue,
    String itemName = '',
    Map<String, dynamic> extra = const {},
  }) {
    final type = NotificationType.fromString(typeValue);
    final displayData = NotificationTextRegistry.getDisplayData(type);
    final moduleLabel = displayData?.module ?? type.categoryLabel;
    final typeLabel =
        displayData?.typeLabel ?? _humanizeSubType(typeValue, moduleLabel);
    final emoji = displayData?.emoji.isNotEmpty == true
        ? displayData!.emoji
        : _emojiFor(type, moduleLabel);

    final cleanItem = extractCleanItemName(
      rawTitle: itemName,
      extra: extra,
      typeValue: typeValue,
    );

    if (cleanItem.isNotEmpty) {
      return '$emoji $cleanItem';
    }
    return '$emoji $moduleLabel · $typeLabel';
  }

  /// Builds the final (title, body, spokenBody) tuple using unified copy rules.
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
    final moduleLabel = displayData?.module ?? type.categoryLabel;
    final typeLabel =
        displayData?.typeLabel ?? _humanizeSubType(typeValue, moduleLabel);
    final emoji = displayData?.emoji.isNotEmpty == true
        ? displayData!.emoji
        : _emojiFor(type, moduleLabel);

    final cleanItem = extractCleanItemName(
      rawTitle: itemName,
      extra: extra,
      typeValue: typeValue,
      bodyHint: content,
    );

    final cleanContent = sanitizeContent(content);

    final String title = cleanItem.isNotEmpty
        ? '$emoji $cleanItem'
        : '$emoji $moduleLabel · $typeLabel';

    final ttsResult = NotificationTtsMessages.getStrings(
      typeValue: typeValue,
      title: cleanItem,
      body: cleanContent,
      extra: extra,
      assistantName: assistantName,
    );

    final String timeLabel = time != null
        ? DateFormat('h:mm a').format(time.toLocal())
        : '';

    final String messageText = ttsResult.displayBody.trim();
    final String headerEyebrow = timeLabel.isNotEmpty
        ? '$moduleLabel · $typeLabel · $timeLabel'
        : '$moduleLabel · $typeLabel';

    final bool includeEyebrow = cleanItem.isNotEmpty || timeLabel.isNotEmpty;
    final String finalBody =
        includeEyebrow &&
            !_eyebrowPrefix.hasMatch(messageText) &&
            messageText.isNotEmpty
        ? '$headerEyebrow\n$messageText'
        : (messageText.isNotEmpty ? messageText : headerEyebrow);

    return NotificationCopy(
      title: title,
      body: finalBody,
      spokenBody: ttsResult.spokenBody,
    );
  }

  /// Convenience builder for FCM push payloads, local fallback notifications,
  /// and inbox normalization where raw title may already be a formatted header.
  static NotificationCopy buildFromRemoteData({
    required String typeValue,
    String rawTitle = '',
    String rawBody = '',
    Map<String, dynamic> data = const {},
    DateTime? time,
    String assistantName = 'Nova',
  }) {
    final cleanItem = extractCleanItemName(
      rawTitle: rawTitle,
      extra: data,
      typeValue: typeValue,
      bodyHint: rawBody,
    );
    return build(
      typeValue: typeValue,
      itemName: cleanItem,
      content: rawBody,
      time: time,
      extra: data,
      assistantName: assistantName,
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
  static String _humanizeSubType(String typeValue, String moduleLabel) {
    final lowerType = typeValue.trim().toLowerCase();
    if (lowerType.isEmpty) return 'Update';
    final prefix = '${moduleLabel.toLowerCase().replaceAll(' ', '_')}_';
    final stripped = lowerType.startsWith(prefix)
        ? lowerType.substring(prefix.length)
        : lowerType;
    final words = stripped.split('_').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return 'Update';
    return words
        .map((w) => w[0].toUpperCase() + (w.length > 1 ? w.substring(1) : ''))
        .join(' ');
  }
}
