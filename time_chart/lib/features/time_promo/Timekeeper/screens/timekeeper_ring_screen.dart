import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:alarm/alarm.dart';
import '../models/timekeeper_alarm_model.dart';
import '../services/timekeeper_alarm_service.dart';
import '../services/timekeeper_audio_service.dart';
import '../widgets/timekeeper_challenge_widget.dart';

class TimekeeperRingScreen extends StatefulWidget {
  final TimekeeperAlarmModel alarm;
  final VoidCallback onDismiss;
  final VoidCallback onSnooze;

  const TimekeeperRingScreen({
    super.key,
    required this.alarm,
    required this.onDismiss,
    required this.onSnooze,
  });

  @override
  State<TimekeeperRingScreen> createState() => _TimekeeperRingScreenState();
}

class _TimekeeperRingScreenState extends State<TimekeeperRingScreen>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late AnimationController _bellWiggleController;
  late Animation<double> _bellRotationAnimation;
  late DateTime _currentTime;
  Timer? _clockTimer;
  Timer? _vibrationTimer;

  bool _isChallengeActive = false;
  bool _isDismissed = false;

  @override
  void initState() {
    super.initState();
    _currentTime = DateTime.now();

    // Pulse animation for radar rings and background glow
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );

    // Wiggle animation for ringing alarm bell
    _bellWiggleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _bellRotationAnimation = Tween<double>(begin: -0.15, end: 0.15).animate(
      CurvedAnimation(parent: _bellWiggleController, curve: Curves.easeInOut),
    );

    // Live clock ticker every second
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _currentTime = DateTime.now());
    });

    _isChallengeActive = widget.alarm.challengeType != AlarmChallengeType.none;

    // Start physical device vibration loops
    _startVibrationLoop();

    // Ensure audio is actively ringing with fallback check
    _ensureAudioPlaying();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      if (_pulseController.isAnimating) _pulseController.stop();
      if (_bellWiggleController.isAnimating) _bellWiggleController.stop();
    } else {
      if (!_pulseController.isAnimating) _pulseController.repeat();
      if (!_bellWiggleController.isAnimating) {
        _bellWiggleController.repeat(reverse: true);
      }
    }
  }

  @override
  void dispose() {
    _isDismissed = true;
    _stopVibrationLoop();
    _clockTimer?.cancel();
    _pulseController.dispose();
    _bellWiggleController.dispose();
    TimekeeperAudioService.instance.stopAlarmFallback().ignore();
    super.dispose();
  }

  /// Start rhythm-matched continuous vibration loops while ringing
  void _startVibrationLoop() {
    if (!widget.alarm.vibrate) return;

    _pulseVibrate();

    Duration interval;
    switch (widget.alarm.vibrationPattern) {
      case 'rapid':
        interval = const Duration(milliseconds: 400);
        break;
      case 'heartbeat':
        interval = const Duration(milliseconds: 1200);
        break;
      default:
        interval = const Duration(milliseconds: 800);
    }

    _vibrationTimer = Timer.periodic(interval, (_) {
      if (!_isDismissed && mounted) {
        _pulseVibrate();
      }
    });
  }

  void _pulseVibrate() {
    if (!mounted || _isDismissed) return;

    if (widget.alarm.vibrationPattern == 'heartbeat') {
      HapticFeedback.heavyImpact();
      Future.delayed(const Duration(milliseconds: 220), () {
        if (mounted && !_isDismissed) {
          HapticFeedback.mediumImpact();
        }
      });
    } else if (widget.alarm.vibrationPattern == 'rapid') {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.vibrate();
      HapticFeedback.heavyImpact();
    }
  }

  void _stopVibrationLoop() {
    _vibrationTimer?.cancel();
    _vibrationTimer = null;
  }

  /// Check if hardware alarm audio is playing; if not, initiate resilient audio fallback
  Future<void> _ensureAudioPlaying() async {
    try {
      final hardwareId = TimekeeperAlarmService.instance.getHardwareId(
        widget.alarm.id,
      );
      final isRinging = await Alarm.isRinging(hardwareId);

      // If native alarm didn't start audio, play fallback via TimekeeperAudioService
      if (!isRinging && !_isDismissed) {
        await TimekeeperAudioService.instance.playAlarmFallback(
          widget.alarm.soundPath,
          widget.alarm.volume,
        );
      }
    } catch (_) {}
  }

  void _handleDismiss() {
    if (_isDismissed) return;
    _isDismissed = true;
    _stopVibrationLoop();
    HapticFeedback.heavyImpact();
    TimekeeperAudioService.instance.stopAlarmFallback().ignore();
    widget.onDismiss();
  }

  void _handleSnooze() {
    if (_isDismissed) return;
    _isDismissed = true;
    _stopVibrationLoop();
    HapticFeedback.mediumImpact();
    TimekeeperAudioService.instance.stopAlarmFallback().ignore();
    widget.onSnooze();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final primaryAccent = colorScheme.primary.computeLuminance() > 0.4
        ? colorScheme.primary
        : const Color(0xFF6366F1); // Radiant Indigo / Purple

    final timeFormat = DateFormat('hh:mm');
    final secondsFormat = DateFormat(':ss');
    final periodFormat = DateFormat('a');
    final dateFormat = DateFormat('EEEE, MMMM d, y');

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Color(0xFF070B18),
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: PopScope(
        canPop:
            false, // Prevent accidental back button dismissal while waking up
        child: Scaffold(
          backgroundColor: const Color(0xFF070B18), // Deep nocturnal obsidian
          body: Stack(
            children: [
              // 1. Ambient Background Gradient & Pulsing Radar Waves
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0.0, -0.2),
                      radius: 1.4,
                      colors: [
                        Color(0xFF1E1B4B), // Indigo nocturnal glow
                        Color(0xFF0F172A), // Slate night
                        Color(0xFF070B18), // Obsidian base
                      ],
                    ),
                  ),
                ),
              ),

              // 2. Animated expanding radar sonar rings
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, _) {
                    final t1 = Curves.easeOutSine.transform(
                      _pulseController.value,
                    );
                    final t2 = Curves.easeOutSine.transform(
                      (_pulseController.value + 0.5) % 1.0,
                    );
                    return CustomPaint(
                      painter: _RadarWavesPainter(
                        color: primaryAccent,
                        progress1: t1,
                        progress2: t2,
                      ),
                    );
                  },
                ),
              ),

              // 3. Main Screen Content
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (constraints.maxHeight - 32).clamp(
                            0.0,
                            double.infinity,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(height: 12),

                                // Module Capsule & Sound Info
                                _buildHeaderCapsule(primaryAccent),

                                const SizedBox(height: 24),

                                // Bell Icon with animated wiggle
                                _buildAnimatedBell(primaryAccent),

                                const SizedBox(height: 20),

                                // Giant Hero Clock Display
                                _buildClockDisplay(
                                  timeFormat,
                                  secondsFormat,
                                  periodFormat,
                                  dateFormat,
                                  primaryAccent,
                                ),

                                const SizedBox(height: 16),

                                // Alarm Label Badge
                                _buildAlarmLabelBadge(primaryAccent),
                              ],
                            ),

                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(height: 20),

                                // Wake-up Challenge or Slider Dismissal
                                if (_isChallengeActive) ...[
                                  _buildChallengeCard(),
                                ] else ...[
                                  _SlideToDismissWidget(
                                    accentColor: primaryAccent,
                                    onDismiss: _handleDismiss,
                                  ),
                                ],

                                const SizedBox(height: 14),

                                // Snooze Button
                                _buildSnoozeButton(primaryAccent),

                                const SizedBox(height: 12),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCapsule(Color accent) {
    final bool isSnoozed = widget.alarm.snoozeCount > 0;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Alarm Tag
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                color: accent.withValues(alpha: 0.45),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.25),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.alarm_rounded, color: accent, size: 18),
                const SizedBox(width: 8),
                const Flexible(
                  child: Text(
                    'TIMEKEEPER ALARM',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 1.5,
                    ),
                  ),
                ),
                if (isSnoozed) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.amber.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      'Snooze #${widget.alarm.snoozeCount}',
                      style: const TextStyle(
                        color: Colors.amberAccent,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAnimatedBell(Color accent) {
    return AnimatedBuilder(
      animation: _bellRotationAnimation,
      builder: (context, child) {
        return Transform.rotate(
          angle: _bellRotationAnimation.value,
          child: child,
        );
      },
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [accent, accent.withValues(alpha: 0.7)],
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.5),
              blurRadius: 28,
              spreadRadius: 4,
            ),
          ],
        ),
        child: const Icon(
          Icons.notifications_active_rounded,
          color: Colors.white,
          size: 42,
        ),
      ),
    );
  }

  Widget _buildClockDisplay(
    DateFormat timeFormat,
    DateFormat secondsFormat,
    DateFormat periodFormat,
    DateFormat dateFormat,
    Color accent,
  ) {
    return Column(
      children: [
        // Main Time
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                timeFormat.format(_currentTime),
                style: TextStyle(
                  fontSize: 76,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: 2.0,
                  height: 1.0,
                  shadows: [
                    Shadow(
                      color: accent.withValues(alpha: 0.4),
                      blurRadius: 24,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Text(
                secondsFormat.format(_currentTime),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: accent,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accent.withValues(alpha: 0.5)),
                ),
                child: Text(
                  periodFormat.format(_currentTime),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),

        // Date Display
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 14,
              color: Colors.white.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 6),
            Text(
              dateFormat.format(_currentTime),
              style: TextStyle(
                fontSize: 15,
                color: Colors.white.withValues(alpha: 0.8),
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAlarmLabelBadge(Color accent) {
    final label = widget.alarm.label.trim();
    final soundTitle = widget.alarm.soundTitle;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          Text(
            label.isNotEmpty ? label : 'Time to Wake Up!',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: 0.3,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.music_note_rounded, size: 14, color: accent),
              const SizedBox(width: 4),
              Text(
                soundTitle,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChallengeCard() {
    if (widget.alarm.challengeType == AlarmChallengeType.math) {
      return TimekeeperMathChallengeWidget(
        difficulty: widget.alarm.challengeDifficulty,
        onSolved: _handleDismiss,
      );
    } else if (widget.alarm.challengeType == AlarmChallengeType.shake) {
      return TimekeeperShakeChallengeWidget(
        difficulty: widget.alarm.challengeDifficulty,
        onSolved: _handleDismiss,
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildSnoozeButton(Color accent) {
    final hasRemaining =
        widget.alarm.maxSnoozeCount <= 0 ||
        widget.alarm.snoozeCount < widget.alarm.maxSnoozeCount;

    if (!hasRemaining) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'Maximum snoozes reached (${widget.alarm.maxSnoozeCount})',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.5),
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return OutlinedButton.icon(
      onPressed: _handleSnooze,
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: 0.06),
        minimumSize: const Size(double.infinity, 54),
        side: BorderSide(
          color: Colors.white.withValues(alpha: 0.25),
          width: 1.5,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      icon: const Icon(Icons.snooze_rounded, size: 22),
      label: Text(
        'Snooze (${widget.alarm.snoozeDurationMinutes} mins)',
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

/// Dynamic background radar rings painter
class _RadarWavesPainter extends CustomPainter {
  final Color color;
  final double progress1;
  final double progress2;

  _RadarWavesPainter({
    required this.color,
    required this.progress1,
    required this.progress2,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.38);
    final maxRadius = size.width * 0.75;

    _drawWave(canvas, center, maxRadius * progress1, (1.0 - progress1));
    _drawWave(canvas, center, maxRadius * progress2, (1.0 - progress2));
  }

  void _drawWave(Canvas canvas, Offset center, double radius, double opacity) {
    final paint = Paint()
      ..color = color.withValues(alpha: opacity.clamp(0.0, 1.0) * 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _RadarWavesPainter oldDelegate) {
    return oldDelegate.progress1 != progress1 ||
        oldDelegate.progress2 != progress2;
  }
}

/// Premium Interactive Slide-To-Dismiss Track
class _SlideToDismissWidget extends StatefulWidget {
  final Color accentColor;
  final VoidCallback onDismiss;

  const _SlideToDismissWidget({
    required this.accentColor,
    required this.onDismiss,
  });

  @override
  State<_SlideToDismissWidget> createState() => _SlideToDismissWidgetState();
}

class _SlideToDismissWidgetState extends State<_SlideToDismissWidget> {
  double _dragPosition = 0.0;
  bool _isUnlocked = false;

  @override
  Widget build(BuildContext context) {
    const double trackHeight = 64.0;
    const double thumbSize = 52.0;
    const double padding = 6.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final double maxDrag = constraints.maxWidth - thumbSize - (padding * 2);

        return Container(
          height: trackHeight,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: widget.accentColor.withValues(alpha: 0.35),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: widget.accentColor.withValues(alpha: 0.12),
                blurRadius: 18,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              // Shimmering instruction label
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Slide to Dismiss',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.keyboard_double_arrow_right_rounded,
                      color: widget.accentColor.withValues(alpha: 0.9),
                      size: 22,
                    ),
                  ],
                ),
              ),

              // Draggable circular thumb
              Positioned(
                left: padding + _dragPosition,
                child: GestureDetector(
                  onHorizontalDragUpdate: (details) {
                    if (_isUnlocked) return;
                    setState(() {
                      _dragPosition = (_dragPosition + details.delta.dx).clamp(
                        0.0,
                        maxDrag,
                      );
                    });
                  },
                  onHorizontalDragEnd: (details) {
                    if (_isUnlocked) return;
                    if (_dragPosition >= maxDrag * 0.75) {
                      setState(() {
                        _isUnlocked = true;
                        _dragPosition = maxDrag;
                      });
                      HapticFeedback.heavyImpact();
                      widget.onDismiss();
                    } else {
                      // Animate back to start
                      setState(() {
                        _dragPosition = 0.0;
                      });
                      HapticFeedback.lightImpact();
                    }
                  },
                  child: Container(
                    width: thumbSize,
                    height: thumbSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          widget.accentColor,
                          widget.accentColor.withValues(alpha: 0.8),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: widget.accentColor.withValues(alpha: 0.6),
                          blurRadius: 16,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.stop_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
