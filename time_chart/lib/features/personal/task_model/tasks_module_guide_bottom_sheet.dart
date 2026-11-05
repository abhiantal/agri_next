import 'package:flutter/material.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Modal bottom sheet providing an interactive guide to the personal & task modules.
class TasksModuleGuideBottomSheet extends StatelessWidget {
  const TasksModuleGuideBottomSheet({super.key});

  /// Static helper to display the Tasks Module Guide bottom sheet.
  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => const TasksModuleGuideBottomSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Material(
        color: colorScheme.surface,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StandardBottomSheetHeader(
                title: 'Personal & Task Modules',
                subtitle: 'Overview of your personal productivity features',
                icon: Icons.task_alt_rounded,
                showDragHandle: true,
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildGuideModuleTile(
                        theme: theme,
                        icon: Icons.today_rounded,
                        color: colorScheme.primary,
                        containerColor: colorScheme.primaryContainer,
                        title: "Today's Focus",
                        description:
                            'Dynamic daily task manager with priority tags, real-time status updates, reminders, and progress completion.',
                      ),
                      _buildGuideModuleTile(
                        theme: theme,
                        icon: Icons.calendar_view_week_rounded,
                        color: colorScheme.secondary,
                        containerColor: colorScheme.secondaryContainer,
                        title: 'Weekly Planner',
                        description:
                            '7-day high-level agenda view to distribute workload evenly and maintain consistent habit streaks.',
                      ),
                      _buildGuideModuleTile(
                        theme: theme,
                        icon: Icons.flag_rounded,
                        color: colorScheme.tertiary,
                        containerColor: colorScheme.tertiaryContainer,
                        title: 'Vision Board & Long Goals',
                        description:
                            'Milestone-driven roadmap for quarterly and yearly goals with quantifiable step-by-step targets.',
                      ),
                      _buildGuideModuleTile(
                        theme: theme,
                        icon: Icons.auto_stories_rounded,
                        color: colorScheme.primary,
                        containerColor: colorScheme.primaryContainer,
                        title: 'Reflective Diary & AI Insights',
                        description:
                            'Private journal with AI-assisted sentiment analysis, auto-tagging, advice suggestions, and memory tracking.',
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(context),
                          style: FilledButton.styleFrom(
                            backgroundColor: colorScheme.primary,
                            foregroundColor: colorScheme.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Got It',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGuideModuleTile({
    required ThemeData theme,
    required IconData icon,
    required Color color,
    required Color containerColor,
    required String title,
    required String description,
  }) {
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: containerColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
