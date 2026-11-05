// ============================================================
// FILE: lib/features/notes/bottom_sheet/note_nova_ai_bottom_sheet.dart
// PURPOSE: Bottom sheet for Nova AI Note Copilot capabilities
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

enum NoteAiAction {
  polishMarkdown,
  extractChecklist,
  executiveSummary,
  brainstormNextSteps,
}

class NoteNovaAiBottomSheet extends StatelessWidget {
  const NoteNovaAiBottomSheet({super.key});

  static Future<NoteAiAction?> show(BuildContext context) {
    return showModalBottomSheet<NoteAiAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => const NoteNovaAiBottomSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.62,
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
                    title: 'Nova AI Note Copilot',
                    subtitle:
                        'Intelligent editing, task extraction, and synthesis',
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF00F2FE), Color(0xFF8B5CF6)],
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Options
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      children: [
                        _buildOptionTile(
                          context: context,
                          icon: Icons.format_paint_rounded,
                          iconColor: const Color(0xFF00F2FE),
                          title: 'Format & Polish Markdown',
                          subtitle:
                              'Cleans typos, structures headings, and enhances clarity',
                          action: NoteAiAction.polishMarkdown,
                        ),
                        const SizedBox(height: 8),
                        _buildOptionTile(
                          context: context,
                          icon: Icons.checklist_rounded,
                          iconColor: const Color(0xFF10B981),
                          title: 'Extract Actionable Checklist',
                          subtitle:
                              'Discovers action items and generates interactive check tasks',
                          action: NoteAiAction.extractChecklist,
                        ),
                        const SizedBox(height: 8),
                        _buildOptionTile(
                          context: context,
                          icon: Icons.summarize_rounded,
                          iconColor: const Color(0xFFF59E0B),
                          title: 'Executive Summary',
                          subtitle:
                              'Appends a high-impact TL;DR at the top of your note',
                          action: NoteAiAction.executiveSummary,
                        ),
                        const SizedBox(height: 8),
                        _buildOptionTile(
                          context: context,
                          icon: Icons.lightbulb_outline_rounded,
                          iconColor: const Color(0xFF8B5CF6),
                          title: 'Expand & Brainstorm Ideas',
                          subtitle:
                              'Synthesizes insights, creative extensions, and next steps',
                          action: NoteAiAction.brainstormNextSteps,
                        ),
                      ],
                    ),
                  ),

                  Divider(
                    height: 1,
                    color: colorScheme.outline.withValues(alpha: 0.15),
                  ),

                  // Cancel Button
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Close'),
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

  Widget _buildOptionTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required NoteAiAction action,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.mediumImpact();
          Navigator.pop(context, action);
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surfaceContainer : colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.25),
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
                        color: colorScheme.onSurface,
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
