// lib/features/personal/bucket_model/screen/add_edit_bucket_screen.dart

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:uuid/uuid.dart';

import '../../../../../widgets/app_snackbar.dart';
import '../../../../../widgets/custom_text_field.dart';
import '../../../../../widgets/logger.dart';
import '../../../../media_utility/media_display.dart';
import '../../../../media_utility/media_picker.dart';
import '../../../../media_utility/universal_media_service.dart';
import '../../category_model/models/category_model.dart';
import '../../category_model/widgets/category_picker_popup.dart';
import '../models/bucket_model.dart';
import '../providers/bucket_provider.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import '../../shared_widgets/location/task_location_model.dart';
import '../../shared_widgets/location/task_location_selector_card.dart';

// ---------------------------------------------------------------------------
// In‑lined form widgets (no shared_widgets import)
// ---------------------------------------------------------------------------

class TaskSectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? trailing;
  const TaskSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: c.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 20, color: c.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    );
  }
}

class TaskPrioritySelector extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const TaskPrioritySelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  static const _options = [
    ('low', Colors.green, 'Low', Icons.flag_outlined),
    ('medium', Colors.blue, 'Medium', Icons.flag),
    ('high', Colors.orange, 'High', Icons.flag),
    ('urgent', Colors.red, 'Urgent', Icons.priority_high_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TaskSectionHeader(icon: Icons.flag_rounded, title: 'Priority'),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: (isDark ? Colors.white : Colors.black).withValues(
              alpha: 0.03,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: theme.dividerColor.withValues(alpha: 0.15),
            ),
          ),
          child: Row(
            children: _options
                .map(
                  (o) => Expanded(
                    child: PriorityChip(
                      opt: o,
                      selected: value == o.$1,
                      onTap: () {
                        HapticFeedback.lightImpact();
                        onChanged(o.$1);
                      },
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

class PriorityChip extends StatelessWidget {
  final (String, Color, String, IconData) opt;
  final bool selected;
  final VoidCallback onTap;
  const PriorityChip({
    super.key,
    required this.opt,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = opt.$2;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        margin: const EdgeInsets.all(3),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? color
              : (isDark ? Colors.transparent : Colors.white),
          borderRadius: BorderRadius.circular(10),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              opt.$4,
              size: 20,
              color: selected ? Colors.white : color.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 4),
            Text(
              opt.$3,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: selected
                    ? Colors.white
                    : Theme.of(
                        context,
                      ).textTheme.bodySmall?.color?.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TaskCategoryTile extends StatelessWidget {
  final CategoryPickerResult? selected;
  final String categoryFor;
  final ValueChanged<CategoryPickerResult> onSelected;
  const TaskCategoryTile({
    super.key,
    required this.selected,
    required this.categoryFor,
    required this.onSelected,
  });

  Color _color(String hex) {
    try {
      return Color(int.parse('FF${hex.replaceAll('#', '')}', radix: 16));
    } catch (_) {
      return Colors.blue;
    }
  }

  Future<void> _pick(BuildContext ctx) async {
    final result = await CategoryPickerPopup.show(
      context: ctx,
      categoryFor: categoryFor,
      initialSelection: selected,
      showSubTypeSelector: true,
      allowCreate: true,
    );
    if (result != null) onSelected(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = selected;
    final accent = s != null ? _color(s.categoryColor) : cs.outline;
    return InkWell(
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: s != null
              ? accent.withValues(alpha: 0.08)
              : cs.surfaceContainerHighest.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: accent.withValues(alpha: s != null ? 0.5 : 0.3),
            width: s != null ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Text(
                s?.categoryIcon ?? '📁',
                style: const TextStyle(fontSize: 24),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: s != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.categoryType,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: accent,
                          ),
                        ),
                        if (s.subType != null) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              s.subType!,
                              style: TextStyle(
                                fontSize: 11,
                                color: accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    )
                  : Text(
                      'Select category',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: s != null ? accent : cs.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class TaskDateTile extends StatelessWidget {
  final String label;
  final DateTime? date;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final ValueChanged<DateTime> onPicked;
  final bool clearable;
  const TaskDateTile({
    super.key,
    required this.label,
    required this.date,
    required this.onPicked,
    this.firstDate,
    this.lastDate,
    this.clearable = false,
  });

  Future<void> _pick(BuildContext ctx) async {
    HapticFeedback.lightImpact();
    final picked = await showDatePicker(
      context: ctx,
      initialDate: date ?? DateTime.now(),
      firstDate: firstDate ?? DateTime(2000),
      lastDate: lastDate ?? DateTime(2100),
    );
    if (picked != null) onPicked(picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hasDate = date != null;
    return InkWell(
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 20,
              color: hasDate ? cs.primary : cs.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              hasDate ? _fmt(date!) : 'Not set',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: hasDate ? cs.primary : cs.onSurfaceVariant,
                fontWeight: hasDate ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            if (clearable && hasDate)
              GestureDetector(
                onTap: () => onPicked(DateTime(0)),
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(Icons.close_rounded, size: 16, color: cs.error),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _fmt(DateTime d) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${m[d.month - 1]} ${d.day}, ${d.year}';
  }
}

class TaskFormCard extends StatelessWidget {
  final Widget child;
  const TaskFormCard({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.15)),
      ),
      child: child,
    );
  }
}

class TaskPrimaryButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool loading;
  final VoidCallback? onTap;
  const TaskPrimaryButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.loading = false,
  });
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton.icon(
        onPressed: loading ? null : onTap,
        icon: loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: FuturisticLoadingIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(icon),
        label: Text(
          label,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: cs.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

// ignore: unused_element
class _TaskDestructiveButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _TaskDestructiveButton({required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
        label: Text(
          label,
          style: const TextStyle(
            color: Colors.red,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Colors.red, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Main page
// ---------------------------------------------------------------------------

class AddEditBucketScreen extends StatefulWidget {
  final String? bucketId;
  final BucketModel? initialBucket;
  const AddEditBucketScreen({super.key, this.bucketId, this.initialBucket});

  @override
  State<AddEditBucketScreen> createState() => _AddEditBucketScreenState();
}

class _AddEditBucketScreenState extends State<AddEditBucketScreen> {
  final _formKey = GlobalKey<FormState>();
  final _uuid = const Uuid();

  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _motivationController = TextEditingController();
  final _outcomeController = TextEditingController();

  BucketModel? _original;
  CategoryPickerResult? _category;
  String? _mediaUrl;
  TaskLocationModel? _selectedLocation;
  List<ChecklistItem> _checklist = [];
  DateTime? _dueDate;
  String _priority = 'medium';
  bool _loading = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.bucketId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _load();
      });
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _motivationController.dispose();
    _outcomeController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await context.read<CategoryProvider>().loadCategoriesByType('bucket');
      if (!mounted) return;
      final provider = context.read<BucketProvider>();
      _original =
          widget.initialBucket ??
          provider.getById(widget.bucketId!) ??
          provider.buckets.where((b) => b.id == widget.bucketId).firstOrNull ??
          await provider.refreshBucket(widget.bucketId!);

      if (_original == null) {
        if (mounted) {
          AppSnackbar.error('Bucket not found');
          Navigator.pop(context);
        }
        return;
      }

      final signedUrls = <String>[];
      for (final p in _original!.details.mediaUrl) {
        signedUrls.add(p);
      }
      if (!mounted) return;
      setState(() {
        _titleController.text = _original!.title;
        _descController.text = _original!.details.description;
        _motivationController.text = _original!.details.motivation;
        _outcomeController.text = _original!.details.outCome;
        _mediaUrl = signedUrls.isNotEmpty ? signedUrls.first : null;
        _selectedLocation = _original!.details.location;
        _checklist = List.from(_original!.checklist);
        _dueDate = _original!.timeline.dueDate;
        _priority = _original!.metadata.priority;
        // Restore category from bucket fields (if any)
        if (_original!.categoryId != null &&
            _original!.categoryId!.isNotEmpty) {
          final cat = context.read<CategoryProvider>().getCategoryById(
            _original!.categoryId!,
          );
          if (cat != null) {
            _category = CategoryPickerResult(
              category: cat,
              subType: _original!.subTypes,
            );
          } else if (_original!.categoryType != null) {
            _category = CategoryPickerResult(
              category: Category(
                id: _original!.categoryId ?? '',
                userId: _original!.userId,
                categoryFor: 'bucket',
                categoryType: _original!.categoryType ?? 'General',
                icon: 'flag',
                color: '#4CAF50',
                isGlobal: false,
                createdAt: DateTime.now(),
              ),
              subType: _original!.subTypes,
            );
          }
        }
      });
    } catch (e) {
      logE('Failed to load bucket: $e');
      if (mounted) AppSnackbar.error('Failed to load bucket');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.bucketId == null ? 'Create bucket' : 'Edit bucket'),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: FuturisticLoadingIndicator())
          : Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Basic info
                    TaskFormCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const TaskSectionHeader(
                            icon: Icons.edit_note_rounded,
                            title: 'Basic info',
                          ),
                          const SizedBox(height: 16),
                          CustomTextField(
                            controller: _titleController,
                            label: 'Title',
                            hint: 'Give your bucket a name',
                            prefixIcon: Icons.title_rounded,
                            required: true,
                            maxLength: 100,
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) {
                                return 'Title is required';
                              }
                              if (v.trim().length < 3) {
                                return 'Title must be at least 3 characters long';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          CustomTextField.multiline(
                            controller: _descController,
                            label: 'Description',
                            hint: 'What do you want to achieve?',
                            maxLines: 3,
                            maxLength: 300,
                          ),
                          const SizedBox(height: 12),
                          CustomTextField.multiline(
                            controller: _motivationController,
                            label: 'Motivation',
                            hint: 'Why is this important to you?',
                            maxLines: 3,
                            maxLength: 300,
                          ),
                          const SizedBox(height: 12),
                          CustomTextField.multiline(
                            controller: _outcomeController,
                            label: 'Expected outcome',
                            hint: 'What will you achieve?',
                            maxLines: 3,
                            maxLength: 300,
                          ),
                          const Divider(height: 32),
                          const TaskSectionHeader(
                            icon: Icons.category_rounded,
                            title: 'Category',
                          ),
                          const SizedBox(height: 12),
                          TaskCategoryTile(
                            selected: _category,
                            categoryFor: CategoryForType.bucket,
                            onSelected: (r) => setState(() => _category = r),
                          ),
                          const Divider(height: 32),
                          TaskPrioritySelector(
                            value: _priority,
                            onChanged: (v) => setState(() => _priority = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    TaskLocationSelectorCard(
                      location: _selectedLocation,
                      onLocationChanged: (loc) =>
                          setState(() => _selectedLocation = loc),
                    ),
                    const SizedBox(height: 14),
                    // Media
                    TaskFormCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TaskSectionHeader(
                            icon: Icons.image_rounded,
                            title: 'Media',
                            trailing: _mediaUrl != null
                                ? IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.red,
                                    ),
                                    onPressed: () =>
                                        setState(() => _mediaUrl = null),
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
                                    .carousel, // single item looks better in carousel or large grid
                                mediaBucket: MediaBucket.bucketMedia,
                                borderRadius: 12,
                                allowDelete:
                                    false, // deleting handled by row icon
                              ),
                            ),
                          const SizedBox(height: 12),
                          if (_mediaUrl == null)
                            OutlinedButton.icon(
                              onPressed: _pickMedia,
                              icon: const Icon(
                                Icons.add_photo_alternate_rounded,
                              ),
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

                    // Timeline
                    TaskFormCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const TaskSectionHeader(
                            icon: Icons.schedule_rounded,
                            title: 'Timeline',
                          ),
                          const SizedBox(height: 14),
                          TaskDateTile(
                            label: 'Due date',
                            date: _dueDate,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(
                              const Duration(days: 365 * 10),
                            ),
                            clearable: true,
                            onPicked: (d) => setState(
                              () => _dueDate = d.year == 0 ? null : d,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Checklist
                    TaskFormCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TaskSectionHeader(
                            icon: Icons.checklist_rounded,
                            title: 'Checklist',
                            trailing: Chip(
                              label: Text('${_checklist.length} tasks'),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (_checklist.isEmpty)
                            Center(
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.checklist_rounded,
                                    size: 40,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant
                                        .withValues(alpha: 0.4),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'No tasks yet — add some below',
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
                            ReorderableListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _checklist.length,
                              onReorderItem: (o, n) {
                                setState(() {
                                  _checklist.insert(n, _checklist.removeAt(o));
                                });
                                HapticFeedback.mediumImpact();
                              },
                              itemBuilder: (_, i) => _ChecklistTile(
                                key: ValueKey(_checklist[i].id),
                                item: _checklist[i],
                                onEdit: () => _editItem(i),
                                onDelete: () =>
                                    setState(() => _checklist.removeAt(i)),
                              ),
                            ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _addItem,
                            icon: const Icon(Icons.add_task_rounded),
                            label: const Text('Add task'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Actions
                    TaskPrimaryButton(
                      label: widget.bucketId == null
                          ? 'Create bucket'
                          : 'Save changes',
                      icon: widget.bucketId == null
                          ? Icons.rocket_launch_rounded
                          : Icons.save_rounded,
                      loading: _saving,
                      onTap: _save,
                    ),

                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
    );
  }

  MediaFileType _fileType(String url) {
    final ext = url.split('.').last.toLowerCase();
    if (['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(ext)) {
      return MediaFileType.image;
    }
    if (['mp4', 'mov', 'avi'].contains(ext)) return MediaFileType.video;
    return MediaFileType.document;
  }

  void _addItem() => showDialog(
    context: context,
    builder: (_) => _ChecklistDialog(
      onSave: (t) => setState(
        () =>
            _checklist.add(ChecklistItem(id: _uuid.v4(), task: t, done: false)),
      ),
    ),
  );

  void _editItem(int i) => showDialog(
    context: context,
    builder: (_) => _ChecklistDialog(
      initialTask: _checklist[i].task,
      onSave: (t) =>
          setState(() => _checklist[i] = _checklist[i].copyWith(task: t)),
    ),
  );

  Future<void> _pickMedia() async {
    try {
      final file = await EnhancedMediaPicker.pickMedia(
        context,
        config: const MediaPickerConfig(
          bucket: MediaBucket.bucketMedia,
          allowCamera: true,
          allowGallery: true,
          allowImage: true,
          allowVideo: true,
          autoCompress: true,
        ),
      );
      if (file != null) setState(() => _mediaUrl = file.path);
    } catch (e) {
      AppSnackbar.error('Failed to pick media');
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    HapticFeedback.mediumImpact();
    if (!_formKey.currentState!.validate()) return;
    if (_category == null) {
      AppSnackbar.warning('Please select a category');
      return;
    }

    setState(() => _saving = true);
    try {
      final provider = context.read<BucketProvider>();
      final userId = Supabase.instance.client.auth.currentUser?.id;
      final settings = context.read<SettingsProvider>().settings;
      final timezone = settings?.localization.timezone;
      if (userId == null) throw Exception('Not authenticated');

      final newBucketId = widget.bucketId ?? _uuid.v4();
      final localFile =
          (_mediaUrl != null &&
              !_mediaUrl!.startsWith('http') &&
              !_mediaUrl!.startsWith(userId))
          ? File(_mediaUrl!)
          : null;

      String? finalMediaUrl = _mediaUrl;
      if (localFile != null) {
        finalMediaUrl = await UniversalMediaService().predictStoragePath(
          file: localFile,
          bucket: MediaBucket.bucketMedia,
          customPath: newBucketId,
        );
        UniversalMediaService().primeLocalCache(finalMediaUrl, localFile.path);
      }

      final bucket = BucketModel(
        id: newBucketId,
        userId: userId,
        categoryId: _category!.categoryId,
        categoryType: _category!.categoryType,
        subTypes: _category!.subType,
        title: _titleController.text.trim(),
        details: BucketDetails(
          description: _descController.text.trim(),
          motivation: _motivationController.text.trim(),
          outCome: _outcomeController.text.trim(),
          mediaUrl: finalMediaUrl != null ? [finalMediaUrl] : [],
          location: _selectedLocation,
        ),
        checklist: _checklist,
        timeline: BucketTimeline(
          addedDate: _original?.timeline.addedDate ?? DateTime.now(),
          startDate:
              _original?.timeline.startDate ??
              (_original?.timeline.addedDate ?? DateTime.now()),
          dueDate: _dueDate,
          completeDate: _original?.timeline.completeDate,
          timezone: _original?.timeline.timezone ?? timezone,
        ),
        metadata: (_original?.metadata ?? BucketMetadata()).copyWith(
          priority: _priority,
        ),
        socialInfo: _original?.socialInfo ?? const BucketSocialInfo(),
        shareInfo: _original?.shareInfo ?? const BucketShareInfo(),
        createdAt: _original?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );

      if (widget.bucketId == null) {
        final created = await provider.createBucket(bucket);
        if (created != null) {
          if (localFile != null && finalMediaUrl != null) {
            unawaited(
              UniversalMediaService().uploadSingle(
                file: localFile,
                bucket: MediaBucket.bucketMedia,
                exactStoragePath: finalMediaUrl,
              ),
            );
          }
          if (mounted) {
            AppSnackbar.success('Bucket added');
            Navigator.pop(context, true);
          }
        } else {
          if (mounted) {
            setState(() => _saving = false);
            AppSnackbar.error('Failed to create bucket');
          }
        }
      } else {
        final ok = await provider.updateBucket(bucket);
        if (ok) {
          if (localFile != null && finalMediaUrl != null) {
            unawaited(
              UniversalMediaService().uploadSingle(
                file: localFile,
                bucket: MediaBucket.bucketMedia,
                exactStoragePath: finalMediaUrl,
              ),
            );
          }
          if (mounted) {
            AppSnackbar.success('Bucket updated');
            Navigator.pop(context, true);
          }
        } else {
          if (mounted) {
            setState(() => _saving = false);
            AppSnackbar.error('Failed to update bucket');
          }
        }
      }
    } catch (e) {
      logE('Error saving bucket: $e');
      if (mounted) {
        setState(() => _saving = false);
        AppSnackbar.error('Failed to save bucket item. Please try again.');
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Local sub‑widgets
// ---------------------------------------------------------------------------

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  const EmptyState({super.key, required this.icon, required this.message});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Column(
          children: [
            Icon(
              icon,
              size: 40,
              color: Theme.of(
                context,
              ).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(
                color: Theme.of(
                  context,
                ).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChecklistTile extends StatelessWidget {
  final ChecklistItem item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _ChecklistTile({
    super.key,
    required this.item,
    required this.onEdit,
    required this.onDelete,
  });
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: const Icon(Icons.drag_indicator_rounded),
        title: Text(item.task),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: onEdit,
            ),
            IconButton(
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: Colors.red,
              ),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class _ChecklistDialog extends StatefulWidget {
  final String? initialTask;
  final ValueChanged<String> onSave;

  const _ChecklistDialog({this.initialTask, required this.onSave});
  @override
  State<_ChecklistDialog> createState() => _ChecklistDialogState();
}

class _ChecklistDialogState extends State<_ChecklistDialog> {
  late final TextEditingController _ctrl;
  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialTask);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initialTask == null ? 'Add task' : 'Edit task'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        maxLines: 3,
        maxLength: 200,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'Describe the task',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final t = _ctrl.text.trim();
            if (t.isNotEmpty) {
              widget.onSave(t);
              Navigator.pop(context);
            }
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
