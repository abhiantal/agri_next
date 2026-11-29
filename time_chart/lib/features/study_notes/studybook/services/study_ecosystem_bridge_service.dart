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

  /// Isolated constructor for unit tests with mock PowerSyncService.
  StudyEcosystemBridgeService.withDependencies({PowerSyncService? powerSync})
    : _injectedPowerSync = powerSync;

  PowerSyncService? _injectedPowerSync;
  PowerSyncService get _powerSync => _injectedPowerSync ?? PowerSyncService();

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
    DateTime? startTime,
    DateTime? endTime,
  }) async {
    if (userId.isEmpty) {
      logW('Cannot create study DayTask without authenticated userId');
      return null;
    }
    try {
      final taskId = const Uuid().v4();
      final now = DateTime.now();
      final effectiveStart =
          startTime ??
          DateTime(
            scheduleDate.year,
            scheduleDate.month,
            scheduleDate.day,
            now.hour,
            now.minute,
          );
      final safeDuration = durationMinutes > 0 ? durationMinutes : 30;
      final effectiveEnd = (endTime != null && endTime.isAfter(effectiveStart))
          ? endTime
          : effectiveStart.add(Duration(minutes: safeDuration));
      final dateOnly = scheduleDate.toIso8601String().split('T').first;

      final taskRow = {
        'id': taskId,
        'user_id': userId,
        'category_id':
            null, // Subject ID is not a category UUID in public.categories, so keep category_id NULL to satisfy PostgreSQL FK
        'category_type': 'StudyBook',
        'sub_types': 'Academic Study',
        'about_task': {
          'task_name': 'Study: $topicName',
          'title': 'Study: $topicName',
          'task_description':
              'Subject: $subjectName | Chapter: $chapterTitle\nFocused topic revision and practice.',
          'description':
              'Subject: $subjectName | Chapter: $chapterTitle\nFocused topic revision and practice.',
          'priority': 'high',
          'tags': ['#StudyBook', '#$subjectName', '#Revision'],
        },
        'indicators': {
          'status': 'pending',
          'priority': 'high',
          'difficulty': 'medium',
          'visibility': 'private',
        },
        'timeline': {
          'task_date': dateOnly,
          'date': dateOnly,
          'starting_time': effectiveStart.toUtc().toIso8601String(),
          'ending_time': effectiveEnd.toUtc().toIso8601String(),
          'expected_duration_minutes': safeDuration,
          'overdue': false,
          'status': 'pending',
        },
        'metadata': {
          'source_module': 'studybook',
          'subject_id': subjectId,
          'topic_name': topicName,
          'chapter_title': chapterTitle,
        },
        'created_at': now.toUtc().toIso8601String(),
        'updated_at': now.toUtc().toIso8601String(),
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
      startTime: startTime,
      endTime: endTime,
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
