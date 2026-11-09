import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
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
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  late AnimationController _waveController;
  Offset _pipPosition = const Offset(20, 80);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.12).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _waveController.dispose();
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
        backgroundColor: Color(0xFF060912),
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
        backgroundColor: const Color(0xFF060912),
        body: Stack(
          children: [
            // ── 1. Remote Feed (Video or Voice Background) ──
            if (isVideo && isConnected)
              Positioned.fill(
                child: RTCVideoView(
                  callProvider.remoteRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              )
            else if (isVideo && !isConnected)
              Positioned.fill(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Full screen camera while ringing/connecting
                    if (!callProvider.isCameraOff)
                      RTCVideoView(
                        callProvider.localRenderer,
                        mirror: true,
                        objectFit:
                            RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      )
                    else
                      Container(color: const Color(0xFF060912)),
                    _buildVideoCallingOverlay(
                      name: otherPartyName,
                      avatar: otherPartyAvatar,
                      call: call,
                      pulse: _pulseAnimation,
                    ),
                  ],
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

            // ── 2. Top Vignette Gradient ──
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

            // ── 3. Top Status Bar (Minimize & Encryption Badge) ──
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
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isConnected
                                  ? Colors.cyanAccent.withValues(alpha: 0.4)
                                  : Colors.amberAccent.withValues(alpha: 0.4),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isConnected
                                    ? Icons.lock_rounded
                                    : Icons.sync_rounded,
                                color: isConnected
                                    ? Colors.cyanAccent
                                    : Colors.amberAccent,
                                size: 14,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                isConnected
                                    ? (isVideo
                                        ? 'HD WebRTC Video • Encrypted'
                                        : 'HD VoIP Audio • Encrypted')
                                    : 'Connecting...',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 48), // Balance spacing
                  ],
                ),
              ),
            ),

            // ── 4. Draggable Local PiP Card (When Video is Connected) ──
            if (isVideo && isConnected)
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
                    width: 118,
                    height: 168,
                    decoration: BoxDecoration(
                      color: const Color(0xFF131B2B),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.65),
                          blurRadius: 20,
                          spreadRadius: 3,
                        ),
                        BoxShadow(
                          color: Colors.cyanAccent.withValues(alpha: 0.25),
                          blurRadius: 10,
                          spreadRadius: 1,
                        ),
                      ],
                      border: Border.all(
                        color: Colors.cyanAccent.withValues(alpha: 0.7),
                        width: 1.5,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        callProvider.isCameraOff
                            ? Container(
                                color: const Color(0xFF0F172A),
                                child: const Center(
                                  child: Icon(
                                    Icons.videocam_off_rounded,
                                    color: Colors.white38,
                                    size: 30,
                                  ),
                                ),
                              )
                            : RTCVideoView(
                                callProvider.localRenderer,
                                mirror: true,
                                objectFit: RTCVideoViewObjectFit
                                    .RTCVideoViewObjectFitCover,
                              ),
                        // Quick switch camera button in PiP corner
                        Positioned(
                          bottom: 6,
                          right: 6,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              callProvider.switchCamera();
                            },
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white24,
                                  width: 1,
                                ),
                              ),
                              child: const Icon(
                                Icons.flip_camera_ios_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // ── 5. Floating Bottom Controls Dock ──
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

  Widget _buildVideoCallingOverlay({
    required String name,
    required String? avatar,
    required CallModel call,
    required Animation<double> pulse,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ScaleTransition(
              scale: pulse,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.cyanAccent.withValues(alpha: 0.35),
                      blurRadius: 36,
                      spreadRadius: 8,
                    ),
                  ],
                ),
                child: UserAvatarCached(
                  imageUrl: avatar,
                  name: name,
                  size: 110,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.cyanAccent.withValues(alpha: 0.4),
                ),
              ),
              child: const Text(
                'Ringing HD Video Call...',
                style: TextStyle(
                  color: Colors.cyanAccent,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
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
          radius: 1.3,
          colors: [
            Color(0xFF0F2038),
            Color(0xFF080D1A),
            Color(0xFF03060C),
          ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(flex: 2),

            // Animated Concentric Soundwave Aura
            Stack(
              alignment: Alignment.center,
              children: [
                // Wave Ripple 1
                AnimatedBuilder(
                  animation: _waveController,
                  builder: (context, _) {
                    final factor = _waveController.value;
                    return Container(
                      width: 140 + (factor * 70),
                      height: 140 + (factor * 70),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.cyanAccent
                              .withValues(alpha: (1.0 - factor) * 0.35),
                          width: 2,
                        ),
                      ),
                    );
                  },
                ),

                // Wave Ripple 2
                AnimatedBuilder(
                  animation: _waveController,
                  builder: (context, _) {
                    final factor = (_waveController.value + 0.5) % 1.0;
                    return Container(
                      width: 140 + (factor * 70),
                      height: 140 + (factor * 70),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF00F2FE)
                              .withValues(alpha: (1.0 - factor) * 0.25),
                          width: 1.5,
                        ),
                      ),
                    );
                  },
                ),

                // Glowing Breathing Avatar
                ScaleTransition(
                  scale: pulse,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.cyanAccent.withValues(alpha: 0.35),
                          blurRadius: 40,
                          spreadRadius: 8,
                        ),
                      ],
                    ),
                    child: UserAvatarCached(
                      imageUrl: avatar,
                      name: name,
                      size: 136,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 36),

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

            const SizedBox(height: 14),

            // Call Status / Synchronized Duration
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: call.isConnected
                      ? Colors.cyanAccent.withValues(alpha: 0.35)
                      : Colors.white.withValues(alpha: 0.15),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (call.isConnected) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Colors.greenAccent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      duration,
                      style: GoogleFonts.jetBrainsMono(
                        color: Colors.cyanAccent,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ] else ...[
                    Text(
                      call.status == CallStatus.rejected
                          ? 'Call Declined'
                          : (call.status == CallStatus.ended
                              ? 'Call Ended'
                              : (call.status == CallStatus.calling
                                  ? 'Ringing...'
                                  : 'Connecting...')),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Audio Waveform Visualizer Bars when Connected
            if (call.isConnected) ...[
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(7, (i) {
                  return AnimatedBuilder(
                    animation: _waveController,
                    builder: (context, _) {
                      final phase = (i * 0.15 + _waveController.value) % 1.0;
                      final h = 8.0 + (phase * 22.0);
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: 4,
                        height: h,
                        decoration: BoxDecoration(
                          color: Colors.cyanAccent
                              .withValues(alpha: 0.4 + (phase * 0.6)),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    },
                  );
                }),
              ),
            ],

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
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 38),
          decoration: BoxDecoration(
            color: const Color(0xFF070B14).withValues(alpha: 0.78),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: 0.12),
                width: 1,
              ),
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
                label: provider.isMuted ? 'Unmute' : 'Mute',
                isActive: provider.isMuted,
                activeColor: Colors.redAccent,
                onTap: () {
                  HapticFeedback.lightImpact();
                  provider.toggleMute();
                },
              ),

              // Camera Toggle (for video calls)
              if (isVideo)
                _buildControlButton(
                  icon: provider.isCameraOff
                      ? Icons.videocam_off_rounded
                      : Icons.videocam_rounded,
                  label: provider.isCameraOff ? 'Camera On' : 'Camera',
                  isActive: provider.isCameraOff,
                  activeColor: Colors.redAccent,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    provider.toggleCamera();
                  },
                ),

              // Flip Camera (for video calls)
              if (isVideo)
                _buildControlButton(
                  icon: Icons.flip_camera_ios_rounded,
                  label: 'Flip',
                  isActive: false,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    provider.switchCamera();
                  },
                ),

              // Speakerphone
              _buildControlButton(
                icon: provider.isSpeakerOn
                    ? Icons.volume_up_rounded
                    : Icons.volume_down_rounded,
                label: 'Speaker',
                isActive: provider.isSpeakerOn,
                activeColor: Colors.cyanAccent,
                onTap: () {
                  HapticFeedback.lightImpact();
                  provider.toggleSpeaker();
                },
              ),

              // Screen Sharing
              if (isVideo)
                _buildControlButton(
                  icon: provider.isScreenSharing
                      ? Icons.stop_screen_share_rounded
                      : Icons.screen_share_rounded,
                  label: provider.isScreenSharing
                      ? 'Stop Share'
                      : 'Share Screen',
                  isActive: provider.isScreenSharing,
                  activeColor: Colors.greenAccent,
                  onTap: () async {
                    HapticFeedback.mediumImpact();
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

              // End Call Button (Glowing Red Gradient)
              GestureDetector(
                onTap: () {
                  HapticFeedback.heavyImpact();
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                  provider.endCall();
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFFF3366),
                            Color(0xFFE60039),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFFF3366)
                                .withValues(alpha: 0.65),
                            blurRadius: 22,
                            spreadRadius: 3,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.call_end_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'End',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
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
    Color? activeColor,
    required VoidCallback onTap,
  }) {
    final effectiveActiveColor = activeColor ?? Colors.cyanAccent;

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
                  ? effectiveActiveColor.withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.1),
              border: Border.all(
                color: isActive
                    ? effectiveActiveColor
                    : Colors.white.withValues(alpha: 0.18),
                width: isActive ? 1.8 : 1,
              ),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: effectiveActiveColor.withValues(alpha: 0.35),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              icon,
              color: isActive ? effectiveActiveColor : Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: isActive
                  ? effectiveActiveColor
                  : Colors.white.withValues(alpha: 0.7),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
