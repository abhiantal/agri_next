// ==============================================================================
// FILE: lib/features/calling/services/incoming_call_coordinator.dart
// PURPOSE: Unified Native OS Incoming Call Interface via flutter_callkit_incoming
// RULES: Single OS surface, system ringtone + vibration, ZERO duplicate banners
// ==============================================================================

import 'dart:async';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/call_model.dart';
import '../providers/call_provider.dart';
import 'call_api_service.dart';

class IncomingCallCoordinator {
  static final IncomingCallCoordinator _instance =
      IncomingCallCoordinator._internal();
  factory IncomingCallCoordinator() => _instance;
  IncomingCallCoordinator._internal();

  CallProvider? _callProvider;
  final Set<String> _activeCallKitIds = {};
  bool _isListenerAttached = false;
  StreamSubscription<CallEvent?>? _eventSubscription;

  void initialize(CallProvider provider) {
    _callProvider = provider;
    if (_isListenerAttached) return;
    _isListenerAttached = true;

    _eventSubscription = FlutterCallkitIncoming.onEvent.listen((
      CallEvent? event,
    ) async {
      if (event == null) return;
      final callId = event.body['id']?.toString() ?? '';
      logI(
        '📞 [IncomingCallCoordinator] CallKit event: ${event.event} for $callId',
      );

      switch (event.event) {
        case Event.actionCallAccept:
          _activeCallKitIds.remove(callId);
          if (_callProvider != null && !_callProvider!.isDisposed) {
            if (_callProvider!.activeCall?.callId == callId &&
                !_callProvider!.activeCall!.isTerminated) {
              if (!_callProvider!.isCallScreenVisible) {
                try {
                  AppRoutes.router.pushNamed('callScreen');
                } catch (e) {
                  logW('⚠️ [IncomingCallCoordinator] Route push note: $e');
                }
              }
              break;
            }
            if (_callProvider!.incomingCall == null &&
                _callProvider!.activeCall == null &&
                callId.isNotEmpty) {
              // Cold-start CallKit accept: hydrate from CallKit metadata before answering.
              final extraRaw = event.body['extra'];
              final extra = extraRaw is Map
                  ? Map<String, dynamic>.from(extraRaw)
                  : <String, dynamic>{};
              final reconstructed = CallModel.fromJson({
                ...extra,
                'id': callId,
                'callId': callId,
                if (event.body['nameCaller'] != null)
                  'callerName': event.body['nameCaller'].toString(),
                if (event.body['avatar'] != null)
                  'callerAvatar': event.body['avatar'].toString(),
              });
              await _callProvider!.handleIncomingCallFromNotification(
                reconstructed,
              );
            }
            unawaited(_callProvider!.acceptIncomingCall());
            if (_callProvider!.activeCall != null &&
                !_callProvider!.isCallScreenVisible) {
              try {
                AppRoutes.router.pushNamed('callScreen');
              } catch (e) {
                logW('⚠️ [IncomingCallCoordinator] Route push note: $e');
              }
            }
          }
          break;

        case Event.actionCallDecline:
          _activeCallKitIds.remove(callId);
          if (_callProvider != null &&
              !_callProvider!.isDisposed &&
              _callProvider!.incomingCall != null) {
            await _callProvider!.rejectIncomingCall();
          } else if (callId.isNotEmpty) {
            await CallApiService().endCall(callId, reason: 'rejected');
          }
          break;

        case Event.actionCallEnded:
          _activeCallKitIds.remove(callId);
          if (_callProvider != null && !_callProvider!.isDisposed) {
            await _callProvider!.endCall(reason: 'ended');
          }
          break;

        case Event.actionCallTimeout:
          _activeCallKitIds.remove(callId);
          break;

        default:
          break;
      }
    });
  }

  /// Show native full-screen incoming call UI with phone's mobile ringtone
  Future<void> showIncomingCall(CallModel call) async {
    final callId = call.callId;
    if (_activeCallKitIds.contains(callId)) {
      logI(
        '🛡️ [IncomingCallCoordinator] Call $callId already ringing on CallKit',
      );
      return;
    }
    _activeCallKitIds.add(callId);

    final params = CallKitParams(
      id: callId,
      nameCaller: call.callerName,
      appName: 'Time Chart',
      avatar: call.callerAvatar,
      handle: call.isVideo ? 'Incoming Video Call' : 'Incoming Voice Call',
      type: call.isVideo ? 1 : 0, // 0: Audio, 1: Video
      duration: 45000,
      textAccept: 'Accept',
      textDecline: 'Decline',
      extra: <String, dynamic>{
        'callId': callId,
        'chatId': call.chatId,
        'callerId': call.callerId,
        'callerName': call.callerName,
        if (call.callerAvatar != null) 'callerAvatar': call.callerAvatar,
        'is_video': call.isVideo,
        'isVideo': call.isVideo,
      },
      headers: <String, dynamic>{'apiKey': 'timechart'},
      missedCallNotification: const NotificationParams(
        showNotification: false,
        isShowCallback: false,
      ),
      android: const AndroidParams(
        isCustomNotification: false,
        isShowLogo: false,
        isShowCallID: false,
        ringtonePath: 'system_ringtone_default',
        backgroundColor: '#060912',
        backgroundUrl: '',
        actionColor: '#00E5FF',
        textColor: '#FFFFFF',
        incomingCallNotificationChannelName: 'Incoming Calls',
        missedCallNotificationChannelName: 'Missed Calls',
        isShowFullLockedScreen: true,
        isImportant: true,
      ),
      ios: const IOSParams(
        iconName: 'AppIcon',
        handleType: 'generic',
        supportsVideo: true,
        maximumCallGroups: 1,
        maximumCallsPerCallGroup: 1,
        audioSessionMode: 'voiceChat',
        audioSessionActive: true,
        audioSessionPreferredSampleRate: 44100.0,
        audioSessionPreferredIOBufferDuration: 0.005,
        supportsDTMF: false,
        supportsHolding: false,
        supportsGrouping: false,
        supportsUngrouping: false,
        ringtonePath: 'system_ringtone_default',
      ),
    );

    try {
      await FlutterCallkitIncoming.showCallkitIncoming(params);
      logI('🔔 [IncomingCallCoordinator] CallKit UI displayed for $callId');
    } catch (e) {
      logE('❌ [IncomingCallCoordinator] Error showing CallKit UI', error: e);
    }
  }

  /// Dismiss native incoming call screen when caller cancels or call ends
  Future<void> endIncomingCall(String callId) async {
    _activeCallKitIds.remove(callId);
    try {
      await FlutterCallkitIncoming.endCall(callId);
      logI('🧹 [IncomingCallCoordinator] Dismissed CallKit UI for $callId');
    } catch (e) {
      logW('⚠️ [IncomingCallCoordinator] endCall note: $e');
    }
  }

  /// Dismiss all active CallKit surfaces
  Future<void> endAllCalls() async {
    _activeCallKitIds.clear();
    try {
      await FlutterCallkitIncoming.endAllCalls();
    } catch (_) {}
  }

  /// Dispose listener subscription on app/service teardown
  Future<void> dispose() async {
    await _eventSubscription?.cancel();
    _eventSubscription = null;
    _isListenerAttached = false;
    _callProvider = null;
  }
}
