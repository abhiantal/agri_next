// ============================================================
// FILE: lib/features/studybook/providers/study_library_provider.dart
// PURPOSE: Reactive state provider for Study Library, Course hierarchy, and Syllabus Progress
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'dart:async';
import 'package:time_chart/core/providers/base_provider.dart';
import '../models/study_subject_model.dart';
import '../repositories/study_subject_repository.dart';

class StudyLibraryProvider extends BaseProvider {
  final StudySubjectRepository _repository;
  StreamSubscription<List<StudySubjectModel>>? _subscription;

  List<StudySubjectModel> _subjects = [];
  String _selectedCourse = 'All';
  String _searchQuery = '';
  StudySubjectModel? _selectedSubject;
  bool _isDisposed = false;

  List<StudySubjectModel> get subjects => _subjects;
  String get selectedCourse => _selectedCourse;
  String get searchQuery => _searchQuery;
  StudySubjectModel? get selectedSubject => _selectedSubject;

  StudyLibraryProvider({
    StudySubjectRepository? repository,
    bool autoInit = true,
  }) : _repository = repository ?? StudySubjectRepository() {
    if (autoInit) {
      init();
    }
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  /// Initialize real-time watch subscription
  void init({String? userIdOverride}) {
    if (_isDisposed) return;
    final userId = (userIdOverride != null && userIdOverride.isNotEmpty)
        ? userIdOverride
        : _repository.currentUserId;
    if (userId.isEmpty) return;

    setLoading(true);
    _subscription?.cancel();
    _subscription = _repository
        .watchSubjects(userId)
        .listen(
          (list) {
            if (_isDisposed) return;
            _subjects = list;
            // Keep selectedSubject reference in sync
            if (_selectedSubject != null) {
              final idx = _subjects.indexWhere(
                (s) => s.id == _selectedSubject!.id,
              );
              _selectedSubject = idx != -1 ? _subjects[idx] : null;
            }
            setLoading(false);
          },
          onError: (e) {
            if (_isDisposed) return;
            setError(e.toString());
            setLoading(false);
          },
        );
  }

  /// List of unique courses for horizontal tab chips
  List<String> get availableCourses {
    final set = <String>{'All'};
    for (final s in _subjects) {
      if (s.courseName.isNotEmpty) {
        set.add(s.courseName);
      }
    }
    return set.toList();
  }

  /// Filtered subjects matching selected course and search query
  List<StudySubjectModel> get filteredSubjects {
    return _subjects.where((s) {
      final matchesCourse =
          _selectedCourse == 'All' || s.courseName == _selectedCourse;
      final matchesQuery =
          _searchQuery.isEmpty ||
          s.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.code.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          s.courseName.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesCourse && matchesQuery;
    }).toList();
  }

  /// Total overall syllabus completion percentage across all subjects
  double get overallSyllabusProgress {
    if (_subjects.isEmpty) return 0.0;
    int total = 0;
    int completed = 0;
    for (final s in _subjects) {
      total += s.totalTopicsCount;
      completed += s.completedTopicsCount;
    }
    return total == 0 ? 0.0 : (completed / total).clamp(0.0, 1.0);
  }

  /// Total focused study time in hours
  double get totalStudyHours {
    int totalMinutes = 0;
    for (final s in _subjects) {
      totalMinutes += s.totalStudyMinutes;
    }
    return totalMinutes / 60.0;
  }

  void setCourseFilter(String course) {
    _selectedCourse = course;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void selectSubject(StudySubjectModel? subject) {
    _selectedSubject = subject;
    notifyListeners();
  }

  /// Create a new subject
  Future<bool> createSubject(StudySubjectModel subject) async {
    setLoading(true);
    final created = await _repository.createSubject(subject);
    setLoading(false);
    return created != null;
  }

  /// Update subject metadata or color
  Future<bool> updateSubject(StudySubjectModel subject) async {
    return await _repository.updateSubject(subject);
  }

  /// Delete subject
  Future<bool> deleteSubject(String id) async {
    if (_selectedSubject?.id == id) {
      _selectedSubject = null;
    }
    return await _repository.deleteSubject(id);
  }

  /// Updates topic status and recalculates syllabus progress
  Future<bool> updateTopicStatus(
    String subjectId,
    String topicId,
    TopicStatus newStatus,
  ) async {
    final idx = _subjects.indexWhere((s) => s.id == subjectId);
    if (idx == -1) return false;

    final subject = _subjects[idx];

    final updatedTree = subject.syllabusTree.map((unit) {
      final updatedChapters = unit.chapters.map((chapter) {
        final updatedTopics = chapter.topics.map((topic) {
          if (topic.topicId == topicId) {
            return topic.copyWith(
              status: newStatus,
              lastRevisedAt: DateTime.now(),
              confidenceLevel: newStatus == TopicStatus.mastered
                  ? 5
                  : topic.confidenceLevel,
            );
          }
          return topic;
        }).toList();
        return chapter.copyWith(topics: updatedTopics);
      }).toList();
      return unit.copyWith(chapters: updatedChapters);
    }).toList();

    int totalTopics = 0;
    int completedTopics = 0;
    for (final u in updatedTree) {
      totalTopics += u.totalTopicsCount;
      completedTopics += u.completedTopicsCount;
    }

    final updatedSubject = subject.copyWith(
      syllabusTree: updatedTree,
      completedTopicsCount: completedTopics,
      totalTopicsCount: totalTopics,
      updatedAt: DateTime.now(),
    );

    return await _repository.updateSubject(updatedSubject);
  }

  /// Adds a new unit to a subject's syllabus
  Future<bool> addUnitToSubject(String subjectId, SyllabusUnit unit) async {
    final idx = _subjects.indexWhere((s) => s.id == subjectId);
    if (idx == -1) return false;

    final subject = _subjects[idx];
    final updatedTree = List<SyllabusUnit>.from(subject.syllabusTree)
      ..add(unit);

    int totalTopics = 0;
    int completedTopics = 0;
    for (final u in updatedTree) {
      totalTopics += u.totalTopicsCount;
      completedTopics += u.completedTopicsCount;
    }

    final updatedSubject = subject.copyWith(
      syllabusTree: updatedTree,
      completedTopicsCount: completedTopics,
      totalTopicsCount: totalTopics,
      updatedAt: DateTime.now(),
    );

    return await _repository.updateSubject(updatedSubject);
  }

  /// Adds a new topic to a chapter in a subject's syllabus
  Future<bool> addTopicToChapter({
    required String subjectId,
    required String chapterTitle,
    required String topicName,
  }) async {
    final idx = _subjects.indexWhere((s) => s.id == subjectId);
    if (idx == -1) return false;

    final subject = _subjects[idx];
    bool topicAdded = false;

    final updatedTree = subject.syllabusTree.map((unit) {
      final updatedChapters = unit.chapters.map((chapter) {
        if (chapter.title.trim().toLowerCase() ==
            chapterTitle.trim().toLowerCase()) {
          final newTopic = SyllabusTopic(
            topicId: DateTime.now().millisecondsSinceEpoch.toString(),
            name: topicName.trim(),
            status: TopicStatus.notStarted,
          );
          final updatedTopics = List<SyllabusTopic>.from(chapter.topics)
            ..add(newTopic);
          topicAdded = true;
          return chapter.copyWith(topics: updatedTopics);
        }
        return chapter;
      }).toList();
      return unit.copyWith(chapters: updatedChapters);
    }).toList();

    if (!topicAdded) {
      if (updatedTree.isNotEmpty) {
        final firstUnit = updatedTree.first;
        final newChapter = SyllabusChapter(
          chapterId: DateTime.now().millisecondsSinceEpoch.toString(),
          title: chapterTitle.trim(),
          topics: [
            SyllabusTopic(
              topicId: (DateTime.now().millisecondsSinceEpoch + 1).toString(),
              name: topicName.trim(),
            ),
          ],
        );
        final updatedChapters = List<SyllabusChapter>.from(firstUnit.chapters)
          ..add(newChapter);
        updatedTree[0] = firstUnit.copyWith(chapters: updatedChapters);
      } else {
        final newUnit = SyllabusUnit(
          unitId: DateTime.now().millisecondsSinceEpoch.toString(),
          unitTitle: 'Unit 1',
          chapters: [
            SyllabusChapter(
              chapterId: (DateTime.now().millisecondsSinceEpoch + 1).toString(),
              title: chapterTitle.trim(),
              topics: [
                SyllabusTopic(
                  topicId: (DateTime.now().millisecondsSinceEpoch + 2)
                      .toString(),
                  name: topicName.trim(),
                ),
              ],
            ),
          ],
        );
        updatedTree.add(newUnit);
      }
    }

    int totalTopics = 0;
    int completedTopics = 0;
    for (final u in updatedTree) {
      totalTopics += u.totalTopicsCount;
      completedTopics += u.completedTopicsCount;
    }

    final updatedSubject = subject.copyWith(
      syllabusTree: updatedTree,
      completedTopicsCount: completedTopics,
      totalTopicsCount: totalTopics,
      updatedAt: DateTime.now(),
    );

    return await _repository.updateSubject(updatedSubject);
  }

  /// Update an entire syllabus unit (title, chapter, weightage, topics) in a subject's tree
  Future<bool> updateUnit({
    required String subjectId,
    required SyllabusUnit unit,
  }) async {
    final idx = _subjects.indexWhere((s) => s.id == subjectId);
    if (idx == -1) return false;

    final subject = _subjects[idx];
    final updatedTree = subject.syllabusTree.map((u) {
      if (u.unitId == unit.unitId) {
        return unit;
      }
      return u;
    }).toList();

    int totalTopics = 0;
    int completedTopics = 0;
    for (final u in updatedTree) {
      totalTopics += u.totalTopicsCount;
      completedTopics += u.completedTopicsCount;
    }

    final updatedSubject = subject.copyWith(
      syllabusTree: updatedTree,
      completedTopicsCount: completedTopics,
      totalTopicsCount: totalTopics,
      updatedAt: DateTime.now(),
    );

    return await _repository.updateSubject(updatedSubject);
  }

  /// Update unit title in a subject's syllabus tree
  Future<bool> updateUnitTitle({
    required String subjectId,
    required String unitId,
    required String newTitle,
  }) async {
    final idx = _subjects.indexWhere((s) => s.id == subjectId);
    if (idx == -1) return false;

    final subject = _subjects[idx];
    final updatedTree = subject.syllabusTree.map((u) {
      if (u.unitId == unitId) {
        return u.copyWith(unitTitle: newTitle.trim());
      }
      return u;
    }).toList();

    final updatedSubject = subject.copyWith(
      syllabusTree: updatedTree,
      updatedAt: DateTime.now(),
    );

    return await _repository.updateSubject(updatedSubject);
  }

  /// Delete a unit from a subject's syllabus tree
  Future<bool> deleteUnit({
    required String subjectId,
    required String unitId,
  }) async {
    final idx = _subjects.indexWhere((s) => s.id == subjectId);
    if (idx == -1) return false;

    final subject = _subjects[idx];
    final updatedTree = subject.syllabusTree
        .where((u) => u.unitId != unitId)
        .toList();

    int totalTopics = 0;
    int completedTopics = 0;
    for (final u in updatedTree) {
      totalTopics += u.totalTopicsCount;
      completedTopics += u.completedTopicsCount;
    }

    final updatedSubject = subject.copyWith(
      syllabusTree: updatedTree,
      completedTopicsCount: completedTopics,
      totalTopicsCount: totalTopics,
      updatedAt: DateTime.now(),
    );

    return await _repository.updateSubject(updatedSubject);
  }

  /// Update topic name, status, or confidence level
  Future<bool> updateTopicDetails({
    required String subjectId,
    required String topicId,
    required String newName,
    TopicStatus? newStatus,
    int? newConfidence,
  }) async {
    final idx = _subjects.indexWhere((s) => s.id == subjectId);
    if (idx == -1) return false;

    final subject = _subjects[idx];
    final updatedTree = subject.syllabusTree.map((unit) {
      final updatedChapters = unit.chapters.map((chapter) {
        final updatedTopics = chapter.topics.map((t) {
          if (t.topicId == topicId) {
            return t.copyWith(
              name: newName.trim(),
              status: newStatus ?? t.status,
              confidenceLevel: newConfidence ?? t.confidenceLevel,
              lastRevisedAt: newStatus != null
                  ? DateTime.now()
                  : t.lastRevisedAt,
            );
          }
          return t;
        }).toList();
        return chapter.copyWith(topics: updatedTopics);
      }).toList();
      return unit.copyWith(chapters: updatedChapters);
    }).toList();

    int totalTopics = 0;
    int completedTopics = 0;
    for (final u in updatedTree) {
      totalTopics += u.totalTopicsCount;
      completedTopics += u.completedTopicsCount;
    }

    final updatedSubject = subject.copyWith(
      syllabusTree: updatedTree,
      completedTopicsCount: completedTopics,
      totalTopicsCount: totalTopics,
      updatedAt: DateTime.now(),
    );

    return await _repository.updateSubject(updatedSubject);
  }

  /// Delete a topic from a chapter in a subject's syllabus tree
  Future<bool> deleteTopic({
    required String subjectId,
    required String topicId,
  }) async {
    final idx = _subjects.indexWhere((s) => s.id == subjectId);
    if (idx == -1) return false;

    final subject = _subjects[idx];
    final updatedTree = subject.syllabusTree.map((unit) {
      final updatedChapters = unit.chapters.map((chapter) {
        final updatedTopics = chapter.topics
            .where((t) => t.topicId != topicId)
            .toList();
        return chapter.copyWith(topics: updatedTopics);
      }).toList();
      return unit.copyWith(chapters: updatedChapters);
    }).toList();

    int totalTopics = 0;
    int completedTopics = 0;
    for (final u in updatedTree) {
      totalTopics += u.totalTopicsCount;
      completedTopics += u.completedTopicsCount;
    }

    final updatedSubject = subject.copyWith(
      syllabusTree: updatedTree,
      completedTopicsCount: completedTopics,
      totalTopicsCount: totalTopics,
      updatedAt: DateTime.now(),
    );

    return await _repository.updateSubject(updatedSubject);
  }

  @override
  void dispose() {
    _isDisposed = true;
    _subscription?.cancel();
    super.dispose();
  }
}
