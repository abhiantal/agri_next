// ============================================================
// FILE: lib/features/studybook/bottom_sheets/create_study_task_sheet.dart
// PURPOSE: Modal sheet to convert a syllabus topic directly into a DayTask
// MODULE: StudyBook Academic Learning System (Follows notebook bottom sheet layout)
// ============================================================

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';
import '../models/study_subject_model.dart';
import '../services/study_ecosystem_bridge_service.dart';
import 'package:time_chart/services/powersync_service.dart';

class CreateStudyTaskSheet extends StatefulWidget {
  final SyllabusTopic topic;
  final String chapterTitle;
  final String subjectId;
  final String subjectName;

  const CreateStudyTaskSheet({
    super.key,
    required this.topic,
    required this.chapterTitle,
    required this.subjectId,
    required this.subjectName,
  });

  static Future<void> show(
    BuildContext context, {
    required SyllabusTopic topic,
    required String chapterTitle,
    required String subjectId,
    required String subjectName,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) => CreateStudyTaskSheet(
        topic: topic,
        chapterTitle: chapterTitle,
        subjectId: subjectId,
        subjectName: subjectName,
      ),
    );
  }

  @override
  State<CreateStudyTaskSheet> createState() => _CreateStudyTaskSheetState();
}

class _CreateStudyTaskSheetState extends State<CreateStudyTaskSheet> {
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = const TimeOfDay(hour: 16, minute: 0);
  int _selectedDurationMinutes = 60;
  bool _isSaving = false;

  final List<int> _durations = [30, 45, 60, 90, 120];

  Future<void> _handleSchedule() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      final user = PowerSyncService().currentUserId;
      if (user == null || user.isEmpty) {
        AppSnackbar.error('User not logged in');
        return;
      }

      final startDateTime = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

      final endDateTime = startDateTime.add(
        Duration(minutes: _selectedDurationMinutes),
      );

      final task = await StudyEcosystemBridgeService().convertTopicToDayTask(
        userId: user,
        subjectId: widget.subjectId,
        subjectName: widget.subjectName,
        chapterTitle: widget.chapterTitle,
        topic: widget.topic,
        scheduledDate: _selectedDate,
        startTime: startDateTime,
        endTime: endDateTime,
        durationMinutes: _selectedDurationMinutes,
      );

      if (task != null) {
        if (mounted) {
          AppSnackbar.success(
            'Scheduled Study Task',
            description:
                '${widget.topic.name} added to Day Tasks at ${_selectedTime.format(context)}',
          );
          Navigator.pop(context);
        }
      } else {
        if (mounted) {
          AppSnackbar.error('Could not create Day Task');
        }
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error('Could not schedule study task. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: theme.colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  StandardBottomSheetHeader(
                    title: 'Schedule Study Session',
                    subtitle:
                        'Convert syllabus topic into a scheduled Day Task',
                    icon: Icons.add_task_rounded,
                    iconColor: const Color(0xFF10B981),
                    showDragHandle: true,
                    showDivider: true,
                    onClose: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      children: [
                        // Topic & Subject Summary Card
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.08,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.2,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.topic.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${widget.subjectName} • ${widget.chapterTitle}',
                                style: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Date & Time Selectors
                        Text(
                          'Schedule Time',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: _selectedDate,
                                    firstDate: DateTime.now().subtract(
                                      const Duration(days: 1),
                                    ),
                                    lastDate: DateTime.now().add(
                                      const Duration(days: 365),
                                    ),
                                  );
                                  if (!mounted) return;
                                  if (picked != null) {
                                    setState(() => _selectedDate = picked);
                                  }
                                },
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1E293B)
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: colorScheme.outline.withValues(
                                        alpha: 0.15,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Date',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.calendar_today_rounded,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              DateFormat(
                                                'MMM dd, yyyy',
                                              ).format(_selectedDate),
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: InkWell(
                                onTap: () async {
                                  final picked =
                                      await TimePickerHelper.showSmartTimePicker(
                                        context: context,
                                        initialTime: _selectedTime,
                                      );
                                  if (!mounted) return;
                                  if (picked != null) {
                                    setState(() => _selectedTime = picked);
                                  }
                                },
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1E293B)
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: colorScheme.outline.withValues(
                                        alpha: 0.15,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Start Time',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.access_time_rounded,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _selectedTime.format(context),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Duration Chips
                        Text(
                          'Estimated Study Duration',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: _durations.map((d) {
                            final isSelected = _selectedDurationMinutes == d;
                            return ChoiceChip(
                              label: Text('$d mins'),
                              selected: isSelected,
                              onSelected: (val) {
                                if (val) {
                                  setState(() => _selectedDurationMinutes = d);
                                }
                              },
                              selectedColor: theme.colorScheme.primary
                                  .withValues(alpha: 0.2),
                              labelStyle: TextStyle(
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : null,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 24),

                        // Action Button
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _handleSchedule,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF10B981),
                              foregroundColor: Colors.white,
                              elevation: 2,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: _isSaving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : const Text(
                                    'Schedule into Day Tasks',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),
                        SizedBox(
                          height: MediaQuery.of(context).viewInsets.bottom + 16,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
