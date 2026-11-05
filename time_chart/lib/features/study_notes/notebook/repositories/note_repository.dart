// ============================================================
// FILE: lib/features/notes/repositories/note_repository.dart
// PURPOSE: PowerSync & Supabase persistence repository for Cyber Notes
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/note_model.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_note_pdf_service.dart';

class NoteRepository {
  static final NoteRepository _instance = NoteRepository._internal();
  factory NoteRepository() => _instance;
  NoteRepository._internal();

  final _powerSync = PowerSyncService();
  static const String _tableName = 'study_notes';

  String get currentUserId {
    try {
      return PowerSyncService().currentUserId ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Stream notes for a given user from local PowerSync SQLite db in real time
  Stream<List<NoteModel>> watchNotes(String userId) {
    return _powerSync
        .watchQuery(
          'SELECT * FROM $_tableName WHERE user_id = ? ORDER BY is_pinned DESC, updated_at DESC',
          parameters: [userId],
        )
        .map((rows) => rows.map((r) => NoteModel.fromJson(r)).toList());
  }

  /// Get all notes for user
  Future<List<NoteModel>> getNotes(String userId) async {
    try {
      final rows = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE user_id = ? ORDER BY is_pinned DESC, updated_at DESC',
        parameters: [userId],
      );
      return rows.map((r) => NoteModel.fromJson(r)).toList();
    } catch (e) {
      logW('Failed to query study_notes: $e');
      return [];
    }
  }

  /// Create a new note
  Future<NoteModel?> createNote(NoteModel note) async {
    try {
      final effectiveUserId = note.userId.isNotEmpty
          ? note.userId
          : currentUserId;
      final noteId = note.id.isNotEmpty ? note.id : const Uuid().v4();
      final now = DateTime.now();

      final model = note.copyWith(
        id: noteId,
        userId: effectiveUserId,
        createdAt: note.createdAt,
        updatedAt: now,
      );

      final row = model.toRow();
      await _powerSync.insert(_tableName, row);
      logI('📝 Created note: ${model.title} ($noteId)');
      unawaited(StudyNotePdfService.compileAndUploadPdf(note: model));
      return model;
    } catch (e) {
      logE('❌ Failed to insert cyber_note', error: e);
      return null;
    }
  }

  /// Update an existing note
  Future<bool> updateNote(NoteModel note) async {
    try {
      final now = DateTime.now();
      final updated = note.copyWith(updatedAt: now);
      final row = updated.toRow();
      row.remove('id'); // Keep PK untouched

      await _powerSync.update(_tableName, row, note.id);
      logI('📝 Updated note: ${note.id}');
      unawaited(StudyNotePdfService.compileAndUploadPdf(note: updated));
      return true;
    } catch (e) {
      logE('❌ Failed to update cyber_note ${note.id}', error: e);
      return false;
    }
  }

  /// Delete note
  Future<bool> deleteNote(String id) async {
    try {
      await _powerSync.delete(_tableName, id);
      logI('🗑️ Deleted note: $id');
      return true;
    } catch (e) {
      logE('❌ Failed to delete cyber_note $id', error: e);
      return false;
    }
  }

  /// Toggle pin status
  Future<bool> togglePin(String id, bool isPinned) async {
    try {
      final now = DateTime.now().toIso8601String();
      await _powerSync.execute(
        'UPDATE $_tableName SET is_pinned = ?, updated_at = ? WHERE id = ?',
        [isPinned ? 1 : 0, now, id],
      );
      return true;
    } catch (e) {
      logE('❌ Failed to togglePin for cyber_note $id', error: e);
      return false;
    }
  }

  /// Toggle checklist item inside note
  Future<bool> toggleChecklistItem(String noteId, String itemId) async {
    try {
      final rows = await _powerSync.executeQuery(
        'SELECT checklist FROM $_tableName WHERE id = ? LIMIT 1',
        parameters: [noteId],
      );
      if (rows.isEmpty) return false;

      final rawChecklist = rows.first['checklist'];
      dynamic decoded;
      if (rawChecklist is String && rawChecklist.isNotEmpty) {
        decoded = jsonDecode(rawChecklist);
      } else if (rawChecklist is List) {
        decoded = rawChecklist;
      }

      if (decoded is List) {
        final updatedList = decoded.map((item) {
          if (item is Map && item['id'] == itemId) {
            final current =
                item['is_completed'] == true || item['is_completed'] == 1;
            return {...item, 'is_completed': !current};
          }
          return item;
        }).toList();

        final now = DateTime.now().toIso8601String();
        await _powerSync.execute(
          'UPDATE $_tableName SET checklist = ?, updated_at = ? WHERE id = ?',
          [jsonEncode(updatedList), now, noteId],
        );
        return true;
      }
      return false;
    } catch (e) {
      logE('❌ Failed to toggle checklist item in cyber_note $noteId', error: e);
      return false;
    }
  }
}
