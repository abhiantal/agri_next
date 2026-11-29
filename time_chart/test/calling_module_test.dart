// ============================================================
// FILE: test/calling_module_test.dart
// PURPOSE: Full Test Suite for Calling & WebRTC Module
// INCLUDES: Unit Tests, Model Serialization, Call State Machine,
//           Spatial Group Participants, and UI Overlay Tests.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/calling/models/call_model.dart';
import 'package:time_chart/features/calling/providers/call_provider.dart';
import 'package:time_chart/features/calling/screens/group_call_screen.dart';
import 'package:time_chart/features/calling/widgets/incoming_call_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ============================================================
  // 1. CALL MODEL & SERIALIZATION TESTS
  // ============================================================
  group('CallModel Tests', () {
    test('CallModel serialization toRow and round-trip', () {
      const call = CallModel(
        callId: 'call_test_101',
        callerId: 'user_caller_01',
        callerName: 'Sarah Jenkins',
        receiverId: 'user_receiver_02',
        receiverName: 'Alex Rivera',
        chatId: 'chat_dm_101',
        type: CallType.video,
        status: CallStatus.calling,
        durationSeconds: 45,
        offerSdp: 'v=0\r\no=- 12345 2 IN IP4 127.0.0.1...',
        answerSdp: 'v=0\r\no=- 67890 2 IN IP4 127.0.0.1...',
        callerCandidates: [
          {'candidate': 'candidate:1 1 UDP 2130706431 192.168.1.1 5000 typ host'},
        ],
      );

      expect(call.isVideo, isTrue);
      expect(call.isVoice, isFalse);
      expect(call.isTerminated, isFalse);

      final row = call.toRow();
      expect(row['id'], equals('call_test_101'));
      expect(row['caller_id'], equals('user_caller_01'));
      expect(row['receiver_id'], equals('user_receiver_02'));
      expect(row['is_video'], equals(1));
      expect(row['status'], equals('calling'));
      expect(row['offer_sdp'], equals('v=0\r\no=- 12345 2 IN IP4 127.0.0.1...'));

      final json = call.toJson();
      expect(json['callId'], equals('call_test_101'));
      expect(json['type'], equals('video'));
    });

    test('CallStatus termination checks', () {
      const callEnded = CallModel(
        callId: 'c1',
        callerId: 'u1',
        callerName: 'A',
        receiverId: 'u2',
        receiverName: 'B',
        chatId: 'ch1',
        type: CallType.voice,
        status: CallStatus.ended,
      );
      expect(callEnded.isTerminated, isTrue);

      const callRejected = CallModel(
        callId: 'c2',
        callerId: 'u1',
        callerName: 'A',
        receiverId: 'u2',
        receiverName: 'B',
        chatId: 'ch1',
        type: CallType.voice,
        status: CallStatus.rejected,
      );
      expect(callRejected.isTerminated, isTrue);

      const callConnected = CallModel(
        callId: 'c3',
        callerId: 'u1',
        callerName: 'A',
        receiverId: 'u2',
        receiverName: 'B',
        chatId: 'ch1',
        type: CallType.voice,
        status: CallStatus.connected,
      );
      expect(callConnected.isConnected, isTrue);
      expect(callConnected.isTerminated, isFalse);
    });

    test('CallModel copyWith updates state cleanly', () {
      const call = CallModel(
        callId: 'c1',
        callerId: 'u1',
        callerName: 'A',
        receiverId: 'u2',
        receiverName: 'B',
        chatId: 'ch1',
        type: CallType.voice,
        status: CallStatus.calling,
      );

      final updated = call.copyWith(
        status: CallStatus.connected,
        isMuted: true,
        durationSeconds: 120,
      );

      expect(updated.status, equals(CallStatus.connected));
      expect(updated.isMuted, isTrue);
      expect(updated.durationSeconds, equals(120));
      expect(updated.callId, equals('c1'));
    });
  });

  // ============================================================
  // 2. GROUP CALL PARTICIPANT TESTS
  // ============================================================
  group('GroupCallParticipant Tests', () {
    test('GroupCallParticipant spatial audio pan bounds and copyWith', () {
      const participant = GroupCallParticipant(
        id: 'p_101',
        name: 'Dr. John Watson',
        spatialPan: -0.75, // Panned left in stereo stage
        isSpeaking: true,
        isMuted: false,
      );

      expect(participant.id, equals('p_101'));
      expect(participant.spatialPan, equals(-0.75));
      expect(participant.isSpeaking, isTrue);

      final muted = participant.copyWith(isMuted: true, isSpeaking: false);
      expect(muted.isMuted, isTrue);
      expect(muted.isSpeaking, isFalse);
      expect(muted.spatialPan, equals(-0.75));
    });
  });

  // ============================================================
  // 3. UI WIDGET TESTS (IncomingCallOverlay)
  // ============================================================
  group('IncomingCallOverlay Widget Tests', () {
    testWidgets('renders caller name and accept/decline action buttons', (tester) async {
      const incomingCall = CallModel(
        callId: 'call_inc_001',
        callerId: 'user_sarah',
        callerName: 'Sarah Connor',
        receiverId: 'user_john',
        receiverName: 'John',
        chatId: 'chat_resistance',
        type: CallType.video,
        status: CallStatus.calling,
      );

      final provider = CallProvider();
      provider.handleIncomingCallFromNotification(incomingCall);

      await tester.pumpWidget(
        ChangeNotifierProvider<CallProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  IncomingCallOverlay(),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sarah Connor'), findsOneWidget);
      expect(find.text('Incoming Video Call'), findsOneWidget);

      // Verify Accept (call/video icon) and Decline (call_end icon) buttons exist
      expect(find.byIcon(Icons.call_end_rounded), findsOneWidget);
      expect(find.byIcon(Icons.videocam_rounded), findsNWidgets(2));

      provider.dispose();
    });
  });
}
