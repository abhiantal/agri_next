import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/calling/models/call_model.dart';
import 'package:time_chart/features/calling/providers/call_provider.dart';
import 'package:time_chart/features/calling/screens/call_screen.dart';
import 'package:time_chart/features/calling/services/call_permission_service.dart';
import 'package:time_chart/features/calling/services/call_session.dart';
import 'package:time_chart/features/calling/widgets/incoming_call_dialog.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/providers/chat_ui_provider.dart';
import 'package:time_chart/features/chats/widgets/conversation/bubbles/call_message_bubble.dart';

class _InteractiveStubCallProvider extends CallProvider {
  _InteractiveStubCallProvider({
    CallModel? active,
    CallModel? incoming,
    String? errorMsg,
    bool remoteMuted = false,
    bool remoteCameraOff = false,
  }) : _stubActive = active,
       _stubIncoming = incoming,
       _stubError = errorMsg,
       _stubRemoteMuted = remoteMuted,
       _stubRemoteCameraOff = remoteCameraOff;

  CallModel? _stubActive;
  final CallModel? _stubIncoming;
  String? _stubError;
  final bool _stubRemoteMuted;
  final bool _stubRemoteCameraOff;

  bool _muted = false;
  bool _camOff = false;
  bool _speaker = true;
  bool _swapped = false;
  bool _screenVisible = false;
  int switchCameraCount = 0;
  int endCallCount = 0;

  @override
  CallModel? get activeCall => _stubActive;

  @override
  CallModel? get incomingCall => _stubIncoming;

  @override
  String? get currentUserId => 'caller-1';

  @override
  String? get errorMessage => _stubError;

  @override
  bool get isMuted => _muted;

  @override
  bool get isCameraOff => _camOff;

  @override
  bool get isSpeakerOn => _speaker;

  @override
  bool get isRemoteMuted => _stubRemoteMuted;

  @override
  bool get isRemoteCameraOff => _stubRemoteCameraOff;

  @override
  bool get isVideoSwapped => _swapped;

  @override
  bool get isCallScreenVisible => _screenVisible;

  @override
  String get formattedDuration => '02:14';

  @override
  void setCallScreenVisible(bool visible) {
    _screenVisible = visible;
    notifyListeners();
  }

  @override
  void toggleMute() {
    _muted = !_muted;
    notifyListeners();
  }

  @override
  void toggleCamera() {
    _camOff = !_camOff;
    notifyListeners();
  }

  @override
  void toggleSpeaker() {
    _speaker = !_speaker;
    notifyListeners();
  }

  @override
  Future<void> switchCamera() async {
    switchCameraCount++;
    notifyListeners();
  }

  @override
  void toggleVideoSwap() {
    _swapped = !_swapped;
    notifyListeners();
  }

  @override
  Future<void> endCall({String reason = 'ended'}) async {
    endCallCount++;
    _stubActive = null;
    notifyListeners();
  }

  @override
  void dismissTerminatedCall() {
    _stubActive = null;
    _stubError = null;
    notifyListeners();
  }
}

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

  group('1. CallScreen Video & Voice Full-Screen Geometry & Controls', () {
    const viewports = <Size>[
      Size(320, 640),
      Size(360, 740),
      Size(390, 844),
      Size(430, 932),
      Size(768, 1024),
      Size(640, 360), // Landscape
    ];

    testWidgets(
      'Video CallScreen places header at TOP below status bar and controls at BOTTOM (never overlapping top status bar) across all states & viewports',
      (tester) async {
        final videoStates = [
          CallStatus.calling,
          CallStatus.ringing,
          CallStatus.connecting,
          CallStatus.connected,
          CallStatus.reconnecting,
          CallStatus.failed,
        ];

        for (final status in videoStates) {
          for (final size in viewports) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;

            final sampleCall = CallModel(
              callId: 'video-geom-${status.name}',
              callerId: 'caller-1',
              callerName: 'Host',
              receiverId: 'receiver-2',
              receiverName: 'Alex Rivera',
              chatId: 'chat-1',
              type: CallType.video,
              status: status,
            );

            final provider = _InteractiveStubCallProvider(
              active: sampleCall,
              errorMsg: status == CallStatus.failed
                  ? 'Connection failed'
                  : null,
            );

            await tester.pumpWidget(
              ChangeNotifierProvider<CallProvider>.value(
                value: provider,
                child: MaterialApp(
                  theme: AppTheme.getDarkTheme(),
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: size,
                      padding: const EdgeInsets.only(top: 32, bottom: 24),
                      viewPadding: const EdgeInsets.only(top: 32, bottom: 24),
                      disableAnimations: true,
                    ),
                    child: const CallScreen(),
                  ),
                ),
              ),
            );

            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Overflow/exception for video $status at $size',
            );

            // Stack MUST fill the full viewport height (regression check for screenshot bug!)
            final scaffoldRect = tester.getRect(find.byType(Scaffold));
            expect(scaffoldRect.width, equals(size.width));
            expect(scaffoldRect.height, equals(size.height));

            // Top minimize button sits below status bar (y >= 32) and in top quarter
            final minBtnRect = tester.getRect(
              find.byIcon(Icons.keyboard_arrow_down_rounded),
            );
            expect(minBtnRect.top, greaterThanOrEqualTo(32));
            expect(minBtnRect.bottom, lessThan(size.height * 0.4));

            // Bottom dock action sits in bottom half (above bottom nav inset)
            if (status == CallStatus.failed) {
              final closeBtnRect = tester.getRect(find.text('Close'));
              expect(closeBtnRect.top, greaterThan(size.height * 0.55));
              expect(closeBtnRect.bottom, lessThanOrEqualTo(size.height - 10));
            } else {
              final endBtnRect = tester.getRect(
                find.byIcon(Icons.call_end_rounded),
              );
              expect(
                endBtnRect.top,
                greaterThan(minBtnRect.bottom),
                reason:
                    'End call button must stay at bottom, never overlapping header ($status @ $size)',
              );
              expect(endBtnRect.top, greaterThan(size.height * 0.55));
              expect(endBtnRect.bottom, lessThanOrEqualTo(size.height - 10));
            }

            provider.dispose();
          }
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'Video CallScreen interactive controls (Mute, Camera, Flip, Speaker, PiP Swap, End) work cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        const connectedVideo = CallModel(
          callId: 'video-ctrl-1',
          callerId: 'caller-1',
          callerName: 'Host',
          receiverId: 'receiver-2',
          receiverName: 'Sarah Jenkins',
          chatId: 'chat-1',
          type: CallType.video,
          status: CallStatus.connected,
        );

        final provider = _InteractiveStubCallProvider(
          active: connectedVideo,
          remoteMuted: true,
          remoteCameraOff: true,
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<CallProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(390, 844),
                  disableAnimations: true,
                ),
                child: CallScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sarah Jenkins is muted'), findsOneWidget);
        expect(find.text('Camera turned off'), findsOneWidget);
        expect(find.text('You'), findsOneWidget);

        await tester.tap(find.text('Mute'));
        await tester.pumpAndSettle();
        expect(provider.isMuted, isTrue);
        expect(find.text('Unmute'), findsOneWidget);

        await tester.tap(find.text('Camera'));
        await tester.pumpAndSettle();
        expect(provider.isCameraOff, isTrue);
        expect(find.text('Cam On'), findsOneWidget);

        await tester.tap(find.text('Flip'));
        await tester.pumpAndSettle();
        expect(provider.switchCameraCount, equals(1));

        await tester.tap(find.text('Speaker'));
        await tester.pumpAndSettle();
        expect(provider.isSpeakerOn, isFalse);

        // Swap PiP by tapping the top-right switch layout icon
        await tester.tap(find.byIcon(Icons.cameraswitch_rounded));
        await tester.pumpAndSettle();
        expect(provider.isVideoSwapped, isTrue);
        expect(find.text('Your camera is off'), findsOneWidget);

        // End call
        await tester.tap(find.byIcon(Icons.call_end_rounded));
        await tester.pumpAndSettle();
        expect(provider.endCallCount, equals(1));
      },
    );

    testWidgets(
      'Minimized Active Call Floating Bar appears when CallScreen is not visible and allows Mute/End',
      (tester) async {
        const activeCall = CallModel(
          callId: 'mini-call-1',
          callerId: 'caller-1',
          callerName: 'Host',
          receiverId: 'receiver-2',
          receiverName: 'Maya Lin',
          chatId: 'chat-1',
          type: CallType.video,
          status: CallStatus.connected,
        );
        final provider = _InteractiveStubCallProvider(active: activeCall);

        await tester.pumpWidget(
          ChangeNotifierProvider<CallProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: const Scaffold(
                body: Stack(
                  children: [SizedBox.expand(), IncomingCallOverlay()],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Maya Lin'), findsOneWidget);
        expect(find.text('Video • 02:14'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byIcon(Icons.mic_rounded));
        await tester.pumpAndSettle();
        expect(provider.isMuted, isTrue);

        await tester.tap(find.byIcon(Icons.call_end_rounded));
        await tester.pumpAndSettle();
        expect(provider.endCallCount, equals(1));
      },
    );
  });

  group('2. CallMessageBubble Never Auto-Dials & Renders All Call States', () {
    testWidgets(
      'Tapping video or audio call bubble NEVER auto-connects call; opens details sheet with explicit Call Back button',
      (tester) async {
        final now = DateTime.now();
        int callBackInvocations = 0;
        bool? lastCallBackWasVideo;

        final videoCallMsg = ChatMessageModel(
          id: 'msg-call-v1',
          chatId: 'chat-1',
          senderId: 'caller-1',
          type: ChatMessageType.call,
          sentAt: now,
          createdAt: now,
          updatedAt: now,
          metadata: const {
            'is_video': true,
            'call_status': 'ended',
            'duration_seconds': 185,
          },
        );

        final missedAudioMsg = ChatMessageModel(
          id: 'msg-call-a1',
          chatId: 'chat-1',
          senderId: 'other-2',
          type: ChatMessageType.call,
          sentAt: now,
          createdAt: now,
          updatedAt: now,
          metadata: const {
            'is_video': false,
            'call_status': 'missed',
            'duration_seconds': 0,
          },
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<ChatUIProvider>(
            create: (_) => ChatUIProvider(),
            child: MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: Scaffold(
                body: ListView(
                  children: [
                    CallMessageBubble(
                      message: videoCallMsg,
                      isMe: true,
                      onCallBack: (isVideo) {
                        callBackInvocations++;
                        lastCallBackWasVideo = isVideo;
                      },
                    ),
                    CallMessageBubble(
                      message: missedAudioMsg,
                      isMe: false,
                      showAvatar: true,
                      showName: true,
                      senderName: 'Alex',
                      onCallBack: (isVideo) {
                        callBackInvocations++;
                        lastCallBackWasVideo = isVideo;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap directly on the Video Call bubble -> MUST NOT trigger callBack!
        await tester.tap(find.text('Video Call'));
        await tester.pumpAndSettle();
        expect(callBackInvocations, equals(0));
        expect(find.text('Close'), findsOneWidget);

        // Close sheet without calling
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(callBackInvocations, equals(0));

        // Tap directly on the Missed Voice Call bubble -> MUST NOT trigger callBack!
        await tester.tap(find.text('Missed Voice Call'));
        await tester.pumpAndSettle();
        expect(callBackInvocations, equals(0));

        // Now explicitly confirm Voice Call inside the details sheet -> triggers onCallBack(false)
        await tester.tap(find.widgetWithText(FilledButton, 'Voice Call'));
        await tester.pumpAndSettle();
        expect(callBackInvocations, equals(1));
        expect(lastCallBackWasVideo, isFalse);

        // Tap Video Call bubble again and explicitly confirm Video Call -> triggers onCallBack(true)
        await tester.tap(find.text('Video Call'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Video Call'));
        await tester.pumpAndSettle();
        expect(callBackInvocations, equals(2));
        expect(lastCallBackWasVideo, isTrue);
      },
    );

    testWidgets(
      'CallMessageBubble renders all statuses cleanly at 320px width & 1.6x text scale in light/dark themes',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final statuses = [
          'ended',
          'missed',
          'rejected',
          'cancelled',
          'busy',
          'failed',
        ];

        for (final theme in [
          AppTheme.getLightTheme(),
          AppTheme.getDarkTheme(),
        ]) {
          await tester.pumpWidget(
            ChangeNotifierProvider<ChatUIProvider>(
              create: (_) => ChatUIProvider(),
              child: MaterialApp(
                theme: theme,
                home: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(320, 640),
                    textScaler: TextScaler.linear(1.6),
                  ),
                  child: Scaffold(
                    body: ListView(
                      children: [
                        for (final s in statuses)
                          CallMessageBubble(
                            message: ChatMessageModel(
                              id: 'msg-$s',
                              chatId: 'c1',
                              senderId: 'u2',
                              type: ChatMessageType.call,
                              sentAt: now,
                              createdAt: now,
                              updatedAt: now,
                              metadata: {
                                'is_video': s == 'ended' || s == 'missed',
                                'call_status': s,
                                'duration_seconds': s == 'ended' ? 95 : 0,
                              },
                            ),
                            isMe: false,
                            showAvatar: true,
                            showName: true,
                            senderName: 'Very Long Group Member Name',
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      },
    );
  });

  group('3. CallModel, CallProvider, CallSession & Permission Edge Cases', () {
    test(
      'CallModel.fromJson parses camelCase isVideo (CallKit cold-start fix)',
      () {
        final call = CallModel.fromJson({
          'id': 'callkit-video-1',
          'callerId': 'u-caller',
          'callerName': 'Jordan',
          'receiverId': 'u-me',
          'chatId': 'chat-1',
          'type': 'incoming_call',
          'isVideo': true,
        });

        expect(call.isVideo, isTrue);
        expect(call.type, equals(CallType.video));

        final strCall = CallModel.fromJson({
          'id': 'callkit-video-2',
          'callerId': 'u-caller',
          'receiverId': 'u-me',
          'chatId': 'chat-1',
          'isVideo': 'true',
        });
        expect(strCall.isVideo, isTrue);
      },
    );

    test(
      'CallProvider rejects stale incoming calls (>55s) and prevents self-calls',
      () async {
        final provider = CallProvider();
        final stale = CallModel(
          callId: 'stale-call-1',
          callerId: 'u-other',
          callerName: 'Other',
          receiverId: 'u-me',
          receiverName: 'Me',
          chatId: 'c1',
          type: CallType.video,
          startedAt: DateTime.now().toUtc().subtract(
            const Duration(seconds: 90),
          ),
        );

        await provider.handleIncomingCall(stale);
        expect(provider.incomingCall, isNull);

        await provider.startCall(
          callerId: 'u-me',
          callerName: 'Me',
          receiverId: 'u-me',
          receiverName: 'Me',
          chatId: 'c1',
          type: CallType.voice,
        );
        expect(provider.activeCall, isNull);

        provider.dispose();
      },
    );

    test(
      'CallProvider busy-rejects second incoming call when another call is active',
      () async {
        final provider = CallProvider();
        final firstIncoming = CallModel(
          callId: 'call-first',
          callerId: 'u-1',
          callerName: 'First',
          receiverId: 'u-me',
          receiverName: 'Me',
          chatId: 'c1',
          type: CallType.voice,
          startedAt: DateTime.now().toUtc(),
        );

        await provider.handleIncomingCall(firstIncoming);
        final acceptFuture = provider.acceptIncomingCall();
        expect(provider.activeCall?.callId, equals('call-first'));

        final secondIncoming = CallModel(
          callId: 'call-second',
          callerId: 'u-2',
          callerName: 'Second',
          receiverId: 'u-me',
          receiverName: 'Me',
          chatId: 'c2',
          type: CallType.video,
          startedAt: DateTime.now().toUtc(),
        );

        await provider.handleIncomingCall(secondIncoming);
        expect(provider.incomingCall, isNull);
        expect(provider.activeCall?.callId, equals('call-first'));

        await provider.endCall(reason: 'cancelled');
        await acceptFuture;
        provider.dispose();
      },
    );

    test(
      'CallSession queues ICE candidates safely before remote description',
      () async {
        final p = CallProvider();
        final session = CallSession(
          callId: 'cand-queue-test',
          isVideo: true,
          isCaller: true,
          localRenderer: p.localRenderer,
          remoteRenderer: p.remoteRenderer,
          onLocalCandidate: (_) {},
          onConnected: () {},
          onFailed: (_) {},
          onEnded: () {},
        );

        // Should not throw when PeerConnection is not yet created or disposed
        await session.addRemoteCandidate({
          'candidate': 'candidate:1 1 UDP 2130706431 192.168.1.1 5000 typ host',
          'sdpMid': '0',
          'sdpMLineIndex': 0,
        });
        await session.dispose();
        p.dispose();
      },
    );

    testWidgets(
      'CallPermissionService falls back gracefully on MissingPluginException and triggers voice fallback when camera denied',
      (tester) async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const permChannel = MethodChannel(
          'flutter.baseflow.com/permissions/methods',
        );

        // 1. MissingPluginException fallback -> returns true safely
        messenger.setMockMethodCallHandler(
          permChannel,
          (_) => throw MissingPluginException(),
        );
        bool? missingPluginResult;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    missingPluginResult = await CallPermissionService()
                        .checkPermissions(
                          context: context,
                          isVideo: true,
                          onProceedAsVoice: () {},
                        );
                  },
                  child: const Text('Check Missing'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Check Missing'));
        await tester.pumpAndSettle();
        expect(missingPluginResult, isTrue);

        // 2. Mic granted, Camera denied -> shows fallback dialog -> Continue as Voice invokes callback
        // Permission values in permission_handler: microphone=7, camera=1; Status: granted=1, denied=0
        messenger.setMockMethodCallHandler(permChannel, (call) async {
          if (call.method == 'checkPermissionStatus') {
            final permId = call.arguments as int;
            return permId == 7 ? 1 : 0;
          }
          if (call.method == 'requestPermissions') {
            final perms = call.arguments as List<dynamic>;
            return {for (final p in perms) p as int: (p == 7 ? 1 : 0)};
          }
          return 1;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(permChannel, null),
        );

        bool proceededAsVoice = false;
        bool? videoPermResult;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    videoPermResult = await CallPermissionService()
                        .checkPermissions(
                          context: context,
                          isVideo: true,
                          onProceedAsVoice: () {
                            proceededAsVoice = true;
                          },
                        );
                  },
                  child: const Text('Check Cam Denied'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Check Cam Denied'));
        await tester.pumpAndSettle();

        expect(videoPermResult, isFalse);
        expect(find.text('Camera Access Required'), findsOneWidget);
        await tester.tap(find.text('Continue as Voice'));
        await tester.pumpAndSettle();
        expect(proceededAsVoice, isTrue);
      },
    );

    test(
      'CallSession.tuneOpusSdp preserves CRLF, removes cng=1, and never duplicates minptime=10',
      () {
        const sampleSdp =
            'v=0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\na=fmtp:111 minptime=10;useinbandfec=1;cng=1\r\n';
        final tuned = CallSession.tuneOpusSdp(sampleSdp);

        expect(tuned.contains('\r\n'), isTrue);
        expect(tuned.contains('cng=1'), isFalse);
        expect(RegExp('minptime=10').allMatches(tuned).length, equals(1));
        expect(tuned.contains('usedtx=0'), isTrue);
        expect(tuned.contains('maxaveragebitrate=32000'), isTrue);
      },
    );

    testWidgets(
      'Voice CallScreen across all states and 320px/1.6x Video CallScreen never overflow or misplace controls',
      (tester) async {
        final voiceStates = [
          CallStatus.calling,
          CallStatus.connected,
          CallStatus.reconnecting,
          CallStatus.ended,
          CallStatus.failed,
        ];

        for (final status in voiceStates) {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1.0;

          final provider = _InteractiveStubCallProvider(
            active: CallModel(
              callId: 'voice-geom-${status.name}',
              callerId: 'caller-1',
              callerName: 'Host',
              receiverId: 'receiver-2',
              receiverName: 'Extremely Long Contact Display Name For Testing',
              chatId: 'chat-1',
              type: CallType.voice,
              status: status,
            ),
            remoteMuted: status == CallStatus.connected,
            errorMsg: status == CallStatus.failed ? 'Network lost' : null,
          );

          await tester.pumpWidget(
            ChangeNotifierProvider<CallProvider>.value(
              value: provider,
              child: MaterialApp(
                theme: AppTheme.getDarkTheme(),
                home: const MediaQuery(
                  data: MediaQueryData(
                    size: Size(320, 640),
                    textScaler: TextScaler.linear(1.6),
                    padding: EdgeInsets.only(top: 32, bottom: 24),
                    viewPadding: EdgeInsets.only(top: 32, bottom: 24),
                    disableAnimations: true,
                  ),
                  child: CallScreen(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          provider.dispose();
        }

        // Video CallScreen at 320x640 with 1.6x text scale & landscape 640x360 with 1.6x
        for (final sz in [const Size(320, 640), const Size(640, 360)]) {
          tester.view.physicalSize = sz;
          tester.view.devicePixelRatio = 1.0;

          final provider = _InteractiveStubCallProvider(
            active: const CallModel(
              callId: 'video-scale-1',
              callerId: 'caller-1',
              callerName: 'Host',
              receiverId: 'receiver-2',
              receiverName: 'Alex Rivera',
              chatId: 'chat-1',
              type: CallType.video,
              status: CallStatus.connected,
            ),
            remoteCameraOff: true,
            remoteMuted: true,
          );

          await tester.pumpWidget(
            ChangeNotifierProvider<CallProvider>.value(
              value: provider,
              child: MaterialApp(
                theme: AppTheme.getDarkTheme(),
                home: MediaQuery(
                  data: MediaQueryData(
                    size: sz,
                    textScaler: const TextScaler.linear(1.6),
                    padding: const EdgeInsets.only(top: 28, bottom: 20),
                    viewPadding: const EdgeInsets.only(top: 28, bottom: 20),
                    disableAnimations: true,
                  ),
                  child: const CallScreen(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          provider.dispose();
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'IncomingCallOverlay Decline clears incomingCall and Accept blocks cleanly if mic denied',
      (tester) async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const permChannel = MethodChannel(
          'flutter.baseflow.com/permissions/methods',
        );
        // Always deny permissions
        messenger.setMockMethodCallHandler(permChannel, (call) async {
          if (call.method == 'requestPermissions') {
            final perms = call.arguments as List<dynamic>;
            return {for (final p in perms) p as int: 0};
          }
          return 0;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(permChannel, null),
        );

        final provider = CallProvider();
        await provider.handleIncomingCall(
          CallModel(
            callId: 'overlay-perm-1',
            callerId: 'u-caller',
            callerName: 'Nina',
            receiverId: 'u-me',
            receiverName: 'Me',
            chatId: 'c1',
            type: CallType.video,
            startedAt: DateTime.now().toUtc(),
          ),
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<CallProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: const Scaffold(
                body: Stack(
                  children: [SizedBox.expand(), IncomingCallOverlay()],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap Accept while mic permission denied -> shows Permission dialog and does NOT activate call
        await tester.tap(find.bySemanticsLabel('Accept Call'));
        await tester.pumpAndSettle();
        expect(find.text('Microphone Permission Required'), findsOneWidget);
        expect(provider.activeCall, isNull);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        // Tap Decline -> clears incomingCall cleanly
        await tester.tap(find.bySemanticsLabel('Decline Call'));
        await tester.pumpAndSettle();
        expect(provider.incomingCall, isNull);

        provider.dispose();
      },
    );
  });
}
