// ============================================================
// FILE: lib/features/chats/widgets/input/task_creation_sheet.dart
// PURPOSE: Sheet to create and send a task in chat
// STYLE: Exact match with AddCompetitorSheet (header color, pure black body, sliver layout)
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../model/chat_message_model.dart';
import '../providers/chat_message_provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/features/personal/category_model/widgets/category_picker_popup.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class TaskCreationSheet extends StatefulWidget {
  final String chatId;
  final ChatMessageModel? editMessage;

  const TaskCreationSheet({super.key, required this.chatId, this.editMessage});

  static Future<void> show({
    required BuildContext context,
    required String chatId,
    ChatMessageModel? editMessage,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          TaskCreationSheet(chatId: chatId, editMessage: editMessage),
    );
  }

  @override
  State<TaskCreationSheet> createState() => _TaskCreationSheetState();
}

typedef TaskCreationBottomSheet = TaskCreationSheet;

class _TaskCreationSheetState extends State<TaskCreationSheet> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = TimeOfDay.now();
  String? _existingStatus;
  bool _isSubmitting = false;
  CategoryPickerResult? _selectedCategory;

  bool get isEditing => widget.editMessage != null;

  @override
  void initState() {
    super.initState();
    if (isEditing) {
      final snapshot = widget.editMessage!.metadata;
      final title = (snapshot['title'] as String?)?.isNotEmpty == true
          ? snapshot['title'] as String
          : (widget.editMessage!.textContent ?? '');
      final description = snapshot['description'] as String? ?? '';
      _titleController.text = title;
      _descController.text = description;

      final dueDateStr = snapshot['due_date'] as String?;
      if (dueDateStr != null) {
        final parsedDate = DateTime.tryParse(dueDateStr);
        if (parsedDate != null) {
          final localDate = parsedDate.toLocal();
          _selectedDate = localDate;
          _selectedTime = TimeOfDay.fromDateTime(localDate);
        }
      }
      _existingStatus = snapshot['status'] as String? ?? 'pending';

      final categoryId = snapshot['category_id'] as String?;
      final categoryName = snapshot['category_name'] as String?;
      final subType = snapshot['sub_type'] as String?;
      if (categoryId != null || categoryName != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          final catProvider = context.read<CategoryProvider>();
          await catProvider.loadCategoriesByType('day_task');
          final cat =
              (categoryId != null
                  ? catProvider.getCategoryById(categoryId)
                  : null) ??
              catProvider
                  .getCategoriesByType('day_task')
                  .where(
                    (c) =>
                        c.categoryType.toLowerCase() ==
                        categoryName?.toLowerCase(),
                  )
                  .firstOrNull;
          if (cat != null && mounted) {
            setState(() {
              _selectedCategory = CategoryPickerResult(
                category: cat,
                subType: subType,
              );
            });
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    HapticFeedback.selectionClick();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: Theme.of(context).colorScheme.primary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate && mounted) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _selectTime() async {
    HapticFeedback.selectionClick();
    final TimeOfDay? picked = await TimePickerHelper.showSmartTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null && picked != _selectedTime && mounted) {
      setState(() {
        _selectedTime = picked;
      });
    }
  }

  Future<void> _pickCategory() async {
    HapticFeedback.selectionClick();
    final result = await CategoryPickerPopup.show(
      context: context,
      categoryFor: 'day_task',
      initialSelection: _selectedCategory,
      showSubTypeSelector: true,
      allowCreate: true,
    );
    if (result != null && mounted) {
      setState(() {
        _selectedCategory = result;
      });
    }
  }

  Color _parseColor(String? hex) {
    if (hex == null || hex.isEmpty) return const Color(0xFF00A884);
    try {
      return Color(int.parse('FF${hex.replaceAll('#', '')}', radix: 16));
    } catch (_) {
      return const Color(0xFF00A884);
    }
  }

  Future<void> _submitTask() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      AppSnackbar.warning('Please enter a task title');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final provider = context.read<ChatMessageProvider>();

      final dueDate = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

      if (isEditing) {
        await provider.updateSharedTaskMessage(
          messageId: widget.editMessage!.id,
          title: title,
          description: _descController.text.trim(),
          dueDate: dueDate,
          status: _existingStatus,
          categoryId: _selectedCategory?.categoryId,
          categoryName: _selectedCategory?.categoryType,
          categoryIcon: _selectedCategory?.categoryIcon,
          categoryColor: _selectedCategory?.categoryColor,
          subType: _selectedCategory?.subType,
        );

        if (mounted) {
          Navigator.pop(context, true);
          AppSnackbar.success('Task updated successfully');
        }
      } else {
        await provider.sendSharedTaskMessage(
          title: title,
          description: _descController.text.trim(),
          dueDate: dueDate,
          categoryId: _selectedCategory?.categoryId,
          categoryName: _selectedCategory?.categoryType,
          categoryIcon: _selectedCategory?.categoryIcon,
          categoryColor: _selectedCategory?.categoryColor,
          subType: _selectedCategory?.subType,
        );

        if (mounted) {
          Navigator.pop(context, true);
          AppSnackbar.success('Task created and sent');
        }
      }
    } catch (e, s) {
      logE('Task creation failed', error: e, stackTrace: s);
      AppSnackbar.error(
        isEditing ? 'Failed to update task' : 'Failed to create task',
        description: 'Unable to save task details. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                child: CustomScrollView(
                  controller: scrollController,
                  slivers: [
                    StandardBottomSheetHeader.sliver(
                      title: isEditing ? 'Edit Task' : 'Create Task',
                      subtitle: isEditing
                          ? 'Modify your shared chat task'
                          : 'Assign and share a task in chat',
                      icon: Icons.assignment_add,
                      showDragHandle: true,
                    ),

                    // Body
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          // Task Title Section
                          _buildSectionTitle(
                            'Task Title',
                            isDark: isDark,
                            theme: theme,
                          ),
                          const SizedBox(height: 8),
                          CustomTextField(
                            controller: _titleController,
                            hint: 'What needs to be done?',
                            prefixIcon: Icons.task_alt_rounded,
                            borderRadius: BorderRadius.circular(16),
                            fillColor: isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.white,
                            borderColor: isDark
                                ? Colors.white10
                                : Colors.black12,
                          ),

                          const SizedBox(height: 20),

                          // Description Section
                          _buildSectionTitle(
                            'Description (Optional)',
                            isDark: isDark,
                            theme: theme,
                          ),
                          const SizedBox(height: 8),
                          CustomTextField(
                            controller: _descController,
                            hint: 'Add more details...',
                            prefixIcon: Icons.description_outlined,
                            maxLines: 3,
                            borderRadius: BorderRadius.circular(16),
                            fillColor: isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.white,
                            borderColor: isDark
                                ? Colors.white10
                                : Colors.black12,
                          ),

                          const SizedBox(height: 20),

                          // Category Section
                          _buildCategorySelector(isDark: isDark, theme: theme),

                          const SizedBox(height: 20),

                          // Date & Time Section
                          _buildSectionTitle(
                            'Due Date & Time',
                            isDark: isDark,
                            theme: theme,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              // Date Picker Card
                              Expanded(
                                child: InkWell(
                                  onTap: _selectDate,
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 14,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.05)
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: isDark
                                            ? Colors.white10
                                            : Colors.black12,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.calendar_today_rounded,
                                          size: 18,
                                          color: isDark
                                              ? Colors.white70
                                              : theme.colorScheme.primary,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Date',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: isDark
                                                      ? Colors.white54
                                                      : Colors.black45,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                DateFormat(
                                                  'MMM dd, yyyy',
                                                ).format(_selectedDate),
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: isDark
                                                      ? Colors.white
                                                      : Colors.black87,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),

                              // Time Picker Card
                              Expanded(
                                child: InkWell(
                                  onTap: _selectTime,
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 14,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.05)
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: isDark
                                            ? Colors.white10
                                            : Colors.black12,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.access_time_rounded,
                                          size: 18,
                                          color: isDark
                                              ? Colors.white70
                                              : theme.colorScheme.primary,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Time',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: isDark
                                                      ? Colors.white54
                                                      : Colors.black45,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                TimePickerHelper.formatTimeOfDay(
                                                  _selectedTime,
                                                ),
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: isDark
                                                      ? Colors.white
                                                      : Colors.black87,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 32),

                          // Submit Action Button
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: FilledButton(
                              onPressed: _isSubmitting ? null : _submitTask,
                              style: FilledButton.styleFrom(
                                backgroundColor: theme.colorScheme.primary,
                                foregroundColor: theme.colorScheme.onPrimary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                elevation: 0,
                              ),
                              child: _isSubmitting
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: FuturisticLoadingIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      isEditing ? 'Update Task' : 'Send Task',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                            ),
                          ),

                          const SizedBox(height: 20),
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSectionTitle(
    String title, {
    required bool isDark,
    required ThemeData theme,
  }) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.bold,
        color: isDark ? Colors.white70 : theme.colorScheme.primary,
        letterSpacing: 0.2,
      ),
    );
  }

  Widget _buildCategorySelector({
    required bool isDark,
    required ThemeData theme,
  }) {
    final catColor = _selectedCategory != null
        ? _parseColor(_selectedCategory!.categoryColor)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Category', isDark: isDark, theme: theme),
        const SizedBox(height: 8),
        InkWell(
          onTap: _pickCategory,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: catColor != null
                    ? catColor.withValues(alpha: 0.6)
                    : (isDark ? Colors.white10 : Colors.black12),
                width: catColor != null ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: catColor != null
                        ? catColor.withValues(alpha: 0.15)
                        : (isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.04)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _selectedCategory?.categoryIcon ?? '📁',
                    style: const TextStyle(fontSize: 20),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _selectedCategory != null
                            ? 'Category'
                            : 'Select Category',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white54 : Colors.black45,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _selectedCategory != null
                            ? (_selectedCategory!.subType != null &&
                                      _selectedCategory!.subType!.isNotEmpty
                                  ? '${_selectedCategory!.categoryType} • ${_selectedCategory!.subType}'
                                  : _selectedCategory!.categoryType)
                            : 'Choose Category (e.g. Work, Study, Health)',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: _selectedCategory != null
                              ? FontWeight.w600
                              : FontWeight.normal,
                          color: _selectedCategory != null
                              ? (isDark ? Colors.white : Colors.black87)
                              : (isDark ? Colors.white38 : Colors.black38),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.keyboard_arrow_right_rounded,
                  color: isDark ? Colors.white54 : Colors.black45,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
