// ============================================================
// FILE: lib/features/pomodoro/widgets/holographic_dial.dart
// PURPOSE: Futuristic Sci-Fi Holographic Radial Chronometer Dial
// ============================================================

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/pomodoro_session_model.dart';

class HolographicDial extends StatefulWidget {
  final double progress;
  final String formattedTime;
  final PomodoroMode mode;
  final bool isRunning;
  final String? linkedTaskName;

  const HolographicDial({
    super.key,
    required this.progress,
    required this.formattedTime,
    required this.mode,
    required this.isRunning,
    this.linkedTaskName,
  });

  @override
  State<HolographicDial> createState() => _HolographicDialState();
}

class _HolographicDialState extends State<HolographicDial>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );

    _pulseAnimation = Tween<double>(begin: 0.96, end: 1.04).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulseAnimation();
  }

  @override
  void didUpdateWidget(covariant HolographicDial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isRunning != widget.isRunning) {
      _syncPulseAnimation();
    }
  }

  void _syncPulseAnimation() {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations || !widget.isRunning) {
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final colors = widget.mode.gradient;
    final primaryColor = widget.mode.primaryColor;

    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: AnimatedBuilder(
          animation: _pulseAnimation,
          builder: (context, child) {
            final scale = widget.isRunning ? _pulseAnimation.value : 1.0;
            return Transform.scale(
              scale: scale,
              child: SizedBox(
                width: 310,
                height: 310,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Outer Glow Halo & Disc
                    Container(
                      width: 290,
                      height: 290,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDark
                            ? const Color(0xFF0F172A).withValues(alpha: 0.5)
                            : colorScheme.surface,
                        border: Border.all(
                          color: primaryColor.withValues(
                            alpha: isDark ? 0.2 : 0.15,
                          ),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: primaryColor.withValues(
                              alpha: widget.isRunning
                                  ? (isDark ? 0.25 : 0.16)
                                  : 0.06,
                            ),
                            blurRadius: 36,
                            spreadRadius: widget.isRunning ? 8 : 1,
                          ),
                          if (!isDark)
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                        ],
                      ),
                    ),

                    // Custom Radial Dial Painter
                    CustomPaint(
                      size: const Size(290, 290),
                      painter: _DialPainter(
                        progress: widget.progress,
                        gradientColors: colors,
                        primaryColor: primaryColor,
                        isRunning: widget.isRunning,
                        isDark: isDark,
                      ),
                    ),

                    // Center Information Column (scaled cleanly inside ring for large text scales)
                    SizedBox(
                      width: 224,
                      height: 224,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Mode Pill
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: primaryColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: primaryColor.withValues(alpha: 0.4),
                                    width: 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      widget.mode.icon,
                                      color: primaryColor,
                                      size: 13,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      widget.mode.label.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1.2,
                                        color: primaryColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 12),

                              // Giant Digital Readout
                              Text(
                                widget.formattedTime,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  fontSize: 54,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -1.5,
                                  fontFamily: 'monospace',
                                  color: isDark
                                      ? Colors.white
                                      : colorScheme.onSurface,
                                  shadows: [
                                    Shadow(
                                      color: primaryColor.withValues(
                                        alpha: isDark ? 0.6 : 0.25,
                                      ),
                                      blurRadius: 18,
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 8),

                              // Linked Task Badge or Status
                              if (widget.linkedTaskName != null &&
                                  widget.linkedTaskName!.isNotEmpty)
                                Container(
                                  constraints: const BoxConstraints(
                                    maxWidth: 190,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.08)
                                        : colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.white12
                                          : colorScheme.outlineVariant
                                                .withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.task_alt_rounded,
                                        color: Color(0xFF10B981),
                                        size: 12,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          widget.linkedTaskName!,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: isDark
                                                ? Colors.white70
                                                : colorScheme.onSurface,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                Text(
                                  widget.isRunning
                                      ? 'FLOW STATE ACTIVE'
                                      : 'READY TO ENGAGE',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.5,
                                    color: primaryColor.withValues(
                                      alpha: isDark ? 0.8 : 0.95,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  final double progress;
  final List<Color> gradientColors;
  final Color primaryColor;
  final bool isRunning;
  final bool isDark;

  _DialPainter({
    required this.progress,
    required this.gradientColors,
    required this.primaryColor,
    required this.isRunning,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 24) / 2;

    // 1. Background Track Ring
    final bgPaint = Paint()
      ..color = isDark
          ? primaryColor.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;
    canvas.drawCircle(center, radius, bgPaint);

    // 2. Futuristic Minute Ticks (60 ticks)
    final tickPaint = Paint()
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.15)
          : Colors.black.withValues(alpha: 0.15)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final activeTickPaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.85)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < 60; i++) {
      final angle = (i * 6) * math.pi / 180 - math.pi / 2;
      final isMajor = i % 5 == 0;
      final tickLength = isMajor ? 8.0 : 4.0;
      final tickProgress = i / 60.0;

      final startOffset = Offset(
        center.dx + (radius - 16) * math.cos(angle),
        center.dy + (radius - 16) * math.sin(angle),
      );
      final endOffset = Offset(
        center.dx + (radius - 16 - tickLength) * math.cos(angle),
        center.dy + (radius - 16 - tickLength) * math.sin(angle),
      );

      final paintToUse = tickProgress <= progress && progress > 0
          ? activeTickPaint
          : tickPaint;
      canvas.drawLine(startOffset, endOffset, paintToUse);
    }

    // 3. Dynamic Progress Arc with Seamless Holographic Gradient
    if (progress > 0) {
      final sweepAngle = 2 * math.pi * progress;
      final rect = Rect.fromCircle(center: center, radius: radius);

      // Create a seamless, symmetrical ring gradient rotated to start at 12 o'clock (-pi/2).
      // Mirroring the colors ([C0, C1, C2, C1, C0] or [C0, C1, C0]) ensures that the gradient
      // is 100% continuous, with zero seam at 12 o'clock and zero seam at 3 o'clock.
      final List<Color> ringColors;
      if (gradientColors.length == 2) {
        ringColors = [gradientColors[0], gradientColors[1], gradientColors[0]];
      } else if (gradientColors.length >= 3) {
        ringColors = [...gradientColors, ...gradientColors.reversed.skip(1)];
      } else if (gradientColors.isNotEmpty) {
        ringColors = [gradientColors[0], gradientColors[0]];
      } else {
        ringColors = [primaryColor, primaryColor];
      }

      final sweepGradient = SweepGradient(
        colors: ringColors,
        transform: const GradientRotation(-math.pi / 2),
      );

      // Soft ambient neon bloom beneath the active progress arc
      final glowArcPaint = Paint()
        ..shader = sweepGradient.createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

      canvas.drawArc(rect, -math.pi / 2, sweepAngle, false, glowArcPaint);

      // Sharp, vibrant progress laser stroke
      final progressPaint = Paint()
        ..shader = sweepGradient.createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 11
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(rect, -math.pi / 2, sweepAngle, false, progressPaint);

      // 4. Comet Glowing Head at progress tip
      final tipAngle = -math.pi / 2 + sweepAngle;
      final tipOffset = Offset(
        center.dx + radius * math.cos(tipAngle),
        center.dy + radius * math.sin(tipAngle),
      );

      final glowPaint = Paint()
        ..color = primaryColor.withValues(alpha: 0.7)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
      canvas.drawCircle(tipOffset, 10, glowPaint);

      final headPaint = Paint()..color = Colors.white;
      canvas.drawCircle(tipOffset, 5, headPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _DialPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.gradientColors != gradientColors ||
        oldDelegate.isRunning != isRunning ||
        oldDelegate.isDark != isDark;
  }
}
