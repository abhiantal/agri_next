// ============================================================
// FILE: lib/features/pomodoro/screens/pomodoro_screen.dart
// PURPOSE: Deep Focus Pomodoro & Cyber-Alarm Clock Screen
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../bottom_sheets/pomodoro_duration_sheet.dart';
import '../bottom_sheets/pomodoro_task_selector_sheet.dart';
import '../models/pomodoro_session_model.dart';
import '../providers/pomodoro_provider.dart';
import '../widgets/holographic_dial.dart';

class PomodoroScreen extends StatefulWidget {
  final bool? isEmbedded;

  const PomodoroScreen({super.key, this.isEmbedded = true});

  @override
  State<PomodoroScreen> createState() => _PomodoroScreenState();
}

class _PomodoroScreenState extends State<PomodoroScreen> {
  late PomodoroProvider _pomodoroProvider;

  @override
  void initState() {
    super.initState();
    _pomodoroProvider = PomodoroProvider();
  }

  @override
  void dispose() {
    _pomodoroProvider.dispose();
    super.dispose();
  }

  void _openTaskSelectorSheet() {
    HapticFeedback.mediumImpact();
    PomodoroTaskSelectorSheet.show(context);
  }

  void _openDurationSheet() {
    HapticFeedback.mediumImpact();
    PomodoroDurationSheet.show(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    PomodoroProvider? ancestor;
    if (widget.isEmbedded ?? false) {
      try {
        ancestor = Provider.of<PomodoroProvider>(context, listen: false);
      } catch (_) {
        ancestor = null;
      }
    }
    final effectiveProvider = ancestor ?? _pomodoroProvider;

    return ChangeNotifierProvider<PomodoroProvider>.value(
      value: effectiveProvider,
      child: Consumer<PomodoroProvider>(
        builder: (context, provider, _) {
          final isZen = provider.isZenModeActive;
          final primaryColor = provider.mode.primaryColor;

          return SafeArea(
            top: false,
            child: Scaffold(
              backgroundColor: theme.scaffoldBackgroundColor,
              body: SafeArea(
                child: isZen
                    ? _buildZenModeView(provider)
                    : _buildStandardView(
                        provider,
                        primaryColor,
                        theme,
                        colorScheme,
                        isDark,
                      ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Full-Screen Zen Mode (Zero Distractions)
  Widget _buildZenModeView(PomodoroProvider provider) {
    return GestureDetector(
      onTap: provider.toggleZenMode,
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            HolographicDial(
              progress: provider.progress,
              formattedTime: provider.formattedTime,
              mode: provider.mode,
              isRunning: provider.isRunning,
              linkedTaskName: provider.linkedTaskName,
            ),
            const SizedBox(height: 36),
            // Minimalist Control Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                      provider.isRunning
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                    onPressed: () {
                      if (provider.isRunning) {
                        provider.pauseTimer();
                      } else {
                        provider.startTimer();
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: Colors.white70,
                      size: 22,
                    ),
                    onPressed: provider.resetTimer,
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(
                      Icons.fullscreen_exit_rounded,
                      color: Colors.white70,
                      size: 22,
                    ),
                    onPressed: provider.toggleZenMode,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Tap anywhere to exit Zen Mode',
              style: TextStyle(
                fontSize: 11,
                color: Colors.white.withValues(alpha: 0.35),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Full Standard Pomodoro View
  Widget _buildStandardView(
    PomodoroProvider provider,
    Color primaryColor,
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        children: [
          // Linked Task Card (Works independently or with Day/Week/Goal)
          GestureDetector(
            onTap: _openTaskSelectorSheet,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: provider.linkedTaskName != null
                      ? primaryColor.withValues(alpha: 0.5)
                      : colorScheme.outlineVariant.withValues(alpha: 0.35),
                  width: provider.linkedTaskName != null ? 1.5 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color:
                          (provider.linkedTaskName != null
                                  ? primaryColor
                                  : colorScheme.onSurfaceVariant)
                              .withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      provider.linkedTaskName != null
                          ? Icons.link_rounded
                          : Icons.all_inclusive_rounded,
                      color: provider.linkedTaskName != null
                          ? primaryColor
                          : colorScheme.onSurfaceVariant,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          provider.linkedTaskName != null
                              ? '${provider.linkedTaskType ?? "Task"}: "${provider.linkedTaskName}"'
                              : 'Free Flow Focus • Independent Session',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: provider.linkedTaskName != null
                                ? colorScheme.onSurface
                                : colorScheme.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          provider.linkedTaskName != null
                              ? 'Tap to change or unlink target'
                              : 'Tap to link a Day Task, Weekly Task, or Goal',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.75,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (provider.linkedTaskName != null)
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        provider.clearLinkedTask();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: colorScheme.error.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          color: colorScheme.error,
                          size: 16,
                        ),
                      ),
                    )
                  else
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 13,
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          // Futuristic Holographic Radial Dial
          HolographicDial(
            progress: provider.progress,
            formattedTime: provider.formattedTime,
            mode: provider.mode,
            isRunning: provider.isRunning,
            linkedTaskName: provider.linkedTaskName,
          ),

          const SizedBox(height: 20),

          // Preset Chips Bar
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              ...[15, 25, 45, 60].map((mins) {
                final isSelected =
                    provider.targetMinutes == mins && !provider.isRunning;
                return ChoiceChip(
                  label: Text('$mins m'),
                  selected: isSelected,
                  selectedColor: primaryColor,
                  backgroundColor: colorScheme.surfaceContainerHighest
                      .withValues(alpha: isDark ? 0.35 : 0.5),
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.black : colorScheme.onSurface,
                    fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                    fontSize: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isSelected
                          ? primaryColor
                          : colorScheme.outlineVariant.withValues(alpha: 0.25),
                    ),
                  ),
                  onSelected: provider.isRunning
                      ? null
                      : (_) => provider.setPresetMinutes(mins),
                );
              }),
              ActionChip(
                avatar: Icon(
                  Icons.tune_rounded,
                  size: 14,
                  color: colorScheme.primary,
                ),
                label: const Text('Custom'),
                backgroundColor: colorScheme.surfaceContainerHighest.withValues(
                  alpha: isDark ? 0.35 : 0.5,
                ),
                labelStyle: TextStyle(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                  ),
                ),
                onPressed: provider.isRunning ? null : _openDurationSheet,
              ),
            ],
          ),

          const SizedBox(height: 18),

          // Primary Controls
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Reset Button
              IconButton.filledTonal(
                onPressed: provider.resetTimer,
                icon: const Icon(Icons.refresh_rounded, size: 22),
                tooltip: 'Reset',
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.surfaceContainerHighest
                      .withValues(alpha: isDark ? 0.4 : 0.6),
                  foregroundColor: colorScheme.onSurface,
                  padding: const EdgeInsets.all(14),
                ),
              ),

              const SizedBox(width: 20),

              // Play / Pause Master Button
              GestureDetector(
                onTap: () {
                  if (provider.isRunning) {
                    provider.pauseTimer();
                  } else {
                    provider.startTimer();
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 150,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: provider.mode.gradient),
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: primaryColor.withValues(
                          alpha: provider.isRunning ? 0.5 : 0.3,
                        ),
                        blurRadius: provider.isRunning ? 20 : 10,
                        spreadRadius: provider.isRunning ? 2 : 0,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        provider.isRunning
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: Colors.black,
                        size: 26,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        provider.isRunning ? 'PAUSE' : 'START',
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 20),

              // Skip Sprint Button
              IconButton.filledTonal(
                onPressed: provider.skipSession,
                icon: const Icon(Icons.skip_next_rounded, size: 22),
                tooltip: 'Skip',
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.surfaceContainerHighest
                      .withValues(alpha: isDark ? 0.4 : 0.6),
                  foregroundColor: colorScheme.onSurface,
                  padding: const EdgeInsets.all(14),
                ),
              ),
            ],
          ),

          const SizedBox(height: 28),

          // Daily Discipline Statistics Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMetricColumn(
                  label: 'STREAK',
                  value: '${provider.streakDays}d',
                  icon: Icons.local_fire_department_rounded,
                  iconColor: const Color(0xFFF59E0B),
                  colorScheme: colorScheme,
                ),
                Container(
                  width: 1,
                  height: 30,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                ),
                _buildMetricColumn(
                  label: 'TODAY FOCUS',
                  value: '${provider.totalFocusMinutesToday}m',
                  icon: Icons.timer_outlined,
                  iconColor: const Color(0xFF00F2FE),
                  colorScheme: colorScheme,
                ),
                Container(
                  width: 1,
                  height: 30,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                ),
                _buildMetricColumn(
                  label: 'SPRINTS',
                  value: '${provider.completedSessionsToday}',
                  icon: Icons.check_circle_outline_rounded,
                  iconColor: const Color(0xFF10B981),
                  colorScheme: colorScheme,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildMetricColumn({
    required String label,
    required String value,
    required IconData icon,
    required Color iconColor,
    required ColorScheme colorScheme,
  }) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: iconColor),
            const SizedBox(width: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: colorScheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }
}
