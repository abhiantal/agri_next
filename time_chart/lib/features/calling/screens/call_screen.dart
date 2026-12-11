// ==============================================================================
// FILE: lib/features/calling/screens/call_screen.dart
// PURPOSE: Ultra-Premium VoIP Audio & Video Calling Screen
// ==============================================================================

import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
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
  Offset? _pipPosition;
  bool _hasPopped = false;
  bool _controlsVisible = true;
  CallProvider? _callProviderRef;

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

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _callProviderRef?.setCallScreenVisible(true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _callProviderRef = context.read<CallProvider>();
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
    final providerRef = _callProviderRef;
    if (providerRef != null && !providerRef.isDisposed) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!providerRef.isDisposed) {
          providerRef.setCallScreenVisible(false);
        }
      });
    }
    _pulseController.dispose();
    WakelockPlus.disable().ignore();
    super.dispose();
  }

  ({double width, double height, Offset offset}) _pipLayout(
    Size size,
    EdgeInsets padding,
  ) {
    final isShort = size.height < 480;
    final pipW = isShort ? 88.0 : 114.0;
    final pipH = isShort ? 120.0 : 162.0;
    final minX = AppLayout.spaceMd;
    final maxX = math.max(minX, size.width - pipW - AppLayout.spaceMd);
    final minY = padding.top + 68.0;
    final maxY = math.max(minY, size.height - padding.bottom - pipH - 118.0);

    final current = _pipPosition ?? Offset(maxX, minY + 4);
    return (
      width: pipW,
      height: pipH,
      offset: Offset(
        current.dx.clamp(minX, maxX),
        current.dy.clamp(minY, maxY),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final callProvider = context.watch<CallProvider>();
    final call = callProvider.activeCall;

    if (call == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _safePop();
      });
      final disableAnimations =
          MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: const Color(0xFF050811),
          body: Center(
            child: disableAnimations
                ? const Icon(
                    Icons.call_end_rounded,
                    color: Colors.white54,
                    size: 32,
                  )
                : const CircularProgressIndicator(color: Colors.cyanAccent),
          ),
        ),
      );
    }

    final isVideo = call.isVideo;
    final isConnected = call.isConnected || call.isReconnecting;
    final isTerminated = call.isTerminated;
    final myId = callProvider.currentUserId;
    final isCaller = myId != null && myId == call.callerId;
    final otherPartyName = isCaller ? call.receiverName : call.callerName;
    final otherPartyAvatar = isCaller ? call.receiverAvatar : call.callerAvatar;

    final showControls =
        !isVideo || !isConnected || isTerminated || _controlsVisible;
    final screenSize = MediaQuery.sizeOf(context);
    final mediaPadding = MediaQuery.paddingOf(context);
    final pipLayout = _pipLayout(screenSize, mediaPadding);
    final pipOffset = pipLayout.offset;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: true,
        onPopInvokedWithResult: (didPop, _) {
          // Minimizing via back button keeps active call running with floating bar
        },
        child: Scaffold(
          backgroundColor: const Color(0xFF050811),
          body: Stack(
            fit: StackFit.expand,
            children: [
              // ── 0. Guaranteed Full-Screen Ambient Canvas ──
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -0.25),
                      radius: 1.25,
                      colors: [
                        Color(0xFF0E2534),
                        Color(0xFF070D19),
                        Color(0xFF04070E),
                      ],
                    ),
                  ),
                ),
              ),

              // ── 1. Primary Video Feed or Voice Stage ──
              if (isVideo && isConnected)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(() {
                        _controlsVisible = !_controlsVisible;
                      });
                    },
                    child: callProvider.isVideoSwapped
                        ? _buildLocalMainStage(callProvider)
                        : _buildRemoteMainStage(
                            callProvider: callProvider,
                            name: otherPartyName,
                            avatar: otherPartyAvatar,
                            isReconnecting: call.isReconnecting,
                          ),
                  ),
                )
              else if (isVideo && !isConnected)
                Positioned.fill(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (!callProvider.isCameraOff && !isTerminated)
                        _buildSafeVideoView(
                          renderer: callProvider.localRenderer,
                          mirror: true,
                          fallback: const SizedBox.shrink(),
                        ),
                      _buildPreConnectVideoOverlay(
                        name: otherPartyName,
                        avatar: otherPartyAvatar,
                        call: call,
                        errorMessage: callProvider.errorMessage,
                        pulse: _pulseAnimation,
                      ),
                    ],
                  ),
                )
              else
                Positioned.fill(
                  child: _buildVoiceCallBackground(
                    name: otherPartyName,
                    avatar: otherPartyAvatar,
                    call: call,
                    duration: callProvider.formattedDuration,
                    isRemoteMuted: callProvider.isRemoteMuted,
                    errorMessage: callProvider.errorMessage,
                    pulse: _pulseAnimation,
                  ),
                ),

              // ── 2. Top Vignette Gradient ──
              if (showControls)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: mediaPadding.top + 116,
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.78),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // ── 3. Top Header Bar (Positioned Safely Within Status Bar Inset) ──
              if (showControls)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          _buildHeaderCircleButton(
                            icon: Icons.keyboard_arrow_down_rounded,
                            tooltip: 'Minimize call',
                            onTap: _safePop,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _buildTopStatusPill(
                                  call: call,
                                  callProvider: callProvider,
                                  otherPartyName: otherPartyName,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (isVideo && isConnected && !isTerminated)
                            _buildHeaderCircleButton(
                              icon: Icons.cameraswitch_rounded,
                              tooltip: 'Switch video layout',
                              onTap: () {
                                HapticFeedback.selectionClick();
                                callProvider.toggleVideoSwap();
                              },
                            )
                          else
                            const SizedBox(width: 44),
                        ],
                      ),
                    ),
                  ),
                ),

              // ── 4. Draggable PiP Window (When Video Call is Connected) ──
              if (isVideo && isConnected && !isTerminated)
                Positioned(
                  left: pipOffset.dx,
                  top: pipOffset.dy,
                  child: _buildPipCard(
                    context: context,
                    callProvider: callProvider,
                    otherPartyName: otherPartyName,
                    otherPartyAvatar: otherPartyAvatar,
                    screenSize: screenSize,
                    mediaPadding: mediaPadding,
                    pipWidth: pipLayout.width,
                    pipHeight: pipLayout.height,
                  ),
                ),

              // ── 5. Bottom Floating Controls Dock ──
              if (showControls)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: _buildControlsBar(
                    context,
                    callProvider,
                    call,
                    isVideo,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Safely renders [RTCVideoView] ONLY once [renderer.renderVideo] is true so
  /// flutter_webrtc's internal ValueListenableBuilder never freezes on an empty child.
  Widget _buildSafeVideoView({
    required RTCVideoRenderer renderer,
    required bool mirror,
    required Widget fallback,
  }) {
    return ValueListenableBuilder<RTCVideoValue>(
      valueListenable: renderer,
      builder: (context, value, _) {
        if (!renderer.renderVideo || renderer.textureId == null) {
          return fallback;
        }
        return RTCVideoView(
          renderer,
          key: ValueKey('rtc_view_${renderer.textureId}_$mirror'),
          mirror: mirror,
          filterQuality: FilterQuality.medium,
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
        );
      },
    );
  }

  Widget _buildRemoteMainStage({
    required CallProvider callProvider,
    required String name,
    required String? avatar,
    required bool isReconnecting,
  }) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (callProvider.isRemoteCameraOff)
          _buildCameraOffPlaceholder(
            name: name,
            avatar: avatar,
            subtitle: 'Camera turned off',
          )
        else
          _buildSafeVideoView(
            renderer: callProvider.remoteRenderer,
            mirror: false,
            fallback: _buildCameraOffPlaceholder(
              name: name,
              avatar: avatar,
              subtitle: isReconnecting
                  ? 'Reconnecting video...'
                  : 'Connecting video stream...',
              showSpinner: true,
            ),
          ),
        if (callProvider.isRemoteMuted)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 68,
            left: 16,
            right: 16,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _buildMutedBadge('$name is muted'),
            ),
          ),
      ],
    );
  }

  Widget _buildLocalMainStage(CallProvider callProvider) {
    if (callProvider.isCameraOff) {
      return _buildCameraOffPlaceholder(
        name: 'You',
        avatar: callProvider.activeCall?.callerAvatar,
        subtitle: 'Your camera is off',
        isMuted: callProvider.isMuted,
      );
    }

    return _buildSafeVideoView(
      renderer: callProvider.localRenderer,
      mirror: true,
      fallback: _buildCameraOffPlaceholder(
        name: 'You',
        avatar: callProvider.activeCall?.callerAvatar,
        subtitle: 'Starting camera...',
        showSpinner: true,
      ),
    );
  }

  Widget _buildPipCard({
    required BuildContext context,
    required CallProvider callProvider,
    required String otherPartyName,
    required String? otherPartyAvatar,
    required Size screenSize,
    required EdgeInsets mediaPadding,
    required double pipWidth,
    required double pipHeight,
  }) {
    final isSwapped = callProvider.isVideoSwapped;
    final pipIsCameraOff = isSwapped
        ? callProvider.isRemoteCameraOff
        : callProvider.isCameraOff;
    final pipRenderer = isSwapped
        ? callProvider.remoteRenderer
        : callProvider.localRenderer;
    final pipLabel = isSwapped ? otherPartyName : 'You';

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        callProvider.toggleVideoSwap();
      },
      onPanUpdate: (details) {
        final base = _pipLayout(screenSize, mediaPadding).offset;
        setState(() {
          _pipPosition = base + details.delta;
          _pipPosition = _pipLayout(screenSize, mediaPadding).offset;
        });
      },
      child: Container(
        width: pipWidth,
        height: pipHeight,
        decoration: BoxDecoration(
          color: const Color(0xFF101827),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.65),
              blurRadius: 18,
              spreadRadius: 2,
            ),
            BoxShadow(
              color: Colors.cyanAccent.withValues(alpha: 0.22),
              blurRadius: 10,
            ),
          ],
          border: Border.all(
            color: Colors.cyanAccent.withValues(alpha: 0.65),
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (pipIsCameraOff)
              Container(
                color: const Color(0xFF0E1726),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (isSwapped)
                      UserAvatarCached(
                        imageUrl: otherPartyAvatar,
                        name: otherPartyName,
                        size: 46,
                      )
                    else
                      const Icon(
                        Icons.videocam_off_rounded,
                        color: Colors.white54,
                        size: 28,
                      ),
                    const SizedBox(height: 6),
                    Text(
                      isSwapped ? 'Cam Off' : 'You',
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              )
            else
              _buildSafeVideoView(
                renderer: pipRenderer,
                mirror: !isSwapped,
                fallback: Container(
                  color: const Color(0xFF0E1726),
                  child: const Center(
                    child: Icon(
                      Icons.videocam_rounded,
                      color: Colors.white30,
                      size: 28,
                    ),
                  ),
                ),
              ),

            // Top-left label badge
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 74),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  pipLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),

            // Bottom-right flip camera button when PiP shows local preview
            if (!isSwapped && !callProvider.isCameraOff)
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
                      color: Colors.black.withValues(alpha: 0.68),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white24, width: 1),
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
    );
  }

  Widget _buildHeaderCircleButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.black.withValues(alpha: 0.38),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        icon: Icon(icon, color: Colors.white, size: 26),
        onPressed: onTap,
        tooltip: tooltip,
        constraints: const BoxConstraints.tightFor(width: 44, height: 44),
        padding: EdgeInsets.zero,
      ),
    );
  }

  Widget _buildTopStatusPill({
    required CallModel call,
    required CallProvider callProvider,
    required String otherPartyName,
  }) {
    final isConnected = call.isConnected;
    final isReconnecting = call.isReconnecting;
    final isVideo = call.isVideo;

    final Color accentColor = isConnected
        ? Colors.cyanAccent
        : (isReconnecting
              ? Colors.amberAccent
              : (call.isTerminated ? Colors.redAccent : Colors.amberAccent));

    final String label;
    if (isConnected) {
      label = isVideo
          ? '$otherPartyName • ${callProvider.formattedDuration}'
          : 'Encrypted Voice';
    } else if (isReconnecting) {
      label = 'Reconnecting...';
    } else if (call.isTerminated) {
      label = call.statusDisplay;
    } else {
      label = isVideo ? 'Encrypted Video' : 'Encrypted Voice';
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.42),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isConnected)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.only(right: 7),
                  decoration: const BoxDecoration(
                    color: Colors.greenAccent,
                    shape: BoxShape.circle,
                  ),
                )
              else ...[
                Icon(
                  isReconnecting
                      ? Icons.sync_rounded
                      : (call.isTerminated
                            ? Icons.call_end_rounded
                            : Icons.lock_rounded),
                  color: accentColor,
                  size: 14,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: isConnected
                      ? const [FontFeature.tabularFigures()]
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMutedBadge(String text) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.mic_off_rounded,
                color: Colors.redAccent,
                size: 14,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCameraOffPlaceholder({
    required String name,
    required String? avatar,
    required String subtitle,
    bool showSpinner = false,
    bool isMuted = false,
  }) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.2),
          radius: 1.2,
          colors: [Color(0xFF102432), Color(0xFF060912)],
        ),
      ),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 80),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              UserAvatarCached(imageUrl: avatar, name: name, size: 108),
              const SizedBox(height: AppLayout.spaceLg),
              Text(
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
              const SizedBox(height: AppLayout.spaceSm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showSpinner) ...[
                      if (disableAnimations)
                        const Icon(
                          Icons.sync_rounded,
                          size: 14,
                          color: Colors.cyanAccent,
                        )
                      else
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: Colors.cyanAccent,
                          ),
                        ),
                      const SizedBox(width: 8),
                    ],
                    if (isMuted) ...[
                      const Icon(
                        Icons.mic_off_rounded,
                        size: 14,
                        color: Colors.redAccent,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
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

  Widget _buildPreConnectVideoOverlay({
    required String name,
    required String? avatar,
    required CallModel call,
    required String? errorMessage,
    required Animation<double> pulse,
  }) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.56),
            Colors.black.withValues(alpha: 0.40),
            Colors.black.withValues(alpha: 0.80),
          ],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final safeMinHeight = math.max(0.0, constraints.maxHeight - 190.0);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 76, 20, 132),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: safeMinHeight),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ScaleTransition(
                      scale: call.isTerminated
                          ? const AlwaysStoppedAnimation(1.0)
                          : pulse,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: call.isTerminated
                                ? Colors.redAccent.withValues(alpha: 0.6)
                                : Colors.cyanAccent.withValues(alpha: 0.65),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  (call.isTerminated
                                          ? Colors.redAccent
                                          : Colors.cyanAccent)
                                      .withValues(alpha: 0.35),
                              blurRadius: 32,
                              spreadRadius: 5,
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
                    Text(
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
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color:
                              (call.isTerminated
                                      ? Colors.redAccent
                                      : Colors.cyanAccent)
                                  .withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        call.statusDisplay,
                        style: TextStyle(
                          color: call.isTerminated
                              ? Colors.redAccent.shade100
                              : Colors.cyanAccent,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (errorMessage != null && errorMessage.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorMessage,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildVoiceCallBackground({
    required String name,
    required String? avatar,
    required CallModel call,
    required String duration,
    required bool isRemoteMuted,
    required String? errorMessage,
    required Animation<double> pulse,
  }) {
    final isConnected = call.isConnected;
    final isReconnecting = call.isReconnecting;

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
          final safeMinHeight = math.max(0.0, constraints.maxHeight - 180.0);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 72, 16, 136),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: safeMinHeight),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ScaleTransition(
                      scale: (isConnected || call.isTerminated)
                          ? const AlwaysStoppedAnimation(1.0)
                          : pulse,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color:
                                  (call.isTerminated
                                          ? Colors.redAccent
                                          : Colors.cyanAccent)
                                      .withValues(
                                        alpha: isConnected ? 0.32 : 0.18,
                                      ),
                              blurRadius: 40,
                              spreadRadius: 8,
                            ),
                          ],
                          border: Border.all(
                            color:
                                (call.isTerminated
                                        ? Colors.redAccent
                                        : Colors.cyanAccent)
                                    .withValues(
                                      alpha: isConnected ? 0.65 : 0.35,
                                    ),
                            width: 2,
                          ),
                        ),
                        child: UserAvatarCached(
                          imageUrl: avatar,
                          name: name,
                          size: 118,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppLayout.spaceXl),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppLayout.spaceLg,
                      ),
                      child: Text(
                        name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 27,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.4,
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
                          color: isConnected
                              ? Colors.cyanAccent.withValues(alpha: 0.38)
                              : (isReconnecting
                                    ? Colors.amberAccent.withValues(alpha: 0.4)
                                    : Colors.white.withValues(alpha: 0.15)),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isConnected) ...[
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
                                  color: call.isTerminated
                                      ? Colors.redAccent.shade100
                                      : Colors.white.withValues(alpha: 0.85),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (isRemoteMuted && isConnected) ...[
                      const SizedBox(height: 12),
                      _buildMutedBadge('$name is muted'),
                    ],
                    if (errorMessage != null && errorMessage.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        errorMessage,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                    ],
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
    CallModel call,
    bool isVideo,
  ) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final dynamicBottomPadding = math.max(14.0, bottomInset + 10.0);

    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 0, 12, dynamicBottomPadding),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A1120).withValues(alpha: 0.86),
                    borderRadius: BorderRadius.circular(32),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: call.isTerminated
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            FilledButton.icon(
                              onPressed: () {
                                provider.dismissTerminatedCall();
                                _safePop();
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                              label: const Text('Close'),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.14,
                                ),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                            ),
                          ],
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            return FittedBox(
                              fit: BoxFit.scaleDown,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minWidth: constraints.maxWidth,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: [
                                    // Mute Button
                                    _buildControlButton(
                                      icon: provider.isMuted
                                          ? Icons.mic_off_rounded
                                          : Icons.mic_rounded,
                                      label: provider.isMuted
                                          ? 'Unmute'
                                          : 'Mute',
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
                                        label: provider.isCameraOff
                                            ? 'Cam On'
                                            : 'Camera',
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
                                            width: 58,
                                            height: 58,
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
                                                  color: const Color(
                                                    0xFFFF3366,
                                                  ).withValues(alpha: 0.55),
                                                  blurRadius: 18,
                                                  spreadRadius: 2,
                                                ),
                                              ],
                                            ),
                                            child: const Icon(
                                              Icons.call_end_rounded,
                                              color: Colors.white,
                                              size: 28,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          const Text(
                                            'End',
                                            style: TextStyle(
                                              color: Colors.white70,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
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
    final tint = activeColor ?? Colors.cyanAccent;
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isActive
                    ? tint.withValues(alpha: 0.24)
                    : Colors.white.withValues(alpha: 0.1),
                border: Border.all(
                  color: isActive ? tint : Colors.white.withValues(alpha: 0.16),
                  width: 1.5,
                ),
              ),
              child: Icon(
                icon,
                color: isActive ? tint : Colors.white,
                size: 23,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: isActive ? tint : Colors.white.withValues(alpha: 0.75),
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
