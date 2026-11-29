// FILE: lib/shared/widgets/mini_charts.dart
//
// Small, dependency-free chart primitives shared by the reusable
// Weekly / Feedback / Social sections — and safe to reuse anywhere
// else in the app that needs a quick visual.

import 'dart:math' as math;
import 'package:flutter/material.dart';

// ── BAR CHART ────────────────────────────────────────────────────────────
class ChartBar {
  final String label;
  final double value; // 0-100
  final Color color;
  const ChartBar(this.label, this.value, this.color);
}

class MiniBarChart extends StatelessWidget {
  final List<ChartBar> bars;
  final double height;
  const MiniBarChart({super.key, required this.bars, this.height = 120});

  @override
  Widget build(BuildContext context) {
    if (bars.isEmpty) return const SizedBox.shrink();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return SizedBox(
      height: height + 50,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: bars.asMap().entries.map((e) {
          final bar = e.value;
          final rawVal = bar.value.isFinite ? bar.value : 0.0;
          final val = rawVal.clamp(0.0, 100.0).toDouble();
          final barH = height * val / 100.0;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${val.toInt()}%',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.bold,
                        color: bar.color,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: barH),
                    duration: disableAnimations
                        ? Duration.zero
                        : Duration(milliseconds: 400 + e.key * 70),
                    curve: Curves.easeOutBack,
                    builder: (_, h, _) => Container(
                      height: h.clamp(0.0, height),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            bar.color,
                            bar.color.withValues(alpha: 0.55),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: [
                          BoxShadow(
                            color: bar.color.withValues(alpha: 0.3),
                            blurRadius: 5,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    bar.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 8,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ── DONUT CHART ──────────────────────────────────────────────────────────
class ChartSlice {
  final double value;
  final Color color;
  const ChartSlice(this.value, this.color);
}

class MiniDonutChart extends StatelessWidget {
  final List<ChartSlice> slices;
  final Widget? center;
  final double size;
  const MiniDonutChart({
    super.key,
    required this.slices,
    this.center,
    this.size = 120,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        CustomPaint(size: Size(size, size), painter: _DonutPainter(slices)),
        ?center,
      ],
    ),
  );
}

class _DonutPainter extends CustomPainter {
  final List<ChartSlice> slices;
  _DonutPainter(this.slices);

  @override
  void paint(Canvas canvas, Size size) {
    final safeTotal = slices.fold<double>(
      0,
      (s, e) => s + (e.value.isFinite && e.value > 0 ? e.value : 0.0),
    );
    if (safeTotal <= 0) return;
    final cx = size.width / 2, cy = size.height / 2;
    final r = math.min(cx, cy) - 4;
    final stroke = r * 0.32;
    double start = -math.pi / 2;
    final gap = slices.length > 1 ? 0.04 : 0.0;
    for (final sl in slices) {
      final safeVal = sl.value.isFinite && sl.value > 0 ? sl.value : 0.0;
      final sweep = (safeVal / safeTotal) * 2 * math.pi;
      final drawSweep = (sweep - gap).clamp(0.0, 2 * math.pi).toDouble();
      if (drawSweep > 0) {
        canvas.drawArc(
          Rect.fromCircle(center: Offset(cx, cy), radius: r - stroke / 2),
          start,
          drawSweep,
          false,
          Paint()
            ..color = sl.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..strokeCap = StrokeCap.round,
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) {
    if (old.slices.length != slices.length) return true;
    for (int i = 0; i < slices.length; i++) {
      if (old.slices[i].value != slices[i].value ||
          old.slices[i].color != slices[i].color) {
        return true;
      }
    }
    return false;
  }
}

// ── SPARKLINE ────────────────────────────────────────────────────────────
class MiniSparkline extends StatelessWidget {
  final List<double> data;
  final Color color;
  final double height;
  const MiniSparkline({
    super.key,
    required this.data,
    required this.color,
    this.height = 60,
  });

  @override
  Widget build(BuildContext context) {
    if (data.length < 2) return const SizedBox.shrink();
    return SizedBox(
      height: height,
      child: CustomPaint(painter: _SparkPainter(data, color)),
    );
  }
}

class _SparkPainter extends CustomPainter {
  final List<double> data;
  final Color color;
  _SparkPainter(this.data, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = data.reduce(math.max).clamp(1.0, double.infinity);
    final w = size.width / (data.length - 1);
    final fill = Path();
    final line = Path();
    for (int i = 0; i < data.length; i++) {
      final x = i * w;
      final y = size.height - (data[i] / maxV) * size.height * 0.9;
      if (i == 0) {
        fill.moveTo(x, size.height);
        fill.lineTo(x, y);
        line.moveTo(x, y);
      } else {
        fill.lineTo(x, y);
        line.lineTo(x, y);
      }
    }
    fill.lineTo(size.width, size.height);
    fill.close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      Offset(size.width, size.height - (data.last / maxV) * size.height * 0.9),
      4,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _SparkPainter old) {
    if (old.color != color || old.data.length != data.length) return true;
    for (int i = 0; i < data.length; i++) {
      if (old.data[i] != data[i]) return true;
    }
    return false;
  }
}

// ── RADAR CHART ──────────────────────────────────────────────────────────
class RadarPoint {
  final String label;
  final double value; // 0-1
  const RadarPoint(this.label, this.value);
}

class MiniRadarChart extends StatelessWidget {
  final List<RadarPoint> points;
  final Color color;
  final double height;
  const MiniRadarChart({
    super.key,
    required this.points,
    required this.color,
    this.height = 200,
  });

  @override
  Widget build(BuildContext context) {
    if (points.length < 3) return const SizedBox.shrink();
    return SizedBox(
      height: height,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth, h = c.maxHeight;
          final cx = w / 2, cy = h / 2;
          final maxR = math.min(cx, cy) * 0.62;
          final labelR = maxR + 26;
          return CustomPaint(
            painter: _RadarPainter(points, color),
            child: Stack(
              children: points.asMap().entries.map((e) {
                final a = (2 * math.pi / points.length) * e.key - math.pi / 2;
                final lx = cx + labelR * math.cos(a);
                final ly = cy + labelR * math.sin(a);
                return Positioned(
                  left: (lx - 30).clamp(0.0, math.max(0.0, w - 60)).toDouble(),
                  top: (ly - 10).clamp(0.0, math.max(0.0, h - 24)).toDouble(),
                  child: SizedBox(
                    width: 60,
                    child: Text(
                      e.value.label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          );
        },
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final List<RadarPoint> points;
  final Color color;
  _RadarPainter(this.points, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height / 2;
    final maxR = math.min(cx, cy) * 0.62;
    final n = points.length;

    final grid = Paint()
      ..color = color.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke;
    for (int r = 1; r <= 4; r++) {
      final path = Path();
      for (int i = 0; i < n; i++) {
        final a = (2 * math.pi / n) * i - math.pi / 2;
        final x = cx + (maxR * r / 4) * math.cos(a);
        final y = cy + (maxR * r / 4) * math.sin(a);
        i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      path.close();
      canvas.drawPath(path, grid);
    }

    final spoke = Paint()..color = color.withValues(alpha: 0.1);
    for (int i = 0; i < n; i++) {
      final a = (2 * math.pi / n) * i - math.pi / 2;
      canvas.drawLine(
        Offset(cx, cy),
        Offset(cx + maxR * math.cos(a), cy + maxR * math.sin(a)),
        spoke,
      );
    }

    final fillPaint = Paint()
      ..color = color.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    for (int i = 0; i < n; i++) {
      final a = (2 * math.pi / n) * i - math.pi / 2;
      final r = maxR * points[i].value.clamp(0, 1);
      final x = cx + r * math.cos(a), y = cy + r * math.sin(a);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    path.close();
    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, strokePaint);

    final dot = Paint()..color = color;
    for (int i = 0; i < n; i++) {
      final a = (2 * math.pi / n) * i - math.pi / 2;
      final r = maxR * points[i].value.clamp(0, 1);
      canvas.drawCircle(
        Offset(cx + r * math.cos(a), cy + r * math.sin(a)),
        4,
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) {
    if (old.color != color || old.points.length != points.length) return true;
    for (int i = 0; i < points.length; i++) {
      if (old.points[i].value != points[i].value ||
          old.points[i].label != points[i].label) {
        return true;
      }
    }
    return false;
  }
}

// ── SMALL SHARED UI ATOMS ──────────────────────────────────────────────
class ChipTag extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  const ChipTag(this.label, {super.key, required this.color, this.icon});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );
}

class StatBox extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  const StatBox({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class LegendRow extends StatelessWidget {
  final Color color;
  final String label;
  final int value;
  const LegendRow({
    super.key,
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      const SizedBox(width: 6),
      Flexible(
        flex: 0,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$value',
            maxLines: 1,
            style: TextStyle(fontWeight: FontWeight.bold, color: color),
          ),
        ),
      ),
    ],
  );
}

class SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final List<Widget> children;
  final EdgeInsetsGeometry? childPad;

  const SectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.children,
    this.childPad,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.25)),
          Padding(
            padding: childPad ?? const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}
