// ============================================================
// FILE: lib/features/studybook/screens/tabs/study_home_tab.dart
// PURPOSE: Home dashboard with study stats, syllabus progress & quick study actions
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/subscription/services/entitlement_guard.dart';
import '../../providers/study_library_provider.dart';
import '../../widgets/study_stat_banner.dart';
import '../../widgets/subject_card.dart';
import '../subject_detail_screen.dart';
import '../../bottom_sheets/add_edit_subject_sheet.dart';

class StudyHomeTab extends StatelessWidget {
  final Function(int tabIndex) onNavigateTab;

  const StudyHomeTab({super.key, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final libraryProvider = context.watch<StudyLibraryProvider>();
    final subjects = libraryProvider.subjects;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 8)),

          // Overview Stats Banner
          SliverToBoxAdapter(
            child: StudyStatBanner(
              totalHours: libraryProvider.totalStudyHours,
              syllabusProgress: libraryProvider.overallSyllabusProgress,
              activeSubjectsCount: subjects.length,
              onLibraryTap: () => onNavigateTab(1), // Library Tab
            ),
          ),

          // Quick Study Action Buttons
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: _buildQuickActionCard(
                      context,
                      title: 'Study Library',
                      subtitle: '${subjects.length} subjects',
                      icon: Icons.menu_book_rounded,
                      color: const Color(0xFF3B82F6),
                      onTap: () => onNavigateTab(1),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildQuickActionCard(
                      context,
                      title: 'Study AI',
                      subtitle: 'Explain & summarize',
                      icon: Icons.auto_awesome_rounded,
                      color: const Color(0xFF06B6D4),
                      onTap: () => onNavigateTab(2),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // My Study Library Header
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Study Library',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  TextButton(
                    onPressed: () => onNavigateTab(1),
                    child: const Text('All Subjects'),
                  ),
                ],
              ),
            ),
          ),

          // Subjects Grid (or Empty State)
          if (subjects.isEmpty)
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.all(24),
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E293B)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.menu_book_rounded,
                      size: 48,
                      color: theme.colorScheme.primary.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No Subjects Added Yet',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Create your first course & curriculum to start tracking syllabus progress.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.black54,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add Subject'),
                      onPressed: () {
                        if (!EntitlementGuard.canCreateSubject(
                          context: context,
                          currentSubjectCount: subjects.length,
                        )) {
                          return;
                        }
                        AddEditSubjectSheet.show(context);
                      },
                    ),
                  ],
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverLayoutBuilder(
                builder: (context, constraints) {
                  final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                  final aspectRatio =
                      (constraints.crossAxisExtent < 360 || textScale > 1.2)
                      ? 0.72
                      : 0.90;
                  return SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      childAspectRatio: aspectRatio,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final subject = subjects[index];
                      return SubjectCard(
                        subject: subject,
                        onTap: () {
                          libraryProvider.selectSubject(subject);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (ctx) =>
                                  SubjectDetailScreen(subjectId: subject.id),
                            ),
                          );
                        },
                      );
                    }, childCount: subjects.take(4).length),
                  );
                },
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }

  Widget _buildQuickActionCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDark ? Colors.white60 : Colors.black54,
                      fontSize: 11,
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
