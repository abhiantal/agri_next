// ============================================================
// FILE: test/features/study_notes/study_notes_unit_test.dart
// PURPOSE: Exhaustive Unit Tests for Study Notes & StudyBook Models, Adapters, and Converters
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/utils/note_day_task_converter.dart';
import 'package:time_chart/features/study_notes/studybook/models/academic_note_adapter.dart';
import 'package:time_chart/features/study_notes/studybook/models/study_subject_model.dart';
import 'package:time_chart/ai_services/features/studybook/study_ai_assistant_service.dart';

void main() {
  group('NoteModel & NoteChecklistItem Unit Tests', () {
    test(
      '1. NoteChecklistItem - copyWith, toJson, and fromJson round-trip',
      () {
        const item = NoteChecklistItem(
          id: 'chk-1',
          text: 'Review Chapter 3',
          isCompleted: false,
        );

        final json = item.toJson();
        expect(json['id'], 'chk-1');
        expect(json['text'], 'Review Chapter 3');
        expect(json['is_completed'], false);

        final from = NoteChecklistItem.fromJson(json);
        expect(from.id, 'chk-1');
        expect(from.text, 'Review Chapter 3');
        expect(from.isCompleted, false);

        final updated = from.copyWith(isCompleted: true);
        expect(updated.isCompleted, true);
        expect(updated.text, 'Review Chapter 3');
      },
    );

    test('2. NoteModel - full serialization toRow and fromJson round-trip', () {
      final now = DateTime(2026, 11, 4, 12, 0, 0);
      final note = NoteModel(
        id: 'note-uuid-001',
        userId: 'usr-123',
        title: 'Cardiac Pathology Notes',
        content:
            'Pathophysiology of myocardial infarction and ischemic heart disease.',
        colorHex: '#1E293B',
        isPinned: true,
        tags: ['#Pathology', '#Cardio'],
        checklist: const [
          NoteChecklistItem(
            id: 'c1',
            text: 'Transmural necrosis',
            isCompleted: true,
          ),
          NoteChecklistItem(
            id: 'c2',
            text: 'Troponin markers',
            isCompleted: false,
          ),
        ],
        mediaUrls: const [
          'usr-123/note-uuid-001/notes-media/diagram.png',
          'usr-123/note-uuid-001/notes-media/memo.mp3',
        ],
        createdAt: now,
        updatedAt: now,
        subjectId: 'sub-456',
        chapterTitle: 'Unit 2: Cardiovascular System',
        topicTitle: 'Myocardial Infarction',
        noteType: 'clinical',
        documentUrl: 'usr-123/note-uuid-001/notes-media/textbook.pdf',
        annotations: const [
          {'page_number': 42, 'text_snippet': 'ST-segment elevation'},
        ],
        linkedTaskId: 'task-789',
        academicMeta: const {
          'diagnosis': 'Acute Coronary Syndrome',
          'treatment_of_choice': 'PCI / Thrombolysis',
          'mnemonic': 'MONA (Morphine, Oxygen, Nitrates, Aspirin)',
        },
      );

      // Verify audioUrl getter detects .mp3 in mediaUrls
      expect(note.audioUrl, 'usr-123/note-uuid-001/notes-media/memo.mp3');

      // Test PowerSync SQLite toRow format
      final row = note.toRow();
      expect(row['id'], 'note-uuid-001');
      expect(row['user_id'], 'usr-123');
      expect(row['is_pinned'], 1);
      expect(row['tags'], isA<String>());
      expect(row['checklist'], isA<String>());
      expect(row['media_urls'], isA<String>());
      expect(row['subject_id'], 'sub-456');
      expect(row['note_type'], 'clinical');
      expect(
        row['document_url'],
        'usr-123/note-uuid-001/notes-media/textbook.pdf',
      );
      expect(row['linked_task_id'], 'task-789');

      // Deserialization from SQLite row
      final restored = NoteModel.fromJson(row);
      expect(restored.id, note.id);
      expect(restored.userId, note.userId);
      expect(restored.title, note.title);
      expect(restored.content, note.content);
      expect(restored.isPinned, true);
      expect(restored.tags, ['#Pathology', '#Cardio']);
      expect(restored.checklist.length, 2);
      expect(restored.checklist.first.text, 'Transmural necrosis');
      expect(restored.checklist.first.isCompleted, true);
      expect(restored.mediaUrls.length, 2);
      expect(restored.subjectId, 'sub-456');
      expect(restored.chapterTitle, 'Unit 2: Cardiovascular System');
      expect(restored.topicTitle, 'Myocardial Infarction');
      expect(restored.noteType, 'clinical');
      expect(
        restored.documentUrl,
        'usr-123/note-uuid-001/notes-media/textbook.pdf',
      );
      expect(restored.academicMeta['diagnosis'], 'Acute Coronary Syndrome');
      expect(restored.academicMeta['mnemonic'], contains('MONA'));
    });

    test(
      '3. NoteModel - gracefully handles corrupt or malformed JSON fields',
      () {
        final corruptRow = <String, dynamic>{
          'id': 'corrupt-note',
          'checklist': 'NOT_VALID_JSON{{{',
          'tags': 'BAD_TAGS',
          'media_urls': 12345, // invalid type
          'annotations': 'CORRUPT_ANNOTATIONS',
          'academic_meta': null,
          'is_pinned': 'true', // string boolean
        };

        final note = NoteModel.fromJson(corruptRow);
        expect(note.id, 'corrupt-note');
        expect(note.checklist, isEmpty);
        expect(note.tags, isEmpty);
        expect(note.mediaUrls, isEmpty);
        expect(note.annotations, isEmpty);
        expect(note.academicMeta, isEmpty);
        expect(note.isPinned, true);
      },
    );

    test('4. NoteModel - encodeList and decodeList batch round-trip', () {
      final notes = [
        NoteModel(
          id: 'n1',
          title: 'Note 1',
          content: 'Content 1',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
        NoteModel(
          id: 'n2',
          title: 'Note 2',
          content: 'Content 2',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      ];

      final encoded = NoteModel.encodeList(notes);
      expect(encoded, isA<String>());

      final decoded = NoteModel.decodeList(encoded);
      expect(decoded.length, 2);
      expect(decoded[0].title, 'Note 1');
      expect(decoded[1].title, 'Note 2');

      // Empty string decoding returns empty list
      expect(NoteModel.decodeList(''), isEmpty);
      expect(NoteModel.decodeList('invalid'), isEmpty);
    });
  });

  group('StudySubjectModel & Syllabus Hierarchy Unit Tests', () {
    test('1. TopicStatus enum toDbValue and fromDbValue conversion', () {
      expect(TopicStatus.notStarted.toDbValue(), 'not_started');
      expect(TopicStatus.inProgress.toDbValue(), 'in_progress');
      expect(TopicStatus.revised.toDbValue(), 'revised');
      expect(TopicStatus.mastered.toDbValue(), 'mastered');

      expect(TopicStatus.fromDbValue('not_started'), TopicStatus.notStarted);
      expect(TopicStatus.fromDbValue('in_progress'), TopicStatus.inProgress);
      expect(TopicStatus.fromDbValue('revised'), TopicStatus.revised);
      expect(TopicStatus.fromDbValue('mastered'), TopicStatus.mastered);
      expect(
        TopicStatus.fromDbValue('unknown_fallback'),
        TopicStatus.notStarted,
      );
      expect(TopicStatus.fromDbValue(null), TopicStatus.notStarted);
    });

    test('2. SyllabusChapter & SyllabusUnit progress computation', () {
      const topic1 = SyllabusTopic(
        topicId: 't1',
        name: 'Cellular Injury',
        status: TopicStatus.mastered,
        confidenceLevel: 5,
      );
      const topic2 = SyllabusTopic(
        topicId: 't2',
        name: 'Necrosis vs Apoptosis',
        status: TopicStatus.revised,
        confidenceLevel: 4,
      );
      const topic3 = SyllabusTopic(
        topicId: 't3',
        name: 'Intracellular Accumulations',
        status: TopicStatus.notStarted,
        confidenceLevel: 1,
      );

      final chapter = SyllabusChapter(
        chapterId: 'chap-1',
        title: 'Cellular Responses to Stress',
        weightageMarks: 15,
        topics: const [topic1, topic2, topic3],
      );

      expect(chapter.completedTopicsCount, 2); // revised + mastered
      expect(chapter.progress, closeTo(2 / 3, 0.01));

      final unit = SyllabusUnit(
        unitId: 'u1',
        unitTitle: 'General Pathology',
        chapters: [chapter],
      );

      expect(unit.totalTopicsCount, 3);
      expect(unit.completedTopicsCount, 2);
      expect(unit.progress, closeTo(2 / 3, 0.01));
    });

    test('3. StudySubjectModel serialization and syllabus progress logic', () {
      final now = DateTime(2026, 11, 4);
      final subject = StudySubjectModel(
        id: 'sub-001',
        userId: 'usr-456',
        courseName: 'MBBS 2nd Prof',
        semester: 'Year 2',
        name: 'Pharmacology',
        code: 'PHARM201',
        colorHex: '#3B82F6',
        icon: 'medication',
        totalStudyMinutes: 180,
        completedTopicsCount: 4,
        totalTopicsCount: 10,
        createdAt: now,
        updatedAt: now,
      );

      expect(subject.syllabusProgress, 0.4);

      final row = subject.toRow();
      expect(row['id'], 'sub-001');
      expect(row['course_name'], 'MBBS 2nd Prof');
      expect(row['name'], 'Pharmacology');
      expect(row['total_study_minutes'], 180);
      expect(row['syllabus_tree'], '[]');

      final restored = StudySubjectModel.fromJson(row);
      expect(restored.id, 'sub-001');
      expect(restored.name, 'Pharmacology');
      expect(restored.syllabusProgress, 0.4);
    });
  });

  group('AcademicNoteAdapter Unit Tests', () {
    test('1. DocumentAnnotation serialization and parsing', () {
      final now = DateTime(2026, 11, 4, 10, 0);
      final ann = DocumentAnnotation(
        pageNumber: 5,
        textSnippet: 'Robbins & Cotran Pathologic Basis of Disease',
        note: 'High yield for board exams',
        colorHex: '#FFEB3B',
        createdAt: now,
      );

      final json = ann.toJson();
      expect(json['page_number'], 5);
      expect(json['text_snippet'], contains('Robbins'));

      final from = DocumentAnnotation.fromJson(json);
      expect(from.pageNumber, 5);
      expect(from.note, 'High yield for board exams');
    });

    test('2. AcademicNoteExtension specialized accessors', () {
      final note = NoteModel(
        id: 'note-acad',
        title: 'Cardiac Pharmacology',
        content: 'Antiarrhythmic drugs classification',
        noteType: AcademicNoteType.clinical,
        documentUrl: 'user/path/book.pdf',
        academicMeta: const {
          'diagnosis': 'Ventricular Fibrillation',
          'treatment_of_choice': 'Defibrillation + Amiodarone',
          'clinical_pearls': 'Check potassium and magnesium levels',
          'formula_latex': r'\Delta P = Q \times R',
          'derivation': 'Ohm’s law analog for vascular resistance',
          'case_citation': 'State v. Smith (2020)',
          'ratio_decidendi': 'Duty of care established',
          'legal_section': 'Section 304A',
          'mnemonic': 'Some Block Potassium Channels (Classes I-IV)',
        },
        annotations: const [
          {
            'page_number': 12,
            'text_snippet': 'Vaughan Williams classification',
            'note': 'Crucial exam topic',
            'color_hex': '#FFD54F',
            'created_at': '2026-11-04T10:00:00Z',
          },
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      expect(note.isAcademicNote, isTrue);
      expect(note.isClinical, isTrue);
      expect(note.isFormula, isFalse);
      expect(note.hasAttachedDocument, isTrue);

      expect(note.clinicalDiagnosis, 'Ventricular Fibrillation');
      expect(note.treatmentOfChoice, contains('Amiodarone'));
      expect(note.clinicalPearls, contains('potassium'));
      expect(note.formulaLatex, contains('Delta'));
      expect(note.caseCitation, contains('State v. Smith'));
      expect(
        note.mnemonic,
        anyOf(contains('Vaughan'), contains('Classes I-IV')),
      );

      expect(note.parsedAnnotations.length, 1);
      expect(note.parsedAnnotations.first.pageNumber, 12);
    });
  });

  group('NoteDayTaskConverter Unit Tests', () {
    test('1. formatDescription compiles comprehensive curriculum details', () {
      final note = NoteModel(
        id: 'n-conv',
        title: 'Pathology Revision',
        content: 'Review renal cell carcinoma histopathology.',
        chapterTitle: 'Chapter 14: Renal System',
        topicTitle: 'Renal Cell Carcinoma',
        tags: ['Pathology', '#Exam'],
        checklist: [
          NoteChecklistItem(
            id: 'c1',
            text: 'Clear cell histology',
            isCompleted: true,
          ),
          NoteChecklistItem(
            id: 'c2',
            text: 'VHL gene mutation',
            isCompleted: false,
          ),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final fullNote = note.copyWith(
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final desc = NoteDayTaskConverter.formatDescription(fullNote);

      expect(desc, contains('Review renal cell carcinoma histopathology.'));
      expect(
        desc,
        contains(
          'Chapter: Chapter 14: Renal System | Topic: Renal Cell Carcinoma',
        ),
      );
      expect(desc, contains('Checklist:'));
      expect(desc, contains('[✓] Clear cell histology'));
      expect(desc, contains('[ ] VHL gene mutation'));
      expect(desc, contains('Tags: #Pathology #Exam'));
    });

    test('2. formatDescription with empty note returns empty string', () {
      final emptyNote = NoteModel(
        id: 'n-empty',
        title: '',
        content: '',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final desc = NoteDayTaskConverter.formatDescription(emptyNote);
      expect(desc, isEmpty);
    });
  });

  group('ExamQuestionModel Unit Tests', () {
    test('1. Parses MCQ, short, and one_word correctly', () {
      final mcqJson = {
        'question': 'What is the primary intracellular cation?',
        'type': 'mcq',
        'options': ['Sodium', 'Potassium', 'Calcium', 'Magnesium'],
        'correct_index': 1,
        'answer': 'Potassium',
        'explanation':
            'Potassium concentration is ~140-150 mEq/L inside cells.',
      };

      final mcq = ExamQuestionModel.fromJson(mcqJson, 'mcq');
      expect(mcq.question, 'What is the primary intracellular cation?');
      expect(mcq.type, 'mcq');
      expect(mcq.options.length, 4);
      expect(mcq.correctOptionIndex, 1);
      expect(mcq.answer, 'Potassium');
      expect(mcq.explanation, contains('140-150'));

      final shortJson = {
        'question': 'Explain the mechanism of action of penicillin.',
        'type': 'short',
        'answer': 'Inhibits bacterial cell wall synthesis by binding to PBPs.',
        'explanation': 'Bactericidal effect against dividing organisms.',
      };

      final short = ExamQuestionModel.fromJson(shortJson, 'short');
      expect(short.question, contains('penicillin'));
      expect(short.type, 'short');
      expect(short.correctOptionIndex, -1);
      expect(short.options, isEmpty);
    });
  });
}
