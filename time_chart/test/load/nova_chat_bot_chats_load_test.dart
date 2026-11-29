import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/chats/model/chat_invite_model.dart';
import 'package:time_chart/features/chats/model/chat_member_model.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/utils/chat_text_utils.dart';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';

class _LoadClusterHarness {
  final Map<String, ChatModel> chats = {};
  final Map<String, Map<String, ChatMemberModel>> members = {};
  final Map<String, List<ChatMessageModel>> messages = {};
  final Map<String, ChatInviteModel> invites = {};
  final Map<String, List<AiChatMessage>> aiSessions = {};
  final Map<String, int> communityCounts = {};
  int blockedSecurityActions = 0;
  int rejectedExpiredOrFullInvites = 0;

  void provisionUser(String userId) {
    communityCounts[userId] = 0;
    aiSessions[userId] = [];
  }

  ChatModel? createCommunity({
    required String creatorId,
    required String id,
    required String name,
    int maxAllowed = 10,
  }) {
    final current = communityCounts[creatorId] ?? 0;
    if (current >= maxAllowed) {
      blockedSecurityActions++;
      return null;
    }
    final now = DateTime.now();
    final chat = ChatModel(
      id: id,
      type: ChatType.community,
      name: name,
      visibility: ChatVisibility.public,
      createdBy: creatorId,
      createdAt: now,
      updatedAt: now,
      totalMembers: 1,
    );
    chats[id] = chat;
    members[id] = {
      creatorId: ChatMemberModel(
        id: 'm_${id}_$creatorId',
        chatId: id,
        userId: creatorId,
        role: ChatMemberRole.owner,
        joinedAt: now,
      ),
    };
    messages[id] = [];
    communityCounts[creatorId] = current + 1;
    return chat;
  }

  void createInvite({
    required String creatorId,
    required String chatId,
    required String code,
    required int maxUses,
  }) {
    invites[code] = ChatInviteModel(
      id: 'inv_$code',
      chatId: chatId,
      code: code,
      type: ChatInviteType.multiUse,
      maxUses: maxUses,
      createdAt: DateTime.now(),
      createdBy: creatorId,
    );
  }

  bool tryJoinWithInvite(String userId, String code) {
    final inv = invites[code];
    if (inv == null || !inv.isValid) {
      rejectedExpiredOrFullInvites++;
      return false;
    }
    final chatMembers = members[inv.chatId];
    if (chatMembers == null) return false;
    final existing = chatMembers[userId];
    if (existing != null && existing.isBlocked) {
      blockedSecurityActions++;
      return false;
    }
    chatMembers[userId] = ChatMemberModel(
      id: 'm_${inv.chatId}_$userId',
      chatId: inv.chatId,
      userId: userId,
      role: ChatMemberRole.member,
      joinedAt: DateTime.now(),
      invitedBy: inv.createdBy,
    );
    invites[code] = inv.copyWith(usedCount: inv.usedCount + 1);
    return true;
  }

  bool sendMessage(String senderId, String chatId, String text) {
    final m = members[chatId]?[senderId];
    if (m == null || !m.isActive || m.isBlocked) {
      blockedSecurityActions++;
      return false;
    }
    final mentioned = ChatTextUtils.extractMentions(text);
    final now = DateTime.now();
    messages[chatId]!.add(
      ChatMessageModel(
        id: 'msg_${chatId}_${messages[chatId]!.length + 1}',
        chatId: chatId,
        senderId: senderId,
        textContent: text,
        mentionedUserIds: MentionedUsers(userIds: mentioned),
        sentAt: now,
        createdAt: now,
        updatedAt: now,
      ),
    );
    return true;
  }

  bool attemptUnauthorizedRolePromotion(String actorId, String chatId) {
    final actor = members[chatId]?[actorId];
    if (actor == null || !actor.isAdmin) {
      blockedSecurityActions++;
      return false;
    }
    return true;
  }

  void runAiTurn(String userId, int turnIndex) {
    final now = DateTime.now();
    final msg = AiChatMessage.fromMap(
      AiChatMessage(
        id: 'ai_${userId}_$turnIndex',
        text: 'Plan task #$turnIndex for $userId',
        isUser: turnIndex.isEven,
        timestamp: now,
        fromMemPalace: turnIndex % 3 == 0,
      ).toMap(),
    );
    aiSessions[userId]!.add(msg);
  }
}

void main() {
  test(
    '40 simulated accounts load, invite contention, security & AI stress test',
    () {
      final harness = _LoadClusterHarness();
      final users = List<String>.generate(
        40,
        (i) => 'test_user_${(i + 1).toString().padLeft(2, '0')}',
      );
      for (final u in users) {
        harness.provisionUser(u);
      }

      final opLatenciesUs = <int>[];
      final sw = Stopwatch();

      // 1. Provision communities & verify billing cap (max 10 per user)
      final hubCommunity = harness.createCommunity(
        creatorId: users.first,
        id: 'comm_hub',
        name: 'Global Focus Hub',
      )!;
      for (var i = 1; i <= 12; i++) {
        sw
          ..reset()
          ..start();
        harness.createCommunity(
          creatorId: users.first,
          id: 'comm_cap_$i',
          name: 'Channel $i',
        );
        sw.stop();
        opLatenciesUs.add(sw.elapsedMicroseconds);
      }
      expect(harness.communityCounts[users.first], 10);

      // 2. Invite contention: 40 accounts compete for a 5-use invite
      harness.createInvite(
        creatorId: users.first,
        chatId: hubCommunity.id,
        code: 'CAP5',
        maxUses: 5,
      );
      int joinedCount = 0;
      for (final u in users.skip(1)) {
        sw
          ..reset()
          ..start();
        if (harness.tryJoinWithInvite(u, 'CAP5')) {
          joinedCount++;
        }
        sw.stop();
        opLatenciesUs.add(sw.elapsedMicroseconds);
      }
      expect(joinedCount, 5);
      expect(harness.rejectedExpiredOrFullInvites, 34);

      // 3. Provision remaining members cleanly & send 40 * 25 = 1,000 messages
      harness.createInvite(
        creatorId: users.first,
        chatId: hubCommunity.id,
        code: 'OPEN40',
        maxUses: 40,
      );
      for (final u in users.skip(1)) {
        harness.tryJoinWithInvite(u, 'OPEN40');
      }

      int sentMessages = 0;
      for (final u in users) {
        for (var m = 0; m < 25; m++) {
          sw
            ..reset()
            ..start();
          final ok = harness.sendMessage(
            u,
            hubCommunity.id,
            'Update #$m from $u @[Owner](${users.first})',
          );
          sw.stop();
          opLatenciesUs.add(sw.elapsedMicroseconds);
          if (ok) sentMessages++;
        }
      }
      expect(sentMessages, 1000);

      // 4. Adversarial probes across all non-owner accounts
      for (final attacker in users.skip(1)) {
        sw
          ..reset()
          ..start();
        final promoted = harness.attemptUnauthorizedRolePromotion(
          attacker,
          hubCommunity.id,
        );
        final nonMemberSend = harness.sendMessage(
          attacker,
          'comm_nonexistent',
          'Spoofed',
        );
        sw.stop();
        opLatenciesUs.add(sw.elapsedMicroseconds);
        expect(promoted, isFalse);
        expect(nonMemberSend, isFalse);
      }

      // 5. Nova AI conversation turns across all 40 accounts (40 * 10 = 400 turns)
      for (final u in users) {
        for (var t = 0; t < 10; t++) {
          sw
            ..reset()
            ..start();
          harness.runAiTurn(u, t);
          sw.stop();
          opLatenciesUs.add(sw.elapsedMicroseconds);
        }
      }

      opLatenciesUs.sort();
      final totalOps = opLatenciesUs.length;
      final avgUs =
          opLatenciesUs.reduce((a, b) => a + b) / math.max(1, totalOps);
      final p95Index = ((totalOps * 0.95).ceil() - 1).clamp(0, totalOps - 1);
      final p95Us = opLatenciesUs[p95Index];
      final maxUs = opLatenciesUs.last;

      debugPrint(
        'Load metrics (40 accounts, $totalOps ops): '
        'avg=${(avgUs / 1000).toStringAsFixed(3)}ms, '
        'p95=${(p95Us / 1000).toStringAsFixed(3)}ms, '
        'max=${(maxUs / 1000).toStringAsFixed(3)}ms, '
        'blockedSecurity=${harness.blockedSecurityActions}',
      );

      expect(harness.blockedSecurityActions, greaterThan(40));
      expect(avgUs, lessThan(5000)); // < 5ms avg
      expect(p95Us, lessThan(20000)); // < 20ms p95
      expect(maxUs, lessThan(100000)); // < 100ms max
    },
  );
}
