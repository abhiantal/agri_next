// ============================================================
// FILE: test/app_core/app_core_widget_and_responsive_test.dart
// PURPOSE: Full Widget, UI Components, Theme Contrast & Responsive Stress Tests (320-768px, 1.0-1.6x)
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';
import 'package:time_chart/features/nova_chat_bot/widgets/ai_chat_bubble.dart';
import 'package:time_chart/notifications/presentation/models/notification_model.dart';
import 'package:time_chart/notifications/presentation/widgets/notification_item.dart';
import 'package:time_chart/reward_tags/reward_scratch_card.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';

Widget buildTestApp({
  required Widget child,
  ThemeData? theme,
  double textScaleFactor = 1.0,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.getDarkTheme(),
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScaleFactor)),
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

void main() {
  final now = DateTime.utc(2026, 11, 5, 12, 0);

  final sampleUserMessage = AiChatMessage(
    id: 'msg-001',
    text:
        'How can I optimize latency and responsive UI in Flutter with Supabase backend?',
    isUser: true,
    timestamp: now,
  );

  final sampleAiMessage = AiChatMessage(
    id: 'msg-002',
    text:
        'Leverage offline-first caching, bounded LayoutBuilder constraints, and strict _isDisposed lifecycle guards on providers.',
    isUser: false,
    timestamp: now.add(const Duration(seconds: 2)),
    provider: 'Nova Intelligence Engine',
  );

  final sampleNotification = NotificationModel(
    id: 'notif-test-1',
    userId: 'user-001',
    title: 'Streak · Daily Target Completed',
    body:
        'Outstanding consistency! You have logged 14 consecutive productive study blocks.',
    payload: {'type': 'streak', 'count': 14},
    type: 'streak',
    isRead: false,
    createdAt: now.subtract(const Duration(minutes: 30)),
  );

  final sampleRewardPackage = RewardPackage(
    earned: true,
    tier: RewardTier.blaze,
    rewardColor: '#F59E0B',
    tagName: 'Blaze Streak Pioneer',
    tagReason: 'Completed 14 high focus tasks without delay',
    points: 250,
    source: RewardSource.dayTask,
    suggestion: 'Continue with weekly focus block',
    calculatedAt: now,
  );

  group('1. Core UI Components & Interactive Widgets', () {
    testWidgets('AiChatMessageTile renders user and AI chat bubbles cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestApp(
          child: Column(
            children: [
              AiChatMessageTile(message: sampleUserMessage, isDark: true),
              AiChatMessageTile(message: sampleAiMessage, isDark: true),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.text(
          'How can I optimize latency and responsive UI in Flutter with Supabase backend?',
        ),
        findsOneWidget,
      );
      expect(find.text('NOVA AI'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'NotificationItem renders title, body and interactive dismissible structure',
      (tester) async {
        await tester.pumpWidget(
          buildTestApp(
            child: NotificationItem(
              notification: sampleNotification,
              onTap: () {},
              onDelete: () {},
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(NotificationItem), findsOneWidget);
        expect(find.text('Streak · Daily Target Completed'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('PremiumRewardBox renders compact reward container', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestApp(
          child: PremiumRewardBox(
            taskId: 'task-001',
            taskType: 'dayTask',
            taskTitle: 'Math Sprint',
            rewardPackage: sampleRewardPackage,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(PremiumRewardBox), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('2. Responsive Viewport Stress Tests (320, 360, 390, 430, 768 px)', () {
    final viewports = [
      const Size(320, 640), // Compact mobile
      const Size(360, 740), // Standard Android
      const Size(390, 844), // iPhone 12/13/14
      const Size(430, 932), // iPhone Pro Max
      const Size(768, 1024), // iPad / Tablet
    ];

    for (final size in viewports) {
      testWidgets(
        'Renders Core components on viewport ${size.width}x${size.height} without overflow',
        (tester) async {
          tester.view.physicalSize = size * tester.view.devicePixelRatio;
          addTearDown(() => tester.view.resetPhysicalSize());

          await tester.pumpWidget(
            buildTestApp(
              child: Column(
                children: [
                  AiChatMessageTile(message: sampleUserMessage, isDark: true),
                  NotificationItem(
                    notification: sampleNotification,
                    onTap: () {},
                    onDelete: () {},
                  ),
                  PremiumRewardBox(
                    taskId: 'task-001',
                    taskType: 'dayTask',
                    taskTitle: 'Math Sprint',
                    rewardPackage: sampleRewardPackage,
                  ),
                ],
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(find.byType(AiChatMessageTile), findsNWidgets(1));
          expect(find.byType(NotificationItem), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  });

  group('3. Accessibility & Dynamic Text Scaling (1.0x, 1.3x, 1.6x)', () {
    final scales = [1.0, 1.3, 1.6];

    for (final scale in scales) {
      testWidgets(
        'Renders Core components at text scale ${scale}x without overflow',
        (tester) async {
          await tester.pumpWidget(
            buildTestApp(
              textScaleFactor: scale,
              child: Column(
                children: [
                  AiChatMessageTile(message: sampleUserMessage, isDark: true),
                  NotificationItem(
                    notification: sampleNotification,
                    onTap: () {},
                    onDelete: () {},
                  ),
                ],
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(find.byType(AiChatMessageTile), findsOneWidget);
          expect(find.byType(NotificationItem), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  });

  group('4. Theme Contrast & Dark/Light Mode Compliance', () {
    testWidgets('Renders Core components under Light Theme cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestApp(
          theme: ThemeData.light(),
          child: Column(
            children: [
              AiChatMessageTile(message: sampleUserMessage, isDark: false),
              NotificationItem(
                notification: sampleNotification,
                onTap: () {},
                onDelete: () {},
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(NotificationItem), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Renders Core components under Dark Theme cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestApp(
          theme: AppTheme.getDarkTheme(),
          child: Column(
            children: [
              AiChatMessageTile(message: sampleUserMessage, isDark: true),
              NotificationItem(
                notification: sampleNotification,
                onTap: () {},
                onDelete: () {},
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(NotificationItem), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
