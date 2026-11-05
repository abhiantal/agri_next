import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart' hide Feedback;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:uuid/uuid.dart';

import '../../../../../../widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import '../../../../../../widgets/custom_text_field.dart';
import '../../../../../media_utility/media_display.dart';
import '../../../../../media_utility/media_picker.dart';
import '../../../../../media_utility/universal_media_service.dart';
import '../../../category_model/widgets/category_picker_popup.dart';
import '../../../category_model/providers/category_provider.dart';
import '../../../shared_widgets/add_edit_widgets/add_edit_task_form_widgets.dart';
import '../models/day_task_model.dart';
import '../providers/day_task_provider.dart';
import '../../../../../subscription/services/entitlement_guard.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';
import '../../../shared_widgets/location/task_location_model.dart';
import '../../../shared_widgets/location/location_picker_sheet.dart';
import '../../../shared_widgets/location/task_location_selector_card.dart';

class AddEditDayTaskScreen extends StatefulWidget {
  final DayTaskModel? task;
  final String? initialTitle;
  final String? initialDescription;
  final DateTime? initialDate;
  final TimeOfDay? initialStartTime;
  final TimeOfDay? initialEndTime;
  final String? initialCategoryId;
  final String? initialCategoryName;
  final String? initialSubType;
  final String? initialMediaUrl;

  const AddEditDayTaskScreen({
    super.key,
    this.task,
    this.initialTitle,
    this.initialDescription,
    this.initialDate,
    this.initialStartTime,
    this.initialEndTime,
    this.initialCategoryId,
    this.initialCategoryName,
    this.initialSubType,
    this.initialMediaUrl,
  });

  @override
  State<AddEditDayTaskScreen> createState() => _AddEditDayTaskScreenState();

  static Future<void> showCreateTask(
    BuildContext context, {
    String? initialTitle,
    String? initialDescription,
    DateTime? initialDate,
    TimeOfDay? initialStartTime,
    TimeOfDay? initialEndTime,
    String? initialCategoryId,
    String? initialCategoryName,
    String? initialSubType,
    String? initialMediaUrl,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final effectiveInitialDate =
        (initialDate != null && !initialDate.isBefore(today))
        ? initialDate
        : today;
    final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
    final startOfWeekMidnight = DateTime(
      startOfWeek.year,
      startOfWeek.month,
      startOfWeek.day,
    );
    final tasksThisWeek = context.read<DayTaskProvider>().tasks.where((t) {
      final taskDate = DateTime.tryParse(t.timeline.taskDate);
      return taskDate != null && !taskDate.isBefore(startOfWeekMidnight);
    }).length;

    if (!EntitlementGuard.canCreateDayTask(
      context: context,
      currentTasksThisWeek: tasksThisWeek,
    )) {
      return Future.value();
    }

    return Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddEditDayTaskScreen(
          initialTitle: initialTitle,
          initialDescription: initialDescription,
          initialDate: effectiveInitialDate,
          initialStartTime: initialStartTime,
          initialEndTime: initialEndTime,
          initialCategoryId: initialCategoryId,
          initialCategoryName: initialCategoryName,
          initialSubType: initialSubType,
          initialMediaUrl: initialMediaUrl,
        ),
      ),
    );
  }

  static Future<void> showEditTask(BuildContext context, DayTaskModel task) {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => AddEditDayTaskScreen(task: task)),
    );
  }
}

class _AddEditDayTaskScreenState extends State<AddEditDayTaskScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _descriptionController;
  late String _selectedPriority;
  late DateTime _selectedDate;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  bool _isSubmitting = false;

  late final String _taskId;
  String? _mediaUrl;
  TaskLocationModel? _selectedLocation;

  CategoryPickerResult? _selectedCategoryResult;

  bool get _isEditMode => widget.task != null;

  @override
  void initState() {
    super.initState();
    _taskId = widget.task?.id ?? const Uuid().v4();
    _initializeFormData();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.read<CategoryProvider>().loadCategoriesByType('day_task');
      _bindRealCategory();
    });
  }

  void _bindRealCategory() {
    if (_isEditMode) {
      final cat = context.read<CategoryProvider>().getCategoryById(
        widget.task!.categoryId,
      );
      if (cat != null) {
        setState(() {
          _selectedCategoryResult = CategoryPickerResult(
            category: cat,
            subType: widget.task!.subTypes,
          );
        });
      }
    } else if (widget.initialCategoryId != null ||
        widget.initialCategoryName != null) {
      final catProvider = context.read<CategoryProvider>();
      final cat =
          (widget.initialCategoryId != null
              ? catProvider.getCategoryById(widget.initialCategoryId!)
              : null) ??
          catProvider
              .getCategoriesByType('day_task')
              .where(
                (c) =>
                    c.categoryType.toLowerCase() ==
                    widget.initialCategoryName?.toLowerCase(),
              )
              .firstOrNull;
      if (cat != null) {
        setState(() {
          _selectedCategoryResult = CategoryPickerResult(
            category: cat,
            subType: widget.initialSubType,
          );
        });
      }
    } else if (_selectedCategoryResult == null) {
      final defaultCat = context
          .read<CategoryProvider>()
          .getCategoriesByType('day_task')
          .firstOrNull;
      if (defaultCat != null) {
        setState(() {
          _selectedCategoryResult = CategoryPickerResult(
            category: defaultCat,
            subType: defaultCat.subTypes.isNotEmpty
                ? defaultCat.subTypes.first
                : widget.initialSubType,
          );
        });
      }
    }
  }

  void _initializeFormData() {
    if (_isEditMode) {
      _nameController = TextEditingController(
        text: widget.task!.aboutTask.taskName,
      );
      _descriptionController = TextEditingController(
        text: widget.task!.aboutTask.taskDescription ?? '',
      );
      _selectedPriority = widget.task!.indicators.priority.toLowerCase();
      _selectedDate = DateTime.parse(widget.task!.timeline.taskDate);
      _startTime = TimeOfDay.fromDateTime(widget.task!.timeline.startingTime);
      _endTime = TimeOfDay.fromDateTime(widget.task!.timeline.endingTime);
      if (widget.task!.aboutTask.mediaUrl != null &&
          widget.task!.aboutTask.mediaUrl!.isNotEmpty) {
        _mediaUrl = widget.task!.aboutTask.mediaUrl!;
      }
      _selectedLocation = widget.task!.location;
    } else {
      _nameController = TextEditingController(text: widget.initialTitle ?? '');
      _descriptionController = TextEditingController(
        text: widget.initialDescription ?? '',
      );
      if (widget.initialMediaUrl != null &&
          widget.initialMediaUrl!.isNotEmpty) {
        _mediaUrl = widget.initialMediaUrl;
      }
      _selectedPriority = 'medium';
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      if (widget.initialDate != null && !widget.initialDate!.isBefore(today)) {
        _selectedDate = widget.initialDate!;
      } else {
        _selectedDate = today;
      }
      final timeNow = TimeOfDay.now();
      _startTime =
          widget.initialStartTime ??
          ((timeNow.hour >= 1 && timeNow.hour <= 6)
              ? TimeOfDay(hour: timeNow.hour + 12, minute: 0)
              : timeNow);
      _endTime =
          widget.initialEndTime ??
          TimeOfDay(
            hour: (_startTime.hour + 1) % 24,
            minute: _startTime.minute,
          );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  MediaFileType _fileType(String url) {
    final ext = url.split('.').last.toLowerCase();
    if (['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(ext)) {
      return MediaFileType.image;
    }
    if (['mp4', 'mov', 'avi'].contains(ext)) return MediaFileType.video;
    return MediaFileType.document;
  }

  Future<void> _pickMedia() async {
    try {
      final file = await EnhancedMediaPicker.pickMedia(
        context,
        config: const MediaPickerConfig(
          bucket: MediaBucket.dailyTaskMedia,
          allowCamera: true,
          allowGallery: true,
          allowImage: true,
          allowVideo: true,
          autoCompress: true,
        ),
      );
      if (file != null) {
        setState(() => _mediaUrl = file.path);
      }
    } catch (e) {
      AppSnackbar.error('Upload failed');
    }
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return; // Debounce double taps
    HapticFeedback.mediumImpact();
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategoryResult == null) {
      AppSnackbar.error(
        'Category Required',
        description: 'Please select a category for this task',
      );
      return;
    }

    final startDateTime = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _startTime.hour,
      _startTime.minute,
    );
    final endDateTime = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _endTime.hour,
      _endTime.minute,
    );

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final taskDateOnly = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );

    final originalDate = _isEditMode
        ? DateTime.tryParse(widget.task!.timeline.taskDate)
        : null;
    final isUnchangedPastDate =
        _isEditMode &&
        originalDate != null &&
        DateTime(
          originalDate.year,
          originalDate.month,
          originalDate.day,
        ).isAtSameMomentAs(taskDateOnly);

    if (taskDateOnly.isBefore(today) && !isUnchangedPastDate) {
      AppSnackbar.error(
        'Invalid Date',
        description: 'Past dates are not allowed for day tasks',
      );
      return;
    }

    if (endDateTime.isBefore(startDateTime) ||
        endDateTime.isAtSameMomentAs(startDateTime)) {
      AppSnackbar.error(
        'Invalid Time Range',
        description: 'End time must be after start time',
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      final settings = context.read<SettingsProvider>().settings;
      final timezone = settings?.localization.timezone;
      final provider = context.read<DayTaskProvider>();

      final localFile =
          (_mediaUrl != null &&
              !_mediaUrl!.startsWith('http') &&
              !_mediaUrl!.startsWith(userId ?? ''))
          ? File(_mediaUrl!)
          : null;
      String? finalMediaUrl = _mediaUrl;
      if (localFile != null && userId != null) {
        finalMediaUrl = await UniversalMediaService().predictStoragePath(
          file: localFile,
          bucket: MediaBucket.dailyTaskMedia,
          customPath: _taskId,
        );
        UniversalMediaService().primeLocalCache(finalMediaUrl, localFile.path);
      }

      final bool success;
      if (_isEditMode) {
        final updatedTask = widget.task!.copyWith(
          aboutTask: AboutTask(
            taskName: _nameController.text.trim(),
            taskDescription: _descriptionController.text.trim().isEmpty
                ? null
                : _descriptionController.text.trim(),
            mediaUrl: finalMediaUrl,
            location: _selectedLocation,
          ),
          indicators: Indicators(
            status: widget.task!.indicators.status,
            priority: _selectedPriority,
          ),
          timeline: Timeline(
            taskDate: _selectedDate.toIso8601String().split('T')[0],
            startingTime: startDateTime,
            endingTime: endDateTime,
            completionTime: widget.task!.timeline.completionTime,
            overdue: widget.task!.timeline.overdue,
          ),
          updatedAt: DateTime.now(),
        );
        success = await provider.updateTask(updatedTask);
      } else {
        success = await provider.createTask(
          taskId: _taskId,
          taskName: _nameController.text.trim(),
          taskDescription: _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
          mediaUrl: finalMediaUrl,
          taskDate: _selectedDate,
          startTime: _startTime,
          endTime: _endTime,
          priority: _selectedPriority,
          categoryId: _selectedCategoryResult!.categoryId,
          categoryType: _selectedCategoryResult!.categoryType,
          subTypes: _selectedCategoryResult!.subType,
          timezone: timezone,
          location: _selectedLocation,
        );
      }

      if (success) {
        if (localFile != null && finalMediaUrl != null) {
          unawaited(
            UniversalMediaService().uploadSingle(
              file: localFile,
              bucket: MediaBucket.dailyTaskMedia,
              exactStoragePath: finalMediaUrl,
            ),
          );
        }
        if (mounted) {
          Navigator.pop(context, true);
          AppSnackbar.success(
            _isEditMode ? 'Task Updated!' : 'Task Created!',
            description: _nameController.text.trim(),
          );
        }
      } else {
        if (mounted) {
          setState(() => _isSubmitting = false);
          AppSnackbar.error(
            _isEditMode ? 'Update Failed' : 'Create Failed',
            description:
                provider.error ?? 'Could not save task. Please try again.',
          );
        }
      }
    } catch (e, s) {
      logE('Day task save error', error: e, stackTrace: s);
      if (mounted) setState(() => _isSubmitting = false);
      AppSnackbar.error(
        'Save Failed',
        description: 'Could not save task. Please try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditMode ? 'Edit Day Task' : 'Create Day Task'),
        centerTitle: true,
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Category
              TaskFormCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const TaskSectionHeader(
                      icon: Icons.category_rounded,
                      title: 'Category',
                    ),
                    const SizedBox(height: 14),
                    TaskCategoryTile(
                      selected: _selectedCategoryResult,
                      categoryFor: 'day_task',
                      onSelected: (r) =>
                          setState(() => _selectedCategoryResult = r),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 2. Info
              TaskFormCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const TaskSectionHeader(
                      icon: Icons.edit_note_rounded,
                      title: 'Task Info',
                    ),
                    const SizedBox(height: 16),
                    CustomTextField(
                      controller: _nameController,
                      label: 'Task Name',
                      hint: 'Enter task name',
                      prefixIcon: Icons.task_alt_rounded,
                      required: true,
                      maxLength: 100,
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Task name is required'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    CustomTextField.multiline(
                      controller: _descriptionController,
                      label: 'Description',
                      hint: 'Optional description...',
                      maxLines: 3,
                      maxLength: 300,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 3. Timeline & Priority
              TaskFormCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const TaskSectionHeader(
                      icon: Icons.schedule_rounded,
                      title: 'Timeline & Priority',
                    ),
                    const SizedBox(height: 14),
                    Builder(
                      builder: (context) {
                        final now = DateTime.now();
                        final today = DateTime(now.year, now.month, now.day);
                        final datePickerMinDate = _selectedDate.isBefore(today)
                            ? DateTime(
                                _selectedDate.year,
                                _selectedDate.month,
                                _selectedDate.day,
                              )
                            : today;
                        return TaskDateTile(
                          label: 'Date',
                          date: _selectedDate,
                          firstDate: datePickerMinDate,
                          lastDate: today.add(const Duration(days: 365)),
                          onPicked: (d) {
                            final pickedDateOnly = DateTime(
                              d.year,
                              d.month,
                              d.day,
                            );
                            if (pickedDateOnly.isBefore(today)) {
                              AppSnackbar.warning(
                                'Invalid Date',
                                description:
                                    'Past dates are not allowed for day tasks',
                              );
                              return;
                            }
                            setState(() => _selectedDate = d);
                          },
                        );
                      },
                    ),
                    const Divider(height: 8),
                    _buildTimeTile(
                      label: 'Start Time',
                      time: _startTime,
                      onPicked: (t) {
                        setState(() {
                          _startTime = t;
                          if ((_endTime.hour * 60 + _endTime.minute) <=
                              (t.hour * 60 + t.minute)) {
                            _endTime = TimeOfDay(
                              hour: (t.hour + 1) % 24,
                              minute: t.minute,
                            );
                          }
                        });
                      },
                    ),
                    const Divider(height: 8),
                    _buildTimeTile(
                      label: 'End Time',
                      time: _endTime,
                      referenceStartTime: _startTime,
                      onPicked: (t) => setState(() => _endTime = t),
                    ),
                    const Divider(height: 20),
                    TaskPrioritySelector(
                      value: _selectedPriority,
                      onChanged: (v) => setState(() => _selectedPriority = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 3.5 Venue & Geofence
              TaskLocationSelectorCard(
                location: _selectedLocation,
                onLocationChanged: (loc) =>
                    setState(() => _selectedLocation = loc),
              ),
              const SizedBox(height: 14),

              // 4. Media
              TaskFormCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TaskSectionHeader(
                      icon: Icons.image_rounded,
                      title: 'Media (Optional)',
                      trailing: _mediaUrl != null
                          ? IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.red,
                              ),
                              onPressed: () => setState(() => _mediaUrl = null),
                            )
                          : null,
                    ),
                    const SizedBox(height: 14),
                    if (_mediaUrl == null)
                      Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.add_photo_alternate_rounded,
                              size: 40,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant
                                  .withValues(alpha: 0.4),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'No media added yet',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      EnhancedMediaDisplay(
                        mediaFiles: [
                          EnhancedMediaFile(
                            id: _mediaUrl.hashCode.toString(),
                            fileName: _mediaUrl!.split('/').last,
                            url: _mediaUrl!,
                            type: _fileType(_mediaUrl!),
                            isLocal: !_mediaUrl!.startsWith('http'),
                          ),
                        ],
                        config: const MediaDisplayConfig(
                          layoutMode: MediaLayoutMode
                              .carousel, // single item nicely takes up space
                          mediaBucket: MediaBucket.dailyTaskMedia,
                          borderRadius: 12,
                          allowDelete: false, // deleting handled by row icon
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (_mediaUrl == null)
                      OutlinedButton.icon(
                        onPressed: _pickMedia,
                        icon: const Icon(Icons.add_photo_alternate_rounded),
                        label: const Text('Add photo / video'),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: _pickMedia,
                        icon: const Icon(Icons.edit_rounded),
                        label: const Text('Replace media'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 4. Venue & Geofenced Location (5m to 50m)
              _buildLocationCard(context),
              const SizedBox(height: 24),
              TaskPrimaryButton(
                label: _isEditMode ? 'Save changes' : 'Create task',
                icon: _isEditMode ? Icons.save_rounded : Icons.add_task_rounded,
                loading: _isSubmitting,
                onTap: _handleSubmit,
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTimeTile({
    required String label,
    required TimeOfDay time,
    required ValueChanged<TimeOfDay> onPicked,
    TimeOfDay? referenceStartTime,
  }) {
    return InkWell(
      onTap: () async {
        final t = await TimePickerHelper.showSmartTimePicker(
          context: context,
          initialTime: time,
          referenceStartTime: referenceStartTime,
        );
        if (t != null) onPicked(t);
      },
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(
              Icons.access_time_rounded,
              size: 20,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              TimePickerHelper.formatTimeOfDay(time),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return TaskFormCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TaskSectionHeader(
            icon: Icons.location_on_rounded,
            title: 'Venue & Geofence',
            trailing: _selectedLocation != null
                ? TextButton.icon(
                    onPressed: () async {
                      final picked = await LocationPickerSheet.show(
                        context,
                        initialLocation: _selectedLocation,
                      );
                      if (picked != null) {
                        setState(() => _selectedLocation = picked);
                      }
                    },
                    icon: const Icon(Icons.edit_location_alt_rounded, size: 16),
                    label: const Text('Change'),
                  )
                : null,
          ),
          const SizedBox(height: 12),
          if (_selectedLocation == null)
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await LocationPickerSheet.show(context);
                if (picked != null) {
                  setState(() => _selectedLocation = picked);
                }
              },
              icon: const Icon(Icons.add_location_alt_rounded),
              label: const Text('Add Venue / Location (5m–50m Geofence)'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.35,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.pin_drop_rounded,
                      color: colorScheme.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _selectedLocation!.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        if (_selectedLocation!.address != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            _selectedLocation!.address!,
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '🎯 ${_selectedLocation!.radiusMeters.toInt()}m Geofence Radius',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: colorScheme.error,
                    ),
                    tooltip: 'Remove Location',
                    onPressed: () {
                      setState(() => _selectedLocation = null);
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
