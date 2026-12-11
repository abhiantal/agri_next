// ============================================================
// FILE: test/features/study_notes/study_notes_widget_and_flow_test.dart
// PURPOSE: Comprehensive Widget, Screen, Component & Responsiveness Tests for Study Notes & StudyBook
// TESTING: NoteCard, SubjectCard, SyllabusUnitTile, AcademicCalloutBox, Multi-Size & Text Scale Responsiveness
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/providers/note_provider.dart';
import 'package:time_chart/features/study_notes/notebook/widgets/note_card.dart';
import 'package:time_chart/features/study_notes/studybook/models/study_subject_model.dart';
import 'package:time_chart/features/study_notes/studybook/widgets/academic_callout_box.dart';
import 'package:time_chart/features/study_notes/studybook/widgets/study_stat_banner.dart';
import 'package:time_chart/features/study_notes/studybook/widgets/subject_card.dart';
import 'package:time_chart/features/study_notes/studybook/widgets/syllabus_tree_tile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Mock connectivity channel so widget tests run smoothly
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (MethodCall methodCall) async => ['wifi'],
      );

  Widget createTestWidget(
    Widget child, {
    Size? mediaQuerySize,
    double textScale = 1.0,
  }) {
    return ChangeNotifierProvider<NoteProvider>.value(
      value: NoteProvider(),
      child: MaterialApp(
        theme: ThemeData.light(useMaterial3: true),
        home: MediaQuery(
          data: MediaQueryData(
            size: mediaQuerySize ?? const Size(390, 844),
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
  }

  group('Study Notes Widget & UI Components Test Suite', () {
    // ============================================================
    // 1. NoteCard Widget Verification
    // ============================================================
    testWidgets(
      '1. NoteCard displays title, content, checklist, tags, and pin badge',
      (tester) async {
        final note = NoteModel(
          id: 'test-n-1',
          title: 'Differential Equations',
          content: 'Separable variables and integrating factors',
          isPinned: true,
          colorHex: '#1E293B',
          tags: const ['#Math', '#Calculus'],
          checklist: const [
            NoteChecklistItem(
              id: 'c1',
              text: 'Derive factor',
              isCompleted: true,
            ),
            NoteChecklistItem(
              id: 'c2',
              text: 'Solve initial value',
              isCompleted: false,
            ),
          ],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

        bool tapped = false;
        bool longPressed = false;

        await tester.pumpWidget(
          createTestWidget(
            NoteCard(
              note: note,
              onTap: () => tapped = true,
              onLongPress: () => longPressed = true,
            ),
          ),
        );

        expect(find.text('Differential Equations'), findsOneWidget);
        expect(
          find.text('Separable variables and integrating factors'),
          findsOneWidget,
        );
        expect(find.text('#Math'), findsOneWidget);
        expect(find.text('#Calculus'), findsOneWidget);
        expect(find.text('Derive factor'), findsOneWidget);
        expect(find.text('Solve initial value'), findsOneWidget);
        expect(find.text('PINNED'), findsOneWidget);

        // Verify tap and long press interactions
        await tester.tap(find.byType(NoteCard));
        await tester.pump();
        expect(tapped, isTrue);

        await tester.longPress(find.byType(NoteCard));
        await tester.pump();
        expect(longPressed, isTrue);

        // Advance any background connectivity timers
        await tester.pump(const Duration(seconds: 5));

        expect(tester.takeException(), isNull);
      },
    );

    // ============================================================
    // 2. SubjectCard Widget Verification
    // ============================================================
    testWidgets(
      '2. SubjectCard displays subject name, code, progress, and topic metrics',
      (tester) async {
        final subject = StudySubjectModel(
          id: 'sub-test-1',
          name: 'Neuroanatomy',
          code: 'ANAT301',
          courseName: 'MBBS 1st Prof',
          colorHex: '#3B82F6',
          icon: 'psychology',
          totalStudyMinutes: 240,
          completedTopicsCount: 6,
          totalTopicsCount: 10,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );

        bool cardTapped = false;

        await tester.pumpWidget(
          createTestWidget(
            SizedBox(
              width: 200,
              height: 200,
              child: SubjectCard(
                subject: subject,
                onTap: () => cardTapped = true,
              ),
            ),
          ),
        );

        expect(find.text('Neuroanatomy'), findsOneWidget);
        expect(find.text('ANAT301'), findsOneWidget);
        expect(find.text('6/10 Topics'), findsOneWidget);
        expect(find.text('60%'), findsOneWidget);

        await tester.tap(find.byType(SubjectCard));
        await tester.pump();
        expect(cardTapped, isTrue);

        expect(tester.takeException(), isNull);
      },
    );

    // ============================================================
    // 3. SyllabusUnitTile Widget Verification
    // ============================================================
    testWidgets(
      '3. SyllabusUnitTile displays unit title and chapter information',
      (tester) async {
        final unit = SyllabusUnit(
          unitId: 'u-1',
          unitTitle: 'Unit 1: Central Nervous System',
          chapters: [
            const SyllabusChapter(
              chapterId: 'ch-1',
              title: 'Cerebral Cortex & Basal Ganglia',
              weightageMarks: 20,
              topics: [
                SyllabusTopic(
                  topicId: 'top-1',
                  name: 'Motor and Sensory Homunculus',
                  status: TopicStatus.mastered,
                  confidenceLevel: 5,
                ),
                SyllabusTopic(
                  topicId: 'top-2',
                  name: 'Parkinsonism Pathways',
                  status: TopicStatus.inProgress,
                  confidenceLevel: 2,
                ),
              ],
            ),
          ],
        );

        await tester.pumpWidget(
          createTestWidget(
            SyllabusUnitTile(
              unit: unit,
              subjectId: 'sub-test-1',
              subjectName: 'Neuroanatomy',
              onTopicStatusChange: (tId, status) {},
              onConvertTopicToTask: (topic, ch) {},
            ),
          ),
        );

        expect(find.text('Unit 1: Central Nervous System'), findsOneWidget);
        expect(find.textContaining('Topics'), findsOneWidget);

        expect(tester.takeException(), isNull);
      },
    );

    // ============================================================
    // 4. AcademicCalloutBox Verification (5 Variants)
    // ============================================================
    testWidgets(
      '4. AcademicCalloutBox renders clinical, formula, legal, and mnemonic styles',
      (tester) async {
        await tester.pumpWidget(
          createTestWidget(
            const Column(
              children: [
                AcademicCalloutBox(
                  type: CalloutType.clinical,
                  content:
                      'First-line therapy for acute anaphylaxis is Epinephrine IM.',
                ),
                AcademicCalloutBox(
                  type: CalloutType.formula,
                  content: r'E = mc^2',
                ),
                AcademicCalloutBox(
                  type: CalloutType.legal,
                  content: 'Mens rea and actus reus must concur.',
                ),
                AcademicCalloutBox(
                  type: CalloutType.mnemonic,
                  content: 'CRASH and Burn for Kawasaki disease symptoms.',
                ),
                AcademicCalloutBox(
                  type: CalloutType.keyFact,
                  content: 'Mitochondria contain their own circular DNA.',
                ),
              ],
            ),
          ),
        );

        expect(find.text('Clinical Findings & Drug of Choice'), findsOneWidget);
        expect(
          find.text(
            'First-line therapy for acute anaphylaxis is Epinephrine IM.',
          ),
          findsOneWidget,
        );
        expect(find.text('Formula & Variable Definitions'), findsOneWidget);
        expect(find.text('Statute Section & Legal Ratio'), findsOneWidget);
        expect(find.text('High-Yield Memory Mnemonic'), findsOneWidget);
        expect(find.text('Must-Know Key Fact'), findsOneWidget);

        expect(tester.takeException(), isNull);
      },
    );

    // ============================================================
    // 5. StudyStatBanner Verification
    // ============================================================
    testWidgets(
      '5. StudyStatBanner renders total hours and progress percentage correctly',
      (tester) async {
        await tester.pumpWidget(
          createTestWidget(
            const StudyStatBanner(
              totalHours: 42.5,
              syllabusProgress: 0.75,
              activeSubjectsCount: 5,
            ),
          ),
        );

        expect(find.text('42.5h'), findsOneWidget);
        expect(find.text('75%'), findsWidgets);
        expect(find.text('StudyBook Learning'), findsOneWidget);

        expect(tester.takeException(), isNull);
      },
    );

    // ============================================================
    // 6. Multi-Viewport & Text Scaling Overflow Gate (Task 5 & 10)
    // ============================================================
    const testScreenSizes = [
      Size(320, 568), // Small device (iPhone SE 1st gen)
      Size(360, 640), // Standard Android
      Size(390, 844), // iPhone 13/14/15
      Size(430, 932), // iPhone Pro Max
      Size(768, 1024), // iPad / Tablet
    ];

    const testTextScales = [1.0, 1.3, 1.6];

    for (final size in testScreenSizes) {
      for (final scale in testTextScales) {
        testWidgets(
          '6. Zero RenderFlex overflow at ${size.width.toInt()}x${size.height.toInt()} with textScale $scale',
          (tester) async {
            final note = NoteModel(
              id: 'overflow-test',
              title:
                  'Very Long Title For Testing Extreme Responsiveness And Screen Boundary Handling In StudyBook',
              content:
                  'Comprehensive description covering detailed scientific concepts, high-yield active recall points, and clinical summaries designed to verify zero layout overflow across extreme devices.',
              isPinned: true,
              tags: const ['#LongTag1', '#LongTag2', '#AcademicCurriculum'],
              checklist: const [
                NoteChecklistItem(
                  id: 'c1',
                  text:
                      'Exhaustive checklist item testing multiple line wrapping capability without clipping',
                  isCompleted: true,
                ),
              ],
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            );

            await tester.pumpWidget(
              createTestWidget(
                Column(
                  children: [
                    const StudyStatBanner(
                      totalHours: 120.0,
                      syllabusProgress: 0.85,
                      activeSubjectsCount: 8,
                    ),
                    NoteCard(note: note, onTap: () {}),
                    const AcademicCalloutBox(
                      type: CalloutType.clinical,
                      content:
                          'High-yield clinical pearl checking auto-wrap and padding constraints.',
                    ),
                  ],
                ),
                mediaQuerySize: size,
                textScale: scale,
              ),
            );

            await tester.pump();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Failed overflow check at ${size.width} textScale $scale',
            );
          },
        );
      }
    }
  });
}
