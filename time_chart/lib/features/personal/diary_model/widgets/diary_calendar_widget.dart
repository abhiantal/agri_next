import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:go_router/go_router.dart';

// ============================================================
// ENUMS & DESIGN TOKENS
// ============================================================

class _Tok {
  const _Tok._();

  static const double br = 24.0;
  static const double cr = 14.0;
  static const double gap = 6.0;

  static const dayShort = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  // Colors based on mood rating (1-5)
  static const Map<int, List<Color>> moodColors = {
    5: [Color(0xFF10B981), Color(0xFF059669)], // Amazing (Green)
    4: [Color(0xFF3B82F6), Color(0xFF2563EB)], // Good (Blue)
    3: [Color(0xFFF59E0B), Color(0xFFD97706)], // Okay (Yellow/Orange)
    2: [Color(0xFFF97316), Color(0xFFEA580C)], // Bad (Orange/Red)
    1: [Color(0xFFEF4444), Color(0xFFDC2626)], // Awful (Red)
    0: [Color(0xFF8B5CF6), Color(0xFF7C3AED)], // Unrated (Purple)
  };
}

class _Cell {
  final DateTime date;
  final bool isCurMonth;
  final bool isToday;
  final bool isStartDate;
  final bool isBeforeSignup;
  final List<DiaryEntryModel> entries;

  const _Cell({
    required this.date,
    required this.isCurMonth,
    required this.isToday,
    this.isStartDate = false,
    this.isBeforeSignup = false,
    required this.entries,
  });

  bool get hasEntry => entries.isNotEmpty;

  int get avgMoodRating {
    if (entries.isEmpty) return 0;
    final validMoods = entries.where((e) => e.mood != null).toList();
    if (validMoods.isEmpty) return 0;

    double sum = 0;
    for (final e in validMoods) {
      final raw = e.mood!.rating;
      // Normalize 1-10 ratings (2, 4, 6, 8, 10) onto 1-5 palette scale
      final normalized = raw > 5 ? (raw / 2).round() : raw;
      sum += normalized;
    }
    return (sum / validMoods.length).round().clamp(1, 5);
  }
}

// ============================================================
// WIDGET
// ============================================================

class DiaryCalendarWidget extends StatefulWidget {
  final List<DiaryEntryModel> entries;
  final DateTime? initialDate;
  final DateTime? userSignupDate;
  final bool showAsDialog;
  final VoidCallback? onClose;

  const DiaryCalendarWidget({
    super.key,
    required this.entries,
    this.initialDate,
    this.userSignupDate,
    this.showAsDialog = false,
    this.onClose,
  });

  static Future<void> show(
    BuildContext context, {
    required List<DiaryEntryModel> entries,
    DateTime? initialDate,
    DateTime? userSignupDate,
  }) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'DiaryCalendar',
      barrierColor: Colors.black.withValues(alpha: 0.75),
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (ctx, _, _) => Material(
        type: MaterialType.transparency,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DiaryCalendarWidget(
              entries: entries,
              initialDate: initialDate,
              userSignupDate: userSignupDate,
              showAsDialog: true,
              onClose: () => Navigator.of(ctx).pop(),
            ),
          ),
        ),
      ),
      transitionBuilder: (_, anim, _, child) {
        final c = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
        return Transform.scale(
          scale: 0.82 + (0.18 * c.value),
          child: FadeTransition(opacity: anim, child: child),
        );
      },
    );
  }

  @override
  State<DiaryCalendarWidget> createState() => _DiaryCalendarWidgetState();
}

class _DiaryCalendarWidgetState extends State<DiaryCalendarWidget>
    with TickerProviderStateMixin {
  late DateTime _curMonth;
  late final PageController _pc;
  late final DateTime _signupDate;
  int _pg = 0;
  List<DateTime> _months = [];

  late AnimationController _glC;
  late Animation<double> _glA;

  late AnimationController _floC;
  late Animation<double> _floA;

  late AnimationController _pulC;
  late Animation<double> _pulA;

  bool _animationsDisabled = false;

  @override
  void initState() {
    super.initState();

    _resolveSignupDate();
    _curMonth = DateTime(
      (widget.initialDate ?? DateTime.now()).year,
      (widget.initialDate ?? DateTime.now()).month,
      1,
    );
    _genMonths();
    _pc = PageController(initialPage: _pg);

    _glC = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
    _glA = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _glC, curve: Curves.easeInOutSine));

    _floC = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );
    _floA = Tween<double>(
      begin: -3.0,
      end: 3.0,
    ).animate(CurvedAnimation(parent: _floC, curve: Curves.easeInOutSine));

    _pulC = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _pulA = Tween<double>(
      begin: 1.0,
      end: 1.15,
    ).animate(CurvedAnimation(parent: _pulC, curve: Curves.easeInOut));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations != _animationsDisabled || !_glC.isAnimating) {
      _animationsDisabled = disableAnimations;
      if (disableAnimations) {
        _glC.stop();
        _glC.value = 0.5;
        _floC.stop();
        _floC.value = 0.5;
        _pulC.stop();
        _pulC.value = 0.0;
      } else {
        if (!_glC.isAnimating) _glC.repeat(reverse: true);
        if (!_floC.isAnimating) _floC.repeat(reverse: true);
        if (!_pulC.isAnimating) _pulC.repeat(reverse: true);
      }
    }
  }

  @override
  void dispose() {
    _pc.dispose();
    _glC.dispose();
    _floC.dispose();
    _pulC.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(DiaryCalendarWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entries.length != widget.entries.length) {
      _genMonths();
      if (mounted) setState(() {});
    }
  }

  DateTime _d(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  void _resolveSignupDate() {
    final now = DateTime.now();
    DateTime signup = widget.userSignupDate ?? now;
    if (widget.userSignupDate == null) {
      try {
        final user = Supabase.instance.client.auth.currentUser;
        if (user != null) {
          final parsed = DateTime.tryParse(user.createdAt);
          if (parsed != null) {
            signup = parsed;
          }
        }
      } catch (_) {}
    }
    // Also consider earliest entry date if it is before signup date
    for (final e in widget.entries) {
      final ed = _d(e.entryDate);
      if (ed.isBefore(signup)) {
        signup = ed;
      }
    }
    _signupDate = DateTime(signup.year, signup.month, signup.day);
  }

  void _genMonths() {
    final now = DateTime.now();
    final first = DateTime(_signupDate.year, _signupDate.month, 1);
    var last = DateTime(now.year, now.month + 12, 1);

    for (var e in widget.entries) {
      final d = _d(e.entryDate);
      if (d.isAfter(last)) {
        last = DateTime(d.year, d.month + 1, 1);
      }
    }

    _months = [];
    DateTime curr = first;
    while (!curr.isAfter(last)) {
      _months.add(curr);
      curr = DateTime(curr.year, curr.month + 1, 1);
    }

    _pg = _months.indexWhere(
      (m) => m.year == _curMonth.year && m.month == _curMonth.month,
    );
    if (_pg == -1) {
      _pg = _months.indexWhere(
        (m) => m.year == now.year && m.month == now.month,
      );
      if (_pg == -1) _pg = 0;
      _curMonth = _months[_pg];
    }
  }

  /// Returns the actual number of grid rows needed for [month].
  int _rowCount(DateTime month) {
    final first = DateTime(month.year, month.month, 1);
    final last = DateTime(month.year, month.month + 1, 0);
    final lead = first.weekday % 7;
    final total = lead + last.day;
    return (total / 7).ceil();
  }

  List<_Cell> _cells(DateTime month) {
    final today = _d(DateTime.now());
    final firstDay = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final firstWeekday = firstDay.weekday % 7; // 0 = Sun
    // Only pad to the next complete row — never always 6 rows.
    final rows = ((firstWeekday + daysInMonth) / 7).ceil();
    final totalCells = rows * 7;

    final startOffset = firstDay.subtract(Duration(days: firstWeekday));

    return List.generate(totalCells, (i) {
      final dt = startOffset.add(Duration(days: i));
      final dateOnly = _d(dt);

      final dayEntries = widget.entries.where((e) {
        return _d(e.entryDate).isAtSameMomentAs(dateOnly);
      }).toList();

      final isBefore = dateOnly.isBefore(_signupDate);
      final isStart = dateOnly.isAtSameMomentAs(_signupDate);

      return _Cell(
        date: dateOnly,
        isCurMonth: dt.month == month.month,
        isToday: dateOnly.isAtSameMomentAs(today),
        isStartDate: isStart,
        isBeforeSignup: isBefore,
        entries: dayEntries,
      );
    });
  }

  Map<String, int> _stats() {
    int total = widget.entries.length;
    int best = 0;
    int worst = 0;
    int missed = 0;

    final today = _d(DateTime.now());

    DateTime first = widget.userSignupDate != null
        ? _d(widget.userSignupDate!)
        : (widget.entries.isNotEmpty
              ? _d(widget.entries.first.entryDate)
              : today);

    for (var e in widget.entries) {
      final d = _d(e.entryDate);
      if (d.isBefore(first)) first = d;

      if (e.mood != null) {
        final raw = e.mood!.rating;
        final normalized = raw > 5 ? (raw / 2).round() : raw;
        if (normalized >= 4) best++;
        if (normalized <= 2) worst++;
      }
    }

    if (first.isAfter(today)) first = today;

    // Calculate missed days from first entry (or signup) to today
    DateTime curr = first;
    while (curr.isBefore(today)) {
      final isSignup =
          widget.userSignupDate != null &&
          curr.isAtSameMomentAs(_d(widget.userSignupDate!));
      if (!isSignup) {
        final hasEntry = widget.entries.any(
          (e) => _d(e.entryDate).isAtSameMomentAs(curr),
        );
        if (!hasEntry) missed++;
      }
      curr = curr.add(const Duration(days: 1));
    }

    return {'total': total, 'best': best, 'worst': worst, 'missed': missed};
  }

  void _nav(int p) {
    if (p < 0 || p >= _months.length) return;
    HapticFeedback.selectionClick();
    _pc.animateToPage(
      p,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = Theme.of(context);
    final dk = th.brightness == Brightness.dark;
    final stats = _stats();

    return AnimatedBuilder(
      animation: _glA,
      builder: (_, child) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dk
                ? [const Color(0xFF0F0F1E), const Color(0xFF1A1A2E)]
                : [const Color(0xFFF8F9FF), Colors.white],
          ),
          borderRadius: BorderRadius.circular(_Tok.br),
          border: Border.all(
            color: dk
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: th.colorScheme.primary.withValues(
                alpha: _glA.value * 0.15,
              ),
              blurRadius: 30,
              spreadRadius: -5,
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: dk ? 0.5 : 0.12),
              blurRadius: 40,
              offset: const Offset(0, 20),
              spreadRadius: -10,
            ),
          ],
        ),
        child: child,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_Tok.br),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _header(th, dk),
              _legend(th, dk),
              _monthNav(th, dk),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: _wdHdr(th, dk),
              ),
              const SizedBox(height: 6),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final gridWidth = width - 24;
                  final cellWidth = (gridWidth - (6 * _Tok.gap)) / 7;
                  final aspect = context.responsive(
                    standard: 1.0,
                    compact: 0.95,
                    tablet: 1.1,
                  );
                  final cellHeight = cellWidth / aspect;
                  final rows = _rowCount(_months[_pg]);
                  final gridHeight =
                      (rows * cellHeight) + ((rows - 1) * _Tok.gap);
                  return SizedBox(
                    height: gridHeight,
                    child: PageView.builder(
                      controller: _pc,
                      onPageChanged: (p) => setState(() => _pg = p),
                      itemCount: _months.length,
                      itemBuilder: (_, i) => _grid(_cells(_months[i]), th, dk),
                    ),
                  );
                },
              ),
              if (_months.length > 1) ...[
                const SizedBox(height: 10),
                _dots(th),
              ],
              const SizedBox(height: 12),
              _statsSummary(th, dk, stats),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData th, bool dk) => Container(
    padding: const EdgeInsets.fromLTRB(20, 18, 16, 0),
    child: Row(
      children: [
        AnimatedBuilder(
          animation: _floA,
          builder: (_, child) =>
              Transform.translate(offset: Offset(0, _floA.value), child: child),
          child: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [th.colorScheme.primary, th.colorScheme.secondary],
              ),
              borderRadius: BorderRadius.circular(15),
              boxShadow: [
                BoxShadow(
                  color: th.colorScheme.primary.withValues(alpha: 0.4),
                  blurRadius: 15,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(
              Icons.book_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'JOURNAL TRACKER',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: th.colorScheme.primary,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Diary Calendar',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: dk ? Colors.white : Colors.black87,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),
        if (widget.showAsDialog)
          IconButton(
            onPressed: widget.onClose,
            icon: Icon(
              Icons.close_rounded,
              color: dk ? Colors.white60 : Colors.black54,
            ),
          ),
      ],
    ),
  );

  Widget _legend(ThemeData th, bool dk) {
    Widget item(String label, Color col, IconData ic) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: col.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(ic, size: 11, color: col),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: dk ? Colors.white70 : Colors.black87,
          ),
        ),
      ],
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: dk
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.black.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dk
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [
          item('Start Date', const Color(0xFF06B6D4), Icons.play_arrow_rounded),
          item(
            'Amazing',
            const Color(0xFF10B981),
            Icons.sentiment_very_satisfied_rounded,
          ),
          item(
            'Good',
            const Color(0xFF3B82F6),
            Icons.sentiment_satisfied_alt_rounded,
          ),
          item(
            'Okay',
            const Color(0xFFF59E0B),
            Icons.sentiment_neutral_rounded,
          ),
          item('Missed', const Color(0xFFEF4444), Icons.cancel_rounded),
          item('Today', th.colorScheme.primary, Icons.location_on_rounded),
          item(
            'Unscheduled',
            const Color(0xFF64748B),
            Icons.pause_circle_outline_rounded,
          ),
        ],
      ),
    );
  }

  Widget _monthNav(ThemeData th, bool dk) => AnimatedBuilder(
    animation: _floA,
    builder: (_, child) =>
        Transform.translate(offset: Offset(0, _floA.value * 0.3), child: child),
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            th.colorScheme.primary.withValues(alpha: 0.1),
            th.colorScheme.secondary.withValues(alpha: 0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: th.colorScheme.primary.withValues(alpha: 0.15),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          _navBtn(Icons.chevron_left_rounded, _pg > 0, () => _nav(_pg - 1), th),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, -0.2),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: Text(
                DateFormat('MMMM yyyy').format(_months[_pg]),
                key: ValueKey(_pg),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: th.colorScheme.primary,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
          _navBtn(
            Icons.chevron_right_rounded,
            _pg < _months.length - 1,
            () => _nav(_pg + 1),
            th,
          ),
        ],
      ),
    ),
  );

  Widget _navBtn(IconData icon, bool en, VoidCallback cb, ThemeData th) {
    return GestureDetector(
      onTap: en
          ? () {
              cb();
              HapticFeedback.lightImpact();
            }
          : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: en
              ? th.colorScheme.primary.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          icon,
          size: 24,
          color: en
              ? th.colorScheme.primary
              : th.colorScheme.onSurfaceVariant.withValues(alpha: 0.2),
        ),
      ),
    );
  }

  Widget _grid(List<_Cell> cells, ThemeData th, bool dk) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: GridView.builder(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        childAspectRatio: context.responsive(
          standard: 1.0,
          compact: 0.95,
          tablet: 1.1,
        ),
        crossAxisSpacing: _Tok.gap,
        mainAxisSpacing: _Tok.gap,
      ),
      itemCount: cells.length,
      itemBuilder: (_, i) => _cell(cells[i], i, th, dk),
    ),
  );

  Widget _wdHdr(ThemeData th, bool dk) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
    decoration: BoxDecoration(
      color: dk
          ? Colors.white.withValues(alpha: 0.04)
          : Colors.black.withValues(alpha: 0.03),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: List.generate(7, (i) {
        final isWe = i == 0 || i == 6;
        return Expanded(
          child: Center(
            child: Text(
              _Tok.dayShort[i],
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: isWe
                    ? (dk
                          ? Colors.red.shade300.withValues(alpha: 0.6)
                          : Colors.red.shade400.withValues(alpha: 0.7))
                    : (dk ? Colors.white38 : Colors.black38),
              ),
            ),
          ),
        );
      }),
    ),
  );

  Widget _cell(_Cell c, int idx, ThemeData th, bool dk) =>
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: Duration(milliseconds: 200 + (idx % 14) * 15),
        curve: Curves.easeOutBack,
        builder: (_, s, child) => Transform.scale(scale: s, child: child),
        child: GestureDetector(
          onTap: () {
            if (!c.isCurMonth) return;
            HapticFeedback.lightImpact();
            if (c.entries.isNotEmpty) {
              context.pushNamed(
                'diaryEntryDetailScreen',
                pathParameters: {'entryId': c.entries.first.id},
                extra: c.entries.first,
              );
            } else {
              AppSnackbar.warning('No entries on this day');
            }
          },
          child: _cc(c, dk, th),
        ),
      );

  String _getMoodEmoji(String? moodLabel) {
    if (moodLabel == null) return '';
    switch (moodLabel.toLowerCase()) {
      case 'amazing':
      case 'great':
        return '😄';
      case 'good':
        return '😊';
      case 'okay':
        return '😐';
      case 'sad':
      case 'bad':
        return '😔';
      case 'rough':
      case 'terrible':
        return '😢';
      default:
        return '😊';
    }
  }

  Widget _cc(_Cell c, bool dk, ThemeData th) {
    if (!c.isCurMonth) {
      return Container(
        decoration: BoxDecoration(
          color: dk
              ? Colors.white.withValues(alpha: 0.02)
              : Colors.black.withValues(alpha: 0.01),
          borderRadius: BorderRadius.circular(_Tok.cr),
        ),
        child: Center(
          child: Text(
            '${c.date.day}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: dk ? Colors.white12 : Colors.black12,
            ),
          ),
        ),
      );
    }

    final hasEntry = c.hasEntry;
    final moodRating = c.avgMoodRating;
    final today = _d(DateTime.now());

    final isSignup = c.isStartDate;
    final isMissed = !hasEntry && !c.isBeforeSignup && c.date.isBefore(today);

    List<Color>? gradientColors;
    if (hasEntry) {
      gradientColors = _Tok.moodColors[moodRating] ?? _Tok.moodColors[0]!;
    } else if (isSignup) {
      gradientColors = const [
        Color(0xFF06B6D4),
        Color(0xFF0891B2),
      ]; // Cyan for signup / start date
    }

    final isRed = isMissed && !isSignup;

    final cell = Container(
      decoration: BoxDecoration(
        color: gradientColors != null
            ? null
            : (isRed
                  ? (dk
                        ? Colors.red.withValues(alpha: 0.2)
                        : Colors.red.withValues(alpha: 0.1))
                  : (c.isBeforeSignup
                        ? (dk
                              ? Colors.white.withValues(alpha: 0.02)
                              : Colors.black.withValues(alpha: 0.02))
                        : (dk
                              ? Colors.white.withValues(alpha: 0.04)
                              : Colors.black.withValues(alpha: 0.03)))),
        gradient: gradientColors != null
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradientColors,
              )
            : null,
        borderRadius: BorderRadius.circular(_Tok.cr),
        border: Border.all(
          color: gradientColors != null
              ? gradientColors.first.withValues(alpha: 0.5)
              : (isRed
                    ? Colors.red.withValues(alpha: 0.4)
                    : (dk
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06))),
          width: (gradientColors != null || isRed) ? 1.5 : 1,
        ),
        boxShadow: gradientColors != null
            ? [
                BoxShadow(
                  color: gradientColors.first.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Stack(
        children: [
          if (hasEntry && c.entries.first.mood?.label != null)
            Center(
              child: Text(
                _getMoodEmoji(c.entries.first.mood!.label),
                style: const TextStyle(fontSize: 18),
              ),
            )
          else
            Center(
              child: Text(
                '${c.date.day}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: (hasEntry || isSignup)
                      ? FontWeight.w900
                      : FontWeight.w600,
                  color: (hasEntry || isSignup)
                      ? Colors.white
                      : (isRed
                            ? (dk ? Colors.red.shade300 : Colors.red.shade700)
                            : (c.isBeforeSignup
                                  ? (dk ? Colors.white24 : Colors.black26)
                                  : (dk ? Colors.white60 : Colors.black54))),
                ),
              ),
            ),

          if (hasEntry && c.entries.first.mood?.label != null)
            Positioned(
              top: 4,
              left: 4,
              child: Text(
                '${c.date.day}',
                style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w900,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ),

          if (isSignup)
            Positioned(
              top: 2,
              left: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFF06B6D4),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 3,
                    ),
                  ],
                ),
                child: const Text(
                  'START',
                  style: TextStyle(
                    fontSize: 6.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),

          if (c.isToday)
            Positioned(
              bottom: 4,
              left: 0,
              right: 0,
              child: AnimatedBuilder(
                animation: _pulA,
                builder: (_, _) => Transform.scale(
                  scale: _pulA.value,
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: (hasEntry || isSignup)
                          ? Colors.white
                          : th.colorScheme.primary,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color:
                              ((hasEntry || isSignup)
                                      ? Colors.white
                                      : th.colorScheme.primary)
                                  .withValues(alpha: 0.5),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (c.isToday && !hasEntry && !isSignup) {
      return AnimatedBuilder(
        animation: _pulA,
        builder: (_, _) => Transform.scale(
          scale: _pulA.value * 0.98,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(_Tok.cr),
              boxShadow: [
                BoxShadow(
                  color: th.colorScheme.primary.withValues(alpha: 0.2),
                  blurRadius: 12,
                  spreadRadius: -2,
                ),
              ],
            ),
            child: cell,
          ),
        ),
      );
    }

    return cell;
  }

  Widget _dots(ThemeData th) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: List.generate(_months.length, (i) {
      final sel = i == _pg;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        margin: const EdgeInsets.symmetric(horizontal: 3),
        width: sel ? 18 : 6,
        height: 6,
        decoration: BoxDecoration(
          color: sel
              ? th.colorScheme.primary
              : th.colorScheme.onSurfaceVariant.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(3),
        ),
      );
    }),
  );

  Widget _statsSummary(ThemeData th, bool dk, Map<String, int> stats) {
    final items = [
      (stats['total']!, 'Total', const Color(0xFF9C88FF), Icons.book_rounded),
      (
        stats['best']!,
        'Best',
        const Color(0xFF10B981),
        Icons.sentiment_very_satisfied_rounded,
      ),
      (
        stats['worst']!,
        'Worst',
        const Color(0xFFEF4444),
        Icons.sentiment_very_dissatisfied_rounded,
      ),
      (
        stats['missed']!,
        'Missed',
        const Color(0xFFFF9500),
        Icons.do_not_disturb_alt_rounded,
      ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: dk
                ? [
                    Colors.white.withValues(alpha: 0.06),
                    Colors.white.withValues(alpha: 0.02),
                  ]
                : [
                    Colors.black.withValues(alpha: 0.04),
                    Colors.black.withValues(alpha: 0.01),
                  ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: dk
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.05),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: items.map((it) {
            return Expanded(
              child: AnimatedBuilder(
                animation: _glA,
                builder: (_, child) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: context.responsive(
                        standard: 52.0,
                        compact: 44.0,
                        tablet: 56.0,
                      ),
                      height: context.responsive(
                        standard: 52.0,
                        compact: 44.0,
                        tablet: 56.0,
                      ),
                      decoration: BoxDecoration(
                        color: it.$3.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: it.$3.withValues(
                            alpha: 0.5 + _glA.value * 0.2,
                          ),
                          width: 2.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: it.$3.withValues(alpha: _glA.value * 0.3),
                            blurRadius: 8,
                            spreadRadius: -2,
                          ),
                        ],
                      ),
                      child: child,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      it.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: dk ? Colors.white60 : Colors.black54,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(it.$4, size: 14, color: it.$3),
                          const SizedBox(width: 2),
                          Text(
                            '${it.$1}',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: it.$3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
