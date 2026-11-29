import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/features/calling/models/call_model.dart';
import 'package:time_chart/features/calling/providers/call_provider.dart';
import 'package:time_chart/features/calling/screens/group_call_screen.dart';
import 'package:time_chart/features/calling/services/call_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (_) async => ['wifi'],
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_callkit_incoming'),
      (_) async => null,
    );
  });

  group('Calling Integration Journeys (Provider & UI Flows)', () {
    test(
      'CallProvider deduplicates incoming calls and safely ignores post-dispose notifyListeners',
      () async {
        final provider = CallProvider();
        var notifications = 0;
        provider.addListener(() => notifications++);

        const incoming = CallModel(
          callId: 'int-call-1',
          callerId: 'u-alice',
          callerName: 'Alice',
          receiverId: 'u-bob',
          receiverName: 'Bob',
          chatId: 'chat-int-1',
          type: CallType.voice,
        );

        await provider.handleIncomingCall(incoming);
        expect(provider.incomingCall?.callId, equals('int-call-1'));
        final countAfterFirst = notifications;
        expect(countAfterFirst, greaterThan(0));

        // Second trigger for the exact same callId is deduplicated
        await provider.handleIncomingCall(incoming);
        expect(notifications, equals(countAfterFirst));

        provider.dispose();
        expect(provider.isDisposed, isTrue);
        expect(() => provider.notifyListeners(), returnsNormally);
      },
    );

    testWidgets(
      'GroupCallScreen host controls, non-zero-index muteAll & safe Navigator pop work end-to-end',
      (tester) async {
        final hostAtIndex2 = [
          const GroupCallParticipant(
            id: 'guest_0',
            name: 'Guest 0',
            isMuted: false,
          ),
          const GroupCallParticipant(
            id: 'guest_1',
            name: 'Guest 1',
            isMuted: false,
          ),
          const GroupCallParticipant(
            id: 'host_uid',
            name: 'Alex Host',
            isMuted: false,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => GroupCallScreen(
                            callTitle: 'Study Mesh',
                            channelId: 'ch-test',
                            isHost: true,
                            isVideo: true,
                            currentUserId: 'host_uid',
                            initialParticipants: hostAtIndex2,
                          ),
                        ),
                      );
                    },
                    child: const Text('Open Group Call'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Group Call'));
        await tester.pumpAndSettle();
        expect(find.text('Study Mesh'), findsOneWidget);

        // Tap hand raise: only host_uid should show hand raised
        await tester.tap(find.byIcon(Icons.front_hand_rounded));
        await tester.pumpAndSettle();
        expect(find.text('✋'), findsOneWidget);

        // Tap Mute All: guests muted, host remains unmuted
        await tester.tap(find.byIcon(Icons.volume_mute_rounded));
        await tester.pumpAndSettle();
        // Should be 2 muted icons (guest_0 + guest_1) and 1 active mic icon (host_uid)
        expect(find.byIcon(Icons.mic_off_rounded), findsNWidgets(2));

        // Tap End Call -> pops back safely without GoRouter dependency error
        await tester.tap(find.byIcon(Icons.call_end_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Open Group Call'), findsOneWidget);
      },
    );

    test(
      'CallSession dispose cancels timers and is idempotent before peer initialization',
      () async {
        var failedCalls = 0;
        var endedCalls = 0;
        final session = CallSession(
          callId: 'int-session-1',
          isVideo: false,
          isCaller: true,
          localRenderer: CallProvider().localRenderer,
          remoteRenderer: CallProvider().remoteRenderer,
          onLocalCandidate: (_) {},
          onConnected: () {},
          onFailed: (_) => failedCalls++,
          onEnded: () => endedCalls++,
        );

        await session.dispose();
        await session.dispose(); // idempotent second dispose
        expect(failedCalls, equals(0));
        expect(endedCalls, equals(0));
      },
    );

    test(
      'CallProvider exposes incomingCall immediately before profile lookup & preserves first terminal status on end',
      () async {
        final provider = CallProvider();
        const incoming = CallModel(
          callId: 'int-race-1',
          callerId: 'u-alice',
          callerName: 'Alice',
          receiverId: 'u-bob',
          receiverName: 'Bob',
          chatId: 'chat-race-1',
          type: CallType.voice,
        );

        // Synchronous availability immediately upon invoking handleIncomingCall
        final future = provider.handleIncomingCall(incoming);
        expect(provider.incomingCall?.callId, equals('int-race-1'));
        await future;

        // acceptIncomingCall synchronously enters connecting before awaiting WebRTC/RPC
        final acceptFuture = provider.acceptIncomingCall();
        expect(provider.activeCall?.callId, equals('int-race-1'));
        expect(provider.activeCall?.status, equals(CallStatus.connecting));

        // Cancelling mid-setup preserves first terminal status (cancelled) even if WebRTC init fails later
        await provider.endCall(reason: 'cancelled');
        await acceptFuture;
        expect(provider.activeCall?.isTerminated, isTrue);
        expect(provider.activeCall?.status, equals(CallStatus.cancelled));

        provider.dispose();
      },
    );
  });
}
