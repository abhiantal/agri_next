// ============================================================
// FILE: lib/features/studybook/bottom_sheets/add_edit_subject_sheet.dart
// PURPOSE: Modal sheet to create or edit a study subject and course details
// MODULE: StudyBook Academic Learning System (Follows notebook bottom sheet layout)
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../models/study_subject_model.dart';
import '../providers/study_library_provider.dart';

class AddEditSubjectSheet extends StatefulWidget {
  final StudySubjectModel? subject;

  const AddEditSubjectSheet({super.key, this.subject});

  static Future<void> show(BuildContext context, {StudySubjectModel? subject}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) => AddEditSubjectSheet(subject: subject),
    );
  }

  @override
  State<AddEditSubjectSheet> createState() => _AddEditSubjectSheetState();
}

class _AddEditSubjectSheetState extends State<AddEditSubjectSheet> {
  late TextEditingController _nameController;
  late TextEditingController _codeController;
  late TextEditingController _courseController;
  late TextEditingController _semesterController;

  late String _selectedColorHex;
  late String _selectedIcon;
  bool _isSaving = false;

  final List<String> _colorOptions = [
    '#3B82F6', // Blue
    '#10B981', // Emerald
    '#8B5CF6', // Purple
    '#EC4899', // Pink
    '#F59E0B', // Amber
    '#EF4444', // Red
    '#06B6D4', // Cyan
    '#6366F1', // Indigo
  ];

  final List<Map<String, dynamic>> _iconOptions = [
    {'name': 'school', 'icon': Icons.school_rounded},
    {'name': 'medical', 'icon': Icons.local_hospital_rounded},
    {'name': 'code', 'icon': Icons.code_rounded},
    {'name': 'law', 'icon': Icons.gavel_rounded},
    {'name': 'science', 'icon': Icons.biotech_rounded},
    {'name': 'calc', 'icon': Icons.calculate_rounded},
  ];

  @override
  void initState() {
    super.initState();
    final s = widget.subject;
    _nameController = TextEditingController(text: s?.name ?? '');
    _codeController = TextEditingController(text: s?.code ?? '');
    _courseController = TextEditingController(text: s?.courseName ?? '');
    _semesterController = TextEditingController(text: s?.semester ?? '');
    _selectedColorHex = s?.colorHex ?? '#3B82F6';
    _selectedIcon = s?.icon ?? 'school';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _courseController.dispose();
    _semesterController.dispose();
    super.dispose();
  }

  Color _parseColor(String hex) {
    try {
      final clean = hex.replaceAll('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return const Color(0xFF3B82F6);
    }
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      AppSnackbar.error('Please enter a subject name');
      return;
    }

    setState(() => _isSaving = true);
    final provider = context.read<StudyLibraryProvider>();

    try {
      if (widget.subject != null) {
        final updated = widget.subject!.copyWith(
          name: name,
          code: _codeController.text.trim(),
          courseName: _courseController.text.trim(),
          semester: _semesterController.text.trim(),
          colorHex: _selectedColorHex,
          icon: _selectedIcon,
          updatedAt: DateTime.now(),
        );
        await provider.updateSubject(updated);
        if (mounted) AppSnackbar.success('Subject updated');
      } else {
        final newSubject = StudySubjectModel(
          id: '',
          userId: '',
          name: name,
          code: _codeController.text.trim(),
          courseName: _courseController.text.trim(),
          semester: _semesterController.text.trim(),
          colorHex: _selectedColorHex,
          icon: _selectedIcon,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        await provider.createSubject(newSubject);
        if (mounted) AppSnackbar.success('Subject created');
      }

      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error('Failed to save subject. Please try again.');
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
    final isEditing = widget.subject != null;
    final primaryColor = _parseColor(_selectedColorHex);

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
                  // App Standard Bottom Sheet Header
                  StandardBottomSheetHeader(
                    title: isEditing ? 'Edit Subject' : 'New Study Subject',
                    subtitle: 'Organize curriculum, units & syllabus tree',
                    icon: Icons.auto_stories_rounded,
                    iconColor: primaryColor,
                    showDragHandle: true,
                    showDivider: true,
                    onClose: () => Navigator.pop(context),
                  ),

                  // Form Fields in Scrollable Area
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      children: [
                        CustomTextField(
                          controller: _nameController,
                          label: 'Subject Name',
                          hint:
                              'e.g. Pathology, Data Structures, Constitutional Law',
                          prefixIcon: Icons.menu_book_rounded,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: CustomTextField(
                                controller: _codeController,
                                label: 'Subject Code',
                                hint: 'e.g. PATH201, CS301',
                                prefixIcon: Icons.tag_rounded,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: CustomTextField(
                                controller: _semesterController,
                                label: 'Semester / Year',
                                hint: 'e.g. Sem 4, 2nd Prof',
                                prefixIcon: Icons.calendar_month_rounded,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        CustomTextField(
                          controller: _courseController,
                          label: 'Degree / Course / Exam',
                          hint: 'e.g. MBBS, B.Tech CSE, LLB, UPSC Prelims',
                          prefixIcon: Icons.school_rounded,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Theme Color',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          children: _colorOptions.map((hex) {
                            final isSelected = _selectedColorHex == hex;
                            final color = _parseColor(hex);
                            return GestureDetector(
                              onTap: () =>
                                  setState(() => _selectedColorHex = hex),
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isSelected
                                        ? Colors.white
                                        : Colors.transparent,
                                    width: 2.5,
                                  ),
                                  boxShadow: isSelected
                                      ? [
                                          BoxShadow(
                                            color: color.withValues(alpha: 0.5),
                                            blurRadius: 8,
                                            spreadRadius: 2,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: isSelected
                                    ? const Icon(
                                        Icons.check,
                                        color: Colors.white,
                                        size: 18,
                                      )
                                    : null,
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Subject Icon',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: _iconOptions.map((opt) {
                            final name = opt['name'] as String;
                            final icon = opt['icon'] as IconData;
                            final isSelected = _selectedIcon == name;
                            return GestureDetector(
                              onTap: () => setState(() => _selectedIcon = name),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? primaryColor.withValues(alpha: 0.18)
                                      : (isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.06,
                                              )
                                            : Colors.black.withValues(
                                                alpha: 0.04,
                                              )),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isSelected
                                        ? primaryColor
                                        : colorScheme.outline.withValues(
                                            alpha: 0.1,
                                          ),
                                    width: 1.5,
                                  ),
                                ),
                                child: Icon(
                                  icon,
                                  color: isSelected
                                      ? primaryColor
                                      : (isDark
                                            ? Colors.white70
                                            : Colors.black54),
                                  size: 22,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _handleSave,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor,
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
                                : Text(
                                    isEditing
                                        ? 'Save Changes'
                                        : 'Create Subject',
                                    style: const TextStyle(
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
