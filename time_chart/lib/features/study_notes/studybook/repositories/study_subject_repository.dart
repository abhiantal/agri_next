// ============================================================
// FILE: lib/features/studybook/repositories/study_subject_repository.dart
// PURPOSE: PowerSync SQLite persistence & real-time streams for study_subjects
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'package:uuid/uuid.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/study_subject_model.dart';

class StudySubjectRepository {
  static final StudySubjectRepository _instance =
      StudySubjectRepository._internal();
  factory StudySubjectRepository() => _instance;
  StudySubjectRepository._internal();

  /// Creates an isolated instance with injectable PowerSync dependency for testing.
  StudySubjectRepository.withDependencies({PowerSyncService? powerSync})
    : _injectedPowerSync = powerSync;

  PowerSyncService? _injectedPowerSync;
  PowerSyncService get _powerSync => _injectedPowerSync ?? PowerSyncService();
  static const String _tableName = 'study_subjects';

  String get currentUserId {
    try {
      return _powerSync.currentUserId ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Real-time stream of all subjects belonging to user
  Stream<List<StudySubjectModel>> watchSubjects(String userId) {
    if (userId.isEmpty) {
      return Stream.value(const <StudySubjectModel>[]);
    }
    return _powerSync
        .watchQuery(
          'SELECT * FROM $_tableName WHERE user_id = ? ORDER BY course_name ASC, semester ASC, name ASC',
          parameters: [userId],
        )
        .map((rows) => rows.map((r) => StudySubjectModel.fromJson(r)).toList());
  }

  /// Get all subjects for a user
  Future<List<StudySubjectModel>> getSubjects(String userId) async {
    if (userId.isEmpty) return [];
    try {
      final rows = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE user_id = ? ORDER BY course_name ASC, semester ASC, name ASC',
        parameters: [userId],
      );
      return rows.map((r) => StudySubjectModel.fromJson(r)).toList();
    } catch (e) {
      logW('Failed to query study_subjects: $e');
      return [];
    }
  }

  /// Get a single subject by ID (scoped to active user when available)
  Future<StudySubjectModel?> getSubjectById(String id, {String? userId}) async {
    try {
      final uid = (userId != null && userId.isNotEmpty)
          ? userId
          : currentUserId;
      if (uid.isEmpty) return null;
      final rows = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE id = ? AND user_id = ? LIMIT 1',
        parameters: [id, uid],
      );
      if (rows.isEmpty) return null;
      return StudySubjectModel.fromJson(rows.first);
    } catch (e) {
      logE('Failed to get subject by ID $id: $e');
      return null;
    }
  }

  /// Create a new subject with syllabus
  Future<StudySubjectModel?> createSubject(StudySubjectModel subject) async {
    try {
      final effectiveUserId = subject.userId.isNotEmpty
          ? subject.userId
          : currentUserId;
      if (effectiveUserId.isEmpty) {
        logW('Cannot insert study_subject without authenticated user_id');
        return null;
      }
      final subjectId = subject.id.isNotEmpty ? subject.id : const Uuid().v4();
      final now = DateTime.now();

      final model = subject.copyWith(
        id: subjectId,
        userId: effectiveUserId,
        createdAt: now,
        updatedAt: now,
      );

      final row = model.toRow();
      await _powerSync.insert(_tableName, row);
      logI('📚 Created study subject: ${model.name} ($subjectId)');
      return model;
    } catch (e) {
      logE('❌ Failed to insert study_subject', error: e);
      return null;
    }
  }

  /// Update an existing subject
  Future<bool> updateSubject(StudySubjectModel subject) async {
    try {
      final uid = subject.userId.isNotEmpty ? subject.userId : currentUserId;
      final activeUid = currentUserId;
      if (uid.isEmpty || (activeUid.isNotEmpty && uid != activeUid)) {
        logW('Unauthorized or missing user_id for study_subject ${subject.id}');
        return false;
      }
      final existing = await _powerSync.executeQuery(
        'SELECT id FROM $_tableName WHERE id = ? AND user_id = ? LIMIT 1',
        parameters: [subject.id, uid],
      );
      if (existing.isEmpty) {
        logW(
          'Refused update on unowned or missing study_subject ${subject.id}',
        );
        return false;
      }

      final now = DateTime.now();
      final updated = subject.copyWith(userId: uid, updatedAt: now);
      final row = updated.toRow();
      row.remove('id');

      await _powerSync.update(_tableName, row, subject.id);
      logI('📝 Updated study subject: ${subject.name} (${subject.id})');
      return true;
    } catch (e) {
      logE('❌ Failed to update study_subject ${subject.id}', error: e);
      return false;
    }
  }

  /// Delete a subject and cascading related content
  Future<bool> deleteSubject(String id, {String? userId}) async {
    try {
      final uid = (userId != null && userId.isNotEmpty)
          ? userId
          : currentUserId;
      if (uid.isEmpty) return false;
      final existing = await _powerSync.executeQuery(
        'SELECT id FROM $_tableName WHERE id = ? AND user_id = ? LIMIT 1',
        parameters: [id, uid],
      );
      if (existing.isEmpty) {
        logW('Refused delete on unowned or missing study_subject $id');
        return false;
      }

      await _powerSync.delete(_tableName, id);
      logI('🗑️ Deleted study subject: $id');
      return true;
    } catch (e) {
      logE('❌ Failed to delete study_subject $id', error: e);
      return false;
    }
  }
}
