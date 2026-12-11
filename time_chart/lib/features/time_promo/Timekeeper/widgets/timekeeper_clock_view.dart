import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/timekeeper_alarm_model.dart';
import '../providers/timekeeper_alarm_provider.dart';

class TimekeeperClockView extends StatefulWidget {
  final TimekeeperAlarmModel? nextAlarm;
  final VoidCallback? onTap;

  const TimekeeperClockView({super.key, this.nextAlarm, this.onTap});

  @override
  State<TimekeeperClockView> createState() => _TimekeeperClockViewState();
}

class _TimekeeperClockViewState extends State<TimekeeperClockView> {
  late DateTime _currentTime;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _currentTime = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _currentTime = DateTime.now();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final hourMinuteFormat = DateFormat('hh:mm');
    final secondsFormat = DateFormat('ss');
    final periodFormat = DateFormat('a');
    final dateFormat = DateFormat('EEEE, MMMM d');

    final next = widget.nextAlarm;

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                    colorScheme.primary.withValues(alpha: 0.12),
                  ]
                : [
                    colorScheme.primaryContainer.withValues(alpha: 0.35),
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: colorScheme.primary.withValues(alpha: 0.2),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: colorScheme.primary.withValues(
                alpha: isDark ? 0.08 : 0.05,
              ),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          children: [
            // Current Date
            Text(
              dateFormat.format(_currentTime).toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
              ),
            ),

            const SizedBox(height: 8),

            // Digital Clock Display
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    hourMinuteFormat.format(_currentTime),
                    style: TextStyle(
                      fontSize: 54,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.0,
                      color: colorScheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        periodFormat.format(_currentTime),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: colorScheme.primary,
                        ),
                      ),
                      Text(
                        secondsFormat.format(_currentTime),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.7,
                          ),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Upcoming Alarm Pill
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: next != null
                    ? colorScheme.primaryContainer.withValues(alpha: 0.75)
                    : colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.4,
                      ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: next != null
                      ? colorScheme.primary.withValues(alpha: 0.4)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    next != null
                        ? Icons.alarm_on_rounded
                        : Icons.alarm_off_rounded,
                    size: 16,
                    color: next != null
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      next != null
                          ? 'Upcoming: ${next.formattedTime} (${next.getRemainingTimeText()})'
                          : 'No upcoming alarms scheduled',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: next != null
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.7,
                              ),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen digital clock opened directly when tapping the Alarm Clock widget.
class TimekeeperFullscreenClockScreen extends StatefulWidget {
  final TimekeeperAlarmModel? initialNextAlarm;

  const TimekeeperFullscreenClockScreen({super.key, this.initialNextAlarm});

  static Future<void> show(
    BuildContext context, {
    TimekeeperAlarmModel? nextAlarm,
  }) {
    TimekeeperAlarmProvider? provider;
    try {
      provider = Provider.of<TimekeeperAlarmProvider>(context, listen: false);
    } catch (_) {
      provider = null;
    }

    final screen = TimekeeperFullscreenClockScreen(initialNextAlarm: nextAlarm);
    final Widget child = provider != null
        ? ChangeNotifierProvider<TimekeeperAlarmProvider>.value(
            value: provider,
            child: screen,
          )
        : screen;

    return Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => child,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        transitionsBuilder: (_, anim, _, routeChild) =>
            FadeTransition(opacity: anim, child: routeChild),
      ),
    );
  }

  @override
  State<TimekeeperFullscreenClockScreen> createState() =>
      _TimekeeperFullscreenClockScreenState();
}

class _TimekeeperFullscreenClockScreenState
    extends State<TimekeeperFullscreenClockScreen> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    TimekeeperAlarmModel? next = widget.initialNextAlarm;
    try {
      next = context.watch<TimekeeperAlarmProvider>().nextUpcomingAlarm;
    } catch (_) {}

    final colorScheme = Theme.of(context).colorScheme;
    final hourMinute = DateFormat('hh:mm').format(_now);
    final seconds = DateFormat('ss').format(_now);
    final period = DateFormat('a').format(_now);
    final dateStr = DateFormat('EEEE, MMMM d').format(_now).toUpperCase();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Color(0xFF070B18),
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF070B18),
        body: GestureDetector(
          onTap: () => Navigator.of(context).maybePop(),
          behavior: HitTestBehavior.opaque,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      dateStr,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.0,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                    const SizedBox(height: 20),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            hourMinute,
                            style: const TextStyle(
                              fontSize: 96,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2.0,
                              color: Colors.white,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                period,
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: colorScheme.primary,
                                ),
                              ),
                              Text(
                                seconds,
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white.withValues(alpha: 0.65),
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: next != null
                              ? colorScheme.primary.withValues(alpha: 0.5)
                              : Colors.white12,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            next != null
                                ? Icons.alarm_on_rounded
                                : Icons.alarm_off_rounded,
                            size: 18,
                            color: next != null
                                ? colorScheme.primary
                                : Colors.white54,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              next != null
                                  ? 'Upcoming: ${next.formattedTime} (${next.getRemainingTimeText()})'
                                  : 'No upcoming alarms scheduled',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 44),
                    Text(
                      'Tap anywhere to exit full view',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
