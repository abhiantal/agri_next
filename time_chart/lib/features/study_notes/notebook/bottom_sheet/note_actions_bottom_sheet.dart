// ============================================================
// FILE: lib/features/notes/bottom_sheet/note_actions_bottom_sheet.dart
// PURPOSE: Bottom sheet for note actions (Pin, Convert to Task, Share, Delete)
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../models/note_model.dart';

enum NoteActionType {
  togglePin,
  convertToDayTask,
  changeColor,
  editTags,
  exportPdf,
  shareText,
  delete,
}

class NoteActionsBottomSheet extends StatelessWidget {
  final NoteModel note;

  const NoteActionsBottomSheet({super.key, required this.note});

  static Future<NoteActionType?> show(
    BuildContext context, {
    required NoteModel note,
  }) {
    return showModalBottomSheet<NoteActionType>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => NoteActionsBottomSheet(note: note),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.58,
      minChildSize: 0.4,
      maxChildSize: 0.85,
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
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: note.title.isEmpty ? 'Untitled Note' : note.title,
                    subtitle: 'Note Options & Integrations',
                    icon: Icons.article_rounded,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Actions List
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      children: [
                        _buildTile(
                          context: context,
                          icon: note.isPinned
                              ? Icons.push_pin_rounded
                              : Icons.push_pin_outlined,
                          iconColor: const Color(0xFF00F2FE),
                          title: note.isPinned
                              ? 'Unpin from Top'
                              : 'Pin to Top',
                          subtitle:
                              'Keep this note pinned to the top of your list',
                          action: NoteActionType.togglePin,
                        ),
                        const SizedBox(height: 8),
                        _buildTile(
                          context: context,
                          icon: Icons.add_task_rounded,
                          iconColor: const Color(0xFF10B981),
                          title: 'Add to Day Task',
                          subtitle:
                              'Open Day Task screen prefilled with this note',
                          action: NoteActionType.convertToDayTask,
                        ),
                        const SizedBox(height: 8),
                        _buildTile(
                          context: context,
                          icon: Icons.palette_outlined,
                          iconColor: const Color(0xFFF59E0B),
                          title: 'Change Note Color',
                          subtitle: 'Customize ambient tone and accent color',
                          action: NoteActionType.changeColor,
                        ),
                        const SizedBox(height: 8),
                        _buildTile(
                          context: context,
                          icon: Icons.tag_rounded,
                          iconColor: const Color(0xFF8B5CF6),
                          title: 'Manage Tags',
                          subtitle: 'Add or modify tags on this note',
                          action: NoteActionType.editTags,
                        ),
                        const SizedBox(height: 8),
                        _buildTile(
                          context: context,
                          icon: Icons.picture_as_pdf_rounded,
                          iconColor: const Color(0xFFD97706),
                          title: 'Export / Download as PDF',
                          subtitle: 'High-quality academic printable PDF',
                          action: NoteActionType.exportPdf,
                        ),
                        const SizedBox(height: 8),
                        _buildTile(
                          context: context,
                          icon: Icons.share_rounded,
                          iconColor: const Color(0xFF3B82F6),
                          title: 'Copy Note Text',
                          subtitle:
                              'Copy full note title & content to clipboard',
                          action: NoteActionType.shareText,
                        ),
                        const SizedBox(height: 8),
                        _buildTile(
                          context: context,
                          icon: Icons.delete_outline_rounded,
                          iconColor: const Color(0xFFEF4444),
                          title: 'Delete Note',
                          subtitle:
                              'Permanently remove this note from your storage',
                          action: NoteActionType.delete,
                          isDestructive: true,
                        ),
                      ],
                    ),
                  ),

                  Divider(
                    height: 1,
                    color: colorScheme.outline.withValues(alpha: 0.15),
                  ),

                  // Close Button
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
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

  Widget _buildTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required NoteActionType action,
    bool isDestructive = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.pop(context, action);
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surfaceContainer : colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDestructive
                  ? const Color(0xFFEF4444).withValues(alpha: 0.3)
                  : colorScheme.outlineVariant.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isDestructive
                            ? const Color(0xFFEF4444)
                            : colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
