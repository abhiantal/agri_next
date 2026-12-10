import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/timekeeper_alarm_model.dart';
import '../services/timekeeper_alarm_service.dart';
import '../services/timekeeper_storage_service.dart';

class TimekeeperAlarmProvider extends ChangeNotifier {
  final TimekeeperStorageService _storageService;
  final TimekeeperAlarmService _alarmService;

  List<TimekeeperAlarmModel> _alarms = [];
  bool _isLoading = true;
  bool _isDisposed = false;
  TimekeeperAlarmModel? _currentlyRingingAlarm;

  Timer? _tickerTimer;
  StreamSubscription<TimekeeperAlarmModel>? _ringSubscription;
  StreamSubscription<void>? _alarmsChangedSubscription;

  List<TimekeeperAlarmModel> get alarms => List.unmodifiable(_alarms);
  bool get isLoading => _isLoading;
  bool get isDisposed => _isDisposed;
  TimekeeperAlarmModel? get currentlyRingingAlarm => _currentlyRingingAlarm;

  TimekeeperAlarmProvider({
    TimekeeperStorageService? storageService,
    TimekeeperAlarmService? alarmService,
    bool autoInit = true,
  }) : _storageService = storageService ?? TimekeeperStorageService.instance,
       _alarmService = alarmService ?? TimekeeperAlarmService.instance {
    if (autoInit) {
      _init();
    } else {
      _isLoading = false;
    }
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  Future<void> _init() async {
    await _alarmService.initialize();
    if (_isDisposed) return;

    // Listen to ringing alarms from Timekeeper
    _ringSubscription = _alarmService.ringingStream.listen((alarm) {
      if (_isDisposed) return;
      _currentlyRingingAlarm = alarm;
      notifyListeners();
    });

    _alarmsChangedSubscription = _alarmService.alarmsChangedStream.listen((_) {
      if (_isDisposed) return;
      _currentlyRingingAlarm = _alarmService.currentlyRingingAlarm;
      loadAlarms(rescheduleHardware: false).ignore();
    });

    await loadAlarms();
    if (_isDisposed) return;

    // Periodic timer to keep upcoming countdown texts fresh
    _tickerTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      notifyListeners();
    });
  }

  /// Generates a unique alarm ID that does not collide with existing IDs or hardware ID slots.
  int generateUniqueAlarmId() {
    final existingIds = _alarms.map((a) => a.id).toSet();
    final existingHwIds = _alarms
        .map((a) => _alarmService.getHardwareId(a.id))
        .toSet();
    int candidate = (DateTime.now().microsecondsSinceEpoch % 399998) + 1;
    while (existingIds.contains(candidate) ||
        existingHwIds.contains(_alarmService.getHardwareId(candidate))) {
      candidate = (candidate % 399998) + 1;
    }
    return candidate;
  }

  /// Load all alarms from local storage and sync hardware schedules
  Future<void> loadAlarms({bool rescheduleHardware = true}) async {
    if (_isDisposed) return;
    _isLoading = true;
    notifyListeners();

    _alarms = await _storageService.loadAlarms();
    if (_isDisposed) return;

    // Ensure all enabled alarms are scheduled (skip re-scheduling when refreshing
    // after dismiss/snooze since TimekeeperAlarmService already updated schedules)
    if (rescheduleHardware) {
      for (final alarm in _alarms) {
        if (alarm.isEnabled) {
          await _alarmService.scheduleAlarm(alarm, preservePendingSnooze: true);
        }
      }
    }

    if (_isDisposed) return;
    _isLoading = false;
    notifyListeners();
  }

  /// Calculates the next upcoming active alarm, if any
  TimekeeperAlarmModel? get nextUpcomingAlarm {
    final activeAlarms = _alarms.where((a) => a.isEnabled).toList();
    if (activeAlarms.isEmpty) return null;

    final now = DateTime.now();
    activeAlarms.sort((a, b) {
      final aNext = a.getNextTriggerDateTime(fromTime: now);
      final bNext = b.getNextTriggerDateTime(fromTime: now);
      return aNext.compareTo(bNext);
    });

    return activeAlarms.first;
  }

  /// Toggle an alarm on or off
  Future<void> toggleAlarm(int alarmId, bool isEnabled) async {
    if (_isDisposed) return;
    final index = _alarms.indexWhere((a) => a.id == alarmId);
    if (index == -1) return;

    final updated = _alarms[index].copyWith(
      isEnabled: isEnabled,
      snoozeCount: 0,
    );
    _alarms[index] = updated;
    notifyListeners();

    await _storageService.saveAlarms(_alarms);
    await _alarmService.scheduleAlarm(updated);
  }

  /// Create a new alarm or update an existing one
  Future<void> saveAlarm(TimekeeperAlarmModel alarm) async {
    if (_isDisposed) return;
    final index = _alarms.indexWhere((a) => a.id == alarm.id);
    if (index != -1) {
      _alarms[index] = alarm;
    } else {
      _alarms.add(alarm);
    }

    // Sort alarms in chronological order
    _alarms.sort((a, b) {
      final cmpHour = a.hour.compareTo(b.hour);
      if (cmpHour != 0) return cmpHour;
      return a.minute.compareTo(b.minute);
    });

    notifyListeners();

    await _storageService.saveAlarms(_alarms);
    await _alarmService.scheduleAlarm(alarm);
  }

  /// Delete an alarm
  Future<void> deleteAlarm(int alarmId) async {
    if (_isDisposed) return;
    final index = _alarms.indexWhere((a) => a.id == alarmId);
    if (index == -1) return;

    _alarms.removeAt(index);
    notifyListeners();

    await _storageService.saveAlarms(_alarms);
    await _alarmService.cancelAlarm(alarmId);
  }

  /// Duplicate an existing alarm with a unique ID
  Future<void> duplicateAlarm(TimekeeperAlarmModel alarm) async {
    final newId = generateUniqueAlarmId();
    final duplicated = alarm.copyWith(
      id: newId,
      label: alarm.label.isNotEmpty ? '${alarm.label} (Copy)' : 'Alarm Copy',
      isEnabled: true,
      snoozeCount: 0,
      createdAt: DateTime.now(),
    );

    await saveAlarm(duplicated);
  }

  /// Dismiss the currently ringing alarm
  Future<void> dismissRingingAlarm() async {
    if (_isDisposed) return;
    final ringing = _currentlyRingingAlarm;
    if (ringing == null) return;

    _currentlyRingingAlarm = null;
    notifyListeners();

    await _alarmService.dismissRingingAlarm(ringing);
    await loadAlarms();
  }

  /// Snooze the currently ringing alarm
  Future<void> snoozeRingingAlarm() async {
    if (_isDisposed) return;
    final ringing = _currentlyRingingAlarm;
    if (ringing == null) return;

    _currentlyRingingAlarm = null;
    notifyListeners();

    await _alarmService.snoozeAlarm(ringing);
    await loadAlarms();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _tickerTimer?.cancel();
    _ringSubscription?.cancel();
    _alarmsChangedSubscription?.cancel();
    super.dispose();
  }
}
