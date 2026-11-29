// ============================================================
// FILE: lib/features/notes/repositories/note_repository.dart
// PURPOSE: PowerSync & Supabase persistence repository for Cyber Notes
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/note_model.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_note_pdf_service.dart';

class NoteRepository {
  static final NoteRepository _instance = NoteRepository._internal();
  factory NoteRepository() => _instance;
  NoteRepository._internal();

  /// Creates an isolated instance with custom dependencies (used for unit/integration testing).
  NoteRepository.withDependencies({
    PowerSyncService? powerSync,
    SupabaseClient? supabaseClient,
    Future<String?> Function({required NoteModel note, String? subjectName})?
    pdfCompiler,
  }) : _injectedPowerSync = powerSync,
       _injectedSupabase = supabaseClient,
       _pdfCompiler = pdfCompiler;

  PowerSyncService? _injectedPowerSync;
  SupabaseClient? _injectedSupabase;
  Future<String?> Function({required NoteModel note, String? subjectName})?
  _pdfCompiler;

  PowerSyncService get _powerSync => _injectedPowerSync ?? PowerSyncService();
  static const String _tableName = 'study_notes';

  String get currentUserId {
    try {
      return _powerSync.currentUserId ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Stream notes for a given user from local PowerSync SQLite db in real time
  Stream<List<NoteModel>> watchNotes(String userId) {
    if (userId.isEmpty) {
      return Stream.value(const <NoteModel>[]);
    }
    return _powerSync
        .watchQuery(
          'SELECT * FROM $_tableName WHERE user_id = ? ORDER BY is_pinned DESC, updated_at DESC',
          parameters: [userId],
        )
        .map((rows) => rows.map((r) => NoteModel.fromJson(r)).toList());
  }

  /// Get all notes for user
  Future<List<NoteModel>> getNotes(String userId) async {
    if (userId.isEmpty) return [];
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

  /// Fetch a single study note by ID across local PowerSync cache or Supabase (read-only safe).
  Future<NoteModel?> getNoteById(String noteId, {String? userId}) async {
    if (noteId.isEmpty) return null;
    try {
      final hasLocalDb = _injectedPowerSync != null || _powerSync.isInitialized;
      if (hasLocalDb) {
        final uid = (userId != null && userId.isNotEmpty)
            ? userId
            : currentUserId;
        if (uid.isNotEmpty) {
          final ownedRows = await _powerSync.executeQuery(
            'SELECT * FROM $_tableName WHERE id = ? AND user_id = ? LIMIT 1',
            parameters: [noteId, uid],
          );
          if (ownedRows.isNotEmpty) {
            return NoteModel.fromJson(ownedRows.first);
          }
        }

        final anyLocalRows = await _powerSync.executeQuery(
          'SELECT * FROM $_tableName WHERE id = ? LIMIT 1',
          parameters: [noteId],
        );
        if (anyLocalRows.isNotEmpty) {
          return NoteModel.fromJson(anyLocalRows.first);
        }
      }

      try {
        final client = _injectedSupabase ?? Supabase.instance.client;
        final remoteRow = await client
            .from(_tableName)
            .select()
            .eq('id', noteId)
            .maybeSingle();
        if (remoteRow != null) {
          return NoteModel.fromJson(Map<String, dynamic>.from(remoteRow));
        }
      } catch (remoteErr) {
        logW('Non-fatal remote study_note lookup skip ($noteId): $remoteErr');
      }
    } catch (e) {
      logW('Failed to fetch study_note $noteId: $e');
    }
    return null;
  }

  /// Create a new note
  Future<NoteModel?> createNote(NoteModel note) async {
    try {
      final effectiveUserId = note.userId.isNotEmpty
          ? note.userId
          : currentUserId;
      if (effectiveUserId.isEmpty) {
        logW('Cannot insert study_note without authenticated user_id');
        return null;
      }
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
      final compiler = _pdfCompiler ?? StudyNotePdfService.compileAndUploadPdf;
      unawaited(compiler(note: model));
      return model;
    } catch (e) {
      logE('❌ Failed to insert study_note', error: e);
      return null;
    }
  }

  /// Update an existing note
  Future<bool> updateNote(NoteModel note) async {
    try {
      final uid = note.userId.isNotEmpty ? note.userId : currentUserId;
      final activeUid = currentUserId;
      if (uid.isEmpty || (activeUid.isNotEmpty && uid != activeUid)) {
        logW('Unauthorized or missing user_id for study_note ${note.id}');
        return false;
      }
      final existing = await _powerSync.executeQuery(
        'SELECT id FROM $_tableName WHERE id = ? AND user_id = ? LIMIT 1',
        parameters: [note.id, uid],
      );
      if (existing.isEmpty) {
        logW('Refused update on unowned or missing study_note ${note.id}');
        return false;
      }

      final now = DateTime.now();
      final updated = note.copyWith(userId: uid, updatedAt: now);
      final row = updated.toRow();
      row.remove('id'); // Keep PK untouched

      await _powerSync.update(_tableName, row, note.id);
      logI('📝 Updated note: ${note.id}');
      final compiler = _pdfCompiler ?? StudyNotePdfService.compileAndUploadPdf;
      unawaited(compiler(note: updated));
      return true;
    } catch (e) {
      logE('❌ Failed to update study_note ${note.id}', error: e);
      return false;
    }
  }

  /// Delete note and purge associated cloud storage files
  Future<bool> deleteNote(String id, {String? userId}) async {
    try {
      final uid = (userId != null && userId.isNotEmpty)
          ? userId
          : currentUserId;
      if (uid.isEmpty) {
        logW('Cannot delete study_note $id without authenticated user_id');
        return false;
      }
      final existing = await _powerSync.executeQuery(
        'SELECT id FROM $_tableName WHERE id = ? AND user_id = ? LIMIT 1',
        parameters: [id, uid],
      );
      if (existing.isEmpty) {
        logW('Refused delete on unowned or missing study_note $id');
        return false;
      }

      await _powerSync.delete(_tableName, id);
      logI('🗑️ Deleted note: $id');

      // Asynchronously purge associated cloud media files from Supabase storage
      _purgeNoteCloudStorage(id, userId: uid).ignore();

      return true;
    } catch (e) {
      logE('❌ Failed to delete study_note $id', error: e);
      return false;
    }
  }

  Future<void> _purgeNoteCloudStorage(String noteId, {String? userId}) async {
    try {
      final effectiveUserId = (userId != null && userId.isNotEmpty)
          ? userId
          : currentUserId;
      if (effectiveUserId.isEmpty) return;

      final client = _injectedSupabase ?? Supabase.instance.client;
      final storage = client.storage.from('notes-media');
      final folderPath = '$effectiveUserId/$noteId/notes-media';
      final files = await storage.list(path: folderPath);
      if (files.isNotEmpty) {
        final toDelete = files.map((f) => '$folderPath/${f.name}').toList();
        await storage.remove(toDelete);
        logI('🗑️ Purged ${toDelete.length} cloud files from $folderPath');
      }

      final rootFolder = '$effectiveUserId/$noteId';
      final rootFiles = await storage.list(path: rootFolder);
      final directFiles = rootFiles
          .where((f) => f.id != null && f.name != 'notes-media')
          .map((f) => '$rootFolder/${f.name}')
          .toList();
      if (directFiles.isNotEmpty) {
        await storage.remove(directFiles);
      }
    } catch (e) {
      logW('⚠️ Non-fatal note cloud storage purge warning: $e');
    }
  }

  /// Toggle pin status
  Future<bool> togglePin(String id, bool isPinned, {String? userId}) async {
    try {
      final uid = (userId != null && userId.isNotEmpty)
          ? userId
          : currentUserId;
      if (uid.isEmpty) return false;
      final now = DateTime.now().toIso8601String();
      await _powerSync.execute(
        'UPDATE $_tableName SET is_pinned = ?, updated_at = ? WHERE id = ? AND user_id = ?',
        [isPinned ? 1 : 0, now, id, uid],
      );
      return true;
    } catch (e) {
      logE('❌ Failed to togglePin for study_note $id', error: e);
      return false;
    }
  }

  /// Toggle checklist item inside note
  Future<bool> toggleChecklistItem(
    String noteId,
    String itemId, {
    String? userId,
  }) async {
    try {
      final uid = (userId != null && userId.isNotEmpty)
          ? userId
          : currentUserId;
      if (uid.isEmpty) return false;

      final rows = await _powerSync.executeQuery(
        'SELECT checklist FROM $_tableName WHERE id = ? AND user_id = ? LIMIT 1',
        parameters: [noteId, uid],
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
                item['is_completed'] == true ||
                item['is_completed'] == 1 ||
                item['is_completed'] == 'true';
            return {...item, 'is_completed': !current};
          }
          return item;
        }).toList();

        final now = DateTime.now().toIso8601String();
        await _powerSync.execute(
          'UPDATE $_tableName SET checklist = ?, updated_at = ? WHERE id = ? AND user_id = ?',
          [jsonEncode(updatedList), now, noteId, uid],
        );
        return true;
      }
      return false;
    } catch (e) {
      logE('❌ Failed to toggle checklist item in study_note $noteId', error: e);
      return false;
    }
  }
}
