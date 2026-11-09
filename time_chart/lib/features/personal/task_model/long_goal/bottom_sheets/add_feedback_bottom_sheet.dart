// lib/features/personal/task_model/long_goal/create_post_screens/add_long_goal_feedback_screen.dart

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/providers/long_goals_provider.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/media_picker.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/studybook/bottom_sheets/study_note_picker_bottom_sheet.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart';

class LongGoalFeedbackAddDialog extends StatefulWidget {
  final String goalId;
  final String weekId;
  final DateTime feedbackDate;
  final String goalTitle;
  final String weeklyGoal;
  final DailyFeedbackEntry? existingFeedback;

  const LongGoalFeedbackAddDialog({
    super.key,
    required this.goalId,
    required this.weekId,
    required this.feedbackDate,
    required this.goalTitle,
    required this.weeklyGoal,
    this.existingFeedback,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String goalId,
    required String weekId,
    required DateTime feedbackDate,
    required String goalTitle,
    required String weeklyGoal,
    DailyFeedbackEntry? existingFeedback,
  }) {
    final currentUid = Supabase.instance.client.auth.currentUser?.id;
    try {
      final goal = context.read<LongGoalsProvider>().getGoalById(goalId);
      if (goal != null &&
          goal.userId != null &&
          goal.userId!.isNotEmpty &&
          currentUid != null &&
          goal.userId != currentUid) {
        AppSnackbar.error('Only the owner can add feedback to this goal');
        return Future.value(false);
      }
    } catch (_) {}
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => LongGoalFeedbackAddDialog(
        goalId: goalId,
        weekId: weekId,
        feedbackDate: feedbackDate,
        goalTitle: goalTitle,
        weeklyGoal: weeklyGoal,
        existingFeedback: existingFeedback,
      ),
    );
  }

  @override
  State<LongGoalFeedbackAddDialog> createState() =>
      _LongGoalFeedbackAddDialogState();
}

class _LongGoalFeedbackAddDialogState extends State<LongGoalFeedbackAddDialog> {
  final _formKey = GlobalKey<FormState>();
  final _feedbackController = TextEditingController();
  final _keyLearningsController = TextEditingController();
  final _challengesController = TextEditingController();
  final UniversalMediaService _mediaService = UniversalMediaService();

  final List<File> _selectedFiles = [];
  final List<NoteModel> _attachedNotes = [];
  bool _isSaving = false;

  late DateTime _selectedDate;
  late String _currentWeekId;
  List<DateTime> _missedDates = [];

  bool? _aiVerified;
  String? _aiFeedbackMessage;
  bool _markDayCompleted = true;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.feedbackDate;
    _currentWeekId = widget.weekId;

    if (widget.existingFeedback != null) {
      final content = widget.existingFeedback!.content;
      _feedbackController.text = content?.feedbackText ?? '';
      // We don't have keyLearnings and challengesFaced in DailyFeedbackEntry yet,
      // but if we did, we'd pre-fill them here.
    }
  }

  @override
  void dispose() {
    _feedbackController.dispose();
    _keyLearningsController.dispose();
    _challengesController.dispose();
    super.dispose();
  }

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  bool get _isPastDate => _selectedDate.isBefore(DateTime.now());

  LongGoalModel? _getGoal() {
    final provider = Provider.of<LongGoalsProvider>(context, listen: false);
    try {
      return provider.goals.firstWhere((g) => g.id == widget.goalId);
    } catch (_) {
      return null;
    }
  }

  String _getWeekIdForDate(DateTime date, LongGoalModel goal) {
    final weeks = goal.weeklyInfo?.weeks ?? [];
    for (final week in weeks) {
      final start = week.startDate != null
          ? DateTime.tryParse(week.startDate!)
          : null;
      final end = week.endDate != null
          ? DateTime.tryParse(week.endDate!)
          : null;
      if (start != null &&
          end != null &&
          date.isAfter(start.subtract(const Duration(days: 1))) &&
          date.isBefore(end.add(const Duration(days: 1)))) {
        return week.weekId ?? 'week_${week.weekNumber}';
      }
    }
    final start = goal.timeline?.startDate != null
        ? DateTime.parse(goal.timeline!.startDate!)
        : DateTime.now();
    final diff = date.difference(start).inDays;
    final weekNumber = (diff ~/ 7) + 1;
    return 'week_$weekNumber';
  }

  List<DateTime> _getMissedDates(LongGoalModel goal) {
    final missed = <DateTime>[];
    final start = goal.timeline?.startDate != null
        ? DateTime.parse(goal.timeline!.startDate!)
        : DateTime.now().subtract(const Duration(days: 30));
    final end = goal.timeline?.endDate != null
        ? DateTime.parse(goal.timeline!.endDate!)
        : DateTime.now();
    final today = DateTime.now();
    final workingDays = goal.timeline?.workingDays ?? [];

    var current = DateTime(start.year, start.month, start.day);
    while (!current.isAfter(end) && !current.isAfter(today)) {
      final dayName = DateFormat('EEEE').format(current);
      final isScheduled =
          workingDays.isEmpty ||
          workingDays.any((d) => d.toLowerCase() == dayName.toLowerCase());
      if (isScheduled) {
        final hasFeedback = _hasFeedbackForDate(goal, current);
        if (!hasFeedback) {
          missed.add(current);
        }
      }
      current = current.add(const Duration(days: 1));
    }
    return missed;
  }

  bool _hasFeedbackForDate(LongGoalModel goal, DateTime date) {
    final logs = goal.feedback?.weeklyLogs ?? [];
    for (final week in logs) {
      for (final day in week.dailyFeedbacks ?? []) {
        if (day.feedbackDate != null) {
          final fbDate = DateTime.tryParse(day.feedbackDate!);
          if (fbDate != null &&
              fbDate.year == date.year &&
              fbDate.month == date.month &&
              fbDate.day == date.day) {
            return true;
          }
        }
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    final goal = _getGoal();
    if (goal != null && _missedDates.isEmpty) {
      _missedDates = _getMissedDates(goal);
    }

    // Pick an accent color based on status or progress, for now use a default theme color
    final accentColor = theme.colorScheme.primary;

    return Container(
      height: screenHeight * 0.9,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          StandardBottomSheetHeader(
            title: widget.goalTitle.isNotEmpty ? widget.goalTitle : 'Long Goal',
            subtitle: 'Milestone Progress & Goal Feedback',
            icon: Icons.flag_rounded,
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
                  child: _buildContent(theme, accentColor, goal),
                ),
              ),
            ),
          ),
          _buildFooter(theme, accentColor),
        ],
      ),
    );
  }

  Widget _buildContent(
    ThemeData theme,
    Color accentColor,
    LongGoalModel? goal,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildDateSelector(theme, goal),
        const SizedBox(height: 20),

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

        CustomTextField(
          controller: _keyLearningsController,
          label: 'Key Learnings (Optional)',
          hint: 'What new insights or skills did you gain?',
          prefixIcon: Icons.lightbulb_outline_rounded,
          maxLines: 2,
          maxLength: 200,
        ),
        const SizedBox(height: 16),

        CustomTextField(
          controller: _challengesController,
          label: 'Challenges Faced (Optional)',
          hint: 'What obstacles did you overcome?',
          prefixIcon: Icons.warning_amber_rounded,
          maxLines: 2,
          maxLength: 200,
        ),
        const SizedBox(height: 24),

        _buildMediaSection(theme, accentColor),

        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.3,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _markDayCompleted
                  ? Colors.green.withValues(alpha: 0.4)
                  : theme.dividerColor.withValues(alpha: 0.2),
            ),
          ),
          child: SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Complete Day Session',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: _markDayCompleted ? Colors.green : null,
              ),
            ),
            subtitle: Text(
              _markDayCompleted
                  ? 'Finalizing daily session. AI evaluation & Day Insights will run once.'
                  : 'Logging an intermediate progress checkpoint. Day remains in progress.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                fontSize: 12,
              ),
            ),
            value: _markDayCompleted,
            activeTrackColor: Colors.green,
            onChanged: (val) {
              setState(() => _markDayCompleted = val);
            },
          ),
        ),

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

  Widget _buildDateSelector(ThemeData theme, LongGoalModel? goal) {
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final startDate = goal?.timeline?.startDate != null
        ? DateTime.tryParse(goal!.timeline!.startDate!) ??
              DateTime.now().subtract(const Duration(days: 365))
        : DateTime.now().subtract(const Duration(days: 365));

    final firstDate = startDate.isBefore(DateTime.now())
        ? startDate
        : DateTime.now().subtract(const Duration(days: 1));

    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: _selectedDate,
          firstDate: firstDate,
          lastDate: DateTime.now(),
          selectableDayPredicate: (DateTime date) {
            // Allow if it's the currently selected date (e.g. editing existing feedback)
            if (date.year == _selectedDate.year &&
                date.month == _selectedDate.month &&
                date.day == _selectedDate.day) {
              return true;
            }
            // Allow if it's in the missed dates list
            return _missedDates.any(
              (d) =>
                  d.year == date.year &&
                  d.month == date.month &&
                  d.day == date.day,
            );
          },
        );
        if (picked != null && picked != _selectedDate) {
          if (_selectedFiles.isNotEmpty) {
            setState(() {
              _selectedFiles.clear();
            });
          }
          setState(() {
            _selectedDate = picked;
            if (goal != null) _currentWeekId = _getWeekIdForDate(picked, goal);
            _feedbackController.clear();
          });
        }
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isDark
              ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.3)
              : colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_month_rounded,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Log Date',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _isToday
                        ? 'Today'
                        : DateFormat('EEE, MMM d, yyyy').format(_selectedDate),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: _isToday
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: _isToday
                          ? const Color(0xFF10B981)
                          : colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_drop_down_rounded,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMediaSection(ThemeData theme, Color accentColor) {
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
              onTap: _pickMedia,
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
              mediaBucket: MediaBucket.longGoalsMedia,
              allowDelete: true,
              feedbackNumber: 1,
            ),
            onDelete: (id) {
              setState(() => _selectedFiles.removeWhere((f) => f.path == id));
            },
            onAddMedia: _pickMedia,
          ),

        if (_attachedNotes.isNotEmpty) ...[
          const SizedBox(height: 12),
          ..._attachedNotes.map(
            (note) => FeedbackNoteDocumentCard(
              documentUrl: note.documentUrl ?? '',
              isReadOnly: false,
              onRemove: () {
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
                onPressed: _pickMedia,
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
                onPressed: _attachStudyNote,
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

  Widget _buildFooter(ThemeData theme, Color accentColor) {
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
                      ? 'Saving...'
                      : (widget.existingFeedback != null
                            ? 'Update Feedback'
                            : 'Save Feedback'),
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
          bucket: MediaBucket.longGoalsMedia,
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
      if (newFiles.isNotEmpty) {
        setState(() {
          _selectedFiles.addAll(newFiles.map((x) => File(x.path)));
        });
      }
    } catch (e) {
      ErrorHandler.showErrorSnackbar('Failed to pick media');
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
      ErrorHandler.showErrorSnackbar('Failed to attach note');
    }
  }

  Future<void> _saveAndComplete() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_isToday && !_isPastDate) {
      ErrorHandler.showErrorSnackbar(
        'You can only add feedback for today or past dates',
        title: 'Invalid Date',
      );
      return;
    }

    final provider = Provider.of<LongGoalsProvider>(context, listen: false);
    final goal = _getGoal();
    if (goal == null) return;

    try {
      setState(() => _isSaving = true);

      Map<File, String> uploadMap = {};
      List<MediaUrl> mediaObjects = [];
      final userId = Supabase.instance.client.auth.currentUser?.id;

      if (_selectedFiles.isNotEmpty && userId != null) {
        int feedbackCount = 0;
        for (final WeeklyLog log
            in goal.feedback?.weeklyLogs ?? <WeeklyLog>[]) {
          feedbackCount = feedbackCount + (log.dailyFeedbacks?.length ?? 0);
        }
        final feedbackNumber = feedbackCount + 1;

        final entries = await Future.wait(
          _selectedFiles.map((localFile) async {
            final finalMediaUrl = await _mediaService.predictStoragePath(
              file: localFile,
              bucket: MediaBucket.longGoalsMedia,
              customPath: '${widget.goalId}/feedback-$feedbackNumber',
            );
            return MapEntry(localFile, finalMediaUrl);
          }),
        );
        for (final entry in entries) {
          uploadMap[entry.key] = entry.value;
          _mediaService.primeLocalCache(entry.value, entry.key.path);
          mediaObjects.add(MediaUrl(type: 'image', url: entry.value));
        }
      }

      final keyLearnings = _keyLearningsController.text.trim();
      final challenges = _challengesController.text.trim();

      String combinedFeedback = _feedbackController.text.trim();
      if (keyLearnings.isNotEmpty) {
        combinedFeedback += '\n\nKey Learnings:\n$keyLearnings';
      }
      if (challenges.isNotEmpty) {
        combinedFeedback += '\n\nChallenges:\n$challenges';
      }

      // Ensure existing media are kept if modifying existing feedback.
      if (widget.existingFeedback != null &&
          widget.existingFeedback!.content?.mediaUrls != null) {
        mediaObjects.addAll(widget.existingFeedback!.content!.mediaUrls!);
      }

      for (final note in _attachedNotes) {
        if (note.documentUrl != null && note.documentUrl!.isNotEmpty) {
          mediaObjects.add(MediaUrl(type: 'document', url: note.documentUrl!));
        }
      }

      final feedbackEntry = DailyFeedbackEntry(
        dayId: DateFormat('yyyyMMdd').format(_selectedDate),
        dayOfWeek: DateFormat('EEEE').format(_selectedDate),
        feedbackDate: _selectedDate.toIso8601String(),
        scheduledDate: _selectedDate.toIso8601String(),
        isOnTime: _isToday,
        submissionDelayMinutes: _isPastDate
            ? DateTime.now().difference(_selectedDate).inMinutes
            : 0,
        content: FeedbackContent(
          feedbackText: combinedFeedback,
          mediaUrls: mediaObjects,
        ),
        metrics: DailyMetrics(
          isComplete: _markDayCompleted,
          status: _markDayCompleted ? 'completed' : 'inProgress',
        ),
      );

      final result = await provider.addDailyFeedback(
        goalId: widget.goalId,
        weekId: _currentWeekId,
        feedbackEntry: feedbackEntry,
        markDayCompleted: _markDayCompleted,
      );

      if (result != null) {
        HapticFeedback.mediumImpact();
        if (mounted) {
          Navigator.pop(context, true);
        }

        if (uploadMap.isNotEmpty) {
          for (final entry in uploadMap.entries) {
            unawaited(
              _mediaService.uploadSingle(
                file: entry.key,
                bucket: MediaBucket.longGoalsMedia,
                exactStoragePath: entry.value,
              ),
            );
          }
        }
      }
    } catch (e, st) {
      ErrorHandler.handleError(e, st, 'Submit failed');
      ErrorHandler.showErrorSnackbar('Failed to save feedback');
    } finally {
      if (mounted) setState(() => _isSaving = false);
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
