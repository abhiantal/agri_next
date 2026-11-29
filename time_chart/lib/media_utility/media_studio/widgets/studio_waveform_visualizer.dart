// ============================================================
// FILE: lib/media_utility/media_studio/widgets/studio_waveform_visualizer.dart
// PURPOSE: Glowing Animated Audio Waveform Visualizer for Voice & Music
// ============================================================

import 'dart:math';
import 'package:flutter/material.dart';

class StudioWaveformVisualizer extends StatefulWidget {
  final bool isPlaying;
  final bool isRecording;
  final Color primaryColor;
  final Color secondaryColor;
  final double height;
  final int barCount;

  const StudioWaveformVisualizer({
    super.key,
    required this.isPlaying,
    this.isRecording = false,
    this.primaryColor = const Color(0xFF00F2FE),
    this.secondaryColor = const Color(0xFF8B5CF6),
    this.height = 48,
    this.barCount = 28,
  });

  @override
  State<StudioWaveformVisualizer> createState() =>
      _StudioWaveformVisualizerState();
}

class _StudioWaveformVisualizerState extends State<StudioWaveformVisualizer>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  final Random _random = Random(42);
  late List<double> _baseHeights;

  @override
  void initState() {
    super.initState();
    _baseHeights = List.generate(
      widget.barCount,
      (i) => 0.2 + (_random.nextDouble() * 0.75),
    );

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  void _syncWaveAnimation() {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final active =
        !disableAnimations && (widget.isPlaying || widget.isRecording);
    if (active && !_animController.isAnimating) {
      _animController.repeat(reverse: true);
    } else if (!active && _animController.isAnimating) {
      _animController.stop();
      _animController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 250),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncWaveAnimation();
  }

  @override
  void didUpdateWidget(StudioWaveformVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncWaveAnimation();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animController,
      builder: (context, _) {
        final animVal = _animController.value;

        return SizedBox(
          height: widget.height,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(widget.barCount, (index) {
              final base = _baseHeights[index];
              // Offset wave variation
              final waveMod = (widget.isPlaying || widget.isRecording)
                  ? sin(
                      (index / widget.barCount * pi * 2) + (animVal * pi * 2),
                    ).abs()
                  : 0.15;
              final normalized = (base * 0.4 + waveMod * 0.6).clamp(0.12, 1.0);
              final barHeight = normalized * widget.height;

              return Container(
                width: 3.5,
                height: barHeight,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: widget.isRecording
                        ? [const Color(0xFFEF4444), const Color(0xFFF97316)]
                        : [widget.primaryColor, widget.secondaryColor],
                  ),
                  boxShadow: (widget.isPlaying || widget.isRecording)
                      ? [
                          BoxShadow(
                            color:
                                (widget.isRecording
                                        ? const Color(0xFFEF4444)
                                        : widget.primaryColor)
                                    .withValues(alpha: 0.4),
                            blurRadius: 4,
                            spreadRadius: 0.5,
                          ),
                        ]
                      : null,
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
