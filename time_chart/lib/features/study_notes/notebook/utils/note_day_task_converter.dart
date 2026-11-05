// ============================================================
// FILE: lib/features/notebook/utils/note_day_task_converter.dart
// PURPOSE: Utility to seamlessly convert notebook notes into day tasks
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../personal/category_model/models/category_model.dart';
import '../../../personal/category_model/providers/category_provider.dart';
import '../../../personal/task_model/day_tasks/screens/add_edit_day_task_screen.dart';
import '../models/note_model.dart';

class NoteDayTaskConverter {
  /// Formats all note details into a clean, comprehensive day task description.
  static String formatDescription(NoteModel note) {
    final buffer = StringBuffer();

    // 1. Core Note Content
    if (note.content.trim().isNotEmpty) {
      buffer.writeln(note.content.trim());
    }

    // 2. Academic Curriculum Context
    if (note.chapterTitle.trim().isNotEmpty ||
        note.topicTitle.trim().isNotEmpty) {
      if (buffer.isNotEmpty) buffer.writeln();
      final metaList = <String>[];
      if (note.chapterTitle.trim().isNotEmpty) {
        metaList.add('Chapter: ${note.chapterTitle.trim()}');
      }
      if (note.topicTitle.trim().isNotEmpty) {
        metaList.add('Topic: ${note.topicTitle.trim()}');
      }
      buffer.writeln(metaList.join(' | '));
    }

    // 3. Embedded Checklist Items
    if (note.checklist.isNotEmpty) {
      if (buffer.isNotEmpty) buffer.writeln();
      buffer.writeln('Checklist:');
      for (final item in note.checklist) {
        final checkMark = item.isCompleted ? '[✓]' : '[ ]';
        buffer.writeln('$checkMark ${item.text.trim()}');
      }
    }

    // 4. Tags
    if (note.tags.isNotEmpty) {
      if (buffer.isNotEmpty) buffer.writeln();
      final formattedTags = note.tags
          .map((t) => t.trim().startsWith('#') ? t.trim() : '#${t.trim()}')
          .join(' ');
      buffer.writeln('Tags: $formattedTags');
    }

    return buffer.toString().trim();
  }

  /// Opens [AddEditDayTaskScreen] prefilled with all data from the [note].
  static Future<void> convertToDayTask(
    BuildContext context,
    NoteModel note,
  ) async {
    final title = note.title.trim().isNotEmpty
        ? note.title.trim()
        : (note.topicTitle.trim().isNotEmpty
              ? note.topicTitle.trim()
              : (note.chapterTitle.trim().isNotEmpty
                    ? note.chapterTitle.trim()
                    : 'Notebook Task'));

    final description = formatDescription(note);

    // Initial Media URL (first attachment or sketch if available)
    final mediaUrl = note.mediaUrls.isNotEmpty ? note.mediaUrls.first : null;

    // Resolve matching category from available categories
    String? resolvedCategoryId;
    String? resolvedCategoryName;
    String? resolvedSubType;

    try {
      final categoryProvider = context.read<CategoryProvider>();
      final availableCategories = categoryProvider.getCategoriesByType(
        'day_task',
      );

      Category? matchedCategory;

      // 1. Try matching with note tags
      for (final tag in note.tags) {
        final cleanTag = tag.replaceAll('#', '').trim().toLowerCase();
        final match = availableCategories
            .where((c) => c.categoryType.trim().toLowerCase() == cleanTag)
            .firstOrNull;
        if (match != null) {
          matchedCategory = match;
          break;
        }
      }

      // 2. If academic note, match with study/education/academic categories
      if (matchedCategory == null &&
          (note.noteType == 'academic' || note.subjectId != null)) {
        final studyKeywords = [
          'study',
          'academic',
          'education',
          'college',
          'learning',
          'school',
          'notes',
        ];
        matchedCategory = availableCategories
            .where(
              (c) =>
                  studyKeywords.contains(c.categoryType.trim().toLowerCase()),
            )
            .firstOrNull;
      }

      // 3. Fallback to first available category
      matchedCategory ??= availableCategories.firstOrNull;

      if (matchedCategory != null) {
        resolvedCategoryId = matchedCategory.id;
        resolvedCategoryName = matchedCategory.categoryType;
        resolvedSubType = matchedCategory.subTypes.isNotEmpty
            ? matchedCategory.subTypes.first
            : null;
      }
    } catch (_) {
      // Category provider may not be loaded or required, fallback gracefully
    }

    await AddEditDayTaskScreen.showCreateTask(
      context,
      initialTitle: title,
      initialDescription: description.isNotEmpty ? description : null,
      initialDate: DateTime.now(),
      initialMediaUrl: mediaUrl,
      initialCategoryId: resolvedCategoryId,
      initialCategoryName: resolvedCategoryName,
      initialSubType: resolvedSubType,
    );
  }
}
