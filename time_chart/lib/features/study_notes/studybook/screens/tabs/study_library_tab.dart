// ============================================================
// FILE: lib/features/studybook/screens/tabs/study_library_tab.dart
// PURPOSE: Full study library browser with Course filter chips, search & Subject management
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/study_library_provider.dart';
import '../../widgets/subject_card.dart';
import '../../bottom_sheets/add_edit_subject_sheet.dart';
import '../subject_detail_screen.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class StudyLibraryTab extends StatelessWidget {
  const StudyLibraryTab({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final libraryProvider = context.watch<StudyLibraryProvider>();

    final courses = libraryProvider.availableCourses;
    final subjects = libraryProvider.filteredSubjects;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: libraryProvider.setSearchQuery,
              decoration: InputDecoration(
                hintText: 'Search subjects, course codes...',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: isDark
                    ? const Color(0xFF1E293B)
                    : const Color(0xFFF1F5F9),
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 0,
                  horizontal: 16,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          // Course Filter Chips
          if (courses.length > 1)
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: courses.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final course = courses[index];
                  final isSelected = libraryProvider.selectedCourse == course;
                  return ChoiceChip(
                    label: Text(course),
                    selected: isSelected,
                    onSelected: (val) {
                      if (val) libraryProvider.setCourseFilter(course);
                    },
                  );
                },
              ),
            ),

          const SizedBox(height: 8),

          // Subjects Grid
          Expanded(
            child: subjects.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            size: 56,
                            color: Colors.grey.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No Subjects Found',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Try adjusting your search or add a new subject.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final textScale = MediaQuery.textScalerOf(
                        context,
                      ).scale(1.0);
                      final aspectRatio =
                          (constraints.maxWidth < 360 || textScale > 1.2)
                          ? 0.72
                          : 0.90;
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          childAspectRatio: aspectRatio,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        itemCount: subjects.length,
                        itemBuilder: (context, index) {
                          final subject = subjects[index];
                          return SubjectCard(
                            subject: subject,
                            onTap: () {
                              libraryProvider.selectSubject(subject);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (ctx) => SubjectDetailScreen(
                                    subjectId: subject.id,
                                  ),
                                ),
                              );
                            },
                            onMoreTap: () =>
                                _showSubjectOptions(context, subject),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _showSubjectOptions(BuildContext context, dynamic subject) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StandardBottomSheetHeader(
              title: subject.name,
              subtitle: 'Subject Options',
              icon: Icons.school_rounded,
            ),
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: const Text('Edit Subject'),
              onTap: () {
                Navigator.pop(ctx);
                AddEditSubjectSheet.show(context, subject: subject);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.red,
              ),
              title: const Text(
                'Delete Subject',
                style: TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _confirmDelete(context, subject.id, subject.name);
              },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context, String id, String name) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Subject?'),
        content: Text(
          'Are you sure you want to delete "$name" and its entire syllabus tree?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              context.read<StudyLibraryProvider>().deleteSubject(id);
              Navigator.pop(ctx);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
