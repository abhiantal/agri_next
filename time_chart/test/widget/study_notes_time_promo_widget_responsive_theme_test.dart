// ============================================================
// FILE: test/widget/study_notes_time_promo_widget_responsive_theme_test.dart
// PURPOSE: Light & Dark theme compliance, Reduced Motion, and Responsive Viewport
//   stress tests (320px..768px x 1.0..1.6 textScale) for hardened Study Notes,
//   StudyBook, Pomodoro, and Timekeeper widgets & sheets.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/providers/note_provider.dart';
import 'package:time_chart/features/study_notes/notebook/repositories/note_repository.dart';
import 'package:time_chart/features/study_notes/notebook/screens/note_sketch_screen.dart';
import 'package:time_chart/features/study_notes/notebook/widgets/note_card.dart';
import 'package:time_chart/features/study_notes/studybook/bottom_sheets/link_curriculum_note_bottom_sheet.dart';
import 'package:time_chart/features/study_notes/studybook/bottom_sheets/study_ai_context_bottom_sheet.dart';
import 'package:time_chart/features/study_notes/studybook/models/study_subject_model.dart';
import 'package:time_chart/features/study_notes/studybook/providers/study_library_provider.dart';
import 'package:time_chart/features/study_notes/studybook/repositories/study_subject_repository.dart';
import 'package:time_chart/features/study_notes/studybook/screens/tabs/study_exam_practice_tab.dart';
import 'package:time_chart/features/study_notes/studybook/widgets/academic_callout_box.dart';
import 'package:time_chart/features/study_notes/studybook/widgets/study_stat_banner.dart';
import 'package:time_chart/features/study_notes/studybook/widgets/subject_card.dart';
import 'package:time_chart/features/study_notes/studybook/widgets/syllabus_tree_tile.dart';
import 'package:time_chart/features/time_promo/Timekeeper/models/timekeeper_alarm_model.dart';
import 'package:time_chart/features/time_promo/Timekeeper/screens/timekeeper_ring_screen.dart';
import 'package:time_chart/features/time_promo/Timekeeper/widgets/timekeeper_alarm_card.dart';
import 'package:time_chart/features/time_promo/Timekeeper/widgets/timekeeper_challenge_widget.dart';
import 'package:time_chart/features/time_promo/Timekeeper/widgets/timekeeper_clock_view.dart';
import 'package:time_chart/features/time_promo/pomodoro/providers/pomodoro_provider.dart';
import 'package:time_chart/features/time_promo/pomodoro/screens/pomodoro_screen.dart';

class _MockNoteRepo extends Mock implements NoteRepository {}

class _MockSubjectRepo extends Mock implements StudySubjectRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockNoteRepo mockNoteRepo;
  late _MockSubjectRepo mockSubjectRepo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (MethodCall call) async => 1,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/connectivity'),
          (MethodCall call) async => ['wifi'],
        );

    mockNoteRepo = _MockNoteRepo();
    mockSubjectRepo = _MockSubjectRepo();
    when(() => mockNoteRepo.currentUserId).thenReturn('test-uid');
    when(() => mockNoteRepo.getNotes(any())).thenAnswer((_) async => []);
    when(
      () => mockNoteRepo.watchNotes(any()),
    ).thenAnswer((_) => Stream.value([]));
    when(() => mockSubjectRepo.currentUserId).thenReturn('test-uid');
    when(() => mockSubjectRepo.watchSubjects(any())).thenAnswer(
      (_) => Stream.value([
        StudySubjectModel(
          id: 'sub-1',
          userId: 'test-uid',
          name: 'Clinical Pathology',
          code: 'PATH201',
          courseName: 'MBBS',
          semester: 'Prof 2',
          syllabusTree: const [
            SyllabusUnit(
              unitId: 'u1',
              unitTitle: 'General',
              chapters: [
                SyllabusChapter(
                  chapterId: 'ch1',
                  title: 'Cell Injury',
                  weightageMarks: 15,
                  topics: [
                    SyllabusTopic(
                      topicId: 'top1',
                      name: 'Apoptosis and Necrosis Pathways',
                      status: TopicStatus.mastered,
                      confidenceLevel: 5,
                    ),
                  ],
                ),
              ],
            ),
          ],
          totalTopicsCount: 1,
          completedTopicsCount: 1,
          createdAt: DateTime(2026, 11, 25),
          updatedAt: DateTime(2026, 11, 25),
        ),
      ]),
    );
  });

  Widget wrapResponsive({
    required Widget child,
    Size size = const Size(390, 844),
    double textScale = 1.0,
    ThemeData? theme,
    bool disableAnimations = false,
  }) {
    final noteProvider = NoteProvider.withRepository(
      repository: mockNoteRepo,
      autoLoad: false,
    );
    final libraryProvider = StudyLibraryProvider(repository: mockSubjectRepo);

    return MultiProvider(
      providers: [
        ChangeNotifierProvider<NoteProvider>.value(value: noteProvider),
        ChangeNotifierProvider<StudyLibraryProvider>.value(
          value: libraryProvider,
        ),
        ChangeNotifierProvider<PomodoroProvider>.value(
          value: PomodoroProvider(),
        ),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.getLightTheme(),
        builder: (context, innerChild) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              size: size,
              textScaler: TextScaler.linear(textScale),
              disableAnimations: disableAnimations,
            ),
            child: innerChild ?? const SizedBox.shrink(),
          );
        },
        home: child,
      ),
    );
  }

  group('Hardened Crash & Theme Defect Regression Tests', () {
    testWidgets(
      'LinkCurriculumNoteBottomSheet handles empty string initial values without Dropdown assertion',
      (tester) async {
        await tester.pumpWidget(
          wrapResponsive(
            child: const Scaffold(
              body: LinkCurriculumNoteBottomSheet(
                initialSubjectId: 'sub-1',
                initialChapterTitle: '',
                initialTopicTitle: '',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Choose a chapter...'), findsOneWidget);
      },
    );

    testWidgets(
      'NoteSketchScreen renders Light & Dark themes and accepts canvas strokes cleanly',
      (tester) async {
        for (final theme in [
          AppTheme.getLightTheme(),
          AppTheme.getDarkTheme(),
        ]) {
          await tester.pumpWidget(
            wrapResponsive(
              theme: theme,
              child: const NoteSketchScreen(noteAccentColor: Color(0xFF2196F3)),
            ),
          );
          await tester.pumpAndSettle();

          final drag = await tester.startGesture(const Offset(120, 220));
          await drag.moveBy(const Offset(40, 25));
          await drag.up();
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'PomodoroScreen Zen Mode renders cleanly in Light Theme and Dark Theme',
      (tester) async {
        final provider = PomodoroProvider();
        if (!provider.isZenModeActive) {
          provider.toggleZenMode();
        }

        for (final theme in [
          AppTheme.getLightTheme(),
          AppTheme.getDarkTheme(),
        ]) {
          await tester.pumpWidget(
            wrapResponsive(
              theme: theme,
              size: const Size(320, 568),
              textScale: 1.6,
              disableAnimations: true,
              child: const PomodoroScreen(isEmbedded: false),
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.text('Tap anywhere to exit Zen Mode'), findsOneWidget);
        }

        if (provider.isZenModeActive) {
          provider.toggleZenMode();
        }
        provider.cleanup();
      },
    );

    testWidgets(
      'TimekeeperRingScreen respects disableAnimations and renders math challenge at 320px@1.6x',
      (tester) async {
        final alarm = TimekeeperAlarmModel(
          id: 77,
          hour: 6,
          minute: 30,
          label: 'Early Bird Deep Work Alarm With Very Long Label',
          snoozeCount: 1,
          challengeType: AlarmChallengeType.math,
          challengeDifficulty: 'medium',
          vibrate: false,
          createdAt: DateTime(2026, 11, 25),
        );

        await tester.pumpWidget(
          wrapResponsive(
            size: const Size(320, 568),
            textScale: 1.6,
            disableAnimations: true,
            theme: AppTheme.getDarkTheme(),
            child: TimekeeperRingScreen(
              alarm: alarm,
              onDismiss: () {},
              onSnooze: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('TIMEKEEPER ALARM'), findsOneWidget);
        expect(find.byType(TimekeeperMathChallengeWidget), findsOneWidget);
      },
    );
  });

  group('Multi-Viewport x TextScale Overflow Matrix (320..768 x 1.0..1.6)', () {
    const viewports = [
      Size(320, 568),
      Size(360, 640),
      Size(390, 844),
      Size(430, 932),
      Size(768, 1024),
    ];
    const scales = [1.0, 1.3, 1.6];

    for (final size in viewports) {
      for (final scale in scales) {
        testWidgets(
          'Zero overflow across hardened cards, syllabus tile, clock & Pomodoro at ${size.width.toInt()}px @ ${scale}x',
          (tester) async {
            final note = NoteModel(
              id: 'resp-note',
              title: 'Very Long Academic Note Title For Stress Verification',
              content:
                  'Detailed note body for overflow verification across screen widths.',
              isPinned: true,
              tags: const ['#Pathology', '#Urgent', '#BoardExam'],
              createdAt: DateTime(2026, 11, 25),
              updatedAt: DateTime(2026, 11, 25),
            );
            final subject = StudySubjectModel(
              id: 'resp-sub',
              name: 'Neuroanatomy & Systems Biology',
              code: 'NEUR301',
              courseName: 'Medical Sciences',
              semester: 'Year 2',
              totalTopicsCount: 10,
              completedTopicsCount: 7,
              createdAt: DateTime(2026, 11, 25),
              updatedAt: DateTime(2026, 11, 25),
            );
            const unit = SyllabusUnit(
              unitId: 'ru-1',
              unitTitle: 'Unit 1: Brainstem Pathways & Nuclei',
              chapters: [
                SyllabusChapter(
                  chapterId: 'rc-1',
                  title: 'Cranial Nerve Nuclei',
                  weightageMarks: 25,
                  topics: [
                    SyllabusTopic(
                      topicId: 'rt-1',
                      name: 'Trigeminal Sensory & Motor Complexes',
                      status: TopicStatus.revised,
                      confidenceLevel: 4,
                    ),
                  ],
                ),
              ],
            );
            final alarm = TimekeeperAlarmModel(
              id: 42,
              hour: 19,
              minute: 45,
              label: 'Evening Revision Sprint Alarm Label',
              isEnabled: true,
              repeatDays: const {1, 3, 5},
              challengeType: AlarmChallengeType.shake,
              createdAt: DateTime(2026, 11, 25),
            );

            await tester.pumpWidget(
              wrapResponsive(
                size: size,
                textScale: scale,
                theme: scale > 1.3
                    ? AppTheme.getLightTheme()
                    : AppTheme.getDarkTheme(),
                disableAnimations: true,
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: Column(
                      children: [
                        const StudyStatBanner(
                          totalHours: 14.5,
                          syllabusProgress: 0.72,
                          activeSubjectsCount: 4,
                        ),
                        SizedBox(
                          height: 190,
                          width: size.width / 2,
                          child: SubjectCard(subject: subject, onTap: () {}),
                        ),
                        SyllabusUnitTile(
                          unit: unit,
                          subjectId: 'resp-sub',
                          subjectName: 'Neuroanatomy',
                          onTopicStatusChange: (_, _) {},
                          onConvertTopicToTask: (_, _) {},
                        ),
                        NoteCard(note: note, onTap: () {}),
                        const AcademicCalloutBox(
                          type: CalloutType.mnemonic,
                          content:
                              'Oh Once One Takes The Anatomy Final Very Good Vacations Are Heavenly',
                        ),
                        TimekeeperClockView(nextAlarm: alarm),
                        TimekeeperAlarmCard(
                          alarm: alarm,
                          onToggle: (_) {},
                          onTap: () {},
                          onDuplicate: () {},
                          onDelete: () {},
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('StudyBook Context Sheet & Exam Practice Regression Tests', () {
    testWidgets(
      'StudyAiContextBottomSheet wraps ListTiles directly in Material without DecoratedBox ink-splash assertions',
      (tester) async {
        final testNote = NoteModel(
          id: 'ctx-note-1',
          userId: 'test-uid',
          title: 'Cell Injury Summary Note',
          content: 'Coagulative vs liquefactive necrosis key features.',
          noteType: 'text',
          tags: const ['#Path'],
          createdAt: DateTime(2026, 11, 25),
          updatedAt: DateTime(2026, 11, 25),
        );
        when(() => mockNoteRepo.getNotes(any())).thenAnswer(
          (_) async => [testNote],
        );
        when(
          () => mockNoteRepo.watchNotes(any()),
        ).thenAnswer((_) => Stream.value([testNote]));

        final noteProv = NoteProvider.withRepository(
          repository: mockNoteRepo,
          autoLoad: true,
        );
        final libProv = StudyLibraryProvider(repository: mockSubjectRepo);

        for (final theme in [
          AppTheme.getDarkTheme(),
          AppTheme.getLightTheme(),
        ]) {
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<NoteProvider>.value(value: noteProv),
                ChangeNotifierProvider<StudyLibraryProvider>.value(
                  value: libProv,
                ),
              ],
              child: MaterialApp(
                theme: theme,
                home: Scaffold(
                  body: Builder(
                    builder: (ctx) => Center(
                      child: ElevatedButton(
                        onPressed: () {
                          StudyAiContextBottomSheet.show(ctx, initialTab: 0);
                        },
                        child: const Text('Open Context'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.tap(find.text('Open Context'));
          await tester.pumpAndSettle();
          expect(find.text('Apoptosis and Necrosis Pathways'), findsOneWidget);

          final topicTile = find.byType(ListTile).first;
          final nearestMaterial = tester.widget<Material>(
            find.ancestor(
              of: topicTile,
              matching: find.byType(Material),
            ).first,
          );
          expect(nearestMaterial.shape, isA<RoundedRectangleBorder>());

          await tester.tap(find.textContaining('Study Notes'));
          await tester.pump();
          expect(find.text('Cell Injury Summary Note'), findsOneWidget);
          expect(tester.takeException(), isNull);

          // Close modal before next theme iteration
          Navigator.of(tester.element(find.byType(StudyAiContextBottomSheet)))
              .pop();
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets(
      'StudyExamPracticeTab context attachment bar renders long topic & subject without Row overflow on 320px width',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        when(() => mockSubjectRepo.watchSubjects(any())).thenAnswer(
          (_) => Stream.value([
            StudySubjectModel(
              id: 'sub-long',
              userId: 'test-uid',
              name: 'Clinical Pathology & Molecular Diagnostics',
              code: 'PATH201',
              courseName: 'MBBS',
              semester: 'Prof 2',
              syllabusTree: const [
                SyllabusUnit(
                  unitId: 'u1',
                  unitTitle: 'General',
                  chapters: [
                    SyllabusChapter(
                      chapterId: 'ch1',
                      title: 'Cell Injury',
                      weightageMarks: 15,
                      topics: [
                        SyllabusTopic(
                          topicId: 'top-long',
                          name:
                              'Apoptosis and Necrosis Pathways Ultra Long Title',
                          status: TopicStatus.mastered,
                          confidenceLevel: 5,
                        ),
                      ],
                    ),
                  ],
                ),
              ],
              totalTopicsCount: 1,
              completedTopicsCount: 1,
              createdAt: DateTime(2026, 11, 25),
              updatedAt: DateTime(2026, 11, 25),
            ),
          ]),
        );

        final noteProv = NoteProvider.withRepository(
          repository: mockNoteRepo,
          autoLoad: false,
        );
        final libProv = StudyLibraryProvider(repository: mockSubjectRepo);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<NoteProvider>.value(value: noteProv),
              ChangeNotifierProvider<StudyLibraryProvider>.value(
                value: libProv,
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: const StudyExamPracticeTab(),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Attach'));
        await tester.pumpAndSettle();

        final topicFinder = find.text(
          'Apoptosis and Necrosis Pathways Ultra Long Title',
        );
        await tester.ensureVisible(topicFinder);
        await tester.tap(topicFinder);
        await tester.pumpAndSettle();

        expect(
          find.text('TOPIC: Apoptosis and Necrosis Pathways Ultra Long Title'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('AI Master Notes'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
