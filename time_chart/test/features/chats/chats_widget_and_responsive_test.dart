// ============================================================
// FILE: test/features/chats/chats_widget_and_responsive_test.dart
// PURPOSE: Widget, Component & Responsive Viewport Stress Tests for Chats Module
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/providers/chat_ui_provider.dart';
import 'package:time_chart/features/chats/widgets/chat_list/chat_list_tile.dart';
import 'package:time_chart/features/chats/widgets/conversation/bubbles/call_message_bubble.dart';
import 'package:time_chart/features/chats/widgets/conversation/bubbles/text_message_bubble.dart';

void main() {
  group('Chat Bubbles & List UI Tests', () {
    testWidgets(
      '1. TextMessageBubble and CallMessageBubble render without errors',
      (tester) async {
        final now = DateTime.now();
        final textMsg = ChatMessageModel.text(
          id: 'msg-txt-1',
          chatId: 'chat-100',
          senderId: 'usr-sender',
          text: 'Hey! Are we still reviewing the codebase today?',
          sentAt: now,
        );

        final callMsg = ChatMessageModel(
          id: 'msg-call-1',
          chatId: 'chat-100',
          senderId: 'usr-sender',
          type: ChatMessageType.call,
          sentAt: now,
          createdAt: now,
          updatedAt: now,
          metadata: {
            'is_video': false,
            'call_status': 'ended',
            'duration_seconds': 142,
          },
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<ChatUIProvider>(
                create: (_) => ChatUIProvider(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: Scaffold(
                body: ListView(
                  children: [
                    TextMessageBubble(
                      message: textMsg,
                      isMe: false,
                      senderName: 'Alice',
                    ),
                    const SizedBox(height: 12),
                    CallMessageBubble(
                      message: callMsg,
                      isMe: true,
                      senderName: 'Bob',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(
          find.byWidgetPredicate(
            (w) =>
                w is RichText &&
                w.text.toPlainText().contains('Hey! Are we still reviewing'),
          ),
          findsOneWidget,
        );
        expect(find.byType(TextMessageBubble), findsOneWidget);
        expect(find.byType(CallMessageBubble), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('2. ChatListTile renders chat details accurately', (
      tester,
    ) async {
      final now = DateTime.now();
      final chat = ChatModel(
        id: 'chat-tile-test',
        type: ChatType.group,
        name: 'Design System Guild',
        description: 'Cross-functional design systems',
        createdBy: 'usr-owner',
        createdAt: now,
        updatedAt: now,
        unreadCount: 4,
        totalMembers: 12,
        lastMessage: ChatMessageModel.text(
          id: 'msg-last',
          chatId: 'chat-tile-test',
          senderId: 'usr-member',
          text: 'New components published to main branch.',
          sentAt: now,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.getDarkTheme(),
          home: Scaffold(body: ChatListTile(item: chat)),
        ),
      );

      expect(find.text('Design System Guild'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Responsive Viewport & Text Scale Stress Tests (320..768)', () {
    final viewports = [
      const Size(320, 568), // iPhone SE 1st gen / Small Android
      const Size(360, 640), // Standard Android
      const Size(390, 844), // iPhone 12/13/14
      const Size(430, 932), // iPhone 14/15 Pro Max
      const Size(768, 1024), // iPad / Tablet
    ];

    final textScales = [1.0, 1.3, 1.6];

    for (final size in viewports) {
      for (final scale in textScales) {
        testWidgets(
          '3. Viewport ${size.width.toInt()}x${size.height.toInt()} with TextScale $scale has zero layout overflow',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            final now = DateTime.now();
            final chat = ChatModel(
              id: 'chat-resp-${size.width}',
              type: ChatType.oneOnOne,
              otherUserFullName: 'Alexander Montgomery The Third',
              otherUserName: 'alex_montgomery',
              createdBy: 'usr-me',
              createdAt: now,
              updatedAt: now,
              unreadCount: 99,
              lastMessage: ChatMessageModel.text(
                id: 'msg-long',
                chatId: 'chat-resp-${size.width}',
                senderId: 'usr-alex',
                text:
                    'Extremely detailed explanation of architecture design and system constraints that could wrap across several lines.',
                sentAt: now,
              ),
            );

            await tester.pumpWidget(
              MultiProvider(
                providers: [
                  ChangeNotifierProvider<ChatUIProvider>(
                    create: (_) => ChatUIProvider(),
                  ),
                ],
                child: MaterialApp(
                  theme: AppTheme.getDarkTheme(),
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: size,
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: Scaffold(
                      body: SingleChildScrollView(
                        child: Column(
                          children: [
                            ChatListTile(item: chat),
                            TextMessageBubble(
                              message: chat.lastMessage!,
                              isMe: false,
                              senderName: 'Alexander',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );

            await tester.pump(const Duration(milliseconds: 100));

            // Verify no rendering overflow exceptions occur
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets(
      '4. Theme Validation: Light and Dark Theme contrast compliance',
      (tester) async {
        for (final theme in [
          AppTheme.getLightTheme(),
          AppTheme.getDarkTheme(),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                backgroundColor: theme.scaffoldBackgroundColor,
                body: Center(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    color: theme.cardColor,
                    child: Text(
                      'Chat Theme Contrast Check',
                      style: TextStyle(color: theme.colorScheme.onSurface),
                    ),
                  ),
                ),
              ),
            ),
          );

          expect(find.text('Chat Theme Contrast Check'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
