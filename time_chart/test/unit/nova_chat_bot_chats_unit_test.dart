import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/features/chats/model/chat_attachment_model.dart';
import 'package:time_chart/features/chats/model/chat_invite_model.dart';
import 'package:time_chart/features/chats/model/chat_member_model.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/model/community_report_model.dart';
import 'package:time_chart/features/chats/providers/chat_ui_provider.dart';
import 'package:time_chart/features/chats/utils/chat_date_utils.dart';
import 'package:time_chart/features/chats/utils/chat_file_utils.dart';
import 'package:time_chart/features/chats/utils/chat_text_utils.dart';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ChatTextUtils unit tests', () {
    test('insertMention clamps out-of-range cursor without RangeError', () {
      final result = ChatTextUtils.insertMention(
        text: 'Hello @al',
        cursorPosition: 999,
        userId: 'user-123',
        displayName: 'Alice',
      );
      expect(result, 'Hello @[Alice](user-123) ');
    });

    test('insertMention handles empty and non-mention inputs safely', () {
      expect(
        ChatTextUtils.insertMention(
          text: '',
          cursorPosition: 2,
          userId: 'u1',
          displayName: 'Bob',
        ),
        '',
      );
      expect(
        ChatTextUtils.insertMention(
          text: 'Plain message',
          cursorPosition: 5,
          userId: 'u1',
          displayName: 'Bob',
        ),
        'Plain message',
      );
    });

    test('extractMentions, extractUrls, and word counters work accurately', () {
      const sample =
          'Check https://example.com/docs with @[Alice](u-1) and @[Bob](u-2)!';
      expect(ChatTextUtils.extractMentions(sample), ['u-1', 'u-2']);
      expect(ChatTextUtils.extractUrls(sample), ['https://example.com/docs']);
      expect(ChatTextUtils.hasUrl(sample), isTrue);
      expect(ChatTextUtils.hasMentions(sample), isTrue);
      expect(ChatTextUtils.countWords('   hello   world  '), 2);
      expect(ChatTextUtils.isEmail('alice@timechart.app'), isTrue);
      expect(ChatTextUtils.isEmail('not-an-email'), isFalse);
    });

    testWidgets(
      'buildRichText skips overlapping matches cleanly without RangeError',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ChatTextUtils.buildRichText(
                  context,
                  'See @[https://example.com](u-overlap) and https://example.com/path!',
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('ChatDateUtils and ChatFileUtils unit tests', () {
    test('formatChatListTime and formatMessageTime handle edge inputs', () {
      expect(ChatDateUtils.formatMessageTime(null), '');
      expect(ChatDateUtils.formatChatListTime(null), '');

      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));
      expect(ChatDateUtils.formatChatListTime(yesterday), 'Yesterday');
      expect(ChatDateUtils.formatMessageTime24(now), isNotEmpty);
      expect(ChatDateUtils.formatDateTime(now), isNotEmpty);
    });

    test('formatFileSize and detectType cover media/document boundaries', () {
      expect(ChatFileUtils.formatFileSize(null), '');
      expect(ChatFileUtils.formatFileSize(0), '');
      expect(ChatFileUtils.formatFileSize(512), '512 B');
      expect(ChatFileUtils.formatFileSize(2048), '2.0 KB');
      expect(ChatFileUtils.formatFileSize(5 * 1024 * 1024), '5.0 MB');
      expect(ChatFileUtils.formatFileSizeCompact(2048), '2K');

      expect(ChatFileUtils.detectType('/tmp/avatar.png'), AttachmentType.image);
      expect(ChatFileUtils.detectType('/tmp/intro.mp4'), AttachmentType.video);
      expect(
        ChatFileUtils.detectType('/tmp/spec.pdf'),
        AttachmentType.document,
      );
    });
  });

  group('Chat models and MentionedUsers unit tests', () {
    test('ChatModel maps community_channel and SQLite int booleans safely', () {
      expect(ChatType.fromString('community_channel'), ChatType.community);
      expect(ChatType.community.toJson(), 'community_channel');

      final nowIso = DateTime.now().toUtc().toIso8601String();
      final chat = ChatModel.fromJson({
        'id': 'chat-1',
        'type': 'group',
        'name': 'Core Engineering',
        'visibility': 'public',
        'who_can_send': 'admins',
        'who_can_add_members': 'owner',
        'disappearing_messages': 1,
        'is_pinned': 1,
        'is_muted': 0,
        'is_archived': 'true',
        'created_by': 'u-owner',
        'created_at': nowIso,
        'updated_at': nowIso,
        'member_role': 'admin',
      });

      expect(chat.disappearingMessages, isTrue);
      expect(chat.isPinned, isTrue);
      expect(chat.isMuted, isFalse);
      expect(chat.isArchived, isTrue);
      expect(chat.amIAdmin, isTrue);
      expect(chat.canUserSend('u-2', 'member'), isFalse);
      expect(chat.canUserSend('u-3', 'admin'), isTrue);
      expect(chat.canUserAddMembers('u-3', 'admin'), isFalse);
      expect(chat.canUserAddMembers('u-owner', 'owner'), isTrue);

      final member = ChatMemberModel.fromJson({
        'id': 'cm-1',
        'chat_id': 'chat-1',
        'user_id': 'u-2',
        'role': 'member',
        'is_pinned': 1,
        'is_muted': 0,
        'is_archived': 0,
        'is_blocked': 0,
        'is_active': 1,
        'joined_at': nowIso,
      });
      expect(member.isPinned, isTrue);
      expect(member.isBlocked, isFalse);
      expect(member.isActive, isTrue);
      expect(member.role, ChatMemberRole.member);
    });

    test('ChatInviteType & ChatInviteModel parse snake_case and validity', () {
      expect(ChatInviteType.fromString('one_time'), ChatInviteType.oneTime);
      expect(ChatInviteType.fromString('multi_use'), ChatInviteType.multiUse);
      expect(ChatInviteType.fromString('temporary'), ChatInviteType.multiUse);
      expect(ChatInviteType.fromString('permanent'), ChatInviteType.permanent);

      final invite = ChatInviteModel.fromJson({
        'id': 'inv-1',
        'chat_id': 'chat-1',
        'code': 'JOIN2026',
        'type': 'one_time',
        'max_uses': 1.0,
        'used_count': 0.0,
        'expires_at': DateTime.now()
            .add(const Duration(days: 1))
            .toUtc()
            .toIso8601String(),
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'created_by': 'u-owner',
        'is_active': true,
        'is_revoked': false,
      });

      expect(invite.type, ChatInviteType.oneTime);
      expect(invite.isValid, isTrue);
      expect(invite.remainingUses, 1);

      final usedInvite = invite.copyWith(usedCount: 1);
      expect(usedInvite.isLimitReached, isTrue);
      expect(usedInvite.isValid, isFalse);

      final revokedInvite = invite.copyWith(isRevoked: true);
      expect(revokedInvite.isValid, isFalse);

      final expiredInvite = invite.copyWith(
        expiresAt: DateTime.now().subtract(const Duration(minutes: 5)),
      );
      expect(expiredInvite.isExpired, isTrue);
      expect(expiredInvite.isValid, isFalse);
    });

    test(
      'MentionedUsers parses List, Map items wrapper, JSON String, null',
      () {
        expect(MentionedUsers.fromJson(null).userIds, isEmpty);
        expect(MentionedUsers.fromJson(['u1', 'u2']).userIds, ['u1', 'u2']);
        expect(
          MentionedUsers.fromJson({
            'items': ['u3', 'u4'],
          }).userIds,
          ['u3', 'u4'],
        );
        expect(MentionedUsers.fromJson('{"items":["u5"]}').userIds, ['u5']);
        expect(const MentionedUsers(userIds: ['u1']).toJson(), ['u1']);
      },
    );

    test('ReportedItem & AiChatMessage round-trip maps accurately', () {
      final now = DateTime.now();
      final report = ReportedItem(
        id: 'rep-1',
        type: 'message',
        chatId: 'chat-1',
        content: 'Spam link',
        reporterId: 'u1',
        reporterName: 'Alice',
        reportedId: 'u2',
        reason: 'Spam',
        timestamp: now,
        status: 'pending',
        severity: 'high',
      );
      final restoredReport = ReportedItem.fromMap(report.toMap());
      expect(restoredReport.id, 'rep-1');
      expect(restoredReport.chatId, 'chat-1');
      expect(restoredReport.severity, 'high');

      final aiMsg = AiChatMessage.fromMap({
        'id': 'ai-1',
        'text': 'Hello!',
        'is_user': 1,
        'timestamp': now.toIso8601String(),
        'from_mempalace': 1,
        'is_liked': 1,
      });
      expect(aiMsg.isUser, isTrue);
      expect(aiMsg.fromMemPalace, isTrue);
      expect(aiMsg.isLiked, isTrue);
      expect(aiMsg.copyWith(text: 'Updated').text, 'Updated');
    });

    test(
      'ChatUIProvider isolates per-chat settings and guards post-dispose',
      () async {
        final ui = ChatUIProvider();
        await ui.initialize();
        await ui.setActiveChatId('chat-A');
        expect(ui.activeChatId, 'chat-A');
        expect(ui.getSelectedTheme(chatId: 'chat-A'), 'default');

        ui.dispose();
        // Should safely no-op without FlutterError after dispose
        expect(() => ui.notifyListeners(), returnsNormally);
      },
    );
  });
}
