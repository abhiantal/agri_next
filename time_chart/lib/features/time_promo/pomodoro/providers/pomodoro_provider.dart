// ============================================================
// FILE: lib/features/pomodoro/providers/pomodoro_provider.dart
// PURPOSE: State machine for the Deep Focus Pomodoro & Cyber-Alarm Clock Engine
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/notifiations_alarm/alarm_manager_service.dart';
import 'package:time_chart/notifiations_alarm/tts_service.dart';
import '../../Timekeeper/services/custom_audio_storage.dart';
import '../models/pomodoro_session_model.dart';

class PomodoroProvider extends ChangeNotifier {
  static PomodoroProvider? _instance;
  static bool _disposed = false;

  factory PomodoroProvider() {
    if (_disposed || _instance == null || _instance!._isDisposed) {
      _disposed = false;
      _instance = PomodoroProvider._internal();
    }
    return _instance!;
  }

  PomodoroProvider._internal() {
    _initDefaults();
  }

  bool _isDisposed = false;
  bool get isDisposed => _isDisposed;

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  static const int pomodoroHardwareId = 950001;
  static const String _defaultFocusTtsSentence =
      'Focus sprint completed! Stellar discipline, take a well-earned break.';
  static const String _defaultBreakTtsSentence =
      'Break interval complete! Ready for your next focus sprint?';

  static final AudioContext _chimeAudioContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.alarm,
      audioFocus: AndroidAudioFocus.gainTransientMayDuck,
    ),
  );

  final TtsService _ttsService = TtsService();
  AudioPlayer? _soundscapePlayer;
  AudioPlayer? _chimePlayer;

  Timer? _ticker;
  Timer? _postChimeTtsTimer;
  PomodoroMode _mode = PomodoroMode.deepFocus;
  int _targetMinutes = 25;
  int _remainingSeconds = 25 * 60;
  bool _isRunning = false;
  bool _isPaused = false;
  bool _zenModeActive = false;
  bool _isMuted = false;
  bool _hasUserMutated = false;
  bool _completionHandled = false;
  DateTime? _sessionStartTime;
  DateTime? _targetEndDateTime;

  String? _linkedTaskId;
  String? _linkedTaskName;
  String? _linkedTaskType;
  AmbientSoundscape _soundscape = AmbientSoundscape.none;

  // Completion Audio Chime & TTS Voice Settings
  String _alarmTonePath = 'assets/sounds/gentle_chime.mp3';
  String? _customAudioName;
  List<Map<String, String>> _customTracks = const <Map<String, String>>[];
  final double _alarmVolume = 0.85;
  bool _nativeAlarmArmed = false;
  bool _useTts = true;
  String _ttsVoiceType = 'mentor';
  String _customTtsVoiceName = '';
  String _customTtsVoiceLocale = 'en-US';
  String _ttsSentence = _defaultFocusTtsSentence;

  int _completedSessionsToday = 0;
  int _totalFocusMinutesToday = 0;
  int _streakDays = 0;

  // Getters
  PomodoroMode get mode => _mode;
  int get targetMinutes => _targetMinutes;
  int get remainingSeconds => _remainingSeconds;
  int get totalSeconds => _targetMinutes * 60;
  double get progress => totalSeconds == 0
      ? 0.0
      : (1.0 - (_remainingSeconds / totalSeconds)).clamp(0.0, 1.0);
  bool get isRunning => _isRunning;
  bool get isPaused => _isPaused;
  bool get isZenModeActive => _zenModeActive;
  bool get isMuted => _isMuted;
  DateTime? get targetEndDateTime => _targetEndDateTime;

  String? get linkedTaskId => _linkedTaskId;
  String? get linkedTaskName => _linkedTaskName;
  String? get linkedTaskType => _linkedTaskType;
  AmbientSoundscape get soundscape => _soundscape;

  String get alarmTonePath => _alarmTonePath;
  String? get customAudioName => _customAudioName;
  List<Map<String, String>> get customTracks =>
      List<Map<String, String>>.unmodifiable(_customTracks);
  bool get useTts => _useTts;
  String get ttsVoiceType => _ttsVoiceType;
  String get customTtsVoiceName => _customTtsVoiceName;
  String get customTtsVoiceLocale => _customTtsVoiceLocale;
  String get ttsSentence => _ttsSentence;
  int get completedSessionsToday => _completedSessionsToday;
  int get totalFocusMinutesToday => _totalFocusMinutesToday;

  /// Number of consecutive days the user has maintained focus sprints
  int get streakDays => _streakDays;

  String get formattedTime {
    final m = _remainingSeconds ~/ 60;
    final s = _remainingSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  static DateTime _calendarDay(DateTime dt) =>
      DateTime(dt.year, dt.month, dt.day);

  Future<void> _initDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    if (_isDisposed) return;

    final now = DateTime.now();
    final todayDay = _calendarDay(now);
    final todayStr = todayDay.toIso8601String().substring(0, 10);
    final savedDateStr = prefs.getString('pomodoro_date_key') ?? '';
    final lastCompletedStr =
        prefs.getString('pomodoro_last_completed_date') ?? '';
    _streakDays = prefs.getInt('pomodoro_streak_days') ?? 0;

    if (lastCompletedStr.isNotEmpty) {
      try {
        final lastCompletedDay = _calendarDay(DateTime.parse(lastCompletedStr));
        final daysSinceLastCompleted = todayDay
            .difference(lastCompletedDay)
            .inDays;
        if (daysSinceLastCompleted > 1) {
          _streakDays = 0;
          await prefs.setInt('pomodoro_streak_days', 0);
        }
      } catch (_) {}
    }

    if (savedDateStr == todayStr) {
      _completedSessionsToday = prefs.getInt('pomodoro_sessions_today') ?? 0;
      _totalFocusMinutesToday = prefs.getInt('pomodoro_minutes_today') ?? 0;
    } else {
      _completedSessionsToday = 0;
      _totalFocusMinutesToday = 0;
      await prefs.setString('pomodoro_date_key', todayStr);
      await prefs.setInt('pomodoro_sessions_today', 0);
      await prefs.setInt('pomodoro_minutes_today', 0);
    }

    if (!_hasUserMutated) {
      _isMuted = prefs.getBool('pomodoro_is_muted') ?? false;
      _alarmTonePath =
          prefs.getString('pomodoro_alarm_tone') ??
          'assets/sounds/gentle_chime.mp3';
      _customAudioName = prefs.getString('pomodoro_custom_audio_name');
      _customTracks = await CustomAudioStorage.loadCustomTracks();
      if (!_alarmTonePath.startsWith('assets/') &&
          CustomAudioStorage.resolvePlayablePath(_alarmTonePath) ==
              _alarmTonePath &&
          !_customTracks.any((t) => t['path'] == _alarmTonePath)) {
        _customTracks = await CustomAudioStorage.addCustomTrack(
          path: _alarmTonePath,
          title: _customAudioName ?? 'Custom Song',
        );
      }
      _useTts = prefs.getBool('pomodoro_use_tts') ?? true;
      _ttsVoiceType = prefs.getString('pomodoro_tts_voice_type') ?? 'mentor';
      _customTtsVoiceName =
          prefs.getString('pomodoro_custom_tts_voice_name') ?? '';
      _customTtsVoiceLocale =
          prefs.getString('pomodoro_custom_tts_voice_locale') ?? 'en-US';
      _ttsSentence =
          prefs.getString('pomodoro_tts_sentence') ?? _defaultFocusTtsSentence;

      // Soundscapes tab was removed from Audio & Sound Center; ensure any
      // legacy persisted soundscape preference is cleared so it never plays
      // silently in the background.
      _soundscape = AmbientSoundscape.none;
      if (prefs.containsKey('pomodoro_soundscape')) {
        await prefs.remove('pomodoro_soundscape');
      }

      // Restore any running or paused countdown across app restarts
      final activeTargetMs = prefs.getInt('pomodoro_active_target_ms');
      final pausedRemS = prefs.getInt('pomodoro_paused_remaining_s');
      final savedModeName = prefs.getString('pomodoro_active_mode');
      final savedTargetMins = prefs.getInt('pomodoro_active_minutes');

      if (savedModeName != null) {
        _mode = PomodoroMode.values.firstWhere(
          (e) => e.name == savedModeName,
          orElse: () => PomodoroMode.deepFocus,
        );
      }
      if (savedTargetMins != null && savedTargetMins > 0) {
        _targetMinutes = savedTargetMins.clamp(1, 240);
      }

      if (activeTargetMs != null && activeTargetMs > 0) {
        final targetDt = DateTime.fromMillisecondsSinceEpoch(activeTargetMs);
        final diffMs = targetDt.difference(DateTime.now()).inMilliseconds;
        if (diffMs > 0) {
          _isRunning = true;
          _isPaused = false;
          _targetEndDateTime = targetDt;
          _remainingSeconds = (diffMs / 1000).ceil();
          _startTicker();
          unawaited(_syncSoundscapePlayback());
        } else {
          // Completed while app was backgrounded/terminated
          _remainingSeconds = 0;
          await _clearPersistedTimerState(prefs);
          await _onSessionCompleted(fromProcessRecovery: true);
          return;
        }
      } else if (pausedRemS != null && pausedRemS > 0) {
        _isRunning = false;
        _isPaused = true;
        _remainingSeconds = pausedRemS;
      } else {
        _remainingSeconds = _targetMinutes * 60;
      }
    }
    notifyListeners();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (_isDisposed) {
        timer.cancel();
        return;
      }
      final target = _targetEndDateTime;
      final remaining = target != null
          ? _ceilRemainingSeconds(target)
          : (_remainingSeconds - 1);
      if (remaining > 0) {
        if (_remainingSeconds != remaining) {
          _remainingSeconds = remaining;
          notifyListeners();
        }
      } else {
        _remainingSeconds = 0;
        _onSessionCompleted(fromTimerTick: true);
      }
    });
  }

  int _ceilRemainingSeconds(DateTime target) {
    final diffMs = target.difference(DateTime.now()).inMilliseconds;
    if (diffMs <= 0) return 0;
    return (diffMs / 1000).ceil();
  }

  Future<void> _persistTimerState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_isRunning && _targetEndDateTime != null) {
        await prefs.setInt(
          'pomodoro_active_target_ms',
          _targetEndDateTime!.millisecondsSinceEpoch,
        );
        await prefs.remove('pomodoro_paused_remaining_s');
        await prefs.setString('pomodoro_active_mode', _mode.name);
        await prefs.setInt('pomodoro_active_minutes', _targetMinutes);
      } else if (_isPaused && _remainingSeconds > 0) {
        await prefs.remove('pomodoro_active_target_ms');
        await prefs.setInt('pomodoro_paused_remaining_s', _remainingSeconds);
        await prefs.setString('pomodoro_active_mode', _mode.name);
        await prefs.setInt('pomodoro_active_minutes', _targetMinutes);
      } else {
        await _clearPersistedTimerState(prefs);
      }
    } catch (_) {}
  }

  Future<void> _clearPersistedTimerState([SharedPreferences? prefs]) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      await p.remove('pomodoro_active_target_ms');
      await p.remove('pomodoro_paused_remaining_s');
      await p.remove('pomodoro_active_mode');
      await p.remove('pomodoro_active_minutes');
    } catch (_) {}
  }

  Map<String, dynamic> _buildAlarmPayloadMap() {
    return <String, dynamic>{
      'type': 'pomodoro',
      'mode': _mode.name,
      if (_linkedTaskId != null) 'targetId': _linkedTaskId,
      if (_linkedTaskType != null) 'taskType': _linkedTaskType,
      if (_linkedTaskName != null) 'taskTitle': _linkedTaskName,
      'isTts': !_isMuted && _useTts,
      'isMuted': _isMuted,
      'tonePath': _alarmTonePath,
      'ttsVoiceType': _ttsVoiceType,
      'customTtsVoiceName': _customTtsVoiceName,
      'customTtsVoiceLocale': _customTtsVoiceLocale,
      'ttsSentence': _ttsSentence,
    };
  }

  String _completionAlarmTitle() => _mode == PomodoroMode.deepFocus
      ? 'Focus Sprint Complete'
      : '${_mode.label} Complete';

  String _completionAlarmBody() =>
      _linkedTaskName != null && _linkedTaskName!.isNotEmpty
      ? 'Completed session for $_linkedTaskName'
      : 'Tap to continue your momentum.';

  Future<void> _scheduleBackgroundCompletionAlarm() async {
    final target = _targetEndDateTime;
    if (target == null || !target.isAfter(DateTime.now())) return;
    try {
      final payload = jsonEncode(_buildAlarmPayloadMap());
      final armed = await AlarmManagerService.setAlarm(
        id: pomodoroHardwareId,
        dateTime: target,
        assetAudioPath: _isMuted
            ? 'assets/sounds/silence.mp3'
            : CustomAudioStorage.resolvePlayablePath(
                _alarmTonePath,
                fallback: 'assets/sounds/gentle_chime.mp3',
              ),
        title: _completionAlarmTitle(),
        body: _completionAlarmBody(),
        volume: _isMuted ? 0.0 : _alarmVolume,
        fadeVolume: false,
        payload: payload,
      );
      _nativeAlarmArmed = armed;
    } catch (_) {
      _nativeAlarmArmed = false;
    }
  }

  Future<void> _cancelBackgroundCompletionAlarm() async {
    _nativeAlarmArmed = false;
    try {
      await AlarmManagerService.stopAlarm(pomodoroHardwareId);
    } catch (_) {}
  }

  Future<void> _syncSoundscapePlayback() async {
    await _stopSoundscapePlayback();
  }

  Future<void> _stopSoundscapePlayback() async {
    try {
      await _soundscapePlayer?.stop();
    } catch (_) {}
  }

  Future<void> _playCompletionChime() async {
    if (_isMuted) return;
    final path = CustomAudioStorage.resolvePlayablePath(
      _alarmTonePath,
      fallback: 'assets/sounds/gentle_chime.mp3',
    );
    if (path.isEmpty) return;

    try {
      _chimePlayer ??= AudioPlayer();
      await _chimePlayer!.stop();
      await _chimePlayer!.setAudioContext(_chimeAudioContext);
      await _chimePlayer!.setReleaseMode(ReleaseMode.stop);
      await _chimePlayer!.setVolume(_alarmVolume.clamp(0.05, 1.0));
      if (path.startsWith('assets/')) {
        await _chimePlayer!.play(AssetSource(path.replaceFirst('assets/', '')));
      } else {
        await _chimePlayer!.play(DeviceFileSource(path));
      }
    } catch (_) {}
  }

  void _stopCompletionFeedback() {
    _postChimeTtsTimer?.cancel();
    _postChimeTtsTimer = null;
    try {
      _chimePlayer?.stop();
    } catch (_) {}
    try {
      _ttsService.stop();
    } catch (_) {}
  }

  Future<void> toggleMute() async {
    _hasUserMutated = true;
    HapticFeedback.selectionClick();
    _isMuted = !_isMuted;
    notifyListeners();

    if (_isMuted) {
      _stopCompletionFeedback();
      await _stopSoundscapePlayback();
    } else if (_isRunning) {
      unawaited(_syncSoundscapePlayback());
    }

    if (_isRunning) {
      unawaited(_scheduleBackgroundCompletionAlarm());
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('pomodoro_is_muted', _isMuted);
    } catch (_) {}
  }

  void startTimer() {
    if (_isRunning) return;
    _hasUserMutated = true;
    _completionHandled = false;
    _stopCompletionFeedback();
    HapticFeedback.heavyImpact();

    if (_remainingSeconds <= 0) {
      _remainingSeconds = _targetMinutes * 60;
    }

    _isRunning = true;
    _isPaused = false;
    _sessionStartTime ??= DateTime.now();
    _targetEndDateTime = DateTime.now().add(
      Duration(seconds: _remainingSeconds),
    );

    _startTicker();
    unawaited(_syncSoundscapePlayback());
    unawaited(_persistTimerState());
    unawaited(_scheduleBackgroundCompletionAlarm());

    notifyListeners();
  }

  /// Reconciles countdown against wall-clock [_targetEndDateTime] after app resume.
  void syncWithClock() {
    if (!_isRunning || _targetEndDateTime == null) return;
    final remaining = _ceilRemainingSeconds(_targetEndDateTime!);
    if (remaining > 0) {
      if (_remainingSeconds != remaining) {
        _remainingSeconds = remaining;
        notifyListeners();
      }
    } else {
      _remainingSeconds = 0;
      _onSessionCompleted();
    }
  }

  void pauseTimer() {
    if (!_isRunning) return;
    syncWithClock();
    if (!_isRunning) return;
    _hasUserMutated = true;
    HapticFeedback.mediumImpact();
    _isRunning = false;
    _isPaused = true;
    _ticker?.cancel();
    _targetEndDateTime = null;
    unawaited(_stopSoundscapePlayback());
    unawaited(_cancelBackgroundCompletionAlarm());
    unawaited(_persistTimerState());
    notifyListeners();
  }

  void resetTimer() {
    _hasUserMutated = true;
    _completionHandled = false;
    HapticFeedback.selectionClick();
    _ticker?.cancel();
    _stopCompletionFeedback();
    _isRunning = false;
    _isPaused = false;
    _sessionStartTime = null;
    _targetEndDateTime = null;
    _remainingSeconds = _targetMinutes * 60;
    unawaited(_stopSoundscapePlayback());
    unawaited(_cancelBackgroundCompletionAlarm());
    unawaited(_clearPersistedTimerState());
    notifyListeners();
  }

  void skipSession() {
    _hasUserMutated = true;
    HapticFeedback.mediumImpact();
    if (_mode == PomodoroMode.deepFocus) {
      setMode(PomodoroMode.shortBreak);
    } else {
      setMode(PomodoroMode.deepFocus);
    }
  }

  void setMode(PomodoroMode newMode) {
    _hasUserMutated = true;
    HapticFeedback.selectionClick();
    _mode = newMode;
    switch (_mode) {
      case PomodoroMode.deepFocus:
        _targetMinutes = 25;
        break;
      case PomodoroMode.shortBreak:
        _targetMinutes = 5;
        break;
      case PomodoroMode.longBreak:
        _targetMinutes = 15;
        break;
    }
    resetTimer();
  }

  void setPresetMinutes(int minutes) {
    _hasUserMutated = true;
    HapticFeedback.selectionClick();
    _targetMinutes = minutes.clamp(1, 240);
    resetTimer();
  }

  void setLinkedTask(String id, String name, {String taskType = 'Day Task'}) {
    _hasUserMutated = true;
    HapticFeedback.lightImpact();
    _linkedTaskId = id;
    _linkedTaskName = name;
    _linkedTaskType = taskType;
    if (_isRunning) {
      unawaited(_scheduleBackgroundCompletionAlarm());
    }
    notifyListeners();
  }

  void clearLinkedTask() {
    _hasUserMutated = true;
    HapticFeedback.lightImpact();
    _linkedTaskId = null;
    _linkedTaskName = null;
    _linkedTaskType = null;
    if (_isRunning) {
      unawaited(_scheduleBackgroundCompletionAlarm());
    }
    notifyListeners();
  }

  Future<void> setSoundscape(AmbientSoundscape newSoundscape) async {
    _hasUserMutated = true;
    HapticFeedback.selectionClick();
    _soundscape = newSoundscape;
    notifyListeners();
    if (_isRunning) {
      unawaited(_syncSoundscapePlayback());
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pomodoro_soundscape', newSoundscape.name);
    } catch (_) {}
  }

  void toggleZenMode() {
    HapticFeedback.mediumImpact();
    _zenModeActive = !_zenModeActive;
    notifyListeners();
  }

  Future<void> _onSessionCompleted({
    bool fromProcessRecovery = false,
    bool fromTimerTick = false,
  }) async {
    if (_completionHandled) return;
    _completionHandled = true;
    _ticker?.cancel();
    _isRunning = false;
    _isPaused = false;
    _targetEndDateTime = null;
    _sessionStartTime = null;

    unawaited(_stopSoundscapePlayback());
    unawaited(_clearPersistedTimerState());

    if (_mode == PomodoroMode.deepFocus) {
      _completedSessionsToday++;
      _totalFocusMinutesToday += _targetMinutes;
      try {
        final prefs = await SharedPreferences.getInstance();
        final todayStr = _calendarDay(
          DateTime.now(),
        ).toIso8601String().substring(0, 10);
        final lastCompletedStr =
            prefs.getString('pomodoro_last_completed_date') ?? '';
        if (lastCompletedStr != todayStr) {
          _streakDays++;
          await prefs.setInt('pomodoro_streak_days', _streakDays);
          await prefs.setString('pomodoro_last_completed_date', todayStr);
        }
        await prefs.setInt('pomodoro_sessions_today', _completedSessionsToday);
        await prefs.setInt('pomodoro_minutes_today', _totalFocusMinutesToday);
      } catch (_) {}
    }

    notifyListeners();

    if (fromProcessRecovery) {
      return;
    }

    // If the scheduled native alarm is already ringing or pending presentation
    // (e.g. user tapped notification or resumed app), NEVER cancel it here —
    // present the turn-off AlarmScreen instead.
    final bool alreadyRingingOrActive =
        await AlarmManagerService.isAlarmActiveOrRinging(pomodoroHardwareId);
    if (alreadyRingingOrActive) {
      _nativeAlarmArmed = false;
      unawaited(AlarmManagerService.checkAndPresentActiveAlarm());
      return;
    }

    // On app resume after deadline passed in background, check if user already
    // tapped Stop on the notification while backgrounded (alarm no longer saved).
    if (!fromTimerTick && _nativeAlarmArmed) {
      try {
        final stillScheduled = await AlarmManagerService.getAlarm(
          pomodoroHardwareId,
        );
        if (stillScheduled == null) {
          _nativeAlarmArmed = false;
          return;
        }
      } catch (_) {}
    }

    if (_isMuted) {
      unawaited(_cancelBackgroundCompletionAlarm());
      return;
    }

    // Launch the turn-off AlarmScreen with the user's selected tune & TTS
    final bool presentedAlarmScreen =
        await AlarmManagerService.triggerPomodoroAlarm(
          id: pomodoroHardwareId,
          assetAudioPath: _alarmTonePath,
          title: _completionAlarmTitle(),
          body: _completionAlarmBody(),
          volume: _alarmVolume,
          payload: jsonEncode(_buildAlarmPayloadMap()),
        );
    _nativeAlarmArmed = false;

    if (presentedAlarmScreen) {
      return;
    }

    // Fallback audio/TTS path when no Flutter Navigator UI is active (e.g. unit tests)
    await _playCompletionChime();

    if (_useTts && !_isDisposed && !_isMuted) {
      final String message;
      if (_mode == PomodoroMode.deepFocus) {
        message = _ttsSentence.trim().isNotEmpty
            ? _ttsSentence.trim()
            : _defaultFocusTtsSentence;
      } else {
        message = _defaultBreakTtsSentence;
      }

      _postChimeTtsTimer?.cancel();
      _postChimeTtsTimer = Timer(const Duration(milliseconds: 1400), () async {
        if (_isDisposed || _isMuted || _isRunning) return;
        try {
          await _ttsService.speakText(
            message,
            voiceType: _ttsVoiceType,
            customVoiceName: _customTtsVoiceName,
            customVoiceLocale: _customTtsVoiceLocale,
            volume: _alarmVolume.clamp(0.2, 1.0),
            useAlarmStream: true,
          );
        } catch (_) {}
      });
    }
  }

  /// Persists a newly picked custom track in the reusable library and sets it
  /// as the active Pomodoro completion tune.
  Future<void> addAndSelectCustomTrack({
    required String path,
    required String title,
  }) async {
    _customTracks = await CustomAudioStorage.addCustomTrack(
      path: path,
      title: title,
    );
    await setAlarmTone(path, displayName: title);
  }

  /// Removes a saved custom track from the library and reverts to the default
  /// chime only if the removed track was currently selected.
  Future<void> removeCustomTrack(String path) async {
    _customTracks = await CustomAudioStorage.removeCustomTrack(path);
    if (_alarmTonePath == path) {
      await setAlarmTone('assets/sounds/gentle_chime.mp3');
    } else {
      notifyListeners();
    }
  }

  Future<void> setAlarmTone(String path, {String? displayName}) async {
    _hasUserMutated = true;
    HapticFeedback.selectionClick();
    _alarmTonePath = path;
    _customAudioName = displayName;
    notifyListeners();
    if (_isRunning) {
      unawaited(_scheduleBackgroundCompletionAlarm());
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pomodoro_alarm_tone', path);
      if (displayName != null) {
        await prefs.setString('pomodoro_custom_audio_name', displayName);
      } else {
        await prefs.remove('pomodoro_custom_audio_name');
      }
    } catch (_) {}
  }

  Future<void> setTtsSettings({
    required bool enabled,
    required String voiceType,
    String? customVoiceName,
    String? customVoiceLocale,
  }) async {
    _hasUserMutated = true;
    HapticFeedback.selectionClick();
    _useTts = enabled;
    _ttsVoiceType = voiceType;
    if (customVoiceName != null) _customTtsVoiceName = customVoiceName;
    if (customVoiceLocale != null) _customTtsVoiceLocale = customVoiceLocale;
    notifyListeners();
    if (_isRunning) {
      unawaited(_scheduleBackgroundCompletionAlarm());
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('pomodoro_use_tts', enabled);
      await prefs.setString('pomodoro_tts_voice_type', voiceType);
      if (customVoiceName != null) {
        await prefs.setString(
          'pomodoro_custom_tts_voice_name',
          customVoiceName,
        );
      }
      if (customVoiceLocale != null) {
        await prefs.setString(
          'pomodoro_custom_tts_voice_locale',
          customVoiceLocale,
        );
      }
    } catch (_) {}
  }

  Future<void> setTtsSentence(String sentence) async {
    _hasUserMutated = true;
    _ttsSentence = sentence;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pomodoro_tts_sentence', sentence);
    } catch (_) {}
  }

  void cleanup() {
    _ticker?.cancel();
    _postChimeTtsTimer?.cancel();
    _stopSoundscapePlayback();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _postChimeTtsTimer?.cancel();
    try {
      _soundscapePlayer?.dispose();
    } catch (_) {}
    try {
      _chimePlayer?.dispose();
    } catch (_) {}
    try {
      _ttsService.stop();
    } catch (_) {}
    _isDisposed = true;
    _disposed = true;
    super.dispose();
  }
}
