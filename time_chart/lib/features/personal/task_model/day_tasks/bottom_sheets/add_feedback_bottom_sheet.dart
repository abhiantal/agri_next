import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart' hide Feedback;
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/media_picker.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/studybook/bottom_sheets/study_note_picker_bottom_sheet.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart';

class DayTaskFeedbackAddDialog extends StatefulWidget {
  final DayTaskModel task;
  final DateTime selectedDate;

  const DayTaskFeedbackAddDialog({
    super.key,
    required this.task,
    required this.selectedDate,
  });

  static String? _safeCurrentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  static Future<bool?> show(
    BuildContext context, {
    required DayTaskModel task,
    required DateTime selectedDate,
  }) {
    final currentUid = _safeCurrentUserId();
    if (task.userId.isNotEmpty &&
        currentUid != null &&
        task.userId != currentUid) {
      AppSnackbar.error('Only the owner can add feedback to this task');
      return Future.value(false);
    }
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          DayTaskFeedbackAddDialog(task: task, selectedDate: selectedDate),
    );
  }

  @override
  State<DayTaskFeedbackAddDialog> createState() =>
      _DayTaskFeedbackAddDialogState();
}

class _DayTaskFeedbackAddDialogState extends State<DayTaskFeedbackAddDialog> {
  final _formKey = GlobalKey<FormState>();
  final _feedbackController = TextEditingController();
  final _keyLearningsController = TextEditingController();
  final _challengesController = TextEditingController();

  final List<File> _selectedFiles = [];
  final List<NoteModel> _attachedNotes = [];
  bool _isSaving = false;

  bool? _aiVerified;
  String? _aiFeedbackMessage;

  @override
  void dispose() {
    _feedbackController.dispose();
    _keyLearningsController.dispose();
    _challengesController.dispose();
    super.dispose();
  }

  bool get _isSubmissionAllowed {
    const nonAddableStatuses = [
      'cancelled',
      'skipped',
      'failed',
      'missed',
      'hold',
    ];
    if (nonAddableStatuses.contains(widget.task.indicators.status)) {
      return false;
    }

    final now = DateTime.now();
    final start = widget.task.timeline.startingTime;
    final taskDate = widget.task.scheduledDate;
    final endOfDay = DateTime(
      taskDate.year,
      taskDate.month,
      taskDate.day,
      23,
      59,
      59,
      999,
    );

    // 1. Locked after midnight
    if (now.isAfter(endOfDay)) return false;

    // 2. Cannot submit before task starts
    if (now.isBefore(start)) return false;

    // 3. Locked if task is completed AND past ending time
    if ((widget.task.metadata.isComplete ||
            widget.task.indicators.status == 'completed') &&
        now.isAfter(widget.task.timeline.endingTime.toLocal())) {
      return false;
    }

    return true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    // Pick an accent color based on status or progress, for now use a default theme color
    final accentColor = theme.colorScheme.primary;
    final isAllowed = _isSubmissionAllowed;

    return Container(
      height: screenHeight * 0.9,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          StandardBottomSheetHeader(
            title: widget.task.title.isNotEmpty
                ? widget.task.title
                : 'Day Task',
            subtitle: !isAllowed
                ? 'Feedback Disabled'
                : 'Daily Task Completion & Feedback',
            icon: !isAllowed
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
                  child: _buildContent(theme, accentColor, !isAllowed),
                ),
              ),
            ),
          ),
          _buildFooter(theme, accentColor, !isAllowed),
        ],
      ),
    );
  }

  Widget _buildContent(ThemeData theme, Color accentColor, bool isLocked) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isLocked)
          _buildDateStatusBanner(theme, theme.colorScheme, isLocked),
        if (isLocked) const SizedBox(height: 20),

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
              return 'Please add feedback, attach a note, or capture media';
            }
            return null;
          },
        ),
        const SizedBox(height: 20),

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

        _buildMediaSection(theme, accentColor, isLocked),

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
                      : Icons.help_outline_rounded,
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

  Widget _buildDateStatusBanner(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isLocked,
  ) {
    Color bannerColor;
    IconData bannerIcon;
    String bannerText;

    final now = DateTime.now();
    final start = widget.task.timeline.startingTime;
    final scheduledDate = widget.task.scheduledDate;
    final endOfDay = DateTime(
      scheduledDate.year,
      scheduledDate.month,
      scheduledDate.day,
      23,
      59,
      59,
      999,
    );
    final blocked =
        (widget.task.metadata.isComplete ||
            widget.task.indicators.status == 'completed') &&
        now.isAfter(widget.task.timeline.endingTime.toLocal());

    if (blocked) {
      bannerColor = colorScheme.tertiary;
      bannerIcon = Icons.check_circle_rounded;
      bannerText = 'Task completed. Feedback is disabled.';
    } else if (now.isAfter(endOfDay)) {
      bannerColor = colorScheme.error;
      bannerIcon = Icons.event_busy_rounded;
      bannerText = 'Task day ended. Feedback is locked.';
    } else if (now.isBefore(start)) {
      bannerColor = colorScheme.error;
      bannerIcon = Icons.timer_rounded;
      bannerText = 'Too early. Feedback opens at start time.';
    } else {
      bannerColor = colorScheme.error;
      bannerIcon = Icons.error_rounded;
      bannerText = 'Feedback not allowed at this time.';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            bannerColor.withValues(alpha: 0.2),
            bannerColor.withValues(alpha: 0.1),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: bannerColor.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: bannerColor.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(bannerIcon, color: bannerColor, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('EEEE, MMM d, yyyy').format(widget.selectedDate),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: bannerColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  bannerText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurface.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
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
            Expanded(
              child: Text(
                'Attachments',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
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
                      Icons.camera_alt_rounded,
                      color: accentColor,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Capture Photo or Media',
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
              mediaBucket: MediaBucket.dailyTaskMedia,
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
                icon: const Icon(Icons.camera_alt_rounded, size: 18),
                label: Text(
                  _selectedFiles.isEmpty ? 'Capture Photo' : 'Add Photo',
                ),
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
                onPressed: _isSaving || isLocked ? null : _submitFeedback,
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
                label: Text(_isSaving ? 'Saving...' : 'Save Feedback'),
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
          bucket: MediaBucket.dailyTaskMedia,
          allowCamera: true,
          allowGallery: false, // Disallow gallery images for proof-of-work
          allowImage: true,
          allowVideo: true,
          allowAudio: true,
          allowDocument: true,
          autoCompress: true,
        ),
        maxFiles: 10 - _selectedFiles.length,
      );
      if (!mounted) return;
      if (newFiles.isNotEmpty) {
        setState(() {
          _selectedFiles.addAll(newFiles.map((x) => File(x.path)));
        });
      }
    } catch (e) {
      logE('Error picking media', error: e);
      if (mounted) {
        AppSnackbar.error('Failed to pick media');
      }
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
      if (mounted) {
        AppSnackbar.error('Failed to attach note');
      }
    }
  }

  Future<void> _submitFeedback() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_isSubmissionAllowed) {
      AppSnackbar.warning(
        'Feedback locked',
        description: 'You cannot submit feedback right now.',
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final feedbackText = _feedbackController.text.trim();
      final keyLearnings = _keyLearningsController.text.trim();
      final challenges = _challengesController.text.trim();

      String combinedFeedback = feedbackText;
      if (keyLearnings.isNotEmpty) {
        combinedFeedback += '\n\nKey Learnings:\n$keyLearnings';
      }
      if (challenges.isNotEmpty) {
        combinedFeedback += '\n\nChallenges:\n$challenges';
      }

      final provider = context.read<DayTaskProvider>();
      final userId = DayTaskFeedbackAddDialog._safeCurrentUserId();

      final currentCount = widget.task.feedbackCount;
      final feedbackNumber = (currentCount + 1).toString();

      Map<File, String> uploadMap = {};
      if (_selectedFiles.isNotEmpty && userId != null) {
        final entries = await Future.wait(
          _selectedFiles.map((localFile) async {
            final finalMediaUrl = await UniversalMediaService()
                .predictStoragePath(
                  file: localFile,
                  bucket: MediaBucket.dailyTaskMedia,
                  customPath: '${widget.task.id}/feedback-$feedbackNumber',
                );
            return MapEntry(localFile, finalMediaUrl);
          }),
        );
        for (final entry in entries) {
          uploadMap[entry.key] = entry.value;
          UniversalMediaService().primeLocalCache(entry.value, entry.key.path);
        }
      }
      final mediaUrlsList = uploadMap.values.toList();
      for (final note in _attachedNotes) {
        if (note.documentUrl != null && note.documentUrl!.isNotEmpty) {
          if (!mediaUrlsList.contains(note.documentUrl)) {
            mediaUrlsList.add(note.documentUrl!);
          }
        }
      }

      final success = await provider.addFeedback(
        taskId: widget.task.id,
        feedbackText: combinedFeedback,
        mediaUrls: mediaUrlsList.isEmpty ? null : mediaUrlsList,
      );

      if (!mounted) return;

      if (success) {
        Navigator.pop(context, true);
        unawaited(provider.loadTasks());

        AppSnackbar.success(
          'Feedback Added!',
          description: 'Feedback saved successfully',
        );

        if (uploadMap.isNotEmpty) {
          for (final entry in uploadMap.entries) {
            unawaited(
              UniversalMediaService().uploadSingle(
                file: entry.key,
                bucket: MediaBucket.dailyTaskMedia,
                exactStoragePath: entry.value,
              ),
            );
          }
        }
      } else {
        final errorMsg = provider.error ?? 'Database update failed';
        if (errorMsg.contains('Please wait')) {
          AppSnackbar.warning('Media Cooldown', description: errorMsg);
        } else {
          throw Exception(errorMsg);
        }
      }
    } catch (e, stack) {
      logE('❌ Feedback submission failed', error: e, stackTrace: stack);
      if (mounted) {
        AppSnackbar.error(
          'Failed to Save Feedback',
          description: 'An error occurred while generating feedback.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accentColor;

  const _SectionHeader({
    required this.title,
    required this.icon,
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
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
        ),
      ],
    );
  }
}
