// ============================================================
// FILE: lib/features/studybook/models/study_subject_model.dart
// PURPOSE: Hierarchical academic syllabus model (Course -> Semester -> Subject -> Unit -> Chapter -> Topic)
// TABLE: public.study_subjects
// ============================================================

import 'dart:convert';

/// Status of an individual topic in the syllabus
enum TopicStatus {
  notStarted,
  inProgress,
  revised,
  mastered;

  String toDbValue() {
    switch (this) {
      case TopicStatus.notStarted:
        return 'not_started';
      case TopicStatus.inProgress:
        return 'in_progress';
      case TopicStatus.revised:
        return 'revised';
      case TopicStatus.mastered:
        return 'mastered';
    }
  }

  static TopicStatus fromDbValue(String? val) {
    switch (val) {
      case 'in_progress':
        return TopicStatus.inProgress;
      case 'revised':
        return TopicStatus.revised;
      case 'mastered':
        return TopicStatus.mastered;
      case 'not_started':
      default:
        return TopicStatus.notStarted;
    }
  }
}

/// Smallest granular learning unit in a chapter
class SyllabusTopic {
  final String topicId;
  final String name;
  final TopicStatus status;
  final int confidenceLevel; // 1 to 5 scale
  final DateTime? lastRevisedAt;
  final String? linkedTaskId; // Bridges to DayTask or WeeklyTask

  const SyllabusTopic({
    required this.topicId,
    required this.name,
    this.status = TopicStatus.notStarted,
    this.confidenceLevel = 1,
    this.lastRevisedAt,
    this.linkedTaskId,
  });

  SyllabusTopic copyWith({
    String? topicId,
    String? name,
    TopicStatus? status,
    int? confidenceLevel,
    DateTime? lastRevisedAt,
    String? linkedTaskId,
  }) {
    return SyllabusTopic(
      topicId: topicId ?? this.topicId,
      name: name ?? this.name,
      status: status ?? this.status,
      confidenceLevel: confidenceLevel ?? this.confidenceLevel,
      lastRevisedAt: lastRevisedAt ?? this.lastRevisedAt,
      linkedTaskId: linkedTaskId ?? this.linkedTaskId,
    );
  }

  Map<String, dynamic> toJson() => {
    'topic_id': topicId,
    'name': name,
    'status': status.toDbValue(),
    'confidence_level': confidenceLevel,
    'last_revised_at': lastRevisedAt?.toIso8601String(),
    'linked_task_id': linkedTaskId,
  };

  factory SyllabusTopic.fromJson(Map<String, dynamic> json) {
    return SyllabusTopic(
      topicId: json['topic_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      status: TopicStatus.fromDbValue(json['status']?.toString()),
      confidenceLevel: (json['confidence_level'] as num?)?.toInt() ?? 1,
      lastRevisedAt: DateTime.tryParse(
        json['last_revised_at']?.toString() ?? '',
      ),
      linkedTaskId: json['linked_task_id']?.toString(),
    );
  }
}

/// Chapter containing multiple topics and exam weightage
class SyllabusChapter {
  final String chapterId;
  final String title;
  final int weightageMarks;
  final List<SyllabusTopic> topics;

  const SyllabusChapter({
    required this.chapterId,
    required this.title,
    this.weightageMarks = 10,
    this.topics = const [],
  });

  int get completedTopicsCount => topics
      .where(
        (t) =>
            t.status == TopicStatus.revised || t.status == TopicStatus.mastered,
      )
      .length;

  double get progress =>
      topics.isEmpty ? 0.0 : completedTopicsCount / topics.length;

  SyllabusChapter copyWith({
    String? chapterId,
    String? title,
    int? weightageMarks,
    List<SyllabusTopic>? topics,
  }) {
    return SyllabusChapter(
      chapterId: chapterId ?? this.chapterId,
      title: title ?? this.title,
      weightageMarks: weightageMarks ?? this.weightageMarks,
      topics: topics ?? this.topics,
    );
  }

  Map<String, dynamic> toJson() => {
    'chapter_id': chapterId,
    'title': title,
    'weightage_marks': weightageMarks,
    'topics': topics.map((t) => t.toJson()).toList(),
  };

  factory SyllabusChapter.fromJson(Map<String, dynamic> json) {
    final rawTopics = json['topics'] as List? ?? [];
    return SyllabusChapter(
      chapterId: json['chapter_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      weightageMarks: (json['weightage_marks'] as num?)?.toInt() ?? 10,
      topics: rawTopics
          .map(
            (t) => SyllabusTopic.fromJson(
              Map<String, dynamic>.from(t is Map ? t : {}),
            ),
          )
          .toList(),
    );
  }
}

/// Academic Unit grouping chapters
class SyllabusUnit {
  final String unitId;
  final String unitTitle;
  final List<SyllabusChapter> chapters;

  const SyllabusUnit({
    required this.unitId,
    required this.unitTitle,
    this.chapters = const [],
  });

  int get totalTopicsCount =>
      chapters.fold(0, (sum, c) => sum + c.topics.length);

  int get completedTopicsCount =>
      chapters.fold(0, (sum, c) => sum + c.completedTopicsCount);

  double get progress =>
      totalTopicsCount == 0 ? 0.0 : completedTopicsCount / totalTopicsCount;

  SyllabusUnit copyWith({
    String? unitId,
    String? unitTitle,
    List<SyllabusChapter>? chapters,
  }) {
    return SyllabusUnit(
      unitId: unitId ?? this.unitId,
      unitTitle: unitTitle ?? this.unitTitle,
      chapters: chapters ?? this.chapters,
    );
  }

  Map<String, dynamic> toJson() => {
    'unit_id': unitId,
    'unit_title': unitTitle,
    'chapters': chapters.map((c) => c.toJson()).toList(),
  };

  factory SyllabusUnit.fromJson(Map<String, dynamic> json) {
    final rawChapters = json['chapters'] as List? ?? [];
    return SyllabusUnit(
      unitId: json['unit_id']?.toString() ?? '',
      unitTitle: json['unit_title']?.toString() ?? '',
      chapters: rawChapters
          .map(
            (c) => SyllabusChapter.fromJson(
              Map<String, dynamic>.from(c is Map ? c : {}),
            ),
          )
          .toList(),
    );
  }
}

/// Main Study Subject Model
class StudySubjectModel {
  final String id;
  final String userId;
  final String courseName; // e.g. 'MBBS 2nd Prof', 'B.Tech CSE'
  final String semester; // e.g. 'Semester 4', 'Year 2'
  final String name; // e.g. 'Pathology', 'Pharmacology'
  final String code; // e.g. 'PATH201'
  final String colorHex; // Accent color for subject theming
  final String icon; // Material icon identifier
  final List<SyllabusUnit> syllabusTree;
  final int totalStudyMinutes;
  final int completedTopicsCount;
  final int totalTopicsCount;
  final DateTime? targetCompletionDate;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  final DateTime updatedAt;

  const StudySubjectModel({
    required this.id,
    this.userId = '',
    this.courseName = '',
    this.semester = '',
    required this.name,
    this.code = '',
    this.colorHex = '#3B82F6',
    this.icon = 'school',
    this.syllabusTree = const [],
    this.totalStudyMinutes = 0,
    this.completedTopicsCount = 0,
    this.totalTopicsCount = 0,
    this.targetCompletionDate,
    this.metadata = const {},
    required this.createdAt,
    required this.updatedAt,
  });

  /// Computed syllabus completion percentage (0.0 to 1.0)
  double get syllabusProgress {
    if (totalTopicsCount > 0) {
      return (completedTopicsCount / totalTopicsCount).clamp(0.0, 1.0);
    }
    int total = 0;
    int done = 0;
    for (final unit in syllabusTree) {
      total += unit.totalTopicsCount;
      done += unit.completedTopicsCount;
    }
    return total == 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
  }

  StudySubjectModel copyWith({
    String? id,
    String? userId,
    String? courseName,
    String? semester,
    String? name,
    String? code,
    String? colorHex,
    String? icon,
    List<SyllabusUnit>? syllabusTree,
    int? totalStudyMinutes,
    int? completedTopicsCount,
    int? totalTopicsCount,
    DateTime? targetCompletionDate,
    Map<String, dynamic>? metadata,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return StudySubjectModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      courseName: courseName ?? this.courseName,
      semester: semester ?? this.semester,
      name: name ?? this.name,
      code: code ?? this.code,
      colorHex: colorHex ?? this.colorHex,
      icon: icon ?? this.icon,
      syllabusTree: syllabusTree ?? this.syllabusTree,
      totalStudyMinutes: totalStudyMinutes ?? this.totalStudyMinutes,
      completedTopicsCount: completedTopicsCount ?? this.completedTopicsCount,
      totalTopicsCount: totalTopicsCount ?? this.totalTopicsCount,
      targetCompletionDate: targetCompletionDate ?? this.targetCompletionDate,
      metadata: metadata ?? this.metadata,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// PowerSync SQLite serialization
  Map<String, dynamic> toRow() => {
    'id': id,
    'user_id': userId,
    'course_name': courseName,
    'semester': semester,
    'name': name,
    'code': code,
    'color_hex': colorHex,
    'icon': icon,
    'syllabus_tree': jsonEncode(syllabusTree.map((u) => u.toJson()).toList()),
    'total_study_minutes': totalStudyMinutes,
    'completed_topics_count': completedTopicsCount,
    'total_topics_count': totalTopicsCount,
    'target_completion_date': targetCompletionDate?.toIso8601String(),
    'metadata': jsonEncode(metadata),
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'course_name': courseName,
    'semester': semester,
    'name': name,
    'code': code,
    'color_hex': colorHex,
    'icon': icon,
    'syllabus_tree': syllabusTree.map((u) => u.toJson()).toList(),
    'total_study_minutes': totalStudyMinutes,
    'completed_topics_count': completedTopicsCount,
    'total_topics_count': totalTopicsCount,
    'target_completion_date': targetCompletionDate?.toIso8601String(),
    'metadata': metadata,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  factory StudySubjectModel.fromJson(Map<String, dynamic> json) {
    dynamic rawTree = json['syllabus_tree'];
    if (rawTree is String && rawTree.isNotEmpty) {
      try {
        rawTree = jsonDecode(rawTree);
      } catch (_) {
        rawTree = [];
      }
    }
    final treeList = (rawTree is List ? rawTree : []);

    dynamic rawMeta = json['metadata'];
    if (rawMeta is String && rawMeta.isNotEmpty) {
      try {
        rawMeta = jsonDecode(rawMeta);
      } catch (_) {
        rawMeta = {};
      }
    }
    final metaMap = rawMeta is Map
        ? Map<String, dynamic>.from(rawMeta)
        : <String, dynamic>{};

    final tree = treeList
        .map(
          (u) => SyllabusUnit.fromJson(
            Map<String, dynamic>.from(u is Map ? u : {}),
          ),
        )
        .toList();

    int totalTopics = (json['total_topics_count'] as num?)?.toInt() ?? 0;
    int completedTopics =
        (json['completed_topics_count'] as num?)?.toInt() ?? 0;

    if (totalTopics == 0 && tree.isNotEmpty) {
      for (final u in tree) {
        totalTopics += u.totalTopicsCount;
        completedTopics += u.completedTopicsCount;
      }
    }

    return StudySubjectModel(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      courseName: json['course_name']?.toString() ?? '',
      semester: json['semester']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      colorHex: json['color_hex']?.toString() ?? '#3B82F6',
      icon: json['icon']?.toString() ?? 'school',
      syllabusTree: tree,
      totalStudyMinutes: (json['total_study_minutes'] as num?)?.toInt() ?? 0,
      completedTopicsCount: completedTopics,
      totalTopicsCount: totalTopics,
      targetCompletionDate: DateTime.tryParse(
        json['target_completion_date']?.toString() ?? '',
      ),
      metadata: metaMap,
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
