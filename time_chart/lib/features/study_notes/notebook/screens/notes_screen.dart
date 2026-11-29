// ============================================================
// FILE: lib/features/notes/screens/notes_screen.dart
// PURPOSE: Cyber Notes Hub & Notion Knowledge Canvas Screen
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../bottom_sheet/note_actions_bottom_sheet.dart';
import '../bottom_sheet/note_color_picker_bottom_sheet.dart';
import '../bottom_sheet/note_tags_bottom_sheet.dart';
import '../models/note_model.dart';
import '../providers/note_provider.dart';
import '../widgets/note_card.dart';
import '../../../../widgets/custom_text_field.dart';
import '../../../../widgets/app_snackbar.dart';
import '../utils/note_day_task_converter.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_note_pdf_service.dart';
import 'package:time_chart/subscription/services/entitlement_guard.dart';
import 'note_editor_screen.dart';

class NotesScreen extends StatefulWidget {
  final bool isEmbedded;
  const NotesScreen({super.key, this.isEmbedded = true});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openNoteEditor([NoteModel? note, bool initialViewMode = false]) {
    HapticFeedback.lightImpact();
    if (note == null) {
      final noteProv = context.read<NoteProvider>();
      if (!EntitlementGuard.canCreateEverydayNote(
        context: context,
        currentNoteCount: noteProv.allNotes.length,
      )) {
        return;
      }
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider<NoteProvider>.value(
          value: NoteProvider(),
          child: NoteEditorScreen(note: note, initialViewMode: initialViewMode),
        ),
      ),
    );
  }

  Future<void> _showNoteActions(NoteModel note) async {
    HapticFeedback.selectionClick();
    final action = await NoteActionsBottomSheet.show(context, note: note);
    if (action == null || !mounted) return;

    final provider = context.read<NoteProvider>();

    switch (action) {
      case NoteActionType.togglePin:
        provider.togglePin(note.id);
        break;
      case NoteActionType.convertToDayTask:
        NoteDayTaskConverter.convertToDayTask(context, note);
        break;
      case NoteActionType.changeColor:
        final newColor = await NoteColorPickerBottomSheet.show(
          context,
          selectedHex: note.colorHex,
        );
        if (newColor != null && mounted) {
          provider.updateNote(note.copyWith(colorHex: newColor));
        }
        break;
      case NoteActionType.editTags:
        final newTags = await NoteTagsBottomSheet.show(
          context,
          currentTags: note.tags,
          availableTags: provider.allTags,
        );
        if (newTags != null && mounted) {
          provider.updateNote(note.copyWith(tags: newTags));
        }
        break;
      case NoteActionType.exportPdf:
        StudyNotePdfService.previewOrPrintPdf(context, note);
        break;
      case NoteActionType.shareText:
        Clipboard.setData(
          ClipboardData(text: '${note.title}\n\n${note.content}'),
        );
        AppSnackbar.success('Note copied to clipboard!');
        break;
      case NoteActionType.delete:
        provider.deleteNote(note.id);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return ChangeNotifierProvider<NoteProvider>.value(
      value: NoteProvider(),
      child: Consumer<NoteProvider>(
        builder: (context, provider, _) {
          final pinned = provider.pinnedNotes;
          final others = provider.otherNotes;
          final allTags = provider.allTags;
          final isGrid = provider.isGridView;

          final textTheme = theme.textTheme;

          return SafeArea(
            top: false,
            child: Scaffold(
              backgroundColor: theme.scaffoldBackgroundColor,
              floatingActionButton: widget.isEmbedded
                  ? null
                  : FloatingActionButton.extended(
                      onPressed: () => _openNoteEditor(),
                      heroTag: 'notes_add_fab',
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.onPrimary,
                      elevation: 4,
                      icon: const Icon(Icons.add_rounded),
                      label: Text(
                        'Add Note',
                        style: textTheme.labelLarge?.copyWith(
                          color: colorScheme.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
              body: SafeArea(
                child: Column(
                  children: [
                    // Search Bar using CustomTextField
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      child: CustomTextField.search(
                        controller: _searchController,
                        hint: 'Search notes, tags, or checklists...',
                        onChanged: provider.setSearchQuery,
                        showBorder: false,
                      ),
                    ),

                    // Pill Filter Chips (Matching FeedFilterChips)
                    Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: allTags.length,
                        itemBuilder: (context, index) {
                          final tag = allTags[index];
                          final isSelected = provider.selectedTag == tag;

                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                provider.setSelectedTag(tag);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  gradient: isSelected
                                      ? const LinearGradient(
                                          colors: [
                                            Color(0xFF6366F1),
                                            Color(0xFF8B5CF6),
                                          ],
                                        )
                                      : null,
                                  color: isSelected
                                      ? null
                                      : colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: isSelected
                                      ? [
                                          BoxShadow(
                                            color: const Color(
                                              0xFF6366F1,
                                            ).withValues(alpha: 0.3),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (tag == 'All') ...[
                                      Icon(
                                        Icons.all_inclusive_rounded,
                                        size: 15,
                                        color: isSelected
                                            ? Colors.white
                                            : colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Text(
                                      tag,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w600,
                                        color: isSelected
                                            ? Colors.white
                                            : colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 6),

                    // Notes Content View
                    Expanded(
                      child: provider.filteredNotes.isEmpty
                          ? _buildEmptyState(theme, colorScheme, isDark)
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                              children: [
                                // Pinned Notes Section
                                if (pinned.isNotEmpty) ...[
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.push_pin_rounded,
                                        size: 13,
                                        color: isDark
                                            ? const Color(0xFF00F2FE)
                                            : colorScheme.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'PINNED INTEL',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 1.2,
                                          color: isDark
                                              ? const Color(0xFF00F2FE)
                                              : colorScheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  if (isGrid)
                                    _buildGridView(pinned)
                                  else
                                    _buildListView(pinned),
                                  const SizedBox(height: 18),
                                ],

                                // Other Notes Section
                                if (others.isNotEmpty) ...[
                                  if (pinned.isNotEmpty)
                                    Text(
                                      'ALL KNOWLEDGE',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.2,
                                        color: isDark
                                            ? Colors.white60
                                            : colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  const SizedBox(height: 8),
                                  if (isGrid)
                                    _buildGridView(others)
                                  else
                                    _buildListView(others),
                                ],
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildGridView(List<NoteModel> notes) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rawWidth = (constraints.maxWidth - 12) / 2;
        final itemWidth = rawWidth > 0 ? rawWidth : 0.0;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: notes.map((note) {
            return SizedBox(
              width: itemWidth,
              child: NoteCard(
                note: note,
                onTap: () => _openNoteEditor(note, true),
                onLongPress: () => _showNoteActions(note),
                onConvertToTask: () =>
                    NoteDayTaskConverter.convertToDayTask(context, note),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildListView(List<NoteModel> notes) {
    return Column(
      children: notes.map((note) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: NoteCard(
            note: note,
            onTap: () => _openNoteEditor(note, true),
            onLongPress: () => _showNoteActions(note),
            onConvertToTask: () =>
                NoteDayTaskConverter.convertToDayTask(context, note),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildEmptyState(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Center(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.description_outlined,
                size: 56,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.5,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Your notes are empty',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              'Capture your thoughts, ideas, or action items\nhere, or create a quick checklist!',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => _openNoteEditor(),
              icon: const Icon(Icons.add),
              label: const Text('Create Note'),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
