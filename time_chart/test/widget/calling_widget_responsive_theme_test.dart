import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/calling/models/call_model.dart';
import 'package:time_chart/features/calling/providers/call_provider.dart';
import 'package:time_chart/features/calling/screens/call_screen.dart';
import 'package:time_chart/features/calling/screens/group_call_screen.dart';
import 'package:time_chart/features/calling/widgets/incoming_call_dialog.dart';

class _StubCallProvider extends CallProvider {
  _StubCallProvider({CallModel? active, CallModel? incoming})
    : _stubActive = active,
      _stubIncoming = incoming;

  final CallModel? _stubActive;
  final CallModel? _stubIncoming;

  @override
  CallModel? get activeCall => _stubActive;

  @override
  CallModel? get incomingCall => _stubIncoming;

  @override
  String? get currentUserId => 'caller-1';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const viewports = <Size>[
    Size(320, 640),
    Size(360, 740),
    Size(390, 844),
    Size(430, 932),
    Size(768, 1024),
    Size(640, 360),
  ];
  const scales = <double>[1.0, 1.3, 1.6];

  group('Calling Responsive, Theme & Reduced-Motion Widget Tests', () {
    testWidgets(
      'CallScreen renders connecting voice UI & settles under disableAnimations across 320-768px and 1.0-1.6x without overflow',
      (tester) async {
        const longName =
            'Dr. Alexander Maximilian Bartolomeo 🚀 مرحبا بالعالم ExtremelyLongDisplayName';
        const sampleCall = CallModel(
          callId: 'call-ui-1',
          callerId: 'caller-1',
          callerName: 'Host User',
          receiverId: 'receiver-2',
          receiverName: longName,
          chatId: 'chat-ui-1',
          type: CallType.voice,
          status: CallStatus.ringing,
        );

        for (final size in viewports) {
          for (final scale in scales) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;

            await tester.pumpWidget(
              ChangeNotifierProvider<CallProvider>(
                create: (_) => _StubCallProvider(active: sampleCall),
                child: MaterialApp(
                  theme: size.width == 320
                      ? AppTheme.getLightTheme()
                      : AppTheme.getDarkTheme(),
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: size,
                      textScaler: TextScaler.linear(scale),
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
              reason: 'CallScreen overflow/error at $size scale $scale',
            );
            expect(find.text(longName), findsOneWidget);
          }
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'GroupCallScreen host mode (7 controls + long title + 8 participants) renders cleanly across 320-768px, 1.0-1.6x & light/dark themes',
      (tester) async {
        final participants = List.generate(
          8,
          (i) => GroupCallParticipant(
            id: 'user_$i',
            name: i == 2
                ? 'Host Current User (Host)'
                : 'Participant Long Name #$i',
            isSpeaking: i == 1,
            isMuted: i.isOdd,
            isVideoOn: i.isEven,
            hasHandRaised: i == 3,
            spatialPan: (i - 3.5) / 3.5,
          ),
        );

        for (final theme in [
          AppTheme.getLightTheme(),
          AppTheme.getDarkTheme(),
        ]) {
          for (final size in viewports) {
            for (final scale in scales) {
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1.0;

              await tester.pumpWidget(
                MaterialApp(
                  theme: theme,
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: size,
                      textScaler: TextScaler.linear(scale),
                      disableAnimations: true,
                    ),
                    child: GroupCallScreen(
                      callTitle:
                          'Quantum Computing & Focus Study Room Marathon Session',
                      channelId: 'chan-1',
                      isHost: true,
                      isVideo: true,
                      currentUserId: 'user_2',
                      initialParticipants: participants,
                    ),
                  ),
                ),
              );

              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'GroupCallScreen overflow/error at $size scale $scale theme ${theme.brightness}',
              );
            }
          }
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'IncomingCallOverlay renders cleanly on 320px at 1.6x text scale in light & dark themes',
      (tester) async {
        const incoming = CallModel(
          callId: 'call-overlay-1',
          callerId: 'u-caller',
          callerName: 'Very Long Caller Display Name 🚀 Testing Ellipsis',
          receiverId: 'caller-1',
          receiverName: 'Me',
          chatId: 'chat-1',
          type: CallType.video,
          status: CallStatus.ringing,
        );

        for (final theme in [
          AppTheme.getLightTheme(),
          AppTheme.getDarkTheme(),
        ]) {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            ChangeNotifierProvider<CallProvider>(
              create: (_) => _StubCallProvider(incoming: incoming),
              child: MaterialApp(
                theme: theme,
                home: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(320, 640),
                    textScaler: TextScaler.linear(1.6),
                    disableAnimations: true,
                  ),
                  child: const Scaffold(
                    body: Stack(
                      children: [SizedBox.expand(), IncomingCallOverlay()],
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.bySemanticsLabel('Accept Call'), findsOneWidget);
          expect(find.bySemanticsLabel('Decline Call'), findsOneWidget);
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  });
}
