// ============================================================
// FILE: lib/features/studybook/models/academic_note_adapter.dart
// PURPOSE: Academic helper adapter wrapping NoteModel (table: study_notes)
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';

/// Supported specialized academic note types
class AcademicNoteType {
  static const String general = 'general';
  static const String academic = 'academic';
  static const String clinical =
      'clinical'; // Medical / Nursing (Anatomy, diagnosis, drugs)
  static const String formula =
      'formula'; // Engineering / Math / Physics (LaTeX, variables)
  static const String legalBrief =
      'legal_brief'; // Law (Section, ratio decidendi, case law)
  static const String summary = 'summary'; // AI / Lecture revision summary
}

/// PDF page annotation item
class DocumentAnnotation {
  final int pageNumber;
  final String textSnippet;
  final String note;
  final String colorHex;
  final DateTime createdAt;

  const DocumentAnnotation({
    required this.pageNumber,
    required this.textSnippet,
    this.note = '',
    this.colorHex = '#FFD54F',
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'page_number': pageNumber,
    'text_snippet': textSnippet,
    'note': note,
    'color_hex': colorHex,
    'created_at': createdAt.toIso8601String(),
  };

  factory DocumentAnnotation.fromJson(Map<String, dynamic> json) {
    return DocumentAnnotation(
      pageNumber: (json['page_number'] as num?)?.toInt() ?? 1,
      textSnippet: json['text_snippet']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
      colorHex: json['color_hex']?.toString() ?? '#FFD54F',
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

/// Academic extension methods on NoteModel
extension AcademicNoteExtension on NoteModel {
  bool get isAcademicNote => noteType != AcademicNoteType.general;
  bool get isClinical => noteType == AcademicNoteType.clinical;
  bool get isFormula => noteType == AcademicNoteType.formula;
  bool get isLegalBrief => noteType == AcademicNoteType.legalBrief;
  bool get isSummary => noteType == AcademicNoteType.summary;

  bool get hasAttachedDocument =>
      documentUrl != null && documentUrl!.isNotEmpty;

  /// Parsed PDF Document Annotations
  List<DocumentAnnotation> get parsedAnnotations {
    return annotations
        .map(
          (a) => DocumentAnnotation.fromJson(
            Map<String, dynamic>.from(a is Map ? a : {}),
          ),
        )
        .toList();
  }

  /// Specialized Academic Metadata Accessors
  String get clinicalDiagnosis => academicMeta['diagnosis']?.toString() ?? '';
  String get treatmentOfChoice =>
      academicMeta['treatment_of_choice']?.toString() ?? '';
  String get clinicalPearls =>
      academicMeta['clinical_pearls']?.toString() ?? '';

  String get formulaLatex => academicMeta['formula_latex']?.toString() ?? '';
  String get formulaDerivation => academicMeta['derivation']?.toString() ?? '';

  String get caseCitation => academicMeta['case_citation']?.toString() ?? '';
  String get ratioDecidendi =>
      academicMeta['ratio_decidendi']?.toString() ?? '';
  String get legalSection => academicMeta['legal_section']?.toString() ?? '';

  String get mnemonic => academicMeta['mnemonic']?.toString() ?? '';
}
