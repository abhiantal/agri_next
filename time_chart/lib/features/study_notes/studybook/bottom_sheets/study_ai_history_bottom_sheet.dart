// ============================================================
// FILE: lib/features/study_notes/studybook/bottom_sheets/study_ai_history_bottom_sheet.dart
// PURPOSE: Executive Local AI History Viewer for StudyBook (AI Tutor, Exam Prep, Master Notes)
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';
import 'package:time_chart/ai_services/features/studybook/study_ai_history_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class SelectedAiHistoryResult {
  final StudyAiHistoryEntry entry;
  final String userPrompt;
  final String aiResponse;

  const SelectedAiHistoryResult({
    required this.entry,
    required this.userPrompt,
    required this.aiResponse,
  });
}

class StudyAiHistoryBottomSheet extends StatefulWidget {
  final String initialFilter; // 'all', 'tutor', 'exam'

  const StudyAiHistoryBottomSheet({super.key, this.initialFilter = 'all'});

  static Future<SelectedAiHistoryResult?> show(
    BuildContext context, {
    String initialFilter = 'all',
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<SelectedAiHistoryResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) =>
          StudyAiHistoryBottomSheet(initialFilter: initialFilter),
    );
  }

  @override
  State<StudyAiHistoryBottomSheet> createState() =>
      _StudyAiHistoryBottomSheetState();
}

class _StudyAiHistoryBottomSheetState extends State<StudyAiHistoryBottomSheet> {
  final StudyAiHistoryService _historyService = StudyAiHistoryService();
  final TextEditingController _searchController = TextEditingController();

  late String _activeFilter;
  String _searchQuery = '';
  late Future<List<StudyAiHistoryEntry>> _historyFuture;

  @override
  void initState() {
    super.initState();
    _activeFilter = widget.initialFilter;
    _refreshHistory();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshHistory() {
    setState(() {
      _historyFuture = _historyService.getAllHistory(
        filter: _activeFilter,
        searchQuery: _searchQuery,
      );
    });
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return DateFormat('h:mm a').format(date);
    if (diff.inDays < 7) return DateFormat('EEE, h:mm a').format(date);
    return DateFormat('MMM d, yyyy').format(date);
  }

  void _confirmDeleteEntry(StudyAiHistoryEntry entry) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog(
      context: context,
      builder: (dlg) => AlertDialog(
        backgroundColor: colorScheme.surface,
        title: Text(
          'Delete Entry?',
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'Remove "${entry.title}" from your device SQLite history?',
          style: TextStyle(color: colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg),
            child: Text(
              'Cancel',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () async {
              Navigator.pop(dlg);
              await _historyService.deleteSession(entry.session.id);
              if (!mounted) return;
              _refreshHistory();
              AppSnackbar.info(
                title: 'Entry Deleted',
                message: 'Removed from local database',
              );
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmClearAll() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog(
      context: context,
      builder: (dlg) => AlertDialog(
        backgroundColor: colorScheme.surface,
        title: Text(
          'Clear All AI History?',
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'This will permanently delete all AI study sessions, quizzes, and notes stored on your device.',
          style: TextStyle(color: colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg),
            child: Text(
              'Cancel',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () async {
              Navigator.pop(dlg);
              await _historyService.clearAllHistory();
              if (!mounted) return;
              _refreshHistory();
              AppSnackbar.info(
                title: 'History Cleared',
                message: 'All local AI sessions removed',
              );
            },
            child: const Text(
              'Clear All',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleSelectEntry(StudyAiHistoryEntry entry) async {
    HapticFeedback.selectionClick();
    final messages = await _historyService.getSessionMessages(entry.session.id);

    String userPrompt = '';
    String aiResponse = '';

    for (final m in messages) {
      if (m.isUser && userPrompt.isEmpty) {
        userPrompt = m.text;
      } else if (!m.isUser && aiResponse.isEmpty) {
        aiResponse = m.text;
      }
    }

    if (mounted) {
      Navigator.pop(
        context,
        SelectedAiHistoryResult(
          entry: entry,
          userPrompt: userPrompt.isNotEmpty ? userPrompt : entry.title,
          aiResponse: aiResponse.isNotEmpty ? aiResponse : entry.preview,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    // EXECUTIVE HEADER
                    StandardBottomSheetHeader(
                      title: 'Local AI History',
                      subtitle:
                          'Persistent SQLite on-device logs & study sessions',
                      icon: Icons.history_rounded,
                      showDragHandle: true,
                    ),

                    // SEARCH BOX
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Container(
                        height: 42,
                        decoration: BoxDecoration(
                          color: isDark
                              ? colorScheme.surfaceContainerHighest.withValues(
                                  alpha: 0.5,
                                )
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: colorScheme.outline.withValues(alpha: 0.12),
                          ),
                        ),
                        child: TextField(
                          controller: _searchController,
                          onChanged: (val) {
                            setState(() => _searchQuery = val.trim());
                            _refreshHistory();
                          },
                          decoration: InputDecoration(
                            hintText: 'Search queries, topics or answers...',
                            hintStyle: TextStyle(
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.6,
                              ),
                              fontSize: 13,
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 18,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            suffixIcon: _searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 16),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                      _refreshHistory();
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 10,
                            ),
                          ),
                          style: TextStyle(
                            color: colorScheme.onSurface,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),

                    // CATEGORY FILTER CAPSULES
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: Row(
                          children: [
                            _buildFilterChip(
                              'all',
                              'All AI History',
                              Icons.dashboard_rounded,
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'tutor',
                              '💡 AI Tutor (Explains & Summaries)',
                              Icons.auto_awesome_rounded,
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'exam',
                              '🎯 Exam Prep (Quizzes & Notes)',
                              Icons.quiz_rounded,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),

                    // HISTORY SESSIONS LIST
                    Expanded(
                      child: FutureBuilder<List<StudyAiHistoryEntry>>(
                        future: _historyFuture,
                        builder: (ctx, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.primary,
                              ),
                            );
                          }

                          if (snapshot.hasError) {
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    size: 40,
                                    color: colorScheme.error,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Unable to load AI history',
                                    style: TextStyle(
                                      color: colorScheme.onSurfaceVariant,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }

                          final entries = snapshot.data ?? [];

                          if (entries.isEmpty) {
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _searchQuery.isNotEmpty
                                        ? Icons.search_off_rounded
                                        : Icons.history_toggle_off_rounded,
                                    size: 48,
                                    color: colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.35),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _searchQuery.isNotEmpty
                                        ? 'No records matching "$_searchQuery"'
                                        : 'No local AI study history found',
                                    style: TextStyle(
                                      color: colorScheme.onSurfaceVariant,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Generated explanations, tests and notes will appear here',
                                    style: TextStyle(
                                      color: colorScheme.onSurfaceVariant
                                          .withValues(alpha: 0.7),
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }

                          return ListView.builder(
                            controller: scrollController,
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            itemCount: entries.length,
                            itemBuilder: (context, index) {
                              final entry = entries[index];
                              return _buildHistoryCard(
                                entry,
                                theme,
                                colorScheme,
                                isDark,
                              );
                            },
                          );
                        },
                      ),
                    ),

                    // BOTTOM ACTION BAR (CLEAR ALL)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? colorScheme.surface
                            : const Color(0xFFF8FAFC),
                        border: Border(
                          top: BorderSide(
                            color: colorScheme.outline.withValues(alpha: 0.1),
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'Local SQLite Storage Active',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.75,
                                ),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _confirmClearAll,
                            icon: const Icon(
                              Icons.delete_sweep_rounded,
                              size: 16,
                              color: Colors.redAccent,
                            ),
                            label: const Text(
                              'Clear All History',
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // CARD RENDERER
  // ============================================================
  Widget _buildHistoryCard(
    StudyAiHistoryEntry entry,
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final catColor = _getCategoryColor(entry.category);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.3)
            : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.1),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        onTap: () => _handleSelectEntry(entry),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // TOP ROW: BADGE + DATE + ACTIONS
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: catColor.withValues(alpha: 0.3),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            entry.categoryCode,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: catColor,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _formatDate(entry.timestamp),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.7,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Copy Output',
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        visualDensity: VisualDensity.compact,
                        onPressed: () async {
                          final msgs = await _historyService.getSessionMessages(
                            entry.session.id,
                          );
                          final aiMsg = msgs.firstWhere(
                            (AiChatMessage m) => !m.isUser,
                            orElse: () => AiChatMessage(
                              id: '',
                              text: entry.preview,
                              isUser: false,
                              timestamp: DateTime.now(),
                            ),
                          );
                          await Clipboard.setData(
                            ClipboardData(text: aiMsg.text),
                          );
                          if (!mounted) return;
                          AppSnackbar.success('Copied to clipboard!');
                        },
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.close_rounded, size: 16),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _confirmDeleteEntry(entry),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // TITLE
              Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 4),

              // PREVIEW SNIPPET
              Text(
                entry.preview.isNotEmpty
                    ? entry.preview.replaceAll('\n', ' ')
                    : 'No preview available',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.4,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 8),

              // TAP TO RESTORE PILL
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'Tap to view / restore into screen',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: catColor,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.arrow_forward_rounded, size: 12, color: catColor),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // HELPERS
  // ============================================================
  Widget _buildFilterChip(String key, String label, IconData icon) {
    final isSelected = _activeFilter == key;
    final colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _activeFilter = key);
        _refreshHistory();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF6366F1)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF6366F1)
                : colorScheme.outline.withValues(alpha: 0.1),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? Colors.white : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getCategoryColor(StudyAiCategory category) {
    switch (category) {
      case StudyAiCategory.explain:
        return const Color(0xFF6366F1); // Indigo
      case StudyAiCategory.summary:
        return const Color(0xFF0284C7); // Sky
      case StudyAiCategory.recall:
        return const Color(0xFF10B981); // Emerald
      case StudyAiCategory.examPractice:
        return const Color(0xFFF59E0B); // Amber
      case StudyAiCategory.masterNotes:
        return const Color(0xFF8B5CF6); // Purple
      case StudyAiCategory.generalChat:
        return const Color(0xFF64748B); // Slate
    }
  }
}
