// ============================================================
// FILE: lib/features/study_notes/studybook/bottom_sheets/study_note_picker_bottom_sheet.dart
// PURPOSE: Executive Study Note Picker for Task/Goal/Diary Feedback
// MODULE: StudyBook Academic Ecosystem & Feedback Pipeline
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/repositories/note_repository.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_note_pdf_service.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class StudyNotePickerBottomSheet extends StatefulWidget {
  final List<String> alreadySelectedNoteIds;

  const StudyNotePickerBottomSheet({
    super.key,
    this.alreadySelectedNoteIds = const [],
  });

  static Future<NoteModel?> show(
    BuildContext context, {
    List<String> alreadySelectedNoteIds = const [],
  }) {
    return showModalBottomSheet<NoteModel?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StudyNotePickerBottomSheet(
        alreadySelectedNoteIds: alreadySelectedNoteIds,
      ),
    );
  }

  @override
  State<StudyNotePickerBottomSheet> createState() =>
      _StudyNotePickerBottomSheetState();
}

class _StudyNotePickerBottomSheetState
    extends State<StudyNotePickerBottomSheet> {
  final _searchController = TextEditingController();
  final _repo = NoteRepository();

  List<NoteModel> _allNotes = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String? _selectedCategory = 'All';
  String? _processingNoteId;

  @override
  void initState() {
    super.initState();
    _loadNotes();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadNotes() async {
    try {
      final userId = _repo.currentUserId;
      final notes = await _repo.getNotes(userId);
      if (mounted) {
        setState(() {
          _allNotes = notes;
          _isLoading = false;
        });
      }
    } catch (e) {
      logE('Error loading notes for picker: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<NoteModel> get _filteredNotes {
    return _allNotes.where((note) {
      if (widget.alreadySelectedNoteIds.contains(note.id)) {
        return false;
      }

      final matchesQuery =
          _searchQuery.isEmpty ||
          note.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          note.chapterTitle.toLowerCase().contains(
            _searchQuery.toLowerCase(),
          ) ||
          note.topicTitle.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          note.content.toLowerCase().contains(_searchQuery.toLowerCase());

      final matchesCat =
          _selectedCategory == 'All' ||
          (_selectedCategory == 'Academic' && note.noteType == 'academic') ||
          (_selectedCategory == 'Canvas' && note.noteType == 'canvas') ||
          (_selectedCategory == 'General' && note.noteType == 'general');

      return matchesQuery && matchesCat;
    }).toList();
  }

  Future<void> _selectNote(NoteModel note) async {
    HapticFeedback.mediumImpact();
    setState(() => _processingNoteId = note.id);

    try {
      // 1. Ensure local A4 PDF is generated and cached
      final localPdf = await StudyNotePdfService.ensureLocalPdf(note: note);

      // 2. Ensure canonical documentUrl is registered
      String canonicalPath = note.documentUrl ?? '';
      if (canonicalPath.isEmpty) {
        canonicalPath =
            await StudyNotePdfService.compileAndUploadPdf(note: note) ?? '';
      }

      // 3. Prime local cache in UniversalMediaService for zero-lag instant rendering
      if (localPdf != null && canonicalPath.isNotEmpty) {
        UniversalMediaService().primeLocalCache(canonicalPath, localPdf.path);
      }

      final completeModel = note.copyWith(documentUrl: canonicalPath);

      if (mounted) {
        Navigator.of(context).pop(completeModel);
      }
    } catch (e) {
      logE('Failed to finalize note for feedback attachment: $e');
      if (mounted) {
        Navigator.of(context).pop(note);
      }
    } finally {
      if (mounted) setState(() => _processingNoteId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const accentColor = Color(0xFF6366F1); // Executive Academic Indigo

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.82,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 30,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        children: [
          StandardBottomSheetHeader(
            title: 'Attach Study Note',
            subtitle: 'Link A4 PDF notes as proof of learning',
            icon: Icons.menu_book_rounded,
            iconColor: accentColor,
            iconBackgroundColor: accentColor.withValues(alpha: 0.12),
            showCloseButton: true,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: CustomTextField(
              controller: _searchController,
              label: 'Search Notes',
              hint: 'Search by title, subject, or content...',
              prefixIcon: Icons.search_rounded,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
            ),
          ),
          // Category Selector Pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: Row(
              children: ['All', 'Academic', 'Canvas', 'General'].map((cat) {
                final isSelected = _selectedCategory == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(cat),
                    selected: isSelected,
                    onSelected: (_) => setState(() => _selectedCategory = cat),
                    selectedColor: accentColor.withValues(alpha: 0.18),
                    checkmarkColor: accentColor,
                    labelStyle: TextStyle(
                      color: isSelected
                          ? accentColor
                          : colorScheme.onSurface.withValues(alpha: 0.7),
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                      fontSize: 12,
                    ),
                    side: BorderSide(
                      color: isSelected
                          ? accentColor
                          : colorScheme.outline.withValues(alpha: 0.2),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(height: 16),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: FuturisticLoadingIndicator(color: accentColor),
                  )
                : _filteredNotes.isEmpty
                ? _buildEmptyState(theme, colorScheme)
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                    itemCount: _filteredNotes.length,
                    separatorBuilder: (_, index) => const SizedBox(height: 10),
                    itemBuilder: (ctx, index) {
                      final note = _filteredNotes[index];
                      final isProcessing = _processingNoteId == note.id;
                      return _buildNoteCard(note, isProcessing, theme, isDark);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme, ColorScheme colorScheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF6366F1).withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.note_alt_outlined,
                size: 40,
                color: Color(0xFF6366F1),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No Study Notes Found',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Create notes in Notebook or StudyBook to attach them here as learning proof.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoteCard(
    NoteModel note,
    bool isProcessing,
    ThemeData theme,
    bool isDark,
  ) {
    final hasSubject =
        note.chapterTitle.isNotEmpty || note.topicTitle.isNotEmpty;
    final dateStr = DateFormat('MMM d, yyyy').format(note.updatedAt);
    const accentIndigo = Color(0xFF6366F1);

    return InkWell(
      onTap: isProcessing ? null : () => _selectNote(note),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
        child: Row(
          children: [
            // A4 Document Icon Badge
            Container(
              width: 44,
              height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    accentIndigo.withValues(alpha: 0.18),
                    const Color(0xFF0284C7).withValues(alpha: 0.12),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: accentIndigo.withValues(alpha: 0.3)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.picture_as_pdf_rounded,
                    size: 20,
                    color: accentIndigo,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'A4',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      color: accentIndigo.withValues(alpha: 0.9),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note.title.isNotEmpty ? note.title : 'Untitled Note',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  if (hasSubject)
                    Text(
                      [
                        if (note.chapterTitle.isNotEmpty) note.chapterTitle,
                        if (note.topicTitle.isNotEmpty) note.topicTitle,
                      ].join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (note.noteType == 'canvas'
                                      ? const Color(0xFF10B981)
                                      : note.noteType == 'academic'
                                      ? accentIndigo
                                      : const Color(0xFF64748B))
                                  .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          note.noteType.toUpperCase(),
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: note.noteType == 'canvas'
                                ? const Color(0xFF10B981)
                                : note.noteType == 'academic'
                                ? accentIndigo
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        dateStr,
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (isProcessing)
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: accentIndigo,
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accentIndigo.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add_rounded,
                  size: 18,
                  color: accentIndigo,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
