// ============================================================
// FILE: lib/features/notebook/models/note_model.dart
// PURPOSE: Rich multimedia and academic note models (Table: study_notes)
// ============================================================

import 'dart:convert';

class NoteChecklistItem {
  final String id;
  final String text;
  final bool isCompleted;

  const NoteChecklistItem({
    required this.id,
    required this.text,
    this.isCompleted = false,
  });

  NoteChecklistItem copyWith({String? id, String? text, bool? isCompleted}) {
    return NoteChecklistItem(
      id: id ?? this.id,
      text: text ?? this.text,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'is_completed': isCompleted,
  };

  factory NoteChecklistItem.fromJson(Map<String, dynamic> json) {
    final rawCompleted = json['is_completed'];
    final bool completed =
        rawCompleted == true ||
        rawCompleted == 1 ||
        rawCompleted == 'true' ||
        rawCompleted == '1';
    return NoteChecklistItem(
      id: json['id']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      isCompleted: completed,
    );
  }
}

class NoteModel {
  final String id;
  final String userId;
  final String title;
  final String content;
  final String colorHex;
  final bool isPinned;
  final List<String> tags;
  final List<NoteChecklistItem> checklist;
  final List<String> mediaUrls;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Academic StudyBook Extensions
  final String? subjectId;
  final String chapterTitle;
  final String topicTitle;
  final String
  noteType; // 'general', 'academic', 'clinical', 'formula', 'legal_brief', 'summary'
  final String? documentUrl;
  final List<dynamic> annotations;
  final String? linkedTaskId;
  final Map<String, dynamic> academicMeta;

  const NoteModel({
    required this.id,
    this.userId = '',
    required this.title,
    required this.content,
    this.colorHex = '#0F172A', // Obsidian Dark
    this.isPinned = false,
    this.tags = const [],
    this.checklist = const [],
    this.mediaUrls = const [],
    required this.createdAt,
    required this.updatedAt,
    this.subjectId,
    this.chapterTitle = '',
    this.topicTitle = '',
    this.noteType = 'general',
    this.documentUrl,
    this.annotations = const [],
    this.linkedTaskId,
    this.academicMeta = const {},
    String? audioUrl,
  });

  /// Helper getter for backward compatibility with audio UI
  String? get audioUrl {
    for (final url in mediaUrls) {
      final lower = url.toLowerCase();
      if (lower.endsWith('.mp3') ||
          lower.endsWith('.m4a') ||
          lower.endsWith('.wav') ||
          lower.endsWith('.aac') ||
          lower.endsWith('.ogg')) {
        return url;
      }
    }
    return null;
  }

  /// True if this note belongs to the Academic StudyBook curriculum or academic workflow
  bool get isStudyNote {
    if (subjectId != null && subjectId!.trim().isNotEmpty) return true;
    if (chapterTitle.trim().isNotEmpty) return true;
    if (topicTitle.trim().isNotEmpty) return true;
    if (noteType != 'general' &&
        noteType != 'everyday' &&
        noteType.isNotEmpty) {
      return true;
    }
    if (academicMeta.isNotEmpty) return true;
    for (final tag in tags) {
      final lower = tag.toLowerCase();
      if (lower.contains('study') ||
          lower.contains('academic') ||
          lower.contains('syllabus') ||
          lower.contains('curriculum')) {
        return true;
      }
    }
    return false;
  }

  NoteModel copyWith({
    String? id,
    String? userId,
    String? title,
    String? content,
    String? colorHex,
    bool? isPinned,
    List<String>? tags,
    List<NoteChecklistItem>? checklist,
    List<String>? mediaUrls,
    String? audioUrl,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? subjectId,
    String? chapterTitle,
    String? topicTitle,
    String? noteType,
    String? documentUrl,
    List<dynamic>? annotations,
    String? linkedTaskId,
    Map<String, dynamic>? academicMeta,
  }) {
    final updatedMedia = List<String>.from(mediaUrls ?? this.mediaUrls);
    if (audioUrl != null &&
        audioUrl.isNotEmpty &&
        !updatedMedia.contains(audioUrl)) {
      updatedMedia.add(audioUrl);
    }

    return NoteModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      content: content ?? this.content,
      colorHex: colorHex ?? this.colorHex,
      isPinned: isPinned ?? this.isPinned,
      tags: tags ?? this.tags,
      checklist: checklist ?? this.checklist,
      mediaUrls: updatedMedia,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      subjectId: subjectId ?? this.subjectId,
      chapterTitle: chapterTitle ?? this.chapterTitle,
      topicTitle: topicTitle ?? this.topicTitle,
      noteType: noteType ?? this.noteType,
      documentUrl: documentUrl ?? this.documentUrl,
      annotations: annotations ?? this.annotations,
      linkedTaskId: linkedTaskId ?? this.linkedTaskId,
      academicMeta: academicMeta ?? this.academicMeta,
    );
  }

  /// Row format for PowerSync SQLite insert/update (table: study_notes)
  Map<String, dynamic> toRow() => {
    'id': id,
    'user_id': userId,
    'title': title,
    'content': content,
    'color_hex': colorHex,
    'is_pinned': isPinned ? 1 : 0,
    'tags': jsonEncode(tags),
    'checklist': jsonEncode(checklist.map((c) => c.toJson()).toList()),
    'media_urls': jsonEncode(mediaUrls),
    'subject_id': subjectId,
    'chapter_title': chapterTitle,
    'topic_title': topicTitle,
    'note_type': noteType,
    'document_url': documentUrl,
    'annotations': jsonEncode(annotations),
    'linked_task_id': linkedTaskId,
    'academic_meta': jsonEncode(academicMeta),
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'title': title,
    'content': content,
    'color_hex': colorHex,
    'is_pinned': isPinned,
    'tags': tags,
    'checklist': checklist.map((c) => c.toJson()).toList(),
    'media_urls': mediaUrls,
    'audio_url': audioUrl,
    'subject_id': subjectId,
    'chapter_title': chapterTitle,
    'topic_title': topicTitle,
    'note_type': noteType,
    'document_url': documentUrl,
    'annotations': annotations,
    'linked_task_id': linkedTaskId,
    'academic_meta': academicMeta,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  factory NoteModel.fromJson(Map<String, dynamic> json) {
    // Checklist: handle both JSON array string (from SQLite) and List (from Supabase/JSON)
    dynamic rawChecklist = json['checklist'];
    if (rawChecklist is String && rawChecklist.isNotEmpty) {
      try {
        rawChecklist = jsonDecode(rawChecklist);
      } catch (_) {
        rawChecklist = [];
      }
    }
    final checklistList = (rawChecklist is List ? rawChecklist : []);

    // Tags: handle both JSON string and List
    dynamic rawTags = json['tags'];
    if (rawTags is String && rawTags.isNotEmpty) {
      try {
        rawTags = jsonDecode(rawTags);
      } catch (_) {
        rawTags = [];
      }
    }
    final tagsList = (rawTags is List ? rawTags : []);

    // Media URLs: handle both JSON string and List
    dynamic rawMedia = json['media_urls'];
    if (rawMedia is String && rawMedia.isNotEmpty) {
      try {
        rawMedia = jsonDecode(rawMedia);
      } catch (_) {
        rawMedia = [];
      }
    }
    final mediaList = (rawMedia is List ? rawMedia : [])
        .map((m) => m.toString())
        .toList();

    // Check if legacy audio_url was present in json
    final legacyAudio = json['audio_url']?.toString();
    if (legacyAudio != null &&
        legacyAudio.isNotEmpty &&
        !mediaList.contains(legacyAudio)) {
      mediaList.add(legacyAudio);
    }

    // Annotations
    dynamic rawAnnotations = json['annotations'];
    if (rawAnnotations is String && rawAnnotations.isNotEmpty) {
      try {
        rawAnnotations = jsonDecode(rawAnnotations);
      } catch (_) {
        rawAnnotations = [];
      }
    }
    final annotationsList = (rawAnnotations is List ? rawAnnotations : []);

    // Academic meta
    dynamic rawMeta = json['academic_meta'];
    if (rawMeta is String && rawMeta.isNotEmpty) {
      try {
        rawMeta = jsonDecode(rawMeta);
      } catch (_) {
        rawMeta = {};
      }
    }
    final metaMap = (rawMeta is Map
        ? Map<String, dynamic>.from(rawMeta)
        : <String, dynamic>{});

    final isPinnedRaw = json['is_pinned'];
    final isPinned =
        isPinnedRaw == 1 || isPinnedRaw == true || isPinnedRaw == 'true';

    return NoteModel(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      colorHex: json['color_hex']?.toString() ?? '#0F172A',
      isPinned: isPinned,
      tags: tagsList.map((t) => t.toString()).toList(),
      checklist: checklistList
          .map(
            (c) => NoteChecklistItem.fromJson(
              Map<String, dynamic>.from(c is Map ? c : {}),
            ),
          )
          .toList(),
      mediaUrls: mediaList,
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now(),
      subjectId: json['subject_id']?.toString(),
      chapterTitle: json['chapter_title']?.toString() ?? '',
      topicTitle: json['topic_title']?.toString() ?? '',
      noteType: json['note_type']?.toString() ?? 'general',
      documentUrl: json['document_url']?.toString(),
      annotations: annotationsList,
      linkedTaskId: json['linked_task_id']?.toString(),
      academicMeta: metaMap,
    );
  }

  static String encodeList(List<NoteModel> notes) {
    return jsonEncode(notes.map((n) => n.toJson()).toList());
  }

  static List<NoteModel> decodeList(String jsonStr) {
    if (jsonStr.isEmpty) return [];
    try {
      final list = jsonDecode(jsonStr) as List? ?? [];
      return list
          .map((item) => NoteModel.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
