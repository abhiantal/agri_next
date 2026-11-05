import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import '../models/call_model.dart';
import '../providers/call_provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

class CallScreen extends StatefulWidget {
  const CallScreen({super.key});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  Offset _pipPosition = const Offset(20, 50);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final callProvider = context.watch<CallProvider>();
    final call = callProvider.activeCall;

    if (call == null) {
      // If call is terminated, exit screen
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      });
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CircularProgressIndicator(color: Colors.cyanAccent),
        ),
      );
    }

    final isVideo = call.isVideo;
    final isConnected = call.isConnected;
    final myId = callProvider.currentUserId;
    final isCaller = myId != null && myId == call.callerId;
    final otherPartyName = isCaller ? call.receiverName : call.callerName;
    final otherPartyAvatar = isCaller ? call.receiverAvatar : call.callerAvatar;

    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0E17),
        body: Stack(
          children: [
            // 1. Remote Feed (Video or Voice Background)
            if (isVideo && isConnected && !callProvider.isCameraOff)
              Positioned.fill(
                child: RTCVideoView(
                  callProvider.remoteRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              )
            else
              _buildVoiceCallBackground(
                name: otherPartyName,
                avatar: otherPartyAvatar,
                call: call,
                duration: callProvider.formattedDuration,
                pulse: _pulseAnimation,
              ),

            // 2. Subtle top vignette
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 180,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.85),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // 3. Top App Bar (Minimize & Security Status)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: Colors.white,
                        size: 32,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Minimize call',
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.cyanAccent.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            color: Colors.cyanAccent,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isConnected
                                ? 'End-to-End Encrypted'
                                : 'Connecting...',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 48), // Spacer balance
                  ],
                ),
              ),
            ),

            // 4. Draggable Local Preview (PiP for Video Call)
            if (isVideo)
              Positioned(
                left: _pipPosition.dx,
                top: _pipPosition.dy,
                child: GestureDetector(
                  onPanUpdate: (details) {
                    setState(() {
                      _pipPosition += details.delta;
                    });
                  },
                  child: Container(
                    width: 110,
                    height: 155,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E2638),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.5),
                          blurRadius: 16,
                          spreadRadius: 2,
                        ),
                      ],
                      border: Border.all(
                        color: Colors.cyanAccent.withValues(alpha: 0.5),
                        width: 1.5,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: callProvider.isCameraOff
                        ? const Center(
                            child: Icon(
                              Icons.videocam_off,
                              color: Colors.white38,
                              size: 28,
                            ),
                          )
                        : RTCVideoView(
                            callProvider.localRenderer,
                            mirror: true,
                            objectFit: RTCVideoViewObjectFit
                                .RTCVideoViewObjectFitCover,
                          ),
                  ),
                ),
              ),

            // 5. Bottom Controls Bar
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: _buildControlsBar(context, callProvider, isVideo),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVoiceCallBackground({
    required String name,
    required String? avatar,
    required CallModel call,
    required String duration,
    required Animation<double> pulse,
  }) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.2),
          radius: 1.2,
          colors: [Color(0xFF1A2639), Color(0xFF0A0E17)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(flex: 2),

            // Glowing Animated Avatar
            ScaleTransition(
              scale: pulse,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.cyanAccent.withValues(alpha: 0.3),
                      blurRadius: 40,
                      spreadRadius: 10,
                    ),
                  ],
                ),
                child: UserAvatarCached(
                  imageUrl: avatar,
                  name: name,
                  size: 140,
                ),
              ),
            ),

            const SizedBox(height: 32),

            // Participant Name
            Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),

            const SizedBox(height: 12),

            // Call Status / Duration
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                call.isConnected
                    ? duration
                    : (call.status == CallStatus.rejected
                          ? 'Call Declined'
                          : (call.status == CallStatus.ended
                                ? 'Call Ended'
                                : (call.status == CallStatus.calling
                                      ? 'Ringing...'
                                      : 'Connecting...'))),
                style: TextStyle(
                  color: call.isConnected ? Colors.cyanAccent : Colors.white70,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
            ),

            const Spacer(flex: 3),
          ],
        ),
      ),
    );
  }

  Widget _buildControlsBar(
    BuildContext context,
    CallProvider provider,
    bool isVideo,
  ) {
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.6),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Mute Button
              _buildControlButton(
                icon: provider.isMuted
                    ? Icons.mic_off_rounded
                    : Icons.mic_rounded,
                label: provider.isMuted ? 'Muted' : 'Mute',
                isActive: provider.isMuted,
                onTap: () => provider.toggleMute(),
              ),

              // Camera Toggle (for video calls)
              if (isVideo)
                _buildControlButton(
                  icon: provider.isCameraOff
                      ? Icons.videocam_off_rounded
                      : Icons.videocam_rounded,
                  label: provider.isCameraOff ? 'Camera Off' : 'Camera',
                  isActive: provider.isCameraOff,
                  onTap: () => provider.toggleCamera(),
                ),

              // Flip Camera (for video calls)
              if (isVideo)
                _buildControlButton(
                  icon: Icons.flip_camera_ios_rounded,
                  label: 'Flip',
                  isActive: false,
                  onTap: () => provider.switchCamera(),
                ),

              // Speakerphone
              _buildControlButton(
                icon: provider.isSpeakerOn
                    ? Icons.volume_up_rounded
                    : Icons.volume_down_rounded,
                label: 'Speaker',
                isActive: provider.isSpeakerOn,
                onTap: () => provider.toggleSpeaker(),
              ),

              // Screen Sharing (for tasks, goals, buckets)
              if (isVideo)
                _buildControlButton(
                  icon: provider.isScreenSharing
                      ? Icons.stop_screen_share_rounded
                      : Icons.screen_share_rounded,
                  label: provider.isScreenSharing
                      ? 'Stop Share'
                      : 'Share Screen',
                  isActive: provider.isScreenSharing,
                  onTap: () async {
                    final active = await provider.toggleScreenShare();
                    AppSnackbar.info(
                      title: active
                          ? 'Screen Sharing Active'
                          : 'Screen Sharing Stopped',
                      message: active
                          ? 'Streaming your screen live into call.'
                          : 'Reverted to camera stream.',
                    );
                  },
                ),

              // End Call Button (Glowing Red)
              GestureDetector(
                onTap: () {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                  provider.endCall();
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.redAccent.shade700,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.redAccent.withValues(alpha: 0.6),
                            blurRadius: 20,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.call_end_rounded,
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'End',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isActive
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.12),
              border: Border.all(
                color: isActive
                    ? Colors.cyanAccent
                    : Colors.white.withValues(alpha: 0.2),
              ),
            ),
            child: Icon(
              icon,
              color: isActive ? Colors.black : Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
