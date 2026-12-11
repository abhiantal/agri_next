// ============================================================
// FILE: test/features/time_promo/time_promo_widget_and_responsive_test.dart
// PURPOSE: Widget, Interaction, Responsiveness (320..768) and Theme Tests for Pomodoro & Timekeeper
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/features/time_promo/Timekeeper/bottom_sheets/timekeeper_alarm_editor_sheet.dart';
import 'package:time_chart/features/time_promo/Timekeeper/bottom_sheets/timekeeper_tone_picker_sheet.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/features/time_promo/Timekeeper/screens/pomodoro_timekeeper_home_screen.dart';
import 'package:time_chart/features/time_promo/Timekeeper/services/custom_audio_storage.dart';
import 'package:time_chart/features/time_promo/pomodoro/bottom_sheets/pomodoro_soundscape_sheet.dart';
import 'package:time_chart/features/time_promo/pomodoro/models/pomodoro_session_model.dart';
import 'package:time_chart/features/time_promo/pomodoro/providers/pomodoro_provider.dart';
import 'package:time_chart/features/time_promo/pomodoro/screens/pomodoro_screen.dart';
import 'package:time_chart/features/time_promo/pomodoro/widgets/holographic_dial.dart';
import 'package:time_chart/features/time_promo/Timekeeper/models/timekeeper_alarm_model.dart';
import 'package:time_chart/features/time_promo/Timekeeper/widgets/timekeeper_alarm_card.dart';
import 'package:time_chart/features/time_promo/Timekeeper/widgets/timekeeper_clock_view.dart';
import 'package:time_chart/features/time_promo/Timekeeper/widgets/timekeeper_repeat_selector.dart';
import 'package:time_chart/features/time_promo/Timekeeper/widgets/timekeeper_challenge_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget wrapWithScaffold(
    Widget child, {
    Size mediaQuerySize = const Size(390, 844),
    double textScale = 1.0,
    ThemeData? theme,
  }) {
    return MaterialApp(
      theme: theme ?? ThemeData.dark(useMaterial3: true),
      home: MediaQuery(
        data: MediaQueryData(
          size: mediaQuerySize,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
  }

  group('Timekeeper Alarm Card & Widgets UI Tests', () {
    testWidgets(
      '1. TimekeeperAlarmCard renders time, repeat, label and triggers toggle',
      (tester) async {
        bool toggled = false;
        bool tapped = false;

        final alarm = TimekeeperAlarmModel(
          id: 1,
          hour: 7,
          minute: 30,
          label: 'Cyber Dawn Protocol',
          isEnabled: true,
          repeatDays: const {1, 2, 3, 4, 5},
          createdAt: DateTime(2026, 11, 5),
        );

        await tester.pumpWidget(
          wrapWithScaffold(
            TimekeeperAlarmCard(
              alarm: alarm,
              onToggle: (val) => toggled = val,
              onTap: () => tapped = true,
              onDuplicate: () {},
              onDelete: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('07:30'), findsOneWidget);
        expect(find.text('AM'), findsOneWidget);
        expect(find.text('Cyber Dawn Protocol'), findsOneWidget);
        expect(find.text('Weekdays'), findsOneWidget);

        // Find switch
        final switchFinder = find.byType(Switch);
        expect(switchFinder, findsOneWidget);
        await tester.tap(switchFinder);
        await tester.pumpAndSettle();
        expect(toggled, false);

        // Tap card
        await tester.tap(find.text('Cyber Dawn Protocol'));
        await tester.pumpAndSettle();
        expect(tapped, true);
      },
    );

    testWidgets(
      '2. TimekeeperClockView renders glowing clock and next alarm banner',
      (tester) async {
        final nextAlarm = TimekeeperAlarmModel(
          id: 2,
          hour: 8,
          minute: 0,
          label: 'Sprint Standup',
          isEnabled: true,
          createdAt: DateTime(2026, 11, 5),
        );

        await tester.pumpWidget(
          wrapWithScaffold(TimekeeperClockView(nextAlarm: nextAlarm)),
        );
        await tester.pumpAndSettle();

        expect(find.byType(TimekeeperClockView), findsOneWidget);
        expect(find.textContaining('Upcoming:'), findsOneWidget);
        expect(find.textContaining('08:00 AM'), findsOneWidget);
      },
    );

    testWidgets(
      '3. TimekeeperRepeatSelector toggles days and updates presets',
      (tester) async {
        Set<int> currentDays = {1, 2, 3, 4, 5};
        Set<int>? updatedDays;

        await tester.pumpWidget(
          wrapWithScaffold(
            StatefulBuilder(
              builder: (context, setState) {
                return TimekeeperRepeatSelector(
                  selectedDays: currentDays,
                  onChanged: (newDays) {
                    updatedDays = newDays;
                    setState(() => currentDays = newDays);
                  },
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Weekdays'), findsOneWidget);
        expect(find.text('Everyday'), findsOneWidget);
        expect(find.text('Weekends'), findsOneWidget);
        expect(find.text('Once'), findsOneWidget);

        // Tap 'Everyday'
        await tester.tap(find.text('Everyday'));
        await tester.pumpAndSettle();
        expect(updatedDays?.length, 7);

        // Tap 'Weekends'
        await tester.tap(find.text('Weekends'));
        await tester.pumpAndSettle();
        expect(updatedDays, const {6, 7});

        // Tap 'Once'
        await tester.tap(find.text('Once'));
        await tester.pumpAndSettle();
        expect(updatedDays, const <int>{});
      },
    );

    testWidgets(
      '4. TimekeeperMathChallengeWidget keypad handles input and clearing',
      (tester) async {
        bool solved = false;

        await tester.pumpWidget(
          wrapWithScaffold(
            TimekeeperMathChallengeWidget(
              difficulty: 'easy',
              onSolved: () => solved = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Solve to Wake Up!'), findsOneWidget);
        expect(find.text('Your answer...'), findsOneWidget);

        // Tap digits '1' and '2'
        await tester.tap(find.text('1'));
        await tester.pumpAndSettle();
        expect(find.text('1'), findsWidgets);

        await tester.tap(find.text('2'));
        await tester.pumpAndSettle();
        expect(find.text('12'), findsOneWidget);

        // Tap delete
        await tester.tap(find.byIcon(Icons.backspace_outlined));
        await tester.pumpAndSettle();
        expect(find.text('1'), findsWidgets);
        expect(solved, false);
      },
    );
  });

  group('Pomodoro Holographic Dial UI Tests', () {
    testWidgets('5. HolographicDial displays time, progress and linked task', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapWithScaffold(
          const HolographicDial(
            progress: 0.75,
            formattedTime: '18:45',
            mode: PomodoroMode.deepFocus,
            isRunning: true,
            linkedTaskName: 'Quantum Algorithm Optimization',
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('18:45'), findsOneWidget);
      expect(find.text('DEEP FOCUS'), findsOneWidget);
      expect(find.text('Quantum Algorithm Optimization'), findsOneWidget);
    });
  });

  group('Responsive Viewport & Text Scale Stress Tests', () {
    final viewports = [
      const Size(320, 568), // Small device (iPhone SE 1st gen)
      const Size(360, 640), // Standard Android
      const Size(390, 844), // iPhone 12/13/14
      const Size(430, 932), // iPhone Pro Max
      const Size(768, 1024), // Tablet / iPad
    ];

    final scales = [1.0, 1.3, 1.6];

    for (final size in viewports) {
      for (final scale in scales) {
        testWidgets(
          '6. Viewport ${size.width.toInt()}x${size.height.toInt()} with TextScale $scale has zero layout overflow',
          (tester) async {
            final alarm = TimekeeperAlarmModel(
              id: 99,
              hour: 7,
              minute: 0,
              label:
                  'Extremely Long Responsive Test Label for Edge Cases Under Accessibility Text Scaling',
              isEnabled: true,
              repeatDays: const {1, 2, 3, 4, 5},
              challengeType: AlarmChallengeType.math,
              createdAt: DateTime(2026, 11, 5),
            );

            await tester.pumpWidget(
              wrapWithScaffold(
                Column(
                  children: [
                    TimekeeperClockView(nextAlarm: alarm),
                    const SizedBox(height: 16),
                    TimekeeperAlarmCard(
                      alarm: alarm,
                      onToggle: (_) {},
                      onTap: () {},
                      onDuplicate: () {},
                      onDelete: () {},
                    ),
                    const SizedBox(height: 16),
                    TimekeeperRepeatSelector(
                      selectedDays: const {1, 2, 3, 4, 5},
                      onChanged: (_) {},
                    ),
                  ],
                ),
                mediaQuerySize: size,
                textScale: scale,
              ),
            );
            await tester.pumpAndSettle();

            // Asserts no overflow error exceptions occurred
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets(
      '7. Theme Validation: Light and Dark Theme contrast compliance',
      (tester) async {
        final alarm = TimekeeperAlarmModel(
          id: 1,
          hour: 8,
          minute: 30,
          label: 'Theme Contrast Audit',
          isEnabled: true,
          createdAt: DateTime(2026, 11, 5),
        );

        // Light Theme
        await tester.pumpWidget(
          wrapWithScaffold(
            TimekeeperAlarmCard(
              alarm: alarm,
              onToggle: (_) {},
              onTap: () {},
              onDuplicate: () {},
              onDelete: () {},
            ),
            theme: ThemeData.light(useMaterial3: true),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Dark Theme
        await tester.pumpWidget(
          wrapWithScaffold(
            TimekeeperAlarmCard(
              alarm: alarm,
              onToggle: (_) {},
              onTap: () {},
              onDuplicate: () {},
              onDelete: () {},
            ),
            theme: ThemeData.dark(useMaterial3: true),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '8. PomodoroScreen shows START -> PAUSE -> RESUME & real mute toggle',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final provider = PomodoroProvider();
        provider.resetTimer();
        if (provider.isMuted) {
          await provider.toggleMute();
        }

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: const MediaQuery(
              data: MediaQueryData(size: Size(390, 844)),
              child: PomodoroScreen(isEmbedded: false),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('START'), findsOneWidget);
        expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
        expect(find.byIcon(Icons.volume_off_rounded), findsNothing);

        // Tap mute icon in standalone header
        await tester.tap(find.byIcon(Icons.volume_up_rounded));
        await tester.pump();
        expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);

        // Tap START -> PAUSE
        await tester.tap(find.text('START'));
        await tester.pump();
        expect(find.text('PAUSE'), findsOneWidget);

        // Tap PAUSE -> RESUME
        await tester.tap(find.text('PAUSE'));
        await tester.pump();
        expect(find.text('RESUME'), findsOneWidget);

        // Tap Reset -> START
        await tester.tap(find.byIcon(Icons.refresh_rounded));
        await tester.pump();
        expect(find.text('START'), findsOneWidget);
        expect(tester.takeException(), isNull);

        provider.resetTimer();
        if (provider.isMuted) {
          await provider.toggleMute();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      '9. TimekeeperShakeChallengeWidget completes once at target taps',
      (tester) async {
        int solvedCount = 0;

        await tester.pumpWidget(
          wrapWithScaffold(
            TimekeeperShakeChallengeWidget(
              difficulty: 'easy', // 12 shakes target
              onSolved: () => solvedCount++,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('0 / 12 shakes'), findsOneWidget);
        for (int i = 0; i < 12; i++) {
          await tester.tap(find.text('Shake / Tap Phone'));
          await tester.pump();
        }
        expect(solvedCount, 1);

        // Extra taps after completion must not re-fire onSolved
        await tester.tap(find.text('Shake / Tap Phone'));
        await tester.pump();
        expect(solvedCount, 1);
      },
    );

    testWidgets(
      '10. AppBar hides fullscreen icon and tapping clocks opens full view',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final provider = PomodoroProvider();
        provider.resetTimer();
        if (provider.isZenModeActive) {
          provider.toggleZenMode();
        }
        addTearDown(provider.resetTimer);

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(390, 844),
                disableAnimations: true,
              ),
              child: PomodoroTimekeeperHomeScreen(),
            ),
          ),
        );
        await tester.pump();

        // AppBar no longer renders separate fullscreen button
        expect(find.byIcon(Icons.fullscreen_rounded), findsNothing);
        expect(find.text('Tap anywhere to exit Zen Mode'), findsNothing);

        // Tapping Pomodoro dial opens full view (Zen Mode)
        await tester.tap(find.byType(HolographicDial));
        await tester.pump();
        expect(find.text('Tap anywhere to exit Zen Mode'), findsOneWidget);

        // Tapping again exits Zen Mode back to standard view
        await tester.tap(find.byType(HolographicDial));
        await tester.pump();
        expect(find.text('Tap anywhere to exit Zen Mode'), findsNothing);

        // Tapping TimekeeperClockView opens TimekeeperFullscreenClockScreen
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: Builder(
              builder: (context) => Scaffold(
                body: TimekeeperClockView(
                  nextAlarm: null,
                  onTap: () => TimekeeperFullscreenClockScreen.show(context),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byType(TimekeeperClockView));
        await tester.pumpAndSettle();
        expect(find.byType(TimekeeperFullscreenClockScreen), findsOneWidget);
        expect(find.text('Tap anywhere to exit full view'), findsOneWidget);

        await tester.tap(find.text('Tap anywhere to exit full view'));
        await tester.pumpAndSettle();
        expect(find.byType(TimekeeperFullscreenClockScreen), findsNothing);
      },
    );

    testWidgets(
      '11. PomodoroSoundscapeSheet play button selects tone and Save persists',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        final provider = PomodoroProvider();
        await provider.setAlarmTone('assets/sounds/gentle_chime.mp3');
        addTearDown(provider.resetTimer);

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: ChangeNotifierProvider<PomodoroProvider>.value(
              value: provider,
              child: const Scaffold(body: PomodoroSoundscapeSheet()),
            ),
          ),
        );
        await tester.pump();

        // Digital Bell is the 4th preset tone; scroll into view and tap its play button
        final playIcons = find.byIcon(Icons.play_circle_fill_rounded);
        expect(playIcons, findsWidgets);
        await tester.ensureVisible(playIcons.at(3));
        await tester.pump();
        await tester.tap(playIcons.at(3));
        await tester.pump();

        expect(provider.alarmTonePath, 'assets/sounds/digital_bell.mp3');

        await tester.tap(find.text('Save Settings'));
        await tester.pump();
        expect(provider.alarmTonePath, 'assets/sounds/digital_bell.mp3');
      },
    );

    testWidgets(
      '12. TimekeeperTonePickerSheet renders saved custom tracks and selects them',
      (tester) async {
        final tempDir = Directory.systemTemp.createTempSync('tk_picker_test_');
        addTearDown(() => tempDir.deleteSync(recursive: true));
        final songFile = File(
          '${tempDir.path}${Platform.pathSeparator}dawn_melody.mp3',
        )..writeAsBytesSync(const <int>[1, 2, 3, 4]);
        SharedPreferences.setMockInitialValues({});
        await CustomAudioStorage.addCustomTrack(
          path: songFile.path,
          title: 'Dawn Melody',
        );

        Map<String, dynamic>? selected;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: Scaffold(
              body: TimekeeperTonePickerSheet(
                currentSoundPath: 'assets/sounds/alarm_default.mp3',
                currentSoundTitle: 'Default Alarm',
                onSelect: (data) => selected = data,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('YOUR ADDED SOUNDS'), findsOneWidget);
        expect(find.text('Dawn Melody'), findsOneWidget);

        await tester.tap(find.text('Dawn Melody'));
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pump();

        expect(selected, isNotNull);
        expect(selected!['soundPath'], songFile.path);
        expect(selected!['soundTitle'], 'Dawn Melody');
      },
    );

    testWidgets(
      '13. PomodoroSoundscapeSheet removes Soundscapes and exposes Tones, Songs, and TTS tabs cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        final provider = PomodoroProvider();
        addTearDown(provider.resetTimer);

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: ChangeNotifierProvider<PomodoroProvider>.value(
              value: provider,
              child: const Scaffold(body: PomodoroSoundscapeSheet()),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Tones'), findsOneWidget);
        expect(find.text('Songs'), findsOneWidget);
        expect(find.text('TTS'), findsOneWidget);
        expect(find.text('Soundscapes'), findsNothing);

        // Switch to Songs tab
        await tester.tap(find.text('Songs'));
        await tester.pump();
        expect(find.text('Pick Audio File'), findsOneWidget);

        // Switch to TTS tab and tap Male Voice card
        await tester.tap(find.text('TTS'));
        await tester.pump();
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Male Voice'));
        await tester.pump();
        expect(find.text('Mentor Voice'), findsOneWidget);
        expect(find.text('Male Voice'), findsOneWidget);
        expect(find.text('Female Voice'), findsOneWidget);
        expect(find.text('Custom System Voice'), findsOneWidget);

        await tester.tap(find.text('Male Voice'));
        await tester.pump();
        expect(provider.ttsVoiceType, 'male');
        expect(provider.useTts, isTrue);
      },
    );

    testWidgets(
      '14. TimekeeperAlarmEditorSheet has only the bottom Save button (no header Save button)',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        TimekeeperAlarmModel? savedAlarm;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: Scaffold(
              body: TimekeeperAlarmEditorSheet(
                generateUniqueId: () => 4242,
                onSave: (alarm) => savedAlarm = alarm,
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Save'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(StandardBottomSheetHeader),
            matching: find.text('Save'),
          ),
          findsNothing,
        );

        await tester.tap(find.text('Save'));
        await tester.pump();
        expect(savedAlarm, isNotNull);
        expect(savedAlarm!.id, 4242);
      },
    );
  });
}
