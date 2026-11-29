import 'package:time_chart/features/personal/shared_widgets/personal_widgets/share_info_section.dart';
import '../../../shared_widgets/helper_widgets/futuristic_detail_card.dart';
// lib/features/personal/task_model/week_task/create_post_screens/week_task_detail_screen.dart
//
// 5-Tab Detail Screen for WeekTaskModel
// Tab 1 – Overview     (task info + indicators + timeline)
// Tab 2 – Weekly    (weekly_info with expandable week cards + charts)
// Tab 3 – Feedback  (daily feedback expandable cards)
// Tab 4 – Metadata  (metadata analytics + charts)
// Tab 5 – Social    (social_info + share_info)
//
// Uses ONLY custom widgets from the project – no shared_widgets imports.

import 'dart:math' as math;
import 'package:provider/provider.dart';
import 'package:flutter/material.dart' hide Feedback;
import 'package:intl/intl.dart';
import '../providers/week_task_provider.dart';
import 'package:time_chart/ai_services/features/personal/weekly_task_ai_service.dart';
import '../widgets/weekly_task_options_menu.dart';
import '../bottom_sheets/add_feedback_bottom_sheet.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';

import 'package:time_chart/core/theme/card_color_helper.dart';
import '../../../../../widgets/metric_indicators.dart';
import '../models/week_task_model.dart' hide RewardTier;
import 'package:time_chart/reward_tags/reward_scratch_card.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';

import '../../../shared_widgets/personal_widgets/feedback_note_document_card.dart';
import '../../../shared_widgets/personal_widgets/feedback_section.dart';
import '../../../shared_widgets/personal_widgets/social_info_section.dart';
import '../../../shared_widgets/personal_widgets/weekly_info_section.dart';
import '../../../shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../shared_widgets/helper_widgets/section_visibility_toggle.dart';
import '../../../../../widgets/circular_progress_indicator.dart';
import '../../../../../widgets/bar_progress_indicator.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LOCAL COLOUR PALETTE  (no external colour constants)
// ─────────────────────────────────────────────────────────────────────────────
class _C {
  static const completed = Color(0xFF4CAF50);
  static const inProgress = Color(0xFF2196F3);
  static const pending = Color(0xFFFF9800);
  static const orange = Color(0xFFFF9800);
  static const missed = Color(0xFFF44336);
  static const skipped = Color(0xFF9C27B0);
  static const gold = Color(0xFFFFB300);
  static const purple = Color(0xFF7C4DFF);
  static const cyan = Color(0xFF00BCD4);
  static const teal = Color(0xFF009688);
  static const indigo = Color(0xFF3F51B5);
  static const deepOrange = Color(0xFFFF5722);

  static Color forStatus(String? s) {
    switch ((s ?? '').toLowerCase()) {
      case 'completed':
        return completed;
      case 'active':
      case 'inprogress':
      case 'in_progress':
        return inProgress;
      case 'missed':
      case 'failed':
        return missed;
      case 'skipped':
        return skipped;
      case 'pending':
      default:
        return pending;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DATE FORMATTER HELPERS
// ─────────────────────────────────────────────────────────────────────────────
class _DF {
  static String full(DateTime? d) =>
      d == null ? '—' : DateFormat('EEE, MMM dd yyyy').format(d);

  static String short(DateTime? d) =>
      d == null ? '—' : DateFormat('MMM dd').format(d);

  static String daysLeft(DateTime? end) {
    if (end == null) return '—';
    final d = end.difference(DateTime.now()).inDays;
    if (d < 0) return 'Ended';
    if (d == 0) return 'Due today';
    return '${d}d left';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED MICRO-WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

/// A polished section container with header + divider
class _Card extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final List<Widget> children;
  final EdgeInsetsGeometry? childPad;
  final Widget? trailing;

  const _Card({
    required this.title,
    required this.icon,
    required this.color,
    required this.children,
    this.childPad,
  }) : trailing = null;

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
                ?trailing,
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

/// Single row info tile
class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _Tile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        border: Border.all(color: color.withValues(alpha: 0.15)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: color.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// 7-day chip row
class _WorkDaysRow extends StatelessWidget {
  final List<String> workDays;
  final Color color;
  const _WorkDaysRow({required this.workDays, required this.color});

  static const _short = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _full = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  bool _on(String s) {
    return workDays.any(
      (d) =>
          d.toLowerCase().startsWith(s.toLowerCase()) ||
          _full[_short.indexOf(s)].toLowerCase() == d.toLowerCase(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: _short.map((d) {
        final on = _on(d);
        return Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: on
                    ? LinearGradient(
                        colors: [color, color.withValues(alpha: 0.7)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                color: on
                    ? null
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                shape: BoxShape.circle,
                boxShadow: on
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: 0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: Text(
                  d[0],
                  style: TextStyle(
                    color: on
                        ? Colors.white
                        : Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.28),
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              d,
              style: TextStyle(
                fontSize: 9,
                color: on
                    ? color
                    : Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.28),
                fontWeight: on ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ],
        );
      }).toList(),
    );
  }
}

/// Chip / badge
class _Chip extends StatelessWidget {
  final String label;
  final Color color;
  const _Chip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TIMELINE PROGRESS BANNER  (start → progress → end)
// ─────────────────────────────────────────────────────────────────────────────
class _TimelineBanner extends StatelessWidget {
  final DateTime? start;
  final DateTime? end;
  final Color color;
  const _TimelineBanner({
    required this.start,
    required this.end,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    double pct = 0;
    bool isEnded = false;
    if (start != null && end != null) {
      final total = end!.difference(start!).inDays.clamp(1, 99999);
      final elapsed = now.difference(start!).inDays.clamp(0, total);
      pct = elapsed / total * 100;
      isEnded = now.isAfter(end!);
    }
    final barColor = isEnded ? _C.missed : color;
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: barColor.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: barColor.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _DatePill(
                label: 'START',
                date: start,
                color: _C.inProgress,
                icon: Icons.play_circle_outline_rounded,
              ),
              Expanded(
                child: Column(
                  children: [
                    CustomProgressIndicator(
                      progress: pct / 100,
                      progressBarName: '',
                      progressColor: barColor,
                      backgroundColor: barColor.withValues(alpha: 0.15),
                      baseHeight: 8,
                      progressLabelDisplay: ProgressLabelDisplay.none,
                      borderRadius: 99,
                      padding: EdgeInsets.zero,
                      margin: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 6),
                    _Chip(
                      label: _DF.daysLeft(end),
                      color: isEnded ? _C.missed : barColor,
                    ),
                  ],
                ),
              ),
              _DatePill(
                label: 'END',
                date: end,
                color: isEnded ? _C.missed : _C.completed,
                icon: Icons.flag_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DatePill extends StatelessWidget {
  final String label;
  final DateTime? date;
  final Color color;
  final IconData icon;
  const _DatePill({
    required this.label,
    required this.date,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 15),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: 1,
            ),
          ),
          Text(
            _DF.short(date),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// RADAR / POLYGON CHART  (for metadata)
// ─────────────────────────────────────────────────────────────────────────────
class _RadarChart extends StatelessWidget {
  final List<_RadarItem> items;
  final Color color;
  const _RadarChart({required this.items, required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 200,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final cx = w / 2;
          final cy = h / 2;
          final maxR = math.min(cx, cy) * 0.65;
          final labelR = maxR + 28.0;

          return CustomPaint(
            painter: _RadarPainter(items: items, color: color),
            child: Stack(
              children: items.asMap().entries.map((e) {
                final angle =
                    (2 * math.pi / items.length) * e.key - math.pi / 2;
                final lx = cx + labelR * math.cos(angle);
                final ly = cy + labelR * math.sin(angle);
                return Positioned(
                  left: lx - 32,
                  top: ly - 12,
                  child: SizedBox(
                    width: 64,
                    child: Text(
                      e.value.label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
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

class _RadarItem {
  final String label;
  final double value; // 0–1
  const _RadarItem(this.label, this.value);
}

class _RadarPainter extends CustomPainter {
  final List<_RadarItem> items;
  final Color color;
  const _RadarPainter({required this.items, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height / 2;
    final maxR = math.min(cx, cy) * 0.65;
    final n = items.length;

    // Grid rings
    final gridPaint = Paint()
      ..color = color.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (int r = 1; r <= 4; r++) {
      final path = Path();
      for (int i = 0; i < n; i++) {
        final a = (2 * math.pi / n) * i - math.pi / 2;
        final x = cx + (maxR * r / 4) * math.cos(a);
        final y = cy + (maxR * r / 4) * math.sin(a);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.close();
      canvas.drawPath(path, gridPaint);
    }

    // Spokes
    final spokePaint = Paint()
      ..color = color.withValues(alpha: 0.1)
      ..strokeWidth = 1;
    for (int i = 0; i < n; i++) {
      final a = (2 * math.pi / n) * i - math.pi / 2;
      canvas.drawLine(
        Offset(cx, cy),
        Offset(cx + maxR * math.cos(a), cy + maxR * math.sin(a)),
        spokePaint,
      );
    }

    // Data polygon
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
      final r = maxR * items[i].value.clamp(0, 1);
      final x = cx + r * math.cos(a);
      final y = cy + r * math.sin(a);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, strokePaint);

    // Dots
    final dotPaint = Paint()..color = color;
    for (int i = 0; i < n; i++) {
      final a = (2 * math.pi / n) * i - math.pi / 2;
      final r = maxR * items[i].value.clamp(0, 1);
      canvas.drawCircle(
        Offset(cx + r * math.cos(a), cy + r * math.sin(a)),
        4,
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_RadarPainter o) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// SPARKLINE  (mini line chart)
// ─────────────────────────────────────────────────────────────────────────────
class _Sparkline extends StatelessWidget {
  final List<double> data;
  final Color color;
  final double height;
  const _Sparkline({required this.data, required this.color, this.height = 60});

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _SparkPainter(data: data, color: color),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  final List<double> data;
  final Color color;
  const _SparkPainter({required this.data, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.length < 2) return;
    final maxV = data.reduce(math.max).clamp(1.0, double.infinity);
    final w = size.width / (data.length - 1);

    final fillPath = Path();
    final linePath = Path();

    for (int i = 0; i < data.length; i++) {
      final x = i * w;
      final y = size.height - (data[i] / maxV) * size.height * 0.9;
      if (i == 0) {
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
        linePath.moveTo(x, y);
      } else {
        fillPath.lineTo(x, y);
        linePath.lineTo(x, y);
      }
    }
    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    canvas.drawPath(
      linePath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Last dot
    canvas.drawCircle(
      Offset(size.width, size.height - (data.last / maxV) * size.height * 0.9),
      4,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter o) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// DONUT CHART
// ─────────────────────────────────────────────────────────────────────────────
class _DonutChart extends StatelessWidget {
  final List<_DonutSlice> slices;
  final String center;
  final double size;
  const _DonutChart({
    required this.slices,
    required this.center,
    this.size = 120,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _DonutPainter(slices: slices),
          ),
          Text(
            center,
            style: TextStyle(
              fontSize: size * 0.16,
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _DonutSlice {
  final double value;
  final Color color;
  const _DonutSlice(this.value, this.color);
}

class _DonutPainter extends CustomPainter {
  final List<_DonutSlice> slices;
  const _DonutPainter({required this.slices});

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold<double>(0, (s, e) => s + e.value);
    if (total == 0) return;
    final cx = size.width / 2, cy = size.height / 2;
    final r = math.min(cx, cy) - 4;
    final stroke = r * 0.32;
    double startAngle = -math.pi / 2;
    for (final sl in slices) {
      final sweep = (sl.value / total) * 2 * math.pi;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: r - stroke / 2),
        startAngle,
        sweep - 0.04,
        false,
        Paint()
          ..color = sl.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────
class WeekTaskDetailScreen extends StatefulWidget {
  final WeekTaskModel task;
  const WeekTaskDetailScreen({super.key, required this.task});

  @override
  State<WeekTaskDetailScreen> createState() => _WeekTaskDetailScreenState();
}

class _WeekTaskDetailScreenState extends State<WeekTaskDetailScreen>
    with TickerProviderStateMixin {
  late final TabController _tab;

  static const _tabs = [
    ('Overview', Icons.help_outline_rounded),
    ('Weekly', Icons.view_week_rounded),
    ('Feedback', Icons.chat_bubble_outline_rounded),
    ('Metadata', Icons.analytics_rounded),
    ('Social', Icons.public_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  WeekTaskModel get t {
    try {
      return context.read<WeekTaskProvider>().getTaskById(
            widget.task.id ?? '',
          ) ??
          widget.task;
    } catch (_) {
      return widget.task;
    }
  }

  Color get _accent =>
      CardColorHelper.getPriorityColor(t.indicators?.priority ?? 'medium');

  List<Color> get _grad {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return t.getCardGradient(isDarkMode: isDark);
  }

  String? _safeCurrentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<WeekTaskProvider>();
    final authUserId = _safeCurrentUserId();
    final isOwner = authUserId != null && t.userId == authUserId;
    final v =
        t.socialInfo?.visibilitySettings ?? const SectionVisibilitySettings();

    return SafeArea(
      top: false,
      child: Scaffold(
        floatingActionButton: isOwner && t.indicators?.status != 'completed'
            ? FloatingActionButton.extended(
                onPressed: () => WeeklyFeedbackAddDialog.show(
                  context,
                  task: t,
                  selectedDate: DateTime.now(),
                ),
                icon: const Icon(Icons.rate_review_rounded),
                label: Text(
                  t.totalFeedbacks > 0 ? 'Add Note / Proof' : 'Add Feedback',
                ),
                backgroundColor: _accent,
                foregroundColor: Colors.white,
              )
            : null,
        body: NestedScrollView(
          headerSliverBuilder: (ctx, _) => [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(ctx),
              sliver: SliverToBoxAdapter(
                child: _Header(
                  task: t,
                  gradColors: _grad,
                  accent: _accent,
                  tabController: _tab,
                  tabs: _tabs,
                  isOwner: isOwner,
                ),
              ),
            ),
          ],
          body: TabBarView(
            controller: _tab,
            children: [
              (!isOwner && !v.showOverview)
                  ? LockedSectionPlaceholder(
                      sectionName: 'About',
                      icon: Icons.info_outline_rounded,
                      accent: _accent,
                    )
                  : _Tab1About(t: t, accent: _accent),
              (!isOwner && !v.showWeeklyInfo)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Weekly',
                      icon: Icons.calendar_view_week_rounded,
                      accent: _accent,
                    )
                  : _Tab2Weekly(t: t, isOwner: isOwner),
              (!isOwner && !v.showFeedback)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Feedback',
                      icon: Icons.chat_bubble_outline_rounded,
                      accent: _accent,
                    )
                  : _Tab3Feedback(t: t, isOwner: isOwner),
              (!isOwner && !v.showMetadata)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Metadata',
                      icon: Icons.data_object_rounded,
                      accent: _accent,
                    )
                  : _Tab4Metadata(t: t, accent: _accent),
              (!isOwner && !v.showSocialInfo)
                  ? LockedSectionPlaceholder(
                      sectionName: 'Social Info',
                      icon: Icons.public_rounded,
                      accent: _accent,
                    )
                  : _Tab5Social(t: t, isOwner: isOwner),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HEADER / APP BAR
// ─────────────────────────────────────────────────────────────────────────────
class _Header extends StatelessWidget {
  final WeekTaskModel task;
  final List<Color> gradColors;
  final Color accent;
  final TabController tabController;
  final List<(String, IconData)> tabs;
  final bool isOwner;

  const _Header({
    required this.task,
    required this.gradColors,
    required this.accent,
    required this.tabController,
    required this.tabs,
    required this.isOwner,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final t = task;
    final status = t.indicators?.status ?? 'pending';
    _C.forStatus(status);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        children: [
          SizedBox(height: top),
          // Top row
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 12, 0),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: Text(
                    t.aboutTask?.taskName ?? 'Weekly Task',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      letterSpacing: 0.1,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isOwner)
                  IconButton(
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    tooltip: 'Options',
                    onPressed: () {
                      WeeklyTaskOptionsMenu.showFromContext(
                        context: context,
                        task: t,
                        popScreenOnDelete: true,
                      );
                    },
                  ),
              ],
            ),
          ),

          // Tab bar
          TabBar(
            controller: tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: const EdgeInsets.symmetric(horizontal: 16),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white.withValues(alpha: 0.45),
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 14,
            ),
            indicator: const UnderlineTabIndicator(
              borderSide: BorderSide(color: Colors.white, width: 3),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tabs: tabs
                .map(
                  (tab) => Tab(
                    height: 46,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(tab.$2, size: 16),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            tab.$1,
                            softWrap: false,
                            overflow: TextOverflow.visible,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

// ignore: unused_element
class _HeaderStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const _HeaderStat({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 13),
              const SizedBox(width: 3),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 9,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 1 – ABOUT
// Fields: aboutwidget.task, indicators, timeline
// ─────────────────────────────────────────────────────────────────────────────
class _Tab1About extends StatelessWidget {
  final WeekTaskModel t;
  final Color accent;
  const _Tab1About({required this.t, required this.accent});

  @override
  Widget build(BuildContext context) {
    final about = t.aboutTask;
    final ind = t.indicators;
    final tl = t.timeline;
    final startDate = tl?.startDate != null
        ? DateTime.tryParse(tl!.startDate!)
        : null;
    final endDate = tl?.endDate != null
        ? DateTime.tryParse(tl!.endDate!)
        : null;
    final slot = tl?.dailyTimeSlot;

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(top: 16, bottom: 100),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              // ── Media banner (if any)
              if (about?.mediaUrl != null && about!.mediaUrl!.isNotEmpty) ...[
                if (FeedbackNoteDocumentCard.isStudyNotePdf(about.mediaUrl!))
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: FeedbackNoteDocumentCard(
                      documentUrl: about.mediaUrl!,
                      isReadOnly: true,
                    ),
                  )
                else
                  Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    height: 160,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.2),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: EnhancedMediaDisplay(
                        mediaFiles: [
                          EnhancedMediaFile.fromUrl(
                            id: 'banner',
                            url: about.mediaUrl!,
                          ),
                        ],
                        config: const MediaDisplayConfig(
                          layoutMode: MediaLayoutMode.single,
                          mediaBucket: MediaBucket.weeklyTaskMedia,
                          showDate: false,
                          showFileName: false,
                          showFileSize: false,
                          allowDelete: false,
                          allowFullScreen: true,
                          enableAnimations: false,
                          borderRadius: 0,
                          maxHeight: 160,
                        ),
                      ),
                    ),
                  ),
              ],

              // ── About Task
              _Card(
                title: 'Task Info',
                icon: Icons.task_alt_rounded,
                color: accent,
                children: [
                  _Tile(
                    icon: Icons.label_rounded,
                    label: 'Task Name',
                    value: about?.taskName ?? '—',
                    color: accent,
                  ),
                  if (about?.taskDescription?.isNotEmpty == true)
                    FuturisticDetailCard(
                      label: 'Task Description & Objective',
                      content: about!.taskDescription!,
                      icon: Icons.description_rounded,
                      accent: accent,
                    ),
                  _Tile(
                    icon: Icons.category_rounded,
                    label: 'Category · Sub-type',
                    value: '${t.categoryType ?? '—'} · ${t.subTypes ?? '—'}',
                    color: accent,
                  ),
                  if (t.location != null && t.location!.isNotEmpty) ...[
                    _Tile(
                      icon: Icons.location_on_rounded,
                      label: 'Venue / Geofence',
                      value:
                          '${t.location!.name} (±${t.location!.radiusMeters.toInt()}m)',
                      color: accent,
                    ),
                    if (t.location!.address?.isNotEmpty == true)
                      Padding(
                        padding: const EdgeInsets.only(left: 48, bottom: 6),
                        child: Text(
                          t.location!.address!,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                  ],
                  _Tile(
                    icon: Icons.fingerprint_rounded,
                    label: 'Task ID',
                    value: t.id ?? '—',
                    color: accent,
                  ),
                  _Tile(
                    icon: Icons.calendar_today_rounded,
                    label: 'Created At',
                    value: _DF.full(DateTime.tryParse(t.createdAt ?? '')),
                    color: _C.purple,
                  ),
                  _Tile(
                    icon: Icons.update_rounded,
                    label: 'Updated At',
                    value: _DF.full(DateTime.tryParse(t.updatedAt ?? '')),
                    color: _C.deepOrange,
                  ),
                ],
              ),

              // ── Indicators
              _Card(
                title: 'Indicators',
                icon: Icons.speed_rounded,
                color: _C.purple,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          TaskMetricIndicator(
                            type: TaskMetricType.status,
                            value: ind?.status,
                            size: 48,
                            showLabel: true,
                          ),
                          const SizedBox(width: 16),
                          TaskMetricIndicator(
                            type: TaskMetricType.priority,
                            value: ind?.priority,
                            size: 48,
                            showLabel: true,
                          ),
                          const SizedBox(width: 16),
                          TaskMetricIndicator(
                            type: TaskMetricType.progress,
                            value: t.metadata?.progress ?? 0,
                            size: 48,
                            showLabel: true,
                          ),
                          const SizedBox(width: 16),
                          TaskMetricIndicator(
                            type: TaskMetricType.rating,
                            value: t.metadata?.rating ?? 0.0,
                            size: 48,
                            showLabel: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _Tile(
                    icon: Icons.local_fire_department_rounded,
                    label: 'Current Streak',
                    value: '${ind?.currentStreak ?? 0} days',
                    color: _C.deepOrange,
                  ),
                  _Tile(
                    icon: Icons.emoji_events_rounded,
                    label: 'Best Streak',
                    value: '${ind?.bestStreak ?? 0} days',
                    color: _C.gold,
                  ),
                  _Tile(
                    icon: Icons.security_rounded,
                    label: 'Difficulty',
                    value: ind?.difficulty ?? '—',
                    color: _C.cyan,
                  ),
                  _Tile(
                    icon: Icons.visibility_rounded,
                    label: 'Visibility',
                    value: ind?.visibility ?? '—',
                    color: _C.indigo,
                  ),
                ],
              ),

              // ── Timeline visual
              _TimelineBanner(start: startDate, end: endDate, color: accent),

              // ── Schedule details
              _Card(
                title: 'Timeline',
                icon: Icons.schedule_rounded,
                color: _C.teal,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _Tile(
                          icon: Icons.play_circle_outline_rounded,
                          label: 'Start Date',
                          value: _DF.full(startDate),
                          color: _C.inProgress,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _Tile(
                          icon: Icons.flag_outlined,
                          label: 'End Date',
                          value: _DF.full(endDate),
                          color: _C.completed,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _Tile(
                          icon: Icons.timelapse_rounded,
                          label: 'Remaining',
                          value: _DF.daysLeft(endDate),
                          color: _C.teal,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _Tile(
                          icon: Icons.event_note_rounded,
                          label: 'Total Days',
                          value: '${tl?.computedTotalDays ?? 0}',
                          color: _C.teal,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _Tile(
                          icon: Icons.calendar_view_week_rounded,
                          label: 'Total Weeks',
                          value: '${tl?.computedTotalWeeks ?? 0}',
                          color: _C.cyan,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _Tile(
                          icon: Icons.hourglass_top_rounded,
                          label: 'Hrs/Day',
                          value: '${tl?.hoursPerDay ?? 0} hrs',
                          color: _C.purple,
                        ),
                      ),
                    ],
                  ),
                  if (slot != null) ...[
                    const Divider(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _Tile(
                            icon: Icons.access_time_rounded,
                            label: 'Start Time',
                            value: slot.startTime ?? '—',
                            color: _C.pending,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _Tile(
                            icon: Icons.timer_off_rounded,
                            label: 'End Time',
                            value: slot.endTime ?? '—',
                            color: _C.indigo,
                          ),
                        ),
                        if (tl?.timezone != null) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: _Tile(
                              icon: Icons.language_rounded,
                              label: 'Timezone',
                              value: tl!.timezone!,
                              color: _C.indigo,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),

              // ── Working days
              _Card(
                title: 'Scheduled Days',
                icon: Icons.calendar_view_week_rounded,
                color: accent,
                childPad: const EdgeInsets.all(16),
                children: [
                  _WorkDaysRow(workDays: tl?.workingDays ?? [], color: accent),
                ],
              ),
            ]),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 2 – WEEKLY INFO
// Fields: weekly_info  (weeks list with expandable cards + charts)
// ─────────────────────────────────────────────────────────────────────────────
class _Tab2Weekly extends StatelessWidget {
  final WeekTaskModel t;
  final bool isOwner;
  const _Tab2Weekly({required this.t, required this.isOwner});

  @override
  Widget build(BuildContext context) {
    final weeks = t.weeklyInfo?.weeks ?? [];
    final now = DateTime.now();
    final isTaskLocked = t.isTaskLocked();

    final weekData = weeks.map((w) {
      final m = w.metrics;
      final wEnd = w.endDate != null ? DateTime.tryParse(w.endDate!) : null;
      final isWeekPast =
          wEnd != null && now.isAfter(wEnd.add(const Duration(days: 1)));
      final isLocked = (w.isCompleted == true) || isWeekPast || isTaskLocked;

      final achievementTitles = (w.weeklyInsights?.achievements ?? [])
          .map((a) => a.title ?? '')
          .where((s) => s.isNotEmpty)
          .toList();

      final goalText = w.weeklyInsights?.milestones?.isNotEmpty == true
          ? w.weeklyInsights!.milestones!.join(', ')
          : null;

      return WeekViewData(
        weekLabel: w.weekNumber != null ? 'Week ${w.weekNumber}' : 'Week',
        weekNumber: w.weekNumber ?? 0,
        startDate: w.startDate != null ? DateTime.tryParse(w.startDate!) : null,
        endDate: wEnd,
        isCompleted: w.isCompleted == true,
        isLocked: isLocked,
        mood: null,
        goalText: goalText,
        bestDay: w.weeklyInsights?.patterns?.bestDay,
        challengingDay: w.weeklyInsights?.patterns?.challengingDay,
        progress: m?.progress ?? 0,
        pointsEarned: m?.pointsEarned ?? 0,
        penaltyPoints: m?.penaltyPoints ?? 0,
        netPoints: m?.netPoints ?? 0,
        rating: m?.rating ?? 0.0,
        completedDays: m?.completedDays ?? 0,
        missedDays: m?.missedDays ?? 0,
        pendingDays: 0,
        totalScheduledDays: m?.totalScheduledDays ?? 0,
        streakDays: m?.streakDays ?? 0,
        consistencyPercentage: m?.consistencyPercentage ?? 0,
        pendingDates: [],
        strengths: w.weeklyInsights?.strengths ?? [],
        recommendations: w.weeklyInsights?.recommendations ?? [],
        areasForImprovement: w.weeklyInsights?.areasForImprovement ?? [],
        achievements: achievementTitles,
        isVisibleToPublic: m?.isVisibleToPublic ?? true,
      );
    }).toList();

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(top: 16, bottom: 100),
          sliver: SliverToBoxAdapter(
            child: WeeklyInfoSection(
              weeks: weekData,
              accent: _C.cyan,
              isVisible: true,
              isOwner: isOwner,
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 3 – DAILY FEEDBACK
// Fields: feedback.daily_progress_list.daily_feedbacks  (expandable cards)
// ─────────────────────────────────────────────────────────────────────────────
class _Tab3Feedback extends StatelessWidget {
  final WeekTaskModel t;
  final bool isOwner;
  const _Tab3Feedback({required this.t, required this.isOwner});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final taskTitle = (t.aboutTask?.taskName ?? '').trim();
    final seenDateKeys = <String>{};
    String fmtKey(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final entries = <FeedbackEntryViewData>[];
    for (final f in (t.feedback?.dailyProgressList?.dailyFeedbacks ?? const <DailyFeedback>[])) {
      final c = f.content;
      final m = f.metrics;
      DateTime? resolvedDate;
      if (f.scheduledDate != null) {
        resolvedDate = DateTime.tryParse(f.scheduledDate!);
      }
      if (resolvedDate == null && f.feedbackTimestamps?.isNotEmpty == true) {
        resolvedDate = DateTime.tryParse(f.feedbackTimestamps!.last);
      }
      if (resolvedDate == null && f.dayId != null && f.dayId!.isNotEmpty) {
        final clean = f.dayId!.replaceAll('day_', '');
        final parts = clean.split('_');
        if (parts.length >= 3) {
          final y = int.tryParse(parts[0]);
          final mo = int.tryParse(parts[1]);
          final d = int.tryParse(parts[2]);
          if (y != null && mo != null && d != null) {
            resolvedDate = DateTime(y, mo, d);
          }
        } else if (clean.length == 8) {
          final y = int.tryParse(clean.substring(0, 4));
          final mo = int.tryParse(clean.substring(4, 6));
          final d = int.tryParse(clean.substring(6, 8));
          if (y != null && mo != null && d != null) {
            resolvedDate = DateTime(y, mo, d);
          }
        } else if (int.tryParse(clean) != null) {
          final offset = int.parse(clean);
          final start = t.timeline?.startingDate;
          if (start != null) {
            resolvedDate = start.add(Duration(days: offset));
          }
        }
      }

      if (resolvedDate != null) {
        seenDateKeys.add(fmtKey(resolvedDate));
      }

      final tsList = f.feedbackTimestamps ?? const <String>[];
      final submittedAt = tsList.isNotEmpty
          ? DateTime.tryParse(tsList.last)?.toLocal()
          : null;
      final DateTime? sessionEnd = resolvedDate != null
          ? t.getSessionEndTime(resolvedDate)
          : null;
      final bool? isOnTime = (submittedAt != null && sessionEnd != null)
          ? !submittedAt.isAfter(sessionEnd)
          : null;
      final int? delayMins =
          (submittedAt != null &&
              sessionEnd != null &&
              submittedAt.isAfter(sessionEnd))
          ? submittedAt.difference(sessionEnd).inMinutes
          : null;

      final words = (c?.feedbackText ?? '')
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .length;
      final mediaLen = c?.mediaUrls?.length ?? 0;
      final int? qScore = (words > 0 || mediaLen > 0)
          ? WeeklyTaskAIService.calculateFeedbackQualityScore(
              wordCount: words,
              mediaCount: mediaLen,
              isOnTime: isOnTime ?? true,
            )
          : null;

      final earned = m?.pointsEarned ?? 0;
      final penalty = m?.penaltyPoints ?? 0;
      final net = m?.netPoints ?? (earned - penalty);
      final breakdown = <String, int>{};
      if (earned > 0) breakdown['Earned'] = earned;
      if (penalty > 0) breakdown['Penalty'] = -penalty;

      final patterns = f.dayInsights?.patterns;
      final metaSignals = <String, String>{};
      if ((patterns?.energyLevel ?? '').isNotEmpty) {
        metaSignals['Energy'] = patterns!.energyLevel!;
      }
      if ((patterns?.focusQuality ?? '').isNotEmpty) {
        metaSignals['Focus'] = patterns!.focusQuality!;
      }
      if ((patterns?.completionTime ?? '').isNotEmpty) {
        metaSignals['Completed At'] = patterns!.completionTime!;
      }
      if ((patterns?.learningStyleEffectiveness ?? '').isNotEmpty) {
        metaSignals['Learning Style'] = patterns!.learningStyleEffectiveness!;
      }
      if ((patterns?.learningProgress ?? '').isNotEmpty) {
        metaSignals['Progress Note'] = patterns!.learningProgress!;
      }
      if ((patterns?.breakthroughMoment ?? '').isNotEmpty) {
        metaSignals['Breakthrough'] = patterns!.breakthroughMoment!;
      }
      if ((patterns?.weeklyGrowth ?? '').isNotEmpty) {
        metaSignals['Weekly Growth'] = patterns!.weeklyGrowth!;
      }

      entries.add(
        FeedbackEntryViewData(
          date: resolvedDate,
          submittedAt: submittedAt,
          feedbackNumber: f.dayId,
          dayOfWeek:
              f.dayOfWeek ??
              (resolvedDate != null
                  ? DateFormat('EEEE').format(resolvedDate)
                  : null),
          dailyTask: taskTitle.isNotEmpty ? taskTitle : null,
          feedbackText: c?.feedbackText ?? '',
          keyLearnings: c?.keyLearnings ?? const [],
          challengesFaced: c?.challengesFaced ?? const [],
          checkInTimestamps: tsList,
          media: (c?.mediaUrls ?? const <MediaUrl>[]).map((mItem) {
            final url = mItem.url ?? '';
            final resolvedType = (mItem.type != null && mItem.type!.isNotEmpty)
                ? mItem.type!
                : switch (EnhancedMediaFile.detectMediaType(url)) {
                    MediaFileType.video => 'video',
                    MediaFileType.audio => 'audio',
                    MediaFileType.document => 'document',
                    _ => 'image',
                  };
            return FeedbackMediaViewData(type: resolvedType, url: url);
          }).toList(),
          progress: m?.progress ?? 0,
          pointsEarned: earned,
          netPoints: net,
          penaltyPoints: penalty,
          penaltyReason:
              m?.penaltyReason ??
              (penalty > 0 && (m?.status?.toLowerCase() == 'missed')
                  ? 'Missed scheduled session without feedback (-100 pts)'
                  : null),
          rating: m?.rating ?? 0.0,
          timeSpentHours: m?.timeSpentHours ?? 0.0,
          status: m?.status ?? 'pending',
          isOnTime: isOnTime,
          submissionDelayMinutes: delayMins,
          submissionQuality: m?.submissionQuality,
          qualityScore: qScore,
          aiVerified: () {
            final q = m?.submissionQuality;
            if (q != null && q.isNotEmpty) {
              return q != 'verified:fail' && q != 'insufficient';
            }
            if (f.dayInsights != null) return true;
            if (words == 0 && mediaLen == 0) return null;
            return (qScore ?? 0) >= 35 && (words >= 8 || mediaLen >= 1);
          }(),
          aiFeedback: null,
          specialRecognition: patterns?.breakthroughMoment,
          pointsBreakdown: breakdown,
          insightsMetadata: metaSignals,
          feedbackCount: f.feedbackCount ?? 1,
          strengths: f.dayInsights?.strengths ?? const [],
          recommendations: f.dayInsights?.recommendations ?? const [],
          areasForImprovement: f.dayInsights?.areasForImprovement ?? const [],
          tomorrowFocus: f.dayInsights?.tomorrowFocus,
          isVisibleToPublic: m?.isVisibleToPublic ?? true,
        ),
      );
    }

    // Synthesize scheduled past missed / active today dates missing from persisted list
    final rawStart = t.timeline?.startingDate;
    final rawEnd = t.timeline?.endDate != null
        ? DateTime.tryParse(t.timeline!.endDate!)
        : null;
    if (rawStart != null && rawEnd != null) {
      final startDay = DateTime(rawStart.year, rawStart.month, rawStart.day);
      final endDay = DateTime(rawEnd.year, rawEnd.month, rawEnd.day);
      final scanLimit = endDay.isBefore(today) ? endDay : today;
      var cursor = startDay;
      var guard = 0;
      while (!cursor.isAfter(scanLimit) && guard < 366) {
        guard++;
        final key = fmtKey(cursor);
        if (t.isDateScheduled(cursor) && !seenDateKeys.contains(key)) {
          seenDateKeys.add(key);
          final sessionEnded =
              now.isAfter(t.getSessionEndTime(cursor)) || t.isEndDatePassed();
          if (sessionEnded) {
            entries.add(
              FeedbackEntryViewData(
                date: cursor,
                feedbackNumber: key,
                dayOfWeek: DateFormat('EEEE').format(cursor),
                dailyTask: taskTitle.isNotEmpty ? taskTitle : null,
                feedbackText: '',
                feedbackCount: 0,
                status: 'missed',
                isOnTime: false,
                penaltyPoints: 100,
                netPoints: -100,
                penaltyReason:
                    'Missed — scheduled daily session ended without feedback',
                submissionQuality: 'insufficient',
                pointsBreakdown: const {'Missed Penalty': -100},
              ),
            );
          } else if (cursor == today && !t.isTaskLocked()) {
            entries.add(
              FeedbackEntryViewData(
                date: cursor,
                feedbackNumber: key,
                dayOfWeek: DateFormat('EEEE').format(cursor),
                dailyTask: taskTitle.isNotEmpty ? taskTitle : null,
                feedbackText: '',
                feedbackCount: 0,
                status: 'pending',
              ),
            );
          }
        }
        cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
      }
    }

    for (final md in (t.metadata?.missedDates ?? const <String>[])) {
      final parsed = DateTime.tryParse(md);
      if (parsed == null) continue;
      final d = DateTime(parsed.year, parsed.month, parsed.day);
      final key = fmtKey(d);
      if (seenDateKeys.contains(key)) continue;
      seenDateKeys.add(key);
      entries.add(
        FeedbackEntryViewData(
          date: d,
          feedbackNumber: key,
          dayOfWeek: DateFormat('EEEE').format(d),
          dailyTask: taskTitle.isNotEmpty ? taskTitle : null,
          feedbackText: '',
          feedbackCount: 0,
          status: 'missed',
          isOnTime: false,
          penaltyPoints: 100,
          netPoints: -100,
          penaltyReason:
              'Missed — scheduled daily session ended without feedback',
          submissionQuality: 'insufficient',
          pointsBreakdown: const {'Missed Penalty': -100},
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverToBoxAdapter(
          child: FeedbackSection(
            entries: entries,
            accent: _C.orange,
            isOwner: isOwner,
            mediaBucket: MediaBucket.weeklyTaskMedia,
            onAddFeedback: (isOwner && !t.isTaskLocked())
                ? (entry) {
                    final target = entry.date ?? DateTime.now();
                    if (t.isDateOpenForFeedback(target) ||
                        (target.year == today.year &&
                            target.month == today.month &&
                            target.day == today.day &&
                            !t.isDayPastEndTime(target))) {
                      WeeklyFeedbackAddDialog.show(
                        context,
                        task: t,
                        selectedDate: target,
                      );
                    }
                  }
                : null,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 4 – METADATA
// Fields: metadata  (summary analytics + radar + sparkline)
// ─────────────────────────────────────────────────────────────────────────────
class _Tab4Metadata extends StatelessWidget {
  final WeekTaskModel t;
  final Color accent;
  const _Tab4Metadata({required this.t, required this.accent});

  @override
  Widget build(BuildContext context) {
    final meta = t.metadata;
    if (meta == null) {
      return _EmptyState(
        icon: Icons.analytics_rounded,
        title: 'No Metadata Yet',
        sub: 'Summary data will appear after task activity.',
        color: accent,
      );
    }

    final progress = meta.progress.toDouble();
    final rating = meta.rating;
    final consistency = meta.consistencyScore;
    final earned = meta.pointsEarned.toDouble();
    final penalty = meta.penaltyPoints.toDouble();
    final net = meta.netTotalPoints.toDouble();
    final completed = meta.completedDays.toDouble();
    final total = meta.totalScheduledDays.clamp(1, 99999).toDouble();
    final missed = meta.missedDays.toDouble();

    // Sparkline from weekly data (net points per week)
    final weekData =
        t.weeklyInfo?.weeks
            ?.map((w) => (w.metrics?.netPoints ?? 0).toDouble())
            .toList() ??
        [];

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(top: 16, bottom: 100),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              // ── Radar chart
              _Card(
                title: 'Performance Radar',
                icon: Icons.radar_rounded,
                color: accent,
                children: [
                  _RadarChart(
                    items: [
                      _RadarItem('Progress', progress / 100),
                      _RadarItem('Rating', rating / 5),
                      _RadarItem('Consist.', consistency / 100),
                      _RadarItem(
                        'Completion',
                        total > 0 ? completed / total : 0,
                      ),
                      _RadarItem(
                        'Points',
                        net > 0
                            ? (net / (earned > 0 ? earned : 1)).clamp(0, 1)
                            : 0,
                      ),
                    ],
                    color: accent,
                  ),
                ],
              ),

              // ── 3 ring widgets
              _Card(
                title: 'Key Metrics',
                icon: Icons.donut_large_rounded,
                color: _C.purple,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _RingWidget(
                        value: progress / 100,
                        label: 'Progress',
                        color: accent,
                        display: '${progress.toInt()}%',
                      ),
                      _RingWidget(
                        value: rating / 5,
                        label: 'Rating',
                        color: _C.gold,
                        display: rating.toStringAsFixed(1),
                      ),
                      _RingWidget(
                        value: consistency / 100,
                        label: 'Consistency',
                        color: _C.cyan,
                        display: '${consistency.toInt()}%',
                      ),
                    ],
                  ),
                ],
              ),

              // ── Points breakdown
              _Card(
                title: 'Points Breakdown',
                icon: Icons.bolt_rounded,
                color: _C.purple,
                children: [
                  _MetaBar(
                    label: 'Earned',
                    value: earned,
                    maxValue: math.max(earned, 1),
                    color: _C.completed,
                    icon: Icons.add_circle_rounded,
                  ),
                  const SizedBox(height: 8),
                  _MetaBar(
                    label: 'Penalty',
                    value: penalty,
                    maxValue: math.max(earned, 1),
                    color: _C.missed,
                    icon: Icons.remove_circle_rounded,
                  ),
                  const SizedBox(height: 8),
                  _MetaBar(
                    label: 'Net Total',
                    value: net.abs(),
                    maxValue: math.max(earned, 1),
                    color: net >= 0 ? _C.teal : _C.missed,
                    icon: Icons.bolt_rounded,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _PointPill(
                        label: 'Earned',
                        value: '+${earned.toInt()}',
                        color: _C.completed,
                      ),
                      _PointPill(
                        label: 'Penalty',
                        value: '-${penalty.toInt()}',
                        color: _C.missed,
                      ),
                      _PointPill(
                        label: 'Net',
                        value: '${net >= 0 ? '+' : ''}${net.toInt()}',
                        color: net >= 0 ? _C.teal : _C.missed,
                      ),
                    ],
                  ),
                ],
              ),

              // ── Day Completion donut
              _Card(
                title: 'Day Completion',
                icon: Icons.pie_chart_rounded,
                color: _C.teal,
                children: [
                  Row(
                    children: [
                      _DonutChart(
                        slices: [
                          _DonutSlice(completed, _C.completed),
                          _DonutSlice(missed, _C.missed),
                          _DonutSlice(
                            math.max(0, total - completed - missed),
                            _C.pending,
                          ),
                        ],
                        center: '$total\ntotal',
                        size: 110,
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          children: [
                            _Tile(
                              icon: Icons.check_circle_rounded,
                              label: 'Completed',
                              value: '${completed.toInt()} days',
                              color: _C.completed,
                            ),
                            _Tile(
                              icon: Icons.cancel_rounded,
                              label: 'Missed',
                              value: '${missed.toInt()} days',
                              color: _C.missed,
                            ),
                            _Tile(
                              icon: Icons.pending_rounded,
                              label: 'Pending',
                              value:
                                  '${math.max(0, total - completed - missed).toInt()} days',
                              color: _C.pending,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              // ── Best / Worst days
              _Card(
                title: 'Best & Worst Days',
                icon: Icons.emoji_events_rounded,
                color: _C.gold,
                children: [
                  if (meta.bestDay.isNotEmpty)
                    _Tile(
                      icon: Icons.emoji_events_rounded,
                      label: 'Best Day',
                      value: meta.bestDay,
                      color: _C.gold,
                    ),
                  if (meta.worstDay.isNotEmpty)
                    _Tile(
                      icon: Icons.sentiment_dissatisfied_rounded,
                      label: 'Worst Day',
                      value: meta.worstDay,
                      color: _C.missed,
                    ),
                  if (meta.missedDates.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Missed Dates',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _C.missed,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: meta.missedDates
                          .map((d) => _Chip(label: d, color: _C.missed))
                          .toList(),
                    ),
                  ],
                ],
              ),

              // ── Net points sparkline per week
              if (weekData.length > 1)
                _Card(
                  title: 'Weekly Net Points Trend',
                  icon: Icons.show_chart_rounded,
                  color: _C.teal,
                  children: [
                    _Sparkline(data: weekData, color: _C.teal, height: 70),
                  ],
                ),

              // ── AI Insights ────────────────────────────────────────────────
              if (meta.taskInsights != null)
                _Card(
                  title: 'AI Insights',
                  icon: Icons.psychology_rounded,
                  color: _C.indigo,
                  children: [
                    if ((meta.taskInsights!.strengths ?? []).isNotEmpty)
                      FuturisticDetailCard(
                        label: 'Key Strengths',
                        items: meta.taskInsights!.strengths,
                        icon: Icons.fitness_center_rounded,
                        accent: _C.completed,
                      ),
                    if ((meta.taskInsights!.areasForImprovement ?? [])
                        .isNotEmpty)
                      FuturisticDetailCard(
                        label: 'Areas for Improvement',
                        items: meta.taskInsights!.areasForImprovement,
                        icon: Icons.trending_up_rounded,
                        accent: _C.deepOrange,
                      ),
                    if ((meta.taskInsights!.recommendations ?? []).isNotEmpty)
                      FuturisticDetailCard(
                        label: 'AI Recommendations',
                        items: meta.taskInsights!.recommendations,
                        icon: Icons.lightbulb_rounded,
                        accent: _C.gold,
                      ),
                  ],
                ),

              // ── Core Rewards Collection ───────────────────────────────
              const SizedBox(height: 16),
              _Card(
                title: 'Core Rewards Collection',
                icon: Icons.workspace_premium_rounded,
                color: _C.gold,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children:
                        [
                          RewardTier.spark,
                          RewardTier.flame,
                          RewardTier.ember,
                          RewardTier.blaze,
                          RewardTier.crystal,
                          RewardTier.prism,
                          RewardTier.radiant,
                          RewardTier.nova,
                        ].map((tier) {
                          final capitalizedTier =
                              tier.name[0].toUpperCase() +
                              tier.name.substring(1);
                          final isEarned =
                              meta.rewardsSummary?.rewardTiersUnlocked
                                  ?.contains(capitalizedTier) ??
                              false;

                          final previewRp =
                              RewardManager.packageForCollectionTile(
                                tier: tier,
                                isEarned: isEarned,
                                source: RewardSource.weekTask,
                              );
                          return PremiumRewardBox(
                            taskId: '${t.id}_$tier',
                            taskType: 'weeklyTask',
                            taskTitle: t.aboutTask?.taskName ?? 'Weekly Task',
                            rewardPackage: previewRp,
                            width: 80,
                            height: 80,
                            borderRadius: BorderRadius.circular(6),
                          );
                        }).toList(),
                  ),
                ],
              ),
            ]),
          ),
        ),
      ],
    );
  }
}

class _RingWidget extends StatelessWidget {
  final double value;
  final String label;
  final Color color;
  final String display;
  const _RingWidget({
    required this.value,
    required this.label,
    required this.color,
    required this.display,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: 80,
          height: 80,
          child: AdvancedProgressIndicator(
            progress: value.clamp(0, 1),
            shape: ProgressShape.circular,
            gradientColors: [color.withValues(alpha: 0.45), color],
            backgroundColor: color.withValues(alpha: 0.1),
            labelStyle: ProgressLabelStyle.custom,
            customLabel: display,
            labelTextStyle: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: color,
            ),
            animated: !(MediaQuery.maybeDisableAnimationsOf(context) ?? false),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
      ],
    );
  }
}

class _MetaBar extends StatelessWidget {
  final String label;
  final double value;
  final double maxValue;
  final Color color;
  final IconData icon;
  const _MetaBar({
    required this.label,
    required this.value,
    required this.maxValue,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 8),
        SizedBox(
          width: 70,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
        Expanded(
          child: CustomProgressIndicator(
            progress: (value / maxValue).clamp(0, 1),
            progressBarName: '',
            progressColor: color,
            backgroundColor: color.withValues(alpha: 0.1),
            baseHeight: 10,
            progressLabelDisplay: ProgressLabelDisplay.none,
            borderRadius: 99,
            padding: EdgeInsets.zero,
            margin: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }
}

class _PointPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _PointPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.45),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 5 – SOCIAL
// Fields: social_info + share_info
// ─────────────────────────────────────────────────────────────────────────────
class _Tab5Social extends StatefulWidget {
  final WeekTaskModel t;
  final bool isOwner;
  const _Tab5Social({required this.t, required this.isOwner});

  @override
  State<_Tab5Social> createState() => _Tab5SocialState();
}

class _Tab5SocialState extends State<_Tab5Social> {
  int _chatShareCount = 0;

  @override
  void initState() {
    super.initState();
    _loadChatShares();
  }

  Future<void> _loadChatShares() async {
    try {
      final chatShareCount = await context
          .read<ChatMessageProvider>()
          .getShareCountForSharedContent(widget.t.id ?? '');
      if (mounted && chatShareCount > 0) {
        setState(() {
          _chatShareCount = chatShareCount;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final si = widget.t.socialInfo;
    final sh = widget.t.shareInfo;
    final profile = context.watch<ProfileProvider>().currentProfile;

    return CustomScrollView(
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(top: 16, bottom: 100),
          sliver: SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Column(
                children: [
                  SocialInfoSection(
                    accentColor: _C.indigo,
                    isAuthUser: widget.isOwner,
                    isVisibleToPublic: sh?.isVisibleToPublic ?? true,
                    authorName: profile?.displayName ?? 'Owner',
                    authorAvatar: profile?.profileUrl,
                    authorHandle: profile?.username != null
                        ? '@${profile!.username}'
                        : '@creator',
                    sourceItem: widget.t,
                    postType: 'weekly_task',
                    visibilitySettings:
                        si?.visibilitySettings ??
                        const SectionVisibilitySettings(),
                    onVisibilityChanged: (newSettings) async {
                      final updated = widget.t.copyWith(
                        socialInfo:
                            (widget.t.socialInfo ??
                                    const WeeklyTaskSocialInfo())
                                .copyWith(visibilitySettings: newSettings),
                      );
                      await context.read<WeekTaskProvider>().updateTask(
                        updated,
                      );
                    },
                    socialInfo: SharedSocialInfo(
                      isPosted: si?.isPosted ?? false,
                      visibility: si?.visibility ?? 'public',
                      postId: si?.postId ?? '',
                      likesCount: si?.likesCount ?? 0,
                      commentsCount: si?.commentsCount ?? 0,
                      sharesCount: si?.sharesCount ?? 0,
                      chatShareCount: _chatShareCount,
                      postedAt: si?.postedAt != null
                          ? DateTime.tryParse(si!.postedAt!)
                          : null,
                      postInsights: si?.postInsights != null
                          ? SharedPostInsights(
                              engagementRate:
                                  si!.postInsights!.engagementRate ?? '',
                              reach: si.postInsights!.reach ?? 0,
                              audienceSentiment:
                                  si.postInsights!.audienceSentiment ?? '',
                              topComments: (si.postInsights!.topComments ?? [])
                                  .map(
                                    (c) => SharedTopComment(
                                      user: c.user ?? '',
                                      text: c.text ?? '',
                                      timestamp:
                                          DateTime.tryParse(
                                            c.timestamp ?? '',
                                          ) ??
                                          DateTime.now(),
                                    ),
                                  )
                                  .toList(),
                            )
                          : null,
                      visibilitySettings:
                          si?.visibilitySettings ??
                          const SectionVisibilitySettings(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ShareInfoSection(
                    isAuthUser: widget.isOwner,
                    accentColor: _C.indigo,
                    sourceItem: widget.t,
                    postType: 'weekly_task',
                    chatShareCount: _chatShareCount,
                    onShareVisibilityChanged: (isVisible) async {
                      final currentSh =
                          widget.t.shareInfo ?? const WeeklyTaskShareInfo();
                      final updatedShareInfo = currentSh.copyWith(
                        isVisibleToPublic: isVisible,
                      );
                      final updatedTask = widget.t.copyWith(
                        shareInfo: updatedShareInfo,
                      );
                      await context.read<WeekTaskProvider>().updateTask(
                        updatedTask,
                      );
                    },
                    shareInfo: SharedShareInfo(
                      isShared: sh?.isShared ?? false,
                      shareType: sh?.shareType ?? 'public',
                      shareCount: sh?.shareCount ?? 0,
                      shareLink: sh?.shareLink ?? '',
                      sharedWith:
                          sh?.shareAnalytics?.sharedWithUsers
                              ?.map((e) => e.userId)
                              .toList() ??
                          const [],
                      lastSharedAt: sh?.lastSharedAt != null
                          ? DateTime.tryParse(sh!.lastSharedAt!)
                          : null,
                      shareAnalytics: sh?.shareAnalytics != null
                          ? SharedShareAnalytics(
                              views: sh!.shareAnalytics!.views ?? 0,
                              uniqueViewers:
                                  sh.shareAnalytics!.uniqueViewers ?? 0,
                              clickThroughRate:
                                  sh.shareAnalytics!.clickThroughRate ?? '',
                              sharedByOthers:
                                  sh.shareAnalytics!.sharedByOthers ?? 0,
                              sharesPerRecipient:
                                  sh.shareAnalytics!.sharesPerRecipient ?? 0.0,
                            )
                          : null,
                      isVisibleToPublic: sh?.isVisibleToPublic ?? true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String title;
  final String sub;
  final IconData icon;
  final Color? color;
  const _EmptyState({
    required this.title,
    required this.sub,
    required this.icon,
    this.color,
  });
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: c.withValues(alpha: 0.55)),
            const SizedBox(height: 12),
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              sub,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
