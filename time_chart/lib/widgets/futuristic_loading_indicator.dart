import 'dart:math';
import 'package:flutter/material.dart';

/// A sleek, modern loading indicator with a pulsing, glowing ring effect.
class FuturisticLoadingIndicator extends StatefulWidget {
  final double radius;
  final Color? color;
  final double strokeWidth;
  final double? value;
  final Color? backgroundColor;
  final Animation<Color?>? valueColor;
  final StrokeCap? strokeCap;

  const FuturisticLoadingIndicator({
    super.key,
    this.radius = 20.0,
    this.color,
    this.strokeWidth = 3.0,
    this.value,
    this.backgroundColor,
    this.valueColor,
    this.strokeCap,
  });

  @override
  State<FuturisticLoadingIndicator> createState() =>
      _FuturisticLoadingIndicatorState();
}

class _FuturisticLoadingIndicatorState extends State<FuturisticLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnims = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnims && _controller.isAnimating) {
      _controller.stop();
    } else if (!disableAnims && !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeColor =
        widget.valueColor?.value ??
        widget.color ??
        Theme.of(context).colorScheme.primary;
    final safeValue = widget.value == null
        ? null
        : (widget.value!.isFinite ? widget.value!.clamp(0.0, 1.0) : 0.0);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            size: Size.square(widget.radius * 2),
            painter: _GlowingRingPainter(
              progress: _controller.value,
              value: safeValue,
              color: themeColor,
              backgroundColor: widget.backgroundColor,
              strokeWidth: widget.strokeWidth,
              strokeCap: widget.strokeCap,
            ),
          );
        },
      ),
    );
  }
}

class _GlowingRingPainter extends CustomPainter {
  final double progress;
  final double? value;
  final Color color;
  final Color? backgroundColor;
  final double strokeWidth;
  final StrokeCap? strokeCap;

  _GlowingRingPainter({
    required this.progress,
    this.value,
    required this.color,
    this.backgroundColor,
    required this.strokeWidth,
    this.strokeCap,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    if (backgroundColor != null) {
      final bgPaint = Paint()
        ..color = backgroundColor!
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawCircle(center, radius, bgPaint);
    }

    if (value != null) {
      final sweepAngle = 2 * pi * value!.clamp(0.0, 1.0);
      // Outer glow
      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth * 1.8
        ..strokeCap = strokeCap ?? StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -pi / 2,
        sweepAngle,
        false,
        glowPaint,
      );

      // Main determinate ring
      final ringPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = strokeCap ?? StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -pi / 2,
        sweepAngle,
        false,
        ringPaint,
      );
      return;
    }

    // Outer glow
    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.3 + 0.3 * sin(progress * 2 * pi))
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 2
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0);

    canvas.drawCircle(center, radius, glowPaint);

    // Inner bright ring with gaps
    final ringPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = strokeCap ?? StrokeCap.round;

    final startAngle = progress * 2 * pi;
    final sweepAngle = pi * 1.3; // leaves a gap

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      ringPaint,
    );

    // Second smaller inner ring rotating the opposite way
    final innerRingPaint = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.5
      ..strokeCap = strokeCap ?? StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * 0.7),
      -progress * 2 * pi, // rotate opposite
      pi, // 180 degrees
      false,
      innerRingPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _GlowingRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.value != value;
  }
}

/// A modern, futuristic linear loading indicator with a pulsing glow effect.
class FuturisticLinearLoadingIndicator extends StatefulWidget {
  final double? value;
  final Color? color;
  final Color? backgroundColor;
  final double minHeight;
  final BorderRadiusGeometry? borderRadius;
  final Animation<Color?>? valueColor;

  const FuturisticLinearLoadingIndicator({
    super.key,
    this.value,
    this.color,
    this.backgroundColor,
    this.minHeight = 4.0,
    this.borderRadius,
    this.valueColor,
  });

  @override
  State<FuturisticLinearLoadingIndicator> createState() =>
      _FuturisticLinearLoadingIndicatorState();
}

class _FuturisticLinearLoadingIndicatorState
    extends State<FuturisticLinearLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnims = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnims && _controller.isAnimating) {
      _controller.stop();
    } else if (!disableAnims && !_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeColor =
        widget.valueColor?.value ??
        widget.color ??
        Theme.of(context).colorScheme.primary;
    final bgColor = widget.backgroundColor ?? themeColor.withValues(alpha: 0.2);
    final safeValue = widget.value == null
        ? null
        : (widget.value!.isFinite ? widget.value!.clamp(0.0, 1.0) : 0.0);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            size: Size(double.infinity, widget.minHeight),
            painter: _GlowingBarPainter(
              progress: _controller.value,
              value: safeValue,
              color: themeColor,
              backgroundColor: bgColor,
              height: widget.minHeight,
              borderRadius: widget.borderRadius,
            ),
          );
        },
      ),
    );
  }
}

class _GlowingBarPainter extends CustomPainter {
  final double progress;
  final double? value;
  final Color color;
  final Color backgroundColor;
  final double height;
  final BorderRadiusGeometry? borderRadius;

  _GlowingBarPainter({
    required this.progress,
    this.value,
    required this.color,
    required this.backgroundColor,
    required this.height,
    this.borderRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final bgRadius =
        borderRadius?.resolve(TextDirection.ltr).topLeft ??
        Radius.circular(height / 2);
    final bgRRect = RRect.fromRectAndRadius(rect, bgRadius);

    // Draw background
    final bgPaint = Paint()..color = backgroundColor;
    canvas.drawRRect(bgRRect, bgPaint);

    if (value != null) {
      // Determinate mode
      final filledWidth = size.width * value!.clamp(0.0, 1.0);
      final fillRect = Rect.fromLTWH(0, 0, filledWidth, size.height);
      final fillRRect = RRect.fromRectAndRadius(fillRect, bgRadius);

      final fillPaint = Paint()
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 2.0);

      canvas.drawRRect(fillRRect, fillPaint);
    } else {
      // Indeterminate mode
      final startX = size.width * (progress * 2 - 1);
      final barWidth = size.width * 0.4;
      final fillRect = Rect.fromLTWH(startX, 0, barWidth, size.height);

      // We clip it so the bar doesn't draw outside the bounds
      canvas.save();
      canvas.clipRRect(bgRRect);

      // Create a gradient that fades out on the edges
      final gradient = LinearGradient(
        colors: [
          color.withValues(alpha: 0.0),
          color,
          color.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.5, 1.0],
      );

      final fillPaint = Paint()
        ..shader = gradient.createShader(fillRect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 3.0); // add glow

      canvas.drawRect(fillRect, fillPaint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _GlowingBarPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.value != value ||
        oldDelegate.color != color;
  }
}
