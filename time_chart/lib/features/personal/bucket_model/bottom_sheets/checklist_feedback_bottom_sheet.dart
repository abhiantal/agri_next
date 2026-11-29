// lib/features/personal/bucket_model/widgets/checklist_feedback_add_dialog.dart

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/media_picker.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/bucket_model/providers/bucket_provider.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/studybook/bottom_sheets/study_note_picker_bottom_sheet.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart';

/// Dialog bottom sheet for adding feedback when progressing on or completing a checklist item
class ChecklistFeedbackAddDialog extends StatefulWidget {
  final BucketModel bucket;
  final ChecklistItem item;
  final int itemIndex;

  const ChecklistFeedbackAddDialog({
    super.key,
    required this.bucket,
    required this.item,
    required this.itemIndex,
  });

  static Future<bool?> show(
    BuildContext context,
    BucketModel bucket,
    ChecklistItem item,
    int itemIndex,
  ) {
    final currentUid = Supabase.instance.client.auth.currentUser?.id;
    if (bucket.userId.isNotEmpty &&
        currentUid != null &&
        bucket.userId != currentUid) {
      AppSnackbar.error('Only the owner can add feedback to this bucket item');
      return Future.value(false);
    }
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ChecklistFeedbackAddDialog(
        bucket: bucket,
        item: item,
        itemIndex: itemIndex,
      ),
    );
  }

  @override
  State<ChecklistFeedbackAddDialog> createState() =>
      _ChecklistFeedbackAddDialogState();
}

class _ChecklistFeedbackAddDialogState
    extends State<ChecklistFeedbackAddDialog> {
  final _formKey = GlobalKey<FormState>();
  final _feedbackController = TextEditingController();
  final _keyLearningsController = TextEditingController();
  final _challengesController = TextEditingController();

  final List<File> _selectedFiles = [];
  final List<NoteModel> _attachedNotes = [];
  bool _isSaving = false;
  bool _markItemCompleted = true;

  // AI verification result (live)
  bool? _aiVerified;
  String? _aiFeedbackMessage;

  @override
  void dispose() {
    _feedbackController.dispose();
    _keyLearningsController.dispose();
    _challengesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    final accentColor = CardColorHelper.getProgressColor(
      widget.bucket.metadata.progress.toInt(),
    );
    final isLocked = widget.bucket.isLocked;

    return Container(
      height: screenHeight * 0.9,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          StandardBottomSheetHeader(
            title: widget.item.task.isNotEmpty
                ? widget.item.task
                : 'Checklist Item',
            subtitle: isLocked
                ? 'Item Locked'
                : 'Bucket Goal Check-in & Review',
            icon: isLocked
                ? Icons.lock_outline_rounded
                : Icons.check_circle_outline_rounded,
            showDragHandle: true,
          ),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: _buildContent(theme, accentColor, isLocked),
                ),
              ),
            ),
          ),
          _buildFooter(theme, accentColor, isLocked),
        ],
      ),
    );
  }

  Widget _buildContent(ThemeData theme, Color accentColor, bool isLocked) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Previous feedbacks section (compact)
        if (widget.item.feedbacks.isNotEmpty) ...[
          _SectionHeader(
            title: 'Previous Feedback',
            icon: Icons.history_rounded,
            count: widget.item.feedbacks.length,
            accentColor: accentColor,
          ),
          const SizedBox(height: 12),
          ...widget.item.feedbacks.reversed
              .take(3)
              .map((f) => _CompactFeedbackTile(feedback: f, theme: theme)),
          if (widget.item.feedbacks.length > 3)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '+ ${widget.item.feedbacks.length - 3} more',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: accentColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const Divider(height: 32),
        ],

        // Completion status toggle
        _buildCompletionToggle(theme, accentColor),

        // New feedback form
        _SectionHeader(
          title: 'Share Your Experience',
          icon: Icons.edit_note_rounded,
          accentColor: accentColor,
        ),
        const SizedBox(height: 8),
        Text(
          'Add details about your progress, challenges, or lessons learned.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 20),

        // Main feedback
        CustomTextField(
          controller: _feedbackController,
          label: 'Feedback *',
          hint: 'How did it go? What did you learn?',
          prefixIcon: Icons.comment_outlined,
          maxLines: 4,
          minLines: 2,
          maxLength: 800,
          enabled: !isLocked,
          validator: (value) {
            if (_selectedFiles.isEmpty &&
                _attachedNotes.isEmpty &&
                _feedbackController.text.isEmpty &&
                _keyLearningsController.text.isEmpty &&
                _challengesController.text.isEmpty) {
              return 'Please add feedback, attach a note, or add media';
            }
            return null;
          },
        ),
        const SizedBox(height: 20),

        // Key Learnings
        CustomTextField(
          controller: _keyLearningsController,
          label: 'Key Learnings (Optional)',
          hint: 'What new insights or skills did you gain?',
          prefixIcon: Icons.lightbulb_outline_rounded,
          maxLines: 2,
          maxLength: 200,
          enabled: !isLocked,
        ),
        const SizedBox(height: 16),

        // Challenges Faced
        CustomTextField(
          controller: _challengesController,
          label: 'Challenges Faced (Optional)',
          hint: 'What obstacles did you overcome?',
          prefixIcon: Icons.warning_amber_rounded,
          maxLines: 2,
          maxLength: 200,
          enabled: !isLocked,
        ),
        const SizedBox(height: 24),

        // Media section
        _buildMediaSection(theme, accentColor, isLocked),

        // AI verification preview (show if enabled)
        if (_aiVerified != null) ...[
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (_aiVerified == true ? Colors.green : Colors.orange)
                  .withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: (_aiVerified == true ? Colors.green : Colors.orange)
                    .withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _aiVerified == true
                      ? Icons.verified_rounded
                      : Icons.info_outline_rounded,
                  color: _aiVerified == true ? Colors.green : Colors.orange,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _aiFeedbackMessage ??
                        (_aiVerified == true
                            ? 'AI verification passed.'
                            : 'AI verification note.'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMediaSection(ThemeData theme, Color accentColor, bool isLocked) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.photo_library_outlined, size: 20, color: accentColor),
            const SizedBox(width: 8),
            Text(
              'Attachments',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            if (_selectedFiles.isNotEmpty)
              Chip(
                label: Text('${_selectedFiles.length}'),
                visualDensity: VisualDensity.compact,
                backgroundColor: theme.colorScheme.secondaryContainer,
                labelStyle: TextStyle(
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_selectedFiles.isEmpty)
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: isLocked ? null : _pickMedia,
              child: Container(
                height: 80,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.3),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_photo_alternate_rounded,
                      color: accentColor,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Add Images or Videos',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          EnhancedMediaDisplay(
            mediaFiles: _selectedFiles
                .map((f) => EnhancedMediaFile.fromFile(file: f))
                .toList(),
            config: const MediaDisplayConfig(
              layoutMode: MediaLayoutMode.carousel,
              mediaBucket: MediaBucket.bucketMedia,
              allowDelete: true,
              feedbackNumber: 1,
            ),
            onDelete: (id) {
              setState(() => _selectedFiles.removeWhere((f) => f.path == id));
            },
            onAddMedia: isLocked ? null : _pickMedia,
          ),

        if (_attachedNotes.isNotEmpty) ...[
          const SizedBox(height: 12),
          ..._attachedNotes.map(
            (note) => FeedbackNoteDocumentCard(
              documentUrl: note.documentUrl ?? '',
              isReadOnly: false,
              onRemove: isLocked
                  ? null
                  : () {
                      setState(() => _attachedNotes.remove(note));
                    },
            ),
          ),
        ],

        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: isLocked ? null : _pickMedia,
                icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
                label: Text(_selectedFiles.isEmpty ? 'Add Media' : 'Add More'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: isLocked ? null : _attachStudyNote,
                icon: const Icon(Icons.menu_book_rounded, size: 18),
                label: const Text('Attach Study Note'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF6366F1),
                  side: BorderSide(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCompletionToggle(ThemeData theme, Color accentColor) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: _markItemCompleted
            ? accentColor.withValues(alpha: 0.08)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _markItemCompleted
              ? accentColor.withValues(alpha: 0.4)
              : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: SwitchListTile.adaptive(
          value: _markItemCompleted,
          onChanged: (val) => setState(() => _markItemCompleted = val),
          activeTrackColor: accentColor,
          secondary: Icon(
            _markItemCompleted
                ? Icons.check_circle_rounded
                : Icons.pending_actions_rounded,
            color: _markItemCompleted
                ? accentColor
                : theme.colorScheme.onSurfaceVariant,
          ),
          title: Text(
            _markItemCompleted
                ? 'Mark Milestone Completed'
                : 'Save Note (In-Progress)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            _markItemCompleted
                ? 'Marks item done and executes single-run AI evaluation & Item Insights.'
                : 'Saves intermediate progress note without marking done or calling AI.',
            style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(ThemeData theme, Color accentColor, bool isLocked) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _isSaving
                    ? null
                    : () => Navigator.pop(context, false),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  side: BorderSide(color: accentColor.withValues(alpha: 0.5)),
                ),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: _isSaving ? null : _saveAndComplete,
                icon: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: FuturisticLoadingIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      )
                    : const Icon(Icons.check_circle_rounded, size: 20),
                label: Text(
                  _isSaving
                      ? 'Saving & Verifying...'
                      : (_markItemCompleted
                            ? (widget.item.done
                                  ? 'Update & Verify'
                                  : 'Complete Task')
                            : 'Save Progress Note'),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickMedia() async {
    try {
      final newFiles = await EnhancedMediaPicker.pickMultipleMedia(
        context,
        config: const MediaPickerConfig(
          allowCamera: true,
          allowGallery: true,
          allowImage: true,
          allowVideo: true,
          allowAudio: true,
          allowDocument: true,
          autoCompress: false,
        ),
        maxFiles: 10 - _selectedFiles.length,
      );
      if (newFiles.isNotEmpty && mounted) {
        setState(() {
          _selectedFiles.addAll(newFiles.map((x) => File(x.path)));
        });
      }
    } catch (e) {
      logE('Error picking media: $e');
      if (mounted) AppSnackbar.error('Failed to pick media');
    }
  }

  Future<void> _attachStudyNote() async {
    try {
      final note = await StudyNotePickerBottomSheet.show(
        context,
        alreadySelectedNoteIds: _attachedNotes.map((n) => n.id).toList(),
      );
      if (note != null && mounted) {
        setState(() {
          _attachedNotes.add(note);
        });
      }
    } catch (e) {
      logE('Error attaching study note', error: e);
      if (mounted) AppSnackbar.error('Failed to attach note');
    }
  }

  Future<void> _saveAndComplete() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;
    if (widget.bucket.isLocked) {
      AppSnackbar.error('Bucket is locked. No updates allowed.');
      return;
    }

    final provider = context.read<BucketProvider>();

    try {
      setState(() => _isSaving = true);

      // We will upload media in the background
      final String feedbackId = DateTime.now().millisecondsSinceEpoch
          .toString();
      final userId = Supabase.instance.client.auth.currentUser?.id;
      final feedbackNumber = 'feedback-${widget.item.feedbacks.length + 1}';

      List<ChecklistFeedbackMedia> initialMedia = [];
      Map<File, String> uploadMap = {}; // mapping file to target path

      if (_selectedFiles.isNotEmpty && userId != null) {
        final entries = await Future.wait(
          _selectedFiles.map((localFile) async {
            final finalMediaUrl = await UniversalMediaService()
                .predictStoragePath(
                  file: localFile,
                  bucket: MediaBucket.bucketMedia,
                  customPath: '${widget.bucket.id}/$feedbackNumber',
                );
            return MapEntry(localFile, finalMediaUrl);
          }),
        );
        for (final entry in entries) {
          uploadMap[entry.key] = entry.value;
          UniversalMediaService().primeLocalCache(entry.value, entry.key.path);
          initialMedia.add(
            ChecklistFeedbackMedia(
              type: _guessMimeType(entry.key.path),
              url: entry.value,
            ),
          );
        }
      }

      for (final note in _attachedNotes) {
        if (note.documentUrl != null && note.documentUrl!.isNotEmpty) {
          initialMedia.add(
            ChecklistFeedbackMedia(
              type: 'application/pdf',
              url: note.documentUrl!,
            ),
          );
        }
      }

      // 2. Prepare content
      final keyLearnings = _keyLearningsController.text.trim().isNotEmpty
          ? _keyLearningsController.text
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList()
          : <String>[];
      final challenges = _challengesController.text.trim().isNotEmpty
          ? _challengesController.text
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList()
          : <String>[];

      final content = ChecklistFeedbackContent(
        feedbackText: _feedbackController.text.trim(),
        mediaUrls: initialMedia, // Starts with local path
        keyLearnings: keyLearnings,
        challengesFaced: challenges,
      );

      // 3. Create feedback object immediately
      final newFeedback = ChecklistFeedback(
        id: feedbackId,
        timestamp: DateTime.now(),
        content: content,
        isAiVerified: null, // Pending AI verification
        aiFeedback: null,
      );

      // 4. Save via provider (which handles AI verification asynchronously)
      final success = await provider.addFeedbackToItem(
        bucketId: widget.bucket.id,
        itemId: widget.item.id,
        feedback: newFeedback,
        markItemCompleted: _markItemCompleted,
      );

      if (success) {
        if (mounted) {
          Navigator.pop(context, true);
        }

        // 5. Upload media in background and update silently
        if (uploadMap.isNotEmpty) {
          for (final entry in uploadMap.entries) {
            unawaited(
              UniversalMediaService().uploadSingle(
                file: entry.key,
                bucket: MediaBucket.bucketMedia,
                exactStoragePath: entry.value,
              ),
            );
          }
        }
      } else {
        throw Exception('Failed to persist feedback');
      }
    } catch (e, stackTrace) {
      logE(
        'Error completing task feedback: $e',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        AppSnackbar.error('Failed to save feedback. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  String _guessMimeType(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('.jpg') ||
        lower.contains('.jpeg') ||
        lower.contains('.png') ||
        lower.contains('.webp')) {
      return 'image';
    }
    if (lower.contains('.mp4') ||
        lower.contains('.mov') ||
        lower.contains('.avi')) {
      return 'video';
    }
    if (lower.contains('.mp3') || lower.contains('.wav')) return 'audio';
    return 'file';
  }
}

// ==================== Helper Widgets ====================

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final int? count;
  final Color accentColor;

  const _SectionHeader({
    required this.title,
    required this.icon,
    this.count,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: accentColor),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        if (count != null) ...[
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              count.toString(),
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CompactFeedbackTile extends StatelessWidget {
  final ChecklistFeedback feedback;
  final ThemeData theme;

  const _CompactFeedbackTile({required this.feedback, required this.theme});

  @override
  Widget build(BuildContext context) {
    final isVerified = feedback.isAiVerified ?? false;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isVerified ? Icons.verified_rounded : Icons.note_alt_rounded,
                size: 14,
                color: isVerified
                    ? Colors.green
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  feedback.content.feedbackText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
              Text(
                DateFormat('MMM d').format(feedback.timestamp),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (feedback.content.mediaUrls.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.image_outlined,
                    size: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${feedback.content.mediaUrls.length} media',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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
