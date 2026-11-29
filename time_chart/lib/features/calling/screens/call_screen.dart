// ==============================================================================
// FILE: lib/features/calling/screens/call_screen.dart
// PURPOSE: Ultra-Premium VoIP Audio & Video Calling Screen
// ==============================================================================

import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import '../models/call_model.dart';
import '../providers/call_provider.dart';

class CallScreen extends StatefulWidget {
  const CallScreen({super.key});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  Offset _pipPosition = const Offset(20, 80);
  bool _hasPopped = false;

  void _safePop() {
    if (!_hasPopped && mounted) {
      _hasPopped = true;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
        return;
      }
      try {
        if (GoRouter.of(context).canPop()) {
          context.pop();
        }
      } catch (_) {}
    }
  }

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Keep screen on during active call
    WakelockPlus.enable().ignore();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
        _pulseController.value = 0.0;
      }
    } else if (!_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    WakelockPlus.disable().ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final callProvider = context.watch<CallProvider>();
    final call = callProvider.activeCall;

    if (call == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _safePop();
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
      onPopInvokedWithResult: (didPop, _) {
        // Minimizing: does NOT end the call!
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF060912),
        body: Stack(
          children: [
            // ── 1. Video Feeds or Voice Background ──
            if (isVideo && isConnected)
              Positioned.fill(
                child: callProvider.isRemoteCameraOff
                    ? _buildCameraOffPlaceholder(
                        otherPartyName,
                        otherPartyAvatar,
                      )
                    : RTCVideoView(
                        callProvider.remoteRenderer,
                        objectFit:
                            RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      ),
              )
            else if (isVideo && !isConnected)
              Positioned.fill(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (!callProvider.isCameraOff)
                      RTCVideoView(
                        callProvider.localRenderer,
                        mirror: true,
                        objectFit:
                            RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      )
                    else
                      Container(color: const Color(0xFF060912)),
                    _buildCallingOverlay(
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

            // ── 3. Top Header Bar (Minimize & Security Status) ──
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
                      onPressed: _safePop,
                      tooltip: 'Minimize call',
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ClipRRect(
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
                                      : Colors.amberAccent.withValues(
                                          alpha: 0.4,
                                        ),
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
                                              ? 'Encrypted Video'
                                              : 'Encrypted Voice')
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
                      ),
                    ),
                    const SizedBox(width: 48), // Balance spacing
                  ],
                ),
              ),
            ),

            // ── 4. Draggable Local PiP (When Video is Connected) ──
            if (isVideo && isConnected)
              Positioned(
                left: _pipPosition.dx,
                top: _pipPosition.dy,
                child: GestureDetector(
                  onPanUpdate: (details) {
                    final size = MediaQuery.sizeOf(context);
                    final padding = MediaQuery.paddingOf(context);
                    final maxDx = math.max(
                      AppLayout.spaceSm,
                      size.width - 126.0,
                    );
                    final maxDy = math.max(
                      padding.top + 60.0,
                      size.height - padding.bottom - 290.0,
                    );
                    setState(() {
                      final next = _pipPosition + details.delta;
                      _pipPosition = Offset(
                        next.dx.clamp(AppLayout.spaceSm, maxDx),
                        next.dy.clamp(padding.top + 60.0, maxDy),
                      );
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

            // ── 5. Bottom Controls Dock with Safe Area Insets ──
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

  Widget _buildCameraOffPlaceholder(String name, String? avatar) {
    return Container(
      color: const Color(0xFF070B14),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            UserAvatarCached(imageUrl: avatar, name: name, size: 110),
            const SizedBox(height: AppLayout.spaceLg),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppLayout.spaceXl,
              ),
              child: Text(
                name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: AppLayout.spaceSm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text(
                'Camera turned off',
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCallingOverlay({
    required String name,
    required String? avatar,
    required CallModel call,
    required Animation<double> pulse,
  }) {
    return Container(
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.5)),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 72),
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
                        blurRadius: 30,
                        spreadRadius: 6,
                      ),
                    ],
                  ),
                  child: UserAvatarCached(
                    imageUrl: avatar,
                    name: name,
                    size: 104,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppLayout.spaceXl,
                ),
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: AppLayout.spaceSm),
              Text(
                call.statusDisplay,
                style: const TextStyle(
                  color: Colors.cyanAccent,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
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
          colors: [Color(0xFF0F2B35), Color(0xFF060912)],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final safeMinHeight = math.max(0.0, constraints.maxHeight - 170.0);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(0, 64, 0, 128),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: safeMinHeight),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ScaleTransition(
                      scale: call.isConnected
                          ? const AlwaysStoppedAnimation(1.0)
                          : pulse,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.cyanAccent.withValues(
                                alpha: call.isConnected ? 0.3 : 0.15,
                              ),
                              blurRadius: 40,
                              spreadRadius: 8,
                            ),
                          ],
                          border: Border.all(
                            color: Colors.cyanAccent.withValues(
                              alpha: call.isConnected ? 0.6 : 0.3,
                            ),
                            width: 2,
                          ),
                        ),
                        child: UserAvatarCached(
                          imageUrl: avatar,
                          name: name,
                          size: 120,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppLayout.spaceXl),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppLayout.spaceXl,
                      ),
                      child: Text(
                        name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Call Status / Monotonic Duration
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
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
                            Flexible(
                              child: Text(
                                duration,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.jetBrainsMono(
                                  color: Colors.cyanAccent,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                          ] else ...[
                            Flexible(
                              child: Text(
                                call.statusDisplay,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.8),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildControlsBar(
    BuildContext context,
    CallProvider provider,
    bool isVideo,
  ) {
    // 🛡️ U1 FIX: Enforce bottom safe-area insets so controls never sit under navigation bar
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final dynamicBottomPadding = math.max(16.0, bottomInset + 12.0);

    final screenWidth = MediaQuery.sizeOf(context).width;
    final minContentWidth = math.max(0.0, screenWidth - 40.0);

    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          padding: EdgeInsets.fromLTRB(20, 20, 20, dynamicBottomPadding),
          decoration: BoxDecoration(
            color: const Color(0xFF070B14).withValues(alpha: 0.85),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: 0.12),
                width: 1,
              ),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: minContentWidth),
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

                  // End Call Button
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.heavyImpact();
                      provider.endCall(reason: 'ended');
                      _safePop();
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
                              colors: [Color(0xFFFF3366), Color(0xFFE60039)],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFFFF3366,
                                ).withValues(alpha: 0.65),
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
                  ? (activeColor ?? Colors.cyanAccent).withValues(alpha: 0.25)
                  : Colors.white.withValues(alpha: 0.1),
              border: Border.all(
                color: isActive
                    ? (activeColor ?? Colors.cyanAccent)
                    : Colors.white.withValues(alpha: 0.15),
                width: 1.5,
              ),
            ),
            child: Icon(
              icon,
              color: isActive
                  ? (activeColor ?? Colors.cyanAccent)
                  : Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: isActive
                  ? (activeColor ?? Colors.cyanAccent)
                  : Colors.white.withValues(alpha: 0.7),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
