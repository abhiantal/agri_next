// ============================================================
// FILE: lib/features/studybook/services/study_ecosystem_bridge_service.dart
// PURPOSE: Ecosystem bridges between StudyBook syllabus topics, DayTasks, Pomodoro, and LongGoals
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'package:uuid/uuid.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/study_subject_model.dart';

class StudyEcosystemBridgeService {
  static final StudyEcosystemBridgeService _instance =
      StudyEcosystemBridgeService._internal();
  factory StudyEcosystemBridgeService() => _instance;
  StudyEcosystemBridgeService._internal();

  final _powerSync = PowerSyncService();

  /// Creates a DayTask linked to a StudyBook syllabus topic.
  /// Automatically sets task category to Academic and links metadata.
  Future<String?> createStudyTask({
    required String userId,
    required String subjectId,
    required String subjectName,
    required String chapterTitle,
    required String topicName,
    required DateTime scheduleDate,
    required int durationMinutes,
  }) async {
    try {
      final taskId = const Uuid().v4();
      final now = DateTime.now();

      final taskRow = {
        'id': taskId,
        'user_id': userId,
        'category_id':
            null, // Subject ID is not a category UUID in public.categories, so keep category_id NULL to satisfy PostgreSQL FK
        'category_type': 'StudyBook',
        'sub_types': 'Academic Study',
        'about_task': {
          'title': 'Study: $topicName',
          'description':
              'Subject: $subjectName | Chapter: $chapterTitle\nFocused topic revision and practice.',
          'priority': 'high',
          'tags': ['#StudyBook', '#$subjectName', '#Revision'],
        },
        'timeline': {
          'date': scheduleDate.toIso8601String().split('T').first,
          'expected_duration_minutes': durationMinutes,
          'status': 'pending',
        },
        'metadata': {
          'source_module': 'studybook',
          'subject_id': subjectId,
          'topic_name': topicName,
          'chapter_title': chapterTitle,
        },
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      };

      await _powerSync.insert('day_tasks', taskRow);
      logI('🎓 Created linked DayTask ($taskId) for topic: $topicName');
      return taskId;
    } catch (e) {
      logE('❌ Failed to create study DayTask', error: e);
      return null;
    }
  }

  /// Converts a SyllabusTopic directly into a DayTask
  Future<String?> convertTopicToDayTask({
    required String userId,
    required String subjectId,
    required String subjectName,
    required String chapterTitle,
    required SyllabusTopic topic,
    required DateTime scheduledDate,
    required DateTime startTime,
    required DateTime endTime,
    required int durationMinutes,
  }) {
    return createStudyTask(
      userId: userId,
      subjectId: subjectId,
      subjectName: subjectName,
      chapterTitle: chapterTitle,
      topicName: topic.name,
      scheduleDate: scheduledDate,
      durationMinutes: durationMinutes,
    );
  }

  /// Feedback handler: Called when a student completes a study session or DayTask.
  /// Automatically marks the topic as "revised" or "mastered", recalculates syllabus progress,
  /// and increments total study minutes for the subject.
  Future<bool> recordTopicCompletionFeedback({
    required String subjectId,
    required String topicId,
    required int studiedMinutes,
    TopicStatus newStatus = TopicStatus.revised,
  }) async {
    try {
      final rows = await _powerSync.executeQuery(
        'SELECT * FROM study_subjects WHERE id = ? LIMIT 1',
        parameters: [subjectId],
      );

      if (rows.isEmpty) return false;

      final subject = StudySubjectModel.fromJson(rows.first);

      // Traverse syllabus tree and update the target topic
      final updatedTree = subject.syllabusTree.map((unit) {
        final updatedChapters = unit.chapters.map((chapter) {
          final updatedTopics = chapter.topics.map((topic) {
            if (topic.topicId == topicId) {
              return topic.copyWith(
                status: newStatus,
                lastRevisedAt: DateTime.now(),
                confidenceLevel: (topic.confidenceLevel + 1).clamp(1, 5),
              );
            }
            return topic;
          }).toList();

          return chapter.copyWith(topics: updatedTopics);
        }).toList();

        return unit.copyWith(chapters: updatedChapters);
      }).toList();

      // Recalculate totals
      int totalTopics = 0;
      int completedTopics = 0;
      for (final u in updatedTree) {
        totalTopics += u.totalTopicsCount;
        completedTopics += u.completedTopicsCount;
      }

      final updatedSubject = subject.copyWith(
        syllabusTree: updatedTree,
        totalStudyMinutes: subject.totalStudyMinutes + studiedMinutes,
        completedTopicsCount: completedTopics,
        totalTopicsCount: totalTopics,
        updatedAt: DateTime.now(),
      );

      final row = updatedSubject.toRow();
      row.remove('id');

      await _powerSync.update('study_subjects', row, subjectId);
      logI(
        '✨ StudyBook feedback processed: Topic $topicId -> ${newStatus.toDbValue()}, +$studiedMinutes mins',
      );
      return true;
    } catch (e) {
      logE('❌ Failed to process topic completion feedback', error: e);
      return false;
    }
  }
}
