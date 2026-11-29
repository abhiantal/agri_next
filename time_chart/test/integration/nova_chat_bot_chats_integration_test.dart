import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/features/chats/model/chat_invite_model.dart';
import 'package:time_chart/features/chats/model/chat_member_model.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/model/community_report_model.dart';
import 'package:time_chart/features/chats/utils/chat_text_utils.dart';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';

/// Deterministic offline in-memory backend simulator enforcing the hardened
/// chat & Nova AI contracts without touching live Supabase.
class _InMemoryChatBackend {
  final Map<String, ChatModel> _chats = {};
  final Map<String, Map<String, ChatMemberModel>> _members = {};
  final Map<String, List<ChatMessageModel>> _messages = {};
  final Map<String, ChatInviteModel> _invites = {};
  final Map<String, Map<String, ReportedItem>> _reportsByUser = {};
  final Map<String, List<AiChatMessage>> _aiSessions = {};
  final Map<String, String> _directChatPairs = {};

  String _pairKey(String a, String b) {
    final sorted = [a, b]..sort();
    return '${sorted[0]}::${sorted[1]}';
  }

  ChatModel getOrCreateDirectChat(String callerId, String otherUserId) {
    final key = _pairKey(callerId, otherUserId);
    final existingId = _directChatPairs[key];
    if (existingId != null && _chats.containsKey(existingId)) {
      return _chats[existingId]!;
    }
    final now = DateTime.now();
    final id = 'dm_${_chats.length + 1}';
    final chat = ChatModel(
      id: id,
      type: ChatType.oneOnOne,
      createdBy: callerId,
      createdAt: now,
      updatedAt: now,
      otherUserId: otherUserId,
    );
    _chats[id] = chat;
    _directChatPairs[key] = id;
    _members[id] = {
      callerId: ChatMemberModel(
        id: 'm_${id}_$callerId',
        chatId: id,
        userId: callerId,
        joinedAt: now,
      ),
      otherUserId: ChatMemberModel(
        id: 'm_${id}_$otherUserId',
        chatId: id,
        userId: otherUserId,
        joinedAt: now,
      ),
    };
    _messages[id] = [];
    return chat;
  }

  ChatModel createGroupOrCommunity({
    required String callerId,
    required ChatType type,
    required String name,
    required List<String> initialMembers,
    ChatPermission whoCanSend = ChatPermission.all,
    Map<String, dynamic> metadata = const {},
  }) {
    final now = DateTime.now();
    final id = '${type.name}_${_chats.length + 1}';
    final chat = ChatModel(
      id: id,
      type: type,
      name: name,
      whoCanSend: whoCanSend,
      metadata: metadata,
      createdBy: callerId,
      createdAt: now,
      updatedAt: now,
      totalMembers: initialMembers.toSet().length + 1,
    );
    _chats[id] = chat;
    final map = <String, ChatMemberModel>{
      callerId: ChatMemberModel(
        id: 'm_${id}_$callerId',
        chatId: id,
        userId: callerId,
        role: ChatMemberRole.owner,
        joinedAt: now,
      ),
    };
    for (final uid in initialMembers.toSet()) {
      if (uid == callerId) continue;
      map[uid] = ChatMemberModel(
        id: 'm_${id}_$uid',
        chatId: id,
        userId: uid,
        role: ChatMemberRole.member,
        joinedAt: now,
      );
    }
    _members[id] = map;
    _messages[id] = [];
    return chat;
  }

  ChatInviteModel createInvite({
    required String callerId,
    required String chatId,
    required String code,
    ChatInviteType type = ChatInviteType.oneTime,
    int? maxUses = 1,
  }) {
    final caller = _members[chatId]?[callerId];
    if (caller == null || !caller.isAdmin) {
      throw StateError('Only admins can create invites');
    }
    final invite = ChatInviteModel(
      id: 'inv_${_invites.length + 1}',
      chatId: chatId,
      code: code,
      type: type,
      maxUses: maxUses,
      createdAt: DateTime.now(),
      createdBy: callerId,
    );
    _invites[code] = invite;
    return invite;
  }

  bool joinViaInvite({required String callerId, required String code}) {
    final invite = _invites[code];
    if (invite == null || !invite.isValid) return false;
    final member = _members[invite.chatId]?[callerId];
    if (member != null && member.isBlocked) return false;
    _members[invite.chatId]?[callerId] = ChatMemberModel(
      id: 'm_${invite.chatId}_$callerId',
      chatId: invite.chatId,
      userId: callerId,
      joinedAt: DateTime.now(),
      invitedBy: invite.createdBy,
    );
    _invites[code] = invite.copyWith(usedCount: invite.usedCount + 1);
    return true;
  }

  ChatMessageModel sendMessage({
    required String callerId,
    required String chatId,
    required String rawText,
  }) {
    final member = _members[chatId]?[callerId];
    final chat = _chats[chatId];
    if (member == null ||
        !member.isActive ||
        member.isBlocked ||
        chat == null) {
      throw StateError('Not an active member');
    }
    if (!chat.canUserSend(callerId, member.role.name)) {
      throw StateError('Insufficient send permission');
    }
    final mentioned = ChatTextUtils.extractMentions(rawText);
    final now = DateTime.now();
    final msg = ChatMessageModel(
      id: 'msg_${chatId}_${_messages[chatId]!.length + 1}',
      chatId: chatId,
      senderId: callerId,
      textContent: rawText,
      mentionedUserIds: MentionedUsers(userIds: mentioned),
      sentAt: now,
      createdAt: now,
      updatedAt: now,
    );
    _messages[chatId]!.add(msg);
    _members[chatId]!.updateAll((uid, m) {
      if (uid == callerId) return m;
      return m.copyWith(unreadCount: m.unreadCount + 1);
    });
    return msg;
  }

  void markRead(String callerId, String chatId) {
    final m = _members[chatId]?[callerId];
    if (m != null) {
      _members[chatId]![callerId] = m.copyWith(
        unreadCount: 0,
        unreadMentions: 0,
      );
    }
  }

  void submitReport({required String callerId, required ReportedItem report}) {
    _reportsByUser.putIfAbsent(callerId, () => {});
    _reportsByUser[callerId]![report.id] = report;
  }

  List<ReportedItem> reportsForUser(String callerId) =>
      _reportsByUser[callerId]?.values.toList() ?? [];

  void appendAiTurn(String sessionId, AiChatMessage msg) {
    _aiSessions.putIfAbsent(sessionId, () => []).add(msg);
  }

  List<AiChatMessage> getAiHistory(String sessionId) =>
      List.unmodifiable(_aiSessions[sessionId] ?? []);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Chats & Nova AI Offline Integration Tests', () {
    test(
      'Direct 1:1 chat idempotency, messaging, mentions, and read counts',
      () {
        final backend = _InMemoryChatBackend();
        final dm1 = backend.getOrCreateDirectChat('u_alice', 'u_bob');
        final dm2 = backend.getOrCreateDirectChat('u_bob', 'u_alice');
        expect(dm2.id, dm1.id);

        final sent = backend.sendMessage(
          callerId: 'u_alice',
          chatId: dm1.id,
          rawText: 'Hey @[Bob](u_bob), check the sprint board!',
        );
        expect(sent.mentionedUserIds.userIds, ['u_bob']);
        expect(backend._members[dm1.id]!['u_bob']!.unreadCount, 1);

        backend.markRead('u_bob', dm1.id);
        expect(backend._members[dm1.id]!['u_bob']!.unreadCount, 0);
      },
    );

    test(
      'Group creation persists permissions and enforces admin-only send',
      () {
        final backend = _InMemoryChatBackend();
        final group = backend.createGroupOrCommunity(
          callerId: 'u_owner',
          type: ChatType.group,
          name: 'Announcements',
          initialMembers: ['u_member'],
          whoCanSend: ChatPermission.admins,
          metadata: {'allow_reactions': true, 'allow_replies': false},
        );

        expect(group.metadata['allow_reactions'], isTrue);
        expect(
          () => backend.sendMessage(
            callerId: 'u_member',
            chatId: group.id,
            rawText: 'Can I speak here?',
          ),
          throwsStateError,
        );
        expect(
          () => backend.sendMessage(
            callerId: 'u_owner',
            chatId: group.id,
            rawText: 'Welcome everyone!',
          ),
          returnsNormally,
        );
      },
    );

    test('Invite link single-use consumption & per-user report isolation', () {
      final backend = _InMemoryChatBackend();
      final community = backend.createGroupOrCommunity(
        callerId: 'u_owner',
        type: ChatType.community,
        name: 'Flutter Builders',
        initialMembers: [],
      );

      final invite = backend.createInvite(
        callerId: 'u_owner',
        chatId: community.id,
        code: 'ONCE123',
        type: ChatInviteType.oneTime,
        maxUses: 1,
      );
      expect(invite.isValid, isTrue);

      expect(
        backend.joinViaInvite(callerId: 'u_alice', code: 'ONCE123'),
        isTrue,
      );
      expect(
        backend.joinViaInvite(callerId: 'u_bob', code: 'ONCE123'),
        isFalse,
      );

      backend.submitReport(
        callerId: 'u_alice',
        report: ReportedItem(
          id: 'r1',
          type: 'message',
          chatId: community.id,
          content: 'Abusive text',
          reporterId: 'u_alice',
          reporterName: 'Alice',
          reportedId: 'u_spammer',
          reason: 'Harassment',
          timestamp: DateTime.now(),
          status: 'pending',
          severity: 'high',
        ),
      );

      expect(backend.reportsForUser('u_alice'), hasLength(1));
      expect(backend.reportsForUser('u_bob'), isEmpty);
    });

    test(
      'Nova AI session persistence preserves reply context and feedback',
      () {
        final backend = _InMemoryChatBackend();
        final now = DateTime.now();
        final q = AiChatMessage(
          id: 'm1',
          text: 'Summarize my schedule',
          isUser: true,
          timestamp: now,
        );
        final a = AiChatMessage(
          id: 'm2',
          text: 'You have 2 deep-work blocks today.',
          isUser: false,
          timestamp: now.add(const Duration(seconds: 2)),
          provider: 'nova-online',
          fromMemPalace: true,
        ).copyWith(isLiked: true);

        backend.appendAiTurn('sess-1', q);
        backend.appendAiTurn('sess-1', a);

        final followUp = AiChatMessage.fromMap(
          AiChatMessage(
            id: 'm3',
            text: 'Move block 2 to 4 PM',
            isUser: true,
            timestamp: now.add(const Duration(seconds: 10)),
            replyToText: a.text,
          ).toMap(),
        );
        backend.appendAiTurn('sess-1', followUp);

        final history = backend.getAiHistory('sess-1');
        expect(history, hasLength(3));
        expect(history[1].isLiked, isTrue);
        expect(history[2].replyToText, a.text);
      },
    );
  });
}
