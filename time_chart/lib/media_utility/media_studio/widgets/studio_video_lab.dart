// ============================================================
// FILE: lib/media_utility/media_studio/widgets/studio_video_lab.dart
// PURPOSE: Full-Featured Pro Video Editing Suite
//          (Frame-by-Frame Jog Shuttle, Filmstrip, Mark In/Out, Aspect Ratio, Speed, Audio)
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:video_compress/video_compress.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/logger.dart';

class StudioVideoLab extends StatefulWidget {
  final VideoPlayerController? controller;
  final File? videoFile;
  final double playbackSpeed;
  final ValueChanged<double> onSpeedChanged;
  final RangeValues trimRange;
  final double totalDurationSeconds;
  final ValueChanged<RangeValues> onTrimChanged;
  final double? selectedAspectRatio;
  final ValueChanged<double?> onAspectRatioChanged;
  final bool isMuted;
  final ValueChanged<bool> onMuteToggled;
  final double videoVolume;
  final ValueChanged<double> onVolumeChanged;
  final ValueChanged<File>? onCaptureFrame;
  final ValueChanged<int>? onSeekToMs;

  const StudioVideoLab({
    super.key,
    required this.controller,
    this.videoFile,
    required this.playbackSpeed,
    required this.onSpeedChanged,
    required this.trimRange,
    required this.totalDurationSeconds,
    required this.onTrimChanged,
    required this.selectedAspectRatio,
    required this.onAspectRatioChanged,
    required this.isMuted,
    required this.onMuteToggled,
    required this.videoVolume,
    required this.onVolumeChanged,
    this.onCaptureFrame,
    this.onSeekToMs,
  });

  @override
  State<StudioVideoLab> createState() => _StudioVideoLabState();
}

class _StudioVideoLabState extends State<StudioVideoLab> {
  // Speed options including ultra slow-mo (0.1x) for frame inspection
  final List<double> _speedOptions = [
    0.1,
    0.25,
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    2.0,
  ];

  final List<Map<String, dynamic>> _aspectRatios = [
    {'label': 'Original', 'ratio': null, 'icon': Icons.crop_free_rounded},
    {'label': '1:1 Square', 'ratio': 1.0, 'icon': Icons.crop_square_rounded},
    {'label': '4:5 Feed', 'ratio': 4 / 5, 'icon': Icons.crop_portrait_rounded},
    {
      'label': '9:16 Reel',
      'ratio': 9 / 16,
      'icon': Icons.stay_current_portrait_rounded,
    },
    {'label': '16:9 Cinema', 'ratio': 16 / 9, 'icon': Icons.crop_16_9_rounded},
  ];

  // Filmstrip thumbnail cache
  static final Map<String, List<File?>> _filmstripCache = {};
  final List<File?> _filmstripThumbnails = [];
  bool _isLoadingThumbnails = false;
  String? _loadedVideoPath;
  bool _isCapturingFrame = false;

  static const int _filmstripSegments = 6;
  static const int _assumedFps = 30; // Standard 30fps

  @override
  void initState() {
    super.initState();
    _loadFilmstripThumbnails();
  }

  @override
  void didUpdateWidget(StudioVideoLab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.videoFile?.path != _loadedVideoPath) {
      _loadFilmstripThumbnails();
    }
  }

  Future<void> _loadFilmstripThumbnails() async {
    final video = widget.videoFile;
    if (video == null || !video.existsSync()) return;
    if (_isLoadingThumbnails) return;

    final durMs = widget.totalDurationSeconds > 0
        ? (widget.totalDurationSeconds * 1000).toInt()
        : 1000;
    final cacheKey = '${video.path}|$durMs';
    final cached = _filmstripCache[cacheKey];
    if (cached != null && cached.isNotEmpty) {
      _loadedVideoPath = video.path;
      setState(() {
        _filmstripThumbnails
          ..clear()
          ..addAll(cached);
      });
      return;
    }

    _loadedVideoPath = video.path;
    _isLoadingThumbnails = true;
    _filmstripThumbnails.clear();

    final stepMs = (durMs / _filmstripSegments).floor();

    try {
      for (int i = 0; i < _filmstripSegments; i++) {
        if (!mounted || _loadedVideoPath != video.path) return;
        final posMs = (i * stepMs).clamp(0, durMs > 100 ? durMs - 100 : 0);
        try {
          final thumb = await VideoCompress.getFileThumbnail(
            video.path,
            quality: 20,
            position: posMs,
          );
          if (!mounted || _loadedVideoPath != video.path) return;
          _filmstripThumbnails.add(thumb);
          if (i == 0 || i == _filmstripSegments - 1 || i.isOdd) {
            setState(() {});
          }
        } catch (_) {
          if (mounted) _filmstripThumbnails.add(null);
        }
      }
      if (_filmstripThumbnails.isNotEmpty) {
        if (_filmstripCache.length >= 8) {
          _filmstripCache.remove(_filmstripCache.keys.first);
        }
        _filmstripCache[cacheKey] = List<File?>.from(_filmstripThumbnails);
      }
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() => _isLoadingThumbnails = false);
      }
    }
  }

  // Timecode Formatter with Milliseconds: MM:SS.mmm
  String _formatTimecodeMs(double seconds) {
    final totalMs = (seconds * 1000).toInt();
    final m = totalMs ~/ 60000;
    final s = (totalMs % 60000) ~/ 1000;
    final ms = totalMs % 1000;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}.${(ms ~/ 10).toString().padLeft(2, '0')}';
  }

  // Exact Frame Step Logic: steps by frameDelta * (1000 / 30) ms
  void _stepFrame(int frameDelta) {
    final ctrl = widget.controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;

    HapticFeedback.selectionClick();
    final currentMs = ctrl.value.position.inMilliseconds;
    final totalMs = ctrl.value.duration.inMilliseconds;
    final frameDurationMs = (1000 / _assumedFps).round(); // ~33ms
    final targetMs = (currentMs + (frameDelta * frameDurationMs)).clamp(
      0,
      totalMs,
    );

    ctrl.seekTo(Duration(milliseconds: targetMs));
    widget.onSeekToMs?.call(targetMs);
  }

  // Jump by exact seconds
  void _stepSeconds(int secondsDelta) {
    final ctrl = widget.controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;

    HapticFeedback.lightImpact();
    final currentMs = ctrl.value.position.inMilliseconds;
    final totalMs = ctrl.value.duration.inMilliseconds;
    final targetMs = (currentMs + (secondsDelta * 1000)).clamp(0, totalMs);

    ctrl.seekTo(Duration(milliseconds: targetMs));
    widget.onSeekToMs?.call(targetMs);
  }

  // Mark In (Start Trim at Current Playhead Frame)
  void _markInAtCurrent() {
    final ctrl = widget.controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;

    HapticFeedback.mediumImpact();
    final currentSec = ctrl.value.position.inMilliseconds / 1000.0;
    final endSec = widget.trimRange.end;

    final newStart = currentSec < endSec
        ? currentSec
        : (endSec - 0.1).clamp(0.0, endSec);
    widget.onTrimChanged(RangeValues(newStart, endSec));
    AppSnackbar.info(
      title: 'Mark In Set',
      message: 'Trim start set to ${_formatTimecodeMs(newStart)}',
    );
  }

  // Mark Out (End Trim at Current Playhead Frame)
  void _markOutAtCurrent() {
    final ctrl = widget.controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;

    HapticFeedback.mediumImpact();
    final currentSec = ctrl.value.position.inMilliseconds / 1000.0;
    final startSec = widget.trimRange.start;

    final newEnd = currentSec > startSec
        ? currentSec
        : (startSec + 0.1).clamp(startSec, widget.totalDurationSeconds);
    widget.onTrimChanged(RangeValues(startSec, newEnd));
    AppSnackbar.info(
      title: 'Mark Out Set',
      message: 'Trim end set to ${_formatTimecodeMs(newEnd)}',
    );
  }

  // Reset Trim Range to Full Duration
  void _resetTrimRange() {
    HapticFeedback.lightImpact();
    widget.onTrimChanged(RangeValues(0.0, widget.totalDurationSeconds));
  }

  // Capture current high-res frame still
  Future<void> _captureFrame() async {
    final ctrl = widget.controller;
    final video = widget.videoFile;
    if (ctrl == null || video == null || !video.existsSync()) return;

    HapticFeedback.heavyImpact();
    setState(() => _isCapturingFrame = true);

    try {
      final currentMs = ctrl.value.position.inMilliseconds;
      final stillFile = await VideoCompress.getFileThumbnail(
        video.path,
        quality: 88,
        position: currentMs,
      );

      if (stillFile.existsSync() && mounted) {
        widget.onCaptureFrame?.call(stillFile);
        AppSnackbar.success(
          'Frame Captured!',
          description:
              'Frame at ${_formatTimecodeMs(currentMs / 1000.0)} captured as photo still',
        );
      }
    } catch (e) {
      logE('Failed to capture video frame: $e');
      if (mounted) {
        AppSnackbar.error(
          'Capture Failed',
          description: 'Could not extract photo frame. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isCapturingFrame = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    if (ctrl == null) {
      return _buildLabContent(context);
    }
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: ctrl,
      builder: (context, _, _) => _buildLabContent(context),
    );
  }

  Widget _buildLabContent(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final ctrl = widget.controller;
    final isInitialized = ctrl != null && ctrl.value.isInitialized;
    final currentPosSeconds = isInitialized
        ? ctrl.value.position.inMilliseconds / 1000.0
        : 0.0;
    final currentFrame = (currentPosSeconds * _assumedFps).floor();
    final totalFrames = (widget.totalDurationSeconds * _assumedFps).floor();

    final isInTrimRange =
        currentPosSeconds >= widget.trimRange.start &&
        currentPosSeconds <= widget.trimRange.end;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ══════════════════════════════════════════════════════════
          // ── SECTION 1: PRO TIMECODE & FRAME COUNTER HUD ──
          // ══════════════════════════════════════════════════════════
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [
                        colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.6,
                        ),
                        colorScheme.surfaceContainer.withValues(alpha: 0.8),
                      ]
                    : [colorScheme.surfaceContainer, colorScheme.surface],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isInTrimRange
                    ? colorScheme.primary.withValues(alpha: 0.35)
                    : colorScheme.outline.withValues(alpha: 0.15),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Live Timecode Display
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: (ctrl?.value.isPlaying ?? false)
                                    ? const Color(0xFF00F2FE)
                                    : (isInTrimRange
                                          ? Colors.greenAccent
                                          : Colors.orangeAccent),
                                boxShadow: [
                                  BoxShadow(
                                    color: (ctrl?.value.isPlaying ?? false)
                                        ? const Color(
                                            0xFF00F2FE,
                                          ).withValues(alpha: 0.6)
                                        : Colors.transparent,
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'TIMECODE',
                              style: GoogleFonts.poppins(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatTimecodeMs(currentPosSeconds),
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: colorScheme.primary,
                          ),
                        ),
                      ],
                    ),

                    // Live Frame Counter Display
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'FRAME INDEX (@$_assumedFps FPS)',
                          style: GoogleFonts.poppins(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: colorScheme.primary.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            'FR $currentFrame / $totalFrames',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 8),
                const Divider(height: 1, thickness: 0.5),
                const SizedBox(height: 8),

                // Trim in/out info badges
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.login_rounded,
                            size: 12,
                            color: Colors.greenAccent[400],
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'IN: ${_formatTimecodeMs(widget.trimRange.start)}',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'DURATION: ${_formatTimecodeMs(widget.trimRange.end - widget.trimRange.start)}',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Row(
                        children: [
                          Text(
                            'OUT: ${_formatTimecodeMs(widget.trimRange.end)}',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.logout_rounded,
                            size: 12,
                            color: Colors.redAccent[400],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // ══════════════════════════════════════════════════════════
          // ── SECTION 2: 35MM FILMSTRIP REEL & SCRUB TIMELINE ──
          // ══════════════════════════════════════════════════════════
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.movie_filter_rounded,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Visual Frame Filmstrip',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  if (_isLoadingThumbnails)
                    Row(
                      children: [
                        SizedBox(
                          width: 10,
                          height: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Extracting frames...',
                          style: TextStyle(
                            fontSize: 10,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 8),

              // Realistic Filmstrip Container
              LayoutBuilder(
                builder: (context, constraints) {
                  final totalWidth = constraints.maxWidth;
                  final leftDimWidth = widget.totalDurationSeconds > 0
                      ? ((widget.trimRange.start / widget.totalDurationSeconds)
                                .clamp(0.0, 1.0) *
                            totalWidth)
                      : 0.0;
                  final rightDimWidth = widget.totalDurationSeconds > 0
                      ? (((widget.totalDurationSeconds - widget.trimRange.end) /
                                    widget.totalDurationSeconds)
                                .clamp(0.0, 1.0) *
                            totalWidth)
                      : 0.0;
                  final playheadX = widget.totalDurationSeconds > 0
                      ? ((currentPosSeconds / widget.totalDurationSeconds)
                                .clamp(0.0, 1.0) *
                            totalWidth)
                      : 0.0;
                  final clampedPlayhead = (playheadX - 1.5).clamp(
                    0.0,
                    (totalWidth - 3).clamp(0.0, double.infinity),
                  );

                  return GestureDetector(
                    onHorizontalDragUpdate: (details) {
                      if (totalWidth <= 0) return;
                      final localX = details.localPosition.dx.clamp(
                        0.0,
                        totalWidth,
                      );
                      final ratio = (localX / totalWidth).clamp(0.0, 1.0);
                      final totalMs = (widget.totalDurationSeconds * 1000)
                          .toInt();
                      final targetMs = (ratio * totalMs).toInt();
                      ctrl?.seekTo(Duration(milliseconds: targetMs));
                      widget.onSeekToMs?.call(targetMs);
                    },
                    child: Container(
                      height: 68,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: colorScheme.outline.withValues(alpha: 0.3),
                          width: 1.5,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          // Film Sprockets: Top Row
                          Positioned(
                            top: 2,
                            left: 0,
                            right: 0,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: List.generate(
                                18,
                                (_) => Container(
                                  width: 6,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: Colors.white24,
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Middle: Thumbnails Strip
                          Positioned.fill(
                            top: 8,
                            bottom: 8,
                            child: Row(
                              children: List.generate(_filmstripSegments, (
                                idx,
                              ) {
                                final thumb = idx < _filmstripThumbnails.length
                                    ? _filmstripThumbnails[idx]
                                    : null;

                                return Expanded(
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          colorScheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: thumb != null && thumb.existsSync()
                                        ? Image.file(thumb, fit: BoxFit.cover)
                                        : Center(
                                            child: Text(
                                              '${(idx * (widget.totalDurationSeconds / _filmstripSegments)).toInt()}s',
                                              style: const TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white38,
                                              ),
                                            ),
                                          ),
                                  ),
                                );
                              }),
                            ),
                          ),

                          // Trim Dim Overlay (Darkens portions outside trim range)
                          if (widget.totalDurationSeconds > 0) ...[
                            if (leftDimWidth > 0)
                              Positioned(
                                left: 0,
                                top: 0,
                                bottom: 0,
                                width: leftDimWidth,
                                child: Container(
                                  color: Colors.black.withValues(alpha: 0.65),
                                ),
                              ),
                            if (rightDimWidth > 0)
                              Positioned(
                                right: 0,
                                top: 0,
                                bottom: 0,
                                width: rightDimWidth,
                                child: Container(
                                  color: Colors.black.withValues(alpha: 0.65),
                                ),
                              ),
                          ],

                          // Film Sprockets: Bottom Row
                          Positioned(
                            bottom: 2,
                            left: 0,
                            right: 0,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: List.generate(
                                18,
                                (_) => Container(
                                  width: 6,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: Colors.white24,
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Live Playhead Indicator Needle
                          Positioned(
                            left: clampedPlayhead,
                            top: 0,
                            bottom: 0,
                            child: Container(
                              width: 3,
                              decoration: BoxDecoration(
                                color: const Color(0xFF00F2FE),
                                borderRadius: BorderRadius.circular(2),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(
                                      0xFF00F2FE,
                                    ).withValues(alpha: 0.9),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 6),

              // Precision Millisecond Position Slider
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 6,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 14,
                  ),
                  activeTrackColor: const Color(0xFF00F2FE),
                  thumbColor: const Color(0xFF00F2FE),
                  inactiveTrackColor: colorScheme.outline.withValues(
                    alpha: 0.2,
                  ),
                ),
                child: Slider(
                  value: currentPosSeconds.clamp(
                    0.0,
                    widget.totalDurationSeconds,
                  ),
                  min: 0.0,
                  max: widget.totalDurationSeconds > 0
                      ? widget.totalDurationSeconds
                      : 1.0,
                  onChanged: (val) {
                    final targetMs = (val * 1000).toInt();
                    ctrl?.seekTo(Duration(milliseconds: targetMs));
                    widget.onSeekToMs?.call(targetMs);
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // ══════════════════════════════════════════════════════════
          // ── SECTION 3: FRAME-BY-FRAME JOG CONTROLS ──
          // ══════════════════════════════════════════════════════════
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.15),
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'PRECISION FRAME STEPPER',
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '1 Step = ~33ms',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Jog Button Shuttle Row (Tier 1: Fast Seek & Play)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // -1 Second
                    _buildJogButton(
                      label: '-1s',
                      icon: Icons.fast_rewind_rounded,
                      tooltip: 'Back 1 Second (30 Frames)',
                      onTap: () => _stepSeconds(-1),
                    ),

                    // -10 Frames
                    _buildJogButton(
                      label: '-10f',
                      tooltip: 'Back 10 Frames (~330ms)',
                      onTap: () => _stepFrame(-10),
                    ),

                    // Play / Pause Master Center Button
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        if (ctrl != null) {
                          setState(() {
                            ctrl.value.isPlaying ? ctrl.pause() : ctrl.play();
                          });
                        }
                      },
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              colorScheme.primary,
                              const Color(0xFF00F2FE),
                            ],
                          ),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: colorScheme.primary.withValues(alpha: 0.4),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Icon(
                          (ctrl?.value.isPlaying ?? false)
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                    ),

                    // +10 Frames
                    _buildJogButton(
                      label: '+10f',
                      tooltip: 'Forward 10 Frames (~330ms)',
                      onTap: () => _stepFrame(10),
                    ),

                    // +1 Second
                    _buildJogButton(
                      label: '+1s',
                      icon: Icons.fast_forward_rounded,
                      tooltip: 'Forward 1 Second (30 Frames)',
                      onTap: () => _stepSeconds(1),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // Dedicated Frame-By-Frame Micro Stepper Deck (Tier 2)
                Row(
                  children: [
                    Expanded(
                      child: _buildFrameStepDeckButton(
                        isForward: false,
                        onTap: () => _stepFrame(-1),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildFrameStepDeckButton(
                        isForward: true,
                        onTap: () => _stepFrame(1),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // ══════════════════════════════════════════════════════════
          // ── SECTION 4: MARK IN / MARK OUT & FRAME CAPTURE ──
          // ══════════════════════════════════════════════════════════
          Row(
            children: [
              // Mark In Button
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _markInAtCurrent,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.greenAccent.withValues(alpha: 0.15),
                    foregroundColor: Colors.greenAccent[400],
                    side: BorderSide(
                      color: Colors.greenAccent.withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.login_rounded, size: 16),
                  label: const Text(
                    'Mark In [Here]',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Mark Out Button
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _markOutAtCurrent,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent.withValues(alpha: 0.15),
                    foregroundColor: Colors.redAccent[400],
                    side: BorderSide(
                      color: Colors.redAccent.withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.logout_rounded, size: 16),
                  label: const Text(
                    'Mark Out [Here]',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Row(
            children: [
              // Reset Trim Range Button
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _resetTrimRange,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colorScheme.onSurfaceVariant,
                    side: BorderSide(
                      color: colorScheme.outline.withValues(alpha: 0.2),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.restart_alt_rounded, size: 15),
                  label: const Text(
                    'Full Range',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Capture Frame Button
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isCapturingFrame ? null : _captureFrame,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF00F2FE),
                    side: BorderSide(
                      color: const Color(0xFF00F2FE).withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: _isCapturingFrame
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.camera_rounded, size: 15),
                  label: const Text(
                    'Snapshot Frame',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // ══════════════════════════════════════════════════════════
          // ── SECTION 5: ASPECT RATIO PRESETS ──
          // ══════════════════════════════════════════════════════════
          Row(
            children: [
              Icon(
                Icons.aspect_ratio_rounded,
                size: 16,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Aspect Ratio Preset',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _aspectRatios.map((item) {
                final double? ratio = item['ratio'];
                final isSelected = widget.selectedAspectRatio == ratio;

                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: ChoiceChip(
                    avatar: Icon(
                      item['icon'] as IconData,
                      size: 14,
                      color: isSelected
                          ? colorScheme.onPrimary
                          : colorScheme.onSurfaceVariant,
                    ),
                    label: Text(
                      item['label'] as String,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: isSelected
                            ? colorScheme.onPrimary
                            : colorScheme.onSurface,
                      ),
                    ),
                    selected: isSelected,
                    selectedColor: colorScheme.primary,
                    backgroundColor: colorScheme.surfaceContainer,
                    side: BorderSide(
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.outline.withValues(alpha: 0.15),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      widget.onAspectRatioChanged(ratio);
                    },
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 16),

          // ══════════════════════════════════════════════════════════
          // ── SECTION 6: PLAYBACK SPEED (SLOW-MO TO FAST) ──
          // ══════════════════════════════════════════════════════════
          Row(
            children: [
              Icon(Icons.speed_rounded, size: 16, color: colorScheme.primary),
              const SizedBox(width: 6),
              Text(
                'Playback & Slow-Motion Speed',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _speedOptions.map((speed) {
                final isSelected = widget.playbackSpeed == speed;
                final isSlowMo = speed < 1.0;

                return Padding(
                  padding: const EdgeInsets.only(right: 6.0),
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onSpeedChanged(speed);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? colorScheme.primary
                              : (isSlowMo
                                    ? const Color(
                                        0xFF00F2FE,
                                      ).withValues(alpha: 0.3)
                                    : colorScheme.outline.withValues(
                                        alpha: 0.15,
                                      )),
                        ),
                      ),
                      child: Text(
                        '${speed}x${isSlowMo ? " slow" : ""}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: isSelected
                              ? colorScheme.onPrimary
                              : (isSlowMo
                                    ? const Color(0xFF00F2FE)
                                    : colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 16),

          // ══════════════════════════════════════════════════════════
          // ── SECTION 7: VIDEO AUDIO & VOLUME ──
          // ══════════════════════════════════════════════════════════
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.15),
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          widget.isMuted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          color: widget.isMuted
                              ? colorScheme.error
                              : colorScheme.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Mute Original Video Audio',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    Switch.adaptive(
                      value: widget.isMuted,
                      activeTrackColor: colorScheme.error,
                      activeThumbColor: colorScheme.onError,
                      onChanged: (val) {
                        HapticFeedback.lightImpact();
                        widget.onMuteToggled(val);
                      },
                    ),
                  ],
                ),
                if (!widget.isMuted) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        'Video Volume',
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6,
                            ),
                          ),
                          child: Slider(
                            value: widget.videoVolume,
                            min: 0.0,
                            max: 1.5,
                            activeColor: colorScheme.primary,
                            inactiveColor: colorScheme.outline.withValues(
                              alpha: 0.2,
                            ),
                            onChanged: (v) {
                              widget.onVolumeChanged(v);
                            },
                          ),
                        ),
                      ),
                      Text(
                        '${(widget.videoVolume * 100).toInt()}%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildJogButton({
    required String label,
    IconData? icon,
    bool isProminent = false,
    String? tooltip,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Tooltip(
      message: tooltip ?? label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: isProminent ? 10 : 8,
            vertical: isProminent ? 8 : 6,
          ),
          decoration: BoxDecoration(
            color: isProminent
                ? colorScheme.primary.withValues(alpha: 0.15)
                : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isProminent
                  ? colorScheme.primary.withValues(alpha: 0.4)
                  : colorScheme.outline.withValues(alpha: 0.12),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 13,
                  color: isProminent
                      ? colorScheme.primary
                      : colorScheme.onSurface,
                ),
                const SizedBox(width: 2),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: isProminent ? 11 : 10,
                  fontWeight: isProminent ? FontWeight.w800 : FontWeight.w600,
                  color: isProminent
                      ? colorScheme.primary
                      : colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFrameStepDeckButton({
    required bool isForward,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        splashColor: colorScheme.primary.withValues(alpha: 0.2),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
          decoration: BoxDecoration(
            color: colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.primary.withValues(alpha: 0.35),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!isForward) ...[
                Icon(
                  Icons.skip_previous_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 6),
              ],
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: isForward
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Text(
                    isForward ? 'NEXT FRAME' : 'PREV FRAME',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: colorScheme.primary,
                    ),
                  ),
                  Text(
                    isForward ? '+1 frame (33ms)' : '-1 frame (33ms)',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 9,
                      fontWeight: FontWeight.w500,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (isForward) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.skip_next_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
