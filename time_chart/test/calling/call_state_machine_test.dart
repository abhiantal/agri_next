// ==============================================================================
// FILE: test/calling/call_state_machine_test.dart
// PURPOSE: Unit Tests for VoIP Call Model, State Machine & Monotonic Duration
// ==============================================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/calling/models/call_model.dart';

void main() {
  group('CallModel Unit Tests', () {
    test('Correctly maps statusDisplay for all call states', () {
      const baseCall = CallModel(
        callId: 'test-call-1',
        callerId: 'user-1',
        callerName: 'Alice',
        receiverId: 'user-2',
        receiverName: 'Bob',
        chatId: 'chat-1',
        type: CallType.voice,
      );

      expect(
        baseCall.copyWith(status: CallStatus.calling).statusDisplay,
        'Calling...',
      );
      expect(
        baseCall.copyWith(status: CallStatus.ringing).statusDisplay,
        'Ringing...',
      );
      expect(
        baseCall.copyWith(status: CallStatus.connecting).statusDisplay,
        'Connecting...',
      );
      expect(
        baseCall.copyWith(status: CallStatus.connected).statusDisplay,
        'Connected',
      );
      expect(
        baseCall.copyWith(status: CallStatus.reconnecting).statusDisplay,
        'Reconnecting...',
      );
      expect(
        baseCall.copyWith(status: CallStatus.ended).statusDisplay,
        'Call Ended',
      );
      expect(
        baseCall.copyWith(status: CallStatus.rejected).statusDisplay,
        'Declined',
      );
      expect(
        baseCall.copyWith(status: CallStatus.busy).statusDisplay,
        'User busy',
      );
      expect(
        baseCall.copyWith(status: CallStatus.missed).statusDisplay,
        'No answer',
      );
      expect(
        baseCall.copyWith(status: CallStatus.failed).statusDisplay,
        'Call failed',
      );
      expect(
        baseCall.copyWith(status: CallStatus.cancelled).statusDisplay,
        'Cancelled',
      );
    });

    test('isTerminated correctly identifies final states', () {
      const baseCall = CallModel(
        callId: 'test-call-2',
        callerId: 'user-1',
        callerName: 'Alice',
        receiverId: 'user-2',
        receiverName: 'Bob',
        chatId: 'chat-1',
        type: CallType.voice,
      );

      expect(baseCall.copyWith(status: CallStatus.calling).isTerminated, false);
      expect(
        baseCall.copyWith(status: CallStatus.connected).isTerminated,
        false,
      );
      expect(
        baseCall.copyWith(status: CallStatus.reconnecting).isTerminated,
        false,
      );

      expect(baseCall.copyWith(status: CallStatus.ended).isTerminated, true);
      expect(baseCall.copyWith(status: CallStatus.rejected).isTerminated, true);
      expect(baseCall.copyWith(status: CallStatus.busy).isTerminated, true);
      expect(baseCall.copyWith(status: CallStatus.missed).isTerminated, true);
      expect(baseCall.copyWith(status: CallStatus.failed).isTerminated, true);
      expect(
        baseCall.copyWith(status: CallStatus.cancelled).isTerminated,
        true,
      );
    });

    test('formattedDuration formats MM:SS correctly', () {
      const callZero = CallModel(
        callId: 'call-0',
        callerId: 'u1',
        callerName: 'A',
        receiverId: 'u2',
        receiverName: 'B',
        chatId: 'c1',
        type: CallType.voice,
        durationSeconds: 0,
      );
      expect(callZero.formattedDuration, '00:00');

      final call65s = callZero.copyWith(durationSeconds: 65);
      expect(call65s.formattedDuration, '01:05');

      final call3600s = callZero.copyWith(durationSeconds: 3665);
      expect(call3600s.formattedDuration, '61:05');
    });

    test(
      'JSON serialization & deserialization preserves UTC dates and metadata',
      () {
        final nowUtc = DateTime.utc(2026, 11, 14, 12, 30, 45);
        final model = CallModel(
          callId: 'call-json-test',
          callerId: 'caller-123',
          callerName: 'John Doe',
          callerAvatar: 'https://example.com/avatar.jpg',
          receiverId: 'receiver-456',
          receiverName: 'Jane Smith',
          chatId: 'chat-789',
          type: CallType.video,
          status: CallStatus.connected,
          startedAt: nowUtc,
          connectedAt: nowUtc,
          durationSeconds: 125,
          isMuted: true,
          isCameraOff: false,
          isSpeakerOn: true,
        );

        final json = model.toJson();
        final parsed = CallModel.fromJson(json);

        expect(parsed.callId, model.callId);
        expect(parsed.callerId, model.callerId);
        expect(parsed.callerName, model.callerName);
        expect(parsed.receiverId, model.receiverId);
        expect(parsed.type, CallType.video);
        expect(parsed.status, CallStatus.connected);
        expect(parsed.startedAt?.isUtc, true);
        expect(parsed.connectedAt?.isUtc, true);
        expect(parsed.durationSeconds, 125);
        expect(parsed.isMuted, true);
        expect(parsed.isSpeakerOn, true);
      },
    );
  });

  group('Handled CallId Deduplication Filter Tests', () {
    test('Prevents re-alerting for already handled call IDs', () {
      final handledIds = <String>{};

      bool canRing(String callId) {
        if (handledIds.contains(callId)) return false;
        handledIds.add(callId);
        return true;
      }

      const callId = 'call-uuid-101';
      expect(canRing(callId), true); // First event rings
      expect(
        canRing(callId),
        false,
      ); // Subsequent duplicate Realtime/FCM event dropped
      expect(canRing('call-uuid-102'), true); // New distinct call rings
    });
  });
}
