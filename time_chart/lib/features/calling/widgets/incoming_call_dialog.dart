import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import '../providers/call_provider.dart';

class IncomingCallOverlay extends StatelessWidget {
  const IncomingCallOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final callProvider = context.watch<CallProvider>();
    final incomingCall = callProvider.incomingCall;

    if (incomingCall == null) {
      return const SizedBox.shrink();
    }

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
                color: const Color(0xFF131B2B).withValues(alpha: 0.92),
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
                                  color: Colors.white.withValues(alpha: 0.7),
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
                        if (callProvider.incomingCall == null &&
                            callProvider.activeCall == null) {
                          return;
                        }
                        callProvider.acceptIncomingCall();
                        try {
                          AppRoutes.router.pushNamed('callScreen');
                        } catch (_) {
                          if (context.mounted) {
                            context.pushNamed('callScreen');
                          }
                        }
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
}
