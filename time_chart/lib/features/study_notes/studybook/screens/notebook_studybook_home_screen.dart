// ============================================================
// FILE: lib/features/studybook/screens/notebook_studybook_home_screen.dart
// PURPOSE: Unified Home Screen hosting both Everyday Notebook & Academic StudyBook
// MODULE: Shared Notes & Study Engine (Matches PomodoroTimekeeper pattern)
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/analytics/analytics_sidebar.dart';
import 'package:time_chart/features/study_notes/notebook/providers/note_provider.dart';
import 'package:time_chart/features/study_notes/notebook/screens/notes_screen.dart';
import 'package:time_chart/features/study_notes/notebook/screens/note_editor_screen.dart';
import 'package:time_chart/features/study_notes/studybook/screens/studybook_main_screen.dart';
import 'package:time_chart/features/study_notes/studybook/bottom_sheets/add_edit_subject_sheet.dart';
import 'package:time_chart/features/study_notes/studybook/screens/academic_note_editor_screen.dart';

class NotebookStudybookHomeScreen extends StatefulWidget {
  final int initialIndex;

  const NotebookStudybookHomeScreen({super.key, this.initialIndex = 0});

  @override
  State<NotebookStudybookHomeScreen> createState() =>
      _NotebookStudybookHomeScreenState();
}

class _NotebookStudybookHomeScreenState
    extends State<NotebookStudybookHomeScreen>
    with SingleTickerProviderStateMixin {
  late PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onTabTapped(int index) {
    if (_currentIndex == index) return;
    HapticFeedback.selectionClick();
    setState(() => _currentIndex = index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final noteProvider = context.watch<NoteProvider>();
    final isGrid = noteProvider.isGridView;

    return SafeArea(
      top: false,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          foregroundColor: colorScheme.onSurface,
          elevation: 0,
          centerTitle: true,
          leading: Builder(
            builder: (ctx) {
              return IconButton(
                icon: const Icon(
                  Icons.menu_rounded,
                  color: Colors.blueAccent,
                  size: 24,
                ),
                tooltip: 'Sidebar',
                onPressed: () {
                  if (Get.isRegistered<DashboardSidebarController>()) {
                    DashboardSidebarController.to.toggleSidebar();
                  } else {
                    Scaffold.maybeOf(ctx)?.openDrawer();
                  }
                },
              );
            },
          ),
          titleSpacing: 0,
          // Dynamic Title adapting as per active module
          title: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Row(
              key: ValueKey('title_$_currentIndex'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _currentIndex == 0
                      ? Icons.note_alt_rounded
                      : Icons.school_rounded,
                  size: 20,
                  color: _currentIndex == 0
                      ? colorScheme.primary
                      : colorScheme.secondary,
                ),
                const SizedBox(width: 8),
                Text(
                  _currentIndex == 0 ? 'Everyday Notes' : 'Academic StudyBook',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    letterSpacing: -0.3,
                    color: colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          // Dynamic Actions adapting as per active module
          actions: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Row(
                key: ValueKey('actions_$_currentIndex'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_currentIndex == 0) ...[
                    // Toggle Grid / List
                    IconButton(
                      icon: Icon(
                        isGrid
                            ? Icons.view_agenda_outlined
                            : Icons.grid_view_rounded,
                        size: 20,
                      ),
                      tooltip: isGrid ? 'List View' : 'Grid View',
                      style: IconButton.styleFrom(
                        backgroundColor: colorScheme.primary.withValues(
                          alpha: 0.1,
                        ),
                        foregroundColor: colorScheme.primary,
                      ),
                      onPressed: noteProvider.toggleViewMode,
                    ),
                  ] else ...[
                    // Quick Creation Menu for StudyBook
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.add_rounded, size: 22),
                      tooltip: 'Create Academic Item',
                      style: IconButton.styleFrom(
                        backgroundColor: colorScheme.primary.withValues(
                          alpha: 0.1,
                        ),
                        foregroundColor: colorScheme.primary,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      onSelected: (val) {
                        if (val == 'canvas_note') {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AcademicNoteEditorScreen(),
                            ),
                          );
                        }
                        if (val == 'standard_note') {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const NoteEditorScreen(isStudyBook: true),
                            ),
                          );
                        }
                        if (val == 'subject') AddEditSubjectSheet.show(context);
                      },
                      itemBuilder: (ctx) => [
                        PopupMenuItem(
                          value: 'canvas_note',
                          child: Row(
                            children: [
                              Icon(
                                Icons.palette_rounded,
                                color: colorScheme.secondary,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              const Text('Academic Canvas (Notability Style)'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'standard_note',
                          child: Row(
                            children: [
                              Icon(
                                Icons.note_alt_rounded,
                                color: colorScheme.primary,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              const Text('Standard Note (Curriculum Linked)'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'subject',
                          child: Row(
                            children: [
                              Icon(
                                Icons.school_rounded,
                                color: colorScheme.tertiary,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              const Text('New Subject'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ],
          // Segmented Capsule Control
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6, left: 16, right: 16),
              child: Container(
                height: 42,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: isDark
                      ? colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.45,
                        )
                      : colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.7,
                        ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: colorScheme.outline.withValues(alpha: 0.12),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildSegmentItem(
                        index: 0,
                        icon: Icons.note_alt_rounded,
                        label: 'Notebook',
                        activeColor: colorScheme.primary,
                        colorScheme: colorScheme,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _buildSegmentItem(
                        index: 1,
                        icon: Icons.school_rounded,
                        label: 'StudyBook',
                        activeColor: colorScheme.secondary,
                        colorScheme: colorScheme,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        body: PageView(
          controller: _pageController,
          physics: const BouncingScrollPhysics(),
          onPageChanged: (index) {
            HapticFeedback.selectionClick();
            setState(() => _currentIndex = index);
          },
          children: const [
            NotesScreen(isEmbedded: true),
            StudyBookMainScreen(isEmbedded: true),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentItem({
    required int index,
    required IconData icon,
    required String label,
    required Color activeColor,
    required ColorScheme colorScheme,
    required bool isDark,
  }) {
    final isSelected = _currentIndex == index;

    return GestureDetector(
      onTap: () => _onTabTapped(index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark
                    ? colorScheme.surface
                    : colorScheme.surfaceContainerLowest)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? activeColor
                  : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? colorScheme.onSurface
                    : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
