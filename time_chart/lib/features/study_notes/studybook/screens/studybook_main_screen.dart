// ============================================================
// FILE: lib/features/studybook/screens/studybook_main_screen.dart
// PURPOSE: Main StudyBook Navigation shell with sleek Top Sub-Navigation Capsule Bar
// MODULE: StudyBook Academic Learning System (No double navbar or duplicate appbar)
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'tabs/study_home_tab.dart';
import 'tabs/study_library_tab.dart';
import 'tabs/study_ai_tab.dart';
import 'tabs/study_exam_practice_tab.dart';

class StudyBookMainScreen extends StatefulWidget {
  final int initialTabIndex;
  final bool isEmbedded;

  const StudyBookMainScreen({
    super.key,
    this.initialTabIndex = 0,
    this.isEmbedded = false,
  });

  @override
  State<StudyBookMainScreen> createState() => _StudyBookMainScreenState();
}

class _StudyBookMainScreenState extends State<StudyBookMainScreen> {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTabIndex;
  }

  void _onTabSelected(int index) {
    if (_currentIndex == index) return;
    HapticFeedback.selectionClick();
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final tabs = [
      StudyHomeTab(onNavigateTab: _onTabSelected),
      const StudyLibraryTab(),
      const StudyAiTab(),
      const StudyExamPracticeTab(),
    ];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Column(
        children: [
          // Sleek Horizontal Category Navigation Rail
          _buildSubNavCapsuleBar(
            theme: theme,
            colorScheme: colorScheme,
            isDark: isDark,
          ),

          // Main Tab Canvas
          Expanded(
            child: IndexedStack(index: _currentIndex, children: tabs),
          ),
        ],
      ),
    );
  }

  Widget _buildSubNavCapsuleBar({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required bool isDark,
  }) {
    final navItems = [
      _NavItem(
        index: 0,
        title: 'Overview',
        icon: Icons.dashboard_rounded,
        activeColor: const Color(0xFF667EEA),
      ),
      _NavItem(
        index: 1,
        title: 'Library',
        icon: Icons.menu_book_rounded,
        activeColor: const Color(0xFF3B82F6),
      ),
      _NavItem(
        index: 2,
        title: 'AI Tutor',
        icon: Icons.auto_awesome_rounded,
        activeColor: const Color(0xFF8B5CF6),
      ),
      _NavItem(
        index: 3,
        title: 'Exam Prep',
        icon: Icons.quiz_rounded,
        activeColor: const Color(0xFFF59E0B),
      ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surface.withValues(alpha: 0.8)
            : colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: navItems.map((item) {
            final isSelected = _currentIndex == item.index;

            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onTap: () => _onTabSelected(item.index),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeInOut,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? item.activeColor.withValues(
                            alpha: isDark ? 0.22 : 0.12,
                          )
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected
                          ? item.activeColor.withValues(alpha: 0.6)
                          : Colors.transparent,
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        item.icon,
                        size: 16,
                        color: isSelected
                            ? item.activeColor
                            : colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.65,
                              ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        item.title,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: isSelected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: isSelected
                              ? item.activeColor
                              : colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.75,
                                ),
                        ),
                      ),
                    ],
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

class _NavItem {
  final int index;
  final String title;
  final IconData icon;
  final Color activeColor;

  _NavItem({
    required this.index,
    required this.title,
    required this.icon,
    required this.activeColor,
  });
}
