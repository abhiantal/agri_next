// ============================================================
// FILE: lib/features/pomodoro/providers/pomodoro_provider.dart
// PURPOSE: State machine for the Deep Focus Pomodoro & Cyber-Alarm Clock Engine
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/notifiations_alarm/tts_service.dart';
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

  final TtsService _ttsService = TtsService();

  Timer? _ticker;
  PomodoroMode _mode = PomodoroMode.deepFocus;
  int _targetMinutes = 25;
  int _remainingSeconds = 25 * 60;
  bool _isRunning = false;
  bool _isPaused = false;
  bool _zenModeActive = false;
  DateTime? _sessionStartTime;
  DateTime? _targetEndDateTime;

  String? _linkedTaskId;
  String? _linkedTaskName;
  String? _linkedTaskType;
  AmbientSoundscape _soundscape = AmbientSoundscape.none;

  // Completion Audio Chime & TTS Voice Settings
  String _alarmTonePath = 'assets/sounds/gentle_chime.mp3';
  String? _customAudioName;
  bool _useTts = true;
  String _ttsVoiceType = 'mentor';
  String _customTtsVoiceName = '';
  String _customTtsVoiceLocale = 'en-US';
  String _ttsSentence =
      'Focus sprint completed! Stellar discipline, take a well-earned break.';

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
  DateTime? get targetEndDateTime => _targetEndDateTime;

  String? get linkedTaskId => _linkedTaskId;
  String? get linkedTaskName => _linkedTaskName;
  String? get linkedTaskType => _linkedTaskType;
  AmbientSoundscape get soundscape => _soundscape;

  String get alarmTonePath => _alarmTonePath;
  String? get customAudioName => _customAudioName;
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

  Future<void> _initDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now();
    final todayStr = today.toIso8601String().substring(0, 10);
    final savedDateStr = prefs.getString('pomodoro_date_key') ?? '';
    _streakDays = prefs.getInt('pomodoro_streak_days') ?? 0;

    if (savedDateStr == todayStr) {
      _completedSessionsToday = prefs.getInt('pomodoro_sessions_today') ?? 0;
      _totalFocusMinutesToday = prefs.getInt('pomodoro_minutes_today') ?? 0;
    } else {
      if (savedDateStr.isNotEmpty) {
        try {
          final lastDate = DateTime.parse(savedDateStr);
          final diff = today.difference(lastDate).inDays;
          if (diff > 1) {
            _streakDays = 0;
            await prefs.setInt('pomodoro_streak_days', 0);
          }
        } catch (_) {}
      }
      _completedSessionsToday = 0;
      _totalFocusMinutesToday = 0;
      await prefs.setString('pomodoro_date_key', todayStr);
      await prefs.setInt('pomodoro_sessions_today', 0);
      await prefs.setInt('pomodoro_minutes_today', 0);
    }

    _alarmTonePath =
        prefs.getString('pomodoro_alarm_tone') ??
        'assets/sounds/gentle_chime.mp3';
    _customAudioName = prefs.getString('pomodoro_custom_audio_name');
    _useTts = prefs.getBool('pomodoro_use_tts') ?? true;
    _ttsVoiceType = prefs.getString('pomodoro_tts_voice_type') ?? 'mentor';
    _customTtsVoiceName =
        prefs.getString('pomodoro_custom_tts_voice_name') ?? '';
    _customTtsVoiceLocale =
        prefs.getString('pomodoro_custom_tts_voice_locale') ?? 'en-US';
    _ttsSentence =
        prefs.getString('pomodoro_tts_sentence') ??
        'Focus sprint completed! Stellar discipline, take a well-earned break.';

    final savedSoundscape = prefs.getString('pomodoro_soundscape');
    if (savedSoundscape != null) {
      _soundscape = AmbientSoundscape.values.firstWhere(
        (e) => e.name == savedSoundscape,
        orElse: () => AmbientSoundscape.none,
      );
    }

    _remainingSeconds = _targetMinutes * 60;
    notifyListeners();
  }

  void startTimer() {
    if (_isRunning) return;
    HapticFeedback.heavyImpact();
    _isRunning = true;
    _isPaused = false;
    _sessionStartTime ??= DateTime.now();
    _targetEndDateTime = DateTime.now().add(
      Duration(seconds: _remainingSeconds),
    );

    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_isDisposed) {
        timer.cancel();
        return;
      }
      final target = _targetEndDateTime;
      final remaining = target != null
          ? target.difference(DateTime.now()).inSeconds
          : (_remainingSeconds - 1);
      if (remaining > 0) {
        _remainingSeconds = remaining;
        notifyListeners();
      } else {
        _remainingSeconds = 0;
        _onSessionCompleted();
      }
    });

    notifyListeners();
  }

  /// Reconciles countdown against wall-clock [_targetEndDateTime] after app resume.
  void syncWithClock() {
    if (!_isRunning || _targetEndDateTime == null) return;
    final remaining = _targetEndDateTime!.difference(DateTime.now()).inSeconds;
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
    HapticFeedback.mediumImpact();
    _isRunning = false;
    _isPaused = true;
    _ticker?.cancel();
    _targetEndDateTime = null;
    notifyListeners();
  }

  void resetTimer() {
    HapticFeedback.selectionClick();
    _ticker?.cancel();
    _isRunning = false;
    _isPaused = false;
    _sessionStartTime = null;
    _targetEndDateTime = null;
    _remainingSeconds = _targetMinutes * 60;
    notifyListeners();
  }

  void skipSession() {
    HapticFeedback.mediumImpact();
    resetTimer();
    if (_mode == PomodoroMode.deepFocus) {
      setMode(PomodoroMode.shortBreak);
    } else {
      setMode(PomodoroMode.deepFocus);
    }
  }

  void setMode(PomodoroMode newMode) {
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
    HapticFeedback.selectionClick();
    _targetMinutes = minutes;
    resetTimer();
  }

  void setLinkedTask(String id, String name, {String taskType = 'Day Task'}) {
    HapticFeedback.lightImpact();
    _linkedTaskId = id;
    _linkedTaskName = name;
    _linkedTaskType = taskType;
    notifyListeners();
  }

  void clearLinkedTask() {
    HapticFeedback.lightImpact();
    _linkedTaskId = null;
    _linkedTaskName = null;
    _linkedTaskType = null;
    notifyListeners();
  }

  Future<void> setSoundscape(AmbientSoundscape newSoundscape) async {
    HapticFeedback.selectionClick();
    _soundscape = newSoundscape;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pomodoro_soundscape', newSoundscape.name);
  }

  void toggleZenMode() {
    HapticFeedback.mediumImpact();
    _zenModeActive = !_zenModeActive;
    notifyListeners();
  }

  Future<void> _onSessionCompleted() async {
    _ticker?.cancel();
    _isRunning = false;
    _isPaused = false;

    _sessionStartTime = null;

    if (_mode == PomodoroMode.deepFocus) {
      _completedSessionsToday++;
      _totalFocusMinutesToday += _targetMinutes;
      final prefs = await SharedPreferences.getInstance();
      if (_completedSessionsToday == 1) {
        _streakDays++;
        await prefs.setInt('pomodoro_streak_days', _streakDays);
      }
      await prefs.setInt('pomodoro_sessions_today', _completedSessionsToday);
      await prefs.setInt('pomodoro_minutes_today', _totalFocusMinutesToday);
    }

    notifyListeners();

    if (_useTts) {
      try {
        final message = _ttsSentence.trim().isNotEmpty
            ? _ttsSentence
            : (_mode == PomodoroMode.deepFocus
                  ? 'Focus sprint completed. Stellar discipline! Take a well-earned break.'
                  : 'Break interval complete. Ready to activate your next deep focus block?');
        await _ttsService.speakText(
          message,
          voiceType: _ttsVoiceType,
          customVoiceName: _customTtsVoiceName,
          customVoiceLocale: _customTtsVoiceLocale,
        );
      } catch (_) {}
    }
  }

  Future<void> setAlarmTone(String path, {String? displayName}) async {
    HapticFeedback.selectionClick();
    _alarmTonePath = path;
    _customAudioName = displayName;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pomodoro_alarm_tone', path);
    if (displayName != null) {
      await prefs.setString('pomodoro_custom_audio_name', displayName);
    } else {
      await prefs.remove('pomodoro_custom_audio_name');
    }
  }

  Future<void> setTtsSettings({
    required bool enabled,
    required String voiceType,
    String? customVoiceName,
    String? customVoiceLocale,
  }) async {
    HapticFeedback.selectionClick();
    _useTts = enabled;
    _ttsVoiceType = voiceType;
    if (customVoiceName != null) _customTtsVoiceName = customVoiceName;
    if (customVoiceLocale != null) _customTtsVoiceLocale = customVoiceLocale;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pomodoro_use_tts', enabled);
    await prefs.setString('pomodoro_tts_voice_type', voiceType);
    if (customVoiceName != null) {
      await prefs.setString('pomodoro_custom_tts_voice_name', customVoiceName);
    }
    if (customVoiceLocale != null) {
      await prefs.setString(
        'pomodoro_custom_tts_voice_locale',
        customVoiceLocale,
      );
    }
  }

  Future<void> setTtsSentence(String sentence) async {
    _ttsSentence = sentence;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pomodoro_tts_sentence', sentence);
  }

  void cleanup() {
    _ticker?.cancel();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _isDisposed = true;
    _disposed = true;
    super.dispose();
  }
}
