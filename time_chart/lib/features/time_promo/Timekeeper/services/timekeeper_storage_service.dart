import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/timekeeper_alarm_model.dart';

/// Handles local persistent storage of Timekeeper alarms.
/// Uses a private key so it never collides with any other system or module.
class TimekeeperStorageService {
  static const String _storageKey = 'timekeeper_alarms_list_v1';

  static TimekeeperStorageService? _instance;
  TimekeeperStorageService._();

  static TimekeeperStorageService get instance =>
      _instance ??= TimekeeperStorageService._();

  /// Retrieve all stored alarms
  Future<List<TimekeeperAlarmModel>> loadAlarms() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_storageKey);
      if (jsonString == null || jsonString.isEmpty) {
        return _getInitialDefaultAlarms();
      }

      final List<dynamic> rawList = jsonDecode(jsonString) as List<dynamic>;
      final alarms = rawList
          .map(
            (item) =>
                TimekeeperAlarmModel.fromJson(item as Map<String, dynamic>),
          )
          .toList();

      // Sort alarms by hour and minute
      alarms.sort((a, b) {
        final cmpHour = a.hour.compareTo(b.hour);
        if (cmpHour != 0) return cmpHour;
        return a.minute.compareTo(b.minute);
      });

      return alarms;
    } catch (e) {
      return _getInitialDefaultAlarms();
    }
  }

  /// Persist the complete list of alarms
  Future<bool> saveAlarms(List<TimekeeperAlarmModel> alarms) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawList = alarms.map((a) => a.toJson()).toList();
      return await prefs.setString(_storageKey, jsonEncode(rawList));
    } catch (_) {
      return false;
    }
  }

  /// Helper providing a sensible default alarm for first launch
  List<TimekeeperAlarmModel> _getInitialDefaultAlarms() {
    return [
      TimekeeperAlarmModel(
        id: 500001,
        hour: 7,
        minute: 0,
        label: 'Morning Alarm',
        isEnabled: false,
        repeatDays: {1, 2, 3, 4, 5}, // Weekdays
        soundPath: 'assets/sounds/morning_breeze.mp3',
        soundTitle: 'Morning Breeze',
        volume: 0.85,
        gradualRampSeconds: 30,
        vibrate: true,
        snoozeDurationMinutes: 10,
        maxSnoozeCount: 3,
        challengeType: AlarmChallengeType.none,
        createdAt: DateTime.now(),
      ),
      TimekeeperAlarmModel(
        id: 500002,
        hour: 8,
        minute: 30,
        label: 'Weekend Rest',
        isEnabled: false,
        repeatDays: {6, 7}, // Weekends
        soundPath: 'assets/sounds/gentle_chime.mp3',
        soundTitle: 'Gentle Chime',
        volume: 0.8,
        vibrate: true,
        snoozeDurationMinutes: 15,
        maxSnoozeCount: 3,
        challengeType: AlarmChallengeType.none,
        createdAt: DateTime.now(),
      ),
    ];
  }
}
