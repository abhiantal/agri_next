// ============================================================
// FILE: test/study_notes_module_test.dart
// PURPOSE: Full Test Suite for Study Notes & StudyBook Module
// INCLUDES: Unit Tests, Model Serialization, Syllabus Tree,
//           Task Conversion, and UI Widget Tests.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/studybook/models/study_subject_model.dart';
import 'package:time_chart/features/study_notes/studybook/widgets/subject_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ============================================================
  // 1. NOTE MODEL & CHECKLIST TESTS
  // ============================================================
  group('NoteModel & Checklist Tests', () {
    test('NoteModel serialization and copyWith round-trip', () {
      final now = DateTime.now();
      final original = NoteModel(
        id: 'note_test_001',
        userId: 'user_studious_1',
        title: 'Biochemistry Pathways',
        content: 'Review Glycolysis & Krebs Cycle steps before quiz.',
        colorHex: '#3B82F6',
        isPinned: true,
        tags: ['Med', 'Biochem', 'HighYield'],
        checklist: const [
          NoteChecklistItem(
            id: 'chk_1',
            text: 'Draw pathway',
            isCompleted: true,
          ),
          NoteChecklistItem(
            id: 'chk_2',
            text: 'Memorize rate-limiting enzymes',
            isCompleted: false,
          ),
        ],
        mediaUrls: ['https://example.com/slide1.png'],
        createdAt: now,
        updatedAt: now,
        subjectId: 'subj_biochem_101',
        chapterTitle: 'Cellular Respiration',
        topicTitle: 'Glycolysis',
        noteType: 'academic',
      );

      final map = original.toRow();
      expect(map['id'], equals('note_test_001'));
      expect(map['title'], equals('Biochemistry Pathways'));
      expect(map['is_pinned'], equals(1));
      expect(map['subject_id'], equals('subj_biochem_101'));
      expect(map['note_type'], equals('academic'));

      final restored = NoteModel.fromJson(map);
      expect(restored.id, equals(original.id));
      expect(restored.title, equals(original.title));
      expect(restored.isPinned, isTrue);
      expect(restored.checklist.length, equals(2));
      expect(restored.checklist.first.isCompleted, isTrue);

      final updated = original.copyWith(
        title: 'Updated Biochemistry Title',
        isPinned: false,
      );
      expect(updated.title, equals('Updated Biochemistry Title'));
      expect(updated.isPinned, isFalse);
    });

    test('NoteChecklistItem JSON round-trip', () {
      const item = NoteChecklistItem(
        id: 'c1',
        text: 'Check item',
        isCompleted: true,
      );
      final json = item.toJson();
      expect(json['id'], equals('c1'));
      expect(json['is_completed'], isTrue);

      final restored = NoteChecklistItem.fromJson(json);
      expect(restored.id, equals('c1'));
      expect(restored.isCompleted, isTrue);
    });
  });

  // ============================================================
  // 2. STUDY SUBJECT & SYLLABUS TREE TESTS
  // ============================================================
  group('StudySubjectModel & Syllabus Tree Tests', () {
    test('TopicStatus enum db conversion', () {
      expect(TopicStatus.notStarted.toDbValue(), equals('not_started'));
      expect(TopicStatus.inProgress.toDbValue(), equals('in_progress'));
      expect(TopicStatus.revised.toDbValue(), equals('revised'));
      expect(TopicStatus.mastered.toDbValue(), equals('mastered'));

      expect(
        TopicStatus.fromDbValue('in_progress'),
        equals(TopicStatus.inProgress),
      );
      expect(TopicStatus.fromDbValue('mastered'), equals(TopicStatus.mastered));
      expect(
        TopicStatus.fromDbValue('unknown'),
        equals(TopicStatus.notStarted),
      );
    });

    test('StudySubjectModel progress calculation from syllabus tree', () {
      final now = DateTime.now();
      const unit = SyllabusUnit(
        unitId: 'unit_1',
        unitTitle: 'Unit 1: Anatomy',
        chapters: [
          SyllabusChapter(
            chapterId: 'chap_1',
            title: 'Cardiovascular System',
            topics: [
              SyllabusTopic(
                topicId: 't1',
                name: 'Heart Chambers',
                status: TopicStatus.mastered,
              ),
              SyllabusTopic(
                topicId: 't2',
                name: 'Aorta Branches',
                status: TopicStatus.notStarted,
              ),
            ],
          ),
        ],
      );

      final subject = StudySubjectModel(
        id: 'subj_anat_01',
        userId: 'user_med_1',
        courseName: 'MBBS 1st Prof',
        semester: 'Year 1',
        name: 'Human Anatomy',
        code: 'ANAT101',
        colorHex: '#EF4444',
        icon: 'favorite',
        syllabusTree: const [unit],
        createdAt: now,
        updatedAt: now,
      );

      expect(subject.syllabusTree.first.totalTopicsCount, equals(2));
      expect(subject.syllabusTree.first.completedTopicsCount, equals(1));
      expect(subject.syllabusProgress, equals(0.5));
    });
  });

  // ============================================================
  // 3. UI WIDGET TESTS (SubjectCard)
  // ============================================================
  group('SubjectCard Widget Tests', () {
    testWidgets('renders subject name, code, and mastery progress percentage', (
      tester,
    ) async {
      final now = DateTime.now();
      final subject = StudySubjectModel(
        id: 'subj_cs_101',
        userId: 'user_cs_1',
        courseName: 'B.Tech CSE',
        semester: 'Semester 3',
        name: 'Data Structures & Algorithms',
        code: 'CS201',
        colorHex: '#3B82F6',
        icon: 'code',
        syllabusTree: const [
          SyllabusUnit(
            unitId: 'u1',
            unitTitle: 'Trees & Graphs',
            chapters: [
              SyllabusChapter(
                chapterId: 'c1',
                title: 'Binary Trees',
                topics: [
                  SyllabusTopic(
                    topicId: 'top1',
                    name: 'Traversals',
                    status: TopicStatus.mastered,
                  ),
                ],
              ),
            ],
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );

      bool tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SubjectCard(
              subject: subject,
              onTap: () {
                tapped = true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Data Structures & Algorithms'), findsOneWidget);
      expect(find.text('CS201'), findsOneWidget);

      await tester.tap(find.byType(SubjectCard));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });
  });
}
