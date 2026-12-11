// lib/core/utils/time_picker_helper.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Helper class to auto-resolve, pick, parse, and format times across the app.
class TimePickerHelper {
  // ============================================================
  // SMART PICKER & AM/PM RESOLUTION
  // ============================================================

  /// Intelligently resolves AM/PM for a picked [TimeOfDay].
  ///
  /// Heuristics applied:
  /// 1. If [referenceStartTime] is provided (e.g. when picking an end time):
  ///    If the picked time is earlier than or equal to [referenceStartTime] in AM mode,
  ///    and converting it to PM would make it later than [referenceStartTime],
  ///    it is automatically converted to PM.
  /// 2. For task scheduling, selecting hours 1..6 (1:00 AM to 6:59 AM) almost always
  ///    means afternoon/evening hours (1:00 PM to 6:59 PM). E.g. selecting "4 o'clock"
  ///    on a 12-hour dial clock defaults to 4:00 AM if AM was active, but user intends 4:00 PM.
  /// 3. Midnight (12:00 AM, hour 0) defaults to noon (12:00 PM, hour 12) for task scheduling.
  static TimeOfDay autoResolveTimeOfDay({
    required TimeOfDay picked,
    TimeOfDay? referenceStartTime,
  }) {
    // Rule 1: Match against reference start time (for End Time)
    if (referenceStartTime != null) {
      final startMinutes =
          referenceStartTime.hour * 60 + referenceStartTime.minute;
      final pickedMinutes = picked.hour * 60 + picked.minute;

      if (pickedMinutes <= startMinutes && picked.period == DayPeriod.am) {
        final pmHour = picked.hour + 12;
        final pmMinutes = pmHour * 60 + picked.minute;
        if (pmMinutes > startMinutes && pmMinutes < 1440) {
          return TimeOfDay(hour: pmHour, minute: picked.minute);
        }
      }
    }

    // Rule 2: Active scheduling hours heuristic
    // If user selects 1..6 in AM mode (1:00 AM - 6:59 AM), auto-select PM (13:00 - 18:59).
    if (picked.period == DayPeriod.am && picked.hour >= 1 && picked.hour <= 6) {
      return TimeOfDay(hour: picked.hour + 12, minute: picked.minute);
    }

    // Rule 3: 12:00 AM (midnight / hour 0) -> 12:00 PM (noon / hour 12)
    if (picked.hour == 0) {
      return TimeOfDay(hour: 12, minute: picked.minute);
    }

    return picked;
  }

  /// Shows a time picker with smart initial time and automatic AM/PM resolution.
  static Future<TimeOfDay?> showSmartTimePicker({
    required BuildContext context,
    TimeOfDay? initialTime,
    TimeOfDay? referenceStartTime,
    String? helpText,
    TimePickerEntryMode initialEntryMode = TimePickerEntryMode.dial,
    TransitionBuilder? builder,
  }) async {
    // Determine smart initial time
    TimeOfDay resolvedInitial;
    if (initialTime != null) {
      // If initialTime is in AM and before referenceStartTime, use PM or referenceStartTime + 1h
      if (referenceStartTime != null &&
          initialTime.period == DayPeriod.am &&
          (initialTime.hour * 60 + initialTime.minute) <=
              (referenceStartTime.hour * 60 + referenceStartTime.minute)) {
        resolvedInitial = TimeOfDay(
          hour: (referenceStartTime.hour + 1) % 24,
          minute: referenceStartTime.minute,
        );
      } else {
        resolvedInitial = initialTime;
      }
    } else if (referenceStartTime != null) {
      resolvedInitial = TimeOfDay(
        hour: (referenceStartTime.hour + 1) % 24,
        minute: referenceStartTime.minute,
      );
    } else {
      final now = TimeOfDay.now();
      // If now is overnight (1..6 AM), default picker to afternoon (1..6 PM)
      resolvedInitial = (now.hour >= 1 && now.hour <= 6)
          ? TimeOfDay(hour: now.hour + 12, minute: now.minute)
          : now;
    }

    final picked = await showTimePicker(
      context: context,
      initialTime: resolvedInitial,
      helpText: helpText,
      initialEntryMode: initialEntryMode,
      builder:
          builder ??
          (ctx, child) {
            return Theme(
              data: Theme.of(ctx).copyWith(
                timePickerTheme: TimePickerThemeData(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              child: child!,
            );
          },
    );

    if (picked == null) return null;

    return autoResolveTimeOfDay(
      picked: picked,
      referenceStartTime: referenceStartTime,
    );
  }

  // ============================================================
  // FORMATTING HELPERS
  // ============================================================

  /// Format [TimeOfDay] to a display string like "9:00 AM" or "09:00".
  static String formatTimeOfDay(
    TimeOfDay? time, {
    BuildContext? context,
    bool use24Hour = false,
    bool lowercaseAmPm = false,
    String fallback = '—',
  }) {
    if (time == null) return fallback;

    if (use24Hour) {
      final h = time.hour.toString().padLeft(2, '0');
      final m = time.minute.toString().padLeft(2, '0');
      return '$h:$m';
    }

    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    final formattedPeriod = lowercaseAmPm ? period.toLowerCase() : period;
    return '$hour:$minute $formattedPeriod';
  }

  /// Format any time representation (String, TimeOfDay, DateTime) into
  /// standard user-friendly time string (e.g. "9:00 AM" or "09:00").
  static String formatTimeString(
    dynamic time, {
    String fallback = '—',
    bool use24Hour = false,
    bool lowercaseAmPm = false,
    DateTime? fallbackDt,
  }) {
    if (time == null ||
        (time is String &&
            (time.trim().isEmpty ||
                time.trim() == '—' ||
                time.trim() == '--:--'))) {
      if (fallbackDt != null &&
          (fallbackDt.hour != 0 || fallbackDt.minute != 0)) {
        return formatTimeOfDay(
          TimeOfDay.fromDateTime(fallbackDt.toLocal()),
          use24Hour: use24Hour,
          lowercaseAmPm: lowercaseAmPm,
          fallback: fallback,
        );
      }
      return fallback;
    }

    if (time is TimeOfDay) {
      return formatTimeOfDay(
        time,
        use24Hour: use24Hour,
        lowercaseAmPm: lowercaseAmPm,
        fallback: fallback,
      );
    }

    if (time is DateTime) {
      return formatTimeOfDay(
        TimeOfDay.fromDateTime(time.toLocal()),
        use24Hour: use24Hour,
        lowercaseAmPm: lowercaseAmPm,
        fallback: fallback,
      );
    }

    final tod = parseTimeString(time);
    if (tod != null) {
      return formatTimeOfDay(tod, use24Hour: use24Hour, fallback: fallback);
    }

    return time.toString();
  }

  /// Format time as standard 24-hour string "HH:mm" (e.g. "09:00", "14:30").
  static String format24Hour(dynamic time, {String fallback = '00:00'}) {
    if (time == null) return fallback;
    if (time is TimeOfDay) {
      return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    }
    if (time is DateTime) {
      return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    }
    final tod = parseTimeString(time);
    if (tod != null) {
      return '${tod.hour.toString().padLeft(2, '0')}:${tod.minute.toString().padLeft(2, '0')}';
    }
    return time.toString();
  }

  /// Formats [TimeOfDay] into a slot string ("HH:mm:ss" or "HH:mm").
  static String formatSlotString(
    TimeOfDay time, {
    bool includeSeconds = false,
  }) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return includeSeconds ? '$h:$m:00' : '$h:$m';
  }

  // ============================================================
  // PARSING HELPERS
  // ============================================================

  /// Parse any time representation (String, DateTime, TimeOfDay) to [TimeOfDay].
  ///
  /// Supports:
  /// - "9:00 AM", "09:00 PM", "12:30 am", "5:00 PM"
  /// - "09:00", "14:30", "09:00:00", "14:30:00"
  /// - [DateTime] and [TimeOfDay] instances
  static TimeOfDay? parseTimeString(dynamic time) {
    if (time == null) return null;
    if (time is TimeOfDay) return time;
    if (time is DateTime) {
      return TimeOfDay(hour: time.hour, minute: time.minute);
    }

    if (time is! String) {
      time = time.toString();
    }

    final cleanTime = time.trim();
    if (cleanTime.isEmpty || cleanTime == '—' || cleanTime == '--:--') {
      return null;
    }

    // 1. Fast regex parse for "HH:mm", "HH:mm:ss", "h:mm a", etc.
    final regex = RegExp(
      r'^(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(AM|PM)?$',
      caseSensitive: false,
    );
    final match = regex.firstMatch(cleanTime);
    if (match != null) {
      int hour = int.parse(match.group(1)!);
      final minute = int.parse(match.group(2)!);
      final period = match.group(4)?.toUpperCase();

      if (period == 'PM' && hour != 12) {
        hour += 12;
      } else if (period == 'AM' && hour == 12) {
        hour = 0;
      }

      if (hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59) {
        return TimeOfDay(hour: hour, minute: minute);
      }
    }

    // 2. Fallback parse with DateFormat patterns
    final formats = [
      DateFormat('h:mm a'),
      DateFormat('hh:mm a'),
      DateFormat('H:mm'),
      DateFormat('HH:mm'),
      DateFormat('H:mm:ss'),
      DateFormat('HH:mm:ss'),
    ];

    final upperClean = cleanTime.toUpperCase();
    for (final format in formats) {
      try {
        final parsed = format.parse(upperClean);
        int h = parsed.hour;
        if (!upperClean.contains('AM') && !upperClean.contains('PM')) {
          if (h >= 1 && h <= 6) h += 12;
        }
        return TimeOfDay(hour: h, minute: parsed.minute);
      } catch (_) {
        continue;
      }
    }

    return null;
  }

  /// Parse time representation to [TimeOfDay], with a guaranteed fallback default.
  static TimeOfDay parseTimeStringOrDefault(
    dynamic time, {
    TimeOfDay defaultTime = const TimeOfDay(hour: 9, minute: 0),
  }) {
    return parseTimeString(time) ?? defaultTime;
  }

  /// Parse any time representation to minutes from midnight (0..1439).
  ///
  /// Returns [fallback] (default -1) if unparseable.
  static int parseTimeToMinutes(dynamic time, {int fallback = -1}) {
    if (time == null) return fallback;
    if (time is DateTime) return time.hour * 60 + time.minute;
    if (time is TimeOfDay) return time.hour * 60 + time.minute;

    final tod = parseTimeString(time);
    if (tod != null) {
      return tod.hour * 60 + tod.minute;
    }
    return fallback;
  }

  /// Convenience alias for [parseTimeToMinutes] with default fallback of 0.
  static int toMinutes(dynamic time, {int fallback = 0}) {
    return parseTimeToMinutes(time, fallback: fallback);
  }

  // ============================================================
  // COMPARISON & DURATION HELPERS
  // ============================================================

  /// Compare two time representations. Returns negative if timeA < timeB,
  /// 0 if equal, and positive if timeA > timeB.
  static int compare(dynamic timeA, dynamic timeB) {
    final a = parseTimeToMinutes(timeA, fallback: 0);
    final b = parseTimeToMinutes(timeB, fallback: 0);
    return a.compareTo(b);
  }

  /// Calculates duration in minutes from [startTime] to [endTime].
  ///
  /// Handles overnight spans (e.g. 11:00 PM to 2:00 AM wraps to +1440 min).
  static int differenceInMinutes(dynamic startTime, dynamic endTime) {
    final start = parseTimeToMinutes(startTime, fallback: 0);
    final end = parseTimeToMinutes(endTime, fallback: 0);
    int diff = end - start;
    if (diff < 0) diff += 1440;
    return diff;
  }

  /// Checks if two time intervals [startA, endA] and [startB, endB] in minutes overlap.
  static bool isOverlapping(int startA, int endA, int startB, int endB) {
    if (startA < 0 || endA < 0 || startB < 0 || endB < 0) return false;
    return startA < endB && endA > startB;
  }

  // ============================================================
  // TIMEZONE & DATETIME HELPERS
  // ============================================================

  /// Safely converts any [DateTime] or ISO-8601 string to a device local [DateTime].
  ///
  /// Guarantees that time comparisons (e.g. `DateTime.now().isAfter(...)`) are
  /// evaluated in the same timezone context to avoid UTC offset discrepancies.
  static DateTime? toLocal(dynamic dateTimeOrString) {
    if (dateTimeOrString == null) return null;
    if (dateTimeOrString is DateTime) return dateTimeOrString.toLocal();
    if (dateTimeOrString is String) {
      final parsed = DateTime.tryParse(dateTimeOrString);
      return parsed?.toLocal();
    }
    return null;
  }

  /// Combines a [date] (date component) with a [time] (time component) into a single
  /// device local [DateTime].
  ///
  /// [time] can be a [TimeOfDay], [DateTime], or time string (e.g., "17:30", "5:30 PM").
  static DateTime combineDateAndTime(
    DateTime date,
    dynamic time, {
    int defaultHour = 9,
    int defaultMinute = 0,
  }) {
    final localDate = date.toLocal();
    int hour = defaultHour;
    int minute = defaultMinute;

    if (time is TimeOfDay) {
      hour = time.hour;
      minute = time.minute;
    } else if (time is DateTime) {
      final localTime = time.toLocal();
      hour = localTime.hour;
      minute = localTime.minute;
    } else if (time != null) {
      final tod = parseTimeString(time);
      if (tod != null) {
        hour = tod.hour;
        minute = tod.minute;
      }
    }

    return DateTime(
      localDate.year,
      localDate.month,
      localDate.day,
      hour,
      minute,
    );
  }

  /// Checks if the given [time] (or full [DateTime]) is in the past relative to [DateTime.now()].
  ///
  /// Automatically normalizes both operands to the local timezone.
  static bool isPast(dynamic time, {DateTime? onDate}) {
    final now = DateTime.now();
    if (time is DateTime) {
      return now.isAfter(time.toLocal());
    }
    final target = combineDateAndTime(onDate ?? now, time);
    return now.isAfter(target);
  }

  /// Checks if [DateTime.now()] is currently within the active session window
  /// between [startTime] and [endTime].
  static bool isWithinWindow({
    required dynamic startTime,
    required dynamic endTime,
    DateTime? onDate,
  }) {
    final now = DateTime.now();
    final date = onDate ?? now;
    final start = startTime is DateTime
        ? startTime.toLocal()
        : combineDateAndTime(date, startTime);
    final end = endTime is DateTime
        ? endTime.toLocal()
        : combineDateAndTime(date, endTime);

    return now.isAfter(start) && now.isBefore(end);
  }
}

/// Global alias for backward compatibility across modules
typedef TimeFormatHelper = TimePickerHelper;
