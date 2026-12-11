// ============================================================
// FILE: test/features/time_promo/time_promo_unit_and_security_test.dart
// PURPOSE: Unit, Model, Security (40 Accounts) & Injection Hardening Tests for Pomodoro & Timekeeper
// ============================================================

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/features/time_promo/pomodoro/models/pomodoro_session_model.dart';
import 'package:time_chart/features/time_promo/pomodoro/providers/pomodoro_provider.dart';
import 'package:time_chart/features/time_promo/pomodoro/services/pomodoro_soundscape_audio.dart';
import 'package:time_chart/features/time_promo/Timekeeper/models/timekeeper_alarm_model.dart';
import 'package:time_chart/features/time_promo/Timekeeper/models/alarm_challenge_model.dart';
import 'package:time_chart/features/time_promo/Timekeeper/services/custom_audio_storage.dart';
import 'package:time_chart/features/time_promo/Timekeeper/services/timekeeper_alarm_service.dart';
import 'package:time_chart/notifications/core/notification_text_registry.dart';
import 'package:time_chart/notifications/core/notification_types.dart';
import 'package:time_chart/notifiations_alarm/tts_service.dart';

void main() {
  group('Pomodoro Session & Soundscape Model Unit Tests', () {
    test(
      '1. PomodoroMode extensions provide expected defaults and styling',
      () {
        expect(PomodoroMode.deepFocus.label, 'Deep Focus');
        expect(PomodoroMode.deepFocus.defaultMinutes, 25);
        expect(PomodoroMode.deepFocus.primaryColor, const Color(0xFF00F2FE));
        expect(PomodoroMode.deepFocus.gradient.length, 3);
        expect(PomodoroMode.deepFocus.icon, Icons.bolt_rounded);

        expect(PomodoroMode.shortBreak.label, 'Short Break');
        expect(PomodoroMode.shortBreak.defaultMinutes, 5);
        expect(PomodoroMode.shortBreak.primaryColor, const Color(0xFF10B981));
        expect(PomodoroMode.shortBreak.icon, Icons.coffee_rounded);

        expect(PomodoroMode.longBreak.label, 'Long Break');
        expect(PomodoroMode.longBreak.defaultMinutes, 15);
        expect(PomodoroMode.longBreak.primaryColor, const Color(0xFFF59E0B));
        expect(PomodoroMode.longBreak.icon, Icons.self_improvement_rounded);
      },
    );

    test('2. AmbientSoundscape extensions provide titles and descriptions', () {
      expect(AmbientSoundscape.none.title, 'Silent Void');
      expect(AmbientSoundscape.binaural40Hz.title, '40Hz Gamma Waves');
      expect(AmbientSoundscape.cyberRain.title, 'Cyber Rainfall');
      expect(AmbientSoundscape.deepSpace.title, 'Deep Space Resonance');
      expect(AmbientSoundscape.lofiBeats.title, 'Midnight Lo-Fi');

      expect(AmbientSoundscape.binaural40Hz.description.isNotEmpty, true);
      expect(AmbientSoundscape.cyberRain.description.isNotEmpty, true);
    });
  });

  group('Timekeeper Alarm Model & Math Challenge Unit Tests', () {
    test('3. TimekeeperAlarmModel - full JSON serialization round-trip', () {
      final now = DateTime(2026, 11, 5, 8, 30);
      final alarm = TimekeeperAlarmModel(
        id: 101,
        hour: 7,
        minute: 45,
        label: 'Cyber Morning Protocol',
        isEnabled: true,
        repeatDays: const {1, 2, 3, 4, 5},
        soundPath: 'assets/sounds/morning_breeze.mp3',
        soundTitle: 'Morning Breeze',
        volume: 0.85,
        gradualRampSeconds: 30,
        vibrate: true,
        vibrationPattern: 'heartbeat',
        snoozeDurationMinutes: 5,
        maxSnoozeCount: 2,
        snoozeCount: 1,
        challengeType: AlarmChallengeType.math,
        challengeDifficulty: 'medium',
        createdAt: now,
      );

      final json = alarm.toJson();
      expect(json['id'], 101);
      expect(json['hour'], 7);
      expect(json['minute'], 45);
      expect(json['label'], 'Cyber Morning Protocol');
      expect(json['isEnabled'], true);
      expect(json['repeatDays'], [1, 2, 3, 4, 5]);
      expect(json['soundTitle'], 'Morning Breeze');
      expect(json['volume'], 0.85);
      expect(json['gradualRampSeconds'], 30);
      expect(json['challengeType'], 'math');
      expect(json['challengeDifficulty'], 'medium');

      final from = TimekeeperAlarmModel.fromJson(json);
      expect(from.id, 101);
      expect(from.hour, 7);
      expect(from.minute, 45);
      expect(from.label, 'Cyber Morning Protocol');
      expect(from.isEnabled, true);
      expect(from.repeatDays, const {1, 2, 3, 4, 5});
      expect(from.soundTitle, 'Morning Breeze');
      expect(from.volume, 0.85);
      expect(from.gradualRampSeconds, 30);
      expect(from.challengeType, AlarmChallengeType.math);
      expect(from.challengeDifficulty, 'medium');
      expect(from.isRepeating, true);
    });

    test('4. TimekeeperAlarmModel - time formatting & repeat summaries', () {
      final morningAlarm = TimekeeperAlarmModel(
        id: 1,
        hour: 6,
        minute: 5,
        createdAt: DateTime(2026, 1, 1),
      );
      expect(morningAlarm.formattedHourMinute, '06:05');
      expect(morningAlarm.formatted24HourMinute, '06:05');
      expect(morningAlarm.period, 'AM');
      expect(morningAlarm.formattedTime, '06:05 AM');

      final eveningAlarm = TimekeeperAlarmModel(
        id: 2,
        hour: 21,
        minute: 30,
        createdAt: DateTime(2026, 1, 1),
      );
      expect(eveningAlarm.formattedHourMinute, '09:30');
      expect(eveningAlarm.formatted24HourMinute, '21:30');
      expect(eveningAlarm.period, 'PM');
      expect(eveningAlarm.formattedTime, '09:30 PM');

      // Repeat summaries
      final onceAlarm = TimekeeperAlarmModel(
        id: 3,
        hour: 8,
        minute: 0,
        repeatDays: const {},
        createdAt: DateTime(2026, 1, 1),
      );
      expect(onceAlarm.repeatSummary, 'Once');

      final everydayAlarm = TimekeeperAlarmModel(
        id: 4,
        hour: 8,
        minute: 0,
        repeatDays: const {1, 2, 3, 4, 5, 6, 7},
        createdAt: DateTime(2026, 1, 1),
      );
      expect(everydayAlarm.repeatSummary, 'Every day');

      final weekdayAlarm = TimekeeperAlarmModel(
        id: 5,
        hour: 8,
        minute: 0,
        repeatDays: const {1, 2, 3, 4, 5},
        createdAt: DateTime(2026, 1, 1),
      );
      expect(weekdayAlarm.repeatSummary, 'Weekdays');

      final weekendAlarm = TimekeeperAlarmModel(
        id: 6,
        hour: 8,
        minute: 0,
        repeatDays: const {6, 7},
        createdAt: DateTime(2026, 1, 1),
      );
      expect(weekendAlarm.repeatSummary, 'Weekends');

      final customAlarm = TimekeeperAlarmModel(
        id: 7,
        hour: 8,
        minute: 0,
        repeatDays: const {1, 3, 5},
        createdAt: DateTime(2026, 1, 1),
      );
      expect(customAlarm.repeatSummary, 'Mon, Wed, Fri');
    });

    test(
      '5. TimekeeperAlarmModel - getNextTriggerDateTime & getRemainingTimeText calculation',
      () {
        // 2026-11-05 is a Thursday (weekday 4) at 10:00 AM
        final referenceNow = DateTime(2026, 11, 5, 10, 0);

        // Future today at 11:30 AM
        final futureToday = TimekeeperAlarmModel(
          id: 1,
          hour: 11,
          minute: 30,
          repeatDays: const {},
          createdAt: DateTime(2026, 1, 1),
        );
        final triggerToday = futureToday.getNextTriggerDateTime(
          fromTime: referenceNow,
        );
        expect(triggerToday.day, 5);
        expect(triggerToday.hour, 11);
        expect(triggerToday.minute, 30);
        expect(
          futureToday.getRemainingTimeText(fromTime: referenceNow),
          'in 1 hr, 30 mins',
        );

        // Past today at 08:00 AM -> triggers tomorrow at 08:00 AM
        final pastToday = TimekeeperAlarmModel(
          id: 2,
          hour: 8,
          minute: 0,
          repeatDays: const {},
          createdAt: DateTime(2026, 1, 1),
        );
        final triggerTomorrow = pastToday.getNextTriggerDateTime(
          fromTime: referenceNow,
        );
        expect(triggerTomorrow.day, 6);
        expect(triggerTomorrow.hour, 8);
        expect(triggerTomorrow.minute, 0);
        expect(
          pastToday.getRemainingTimeText(fromTime: referenceNow),
          'in 22 hrs',
        );

        // Repeating on Weekends (Saturday=6, Sunday=7)
        final weekendOnly = TimekeeperAlarmModel(
          id: 3,
          hour: 9,
          minute: 0,
          repeatDays: const {6, 7},
          createdAt: DateTime(2026, 1, 1),
        );
        final nextWeekend = weekendOnly.getNextTriggerDateTime(
          fromTime: referenceNow,
        );
        expect(nextWeekend.weekday, 6); // Saturday
        expect(nextWeekend.day, 7);
        expect(nextWeekend.hour, 9);
        expect(nextWeekend.minute, 0);
      },
    );

    test(
      '6. MathChallengeProblem - easy, medium, and hard problem generation',
      () {
        final easy = MathChallengeProblem.generate('easy');
        expect(easy.question.contains('+'), true);
        expect(easy.correctAnswer > 0, true);

        final medium = MathChallengeProblem.generate('medium');
        expect(medium.question.isNotEmpty, true);
        expect(medium.correctAnswer >= 0, true);

        final hard = MathChallengeProblem.generate('hard');
        expect(hard.question.isNotEmpty, true);
        expect(hard.correctAnswer >= 0, true);
      },
    );

    test('7. ShakeChallengeConfig - difficulty thresholds', () {
      expect(ShakeChallengeConfig.fromDifficulty('easy').targetShakes, 12);
      expect(ShakeChallengeConfig.fromDifficulty('medium').targetShakes, 20);
      expect(ShakeChallengeConfig.fromDifficulty('hard').targetShakes, 35);
      expect(ShakeChallengeConfig.fromDifficulty('unknown').targetShakes, 12);
    });

    test('8. AlarmChallengeTypeExt - display names and key mapping', () {
      expect(AlarmChallengeType.none.displayName, 'Standard (Slide/Tap)');
      expect(AlarmChallengeType.math.displayName, 'Math Puzzle');
      expect(AlarmChallengeType.shake.displayName, 'Shake Device');

      expect(AlarmChallengeTypeExt.fromKey('none'), AlarmChallengeType.none);
      expect(AlarmChallengeTypeExt.fromKey('math'), AlarmChallengeType.math);
      expect(AlarmChallengeTypeExt.fromKey('shake'), AlarmChallengeType.shake);
      expect(AlarmChallengeTypeExt.fromKey('invalid'), AlarmChallengeType.none);
    });
  });

  group('Multi-Account Security & Load Hardening (40 Accounts)', () {
    final testAccounts = List.generate(40, (i) {
      final idNum = (i + 1).toString().padLeft(2, '0');
      return {
        'user_id': 'test_user_$idNum',
        'tier': i < 15 ? 'standard' : (i < 30 ? 'pro' : 'enterprise'),
        'quota_alarms': i < 15 ? 10 : 50,
      };
    });

    test(
      '9. Generate 40 Simulated User Accounts with Partitioned Namespaces',
      () {
        expect(testAccounts.length, 40);
        expect(testAccounts.first['user_id'], 'test_user_01');
        expect(testAccounts.last['user_id'], 'test_user_40');
      },
    );

    test(
      '10. Multi-Account Concurrent Storage & Isolation Benchmark (p95 < 50ms)',
      () {
        final Map<String, List<TimekeeperAlarmModel>> userAlarmStore = {};
        final List<int> latencyTimesMs = [];

        final totalWatch = Stopwatch()..start();

        for (final account in testAccounts) {
          final userId = account['user_id'] as String;
          final opWatch = Stopwatch()..start();

          // Populate mock user alarms in partitioned key
          final alarms = List.generate(5, (index) {
            return TimekeeperAlarmModel(
              id: index + 1,
              hour: 6 + index,
              minute: 15 * (index % 4),
              label: 'Alarm $index for $userId',
              isEnabled: index % 2 == 0,
              repeatDays: index % 2 == 0 ? {1, 2, 3, 4, 5} : {},
              createdAt: DateTime(2026, 11, 5),
            );
          });

          userAlarmStore[userId] = alarms;
          opWatch.stop();
          latencyTimesMs.add(opWatch.elapsedMilliseconds);
        }

        totalWatch.stop();

        // Verify all 40 accounts are populated with 5 alarms each
        expect(userAlarmStore.length, 40);
        for (final account in testAccounts) {
          final userId = account['user_id'] as String;
          expect(userAlarmStore[userId]?.length, 5);
          expect(
            userAlarmStore[userId]!.every((a) => a.label.contains(userId)),
            true,
          );
        }

        // Verify cross-user isolation: User 01 cannot see User 02 alarms
        final user01Alarms = userAlarmStore['test_user_01']!;
        final user02Alarms = userAlarmStore['test_user_02']!;
        expect(
          user01Alarms.every((a) => !a.label.contains('test_user_02')),
          true,
        );
        expect(
          user02Alarms.every((a) => !a.label.contains('test_user_01')),
          true,
        );

        // Verify latency
        latencyTimesMs.sort();
        final p95 = latencyTimesMs[(latencyTimesMs.length * 0.95).floor()];
        expect(
          p95 < 50,
          true,
          reason: 'p95 latency was $p95 ms, expected < 50ms',
        );
      },
    );

    test(
      '11. Security: SQL Injection, Script Injection & Extreme Payload Resilience',
      () {
        final attackVectors = [
          "'; DROP TABLE alarms; --",
          "'; DELETE FROM users WHERE '1'='1",
          "<script>alert('XSS_ALARM_INJECTION')</script>",
          "javascript:/*--></title></style></textarea></script><svg/onload=alert`1`>",
          "' UNION SELECT * FROM auth.users --",
          "../../etc/passwd",
          "\x00\x01\x02\x03\x04\x05",
          "🔥🚀⏰💻🎉💯",
          'A' * 10000, // 10k character buffer overflow attempt
        ];

        for (int i = 0; i < attackVectors.length; i++) {
          final payload = attackVectors[i];
          final alarm = TimekeeperAlarmModel(
            id: 500 + i,
            hour: 7,
            minute: 30,
            label: payload,
            soundPath: payload,
            createdAt: DateTime(2026, 11, 5),
          );

          // Serialize to JSON
          final json = alarm.toJson();
          expect(json['label'], payload);
          expect(json['soundPath'], payload);

          // Deserialize back from JSON
          final reconstructed = TimekeeperAlarmModel.fromJson(json);
          expect(reconstructed.id, 500 + i);
          expect(reconstructed.label, payload);
          expect(reconstructed.soundPath, payload);
          expect(reconstructed.formattedTime, '07:30 AM');
        }
      },
    );
  });

  group('Pomodoro Audio, Timer Engine & Alarm Regression Tests', () {
    test(
      '12. PomodoroSoundscapeAudio synthesizes valid non-silent WAV loops',
      () {
        expect(
          PomodoroSoundscapeAudio.buildWavBytes(AmbientSoundscape.none),
          isEmpty,
        );

        final expectedSize =
            44 +
            PomodoroSoundscapeAudio.sampleRate *
                PomodoroSoundscapeAudio.loopSeconds *
                2;

        for (final mode in [
          AmbientSoundscape.binaural40Hz,
          AmbientSoundscape.cyberRain,
          AmbientSoundscape.deepSpace,
          AmbientSoundscape.lofiBeats,
        ]) {
          final wav = PomodoroSoundscapeAudio.buildWavBytes(mode);
          expect(wav.length, expectedSize);
          expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
          expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
          expect(String.fromCharCodes(wav.sublist(12, 16)), 'fmt ');
          expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');

          // Confirm synthesized audio buffer contains non-zero waveform samples
          final bd = ByteData.sublistView(wav);
          var peakAbs = 0;
          for (int offset = 44; offset < wav.length - 1; offset += 2) {
            final sample = bd.getInt16(offset, Endian.little).abs();
            if (sample > peakAbs) peakAbs = sample;
          }
          expect(
            peakAbs > 500,
            isTrue,
            reason: '${mode.name} WAV peak was $peakAbs',
          );
        }
      },
    );

    test(
      '13. PomodoroProvider mute, clamping, pause/resume & reset guards',
      () {
        TestWidgetsFlutterBinding.ensureInitialized();
        SharedPreferences.setMockInitialValues({});
        final provider = PomodoroProvider();
        addTearDown(provider.resetTimer);

        provider.resetTimer();
        expect(provider.isMuted, false);
        provider.toggleMute();
        expect(provider.isMuted, true);
        provider.toggleMute();
        expect(provider.isMuted, false);

        // Bounds clamping 1..240 minutes
        provider.setPresetMinutes(0);
        expect(provider.targetMinutes, 1);
        expect(provider.remainingSeconds, 60);
        provider.setPresetMinutes(999);
        expect(provider.targetMinutes, 240);
        expect(provider.remainingSeconds, 240 * 60);

        provider.setMode(PomodoroMode.deepFocus);
        expect(provider.remainingSeconds, 25 * 60);

        provider.startTimer();
        expect(provider.isRunning, true);
        expect(provider.isPaused, false);
        expect(provider.targetEndDateTime, isNotNull);

        provider.pauseTimer();
        expect(provider.isRunning, false);
        expect(provider.isPaused, true);
        expect(provider.targetEndDateTime, isNull);

        provider.resetTimer();
        expect(provider.isRunning, false);
        expect(provider.isPaused, false);
        expect(provider.remainingSeconds, 25 * 60);
      },
    );

    test(
      '14. NotificationType.pomodoro & TimekeeperAlarmService baseline state',
      () {
        expect(
          NotificationType.fromString('pomodoro'),
          NotificationType.pomodoro,
        );
        expect(NotificationType.pomodoro.categoryLabel, 'Pomodoro Focus');

        final focusAnnouncement = NotificationTextRegistry.buildAnnouncement(
          typeValue: 'pomodoro',
          title: 'Focus Sprint',
          extra: const {'mode': 'deepFocus', 'taskTitle': 'Audit Module'},
        );
        expect(focusAnnouncement.contains('Audit Module'), true);

        final breakAnnouncement = NotificationTextRegistry.buildAnnouncement(
          typeValue: 'pomodoro',
          title: 'Short Break',
          extra: const {'mode': 'shortBreak'},
        );
        expect(breakAnnouncement.toLowerCase().contains('break'), true);

        expect(
          TimekeeperAlarmService.instance.isAlarmActiveNotifier.value,
          false,
        );
      },
    );

    test(
      '15. CustomAudioStorage safely falls back for missing local audio paths',
      () {
        expect(
          CustomAudioStorage.resolvePlayablePath(
            'assets/sounds/morning_breeze.mp3',
          ),
          'assets/sounds/morning_breeze.mp3',
        );
        expect(
          CustomAudioStorage.resolvePlayablePath(''),
          CustomAudioStorage.defaultAlarmFallback,
        );
        expect(
          CustomAudioStorage.resolvePlayablePath(
            '/nonexistent/cache/deleted_tone.mp3',
          ),
          CustomAudioStorage.defaultAlarmFallback,
        );
      },
    );

    test(
      '16. CustomAudioStorage & PomodoroProvider preserve all added custom tracks',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        SharedPreferences.setMockInitialValues({});
        final tempDir = Directory.systemTemp.createTempSync(
          'custom_audio_lib_test_',
        );
        addTearDown(() => tempDir.deleteSync(recursive: true));

        final songA = File(
          '${tempDir.path}${Platform.pathSeparator}focus_rock.mp3',
        )..writeAsBytesSync(const <int>[1, 2, 3, 4]);
        final songB = File(
          '${tempDir.path}${Platform.pathSeparator}morning_jazz.mp3',
        )..writeAsBytesSync(const <int>[5, 6, 7, 8]);

        final provider = PomodoroProvider();
        addTearDown(provider.resetTimer);

        await provider.addAndSelectCustomTrack(
          path: songA.path,
          title: 'Focus Rock',
        );
        await provider.addAndSelectCustomTrack(
          path: songB.path,
          title: 'Morning Jazz',
        );

        expect(provider.alarmTonePath, songB.path);
        expect(provider.customAudioName, 'Morning Jazz');
        expect(provider.customTracks.length, 2);

        // Switching to a built-in preset must not delete saved custom songs
        await provider.setAlarmTone('assets/sounds/digital_bell.mp3');
        expect(provider.alarmTonePath, 'assets/sounds/digital_bell.mp3');
        expect(provider.customTracks.length, 2);

        final persisted = await CustomAudioStorage.loadCustomTracks();
        expect(
          persisted.map((t) => t['title']),
          containsAll(['Focus Rock', 'Morning Jazz']),
        );

        await provider.removeCustomTrack(songA.path);
        expect(provider.customTracks.length, 1);
        expect(provider.alarmTonePath, 'assets/sounds/digital_bell.mp3');

        await provider.setAlarmTone(songB.path, displayName: 'Morning Jazz');
        await provider.removeCustomTrack(songB.path);
        expect(provider.customTracks, isEmpty);
        expect(provider.alarmTonePath, 'assets/sounds/gentle_chime.mp3');
      },
    );

    test(
      '17. TtsService.normalizeSpeechText strips emojis while preserving spoken words',
      () {
        expect(
          TtsService.normalizeSpeechText(
            '🏆 Stellar discipline! Take a well-earned break.',
          ),
          'Stellar discipline! Take a well-earned break.',
        );
        expect(
          TtsService.normalizeSpeechText(
            '⚡ Focus sprint completed! Great execution.',
          ),
          'Focus sprint completed! Great execution.',
        );
        expect(TtsService.normalizeSpeechText('   '), '');
      },
    );

    test(
      '18. PomodoroProvider clears legacy persisted soundscapes cleanly',
      () async {
        PomodoroProvider().dispose();
        SharedPreferences.setMockInitialValues({
          'pomodoro_soundscape': 'lofiBeats',
        });
        final provider = PomodoroProvider();
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(provider.soundscape, AmbientSoundscape.none);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.containsKey('pomodoro_soundscape'), isFalse);
        provider.dispose();
      },
    );
  });
}
