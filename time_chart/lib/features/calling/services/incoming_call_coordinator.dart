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
  final Set<String> _programmaticEndIds = {};
  final Set<String> _acceptingCallIds = {};
  bool _isListenerAttached = false;
  StreamSubscription<CallEvent?>? _eventSubscription;

  void initialize(CallProvider provider) {
    if (_isListenerAttached && identical(_callProvider, provider)) {
      return;
    }
    _callProvider = provider;
    unawaited(_recoverColdStartAcceptedCalls());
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
          _programmaticEndIds.remove(callId);
          await _acceptCallFromCallKitBody(event.body);
          break;

        case Event.actionCallDecline:
          _activeCallKitIds.remove(callId);
          if (_programmaticEndIds.remove(callId)) {
            logI(
              '🛡️ [IncomingCallCoordinator] Ignoring programmatic decline echo for $callId',
            );
            break;
          }
          if (_callProvider != null &&
              !_callProvider!.isDisposed &&
              _callProvider!.incomingCall != null &&
              (callId.isEmpty ||
                  _callProvider!.incomingCall!.callId == callId)) {
            await _callProvider!.rejectIncomingCall();
          } else if (callId.isNotEmpty &&
              _callProvider?.activeCall?.callId != callId) {
            await CallApiService().endCall(callId, reason: 'rejected');
          }
          break;

        case Event.actionCallEnded:
          _activeCallKitIds.remove(callId);
          if (_programmaticEndIds.remove(callId)) {
            logI(
              '🛡️ [IncomingCallCoordinator] Ignoring programmatic endCall echo for $callId',
            );
            break;
          }
          if (_callProvider != null && !_callProvider!.isDisposed) {
            final matchesActive =
                callId.isNotEmpty &&
                _callProvider!.activeCall?.callId == callId &&
                !_callProvider!.activeCall!.isTerminated;
            final matchesIncoming =
                callId.isNotEmpty &&
                _callProvider!.incomingCall?.callId == callId;
            if (matchesActive || matchesIncoming) {
              await _callProvider!.endCall(reason: 'ended');
            } else {
              logI(
                '🛡️ [IncomingCallCoordinator] Ignoring stale/unmatched CallKit actionCallEnded for $callId',
              );
            }
          }
          break;

        case Event.actionCallTimeout:
          _activeCallKitIds.remove(callId);
          if (_callProvider != null &&
              !_callProvider!.isDisposed &&
              callId.isNotEmpty &&
              _callProvider!.incomingCall?.callId == callId) {
            await _callProvider!.endCall(reason: 'missed');
          }
          break;

        default:
          break;
      }
    });
  }

  Future<void> _recoverColdStartAcceptedCalls() async {
    try {
      final rawCalls = await FlutterCallkitIncoming.activeCalls();
      if (rawCalls is! List) return;
      for (final raw in rawCalls) {
        if (raw is! Map) continue;
        final map = Map<String, dynamic>.from(raw);
        final accepted =
            map['accepted'] == true ||
            map['isAccepted'] == true ||
            map['accepted'] == 1;
        if (accepted) {
          await _acceptCallFromCallKitBody(map);
          break;
        }
      }
    } catch (_) {}
  }

  Future<void> _acceptCallFromCallKitBody(Map<dynamic, dynamic> rawBody) async {
    final provider = _callProvider;
    if (provider == null || provider.isDisposed) return;

    final body = Map<String, dynamic>.from(rawBody);
    final callId = body['id']?.toString() ?? '';
    if (callId.isEmpty) return;

    if (provider.activeCall?.callId == callId &&
        !provider.activeCall!.isTerminated) {
      if (!provider.isCallScreenVisible) {
        _pushCallScreenSafely();
      }
      return;
    }

    if (!_acceptingCallIds.add(callId)) return;
    try {
      if (provider.incomingCall == null &&
          (provider.activeCall == null || provider.activeCall!.isTerminated)) {
        if (provider.activeCall?.isTerminated == true) {
          provider.dismissTerminatedCall();
        }
        final extraRaw = body['extra'];
        final extra = extraRaw is Map
            ? Map<String, dynamic>.from(extraRaw)
            : <String, dynamic>{};
        final reconstructed = CallModel.fromJson({
          ...extra,
          'id': callId,
          'callId': callId,
          if (body['nameCaller'] != null)
            'callerName': body['nameCaller'].toString(),
          if (body['avatar'] != null) 'callerAvatar': body['avatar'].toString(),
        });
        await provider.handleIncomingCallFromNotification(
          reconstructed,
          showSystemUi: false,
        );
      }

      if (provider.incomingCall?.callId == callId) {
        unawaited(provider.acceptIncomingCall());
      }
      if (provider.activeCall != null &&
          !provider.activeCall!.isTerminated &&
          !provider.isCallScreenVisible) {
        _pushCallScreenSafely();
      }
    } finally {
      _acceptingCallIds.remove(callId);
    }
  }

  void _pushCallScreenSafely() {
    try {
      AppRoutes.router.pushNamed('callScreen');
    } catch (e) {
      logW('⚠️ [IncomingCallCoordinator] Route push note: $e');
    }
  }

  CallKitParams _buildCallKitParams(CallModel call) {
    final callId = call.callId;
    return CallKitParams(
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
        'receiverId': call.receiverId,
        'startedAt': (call.startedAt ?? DateTime.now().toUtc())
            .toIso8601String(),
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
        ringtonePath: 'ringtone_default',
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
  }

  /// Show native full-screen incoming call UI with phone's mobile ringtone.
  /// Returns `true` if native CallKit UI was displayed cleanly.
  Future<bool> showIncomingCall(CallModel call) async {
    final callId = call.callId;
    if (_activeCallKitIds.contains(callId)) {
      logI(
        '🛡️ [IncomingCallCoordinator] Call $callId already ringing on CallKit',
      );
      return true;
    }

    // Check if the background FCM isolate already displayed (or user accepted) CallKit for this callId
    try {
      final rawActive = await FlutterCallkitIncoming.activeCalls();
      if (rawActive is List) {
        for (final raw in rawActive) {
          if (raw is Map && raw['id']?.toString() == callId) {
            final accepted =
                raw['accepted'] == true ||
                raw['isAccepted'] == true ||
                raw['accepted'] == 1;
            _activeCallKitIds.add(callId);
            if (accepted) {
              unawaited(_acceptCallFromCallKitBody(raw));
            } else {
              logI(
                '🛡️ [IncomingCallCoordinator] CallKit notification already active from background isolate for $callId',
              );
            }
            return true;
          }
        }
      }
    } catch (_) {}

    _activeCallKitIds.add(callId);

    final params = _buildCallKitParams(call);

    try {
      await FlutterCallkitIncoming.showCallkitIncoming(params);
      logI('🔔 [IncomingCallCoordinator] CallKit UI displayed for $callId');
      return true;
    } catch (e) {
      _activeCallKitIds.remove(callId);
      logE('❌ [IncomingCallCoordinator] Error showing CallKit UI', error: e);
      return false;
    }
  }

  /// Stop incoming ringtone/banner WITHOUT triggering native ACTION_CALL_ENDED
  /// or ACTION_CALL_DECLINE (used when accepting via the in-app overlay or CallKit).
  Future<void> markIncomingCallAccepted(CallModel call) async {
    final callId = call.callId;
    final wasShownInAppRing = _activeCallKitIds.remove(callId);
    try {
      var alreadyAcceptedInCallKit = false;
      final rawCalls = await FlutterCallkitIncoming.activeCalls();
      if (rawCalls is List) {
        for (final raw in rawCalls) {
          if (raw is Map && raw['id']?.toString() == callId) {
            alreadyAcceptedInCallKit =
                raw['accepted'] == true ||
                raw['isAccepted'] == true ||
                raw['accepted'] == 1;
            break;
          }
        }
      }
      if (!alreadyAcceptedInCallKit && wasShownInAppRing) {
        await FlutterCallkitIncoming.hideCallkitIncoming(
          _buildCallKitParams(call),
        );
      }
    } catch (e) {
      logW('⚠️ [IncomingCallCoordinator] markIncomingCallAccepted note: $e');
    }
  }

  /// Notify native CallKit subsystem that peer media connected.
  Future<void> markCallConnected(String callId) async {
    try {
      await FlutterCallkitIncoming.setCallConnected(callId);
    } catch (_) {}
  }

  /// Dismiss native incoming call screen when caller cancels or call ends
  Future<void> endIncomingCall(String callId) async {
    _activeCallKitIds.remove(callId);
    _programmaticEndIds.add(callId);
    try {
      await FlutterCallkitIncoming.endCall(callId);
      logI('🧹 [IncomingCallCoordinator] Dismissed CallKit UI for $callId');
    } catch (e) {
      _programmaticEndIds.remove(callId);
      logW('⚠️ [IncomingCallCoordinator] endCall note: $e');
    }
  }

  /// Dismiss all active CallKit surfaces
  Future<void> endAllCalls() async {
    _programmaticEndIds.addAll(_activeCallKitIds);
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
