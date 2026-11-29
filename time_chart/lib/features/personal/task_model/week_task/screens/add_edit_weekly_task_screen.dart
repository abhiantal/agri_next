// lib/features/personal/task_model/week_task/create_post_screens/add_edit_weekly_task_screen.dart

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart' hide Feedback;
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/personal/category_model/models/category_model.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:uuid/uuid.dart';

import '../../../../../../widgets/app_snackbar.dart';
import '../../../../../../widgets/custom_text_field.dart';
import '../../../../../../widgets/logger.dart';
import '../../../../../media_utility/media_display.dart';
import '../../../../../media_utility/media_picker.dart';
import '../../../../../media_utility/universal_media_service.dart';
import 'package:time_chart/features/personal/category_model/widgets/category_picker_popup.dart';
import '../../../shared_widgets/add_edit_widgets/add_edit_task_form_widgets.dart';
import '../../../shared_widgets/location/task_location_model.dart';
import '../../../shared_widgets/location/task_location_selector_card.dart';
import '../providers/week_task_provider.dart';
import '../widgets/time_slot_manager_dialog.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';

class AddEditWeeklyTaskScreen extends StatefulWidget {
  final WeekTaskModel? existingTask;
  const AddEditWeeklyTaskScreen({super.key, this.existingTask});

  @override
  State<AddEditWeeklyTaskScreen> createState() =>
      _AddEditWeeklyTaskScreenState();
}

class _AddEditWeeklyTaskScreenState extends State<AddEditWeeklyTaskScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  // Tab controller
  TabController? _tabControllerInstance;
  TabController get _tabController {
    if (_tabControllerInstance == null) {
      _tabControllerInstance = TabController(length: 2, vsync: this);
      _tabControllerInstance!.addListener(() {
        if (mounted) setState(() {});
      });
    }
    return _tabControllerInstance!;
  }

  bool get _isEdit => widget.existingTask != null;

  Set<String> _selectedDays = {};
  String _priority = 'medium';
  CategoryPickerResult? _category;

  String? _mediaUrl;
  TaskLocationModel? _selectedLocation;
  bool _submitting = false;

  List<TimeSlot> _slots = [];
  TimeSlot? _selectedSlot;
  bool _loadingSlots = false;

  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 7));
  DateTime _duration = DateTime(0, 1, 1, 1, 0);

  @override
  void initState() {
    super.initState();
    _tabController; // eager init
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await context.read<CategoryProvider>().loadCategoriesByType('week_task');
      if (!mounted) return;
      await _loadSlots();
      if (!mounted) return;
      _prefill();
    });
  }

  @override
  void dispose() {
    _tabControllerInstance?.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSlots() async {
    if (!mounted) return;
    setState(() => _loadingSlots = true);
    try {
      final s = await TimeSlotPreferences.loadTimeSlots();
      if (!mounted) return;
      setState(() {
        _slots = s;
        if (s.isNotEmpty && _selectedSlot == null) {
          _selectedSlot = s.first;
          _syncDuration();
        }
      });
    } finally {
      if (mounted) setState(() => _loadingSlots = false);
    }
  }

  void _prefill() {
    final t = widget.existingTask;
    if (t == null) return;
    _nameCtrl.text = t.aboutTask?.taskName ?? '';
    _descCtrl.text = t.aboutTask?.taskDescription ?? '';
    if (t.aboutTask?.mediaUrl != null) _mediaUrl = t.aboutTask!.mediaUrl!;
    _selectedLocation = t.aboutTask?.location;
    _selectedDays = (t.timeline?.taskDays ?? []).toSet();
    _priority = (t.indicators?.priority ?? 'medium').toLowerCase();

    if (t.categoryId != null) {
      final cat = context.read<CategoryProvider>().getCategoryById(
        t.categoryId!,
      );
      if (cat != null) {
        _category = CategoryPickerResult(category: cat, subType: t.subTypes);
      } else {
        _category = CategoryPickerResult(
          category: Category(
            id: t.categoryId!,
            categoryFor: 'weekly_task',
            categoryType: t.categoryType ?? 'Weekly Task',
            icon: 'repeat',
            color: '#3B82F6',
          ),
          subType: t.subTypes,
        );
      }
    }

    if (t.timeline != null) {
      _startDate = t.timeline!.startingDate;
      _endDate = t.timeline!.expectedEndingDate;
      final slot = t.timeline!.dailyTimeSlot;
      if (slot?.startTime != null && slot?.endTime != null) {
        final startTod = _parseTime(slot!.startTime!);
        final endTod = _parseTime(slot.endTime!);
        if (startTod != null && endTod != null) {
          final startFmt = TimeFormatHelper.formatTimeOfDay(startTod);
          final endFmt = TimeFormatHelper.formatTimeOfDay(endTod);
          final matched = _slots.cast<TimeSlot?>().firstWhere(
            (s) =>
                _parseTime(s!.startTime) == startTod &&
                _parseTime(s.endTime) == endTod,
            orElse: () => null,
          );
          if (matched != null) {
            _selectedSlot = matched;
          } else {
            final customSlot = TimeSlot(startTime: startFmt, endTime: endFmt);
            _slots = [..._slots, customSlot];
            _selectedSlot = customSlot;
          }
          _syncDuration();
        }
      } else {
        final dur = t.timeline!.taskDuration;
        _duration = DateTime(0, 1, 1, dur.inHours, dur.inMinutes.remainder(60));
      }
    }
    setState(() {});
  }

  void _syncDuration() {
    if (_selectedSlot == null) return;
    final diff = TimePickerHelper.differenceInMinutes(
      _selectedSlot!.startTime,
      _selectedSlot!.endTime,
    );
    setState(() => _duration = DateTime(0, 1, 1, diff ~/ 60, diff % 60));
  }

  TimeOfDay? _parseTime(String raw) => TimePickerHelper.parseTimeString(raw);

  bool _validateDetails() {
    if (!_formKey.currentState!.validate()) {
      _tabController.animateTo(0);
      return false;
    }
    if (_category == null) {
      _tabController.animateTo(0);
      AppSnackbar.warning('Please select a category');
      return false;
    }
    return true;
  }

  bool _validateSchedule() {
    if (_selectedDays.isEmpty) {
      _tabController.animateTo(1);
      AppSnackbar.error('Select at least one day');
      return false;
    }
    if (_slots.isEmpty) {
      _tabController.animateTo(1);
      AppSnackbar.error('Create time slots first');
      return false;
    }
    if (_selectedSlot == null) {
      _tabController.animateTo(1);
      AppSnackbar.error('Please select a time slot');
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Weekly Task' : 'Add Weekly Task'),
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            height: 42,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : colorScheme.outlineVariant.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              indicatorPadding: const EdgeInsets.all(3),
              indicator: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(9),
                boxShadow: [
                  BoxShadow(
                    color: colorScheme.primary.withValues(alpha: 0.28),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              labelColor: colorScheme.onPrimary,
              unselectedLabelColor: colorScheme.onSurfaceVariant,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                letterSpacing: -0.2,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
                letterSpacing: -0.2,
              ),
              tabs: const [
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.edit_note_rounded, size: 16),
                      SizedBox(width: 5),
                      Text('Details'),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.calendar_month_rounded, size: 15),
                      SizedBox(width: 5),
                      Text('Schedule'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: _loadingSlots
          ? const Center(child: FuturisticLoadingIndicator())
          : Form(
              key: _formKey,
              child: Column(
                children: [
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        // Tab 1: Details
                        _DetailsTab(
                          nameCtrl: _nameCtrl,
                          descCtrl: _descCtrl,
                          category: _category,
                          priority: _priority,
                          mediaUrl: _mediaUrl,
                          onCategorySelected: (r) =>
                              setState(() => _category = r),
                          onPriorityChanged: (v) =>
                              setState(() => _priority = v),
                          onPickMedia: _pickMedia,
                          onRemoveMedia: () => setState(() => _mediaUrl = null),
                          fileType: _fileType,
                          selectedLocation: _selectedLocation,
                          onLocationChanged: (loc) =>
                              setState(() => _selectedLocation = loc),
                        ),
                        // Tab 2: Schedule
                        _ScheduleTab(
                          selectedDays: _selectedDays,
                          slots: _slots,
                          selectedSlot: _selectedSlot,
                          startDate: _startDate,
                          endDate: _endDate,
                          duration: _duration,
                          onDaysChanged: (v) =>
                              setState(() => _selectedDays = v),
                          onSlotSelected: (s) {
                            setState(() => _selectedSlot = s);
                            _syncDuration();
                          },
                          onManageSlots: _manageSlots,
                          onStartDatePicked: (d) =>
                              setState(() => _startDate = d),
                          onEndDatePicked: (d) => setState(() => _endDate = d),
                          onPickDuration: _pickDuration,
                          formatDuration: (d) =>
                              WeekTaskModel.formatDurationHMS(d),
                        ),
                      ],
                    ),
                  ),
                  _WeeklyTaskBottomBar(
                    submitting: _submitting,
                    isEdit: _isEdit,
                    currentTab: _tabController.index,
                    onPrevious: () {
                      if (_tabController.index > 0) {
                        _tabController.animateTo(_tabController.index - 1);
                      }
                    },
                    onNext: () {
                      if (_tabController.index == 0) {
                        if (!_validateDetails()) return;
                        _tabController.animateTo(1);
                      }
                    },
                    onSubmit: _submit,
                  ),
                ],
              ),
            ),
    );
  }

  // ── Actions ──

  String? _safeCurrentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  Future<void> _manageSlots() async {
    await showDialog(
      context: context,
      builder: (_) => TimeSlotManagerDialog(
        timeSlots: _slots,
        onSave: (s) async {
          await TimeSlotPreferences.saveTimeSlots(s);
          if (!mounted) return;
          await _loadSlots();
          if (!mounted) return;
          AppSnackbar.success('Time slots updated');
        },
      ),
    );
  }

  Future<void> _pickDuration() async {
    final t = await TimePickerHelper.showSmartTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _duration.hour, minute: _duration.minute),
      helpText: 'Set duration (h : m)',
      initialEntryMode: TimePickerEntryMode.inputOnly,
    );
    if (t != null && mounted) {
      setState(() => _duration = DateTime(0, 1, 1, t.hour, t.minute));
    }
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
          bucket: MediaBucket.weeklyTaskMedia,
          allowCamera: true,
          allowGallery: true,
          allowImage: true,
          allowVideo: true,
          autoCompress: true,
        ),
      );
      if (file != null && mounted) {
        setState(() => _mediaUrl = file.path);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error('Failed to pick media');
      }
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_validateDetails()) return;
    if (!_validateSchedule()) return;

    setState(() => _submitting = true);
    try {
      final userId = _safeCurrentUserId();
      final provider = context.read<WeekTaskProvider>();
      final settings = context.read<SettingsProvider>().settings;
      final timezone = settings?.localization.timezone;

      final localFile =
          (_mediaUrl != null &&
              !_mediaUrl!.startsWith('http') &&
              !_mediaUrl!.startsWith(userId ?? ''))
          ? File(_mediaUrl!)
          : null;

      final targetId = widget.existingTask?.id ?? const Uuid().v4();

      String? finalMediaUrl = _mediaUrl;
      if (localFile != null && userId != null) {
        finalMediaUrl = await UniversalMediaService().predictStoragePath(
          file: localFile,
          bucket: MediaBucket.weeklyTaskMedia,
          customPath: targetId,
        );
        UniversalMediaService().primeLocalCache(finalMediaUrl, localFile.path);
      }
      final start = _parseTime(_selectedSlot!.startTime)!;
      final end = _parseTime(_selectedSlot!.endTime)!;
      final now = DateTime.now();
      final startDt = DateTime(
        now.year,
        now.month,
        now.day,
        start.hour,
        start.minute,
      );
      final endDt = DateTime(
        now.year,
        now.month,
        now.day,
        end.hour,
        end.minute,
      );

      if (widget.existingTask != null) {
        final updated = widget.existingTask!.copyWith(
          aboutTask: AboutTask(
            taskName: _nameCtrl.text.trim(),
            taskDescription: _descCtrl.text.trim().isEmpty
                ? null
                : _descCtrl.text.trim(),
            mediaUrl: finalMediaUrl,
            location: _selectedLocation,
          ),
          indicators: (widget.existingTask!.indicators ?? const Indicators())
              .copyWith(priority: _priority),
          timeline: TaskTimeline(
            taskDays: _selectedDays.join(', '),
            startingDate: _startDate,
            expectedEndingDate: _endDate,
            startingTime: startDt,
            endingTime: endDt,
            taskDuration: Duration(
              hours: _duration.hour,
              minutes: _duration.minute,
            ),
            timezone: timezone,
          ),
        );

        // Optimistic UI: Pop instantly
        if (mounted) {
          AppSnackbar.success('Task Updated!');
          Navigator.pop(context, true);
        }

        unawaited(
          provider.updateTask(updated).then((success) {
            if (success && localFile != null && finalMediaUrl != null) {
              unawaited(
                UniversalMediaService().uploadSingle(
                  file: localFile,
                  bucket: MediaBucket.weeklyTaskMedia,
                  exactStoragePath: finalMediaUrl,
                ),
              );
            } else if (!success) {
              AppSnackbar.error('Failed to update task');
            }
          }),
        );
      } else {
        if (userId == null) throw Exception('Not authenticated');
        final task = WeekTaskModel(
          id: targetId,
          userId: userId,
          categoryId: _category!.categoryId,
          categoryType: _category!.categoryType,
          subTypes: _category!.subType ?? '',
          aboutTask: AboutTask(
            taskName: _nameCtrl.text.trim(),
            taskDescription: _descCtrl.text.trim().isEmpty
                ? null
                : _descCtrl.text.trim(),
            mediaUrl: finalMediaUrl,
            location: _selectedLocation,
          ),
          indicators: Indicators(status: 'pending', priority: _priority),
          timeline: TaskTimeline(
            taskDays: _selectedDays.join(', '),
            startingDate: _startDate,
            expectedEndingDate: _endDate,
            startingTime: startDt,
            endingTime: endDt,
            taskDuration: Duration(
              hours: _duration.hour,
              minutes: _duration.minute,
            ),
            timezone: timezone,
          ),
          feedback: const Feedback(
            dailyProgressList: DailyProgressList(dailyFeedbacks: []),
          ),
          metadata: Metadata.empty,
          socialInfo: const WeeklyTaskSocialInfo(isPosted: false),
          shareInfo: const WeeklyTaskShareInfo(isShared: false),
          createdAt: DateTime.now().toIso8601String(),
          updatedAt: DateTime.now().toIso8601String(),
        );

        // Optimistic UI: Pop instantly
        if (mounted) {
          AppSnackbar.success('Task Created!');
          Navigator.pop(context, true);
        }

        unawaited(
          provider.createTask(task).then((success) {
            if (success && localFile != null && finalMediaUrl != null) {
              unawaited(
                UniversalMediaService().uploadSingle(
                  file: localFile,
                  bucket: MediaBucket.weeklyTaskMedia,
                  exactStoragePath: finalMediaUrl,
                ),
              );
            } else if (!success) {
              AppSnackbar.error('Failed to create task');
            }
          }),
        );
      }
    } catch (e) {
      logE('Submit weekly task error', error: e);
      AppSnackbar.error('Failed to save task');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}

// File-local sub-widgets ──────────────────────────────────────────────────────

class _NoSlotsPrompt extends StatelessWidget {
  final VoidCallback onCreate;
  const _NoSlotsPrompt({required this.onCreate});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 8),
        const Text('No slots available. Create at least one.'),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: onCreate,
          icon: const Icon(Icons.add),
          label: const Text('Create time slots'),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        ),
      ],
    );
  }
}

class _SlotList extends StatelessWidget {
  final List<TimeSlot> slots;
  final TimeSlot? selected;
  final ValueChanged<TimeSlot> onSelect;
  final VoidCallback onManage;
  const _SlotList({
    required this.slots,
    required this.selected,
    required this.onSelect,
    required this.onManage,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        OutlinedButton.icon(
          onPressed: onManage,
          icon: const Icon(Icons.add_circle_outline),
          label: const Text('Add new slot'),
        ),
        const SizedBox(height: 10),
        ...slots.asMap().entries.map((e) {
          final s = e.value;
          final isOn = selected == s;
          return GestureDetector(
            onTap: () => onSelect(s),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isOn ? cs.primary.withValues(alpha: 0.12) : cs.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isOn ? cs.primary : cs.outline.withValues(alpha: 0.3),
                  width: isOn ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    color: isOn ? cs.primary : cs.onSurfaceVariant,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${s.startTime} - ${s.endTime}',
                      style: TextStyle(
                        fontWeight: isOn ? FontWeight.bold : FontWeight.normal,
                        color: isOn ? cs.primary : cs.onSurface,
                      ),
                    ),
                  ),
                  if (isOn)
                    Icon(
                      Icons.check_circle_rounded,
                      color: cs.primary,
                      size: 18,
                    ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab 1: Details
// ─────────────────────────────────────────────────────────────────────────────

class _DetailsTab extends StatelessWidget {
  final TextEditingController nameCtrl;
  final TextEditingController descCtrl;
  final CategoryPickerResult? category;
  final String priority;
  final String? mediaUrl;
  final ValueChanged<CategoryPickerResult?> onCategorySelected;
  final ValueChanged<String> onPriorityChanged;
  final VoidCallback onPickMedia;
  final VoidCallback onRemoveMedia;
  final MediaFileType Function(String) fileType;
  final TaskLocationModel? selectedLocation;
  final ValueChanged<TaskLocationModel?> onLocationChanged;

  const _DetailsTab({
    required this.nameCtrl,
    required this.descCtrl,
    required this.category,
    required this.priority,
    required this.mediaUrl,
    required this.onCategorySelected,
    required this.onPriorityChanged,
    required this.onPickMedia,
    required this.onRemoveMedia,
    required this.fileType,
    required this.selectedLocation,
    required this.onLocationChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TaskFormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TaskSectionHeader(
                  icon: Icons.category_rounded,
                  title: 'Category',
                ),
                const SizedBox(height: 12),
                TaskCategoryTile(
                  selected: category,
                  categoryFor: 'weekly_task',
                  onSelected: onCategorySelected,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TaskFormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TaskSectionHeader(
                  icon: Icons.task_rounded,
                  title: 'Task info',
                ),
                const SizedBox(height: 14),
                CustomTextField(
                  controller: nameCtrl,
                  label: 'Task name',
                  hint: 'e.g., Morning workout',
                  prefixIcon: Icons.task_alt_rounded,
                  required: true,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Task name is required'
                      : null,
                ),
                const SizedBox(height: 10),
                CustomTextField.multiline(
                  controller: descCtrl,
                  label: 'Description (optional)',
                  maxLines: 3,
                  maxLength: 500,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TaskFormCard(
            child: TaskPrioritySelector(
              value: priority,
              onChanged: onPriorityChanged,
            ),
          ),
          const SizedBox(height: 14),
          TaskLocationSelectorCard(
            location: selectedLocation,
            onLocationChanged: onLocationChanged,
          ),
          const SizedBox(height: 14),
          TaskFormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TaskSectionHeader(
                  icon: Icons.image_rounded,
                  title: 'Media (Optional)',
                  trailing: mediaUrl != null
                      ? IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                          onPressed: onRemoveMedia,
                        )
                      : null,
                ),
                const SizedBox(height: 14),
                if (mediaUrl == null)
                  Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.add_photo_alternate_rounded,
                          size: 40,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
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
                        id: mediaUrl.hashCode.toString(),
                        fileName: mediaUrl!.split('/').last,
                        url: mediaUrl!,
                        type: fileType(mediaUrl!),
                        isLocal: !mediaUrl!.startsWith('http'),
                      ),
                    ],
                    config: const MediaDisplayConfig(
                      layoutMode: MediaLayoutMode.carousel,
                      mediaBucket: MediaBucket.weeklyTaskMedia,
                      borderRadius: 12,
                      allowDelete: false,
                    ),
                  ),
                const SizedBox(height: 12),
                if (mediaUrl == null)
                  OutlinedButton.icon(
                    onPressed: onPickMedia,
                    icon: const Icon(Icons.add_photo_alternate_rounded),
                    label: const Text('Add photo / video'),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: onPickMedia,
                    icon: const Icon(Icons.edit_rounded),
                    label: const Text('Replace media'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab 2: Schedule
// ─────────────────────────────────────────────────────────────────────────────

class _ScheduleTab extends StatelessWidget {
  final Set<String> selectedDays;
  final List<TimeSlot> slots;
  final TimeSlot? selectedSlot;
  final DateTime startDate;
  final DateTime endDate;
  final DateTime duration;
  final ValueChanged<Set<String>> onDaysChanged;
  final ValueChanged<TimeSlot> onSlotSelected;
  final VoidCallback onManageSlots;
  final ValueChanged<DateTime> onStartDatePicked;
  final ValueChanged<DateTime> onEndDatePicked;
  final VoidCallback onPickDuration;
  final String Function(Duration) formatDuration;

  const _ScheduleTab({
    required this.selectedDays,
    required this.slots,
    required this.selectedSlot,
    required this.startDate,
    required this.endDate,
    required this.duration,
    required this.onDaysChanged,
    required this.onSlotSelected,
    required this.onManageSlots,
    required this.onStartDatePicked,
    required this.onEndDatePicked,
    required this.onPickDuration,
    required this.formatDuration,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TaskFormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TaskSectionHeader(
                  icon: Icons.event_repeat_rounded,
                  title: 'Scheduled days',
                ),
                const SizedBox(height: 12),
                TaskDaySelector(
                  selected: selectedDays,
                  onChanged: onDaysChanged,
                ),
                if (selectedDays.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Select at least one day',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TaskFormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TaskSectionHeader(
                  icon: Icons.schedule_rounded,
                  title: 'Time slot',
                ),
                const SizedBox(height: 12),
                if (slots.isEmpty)
                  _NoSlotsPrompt(onCreate: onManageSlots)
                else
                  _SlotList(
                    slots: slots,
                    selected: selectedSlot,
                    onSelect: onSlotSelected,
                    onManage: onManageSlots,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TaskFormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TaskSectionHeader(
                  icon: Icons.date_range_rounded,
                  title: 'Timeline',
                ),
                const SizedBox(height: 4),
                TaskDateTile(
                  label: 'Starting date',
                  date: startDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                  onPicked: onStartDatePicked,
                ),
                const Divider(height: 8),
                TaskDateTile(
                  label: 'Expected ending date',
                  date:
                      endDate.isBefore(
                        DateTime(
                          startDate.year,
                          startDate.month,
                          startDate.day,
                        ),
                      )
                      ? DateTime(startDate.year, startDate.month, startDate.day)
                      : endDate,
                  firstDate: DateTime(
                    startDate.year,
                    startDate.month,
                    startDate.day,
                  ),
                  lastDate: DateTime(2100),
                  onPicked: onEndDatePicked,
                ),
                const Divider(height: 8),
                InkWell(
                  onTap: onPickDuration,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 20,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Task duration',
                            style: TextStyle(fontWeight: FontWeight.w500),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatDuration(
                            Duration(
                              hours: duration.hour,
                              minutes: duration.minute,
                            ),
                          ),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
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

// ─────────────────────────────────────────────────────────────────────────────
// Bottom Bar
// ─────────────────────────────────────────────────────────────────────────────

class _WeeklyTaskBottomBar extends StatelessWidget {
  final bool submitting;
  final bool isEdit;
  final int currentTab;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onSubmit;

  const _WeeklyTaskBottomBar({
    required this.submitting,
    required this.isEdit,
    required this.currentTab,
    required this.onPrevious,
    required this.onNext,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final isLastTab = currentTab == 1;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: currentTab > 0
                    ? onPrevious
                    : () => Navigator.pop(context),
                icon: Icon(
                  currentTab > 0
                      ? Icons.arrow_back_rounded
                      : Icons.close_rounded,
                  size: 18,
                ),
                label: Text(currentTab > 0 ? 'Previous' : 'Cancel'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: submitting ? null : (isLastTab ? onSubmit : onNext),
                icon: submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: FuturisticLoadingIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        isLastTab
                            ? Icons.check_circle_rounded
                            : Icons.arrow_forward_rounded,
                        size: 18,
                      ),
                label: Text(
                  submitting
                      ? (isEdit ? 'Saving...' : 'Creating...')
                      : (isLastTab
                            ? (isEdit ? 'Save Changes' : 'Create Task')
                            : 'Next: Schedule'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
