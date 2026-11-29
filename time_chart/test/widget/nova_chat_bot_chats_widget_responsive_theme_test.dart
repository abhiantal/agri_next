import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/providers/chat_ui_provider.dart';
import 'package:time_chart/features/chats/widgets/chat_list/chat_list_tile.dart';
import 'package:time_chart/features/chats/widgets/conversation/bubbles/chat_poll_bubble.dart';
import 'package:time_chart/features/chats/widgets/conversation/bubbles/chat_profile_bubble.dart';
import 'package:time_chart/features/chats/widgets/conversation/bubbles/chat_shared_bubble.dart';
import 'package:time_chart/features/chats/widgets/conversation/bubbles/chat_task_bubble.dart';
import 'package:time_chart/features/chats/widgets/conversation/bubbles/deleted_message_bubble.dart';
import 'package:time_chart/features/chats/widgets/conversation/bubbles/system_message_bubble.dart';
import 'package:time_chart/features/chats/widgets/conversation/bubbles/text_message_bubble.dart';
import 'package:time_chart/features/chats/widgets/conversation/components/chat_typing_indicator.dart';
import 'package:time_chart/features/chats/widgets/conversation/components/message_date_header.dart';
import 'package:time_chart/features/chats/widgets/conversation/components/message_forward_label.dart';
import 'package:time_chart/features/chats/widgets/conversation/components/message_status_ticks.dart';
import 'package:time_chart/features/chats/widgets/search/search_bar_animated.dart';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';
import 'package:time_chart/features/nova_chat_bot/widgets/ai_chat_bubble.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const widths = <double>[320, 360, 390, 430, 768];
  const textScales = <double>[1.0, 1.3, 1.6];

  group('Responsive & Light/Dark Theme Widget Matrix Tests', () {
    for (final width in widths) {
      for (final scale in textScales) {
        for (final isDark in [false, true]) {
          testWidgets(
            'Chat & Nova AI core widgets render without overflow (${width.toInt()}px, ${scale}x, ${isDark ? "Dark" : "Light"})',
            (tester) async {
              final recordedErrors = <FlutterErrorDetails>[];
              final oldHandler = FlutterError.onError;
              FlutterError.onError = (details) {
                recordedErrors.add(details);
              };

              addTearDown(() {
                FlutterError.onError = oldHandler;
              });

              await tester.binding.setSurfaceSize(Size(width, 900));
              addTearDown(() => tester.binding.setSurfaceSize(null));

              final uiProvider = ChatUIProvider();
              await uiProvider.initialize();
              addTearDown(uiProvider.dispose);
              final now = DateTime.now();

              final chatItem = ChatModel(
                id: 'chat_matrix_1',
                type: ChatType.community,
                name:
                    'Very Long Community Channel Name That Should Ellipsize Cleanly',
                visibility: ChatVisibility.public,
                createdBy: 'u_owner',
                createdAt: now,
                updatedAt: now,
                unreadCount: 12,
                unreadMentions: 2,
                isPinned: true,
                isMuted: true,
                lastMessage: ChatMessageModel.text(
                  id: 'm_last',
                  chatId: 'chat_matrix_1',
                  senderId: 'u_other',
                  text:
                      'Latest announcement from @[Alice Johnson](u_other) https://timechart.app/release',
                  sentAt: now,
                ),
              );

              final textMsg = ChatMessageModel.text(
                id: 'msg_txt',
                chatId: 'chat_matrix_1',
                senderId: 'u_other',
                text:
                    'Check this link https://github.com/flutter/flutter and ask @[Alice](u_other)!',
                sentAt: now,
              );

              final pollMsg = ChatMessageModel(
                id: 'msg_poll',
                chatId: 'chat_matrix_1',
                senderId: 'u_other',
                type: ChatMessageType.sharedContent,
                sharedContentType: SharedContentType.chatPoll,
                sharedContentId: 'poll_1',
                metadata: {
                  'question': 'Which sprint goal should we prioritize first?',
                  'options': [
                    {'id': 'o1', 'text': 'Performance & Caching', 'votes': 7},
                    {'id': 'o2', 'text': 'Offline Sync Hardening', 'votes': 3},
                  ],
                  'total_votes': 10,
                  'allow_multiple': true,
                },
                sentAt: now,
                createdAt: now,
                updatedAt: now,
              );

              final taskMsg = ChatMessageModel(
                id: 'msg_task',
                chatId: 'chat_matrix_1',
                senderId: 'u_owner',
                type: ChatMessageType.sharedContent,
                sharedContentType: SharedContentType.chatTask,
                sharedContentId: 'task_1',
                metadata: {
                  'title': 'Publish hardened SQL migration script',
                  'description': 'Apply idempotent migration on staging first.',
                  'priority': 'high',
                  'status': 'pending',
                  'due_date': now.toIso8601String(),
                },
                sentAt: now,
                createdAt: now,
                updatedAt: now,
              );

              final profileMsg = ChatMessageModel(
                id: 'msg_prof',
                chatId: 'chat_matrix_1',
                senderId: 'u_other',
                type: ChatMessageType.sharedContent,
                sharedContentType: SharedContentType.profile,
                metadata: const {
                  'full_name': 'Alice Engineering Lead',
                  'username': 'alice_dev',
                  'about':
                      'Building resilient offline-first Flutter architectures.',
                },
                sentAt: now,
                createdAt: now,
                updatedAt: now,
              );

              final sharedMsg = ChatMessageModel(
                id: 'msg_shared',
                chatId: 'chat_matrix_1',
                senderId: 'u_other',
                type: ChatMessageType.sharedContent,
                sharedContentType: SharedContentType.dayTask,
                metadata: const {
                  'title': 'Review SQL RLS Policies',
                  'description': 'Verify auth.uid() guards across all tables.',
                  'status': 'completed',
                },
                sentAt: now,
                createdAt: now,
                updatedAt: now,
              );

              final aiUserMsg = AiChatMessage(
                id: 'ai_u1',
                text: 'Outline my chat module hardening plan',
                isUser: true,
                timestamp: now,
                replyToText: 'Previous NOVA response context',
              );

              final aiBotMsg = AiChatMessage(
                id: 'ai_b1',
                text:
                    'Focus on RPC authorization, null-safe JSON parsing, and responsive text scaling.',
                isUser: false,
                timestamp: now,
                fromMemPalace: true,
                provider: 'nova-local',
              );

              final searchCtrl = TextEditingController(text: 'sprint');
              addTearDown(searchCtrl.dispose);

              await tester.pumpWidget(
                ChangeNotifierProvider<ChatUIProvider>.value(
                  value: uiProvider,
                  child: MaterialApp(
                    theme: AppTheme.getLightTheme(),
                    darkTheme: AppTheme.getDarkTheme(),
                    themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
                    home: MediaQuery(
                      data: MediaQueryData(
                        size: Size(width, 900),
                        textScaler: TextScaler.linear(scale),
                        disableAnimations: true,
                      ),
                      child: Scaffold(
                        body: ListView(
                          children: [
                            SearchBarAnimated(
                              controller: searchCtrl,
                              hintText: 'Search messages & chats',
                              onChanged: (_) {},
                            ),
                            ChatListTile(
                              item: chatItem,
                              isPinned: true,
                              isOnline: true,
                            ),
                            MessageDateHeader(dateTime: now, animated: true),
                            TextMessageBubble(message: textMsg, isMe: false),
                            DeletedMessageBubble(
                              message: textMsg.copyWith(isDeleted: true),
                              isMe: true,
                            ),
                            ChatPollBubble(message: pollMsg, isMe: false),
                            ChatTaskBubble(message: taskMsg, isMe: true),
                            ChatProfileBubble(message: profileMsg, isMe: false),
                            ChatSharedBubble(
                              message: sharedMsg,
                              isMe: false,
                              dataFuture: Future.value(null),
                            ),
                            const MessageForwardLabel(
                              isMe: false,
                              forwardCount: 6,
                            ),
                            const GroupReadReceipts(
                              totalMembers: 1,
                              deliveredCount: 0,
                              readCount: 0,
                              showDetails: true,
                            ),
                            NewMessagesIndicator(count: 3, onTap: () {}),
                            TypingDotsAnimation(color: Colors.blue),
                            AiChatMessageTile(
                              message: aiUserMsg,
                              isDark: isDark,
                            ),
                            AiChatMessageTile(
                              message: aiBotMsg,
                              isDark: isDark,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );

              await tester.pump();
              FlutterError.onError = oldHandler;

              expect(
                recordedErrors,
                isEmpty,
                reason:
                    'Unexpected FlutterError(s) at ${width}px / ${scale}x / dark=$isDark: $recordedErrors',
              );
            },
          );
        }
      }
    }

    testWidgets(
      'SystemMessageBubble keeps actor distinct from target user_name on memberAdded',
      (tester) async {
        final now = DateTime.now();
        final sysMsg = ChatMessageModel(
          id: 'sys_1',
          chatId: 'chat_1',
          senderId: 'u_actor_999',
          type: ChatMessageType.system,
          systemEventTypeRaw: 'member_added',
          systemEventData: const {
            'user_id': 'u_target_111',
            'user_name': 'Target Alice',
            'added_by': 'u_actor_999',
          },
          sentAt: now,
          createdAt: now,
          updatedAt: now,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getLightTheme(),
            home: Scaffold(body: SystemMessageBubble(message: sysMsg)),
          ),
        );

        expect(
          find.text('Target Alice was added by User u_ac'),
          findsOneWidget,
        );
      },
    );
  });
}
