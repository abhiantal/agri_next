// ============================================================
// FILE: test/unit/study_notes_time_promo_unit_test.dart
// PURPOSE: Exhaustive offline unit tests for hardened Study Notes, StudyBook,
//   Pomodoro, and Timekeeper models, providers, PDF sanitization, and edge guards.
// ============================================================

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/studybook/models/study_subject_model.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_note_pdf_service.dart';
import 'package:time_chart/features/time_promo/Timekeeper/models/alarm_challenge_model.dart';
import 'package:time_chart/features/time_promo/Timekeeper/models/timekeeper_alarm_model.dart';
import 'package:time_chart/features/time_promo/pomodoro/models/pomodoro_session_model.dart';
import 'package:time_chart/features/time_promo/pomodoro/providers/pomodoro_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (MethodCall call) async => 1,
        );
  });

  group('NoteChecklistItem & NoteModel Unit Tests', () {
    test(
      'NoteChecklistItem.fromJson coerces bool, int, and string values safely',
      () {
        expect(
          NoteChecklistItem.fromJson({
            'id': '1',
            'text': 'a',
            'is_completed': true,
          }).isCompleted,
          isTrue,
        );
        expect(
          NoteChecklistItem.fromJson({
            'id': '2',
            'text': 'b',
            'is_completed': 1,
          }).isCompleted,
          isTrue,
        );
        expect(
          NoteChecklistItem.fromJson({
            'id': '3',
            'text': 'c',
            'is_completed': 'true',
          }).isCompleted,
          isTrue,
        );
        expect(
          NoteChecklistItem.fromJson({
            'id': '4',
            'text': 'd',
            'is_completed': '1',
          }).isCompleted,
          isTrue,
        );
        expect(
          NoteChecklistItem.fromJson({
            'id': '5',
            'text': 'e',
            'is_completed': 0,
          }).isCompleted,
          isFalse,
        );
        expect(
          NoteChecklistItem.fromJson({
            'id': null,
            'text': null,
            'is_completed': null,
          }).id,
          equals(''),
        );
      },
    );

    test('NoteModel distinguishes StudyBook vs Everyday notes accurately', () {
      final base = NoteModel(
        id: 'n-1',
        userId: 'u-1',
        title: 'Groceries',
        content: 'Milk & eggs',
        createdAt: DateTime(2026, 11, 25),
        updatedAt: DateTime(2026, 11, 25),
      );
      expect(base.isStudyNote, isFalse);
      expect(base.copyWith(subjectId: 'sub-1').isStudyNote, isTrue);
      expect(base.copyWith(noteType: 'academic').isStudyNote, isTrue);
      expect(base.copyWith(noteType: 'canvas').isStudyNote, isTrue);
      expect(base.copyWith(chapterTitle: 'Chapter 1').isStudyNote, isTrue);
      expect(base.copyWith(topicTitle: 'Optics').isStudyNote, isTrue);
      expect(base.copyWith(tags: ['#curriculum']).isStudyNote, isTrue);
    });

    test(
      'StudyNotePdfService generates valid PDF bytes even for emoji-only title',
      () async {
        final note = NoteModel(
          id: 'pdf-1',
          userId: 'u-1',
          title: '🔥🚀🎉',
          content: 'Line 1 🌟 and formulas E = mc^2',
          checklist: const [
            NoteChecklistItem(
              id: 'c1',
              text: 'Check ✅ item 🚀',
              isCompleted: true,
            ),
            NoteChecklistItem(
              id: 'c2',
              text: 'Pending 💡 item',
              isCompleted: false,
            ),
          ],
          createdAt: DateTime(2026, 11, 25),
          updatedAt: DateTime(2026, 11, 25),
        );

        final bytes = await StudyNotePdfService.generateNotePdf(note: note);
        expect(bytes.length, greaterThan(100));
        final header = String.fromCharCodes(bytes.take(5));
        expect(header, equals('%PDF-'));
      },
    );

    test(
      'StudyNotePdfService handles tall portrait images, ultra-tall screenshots, and multi-page text/Cornell notes without PdfTooBigPageException',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('pdf_note_test_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        // 3:4 portrait photo (previously > 714pt at 531pt width -> triggered 20-page loop)
        final portrait34 = img.Image(width: 900, height: 1200);
        img.fill(portrait34, color: img.ColorRgb8(240, 245, 255));
        final portrait34File = File('${tempDir.path}/photo_34.png');
        await portrait34File.writeAsBytes(img.encodePng(portrait34));

        // 9:16 portrait screenshot
        final portrait916 = img.Image(width: 540, height: 960);
        img.fill(portrait916, color: img.ColorRgb8(230, 240, 250));
        final portrait916File = File('${tempDir.path}/photo_916.png');
        await portrait916File.writeAsBytes(img.encodePng(portrait916));

        // Ultra-tall scrolling strip (> 2.2x aspect ratio)
        final tallStrip = img.Image(width: 400, height: 1600);
        img.fill(tallStrip, color: img.ColorRgb8(250, 250, 245));
        final tallStripFile = File('${tempDir.path}/strip.png');
        await tallStripFile.writeAsBytes(img.encodePng(tallStrip));

        final longParagraph = List.filled(
          160,
          'Active recall and spaced repetition improve long-term clinical retention across organ systems.',
        ).join(' ');
        final longCues = List.generate(
          60,
          (i) => 'Q${i + 1}: Explain mechanism and key rate-limiting step #$i.',
        ).join('\n');
        final longSummary = List.filled(
          80,
          'High-yield takeaway connecting biochemical pathways to bedside diagnosis.',
        ).join(' ');

        final note = NoteModel(
          id: 'pdf-big-1',
          userId: 'u-1',
          title: 'note',
          content: longParagraph,
          noteType: 'academic',
          chapterTitle: 'Metabolism',
          topicTitle: 'Glycolysis & TCA',
          mediaUrls: [
            portrait34File.path,
            portrait916File.path,
            tallStripFile.path,
          ],
          checklist: List.generate(
            45,
            (i) => NoteChecklistItem(
              id: 'chk-$i',
              text: 'Review practice vignette #${i + 1} and annotate pearls',
              isCompleted: i.isEven,
            ),
          ),
          academicMeta: {
            'cornell_cues_text': longCues,
            'cornell_summary': longSummary,
          },
          createdAt: DateTime(2026, 11, 27),
          updatedAt: DateTime(2026, 11, 27),
        );

        final bytes = await StudyNotePdfService.generateNotePdf(
          note: note,
          subjectName: 'Biochemistry',
        );
        expect(bytes.length, greaterThan(1000));
        expect(String.fromCharCodes(bytes.take(5)), equals('%PDF-'));
      },
    );

    test(
      'StudyNotePdfService slices multi-sheet canvas notes cleanly without Border assertion or page overflow',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('pdf_canvas_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final canvasImg = img.Image(width: 500, height: 1800);
        img.fill(canvasImg, color: img.ColorRgb8(15, 23, 42));
        final canvasFile = File('${tempDir.path}/canvas_123.png');
        await canvasFile.writeAsBytes(img.encodePng(canvasImg));

        final note = NoteModel(
          id: 'pdf-canvas-1',
          userId: 'u-1',
          title: 'Canvas Note',
          content: '',
          noteType: 'canvas',
          mediaUrls: [canvasFile.path],
          academicMeta: {
            'paper_tone': 'dark',
            'canvas_height': 1800.0,
            'canvas_strokes': [
              {
                'points': [
                  [10.0, 1650.0],
                ],
              },
            ],
          },
          createdAt: DateTime(2026, 11, 27),
          updatedAt: DateTime(2026, 11, 27),
        );

        final bytes = await StudyNotePdfService.generateNotePdf(note: note);
        expect(bytes.length, greaterThan(1000));
        expect(String.fromCharCodes(bytes.take(5)), equals('%PDF-'));
      },
    );
  });

  group('StudySubjectModel Syllabus Tree Unit Tests', () {
    test(
      'SyllabusUnit and StudySubjectModel calculate progress and serialize cleanly',
      () {
        final subject = StudySubjectModel(
          id: 'sub-unit-1',
          userId: 'u-1',
          name: 'Biochemistry',
          code: 'BIO101',
          courseName: 'MBBS',
          semester: 'Sem 1',
          syllabusTree: const [
            SyllabusUnit(
              unitId: 'u1',
              unitTitle: 'Metabolism',
              chapters: [
                SyllabusChapter(
                  chapterId: 'c1',
                  title: 'Glycolysis',
                  weightageMarks: 20,
                  topics: [
                    SyllabusTopic(
                      topicId: 't1',
                      name: 'Steps',
                      status: TopicStatus.mastered,
                      confidenceLevel: 5,
                    ),
                    SyllabusTopic(
                      topicId: 't2',
                      name: 'Regulation',
                      status: TopicStatus.revised,
                      confidenceLevel: 4,
                    ),
                    SyllabusTopic(
                      topicId: 't3',
                      name: 'Clinical',
                      status: TopicStatus.notStarted,
                      confidenceLevel: 1,
                    ),
                  ],
                ),
              ],
            ),
          ],
          totalTopicsCount: 3,
          completedTopicsCount: 2,
          totalStudyMinutes: 90,
          createdAt: DateTime(2026, 11, 25),
          updatedAt: DateTime(2026, 11, 25),
        );

        expect(subject.syllabusTree.first.totalTopicsCount, equals(3));
        expect(subject.syllabusTree.first.completedTopicsCount, equals(2));
        expect(subject.syllabusProgress, closeTo(2 / 3, 0.01));

        final row = subject.toRow();
        final restored = StudySubjectModel.fromJson(row);
        expect(restored.name, equals('Biochemistry'));
        expect(
          restored.syllabusTree.first.chapters.first.topics.length,
          equals(3),
        );
        expect(
          restored.syllabusTree.first.chapters.first.topics[1].status,
          equals(TopicStatus.revised),
        );
      },
    );
  });

  group('PomodoroProvider & PomodoroMode Unit Tests', () {
    test(
      'PomodoroProvider timer start/pause/reset/skip/task link/zen & dispose recovery',
      () {
        final p = PomodoroProvider();
        expect(p.isDisposed, isFalse);

        p.setMode(PomodoroMode.deepFocus);
        expect(p.targetMinutes, equals(25));
        expect(p.remainingSeconds, equals(25 * 60));

        p.setPresetMinutes(15);
        expect(p.targetMinutes, equals(15));
        expect(p.formattedTime, equals('15:00'));

        p.setLinkedTask('task-1', 'Review Pathology', taskType: 'Day Task');
        expect(p.linkedTaskId, equals('task-1'));
        expect(p.linkedTaskName, equals('Review Pathology'));

        p.toggleZenMode();
        expect(p.isZenModeActive, isTrue);

        p.startTimer();
        expect(p.isRunning, isTrue);
        expect(p.targetEndDateTime, isNotNull);

        p.syncWithClock();
        expect(p.remainingSeconds, lessThanOrEqualTo(15 * 60));

        p.pauseTimer();
        expect(p.isRunning, isFalse);
        expect(p.isPaused, isTrue);

        p.skipSession();
        expect(p.mode, equals(PomodoroMode.shortBreak));
        expect(p.targetMinutes, equals(5));

        p.clearLinkedTask();
        expect(p.linkedTaskId, isNull);

        p.dispose();
        expect(p.isDisposed, isTrue);

        // Singleton factory must return a fresh live instance after disposal
        final recreated = PomodoroProvider();
        expect(recreated.isDisposed, isFalse);
        expect(identical(p, recreated), isFalse);
        recreated.cleanup();
      },
    );
  });

  group('TimekeeperAlarmModel & Challenge Unit Tests', () {
    test(
      'TimekeeperAlarmModel.fromJson coerces nums and clamps out-of-range fields',
      () {
        final restored = TimekeeperAlarmModel.fromJson({
          'id': -5,
          'hour': 99.0,
          'minute': -10,
          'label': 'Clamped Alarm',
          'isEnabled': 1,
          'repeatDays': [0, 1, 5, 7, 9],
          'volume': 2.5,
          'gradualRampSeconds': -20,
          'vibrate': 0,
          'snoozeDurationMinutes': 0,
          'snoozeCount': -3,
          'challengeType': 'shake',
          'challengeDifficulty': 'hard',
          'createdAt': 'not-a-date',
        });

        expect(restored.id, equals(1));
        expect(restored.hour, equals(23));
        expect(restored.minute, equals(0));
        expect(restored.isEnabled, isTrue);
        expect(restored.repeatDays, equals({1, 5, 7}));
        expect(restored.volume, equals(1.0));
        expect(restored.gradualRampSeconds, equals(0));
        expect(restored.vibrate, isFalse);
        expect(restored.snoozeDurationMinutes, equals(1));
        expect(restored.snoozeCount, equals(0));
        expect(restored.challengeType, equals(AlarmChallengeType.shake));
      },
    );

    test(
      'MathChallengeProblem and ShakeChallengeConfig generate valid challenges',
      () {
        for (final diff in ['easy', 'medium', 'hard']) {
          final math = MathChallengeProblem.generate(diff);
          expect(math.question, endsWith('= ?'));
          expect(math.correctAnswer, greaterThanOrEqualTo(0));
        }
        expect(
          ShakeChallengeConfig.fromDifficulty('easy').targetShakes,
          equals(12),
        );
        expect(
          ShakeChallengeConfig.fromDifficulty('medium').targetShakes,
          equals(20),
        );
        expect(
          ShakeChallengeConfig.fromDifficulty('hard').targetShakes,
          equals(35),
        );
      },
    );
  });
}
