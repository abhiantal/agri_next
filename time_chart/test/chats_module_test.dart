// ============================================================
// FILE: test/chats_module_test.dart
// PURPOSE: Full Test Suite for Chats & Secret Vault Module
// INCLUDES: Unit Tests, Model Serialization, Mention Parsing,
//           Filter Logic, and UI Widget Tests.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/chats/model/chat_attachment_model.dart';
import 'package:time_chart/features/chats/model/chat_member_model.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/model/community_report_model.dart';
import 'package:time_chart/features/chats/utils/chat_text_utils.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ============================================================
  // 1. CHAT MESSAGE MODEL & SERIALIZATION TESTS
  // ============================================================
  group('ChatMessageModel Tests', () {
    test('ChatMessageModel serialization and copyWith round-trip', () {
      final now = DateTime.now();
      final original = ChatMessageModel(
        id: 'msg_test_001',
        chatId: 'chat_test_abc',
        senderId: 'user_sender_123',
        type: ChatMessageType.text,
        textContent: 'Hello, this is a secure chat test message.',
        metadata: {'tag': 'priority', 'client_id': 'mobile_app'},
        sentAt: now,
        createdAt: now,
        updatedAt: now,
        status: MessageStatus.sent,
        isPinned: false,
        isEdited: false,
        isDeleted: false,
      );

      final map = original.toJson();
      expect(map['id'], equals('msg_test_001'));
      expect(map['chat_id'], equals('chat_test_abc'));
      expect(map['sender_id'], equals('user_sender_123'));
      expect(
        map['text_content'],
        equals('Hello, this is a secure chat test message.'),
      );
      expect(map['type'], equals('text'));

      final restored = ChatMessageModel.fromJson(map);
      expect(restored.id, equals(original.id));
      expect(restored.textContent, equals(original.textContent));
      expect(restored.type, equals(ChatMessageType.text));

      // Test copyWith
      final updated = original.copyWith(
        textContent: 'Updated message text',
        isPinned: true,
        status: MessageStatus.delivered,
      );
      expect(updated.id, equals('msg_test_001'));
      expect(updated.textContent, equals('Updated message text'));
      expect(updated.isPinned, isTrue);
      expect(updated.status, equals(MessageStatus.delivered));
    });

    test('MessageReactions correctly counts user reactions and states', () {
      final reactionsMap = {
        '👍': ['user_1', 'user_2', 'user_3'],
        '❤️': ['user_1', 'user_4'],
      };

      final reactions = MessageReactions.fromJson(
        reactionsMap,
        userId: 'user_1',
      );
      expect(reactions.isEmpty, isFalse);
      expect(reactions.counts['👍'], equals(3));
      expect(reactions.counts['❤️'], equals(2));
      expect(reactions.hasMyReaction, isTrue);
      expect(reactions.hasUserReacted('👍', 'user_1'), isTrue);
      expect(reactions.hasUserReacted('👍', 'user_99'), isFalse);
    });

    test('MentionedUsers parses list and handles empty values safely', () {
      final mentions = MentionedUsers.fromJson(['user_alice', 'user_bob']);
      expect(mentions.isEmpty, isFalse);
      expect(mentions.length, equals(2));
      expect(mentions.userIds.contains('user_alice'), isTrue);

      final emptyMentions = MentionedUsers.fromJson(null);
      expect(emptyMentions.isEmpty, isTrue);
    });
  });

  // ============================================================
  // 2. CHAT MODEL TESTS
  // ============================================================
  group('ChatModel Tests', () {
    test('ChatType parses standard and variant strings correctly', () {
      expect(ChatType.fromString('one_on_one'), equals(ChatType.oneOnOne));
      expect(ChatType.fromString('group'), equals(ChatType.group));
      expect(
        ChatType.fromString('community_channel'),
        equals(ChatType.community),
      );
      expect(ChatType.fromString('community'), equals(ChatType.community));
      expect(ChatType.fromString('broadcast'), equals(ChatType.broadcast));
      expect(ChatType.fromString('unknown_val'), equals(ChatType.oneOnOne));
    });

    test('ChatModel serialization round-trip', () {
      final now = DateTime.now();
      final chat = ChatModel(
        id: 'chat_group_99',
        type: ChatType.group,
        name: 'Design Team Alpha',
        description: 'Coordination for design sprints',
        visibility: ChatVisibility.private,
        whoCanSend: ChatPermission.all,
        whoCanAddMembers: ChatPermission.admins,
        createdBy: 'user_admin_001',
        createdAt: now,
        updatedAt: now,
        totalMembers: 8,
        unreadCount: 3,
        isPinned: true,
        isMuted: false,
        isArchived: false,
      );

      final map = chat.toJson();
      expect(map['id'], equals('chat_group_99'));
      expect(map['name'], equals('Design Team Alpha'));
      expect(map['total_members'], equals(8));

      final restored = ChatModel.fromJson(map);
      expect(restored.id, equals(chat.id));
      expect(restored.name, equals(chat.name));
      expect(restored.type, equals(ChatType.group));
      expect(restored.totalMembers, equals(8));
    });
  });

  // ============================================================
  // 3. CHAT MEMBER MODEL TESTS
  // ============================================================
  group('ChatMemberModel Tests', () {
    test('ChatMemberModel role and permission helpers', () {
      final now = DateTime.now();
      final member = ChatMemberModel(
        id: 'member_01',
        chatId: 'chat_100',
        userId: 'user_456',
        role: ChatMemberRole.admin,
        isPinned: false,
        isMuted: false,
        isArchived: false,
        isBlocked: false,
        isActive: true,
        joinedAt: now,
      );

      expect(member.isAdmin, isTrue);
      expect(member.isOwner, isFalse);
      expect(member.canAddMembers, isTrue);
      expect(member.canRemoveMembers, isTrue);
    });
  });

  // ============================================================
  // 4. ATTACHMENT & REPORT MODELS TESTS
  // ============================================================
  group('ChatAttachmentModel and ReportedItem Tests', () {
    test('ChatAttachmentModel serialization', () {
      final now = DateTime.now();
      final attachment = ChatMessageAttachmentModel(
        id: 'att_001',
        messageId: 'msg_001',
        chatId: 'chat_001',
        type: AttachmentType.image,
        url: 'https://storage.supabase.co/v1/att_001.png',
        fileName: 'screenshot.png',
        fileSize: 1048576,
        mimeType: 'image/png',
        createdAt: now,
      );

      final map = attachment.toJson();
      expect(map['id'], equals('att_001'));
      expect(map['file_name'], equals('screenshot.png'));
      expect(map['file_size'], equals(1048576));

      final restored = ChatMessageAttachmentModel.fromJson(map);
      expect(restored.fileName, equals('screenshot.png'));
      expect(restored.type, equals(AttachmentType.image));
    });

    test('ReportedItem handles report reasons and status', () {
      final now = DateTime.now();
      final report = ReportedItem(
        id: 'rep_101',
        type: 'message',
        chatId: 'chat_group_1',
        content: 'Reported spam message content',
        reporterId: 'user_rep_1',
        reporterName: 'Reporter Alice',
        reportedId: 'user_offender_1',
        reportedName: 'Offender Bob',
        reportedContent: 'Spam content advertisement',
        reason: 'spam',
        severity: 'high',
        status: 'pending',
        timestamp: now,
      );

      final map = report.toMap();
      expect(map['id'], equals('rep_101'));
      expect(map['status'], equals('pending'));

      final restored = ReportedItem.fromMap(map);
      expect(restored.id, equals('rep_101'));
      expect(restored.status, equals('pending'));
    });
  });

  // ============================================================
  // 5. CHAT TEXT UTILS TESTS
  // ============================================================
  group('ChatTextUtils Tests', () {
    test('hasUrl identifies web links accurately', () {
      expect(
        ChatTextUtils.hasUrl('Check this out: https://google.com'),
        isTrue,
      );
      expect(
        ChatTextUtils.hasUrl('Visit http://sub.example.org/path?q=1'),
        isTrue,
      );
      expect(ChatTextUtils.hasUrl('Just plain text without urls'), isFalse);
    });

    test('extractMentions extracts user mention tags', () {
      const text =
          'Hey @[alex](u_alex) and @[sarah](u_sarah), please check the roadmap!';
      final mentions = ChatTextUtils.extractMentions(text);
      expect(mentions.length, equals(2));
      expect(mentions.contains('u_alex'), isTrue);
      expect(mentions.contains('u_sarah'), isTrue);
    });
  });

  // ============================================================
  // 6. UI WIDGET TESTS (UserAvatar)
  // ============================================================
  group('UserAvatar Widget Tests', () {
    testWidgets('renders fallback initials when imageUrl is null', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: UserAvatar(name: 'John Doe', size: 48)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('JD'), findsOneWidget);
    });

    testWidgets('handles group icon fallback when isGroup is true', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: UserAvatar(isGroup: true, size: 48)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.group_rounded), findsOneWidget);
    });
  });
}
