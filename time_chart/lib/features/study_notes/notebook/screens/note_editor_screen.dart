// ============================================================
// FILE: lib/features/notes/screens/note_editor_screen.dart
// PURPOSE: Unified State-of-the-art Note Canvas: View, Edit, & Create Notes
//          Harmonizes AppBar & Body with User Note's Custom Color
//          Uses CustomTextField, AppSnackbar, and Floating Pill Dock
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/study_notes/studybook/bottom_sheets/link_curriculum_note_bottom_sheet.dart';
import 'package:time_chart/features/study_notes/studybook/models/study_subject_model.dart';
import 'package:time_chart/features/study_notes/studybook/providers/study_library_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/media_picker.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/bar_progress_indicator.dart';
import 'package:time_chart/widgets/custom_text_field.dart';

import '../bottom_sheet/note_actions_bottom_sheet.dart';
import '../bottom_sheet/note_color_picker_bottom_sheet.dart';
import '../bottom_sheet/note_nova_ai_bottom_sheet.dart';
import '../bottom_sheet/note_tags_bottom_sheet.dart';
import '../models/note_model.dart';
import '../providers/note_provider.dart';
import '../utils/note_day_task_converter.dart';
import 'package:time_chart/ai_services/features/notes/note_ai_service.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_note_pdf_service.dart';
import 'note_sketch_screen.dart';

class NoteEditorScreen extends StatefulWidget {
  final NoteModel? note;
  final bool initialViewMode;
  final String? initialSubjectId;
  final String? initialChapterTitle;
  final String? initialTopicTitle;
  final bool? isStudyBook;
  final bool isReadOnly;

  const NoteEditorScreen({
    super.key,
    this.note,
    this.initialViewMode = false,
    this.initialSubjectId,
    this.initialChapterTitle,
    this.initialTopicTitle,
    this.isStudyBook,
    this.isReadOnly = false,
  });

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late TextEditingController _titleController;
  late TextEditingController _contentController;
  late TextEditingController _checklistController;

  late bool _isViewMode;
  late String _selectedColor;
  late bool _isPinned;
  late List<String> _tags;
  late List<NoteChecklistItem> _checklist;
  late List<String> _mediaUrls;
  String? _audioUrl;
  String? _selectedSubjectId;
  late String _chapterTitle;
  late String _topicTitle;
  bool _isSaving = false;

  bool get _isStudyBook =>
      widget.isStudyBook == true ||
      widget.initialSubjectId != null ||
      (widget.note != null &&
          ((widget.note!.subjectId != null &&
                  widget.note!.subjectId!.isNotEmpty) ||
              widget.note!.noteType == 'academic'));

  @override
  void initState() {
    super.initState();
    final n = widget.note;
    _titleController = TextEditingController(text: n?.title ?? '');
    _contentController = TextEditingController(text: n?.content ?? '');
    _checklistController = TextEditingController();

    _isViewMode =
        widget.isReadOnly || (widget.note != null && widget.initialViewMode);
    _selectedColor = n?.colorHex ?? '#0F172A';
    _isPinned = n?.isPinned ?? false;
    _tags = n != null ? List<String>.from(n.tags) : [];
    _checklist = n != null ? List<NoteChecklistItem>.from(n.checklist) : [];
    _mediaUrls = n != null ? List<String>.from(n.mediaUrls) : [];
    _audioUrl = n?.audioUrl;
    _selectedSubjectId = n?.subjectId ?? widget.initialSubjectId;
    _chapterTitle = n?.chapterTitle ?? widget.initialChapterTitle ?? '';
    _topicTitle = n?.topicTitle ?? widget.initialTopicTitle ?? '';
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _checklistController.dispose();
    super.dispose();
  }

  Color _parseHex(String hex) {
    try {
      final clean = hex.replaceAll('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return const Color(0xFF0F172A);
    }
  }

  int _calculateWordCount() {
    final text = '${_titleController.text} ${_contentController.text}'.trim();
    if (text.isEmpty) return 0;
    return text.split(RegExp(r'\s+')).length;
  }

  Future<void> _saveNote({bool popOnFinish = true}) async {
    if (_isSaving) return;
    final isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    _isSaving = true;

    try {
      final title = _titleController.text.trim();
      final content = _contentController.text.trim();

      if (title.isEmpty &&
          content.isEmpty &&
          _checklist.isEmpty &&
          _mediaUrls.isEmpty) {
        if (popOnFinish && mounted) {
          Navigator.of(context).pop();
        }
        return;
      }

      NoteProvider provider;
      try {
        provider = context.read<NoteProvider>();
      } catch (_) {
        provider = NoteProvider();
      }
      final now = DateTime.now();
      final noteId = widget.note?.id ?? const Uuid().v4();

      // Upload local media attachments and sketches to notes-media bucket
      final List<String> canonicalMediaUrls = [];
      for (final mediaItem in _mediaUrls) {
        final file = File(mediaItem);
        if (file.existsSync()) {
          try {
            final remotePath = await UniversalMediaService().uploadSingle(
              file: file,
              bucket: MediaBucket.notesMedia,
              customPath: noteId,
            );
            if (remotePath != null) {
              UniversalMediaService().primeLocalCache(remotePath, file.path);
              canonicalMediaUrls.add(remotePath);
            } else {
              canonicalMediaUrls.add(mediaItem);
            }
          } catch (_) {
            canonicalMediaUrls.add(mediaItem);
          }
        } else {
          canonicalMediaUrls.add(mediaItem);
        }
      }

      String? canonicalAudioUrl = _audioUrl;
      if (_audioUrl != null) {
        final audioFile = File(_audioUrl!);
        if (audioFile.existsSync()) {
          try {
            final remoteAudio = await UniversalMediaService().uploadSingle(
              file: audioFile,
              bucket: MediaBucket.notesMedia,
              customPath: noteId,
            );
            if (remoteAudio != null) {
              UniversalMediaService().primeLocalCache(
                remoteAudio,
                audioFile.path,
              );
              canonicalAudioUrl = remoteAudio;
              canonicalMediaUrls.add(remoteAudio);
            }
          } catch (_) {}
        }
      }

      final savedMeta = <String, dynamic>{
        ...?widget.note?.academicMeta,
        'app_theme': isDarkTheme ? 'dark' : 'light',
      };

      if (widget.note == null) {
        final isAcademicNote =
            _isStudyBook ||
            (_selectedSubjectId != null && _selectedSubjectId!.isNotEmpty) ||
            _chapterTitle.isNotEmpty ||
            _topicTitle.isNotEmpty;
        final targetSubjectId = isAcademicNote ? _selectedSubjectId : null;
        final targetChapter = isAcademicNote ? _chapterTitle : '';
        final targetTopic = isAcademicNote ? _topicTitle : '';
        final targetType = isAcademicNote
            ? 'academic'
            : (widget.note?.noteType ?? 'general');

        final newNote = NoteModel(
          id: noteId,
          title: title.isEmpty ? 'Untitled Note' : title,
          content: content,
          colorHex: _selectedColor,
          isPinned: _isPinned,
          tags: _tags,
          checklist: _checklist,
          mediaUrls: canonicalMediaUrls.toSet().toList(),
          audioUrl: canonicalAudioUrl,
          subjectId: targetSubjectId,
          chapterTitle: targetChapter,
          topicTitle: targetTopic,
          noteType: targetType,
          academicMeta: savedMeta,
          createdAt: now,
          updatedAt: now,
        );
        await provider.addNote(newNote);
        await StudyNotePdfService.ensureLocalPdf(
          note: newNote,
          isDarkTheme: isDarkTheme,
          forceRegenerate: true,
        );
        if (!mounted) return;
        snackbarService.showSuccess(
          'Note Created',
          description: title.isEmpty
              ? 'Untitled Note saved'
              : '"$title" saved successfully',
        );
      } else {
        final isAcademicNote =
            _isStudyBook ||
            (_selectedSubjectId != null && _selectedSubjectId!.isNotEmpty) ||
            _chapterTitle.isNotEmpty ||
            _topicTitle.isNotEmpty;
        final targetSubjectId = isAcademicNote ? _selectedSubjectId : null;
        final targetChapter = isAcademicNote ? _chapterTitle : '';
        final targetTopic = isAcademicNote ? _topicTitle : '';
        final targetType = isAcademicNote
            ? 'academic'
            : (widget.note?.noteType ?? 'general');

        final updated = widget.note!.copyWith(
          title: title.isEmpty ? 'Untitled Note' : title,
          content: content,
          colorHex: _selectedColor,
          isPinned: _isPinned,
          tags: _tags,
          checklist: _checklist,
          mediaUrls: canonicalMediaUrls.toSet().toList(),
          audioUrl: canonicalAudioUrl,
          subjectId: targetSubjectId,
          chapterTitle: targetChapter,
          topicTitle: targetTopic,
          noteType: targetType,
          academicMeta: savedMeta,
          updatedAt: now,
        );
        await provider.updateNote(updated);
        await StudyNotePdfService.ensureLocalPdf(
          note: updated,
          isDarkTheme: isDarkTheme,
          forceRegenerate: true,
        );
        if (!mounted) return;
        snackbarService.showSuccess(
          'Note Saved',
          description: title.isEmpty
              ? 'Untitled Note updated'
              : '"$title" updated successfully',
        );
      }

      HapticFeedback.lightImpact();

      if (popOnFinish && mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      _isSaving = false;
    }
  }

  // ----------------------------------------------------
  // DIRECT MEDIA PICKER INTEGRATION
  // ----------------------------------------------------
  Future<void> _openMediaPicker() async {
    HapticFeedback.selectionClick();
    try {
      final pickedFiles = await EnhancedMediaPicker.pickMultipleMedia(
        context,
        config: const MediaPickerConfig(
          bucket: MediaBucket.notesMedia,
          allowCamera: true,
          allowGallery: true,
          allowImage: true,
          allowVideo: true,
          allowAudio: false,
          allowDocument: true,
          autoCompress: true,
          fixRotation: true,
        ),
        maxFiles: 10,
      );

      if (pickedFiles.isNotEmpty && mounted) {
        setState(() {
          for (final f in pickedFiles) {
            if (!_mediaUrls.contains(f.path)) {
              _mediaUrls.add(f.path);
            }
          }
        });
        snackbarService.showSuccess(
          'Media Attached',
          description: '${pickedFiles.length} file(s) attached to note',
        );
      }
    } catch (_) {
      if (mounted) {
        snackbarService.showError('Could not attach media');
      }
    }
  }

  void _removeMedia(String pathOrUrl) {
    HapticFeedback.selectionClick();
    setState(() {
      _mediaUrls.remove(pathOrUrl);
    });
    snackbarService.showInfo('Media Removed');
  }

  List<EnhancedMediaFile> _buildEnhancedMediaFiles() {
    return _mediaUrls.map((pathOrUrl) {
      final file = File(pathOrUrl);
      if (file.existsSync()) {
        return EnhancedMediaFile.fromFile(file: file, id: pathOrUrl);
      } else {
        return EnhancedMediaFile.fromUrl(id: pathOrUrl, url: pathOrUrl);
      }
    }).toList();
  }

  // ----------------------------------------------------
  // THEME & COLOR PICKER
  // ----------------------------------------------------
  Future<void> _openColorPicker() async {
    HapticFeedback.selectionClick();
    final newHex = await NoteColorPickerBottomSheet.show(
      context,
      selectedHex: _selectedColor,
    );
    if (newHex != null && mounted) {
      setState(() => _selectedColor = newHex);
    }
  }

  // ----------------------------------------------------
  // TAGS MANAGER
  // ----------------------------------------------------
  Future<void> _openTagsManager() async {
    HapticFeedback.selectionClick();
    NoteProvider provider;
    try {
      provider = context.read<NoteProvider>();
    } catch (_) {
      provider = NoteProvider();
    }
    final newTags = await NoteTagsBottomSheet.show(
      context,
      currentTags: _tags,
      availableTags: provider.allTags,
    );
    if (newTags != null && mounted) {
      setState(() => _tags = newTags);
    }
  }

  // ----------------------------------------------------
  // SKETCH & BLUEPRINT CANVAS
  // ----------------------------------------------------
  Future<void> _openSketchCanvas() async {
    HapticFeedback.mediumImpact();
    final activeAccent = _parseHex(_selectedColor);
    final File? sketchFile = await NoteSketchScreen.open(
      context,
      noteAccentColor: activeAccent,
    );
    if (sketchFile != null && mounted) {
      setState(() {
        _mediaUrls.add(sketchFile.path);
      });
      snackbarService.showSuccess(
        'Sketch Attached',
        description: 'Drawing added to your note attachments',
      );
    }
  }

  // ----------------------------------------------------
  // NOVA AI NOTE COPILOT
  // ----------------------------------------------------
  Future<void> _openNovaAiCopilot() async {
    HapticFeedback.mediumImpact();
    final action = await NoteNovaAiBottomSheet.show(context);
    if (action == null || !mounted) return;

    final content = _contentController.text.trim();
    if (content.isEmpty && action != NoteAiAction.brainstormNextSteps) {
      snackbarService.showWarning(
        'Content Required',
        description: 'Please write some note content first!',
      );
      return;
    }

    snackbarService.showLoading('Nova AI is crafting your note...');
    final noteAiService = NoteAIService();

    try {
      if (action == NoteAiAction.polishMarkdown) {
        final polished = await noteAiService.polishMarkdown(
          content: content,
          noteTitle: _titleController.text.trim(),
        );
        if (polished != null && mounted) {
          setState(() {
            _contentController.text = polished;
          });
          snackbarService.showSuccess(
            'Note Polished',
            description: 'Cleaned headers and formatting',
          );
        }
      } else if (action == NoteAiAction.extractChecklist) {
        final items = await noteAiService.extractChecklist(content: content);
        if (items.isNotEmpty && mounted) {
          setState(() {
            for (final text in items) {
              _checklist.add(
                NoteChecklistItem(
                  id: const Uuid().v4(),
                  text: text,
                  isCompleted: false,
                ),
              );
            }
          });
          snackbarService.showSuccess(
            'Checklist Extracted',
            description: 'Added ${items.length} action items',
          );
        }
      } else if (action == NoteAiAction.executiveSummary) {
        final summary = await noteAiService.generateExecutiveSummary(
          content: content,
          noteTitle: _titleController.text.trim(),
        );
        if (summary != null && mounted) {
          setState(() {
            _contentController.text =
                '📌 **Executive Summary**\n$summary\n\n---\n\n${_contentController.text}';
          });
          snackbarService.showSuccess(
            'Summary Added',
            description: 'Executive summary inserted at the top',
          );
        }
      } else if (action == NoteAiAction.brainstormNextSteps) {
        final brainstorm = await noteAiService.brainstormNextSteps(
          content: content,
          noteTitle: _titleController.text.trim().isEmpty
              ? 'Untitled Note'
              : _titleController.text.trim(),
        );
        if (brainstorm != null && mounted) {
          setState(() {
            _contentController.text =
                '${_contentController.text}\n\n💡 **Next Steps & Ideas**\n$brainstorm';
          });
          snackbarService.showSuccess(
            'Ideas Generated',
            description: 'Strategic next steps appended',
          );
        }
      }
    } catch (_) {
      if (mounted) {
        snackbarService.showError('AI Request Failed');
      }
    } finally {
      snackbarService.hideLoading();
    }
  }

  // ----------------------------------------------------
  // CONVERT NOTE TO DAY TASK
  // ----------------------------------------------------
  Future<void> _convertToDayTask() async {
    HapticFeedback.mediumImpact();
    final noteToConvert = NoteModel(
      id: widget.note?.id ?? const Uuid().v4(),
      title: _titleController.text.trim(),
      content: _contentController.text.trim(),
      colorHex: _selectedColor,
      isPinned: _isPinned,
      tags: _tags,
      checklist: _checklist,
      mediaUrls: _mediaUrls,
      audioUrl: _audioUrl,
      subjectId: _selectedSubjectId,
      chapterTitle: _chapterTitle,
      topicTitle: _topicTitle,
      noteType:
          widget.note?.noteType ?? (_isStudyBook ? 'academic' : 'general'),
      createdAt: widget.note?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await NoteDayTaskConverter.convertToDayTask(context, noteToConvert);
  }

  // ----------------------------------------------------
  // MORE ACTIONS BOTTOM SHEET (Only for existing notes)
  // ----------------------------------------------------
  Future<void> _openActionsMenu() async {
    HapticFeedback.selectionClick();
    final tempNote = NoteModel(
      id: widget.note?.id ?? const Uuid().v4(),
      title: _titleController.text.trim(),
      content: _contentController.text.trim(),
      colorHex: _selectedColor,
      isPinned: _isPinned,
      tags: _tags,
      checklist: _checklist,
      mediaUrls: _mediaUrls,
      audioUrl: _audioUrl,
      subjectId: _selectedSubjectId,
      chapterTitle: _chapterTitle,
      topicTitle: _topicTitle,
      createdAt: widget.note?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );

    final action = await NoteActionsBottomSheet.show(context, note: tempNote);
    if (action == null || !mounted) return;

    switch (action) {
      case NoteActionType.togglePin:
        setState(() => _isPinned = !_isPinned);
        break;
      case NoteActionType.convertToDayTask:
        _convertToDayTask();
        break;
      case NoteActionType.changeColor:
        _openColorPicker();
        break;
      case NoteActionType.editTags:
        _openTagsManager();
        break;
      case NoteActionType.exportPdf:
        StudyNotePdfService.previewOrPrintPdf(context, tempNote);
        break;
      case NoteActionType.shareText:
        Clipboard.setData(
          ClipboardData(
            text: '${_titleController.text}\n\n${_contentController.text}',
          ),
        );
        snackbarService.showInfo(
          'Copied to Clipboard',
          description: 'Note text ready to paste anywhere',
        );
        break;
      case NoteActionType.delete:
        if (widget.note != null) {
          context.read<NoteProvider>().deleteNote(widget.note!.id);
          snackbarService.showInfo(
            'Note Deleted',
            description: 'Note removed from your workspace',
          );
        }
        Navigator.of(context).pop();
        break;
    }
  }

  void _addChecklistItem() {
    final text = _checklistController.text.trim();
    if (text.isNotEmpty) {
      HapticFeedback.selectionClick();
      setState(() {
        _checklist.add(
          NoteChecklistItem(
            id: const Uuid().v4(),
            text: text,
            isCompleted: false,
          ),
        );
        _checklistController.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;

    final noteColor = _parseHex(_selectedColor);
    final isDefaultColor =
        _selectedColor.toUpperCase() == '#0F172A' ||
        _selectedColor.toUpperCase() == '#000000';

    // Dynamic accent color used on borders, badges, buttons, and highlights
    final Color activeAccent = isDefaultColor
        ? (isDark ? const Color(0xFF38BDF8) : colorScheme.primary)
        : noteColor;

    final mediaFiles = _buildEnhancedMediaFiles();

    return SafeArea(
      top: false,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          foregroundColor: colorScheme.onSurface,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            color: colorScheme.onSurface,
            onPressed: () => _saveNote(popOnFinish: true),
          ),
          title: Column(
            children: [
              Text(
                widget.note == null
                    ? 'New Note'
                    : (_isViewMode ? 'View Note' : 'Edit Note'),
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              Text(
                '${_calculateWordCount()} words • ${DateFormat('MMM d, h:mm a').format(widget.note?.updatedAt ?? DateTime.now())}',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          actions: [
            if (_isViewMode) ...[
              // VIEW MODE ACTIONS:
              // 1. Add to Day Task Button
              IconButton(
                icon: const Icon(Icons.add_task_rounded, size: 20),
                tooltip: 'Add to Day Task',
                style: IconButton.styleFrom(
                  backgroundColor: const Color(
                    0xFF10B981,
                  ).withValues(alpha: 0.15),
                  foregroundColor: const Color(0xFF10B981),
                ),
                onPressed: _convertToDayTask,
              ),
              // 2. Export / Download PDF
              IconButton(
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 20),
                tooltip: 'Export / Download PDF',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.amber.withValues(alpha: 0.15),
                  foregroundColor: Colors.amber.shade800,
                ),
                onPressed: () {
                  final tempNote = NoteModel(
                    id: widget.note?.id ?? const Uuid().v4(),
                    title: _titleController.text.trim(),
                    content: _contentController.text.trim(),
                    colorHex: _selectedColor,
                    isPinned: _isPinned,
                    tags: _tags,
                    checklist: _checklist,
                    mediaUrls: _mediaUrls,
                    audioUrl: _audioUrl,
                    subjectId: _selectedSubjectId,
                    chapterTitle: _chapterTitle,
                    topicTitle: _topicTitle,
                    noteType:
                        widget.note?.noteType ??
                        (_isStudyBook ? 'academic' : 'general'),
                    createdAt: widget.note?.createdAt ?? DateTime.now(),
                    updatedAt: DateTime.now(),
                  );
                  StudyNotePdfService.previewOrPrintPdf(context, tempNote);
                },
              ),
              // 3. Switch to Edit Mode Button
              if (!widget.isReadOnly)
                IconButton(
                  icon: const Icon(Icons.edit_rounded, size: 20),
                  tooltip: 'Edit Note',
                  style: IconButton.styleFrom(
                    backgroundColor: activeAccent.withValues(alpha: 0.15),
                    foregroundColor: activeAccent,
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() => _isViewMode = false);
                  },
                ),
              // 3. More Options Menu (...)
              IconButton(
                icon: const Icon(Icons.more_horiz_rounded, size: 20),
                tooltip: 'More Options',
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.onSurface.withValues(
                    alpha: 0.08,
                  ),
                  foregroundColor: colorScheme.onSurface,
                ),
                onPressed: _openActionsMenu,
              ),
              // NOTE: Pin button is intentionally removed from View AppBar
            ] else ...[
              // EDIT MODE ACTIONS:
              // 1. Switch to Read-Only View (ONLY for existing notes)
              if (widget.note != null)
                IconButton(
                  icon: const Icon(Icons.visibility_rounded, size: 20),
                  tooltip: 'Read-Only View',
                  style: IconButton.styleFrom(
                    backgroundColor: activeAccent.withValues(alpha: 0.12),
                    foregroundColor: activeAccent,
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() => _isViewMode = true);
                  },
                ),
              // PDF Export & Download
              IconButton(
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 20),
                tooltip: 'Export / Download PDF',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.amber.withValues(alpha: 0.15),
                  foregroundColor: Colors.amber.shade800,
                ),
                onPressed: () {
                  final tempNote = NoteModel(
                    id: widget.note?.id ?? const Uuid().v4(),
                    title: _titleController.text.trim(),
                    content: _contentController.text.trim(),
                    colorHex: _selectedColor,
                    isPinned: _isPinned,
                    tags: _tags,
                    checklist: _checklist,
                    mediaUrls: _mediaUrls,
                    audioUrl: _audioUrl,
                    subjectId: _selectedSubjectId,
                    chapterTitle: _chapterTitle,
                    topicTitle: _topicTitle,
                    noteType:
                        widget.note?.noteType ??
                        (_isStudyBook ? 'academic' : 'general'),
                    createdAt: widget.note?.createdAt ?? DateTime.now(),
                    updatedAt: DateTime.now(),
                  );
                  StudyNotePdfService.previewOrPrintPdf(context, tempNote);
                },
              ),
              // 2. More Options Menu (...)
              IconButton(
                icon: const Icon(Icons.more_horiz_rounded, size: 20),
                tooltip: 'More Options',
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.onSurface.withValues(
                    alpha: 0.08,
                  ),
                  foregroundColor: colorScheme.onSurface,
                ),
                onPressed: _openActionsMenu,
              ),
              // 3. Save Button
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: activeAccent,
                    foregroundColor:
                        ThemeData.estimateBrightnessForColor(activeAccent) ==
                            Brightness.dark
                        ? Colors.white
                        : Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 2,
                  ),
                  onPressed: () => _saveNote(popOnFinish: true),
                  child: const Text(
                    'Save',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ),
              // NOTE: Pin & Menu buttons are intentionally removed from Edit AppBar
            ],
            const SizedBox(width: 8),
          ],
        ),
        bottomNavigationBar: !_isViewMode
            ? _buildAccessoryToolbar(
                context: context,
                activeAccent: activeAccent,
                isDark: isDark,
              )
            : null,
        floatingActionButton: null, // Removed FAT edit button from View screen
        body: _isViewMode
            ? _buildViewOnlyBody(
                context: context,
                activeAccent: activeAccent,
                mediaFiles: mediaFiles,
                isDark: isDark,
              )
            : _buildEditorBody(
                context: context,
                activeAccent: activeAccent,
                mediaFiles: mediaFiles,
                isDark: isDark,
              ),
      ),
    );
  }

  // ----------------------------------------------------
  // VIEW FULL NOTE MODE WITH DISTINCT CARD CONTAINERS
  // ----------------------------------------------------
  Widget _buildViewOnlyBody({
    required BuildContext context,
    required Color activeAccent,
    required List<EnhancedMediaFile> mediaFiles,
    required bool isDark,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    final completedCount = _checklist.where((c) => c.isCompleted).length;
    final progress = _checklist.isEmpty
        ? 0.0
        : completedCount / _checklist.length;
    final cardBg = isDark ? colorScheme.surface : Colors.white;
    final cardBorder = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.06);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. HERO TITLE & METADATA CARD
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: activeAccent.withValues(alpha: 0.35),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: activeAccent.withValues(alpha: isDark ? 0.12 : 0.06),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Meta row: Accent Tag + Pinned Badge + Date
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: activeAccent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: activeAccent,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Active Note',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: activeAccent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_isPinned)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFFF59E0B,
                                ).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.push_pin_rounded,
                                    size: 11,
                                    color: Color(0xFFF59E0B),
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Pinned',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFFF59E0B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      Text(
                        DateFormat(
                          'MMM d, yyyy • h:mm a',
                        ).format(widget.note?.updatedAt ?? DateTime.now()),
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Title Text with left accent vertical pill
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 4,
                      height: 28,
                      margin: const EdgeInsets.only(top: 4, right: 12),
                      decoration: BoxDecoration(
                        color: activeAccent,
                        borderRadius: BorderRadius.circular(2),
                        boxShadow: [
                          BoxShadow(
                            color: activeAccent.withValues(alpha: 0.5),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Text(
                        _titleController.text.isEmpty
                            ? 'Untitled Note'
                            : _titleController.text,
                        style: textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: isDark ? Colors.white : Colors.black87,
                          letterSpacing: -0.4,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),

                // Academic Curriculum Link (Subject / Chapter / Topic) - ONLY in StudyBook
                if (_isStudyBook &&
                    (_selectedSubjectId != null ||
                        _chapterTitle.isNotEmpty)) ...[
                  const SizedBox(height: 10),
                  _buildCurriculumBadge(context, activeAccent, isDark),
                ],

                // Tags chips
                if (_tags.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _tags.map((tag) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E2330)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: activeAccent.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Text(
                          tag.startsWith('#') ? tag : '#$tag',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: activeAccent,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 2. ATTACHED MEDIA & SKETCHES CARD
          if (mediaFiles.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.photo_library_rounded,
                        size: 16,
                        color: activeAccent,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'ATTACHMENTS & SKETCHES (${mediaFiles.length})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: activeAccent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: EnhancedMediaDisplay(
                      mediaFiles: mediaFiles,
                      config: const MediaDisplayConfig(
                        layoutMode: MediaLayoutMode.carousel,
                        allowDelete: false,
                        mediaBucket: MediaBucket.notesMedia,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 3. NOTE CONTENT CONTAINER (High contrast, crystal clear)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.notes_rounded, size: 16, color: activeAccent),
                    const SizedBox(width: 6),
                    Text(
                      'NOTE CONTENT',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: activeAccent,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${_calculateWordCount()} words',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SelectableText(
                  _contentController.text.isEmpty
                      ? 'No content written yet.'
                      : _contentController.text,
                  style: TextStyle(
                    fontSize: 15.5,
                    height: 1.7,
                    color: isDark
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFF0F172A),
                    letterSpacing: 0.15,
                  ),
                ),
              ],
            ),
          ),

          // 4. CHECKLIST CARD
          if (_checklist.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.checklist_rounded,
                        size: 18,
                        color: activeAccent,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Checklist',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '$completedCount / ${_checklist.length} completed',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: activeAccent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CustomProgressIndicator(
                    progress: progress,
                    progressBarName: 'Checklist',
                    progressLabelDisplay: ProgressLabelDisplay.none,
                    width: double.infinity,
                    baseHeight: 8,
                    progressColor: activeAccent,
                    gradientColors: [activeAccent, const Color(0xFF10B981)],
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : colorScheme.outlineVariant.withValues(alpha: 0.35),
                    borderRadius: 8,
                    animated: true,
                  ),
                  const SizedBox(height: 16),
                  ..._checklist.map((item) {
                    return InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          final idx = _checklist.indexOf(item);
                          _checklist[idx] = item.copyWith(
                            isCompleted: !item.isCompleted,
                          );
                        });
                        _saveNote(popOnFinish: false);
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Icon(
                              item.isCompleted
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 20,
                              color: item.isCompleted
                                  ? const Color(0xFF10B981)
                                  : (isDark ? Colors.white38 : Colors.black38),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                item.text,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  color: item.isCompleted
                                      ? (isDark
                                            ? Colors.white38
                                            : Colors.black38)
                                      : (isDark
                                            ? const Color(0xFFE2E8F0)
                                            : const Color(0xFF1E293B)),
                                  decoration: item.isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),

          // 5. ADD TO DAY TASK BANNER CARD
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [
                        const Color(0xFF10B981).withValues(alpha: 0.15),
                        const Color(0xFF059669).withValues(alpha: 0.08),
                      ]
                    : [const Color(0xFFECFDF5), const Color(0xFFD1FAE5)],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFF10B981).withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.add_task_rounded,
                    color: Color(0xFF10B981),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Add to Day Task',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Schedule this note directly into day tasks',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                  ),
                  onPressed: _convertToDayTask,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 14),
                  label: const Text(
                    'Add Task',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  // ----------------------------------------------------
  // EDIT NOTE MODE WITH CUSTOM_TEXT_FIELD & MODERN CARD CONTAINERS
  // ----------------------------------------------------
  Widget _buildEditorBody({
    required BuildContext context,
    required Color activeAccent,
    required List<EnhancedMediaFile> mediaFiles,
    required bool isDark,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final cardBg = isDark ? colorScheme.surface : Colors.white;
    final cardBorder = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.06);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. TITLE & TAGS CONTAINER
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: activeAccent.withValues(alpha: 0.35),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: activeAccent.withValues(alpha: isDark ? 0.08 : 0.04),
                  blurRadius: 14,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CustomTextField(
                  controller: _titleController,
                  hint: 'Note Title...',
                  hintStyle: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                  ),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: isDark ? Colors.white : Colors.black87,
                    letterSpacing: -0.3,
                  ),
                  prefixIcon: Icons.title_rounded,
                  fillColor: isDark
                      ? const Color(0xFF1A1F2C)
                      : const Color(0xFFF1F5F9),
                  borderColor: activeAccent.withValues(alpha: 0.2),
                  focusedBorderColor: activeAccent,
                  borderRadius: BorderRadius.circular(14),
                  borderWidth: 1.0,
                  focusedBorderWidth: 1.8,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
                if (_tags.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ..._tags.map(
                        (tag) => Chip(
                          label: Text(
                            tag.startsWith('#') ? tag : '#$tag',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: activeAccent,
                            ),
                          ),
                          backgroundColor: activeAccent.withValues(alpha: 0.12),
                          deleteIcon: const Icon(Icons.close_rounded, size: 12),
                          deleteIconColor: activeAccent,
                          onDeleted: () {
                            HapticFeedback.selectionClick();
                            setState(() => _tags.remove(tag));
                          },
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: activeAccent.withValues(alpha: 0.3),
                            ),
                          ),
                        ),
                      ),
                      ActionChip(
                        avatar: Icon(
                          Icons.add_rounded,
                          size: 14,
                          color: activeAccent,
                        ),
                        label: const Text(
                          'Add Tag',
                          style: TextStyle(fontSize: 11),
                        ),
                        onPressed: _openTagsManager,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // CURRICULUM LINKING (SUBJECT & CHAPTER) - ONLY in StudyBook
          if (_isStudyBook) ...[
            const SizedBox(height: 12),
            _buildCurriculumHierarchyCard(context, activeAccent, isDark),
          ],

          const SizedBox(height: 14),

          // 2. ATTACHED MEDIA & SKETCHES CONTAINER
          if (mediaFiles.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.photo_library_rounded,
                        size: 16,
                        color: activeAccent,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'MEDIA & SKETCHES (${mediaFiles.length})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: activeAccent,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: Icon(
                          Icons.draw_rounded,
                          size: 18,
                          color: activeAccent,
                        ),
                        tooltip: 'New Sketch',
                        onPressed: _openSketchCanvas,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.add_photo_alternate_rounded,
                          size: 18,
                          color: activeAccent,
                        ),
                        tooltip: 'Add Media',
                        onPressed: _openMediaPicker,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: EnhancedMediaDisplay(
                      mediaFiles: mediaFiles,
                      config: const MediaDisplayConfig(
                        layoutMode: MediaLayoutMode.carousel,
                        allowDelete: true,
                        mediaBucket: MediaBucket.notesMedia,
                      ),
                      onDelete: _removeMedia,
                      onAddMedia: _openMediaPicker,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 3. NOTE CONTENT CONTAINER
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.edit_note_rounded,
                      size: 18,
                      color: activeAccent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'NOTE BODY',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: activeAccent,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${_calculateWordCount()} words',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                CustomTextField(
                  controller: _contentController,
                  hint: 'Start writing your thoughts, blueprints, or notes...',
                  hintStyle: TextStyle(
                    fontSize: 15,
                    height: 1.6,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                  ),
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.65,
                    color: isDark
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFF0F172A),
                  ),
                  minLines: 8,
                  maxLines: null,
                  fillColor: isDark
                      ? const Color(0xFF1A1F2C)
                      : const Color(0xFFF1F5F9),
                  borderColor: Colors.transparent,
                  focusedBorderColor: activeAccent,
                  borderRadius: BorderRadius.circular(16),
                  borderWidth: 1.0,
                  focusedBorderWidth: 1.8,
                  contentPadding: const EdgeInsets.all(16),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 4. CHECKLIST CONTAINER
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.checklist_rounded,
                      size: 18,
                      color: activeAccent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'CHECKLIST (${_checklist.where((c) => c.isCompleted).length}/${_checklist.length})',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: activeAccent,
                      ),
                    ),
                  ],
                ),
                if (_checklist.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ..._checklist.map((item) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                final idx = _checklist.indexOf(item);
                                _checklist[idx] = item.copyWith(
                                  isCompleted: !item.isCompleted,
                                );
                              });
                            },
                            child: Icon(
                              item.isCompleted
                                  ? Icons.check_box_rounded
                                  : Icons.check_box_outline_blank_rounded,
                              color: item.isCompleted
                                  ? const Color(0xFF10B981)
                                  : (isDark ? Colors.white38 : Colors.black38),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.text,
                              style: TextStyle(
                                fontSize: 14,
                                color: item.isCompleted
                                    ? (isDark ? Colors.white38 : Colors.black38)
                                    : (isDark
                                          ? const Color(0xFFE2E8F0)
                                          : const Color(0xFF1E293B)),
                                decoration: item.isCompleted
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: isDark ? Colors.white38 : Colors.black38,
                            ),
                            onPressed: () {
                              setState(() => _checklist.remove(item));
                            },
                          ),
                        ],
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 10),
                CustomTextField(
                  controller: _checklistController,
                  hint: 'Add an action checklist item...',
                  prefixIcon: Icons.add_task_rounded,
                  suffix: IconButton(
                    icon: Icon(Icons.add_circle_rounded, color: activeAccent),
                    onPressed: _addChecklistItem,
                  ),
                  fillColor: isDark
                      ? const Color(0xFF1A1F2C)
                      : const Color(0xFFF1F5F9),
                  borderColor: Colors.transparent,
                  focusedBorderColor: activeAccent,
                  borderRadius: BorderRadius.circular(14),
                  borderWidth: 1.0,
                  focusedBorderWidth: 1.8,
                  onSubmitted: (_) => _addChecklistItem(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 100),
        ],
      ),
    );
  }

  // ----------------------------------------------------
  // GORGEOUS FLOATING GLASSMORPHIC OPTION BAR
  // ----------------------------------------------------
  Widget _buildAccessoryToolbar({
    required BuildContext context,
    required Color activeAccent,
    required bool isDark,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isDark
                ? colorScheme.surface.withValues(alpha: 0.94)
                : Colors.white.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: activeAccent.withValues(alpha: 0.3),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: activeAccent.withValues(alpha: isDark ? 0.22 : 0.12),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: constraints.maxWidth),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      // 1. Media Picker with badge
                      _buildDockButton(
                        icon: Icons.perm_media_outlined,
                        activeIcon: Icons.perm_media_rounded,
                        tooltip: 'Attach Media',
                        count: _mediaUrls.length,
                        activeColor: activeAccent,
                        onTap: _openMediaPicker,
                        isDark: isDark,
                      ),

                      // 2. Sketch & Draw Canvas
                      _buildDockButton(
                        icon: Icons.draw_outlined,
                        activeIcon: Icons.draw_rounded,
                        tooltip: 'Sketch & Draw',
                        count: 0,
                        activeColor: activeAccent,
                        onTap: _openSketchCanvas,
                        isDark: isDark,
                      ),

                      // 3. Checklist with badge
                      _buildDockButton(
                        icon: Icons.check_box_outlined,
                        activeIcon: Icons.check_box_rounded,
                        tooltip: 'Checklist',
                        count: _checklist.length,
                        activeColor: activeAccent,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _addChecklistItem();
                        },
                        isDark: isDark,
                      ),

                      // 4. Tags with badge
                      _buildDockButton(
                        icon: Icons.tag_rounded,
                        activeIcon: Icons.tag_rounded,
                        tooltip: 'Tags',
                        count: _tags.length,
                        activeColor: activeAccent,
                        onTap: _openTagsManager,
                        isDark: isDark,
                      ),

                      // 5. Palette Theme with active color dot
                      InkWell(
                        onTap: _openColorPicker,
                        borderRadius: BorderRadius.circular(20),
                        child: Tooltip(
                          message: 'Note Theme & Color',
                          child: Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: activeAccent.withValues(alpha: 0.14),
                              border: Border.all(
                                color: activeAccent.withValues(alpha: 0.5),
                                width: 1.5,
                              ),
                            ),
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: activeAccent,
                                boxShadow: [
                                  BoxShadow(
                                    color: activeAccent.withValues(alpha: 0.5),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      // 6. Nova AI Pill Button with Gradient
                      InkWell(
                        onTap: _openNovaAiCopilot,
                        borderRadius: BorderRadius.circular(22),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF00F2FE), Color(0xFF8B5CF6)],
                            ),
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFF00F2FE,
                                ).withValues(alpha: 0.35),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.auto_awesome,
                                color: Colors.white,
                                size: 16,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Nova AI',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDockButton({
    required IconData icon,
    required IconData activeIcon,
    required String tooltip,
    required int count,
    required Color activeColor,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    final hasItems = count > 0;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Tooltip(
        message: tooltip,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: hasItems
                ? activeColor.withValues(alpha: 0.15)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                hasItems ? activeIcon : icon,
                size: 22,
                color: hasItems
                    ? activeColor
                    : (isDark ? Colors.white70 : Colors.black87),
              ),
              if (hasItems)
                Positioned(
                  top: -4,
                  right: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: activeColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    constraints: const BoxConstraints(minWidth: 14),
                    child: Text(
                      '$count',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // ACADEMIC CURRICULUM LINKING WIDGETS
  // ============================================================
  Widget _buildCurriculumBadge(
    BuildContext context,
    Color activeAccent,
    bool isDark,
  ) {
    List<StudySubjectModel> subjects = [];
    try {
      subjects = context.read<StudyLibraryProvider>().subjects;
    } catch (_) {}
    StudySubjectModel? subject;
    if (_selectedSubjectId != null && subjects.isNotEmpty) {
      try {
        subject = subjects.firstWhere((s) => s.id == _selectedSubjectId);
      } catch (_) {}
    }
    final subjectName =
        subject?.name ?? (_selectedSubjectId != null ? 'Linked Subject' : null);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: activeAccent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: activeAccent.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.school_rounded, size: 14, color: activeAccent),
          const SizedBox(width: 6),
          if (subjectName != null) ...[
            Text(
              subjectName,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: activeAccent,
              ),
            ),
          ],
          if (_chapterTitle.isNotEmpty) ...[
            if (subjectName != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 12,
                  color: activeAccent.withValues(alpha: 0.6),
                ),
              ),
            Flexible(
              child: Text(
                _chapterTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ),
          ],
          if (_topicTitle.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 12,
                color: activeAccent.withValues(alpha: 0.6),
              ),
            ),
            Flexible(
              child: Text(
                _topicTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: activeAccent,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCurriculumHierarchyCard(
    BuildContext context,
    Color activeAccent,
    bool isDark,
  ) {
    List<StudySubjectModel> subjects = [];
    try {
      subjects = context.watch<StudyLibraryProvider>().subjects;
    } catch (_) {
      try {
        subjects = context.read<StudyLibraryProvider>().subjects;
      } catch (_) {}
    }

    StudySubjectModel? linkedSubject;
    if (_selectedSubjectId != null && subjects.isNotEmpty) {
      try {
        linkedSubject = subjects.firstWhere((s) => s.id == _selectedSubjectId);
      } catch (_) {}
    }

    final hasLink = linkedSubject != null || _chapterTitle.isNotEmpty;
    final cardBg = isDark
        ? Theme.of(context).colorScheme.surface
        : Colors.white;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasLink
              ? activeAccent.withValues(alpha: 0.3)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.08)),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: activeAccent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.school_rounded, size: 16, color: activeAccent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: () => _openCurriculumPickerBottomSheet(context),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasLink
                          ? (linkedSubject?.name ?? 'Linked Subject')
                          : 'Curriculum Placement',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: hasLink
                            ? (isDark ? Colors.white : Colors.black87)
                            : (isDark ? Colors.white60 : Colors.black54),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasLink
                          ? [
                              if (_chapterTitle.isNotEmpty) _chapterTitle,
                              if (_topicTitle.isNotEmpty) _topicTitle,
                            ].join(' ➔ ')
                          : 'Tap to link with Subject, Chapter & Topic',
                      style: TextStyle(
                        fontSize: 11,
                        color: hasLink
                            ? activeAccent
                            : (isDark ? Colors.white38 : Colors.black38),
                        fontWeight: hasLink
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (hasLink)
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 16),
              color: isDark ? Colors.white54 : Colors.black54,
              tooltip: 'Clear link',
              onPressed: () {
                setState(() {
                  _selectedSubjectId = null;
                  _chapterTitle = '';
                  _topicTitle = '';
                });
              },
            )
          else
            IconButton(
              icon: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: activeAccent,
              ),
              tooltip: 'Link Curriculum',
              onPressed: () => _openCurriculumPickerBottomSheet(context),
            ),
        ],
      ),
    );
  }

  Future<void> _openCurriculumPickerBottomSheet(BuildContext context) async {
    HapticFeedback.selectionClick();
    final result = await LinkCurriculumNoteBottomSheet.show(
      context,
      initialSubjectId: _selectedSubjectId,
      initialChapterTitle: _chapterTitle,
      initialTopicTitle: _topicTitle,
    );

    if (!mounted || result == null) return;
    setState(() {
      if (result.isCleared) {
        _selectedSubjectId = null;
        _chapterTitle = '';
        _topicTitle = '';
      } else {
        _selectedSubjectId = result.subjectId;
        _chapterTitle = result.chapterTitle ?? '';
        _topicTitle = result.topicTitle ?? '';
      }
    });
  }
}
