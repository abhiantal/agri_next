/// Supported wake-up challenge types
enum AlarmChallengeType { none, math, shake }

extension AlarmChallengeTypeExt on AlarmChallengeType {
  String get displayName {
    switch (this) {
      case AlarmChallengeType.none:
        return 'Standard (Slide/Tap)';
      case AlarmChallengeType.math:
        return 'Math Puzzle';
      case AlarmChallengeType.shake:
        return 'Shake Device';
    }
  }

  String get key => name;

  static AlarmChallengeType fromKey(String? key) {
    switch (key) {
      case 'math':
        return AlarmChallengeType.math;
      case 'shake':
        return AlarmChallengeType.shake;
      default:
        return AlarmChallengeType.none;
    }
  }
}

/// Core Timekeeper Alarm model
class TimekeeperAlarmModel {
  final int id;
  final int hour; // 0 - 23
  final int minute; // 0 - 59
  final String label;
  final bool isEnabled;

  /// Repeat days: 1 = Mon, 2 = Tue, 3 = Wed, 4 = Thu, 5 = Fri, 6 = Sat, 7 = Sun
  /// Empty set means one-time alarm
  final Set<int> repeatDays;

  final String soundPath;
  final String soundTitle;
  final double volume; // 0.0 - 1.0
  final int gradualRampSeconds; // 0, 30, 60, 120

  final bool vibrate;
  final String vibrationPattern; // 'standard', 'heartbeat', 'rapid'

  final int snoozeDurationMinutes; // 5, 10, 15, 20
  final int maxSnoozeCount; // -1 for unlimited, 1, 3, 5
  final int snoozeCount;

  final AlarmChallengeType challengeType;
  final String challengeDifficulty; // 'easy', 'medium', 'hard'

  final DateTime createdAt;

  const TimekeeperAlarmModel({
    required this.id,
    required this.hour,
    required this.minute,
    this.label = '',
    this.isEnabled = true,
    this.repeatDays = const {},
    this.soundPath = 'assets/sounds/alarm_default.mp3',
    this.soundTitle = 'Default Alarm',
    this.volume = 1.0,
    this.gradualRampSeconds = 0,
    this.vibrate = true,
    this.vibrationPattern = 'standard',
    this.snoozeDurationMinutes = 10,
    this.maxSnoozeCount = 3,
    this.snoozeCount = 0,
    this.challengeType = AlarmChallengeType.none,
    this.challengeDifficulty = 'easy',
    required this.createdAt,
  });

  /// True if recurring
  bool get isRepeating => repeatDays.isNotEmpty;

  /// Display format: e.g. "07:30"
  String get formattedHourMinute {
    final h = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    final m = minute.toString().padLeft(2, '0');
    return '${h.toString().padLeft(2, '0')}:$m';
  }

  /// Display format for 24h: e.g. "19:30"
  String get formatted24HourMinute {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// AM / PM period string
  String get period => hour >= 12 ? 'PM' : 'AM';

  /// Complete 12h display string: "07:30 AM"
  String get formattedTime => '$formattedHourMinute $period';

  /// Readable repeat summary: "Every day", "Weekdays", "Weekends", "Mon, Wed, Fri", "Once"
  String get repeatSummary {
    if (repeatDays.isEmpty) return 'Once';
    if (repeatDays.length == 7) return 'Every day';

    final weekdays = {1, 2, 3, 4, 5};
    final weekends = {6, 7};

    if (repeatDays.length == 5 && repeatDays.containsAll(weekdays)) {
      return 'Weekdays';
    }
    if (repeatDays.length == 2 && repeatDays.containsAll(weekends)) {
      return 'Weekends';
    }

    final dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final sorted = repeatDays.toList()..sort();
    return sorted.map((d) => dayNames[d - 1]).join(', ');
  }

  /// Calculate the next exact DateTime this alarm should trigger
  DateTime getNextTriggerDateTime({DateTime? fromTime}) {
    final now = fromTime ?? DateTime.now();
    var scheduled = DateTime(now.year, now.month, now.day, hour, minute);

    if (repeatDays.isEmpty) {
      // One-time alarm
      if (scheduled.isBefore(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
      return scheduled;
    }

    // Recurring alarm: find the nearest matching weekday
    for (int i = 0; i < 7; i++) {
      final candidate = scheduled.add(Duration(days: i));
      if (repeatDays.contains(candidate.weekday)) {
        if (candidate.isAfter(now)) {
          return candidate;
        }
      }
    }

    // Fallback: 7 days later
    return scheduled.add(const Duration(days: 7));
  }

  /// Returns remaining time string, e.g. "in 7 hours, 30 minutes"
  String getRemainingTimeText({DateTime? fromTime}) {
    final target = getNextTriggerDateTime(fromTime: fromTime);
    final diff = target.difference(fromTime ?? DateTime.now());

    if (diff.isNegative) return 'now';

    final days = diff.inDays;
    final hours = diff.inHours % 24;
    final minutes = diff.inMinutes % 60;

    final parts = <String>[];
    if (days > 0) parts.add('$days day${days > 1 ? 's' : ''}');
    if (hours > 0) parts.add('$hours hr${hours > 1 ? 's' : ''}');
    if (minutes > 0 || parts.isEmpty) {
      parts.add('$minutes min${minutes > 1 ? 's' : ''}');
    }

    return 'in ${parts.join(', ')}';
  }

  TimekeeperAlarmModel copyWith({
    int? id,
    int? hour,
    int? minute,
    String? label,
    bool? isEnabled,
    Set<int>? repeatDays,
    String? soundPath,
    String? soundTitle,
    double? volume,
    int? gradualRampSeconds,
    bool? vibrate,
    String? vibrationPattern,
    int? snoozeDurationMinutes,
    int? maxSnoozeCount,
    int? snoozeCount,
    AlarmChallengeType? challengeType,
    String? challengeDifficulty,
    DateTime? createdAt,
  }) {
    return TimekeeperAlarmModel(
      id: id ?? this.id,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      label: label ?? this.label,
      isEnabled: isEnabled ?? this.isEnabled,
      repeatDays: repeatDays ?? this.repeatDays,
      soundPath: soundPath ?? this.soundPath,
      soundTitle: soundTitle ?? this.soundTitle,
      volume: volume ?? this.volume,
      gradualRampSeconds: gradualRampSeconds ?? this.gradualRampSeconds,
      vibrate: vibrate ?? this.vibrate,
      vibrationPattern: vibrationPattern ?? this.vibrationPattern,
      snoozeDurationMinutes:
          snoozeDurationMinutes ?? this.snoozeDurationMinutes,
      maxSnoozeCount: maxSnoozeCount ?? this.maxSnoozeCount,
      snoozeCount: snoozeCount ?? this.snoozeCount,
      challengeType: challengeType ?? this.challengeType,
      challengeDifficulty: challengeDifficulty ?? this.challengeDifficulty,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'hour': hour,
      'minute': minute,
      'label': label,
      'isEnabled': isEnabled,
      'repeatDays': repeatDays.toList(),
      'soundPath': soundPath,
      'soundTitle': soundTitle,
      'volume': volume,
      'gradualRampSeconds': gradualRampSeconds,
      'vibrate': vibrate,
      'vibrationPattern': vibrationPattern,
      'snoozeDurationMinutes': snoozeDurationMinutes,
      'maxSnoozeCount': maxSnoozeCount,
      'snoozeCount': snoozeCount,
      'challengeType': challengeType.key,
      'challengeDifficulty': challengeDifficulty,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory TimekeeperAlarmModel.fromJson(Map<String, dynamic> map) {
    final rawId = (map['id'] as num?)?.toInt() ?? 1;
    final rawHour = (map['hour'] as num?)?.toInt() ?? 7;
    final rawMinute = (map['minute'] as num?)?.toInt() ?? 0;
    final rawSnoozeMins = (map['snoozeDurationMinutes'] as num?)?.toInt() ?? 10;
    final rawSnoozeCount = (map['snoozeCount'] as num?)?.toInt() ?? 0;
    final rawGradualRamp = (map['gradualRampSeconds'] as num?)?.toInt() ?? 0;

    return TimekeeperAlarmModel(
      id: rawId <= 0 ? 1 : rawId,
      hour: rawHour.clamp(0, 23),
      minute: rawMinute.clamp(0, 59),
      label: map['label']?.toString() ?? '',
      isEnabled: map['isEnabled'] == null
          ? true
          : (map['isEnabled'] == true || map['isEnabled'] == 1),
      repeatDays: ((map['repeatDays'] as List<dynamic>?) ?? [])
          .whereType<num>()
          .map((e) => e.toInt())
          .where((d) => d >= 1 && d <= 7)
          .toSet(),
      soundPath:
          map['soundPath']?.toString() ?? 'assets/sounds/alarm_default.mp3',
      soundTitle: map['soundTitle']?.toString() ?? 'Default Alarm',
      volume: ((map['volume'] as num?) ?? 1.0).toDouble().clamp(0.0, 1.0),
      gradualRampSeconds: rawGradualRamp.clamp(0, 600),
      vibrate: map['vibrate'] == null
          ? true
          : (map['vibrate'] == true || map['vibrate'] == 1),
      vibrationPattern: map['vibrationPattern']?.toString() ?? 'standard',
      snoozeDurationMinutes: rawSnoozeMins.clamp(1, 120),
      maxSnoozeCount: ((map['maxSnoozeCount'] as num?) ?? 3).toInt(),
      snoozeCount: rawSnoozeCount < 0 ? 0 : rawSnoozeCount,
      challengeType: AlarmChallengeTypeExt.fromKey(
        map['challengeType']?.toString(),
      ),
      challengeDifficulty: map['challengeDifficulty']?.toString() ?? 'easy',
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
