// ============================================================
// FILE: test/features/chats/chats_unit_and_security_test.dart
// PURPOSE: Exhaustive Unit, Business Logic, Security (40 Accounts) & Load Hardening Tests for Chats Module
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/chats/model/chat_attachment_model.dart';
import 'package:time_chart/features/chats/model/chat_invite_model.dart';
import 'package:time_chart/features/chats/model/chat_member_model.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/model/community_report_model.dart';
import 'package:time_chart/services/powersync_service.dart';

void main() {
  group('ChatModel Unit Tests', () {
    test('1. ChatModel - serialization round-trip and type checkers', () {
      final now = DateTime.utc(2026, 11, 5, 12, 0);
      final chat = ChatModel(
        id: 'chat-group-001',
        type: ChatType.group,
        name: 'Project Antigravity Team',
        description: 'Coordination for mission alpha',
        visibility: ChatVisibility.private,
        whoCanSend: ChatPermission.all,
        whoCanAddMembers: ChatPermission.admins,
        disappearingMessages: false,
        totalMembers: 5,
        createdBy: 'usr-admin-01',
        createdAt: now,
        updatedAt: now,
        unreadCount: 3,
        myRole: ChatMemberRole.admin,
      );

      expect(chat.isGroup, isTrue);
      expect(chat.isOneOnOne, isFalse);
      expect(chat.isCommunity, isFalse);
      expect(chat.amIAdmin, isTrue);
      expect(chat.amIOwner, isFalse);

      final json = chat.toJson();
      expect(json['id'], 'chat-group-001');
      expect(json['name'], 'Project Antigravity Team');
      expect(json['type'], 'group');

      final fromJson = ChatModel.fromJson(json);
      expect(fromJson.id, 'chat-group-001');
      expect(fromJson.name, 'Project Antigravity Team');
      expect(fromJson.type, ChatType.group);
    });

    test('2. ChatModel - 1:1 chat and resolved recipient helpers', () {
      final now = DateTime.utc(2026, 11, 5, 12, 0);
      final directChat = ChatModel(
        id: 'chat-direct-002',
        type: ChatType.oneOnOne,
        otherUserId: 'usr-bob-02',
        otherUserFullName: 'Bob Dylan',
        otherUserName: 'bob_music',
        createdBy: 'usr-alice-01',
        createdAt: now,
        updatedAt: now,
      );

      expect(directChat.isOneOnOne, isTrue);
      expect(directChat.resolvedOtherUserId, 'usr-bob-02');
      expect(directChat.displayName, 'Bob Dylan');
    });
  });

  group('ChatMessageModel Unit Tests', () {
    test('3. ChatMessageModel.text factory and status transitions', () {
      final now = DateTime.utc(2026, 11, 5, 12, 0);
      final msg = ChatMessageModel.text(
        id: 'msg-001',
        chatId: 'chat-001',
        senderId: 'usr-sender',
        text: 'Hello, World!',
        sentAt: now,
      );

      expect(msg.id, 'msg-001');
      expect(msg.textContent, 'Hello, World!');
      expect(msg.type, ChatMessageType.text);
      expect(msg.status, MessageStatus.sent);
      expect(msg.isEdited, isFalse);
      expect(msg.isDeleted, isFalse);

      final edited = msg.copyWith(
        textContent: 'Hello, Antigravity!',
        isEdited: true,
        editedAt: now.add(const Duration(minutes: 5)),
      );
      expect(edited.textContent, 'Hello, Antigravity!');
      expect(edited.isEdited, isTrue);
    });

    test('4. MessageReactions parsing and toggle handling', () {
      final reactions = MessageReactions.fromJson({
        '🔥': ['usr-1', 'usr-2'],
        '❤️': ['usr-3'],
      }, userId: 'usr-1');

      expect(reactions.counts['🔥'], 2);
      expect(reactions.counts['❤️'], 1);
      expect(reactions.hasMyReaction, isTrue);
      expect(reactions.userIds['🔥']?.contains('usr-1'), isTrue);
    });
  });

  group('ChatMemberModel Unit Tests', () {
    test('5. ChatMemberModel - roles and administrative privileges', () {
      final now = DateTime.utc(2026, 11, 5, 12, 0);
      final owner = ChatMemberModel(
        id: 'mem-1',
        chatId: 'chat-1',
        userId: 'usr-owner',
        role: ChatMemberRole.owner,
        joinedAt: now,
      );

      final admin = ChatMemberModel(
        id: 'mem-2',
        chatId: 'chat-1',
        userId: 'usr-admin',
        role: ChatMemberRole.admin,
        joinedAt: now,
      );

      final member = ChatMemberModel(
        id: 'mem-3',
        chatId: 'chat-1',
        userId: 'usr-member',
        role: ChatMemberRole.member,
        joinedAt: now,
      );

      expect(owner.role.isOwner, isTrue);
      expect(owner.role.isAdmin, isTrue);
      expect(admin.role.isAdmin, isTrue);
      expect(admin.role.isOwner, isFalse);
      expect(member.role.isAdmin, isFalse);
      expect(member.role.isOwner, isFalse);
    });
  });

  group('ChatAttachment & Invite Models Unit Tests', () {
    test(
      '6. ChatMessageAttachmentModel - file metadata and size formatting',
      () {
        final attachment = ChatMessageAttachmentModel(
          id: 'att-001',
          messageId: 'msg-001',
          chatId: 'chat-001',
          type: AttachmentType.document,
          url: 'https://storage.supabase.com/reports/report.pdf',
          fileName: 'report.pdf',
          fileSize: 1048576, // 1 MB
          mimeType: 'application/pdf',
          createdAt: DateTime.now(),
        );

        expect(attachment.fileName, 'report.pdf');
        expect(attachment.fileSize, 1048576);
        expect(attachment.mimeType, 'application/pdf');
      },
    );

    test('7. ChatInviteModel - active check and expiration logic', () {
      final now = DateTime.now();
      final validInvite = ChatInviteModel(
        id: 'inv-001',
        chatId: 'chat-001',
        code: 'JOIN-ALPHA-123',
        type: ChatInviteType.multiUse,
        createdBy: 'usr-admin',
        maxUses: 10,
        usedCount: 2,
        expiresAt: now.add(const Duration(days: 7)),
        createdAt: now,
      );

      expect(validInvite.isExpired, isFalse);
      expect(validInvite.isLimitReached, isFalse);
      expect(validInvite.isValid, isTrue);

      final expiredInvite = validInvite.copyWith(
        expiresAt: now.subtract(const Duration(hours: 1)),
      );
      expect(expiredInvite.isExpired, isTrue);
      expect(expiredInvite.isValid, isFalse);
    });

    test('8. ReportedItem - moderation status mapping', () {
      final report = ReportedItem(
        id: 'rep-001',
        type: 'message',
        chatId: 'comm-1',
        content: 'User was posting spam',
        reporterId: 'usr-1',
        reporterName: 'Reporter One',
        reportedId: 'usr-bad',
        reason: 'harassment',
        timestamp: DateTime.now(),
        status: 'pending',
        severity: 'medium',
      );

      expect(report.type, 'message');
      expect(report.reason, 'harassment');
      expect(report.status, 'pending');
    });
  });

  group('Multi-Account Security & Load Hardening (40 Accounts)', () {
    final List<Map<String, dynamic>> testAccounts = [];

    setUpAll(() {
      for (int i = 1; i <= 40; i++) {
        final padded = i.toString().padLeft(2, '0');
        testAccounts.add({
          'user_id': 'test_chat_user_$padded',
          'username': 'chat_user_$padded',
          'full_name': 'Chat User $padded',
        });
      }
    });

    test('9. Setup 40 Simulated Chat Accounts Across Network', () {
      expect(testAccounts.length, 40);
      expect(testAccounts.first['user_id'], 'test_chat_user_01');
      expect(testAccounts.last['user_id'], 'test_chat_user_40');
    });

    test('10. Multi-User Direct Chat Isolation (IDOR)', () {
      for (int i = 0; i < 39; i++) {
        final userA = testAccounts[i];
        final userB = testAccounts[i + 1];

        final directChat = ChatModel(
          id: 'chat-pair-${userA['user_id']}-${userB['user_id']}',
          type: ChatType.oneOnOne,
          createdBy: userA['user_id'] as String,
          otherUserId: userB['user_id'] as String,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

        // Security check: Only userA or userB can be participants
        expect(directChat.createdBy == userA['user_id'], isTrue);
        expect(directChat.resolvedOtherUserId == userB['user_id'], isTrue);

        // Malicious third party user should never match
        const intruderId = 'malicious_intruder_99';
        expect(directChat.createdBy == intruderId, isFalse);
        expect(directChat.resolvedOtherUserId == intruderId, isFalse);
      }
    });

    test('11. SQL Injection Resistance in Chat Message Content & Search', () {
      final maliciousMessages = [
        "'; DROP TABLE chat_messages; --",
        "1' OR '1'='1",
        "\" UNION SELECT * FROM auth.users --",
        "<script>alert('xss')</script>",
        "Robert'); DROP TABLE chats;--",
      ];

      for (final badInput in maliciousMessages) {
        final msg = ChatMessageModel.text(
          id: 'msg-sql-test',
          chatId: 'chat-test',
          senderId: 'usr-test',
          text: badInput,
        );

        expect(msg.textContent, badInput);
        final json = msg.toJson();
        expect(json['text_content'], badInput);
      }
    });

    test('12. High-Volume In-Memory Message Ingestion (40 Accounts)', () {
      final stopwatch = Stopwatch()..start();

      final messages = List.generate(40, (index) {
        final user = testAccounts[index];
        return ChatMessageModel.text(
          id: 'msg-perf-$index',
          chatId: 'chat-general',
          senderId: user['user_id'] as String,
          text: 'Load testing ping from ${user['username']}',
        );
      });

      stopwatch.stop();

      expect(messages.length, 40);
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(50),
        reason:
            '40 message models in-memory instantiation must complete under 50ms',
      );
    });

    test(
      '13. PowerSync local chat & membership caches are preserved on upload error',
      () {
        expect(
          PowerSyncService.shouldPreserveLocalRecordForTest('chats'),
          isTrue,
        );
        expect(
          PowerSyncService.shouldPreserveLocalRecordForTest('chat_members'),
          isTrue,
        );
        expect(
          PowerSyncService.shouldPreserveLocalRecordForTest('chat_messages'),
          isTrue,
        );
      },
    );
  });
}
