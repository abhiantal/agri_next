// ============================================================
// FILE: lib/features/calling/providers/call_provider.dart
// PURPOSE: State provider managing active VoIP WebRTC calls, signaling, synchronized duration, and chat bubbles
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/call_model.dart';
import '../repositories/call_session_repository.dart';
import '../services/webrtc_call_service.dart';
import '../services/call_ringtone_service.dart';

class CallProvider extends ChangeNotifier {
  final WebRTCCallService _webrtcService = WebRTCCallService();
  final CallSessionRepository _callSessionRepo = CallSessionRepository();
  final CallRingtoneService _ringtoneService = CallRingtoneService();

  CallModel? _activeCall;
  CallModel? get activeCall => _activeCall;

  CallModel? _incomingCall;
  CallModel? get incomingCall => _incomingCall;

  String? _incomingSdpOffer;

  bool _isDisposed = false;
  bool _isMuted = false;
  bool get isMuted => _isMuted;

  bool _isCameraOff = false;
  bool get isCameraOff => _isCameraOff;

  bool _isSpeakerOn = false;
  bool get isSpeakerOn => _isSpeakerOn;

  int _callDurationSeconds = 0;
  int get callDurationSeconds => _callDurationSeconds;

  Timer? _durationTimer;
  StreamSubscription<List<CallModel>>? _incomingCallStreamSub;
  String? _currentUserId;
  String? get currentUserId => _currentUserId;

  WebRTCCallService get webrtcService => _webrtcService;
  RTCVideoRenderer get localRenderer => _webrtcService.localRenderer;
  RTCVideoRenderer get remoteRenderer => _webrtcService.remoteRenderer;

  String get formattedDuration {
    final minutes = (_callDurationSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_callDurationSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// Initialize listener for current user
  void initialize({required String userId}) {
    if (_currentUserId == userId) return;
    _currentUserId = userId;

    // 1. WebRTC Signaling listener via Supabase Realtime Broadcast
    _webrtcService.listenForIncomingCalls(
      currentUserId: userId,
      onIncomingCall: (call, sdpOffer) {
        // If already in an active call, reject incoming call as busy
        if (_activeCall != null && !_activeCall!.isEnded) {
          _webrtcService.rejectCall(call: call, reason: 'User is busy');
          return;
        }

        _incomingCall = call;
        _incomingSdpOffer = sdpOffer;
        _ringtoneService.playIncomingRingtone();
        notifyListeners();
        logI('🔔 CallProvider: Incoming call from ${call.callerName}');
      },
      onCallCancelled: (callId) {
        if (_incomingCall?.callId == callId) {
          logI(
            '📞 CallProvider: Incoming call $callId was cancelled by caller',
          );
          final call = _incomingCall!;
          _incomingCall = null;
          _incomingSdpOffer = null;
          _ringtoneService.stop();
          notifyListeners();

          // Record missed call bubble in recipient's conversation screen
          _recordCallMessage(
            call: call,
            status: CallStatus.missed,
            durationSeconds: 0,
          );
        }
      },
    );

    // 2. Dual fallback listener via PowerSync database
    _incomingCallStreamSub?.cancel();
    _incomingCallStreamSub = _callSessionRepo
        .watchActiveIncomingCalls(userId)
        .listen((activeCalls) {
          if (activeCalls.isNotEmpty) {
            final incoming = activeCalls.first;
            final startedAt = incoming.startedAt ?? DateTime.now();
            final age = DateTime.now().difference(startedAt).inSeconds;

            if (age < 45 && _activeCall == null) {
              if (_incomingCall?.callId != incoming.callId) {
                _incomingCall = incoming;
                _ringtoneService.playIncomingRingtone();
                notifyListeners();
                logI(
                  '🔔 CallProvider: Incoming call detected via PowerSync from ${incoming.callerName}',
                );
              }
            }
          } else if (_incomingCall != null && _activeCall == null) {
            // Do NOT prematurely kill the incoming call or ringtone during PowerSync sync debounce!
            // Only dismiss if the call has exceeded the 45-second timeout window.
            final startedAt = _incomingCall!.startedAt ?? DateTime.now();
            final elapsed = DateTime.now().difference(startedAt).inSeconds;
            if (elapsed >= 45) {
              final call = _incomingCall!;
              _incomingCall = null;
              _incomingSdpOffer = null;
              _ringtoneService.stop();
              notifyListeners();

              // Record missed call bubble in recipient's conversation screen
              _recordCallMessage(
                call: call,
                status: CallStatus.missed,
                durationSeconds: 0,
              );
            }
          }
        });
  }

  /// Handle incoming call triggered directly by FCM notification banner tap or payload
  void handleIncomingCallFromNotification(CallModel call) {
    if (_activeCall != null) return;
    if (_incomingCall?.callId == call.callId) return;

    _incomingCall = call;
    _ringtoneService.playIncomingRingtone();
    notifyListeners();
    logI(
      '🔔 CallProvider: Incoming call activated from notification banner from ${call.callerName}',
    );
  }

  /// Start an outgoing call
  Future<void> startCall({
    required String callerId,
    required String callerName,
    String? callerAvatar,
    required String receiverId,
    required String receiverName,
    String? receiverAvatar,
    required String chatId,
    required CallType type,
  }) async {
    final callId = const Uuid().v4();
    _activeCall = CallModel(
      callId: callId,
      callerId: callerId,
      callerName: callerName,
      callerAvatar: callerAvatar,
      receiverId: receiverId,
      receiverName: receiverName,
      receiverAvatar: receiverAvatar,
      chatId: chatId,
      type: type,
      status: CallStatus.calling,
      startedAt: DateTime.now(),
      isSpeakerOn: type == CallType.video,
    );

    _isMuted = false;
    _isCameraOff = false;
    _isSpeakerOn = type == CallType.video;
    _callDurationSeconds = 0;
    notifyListeners();

    // Start outgoing ringback tone
    _ringtoneService.playOutgoingRingtone();

    // Persist to call_sessions table
    _callSessionRepo.createCallSession(_activeCall!);

    try {
      await _webrtcService.initiateCall(
        call: _activeCall!,
        onConnected: ([connectedAtMs]) {
          _onCallConnected(connectedAtMs);
        },
        onEnded: () {
          endCall();
        },
        onRejected: (reason) {
          _onCallRejected(reason);
        },
      );
    } catch (e) {
      logE('❌ CallProvider: Failed to initiate call: $e');
      endCall();
    }
  }

  /// Accept incoming call immediately
  Future<void> acceptIncomingCall() async {
    if (_incomingCall == null) return;
    final call = _incomingCall!;
    final offer = _incomingSdpOffer ?? '';

    _activeCall = call.copyWith(status: CallStatus.connected);
    _incomingCall = null;
    _incomingSdpOffer = null;
    _isMuted = false;
    _isCameraOff = false;
    _isSpeakerOn = call.isVideo;
    _callDurationSeconds = 0;

    // Stop ringtone immediately upon accept
    _ringtoneService.stop();
    notifyListeners();

    try {
      await _webrtcService.acceptCall(
        call: call,
        sdpOffer: offer,
        onConnected: ([connectedAtMs]) {
          _onCallConnected(connectedAtMs);
        },
        onEnded: () {
          endCall();
        },
      );
    } catch (e) {
      logE('❌ CallProvider: Failed to accept call: $e');
      endCall();
    }
  }

  /// Alias for acceptIncomingCall
  Future<void> answerCall() => acceptIncomingCall();

  /// Reject incoming call immediately
  Future<void> rejectIncomingCall() async {
    if (_incomingCall == null) return;
    final call = _incomingCall!;
    _incomingCall = null;
    _incomingSdpOffer = null;

    // Stop ringtone immediately upon reject
    _ringtoneService.stop();
    notifyListeners();

    // Record rejected call bubble in conversation
    _recordCallMessage(
      call: call,
      status: CallStatus.rejected,
      durationSeconds: 0,
    );

    _callSessionRepo.updateCallStatus(
      call.callId,
      CallStatus.rejected,
      receiverId: call.receiverId,
    );
    unawaited(
      _webrtcService.rejectCall(call: call, reason: 'Declined by user'),
    );
  }

  /// Handle call connection with authoritative synchronized timestamp
  void _onCallConnected([int? connectedAtMs]) {
    if (_activeCall == null) return;
    _ringtoneService.stop();

    final connectedAt = connectedAtMs != null
        ? DateTime.fromMillisecondsSinceEpoch(connectedAtMs)
        : DateTime.now();

    _activeCall = _activeCall!.copyWith(
      status: CallStatus.connected,
      startedAt: _activeCall!.startedAt ?? connectedAt,
      connectedAt: connectedAt,
    );
    _startDurationTimer();
    notifyListeners();
    _callSessionRepo.updateCallStatus(
      _activeCall!.callId,
      CallStatus.connected,
      connectedAt: connectedAt,
    );
    logI(
      '🎉 CallProvider: Call connected with synchronized timestamp: $connectedAt',
    );
  }

  void _onCallRejected(String reason) {
    if (_activeCall == null) return;
    _ringtoneService.stop();
    final call = _activeCall!;
    _activeCall = call.copyWith(status: CallStatus.rejected);
    _stopDurationTimer();
    notifyListeners();

    _recordCallMessage(
      call: call,
      status: CallStatus.rejected,
      durationSeconds: 0,
    );
    _callSessionRepo.updateCallStatus(
      call.callId,
      CallStatus.rejected,
      receiverId: call.receiverId,
    );
    logI('⚠️ CallProvider: Call rejected: $reason');

    // Auto-dismiss screen after brief moment so caller sees rejection status
    Future.delayed(const Duration(milliseconds: 600), () {
      if (_activeCall?.callId == call.callId) {
        endCall();
      }
    });
  }

  /// Synchronized drift-free call duration timer
  void _startDurationTimer() {
    _durationTimer?.cancel();
    _updateDuration();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateDuration();
    });
  }

  void _updateDuration() {
    final connectedAt = _activeCall?.connectedAt;
    if (connectedAt != null) {
      final diff = DateTime.now().difference(connectedAt).inSeconds;
      _callDurationSeconds = diff > 0 ? diff : 0;
    } else {
      _callDurationSeconds = 0;
    }
    notifyListeners();
  }

  void _stopDurationTimer() {
    _durationTimer?.cancel();
    _durationTimer = null;
  }

  /// Toggle microphone mute
  void toggleMute() {
    _isMuted = !_isMuted;
    _webrtcService.toggleMute(_isMuted);
    _activeCall = _activeCall?.copyWith(isMuted: _isMuted);
    notifyListeners();
  }

  /// Toggle video camera on/off
  void toggleCamera() {
    _isCameraOff = !_isCameraOff;
    _webrtcService.toggleCamera(_isCameraOff);
    _activeCall = _activeCall?.copyWith(isCameraOff: _isCameraOff);
    notifyListeners();
  }

  /// Toggle speakerphone
  void toggleSpeaker() {
    _isSpeakerOn = !_isSpeakerOn;
    _webrtcService.setSpeakerphoneOn(_isSpeakerOn);
    _activeCall = _activeCall?.copyWith(isSpeakerOn: _isSpeakerOn);
    notifyListeners();
  }

  /// Switch front/back camera
  Future<void> switchCamera() async {
    await _webrtcService.switchCamera();
    notifyListeners();
  }

  bool get isScreenSharing => _webrtcService.isScreenSharing;

  /// Toggle OS screen share
  Future<bool> toggleScreenShare() async {
    final result = await _webrtcService.toggleScreenShare();
    notifyListeners();
    return result;
  }

  /// End active call with immediate responsive UI transition
  Future<void> endCall() async {
    _stopDurationTimer();
    _ringtoneService.stop();

    final active = _activeCall;
    if (active == null) return;

    final now = DateTime.now();
    final int finalDuration = active.connectedAt != null
        ? now.difference(active.connectedAt!).inSeconds.clamp(0, 86400)
        : _callDurationSeconds;

    final finalStatus = active.connectedAt != null
        ? CallStatus.ended
        : CallStatus.missed;

    // 1. Record call log bubble to chat conversation
    _recordCallMessage(
      call: active,
      status: finalStatus,
      durationSeconds: finalDuration,
    );

    // 2. Persist status and final duration in call_sessions table
    _callSessionRepo.updateCallStatus(
      active.callId,
      CallStatus.ended,
      endedAt: now,
      durationSeconds: finalDuration,
      receiverId: active.receiverId,
    );

    // 3. Immediately reset state so UI dismisses without freezing
    _activeCall = null;
    _incomingCall = null;
    _incomingSdpOffer = null;
    _callDurationSeconds = 0;
    notifyListeners();

    // 4. Teardown WebRTC media and network in background asynchronously
    unawaited(
      _webrtcService.endCall(
        receiverId: active.receiverId,
        callId: active.callId,
      ),
    );
  }

  /// Insert a dedicated call event message into the chat_messages stream
  Future<void> _recordCallMessage({
    required CallModel call,
    required CallStatus status,
    required int durationSeconds,
  }) async {
    String resolvedChatId = call.chatId;
    if (resolvedChatId.isEmpty) {
      try {
        final rows = await PowerSyncService().db.getAll(
          '''
          SELECT c.id FROM chats c
          JOIN chat_members m1 ON m1.chat_id = c.id AND m1.user_id = ?
          JOIN chat_members m2 ON m2.chat_id = c.id AND m2.user_id = ?
          WHERE c.type = 'direct'
          LIMIT 1
          ''',
          [call.callerId, call.receiverId],
        );
        if (rows.isNotEmpty) {
          resolvedChatId = rows.first['id'].toString();
        }
      } catch (e) {
        logW('⚠️ CallProvider: Failed to query direct chatId for call: $e');
      }
    }
    if (resolvedChatId.isEmpty) {
      logW('⚠️ CallProvider: No chatId found for call ${call.callId}, skipping message bubble');
      return;
    }

    try {
      final messageId = const Uuid().v4();
      final now = DateTime.now().toUtc();
      final isVideo = call.isVideo;

      String textDescription;
      if (status == CallStatus.connected || status == CallStatus.ended) {
        if (durationSeconds > 0) {
          final m = durationSeconds ~/ 60;
          final s = durationSeconds % 60;
          final durStr = m > 0 ? '${m}m ${s}s' : '${s}s';
          textDescription = isVideo
              ? 'Video call • $durStr'
              : 'Voice call • $durStr';
        } else {
          textDescription = isVideo ? 'Video call' : 'Voice call';
        }
      } else if (status == CallStatus.rejected) {
        textDescription = isVideo
            ? 'Declined video call'
            : 'Declined voice call';
      } else if (status == CallStatus.missed) {
        textDescription = isVideo ? 'Missed video call' : 'Missed voice call';
      } else {
        textDescription = isVideo ? 'Video call' : 'Voice call';
      }

      final meta = {
        'call_id': call.callId,
        'caller_id': call.callerId,
        'caller_name': call.callerName,
        'receiver_id': call.receiverId,
        'receiver_name': call.receiverName,
        'is_video': isVideo,
        'call_status': status.name,
        'status': status.name,
        'duration_seconds': durationSeconds,
      };

      await PowerSyncService().db.writeTransaction((tx) async {
        await tx.execute(
          '''
          INSERT INTO chat_messages (
            id, chat_id, sender_id, type, text_content, metadata,
            status, is_edited, is_deleted, is_pinned,
            created_at, sent_at, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [
            messageId,
            resolvedChatId,
            call.callerId,
            'call',
            textDescription,
            jsonEncode(meta),
            'sent',
            0,
            0,
            0,
            now.toIso8601String(),
            now.toIso8601String(),
            now.toIso8601String(),
          ],
        );

        await tx.execute(
          'UPDATE chats SET last_message_at = ?, updated_at = ? WHERE id = ?',
          [now.toIso8601String(), now.toIso8601String(), resolvedChatId],
        );
      });

      logI(
        '📞 Recorded call message bubble in chat $resolvedChatId ($textDescription)',
      );
    } catch (e) {
      logW('⚠️ CallProvider: Could not insert call message bubble: $e');
    }
  }

  void clear() {
    _stopDurationTimer();
    _ringtoneService.stop();
    _incomingCallStreamSub?.cancel();
    _incomingCallStreamSub = null;
    _webrtcService.endCall(
      receiverId: _activeCall?.receiverId,
      callId: _activeCall?.callId,
    );
    _webrtcService.stopListeningForIncomingCalls();
    _activeCall = null;
    _incomingCall = null;
    _incomingSdpOffer = null;
    _currentUserId = null;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _stopDurationTimer();
    _ringtoneService.stop();
    _incomingCallStreamSub?.cancel();
    _incomingCallStreamSub = null;
    _webrtcService.dispose();
    super.dispose();
  }
}
