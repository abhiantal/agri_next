import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import '../models/call_model.dart';
import '../providers/call_provider.dart';
import '../services/call_permission_service.dart';

class IncomingCallOverlay extends StatelessWidget {
  const IncomingCallOverlay({super.key});

  void _openCallScreen(BuildContext context, CallProvider callProvider) {
    if (callProvider.isCallScreenVisible) return;
    try {
      AppRoutes.router.pushNamed('callScreen');
    } catch (_) {
      if (context.mounted) {
        context.pushNamed('callScreen');
      }
    }
  }

  Future<void> _handleAccept(
    BuildContext context,
    CallProvider callProvider,
    CallModel incomingCall,
  ) async {
    if (callProvider.incomingCall == null && callProvider.activeCall == null) {
      return;
    }
    final granted = await CallPermissionService().checkPermissions(
      context: context,
      isVideo: incomingCall.isVideo,
      onProceedAsVoice: () {
        if (callProvider.incomingCall != null) {
          unawaited(callProvider.acceptIncomingCall());
          if (context.mounted) _openCallScreen(context, callProvider);
        }
      },
    );
    if (!granted) return;

    unawaited(callProvider.acceptIncomingCall());
    if (context.mounted) {
      _openCallScreen(context, callProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final callProvider = context.watch<CallProvider>();
    final incomingCall = callProvider.incomingCall;
    final activeCall = callProvider.activeCall;

    if (incomingCall != null) {
      return _buildIncomingBanner(context, callProvider, incomingCall);
    }

    if (activeCall != null &&
        !activeCall.isTerminated &&
        !callProvider.isCallScreenVisible) {
      return _buildMinimizedActiveCallBar(context, callProvider, activeCall);
    }

    return const SizedBox.shrink();
  }

  Widget _buildIncomingBanner(
    BuildContext context,
    CallProvider callProvider,
    CallModel incomingCall,
  ) {
    final isVideo = incomingCall.isVideo;

    return Positioned(
      top: MediaQuery.paddingOf(context).top + 12,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppLayout.spaceLg,
                vertical: AppLayout.spaceLg,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFF131B2B).withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isVideo
                      ? Colors.cyanAccent.withValues(alpha: 0.5)
                      : Colors.greenAccent.withValues(alpha: 0.5),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.6),
                    blurRadius: 24,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Caller Avatar
                  UserAvatarCached(
                    imageUrl: incomingCall.callerAvatar,
                    name: incomingCall.callerName,
                    size: 52,
                  ),
                  const SizedBox(width: 14),

                  // Caller Name & Call Type
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          incomingCall.callerName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              isVideo
                                  ? Icons.videocam_rounded
                                  : Icons.call_rounded,
                              size: 14,
                              color: isVideo
                                  ? Colors.cyanAccent
                                  : Colors.greenAccent,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                isVideo
                                    ? 'Incoming Video Call'
                                    : 'Incoming Voice Call',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontSize: 13,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Decline Button
                  Semantics(
                    label: 'Decline Call',
                    button: true,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        callProvider.rejectIncomingCall();
                      },
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.redAccent,
                        ),
                        child: const Icon(
                          Icons.call_end_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  // Accept Button
                  Semantics(
                    label: 'Accept Call',
                    button: true,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        _handleAccept(context, callProvider, incomingCall);
                      },
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.greenAccent.shade700,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.greenAccent.withValues(alpha: 0.4),
                              blurRadius: 10,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: Icon(
                          isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMinimizedActiveCallBar(
    BuildContext context,
    CallProvider callProvider,
    CallModel activeCall,
  ) {
    final myId = callProvider.currentUserId;
    final isCaller = myId != null && myId == activeCall.callerId;
    final otherName = isCaller
        ? activeCall.receiverName
        : activeCall.callerName;
    final otherAvatar = isCaller
        ? activeCall.receiverAvatar
        : activeCall.callerAvatar;
    final isConnected = activeCall.isConnected;

    return Positioned(
      top: MediaQuery.paddingOf(context).top + 8,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            _openCallScreen(context, callProvider);
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A1424).withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: (isConnected
                            ? Colors.greenAccent
                            : Colors.cyanAccent)
                        .withValues(alpha: 0.55),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.5),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    UserAvatarCached(
                      imageUrl: otherAvatar,
                      name: otherName,
                      size: 36,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            otherName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: isConnected
                                      ? Colors.greenAccent
                                      : Colors.amberAccent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  isConnected
                                      ? '${activeCall.isVideo ? 'Video' : 'Voice'} • ${callProvider.formattedDuration}'
                                      : '${activeCall.statusDisplay} • Tap to return',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.jetBrainsMono(
                                    color: Colors.cyanAccent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        callProvider.toggleMute();
                      },
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: callProvider.isMuted
                              ? Colors.redAccent.withValues(alpha: 0.25)
                              : Colors.white.withValues(alpha: 0.12),
                        ),
                        child: Icon(
                          callProvider.isMuted
                              ? Icons.mic_off_rounded
                              : Icons.mic_rounded,
                          color: callProvider.isMuted
                              ? Colors.redAccent
                              : Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.heavyImpact();
                        callProvider.endCall(reason: 'ended');
                      },
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFE60039),
                        ),
                        child: const Icon(
                          Icons.call_end_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
