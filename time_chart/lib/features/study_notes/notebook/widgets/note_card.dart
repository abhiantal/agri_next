// ============================================================
// FILE: lib/features/notes/widgets/note_card.dart
// PURPOSE: Harmonized note card with dynamic color adaptation, media previews,
//          and interactive checklist support
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import '../models/note_model.dart';
import '../providers/note_provider.dart';

class NoteCard extends StatelessWidget {
  final NoteModel note;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onConvertToTask;

  const NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    this.onLongPress,
    this.onConvertToTask,
  });

  Color _parseHex(String hex) {
    try {
      final clean = hex.replaceAll('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return const Color(0xFF0F172A);
    }
  }

  List<EnhancedMediaFile> _buildMediaFiles() {
    return note.mediaUrls.take(3).map((urlOrPath) {
      final file = File(urlOrPath);
      if (file.existsSync()) {
        return EnhancedMediaFile.fromFile(file: file, id: urlOrPath);
      } else {
        return EnhancedMediaFile.fromUrl(id: urlOrPath, url: urlOrPath);
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final noteColor = _parseHex(note.colorHex);
    final isDefaultColor =
        note.colorHex.toUpperCase() == '#0F172A' ||
        note.colorHex.toUpperCase() == '#000000';

    final Color cardBackground = isDefaultColor
        ? colorScheme.surface
        : (isDark
              ? Color.alphaBlend(
                  noteColor.withValues(alpha: 0.12),
                  colorScheme.surface,
                )
              : Color.alphaBlend(
                  noteColor.withValues(alpha: 0.07),
                  colorScheme.surface,
                ));

    final Color accentBorder = isDefaultColor
        ? colorScheme.outlineVariant.withValues(alpha: 0.35)
        : noteColor.withValues(alpha: 0.5);

    final Color defaultPinColor = isDark
        ? const Color(0xFF00F2FE)
        : colorScheme.primary;
    final Color pinTintColor = isDefaultColor ? defaultPinColor : noteColor;
    final Color pinContentColor =
        (!isDark && pinTintColor.computeLuminance() > 0.45)
        ? colorScheme.primary
        : pinTintColor;

    final mediaList = _buildMediaFiles();

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: accentBorder,
            width: isDefaultColor ? 1.0 : 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top Bar: Pinned badge & Quick Action
            Row(
              children: [
                if (note.isPinned)
                  Flexible(
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: pinTintColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: pinTintColor.withValues(alpha: 0.5),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.push_pin_rounded,
                            size: 11,
                            color: pinContentColor,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              'PINNED',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                                color: pinContentColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                const Spacer(),

                // Note date
                Text(
                  DateFormat('MMM d').format(note.updatedAt),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(width: 8),

                // Quick Pin Toggle
                GestureDetector(
                  onTap: () => context.read<NoteProvider>().togglePin(note.id),
                  child: Icon(
                    note.isPinned
                        ? Icons.push_pin_rounded
                        : Icons.push_pin_outlined,
                    size: 16,
                    color: note.isPinned
                        ? pinContentColor
                        : colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                  ),
                ),
                if (onConvertToTask != null) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: onConvertToTask,
                    child: Tooltip(
                      message: 'Add to Day Task',
                      child: Icon(
                        Icons.add_task_rounded,
                        size: 16,
                        color: const Color(0xFF10B981).withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                ],
              ],
            ),

            // Attached Media Preview if any
            if (mediaList.isNotEmpty) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  height: 100,
                  width: double.infinity,
                  child: EnhancedMediaDisplay(
                    mediaFiles: mediaList,
                    config: const MediaDisplayConfig(
                      layoutMode: MediaLayoutMode.carousel,
                      maxHeight: 100,
                      allowDelete: false,
                      mediaBucket: MediaBucket.notesMedia,
                    ),
                  ),
                ),
              ),
            ],

            if (note.title.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                note.title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : colorScheme.onSurface,
                  letterSpacing: -0.3,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],

            if (note.content.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                note.content,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.75)
                      : colorScheme.onSurfaceVariant,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],

            // Embedded Checklist Blocks
            if (note.checklist.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...note.checklist.take(2).map((item) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: GestureDetector(
                    onTap: () {
                      context.read<NoteProvider>().toggleChecklistItem(
                        note.id,
                        item.id,
                      );
                    },
                    child: Row(
                      children: [
                        Icon(
                          item.isCompleted
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          size: 13,
                          color: item.isCompleted
                              ? const Color(0xFF10B981)
                              : colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.5,
                                ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            item.text,
                            style: TextStyle(
                              fontSize: 11,
                              color: item.isCompleted
                                  ? (isDark ? Colors.white38 : Colors.grey)
                                  : (isDark
                                        ? Colors.white
                                        : colorScheme.onSurface),
                              decoration: item.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              if (note.checklist.length > 2)
                Text(
                  '+${note.checklist.length - 2} more items',
                  style: TextStyle(
                    fontSize: 9,
                    color: isDark
                        ? Colors.white38
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
            ],

            // Tags Pill Row
            if (note.tags.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: note.tags.take(3).map((tag) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? Colors.white70
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
