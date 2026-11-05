import 'package:flutter/material.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Modal bottom sheet providing an interactive guide to the analytics & growth modules.
class AnalyticsGuideBottomSheet extends StatelessWidget {
  const AnalyticsGuideBottomSheet({super.key});

  /// Static helper to display the Analytics Guide bottom sheet.
  static Future<void> show(BuildContext context, {bool? isDark}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) => const AnalyticsGuideBottomSheet(),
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
                title: 'Analytics & Growth Modules',
                subtitle:
                    'Overview of performance tracking and visual insight tools',
                icon: Icons.auto_awesome_rounded,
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
                        icon: Icons.leaderboard_rounded,
                        color: colorScheme.primary,
                        containerColor: colorScheme.primaryContainer,
                        title: 'Analytics & Leaderboard',
                        description:
                            'Visualizes your daily & weekly score metrics, global standings, top 100 ranking, and battle points.',
                      ),
                      _buildGuideModuleTile(
                        theme: theme,
                        icon: Icons.people_rounded,
                        color: colorScheme.secondary,
                        containerColor: colorScheme.secondaryContainer,
                        title: 'Mentor Connect',
                        description:
                            'Connect with trusted mentors or mentees to share structured progress, get feedback, and elevate skills.',
                      ),
                      _buildGuideModuleTile(
                        theme: theme,
                        icon: Icons.public_rounded,
                        color: colorScheme.tertiary,
                        containerColor: colorScheme.tertiaryContainer,
                        title: 'Solar System 3D Engine',
                        description:
                            'Interactive 3D visualization representing your time allocation, planetary consistency, and habits.',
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
