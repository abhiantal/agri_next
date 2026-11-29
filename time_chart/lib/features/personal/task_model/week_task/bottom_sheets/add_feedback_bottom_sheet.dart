// lib/features/personal/task_model/week_task/create_post_screens/add_feedback_screen.dart

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/media_picker.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/providers/week_task_provider.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/studybook/bottom_sheets/study_note_picker_bottom_sheet.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart';

class WeeklyFeedbackAddDialog extends StatefulWidget {
  final WeekTaskModel task;
  final DateTime selectedDate;

  const WeeklyFeedbackAddDialog({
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
    required WeekTaskModel task,
    required DateTime selectedDate,
  }) {
    final currentUid = _safeCurrentUserId();
    if (task.userId != null &&
        task.userId!.isNotEmpty &&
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
          WeeklyFeedbackAddDialog(task: task, selectedDate: selectedDate),
    );
  }

  @override
  State<WeeklyFeedbackAddDialog> createState() =>
      _WeeklyFeedbackAddDialogState();
}

class _WeeklyFeedbackAddDialogState extends State<WeeklyFeedbackAddDialog> {
  final _formKey = GlobalKey<FormState>();
  final _feedbackController = TextEditingController();
  final _keyLearningsController = TextEditingController();
  final _challengesController = TextEditingController();
  final UniversalMediaService mediaService = UniversalMediaService();

  final List<File> _selectedFiles = [];
  final List<NoteModel> _attachedNotes = [];
  bool _isSaving = false;
  bool _markDayCompleted = false;

  bool? _aiVerified;
  String? _aiFeedbackMessage;

  @override
  void dispose() {
    _feedbackController.dispose();
    _keyLearningsController.dispose();
    _challengesController.dispose();
    super.dispose();
  }

  String get _dayName => DateFormat('EEEE').format(widget.selectedDate);

  bool _isSubmissionAllowed() {
    final dayName = _dayName.toLowerCase();
    final isScheduled = (widget.task.timeline?.scheduledDays ?? []).any(
      (d) => d.toLowerCase() == dayName,
    );
    final isCompleted = widget.task.indicators?.status == 'completed';
    if (!isScheduled || isCompleted) return false;

    // Daily feedback window only between start and end time
    return widget.task.isWithinDailyWindow(widget.selectedDate);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    // Pick an accent color based on status or progress, for now use a default theme color
    final accentColor = theme.colorScheme.primary;
    final isAllowed = _isSubmissionAllowed();

    return Container(
      height: screenHeight * 0.9,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          StandardBottomSheetHeader(
            title: widget.task.aboutTask?.taskName ?? 'Week Task',
            subtitle: !isAllowed
                ? 'Feedback Disabled'
                : 'Weekly Check-in & Review',
            icon: !isAllowed
                ? Icons.lock_outline_rounded
                : Icons.task_alt_rounded,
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
        const SizedBox(height: 20),

        _buildCompletionToggle(theme, accentColor),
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

  Widget _buildCompletionToggle(ThemeData theme, Color accentColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _markDayCompleted
            ? accentColor.withValues(alpha: 0.08)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _markDayCompleted
              ? accentColor.withValues(alpha: 0.4)
              : theme.dividerColor.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _markDayCompleted
                  ? accentColor.withValues(alpha: 0.2)
                  : theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _markDayCompleted
                  ? Icons.check_circle_rounded
                  : Icons.timelapse_rounded,
              color: _markDayCompleted
                  ? accentColor
                  : theme.colorScheme.onSurfaceVariant,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Complete Session for Today',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _markDayCompleted
                      ? 'Finalizes today\'s session. Triggers single-run AI evaluation and generates Day Insights.'
                      : 'Logs intermediate checkpoint. Today\'s session remains active and in-progress.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.8,
                    ),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: _markDayCompleted,
            onChanged: (val) {
              setState(() => _markDayCompleted = val);
            },
            activeTrackColor: accentColor,
          ),
        ],
      ),
    );
  }

  Widget _buildDateStatusBanner(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isLocked,
  ) {
    Color bannerColor = colorScheme.error;
    IconData bannerIcon = Icons.event_busy_rounded;
    String bannerText = 'This day is not scheduled for this task.';

    final dayName = _dayName.toLowerCase();
    final isScheduled = (widget.task.timeline?.scheduledDays ?? []).any(
      (d) => d.toLowerCase() == dayName,
    );

    if (widget.task.indicators?.status == 'completed') {
      bannerColor = colorScheme.tertiary;
      bannerIcon = Icons.check_circle_rounded;
      bannerText = 'Task completed. Feedback is disabled.';
    } else if (isScheduled) {
      if (widget.task.isDayBeforeStartTime(widget.selectedDate)) {
        bannerColor = Colors.orange;
        bannerIcon = Icons.schedule_rounded;
        bannerText =
            'Session window not open yet. Feedback allowed between ${widget.task.timeline?.dailyTimeSlot?.startTime ?? "scheduled time"} and ${widget.task.timeline?.dailyTimeSlot?.endTime ?? "end time"}.';
      } else if (widget.task.isDayPastEndTime(widget.selectedDate)) {
        bannerColor = colorScheme.error;
        bannerIcon = Icons.lock_clock_rounded;
        bannerText =
            'Session has ended. Feedback window closed at ${widget.task.timeline?.dailyTimeSlot?.endTime ?? "end time"}.';
      }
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
              mediaBucket: MediaBucket.weeklyTaskMedia,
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
          bucket: MediaBucket.weeklyTaskMedia,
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
      if (newFiles.isNotEmpty && mounted) {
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
    if (!_isSubmissionAllowed()) {
      AppSnackbar.error('Feedback not allowed');
      return;
    }

    setState(() => _isSaving = true);
    HapticFeedback.mediumImpact();

    try {
      // Create feedback content from fields (combining them for now)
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

      final provider = context.read<WeekTaskProvider>();
      final userId = WeeklyFeedbackAddDialog._safeCurrentUserId();

      Map<File, String> uploadMap = {};
      if (_selectedFiles.isNotEmpty && userId != null) {
        final futures = _selectedFiles.map((localFile) async {
          final finalMediaUrl = await mediaService.predictStoragePath(
            file: localFile,
            bucket: MediaBucket.weeklyTaskMedia,
            customPath:
                '${widget.task.id ?? ''}/feedback-${widget.task.totalFeedbacks + 1}',
          );
          return MapEntry(localFile, finalMediaUrl);
        }).toList();

        final results = await Future.wait(futures);
        for (final entry in results) {
          uploadMap[entry.key] = entry.value;
          mediaService.primeLocalCache(entry.value, entry.key.path);
        }
      }
      final allMediaPaths = [
        ...uploadMap.values,
        ..._attachedNotes
            .map((n) => n.documentUrl)
            .where((u) => u != null && u.isNotEmpty),
      ];
      final mediaUrls = allMediaPaths.join(',');

      bool success = false;
      if (allMediaPaths.isNotEmpty) {
        success = await provider.addMediaFeedback(
          taskId: widget.task.id ?? '',
          date: widget.selectedDate,
          filePath: mediaUrls,
          text: combinedFeedback,
          markDayCompleted: _markDayCompleted,
        );
      } else if (combinedFeedback.isNotEmpty) {
        success = await provider.addFinalText(
          taskId: widget.task.id ?? '',
          date: widget.selectedDate,
          text: combinedFeedback,
          markDayCompleted: _markDayCompleted,
        );
      }

      if (mounted) {
        if (success) {
          HapticFeedback.heavyImpact();
          Navigator.pop(context, true);
          unawaited(provider.loadTasks());

          final totalPoints =
              (_selectedFiles.length * 5) +
              (combinedFeedback.isNotEmpty ? 10 : 0);

          AppSnackbar.success(
            _markDayCompleted
                ? 'Session completed & verified! 🎉'
                : 'Feedback checkpoint added! 📝',
            description: _markDayCompleted
                ? '+$totalPoints points earned • AI verification & Day Insights initiated'
                : '+$totalPoints points logged • Session still in progress',
          );

          if (uploadMap.isNotEmpty) {
            for (final entry in uploadMap.entries) {
              unawaited(
                mediaService.uploadSingle(
                  file: entry.key,
                  bucket: MediaBucket.weeklyTaskMedia,
                  exactStoragePath: entry.value,
                ),
              );
            }
          }
        } else {
          AppSnackbar.error(
            'Failed to add feedback',
            description:
                provider.error ?? 'Please check schedule and try again',
          );
        }
      }
    } catch (e) {
      logE('Error submitting feedback', error: e);
      if (mounted) {
        AppSnackbar.error('Failed to add feedback');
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
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}
