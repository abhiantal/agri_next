// Simulated 50-Account VoIP Concurrency & State-Machine Load Test (Offline Only).
// Never targets live Production Supabase; verifies state transitions, caller limits,
// IDOR rejection, first-terminal-wins atomicity, signal IP purge, and latency < 500ms.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/calling/models/call_model.dart';

class _SimulatedCallBackend {
  final Map<String, CallModel> sessions = {};
  final Map<String, List<Map<String, dynamic>>> signalsByCall = {};
  int blockedRateLimitCount = 0;
  int blockedIdorCount = 0;
  int idempotentReplayCount = 0;

  bool callCreate({
    required String callerId,
    required String receiverId,
    required String callId,
    required bool isVideo,
  }) {
    if (callerId == receiverId) return false;
    final hasActiveOutgoing = sessions.values.any(
      (c) => c.callerId == callerId && !c.isTerminated,
    );
    if (hasActiveOutgoing) {
      blockedRateLimitCount++;
      return false;
    }

    sessions[callId] = CallModel(
      callId: callId,
      callerId: callerId,
      callerName: callerId,
      receiverId: receiverId,
      receiverName: receiverId,
      chatId: 'chat_${callerId}_$receiverId',
      type: isVideo ? CallType.video : CallType.voice,
      status: CallStatus.calling,
      startedAt: DateTime.now().toUtc(),
    );
    signalsByCall[callId] = [
      {'type': 'offer', 'from_user': callerId},
      {'type': 'candidate', 'from_user': callerId},
    ];
    return true;
  }

  bool callEnd({
    required String actorId,
    required String callId,
    required CallStatus targetStatus,
  }) {
    final cur = sessions[callId];
    if (cur == null || (cur.callerId != actorId && cur.receiverId != actorId)) {
      blockedIdorCount++;
      return false;
    }
    if (cur.isTerminated) {
      // First terminal state wins
      idempotentReplayCount++;
      return true;
    }
    sessions[callId] = cur.copyWith(
      status: targetStatus,
      endedAt: DateTime.now().toUtc(),
      durationSeconds: targetStatus == CallStatus.ended ? 15 : 0,
    );
    // IP privacy purge on terminal state
    signalsByCall.remove(callId);
    return true;
  }
}

void main() {
  group('Calling Multi-User Load & State-Machine Integrity (50 Accounts)', () {
    test(
      'Simulates 50 concurrent accounts (test_user_01..50) under rate limits, IDOR & terminal races',
      () async {
        final backend = _SimulatedCallBackend();
        final latenciesUs = <int>[];
        final users = List.generate(
          50,
          (i) => 'test_user_${(i + 1).toString().padLeft(2, '0')}',
        );

        final swTotal = Stopwatch()..start();

        // 25 parallel caller -> receiver pairs + duplicate rate-limit probes + IDOR probes
        await Future.wait(
          List.generate(25, (i) async {
            final sw = Stopwatch()..start();
            final caller = users[i * 2];
            final receiver = users[i * 2 + 1];
            final stranger = users[(i * 2 + 2) % 50];
            final callId = 'load_call_$i';

            final created = backend.callCreate(
              callerId: caller,
              receiverId: receiver,
              callId: callId,
              isVideo: i.isEven,
            );
            expect(created, isTrue);

            // Concurrent second outgoing call by same caller must be rate-limited
            final secondBlocked = backend.callCreate(
              callerId: caller,
              receiverId: stranger,
              callId: 'load_call_dup_$i',
              isVideo: false,
            );
            expect(secondBlocked, isFalse);

            // IDOR check: stranger cannot terminate the call
            final idorBlocked = backend.callEnd(
              actorId: stranger,
              callId: callId,
              targetStatus: CallStatus.cancelled,
            );
            expect(idorBlocked, isFalse);

            // First terminal state wins race (ended vs missed)
            final terminal = i % 3 == 0
                ? CallStatus.ended
                : (i % 3 == 1 ? CallStatus.rejected : CallStatus.missed);
            expect(
              backend.callEnd(
                actorId: caller,
                callId: callId,
                targetStatus: terminal,
              ),
              isTrue,
            );
            expect(
              backend.callEnd(
                actorId: receiver,
                callId: callId,
                targetStatus: CallStatus.busy,
              ),
              isTrue,
            );
            expect(backend.sessions[callId]?.status, equals(terminal));

            sw.stop();
            latenciesUs.add(sw.elapsedMicroseconds);
          }),
        );

        swTotal.stop();
        latenciesUs.sort();
        final avgMs =
            latenciesUs.reduce((a, b) => a + b) / latenciesUs.length / 1000.0;
        final p95Ms =
            latenciesUs[(latenciesUs.length * 0.95).floor().clamp(
              0,
              latenciesUs.length - 1,
            )] /
            1000.0;
        final maxMs = math.max(0, latenciesUs.last) / 1000.0;

        expect(backend.sessions.length, equals(25));
        expect(backend.blockedRateLimitCount, equals(25));
        expect(backend.blockedIdorCount, equals(25));
        expect(backend.idempotentReplayCount, equals(25));
        expect(backend.signalsByCall, isEmpty); // 100% signal IP purge
        expect(maxMs, lessThan(500.0));
        expect(avgMs, lessThan(50.0));
        expect(p95Ms, lessThan(100.0));
      },
    );
  });
}
