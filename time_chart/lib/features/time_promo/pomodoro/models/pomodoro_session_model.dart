// ============================================================
// FILE: lib/features/pomodoro/models/pomodoro_session_model.dart
// PURPOSE: Data models for the Deep Focus Pomodoro & Cyber-Alarm Clock Engine
// ============================================================

import 'package:flutter/material.dart';

enum PomodoroMode {
  deepFocus,
  shortBreak,
  longBreak,
}

extension PomodoroModeExtension on PomodoroMode {
  String get label {
    switch (this) {
      case PomodoroMode.deepFocus:
        return 'Deep Focus';
      case PomodoroMode.shortBreak:
        return 'Short Break';
      case PomodoroMode.longBreak:
        return 'Long Break';
    }
  }

  IconData get icon {
    switch (this) {
      case PomodoroMode.deepFocus:
        return Icons.bolt_rounded;
      case PomodoroMode.shortBreak:
        return Icons.coffee_rounded;
      case PomodoroMode.longBreak:
        return Icons.self_improvement_rounded;
    }
  }

  List<Color> get gradient {
    switch (this) {
      case PomodoroMode.deepFocus:
        return const [
          Color(0xFF00F2FE),
          Color(0xFF38BDF8),
          Color(0xFF0284C7),
        ];
      case PomodoroMode.shortBreak:
        return const [
          Color(0xFF10B981),
          Color(0xFF34D399),
          Color(0xFF059669),
        ];
      case PomodoroMode.longBreak:
        return const [
          Color(0xFFF59E0B),
          Color(0xFFFBBF24),
          Color(0xFFD97706),
        ];
    }
  }

  Color get primaryColor {
    switch (this) {
      case PomodoroMode.deepFocus:
        return const Color(0xFF00F2FE);
      case PomodoroMode.shortBreak:
        return const Color(0xFF10B981);
      case PomodoroMode.longBreak:
        return const Color(0xFFF59E0B);
    }
  }

  int get defaultMinutes {
    switch (this) {
      case PomodoroMode.deepFocus:
        return 25;
      case PomodoroMode.shortBreak:
        return 5;
      case PomodoroMode.longBreak:
        return 15;
    }
  }
}

enum AmbientSoundscape {
  none,
  binaural40Hz,
  cyberRain,
  deepSpace,
  lofiBeats,
}

extension AmbientSoundscapeExtension on AmbientSoundscape {
  String get title {
    switch (this) {
      case AmbientSoundscape.none:
        return 'Silent Void';
      case AmbientSoundscape.binaural40Hz:
        return '40Hz Gamma Waves';
      case AmbientSoundscape.cyberRain:
        return 'Cyber Rainfall';
      case AmbientSoundscape.deepSpace:
        return 'Deep Space Resonance';
      case AmbientSoundscape.lofiBeats:
        return 'Midnight Lo-Fi';
    }
  }

  String get description {
    switch (this) {
      case AmbientSoundscape.none:
        return 'Total silence for razor-sharp concentration';
      case AmbientSoundscape.binaural40Hz:
        return 'Scientifically proven frequency for cognitive flow state';
      case AmbientSoundscape.cyberRain:
        return 'White-noise soothing frequency masking distractions';
      case AmbientSoundscape.deepSpace:
        return 'Sub-bass drone grounding nervous system restlessness';
      case AmbientSoundscape.lofiBeats:
        return 'Relaxed rhythmic cadence for creative architecture';
    }
  }

  IconData get icon {
    switch (this) {
      case AmbientSoundscape.none:
        return Icons.volume_off_rounded;
      case AmbientSoundscape.binaural40Hz:
        return Icons.graphic_eq_rounded;
      case AmbientSoundscape.cyberRain:
        return Icons.water_drop_rounded;
      case AmbientSoundscape.deepSpace:
        return Icons.nights_stay_rounded;
      case AmbientSoundscape.lofiBeats:
        return Icons.headphones_rounded;
    }
  }
}

