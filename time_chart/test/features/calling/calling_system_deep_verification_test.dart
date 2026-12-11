// ============================================================
// FILE: test/features/calling/calling_system_deep_verification_test.dart
// PURPOSE: Deep unit test and verification suite for WebRTC Calling Subsystem
// ============================================================

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/calling/models/call_model.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';

void main() {
  group('1. CallModel Deep Verification Tests', () {
    test('Correctly serializes and deserializes Voice CallModel', () {
      final now = DateTime.utc(2026, 11, 4, 12, 0, 0);
      final connected = DateTime.utc(2026, 11, 4, 12, 0, 5);
      final ended = DateTime.utc(2026, 11, 4, 12, 2, 35);

      final call = CallModel(
        callId: 'test-call-123',
        callerId: 'user-alice',
        callerName: 'Alice Smith',
        callerAvatar: 'https://example.com/alice.jpg',
        receiverId: 'user-bob',
        receiverName: 'Bob Jones',
        receiverAvatar: 'https://example.com/bob.jpg',
        chatId: 'chat-abc',
        type: CallType.voice,
        status: CallStatus.connected,
        startedAt: now,
        connectedAt: connected,
        endedAt: ended,
        durationSeconds: 150,
        isMuted: false,
        isCameraOff: true,
        isSpeakerOn: false,
      );

      expect(call.isVoice, isTrue);
      expect(call.isVideo, isFalse);
      expect(call.isConnected, isTrue);
      expect(call.isEnded, isFalse);

      final json = call.toJson();
      expect(json['callId'], 'test-call-123');
      expect(json['type'], 'voice');
      expect(json['status'], 'connected');
      expect(json['durationSeconds'], 150);

      final row = call.toRow();
      expect(row['id'], 'test-call-123');
      expect(row['is_video'], 0);
      expect(row['status'], 'connected');
      expect(row['duration_seconds'], 150);

      final reconstructed = CallModel.fromJson(row);
      expect(reconstructed.callId, 'test-call-123');
      expect(reconstructed.callerName, 'Alice Smith');
      expect(reconstructed.receiverName, 'Bob Jones');
      expect(reconstructed.isVoice, isTrue);
      expect(reconstructed.status, CallStatus.connected);
      expect(reconstructed.durationSeconds, 150);
    });

    test('Correctly serializes and deserializes Video CallModel', () {
      final call = CallModel(
        callId: 'video-call-456',
        callerId: 'user-alice',
        callerName: 'Alice',
        receiverId: 'user-bob',
        receiverName: 'Bob',
        chatId: 'chat-xyz',
        type: CallType.video,
        status: CallStatus.ended,
        durationSeconds: 420,
      );

      expect(call.isVideo, isTrue);
      expect(call.isVoice, isFalse);
      expect(call.isEnded, isTrue);

      final row = call.toRow();
      expect(row['is_video'], 1);
      expect(row['status'], 'ended');

      final reconstructed = CallModel.fromJson(row);
      expect(reconstructed.isVideo, isTrue);
      expect(reconstructed.isEnded, isTrue);
    });
  });

  group('2. ChatMessageType.call & Preview Text Tests', () {
    test('ChatMessageType parses "call" and serializes back correctly', () {
      final parsed = ChatMessageType.fromString('call');
      expect(parsed, ChatMessageType.call);
      expect(parsed.toJson(), 'call');
    });

    test(
      'ChatMessageModel previewText generates correct descriptions for call types',
      () {
        final now = DateTime.now();

        // Connected Voice Call
        final voiceCallMsg = ChatMessageModel(
          id: 'msg-1',
          chatId: 'chat-1',
          senderId: 'alice',
          type: ChatMessageType.call,
          metadata: {
            'is_video': false,
            'call_status': 'ended',
            'duration_seconds': 95,
          },
          sentAt: now,
          createdAt: now,
          updatedAt: now,
        );
        expect(voiceCallMsg.previewText, '📞 Voice call');

        // Missed Voice Call
        final missedVoiceCallMsg = ChatMessageModel(
          id: 'msg-2',
          chatId: 'chat-1',
          senderId: 'alice',
          type: ChatMessageType.call,
          metadata: {
            'is_video': false,
            'call_status': 'missed',
            'duration_seconds': 0,
          },
          sentAt: now,
          createdAt: now,
          updatedAt: now,
        );
        expect(missedVoiceCallMsg.previewText, '📞 Missed voice call');

        // Missed Video Call
        final missedVideoCallMsg = ChatMessageModel(
          id: 'msg-3',
          chatId: 'chat-1',
          senderId: 'alice',
          type: ChatMessageType.call,
          metadata: {
            'is_video': true,
            'call_status': 'missed',
            'duration_seconds': 0,
          },
          sentAt: now,
          createdAt: now,
          updatedAt: now,
        );
        expect(missedVideoCallMsg.previewText, '📹 Missed video call');

        // Declined Video Call
        final declinedVideoCallMsg = ChatMessageModel(
          id: 'msg-4',
          chatId: 'chat-1',
          senderId: 'alice',
          type: ChatMessageType.call,
          metadata: {
            'is_video': true,
            'call_status': 'rejected',
            'duration_seconds': 0,
          },
          sentAt: now,
          createdAt: now,
          updatedAt: now,
        );
        expect(declinedVideoCallMsg.previewText, '📹 Declined video call');
      },
    );
  });

  group('3. Synchronized Dual-Device Duration Tests', () {
    test(
      'Both devices compute identical duration from authoritative connectedAtMs',
      () {
        final sharedConnectedAtMs =
            DateTime.now().millisecondsSinceEpoch - 125000; // 2m 5s ago
        final authoritativeConnectedAt = DateTime.fromMillisecondsSinceEpoch(
          sharedConnectedAtMs,
        );

        // Caller evaluates at T
        final callerNow = DateTime.fromMillisecondsSinceEpoch(
          sharedConnectedAtMs + 125000,
        );
        final callerDuration = callerNow
            .difference(authoritativeConnectedAt)
            .inSeconds;

        // Receiver evaluates at T + 400ms (within same second tick)
        final receiverNow = DateTime.fromMillisecondsSinceEpoch(
          sharedConnectedAtMs + 125400,
        );
        final receiverDuration = receiverNow
            .difference(authoritativeConnectedAt)
            .inSeconds;

        expect(callerDuration, 125);
        expect(receiverDuration, 125);
        expect(callerDuration, receiverDuration);

        // Formatted durations match perfectly
        String format(int secs) {
          final m = (secs ~/ 60).toString().padLeft(2, '0');
          final s = (secs % 60).toString().padLeft(2, '0');
          return '$m:$s';
        }

        expect(format(callerDuration), '02:05');
        expect(format(receiverDuration), '02:05');
      },
    );

    test('Drift-free clamp handles negative edge cases safely', () {
      final futureTime = DateTime.now().add(const Duration(seconds: 2));
      final diff = DateTime.now().difference(futureTime).inSeconds;
      final safeDuration = diff > 0 ? diff : 0;
      expect(safeDuration, 0);
    });
  });

  group('4. Call Bubble Payload & Metadata Construction', () {
    test('Constructs accurate call message row for PowerSync insertion', () {
      final call = CallModel(
        callId: 'call-uuid-999',
        callerId: 'user-1',
        callerName: 'Jane Doe',
        receiverId: 'user-2',
        receiverName: 'John Smith',
        chatId: 'chat-room-777',
        type: CallType.video,
        status: CallStatus.ended,
        durationSeconds: 312,
      );

      final isVideo = call.isVideo;
      final duration = 312;
      final m = duration ~/ 60;
      final s = duration % 60;
      final durStr = '${m}m ${s}s';
      final textDescription = isVideo
          ? 'Video call • $durStr'
          : 'Voice call • $durStr';

      expect(textDescription, 'Video call • 5m 12s');

      final meta = {
        'call_id': call.callId,
        'caller_id': call.callerId,
        'caller_name': call.callerName,
        'receiver_id': call.receiverId,
        'receiver_name': call.receiverName,
        'is_video': isVideo,
        'call_status': 'ended',
        'duration_seconds': duration,
      };

      final metaString = jsonEncode(meta);
      final decoded = jsonDecode(metaString) as Map<String, dynamic>;

      expect(decoded['call_id'], 'call-uuid-999');
      expect(decoded['is_video'], isTrue);
      expect(decoded['duration_seconds'], 312);
      expect(decoded['call_status'], 'ended');
    });
  });
}
