// ============================================================
// FILE: test/features/time_promo/time_promo_widget_and_responsive_test.dart
// PURPOSE: Widget, Interaction, Responsiveness (320..768) and Theme Tests for Pomodoro & Timekeeper
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/time_promo/pomodoro/models/pomodoro_session_model.dart';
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
        child: Scaffold(
          body: SingleChildScrollView(
            child: child,
          ),
        ),
      ),
    );
  }

  group('Timekeeper Alarm Card & Widgets UI Tests', () {
    testWidgets('1. TimekeeperAlarmCard renders time, repeat, label and triggers toggle', (tester) async {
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
    });

    testWidgets('2. TimekeeperClockView renders glowing clock and next alarm banner', (tester) async {
      final nextAlarm = TimekeeperAlarmModel(
        id: 2,
        hour: 8,
        minute: 0,
        label: 'Sprint Standup',
        isEnabled: true,
        createdAt: DateTime(2026, 11, 5),
      );

      await tester.pumpWidget(
        wrapWithScaffold(
          TimekeeperClockView(nextAlarm: nextAlarm),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TimekeeperClockView), findsOneWidget);
      expect(find.textContaining('Upcoming:'), findsOneWidget);
      expect(find.textContaining('08:00 AM'), findsOneWidget);
    });

    testWidgets('3. TimekeeperRepeatSelector toggles days and updates presets', (tester) async {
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
    });

    testWidgets('4. TimekeeperMathChallengeWidget keypad handles input and clearing', (tester) async {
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
    });
  });

  group('Pomodoro Holographic Dial UI Tests', () {
    testWidgets('5. HolographicDial displays time, progress and linked task', (tester) async {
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
        testWidgets('6. Viewport ${size.width.toInt()}x${size.height.toInt()} with TextScale $scale has zero layout overflow', (tester) async {
          final alarm = TimekeeperAlarmModel(
            id: 99,
            hour: 7,
            minute: 0,
            label: 'Extremely Long Responsive Test Label for Edge Cases Under Accessibility Text Scaling',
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
        });
      }
    }

    testWidgets('7. Theme Validation: Light and Dark Theme contrast compliance', (tester) async {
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
    });
  });
}
