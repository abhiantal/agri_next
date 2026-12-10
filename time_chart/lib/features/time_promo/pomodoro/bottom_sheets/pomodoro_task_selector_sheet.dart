// ============================================================
// FILE: lib/features/pomodoro/bottom_sheets/pomodoro_task_selector_sheet.dart
// PURPOSE: Task selector sheet modeled after lib/features/notes/bottom_sheet
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import 'package:time_chart/features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import 'package:time_chart/features/personal/task_model/week_task/providers/week_task_provider.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../providers/pomodoro_provider.dart';

class PomodoroTaskSelectorSheet extends StatefulWidget {
  const PomodoroTaskSelectorSheet({super.key});

  static Future<void> show(BuildContext context) {
    PomodoroProvider pomodoro;
    try {
      pomodoro = Provider.of<PomodoroProvider>(context, listen: false);
    } catch (_) {
      pomodoro = PomodoroProvider();
    }
    DayTaskProvider? dayTaskProvider;
    WeekTaskProvider? weekTaskProvider;
    LongGoalsProvider? goalsProvider;
    try {
      dayTaskProvider = Provider.of<DayTaskProvider>(context, listen: false);
    } catch (_) {}
    try {
      weekTaskProvider = Provider.of<WeekTaskProvider>(context, listen: false);
    } catch (_) {}
    try {
      goalsProvider = Provider.of<LongGoalsProvider>(context, listen: false);
    } catch (_) {}

    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => MultiProvider(
        providers: [
          ChangeNotifierProvider<PomodoroProvider>.value(value: pomodoro),
          if (dayTaskProvider != null)
            ChangeNotifierProvider<DayTaskProvider>.value(
              value: dayTaskProvider,
            ),
          if (weekTaskProvider != null)
            ChangeNotifierProvider<WeekTaskProvider>.value(
              value: weekTaskProvider,
            ),
          if (goalsProvider != null)
            ChangeNotifierProvider<LongGoalsProvider>.value(
              value: goalsProvider,
            ),
        ],
        child: const PomodoroTaskSelectorSheet(),
      ),
    );
  }

  @override
  State<PomodoroTaskSelectorSheet> createState() =>
      _PomodoroTaskSelectorSheetState();
}

class _PomodoroTaskSelectorSheetState extends State<PomodoroTaskSelectorSheet> {
  int _selectedFilter = 0; // 0: All, 1: Day Tasks, 2: Weekly Tasks, 3: Goals
  String? _initialTaskId;
  String? _initialTaskName;
  String? _initialTaskType;

  @override
  void initState() {
    super.initState();
    final pomodoro = context.read<PomodoroProvider>();
    _initialTaskId = pomodoro.linkedTaskId;
    _initialTaskName = pomodoro.linkedTaskName;
    _initialTaskType = pomodoro.linkedTaskType;
  }

  void _cancelAndRestore(PomodoroProvider pomodoro) {
    if (_initialTaskId != null && _initialTaskName != null) {
      pomodoro.setLinkedTask(
        _initialTaskId!,
        _initialTaskName!,
        taskType: _initialTaskType ?? 'Day Task',
      );
    } else {
      pomodoro.clearLinkedTask();
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.68,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: theme.colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Drag Handle
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Link Focus Target',
                    subtitle: 'Select a Day Task, Weekly Task, or Goal',
                    icon: Icons.link_rounded,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Filter Chips Capsule
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        _buildFilterButton('All', 0),
                        _buildFilterButton('Day Tasks', 1),
                        _buildFilterButton('Weekly', 2),
                        _buildFilterButton('Goals', 3),
                      ],
                    ),
                  ),

                  // Task List
                  Expanded(
                    child: Consumer<PomodoroProvider>(
                      builder: (context, pomodoro, _) {
                        DayTaskProvider? dayTaskProvider;
                        WeekTaskProvider? weekTaskProvider;
                        LongGoalsProvider? goalsProvider;
                        try {
                          dayTaskProvider = context.watch<DayTaskProvider>();
                        } catch (_) {}
                        try {
                          weekTaskProvider = context.watch<WeekTaskProvider>();
                        } catch (_) {}
                        try {
                          goalsProvider = context.watch<LongGoalsProvider>();
                        } catch (_) {}

                        final todayTasks = dayTaskProvider?.todayTasks ?? [];
                        final weeklyTasks = weekTaskProvider?.tasks ?? [];
                        final goals = goalsProvider?.activeGoals ?? [];

                        return ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          children: [
                            // Independent Free Flow Focus Option
                            _buildTile(
                              context: context,
                              icon: Icons.all_inclusive_rounded,
                              iconColor: colorScheme.primary,
                              title: 'Free Flow Focus',
                              subtitle:
                                  'Work independently without linking any task',
                              tag: 'INDEPENDENT',
                              isSelected: pomodoro.linkedTaskId == null,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                pomodoro.clearLinkedTask();
                                Navigator.pop(context);
                              },
                            ),
                            const SizedBox(height: 8),

                            // Day Tasks
                            if (_selectedFilter == 0 ||
                                _selectedFilter == 1) ...[
                              if (todayTasks.isNotEmpty) ...[
                                ...todayTasks.map((task) {
                                  final isSelected =
                                      pomodoro.linkedTaskId == task.id;
                                  final timeStr =
                                      '${task.timeline.startingTime.hour.toString().padLeft(2, '0')}:${task.timeline.startingTime.minute.toString().padLeft(2, '0')} - ${task.timeline.endingTime.hour.toString().padLeft(2, '0')}:${task.timeline.endingTime.minute.toString().padLeft(2, '0')}';

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: _buildTile(
                                      context: context,
                                      icon: Icons.today_rounded,
                                      iconColor:
                                          theme.brightness == Brightness.dark
                                          ? const Color(0xFF00F2FE)
                                          : colorScheme.primary,
                                      title: task.aboutTask.taskName,
                                      subtitle: 'Scheduled: $timeStr',
                                      tag: 'DAY TASK',
                                      isSelected: isSelected,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        pomodoro.setLinkedTask(
                                          task.id,
                                          task.aboutTask.taskName,
                                          taskType: 'Day Task',
                                        );
                                        Navigator.pop(context);
                                      },
                                    ),
                                  );
                                }),
                              ] else if (_selectedFilter == 1) ...[
                                _buildEmptyNotice(
                                  'No scheduled day tasks for today.',
                                ),
                              ],
                            ],

                            // Weekly Tasks
                            if (_selectedFilter == 0 ||
                                _selectedFilter == 2) ...[
                              if (weeklyTasks.isNotEmpty) ...[
                                ...weeklyTasks.asMap().entries.map((entry) {
                                  final index = entry.key;
                                  final task = entry.value;
                                  final taskId = task.id ?? 'week_$index';
                                  final taskName =
                                      task.aboutTask?.taskName ?? 'Weekly Task';
                                  final start =
                                      task.timeline?.startDate ?? 'Start';
                                  final end = task.timeline?.endDate ?? 'End';
                                  final isSelected =
                                      pomodoro.linkedTaskId == taskId;

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: _buildTile(
                                      context: context,
                                      icon: Icons.view_week_rounded,
                                      iconColor: const Color(0xFF8B5CF6),
                                      title: taskName,
                                      subtitle: 'Timeline: $start to $end',
                                      tag: 'WEEKLY',
                                      isSelected: isSelected,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        pomodoro.setLinkedTask(
                                          taskId,
                                          taskName,
                                          taskType: 'Weekly Task',
                                        );
                                        Navigator.pop(context);
                                      },
                                    ),
                                  );
                                }),
                              ] else if (_selectedFilter == 2) ...[
                                _buildEmptyNotice('No weekly tasks found.'),
                              ],
                            ],

                            // Goals
                            if (_selectedFilter == 0 ||
                                _selectedFilter == 3) ...[
                              if (goals.isNotEmpty) ...[
                                ...goals.asMap().entries.map((entry) {
                                  final index = entry.key;
                                  final goal = entry.value;
                                  final goalId = goal.id ?? 'goal_$index';
                                  final goalTitle =
                                      goal.title ?? 'Long-Term Goal';
                                  final category =
                                      goal.categoryType ?? 'Milestone';
                                  final deadline =
                                      goal.timeline?.endDate ?? 'Ongoing';
                                  final isSelected =
                                      pomodoro.linkedTaskId == goalId;

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: _buildTile(
                                      context: context,
                                      icon: Icons.flag_rounded,
                                      iconColor: const Color(0xFF10B981),
                                      title: goalTitle,
                                      subtitle:
                                          'Category: $category • Target: $deadline',
                                      tag: 'GOAL',
                                      isSelected: isSelected,
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        pomodoro.setLinkedTask(
                                          goalId,
                                          goalTitle,
                                          taskType: 'Goal',
                                        );
                                        Navigator.pop(context);
                                      },
                                    ),
                                  );
                                }),
                              ] else if (_selectedFilter == 3) ...[
                                _buildEmptyNotice('No active goals found.'),
                              ],
                            ],
                          ],
                        );
                      },
                    ),
                  ),

                  Divider(
                    height: 1,
                    color: colorScheme.outline.withValues(alpha: 0.15),
                  ),

                  // Actions Footer (Cancel & Save Selection)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _cancelAndRestore(
                              context.read<PomodoroProvider>(),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colorScheme.primary,
                              foregroundColor: colorScheme.onPrimary,
                            ),
                            onPressed: () {
                              HapticFeedback.mediumImpact();
                              final pomodoro = context.read<PomodoroProvider>();
                              if (pomodoro.linkedTaskName != null) {
                                AppSnackbar.success(
                                  'Focus target linked',
                                  description: pomodoro.linkedTaskName,
                                );
                              }
                              Navigator.pop(context);
                            },
                            child: const Text(
                              'Save Selection',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterButton(String label, int index) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isSelected = _selectedFilter == index;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _selectedFilter = index);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? colorScheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? colorScheme.onPrimary
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    String? tag,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surfaceContainer : colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.outlineVariant.withValues(alpha: 0.25),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (tag != null)
                          Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: iconColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              tag,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: iconColor,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_circle_rounded,
                  color: colorScheme.primary,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyNotice(String message) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Text(
          message,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
