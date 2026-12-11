// ============================================================
// FILE: test/features/personal/study_note_attachment_readonly_test.dart
// PURPOSE: End-to-end verification of Study Note PDF / Note attachments across
//   Day Tasks, Week Tasks, Long Goals, Bucket List, Diary, ItemMediaGallerySheet,
//   FeedbackNoteDocumentCard, FullScreenMediaViewer, and StudyNoteReadOnlyViewerScreen.
//   Ensures strict Read-Only viewing, proper document classification (never treated as Image),
//   correct notesMedia bucket selection, zero Invalid image data errors, and zero overflow.
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart' hide Feedback;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart'
    as bm;
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart'
    as dm;
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/media_gallery/item_media_gallery_sheet.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_section.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/study_note_read_only_viewer.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart'
    as dt;
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart'
    as lg;
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart'
    as wt;
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/studybook/services/study_note_pdf_service.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';

// Valid 1x1 transparent PNG bytes for local image decoding without network I/O.
final Uint8List _kOneByOnePng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  StudyNotePdfService.useSystemFontsOnly = true;

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (MethodCall _) async => ['wifi'],
      );

  const canonicalNotePath = 'usr-123/note-abc-1/notes-media/note-abc-1.pdf';
  const signedNoteHttpsUrl =
      'https://example.supabase.co/storage/v1/object/sign/notes-media/usr-123/note-abc-1/notes-media/note-abc-1.pdf?token=signed_tok_1';
  const windowsCachePath =
      r'C:\Users\demo\Documents\media_cache\notes-media\note-abc-1.pdf';
  const photoPath = 'usr-123/item-1/daily-task-media/snap.jpg';

  group('StudyNoteMediaHelper classification & bucket resolution', () {
    test('Recognizes canonical, signed HTTPS, and Windows cache note PDFs', () {
      expect(StudyNoteMediaHelper.isStudyNotePdf(canonicalNotePath), isTrue);
      expect(StudyNoteMediaHelper.isStudyNotePdf(signedNoteHttpsUrl), isTrue);
      expect(StudyNoteMediaHelper.isStudyNotePdf(windowsCachePath), isTrue);
      expect(
        FeedbackNoteDocumentCard.isStudyNotePdf(signedNoteHttpsUrl),
        isTrue,
      );

      expect(StudyNoteMediaHelper.isStudyNotePdf(photoPath), isFalse);
      expect(
        StudyNoteMediaHelper.isStudyNotePdf('usr-1/task-1/video.mp4'),
        isFalse,
      );
      expect(
        StudyNoteMediaHelper.isStudyNotePdf('usr-1/task-1/audio.m4a'),
        isFalse,
      );
    });

    test(
      'Extracts noteId and ownerUserId accurately across all URL shapes',
      () {
        expect(
          StudyNoteMediaHelper.extractNoteId(canonicalNotePath),
          'note-abc-1',
        );
        expect(
          StudyNoteMediaHelper.extractNoteId(signedNoteHttpsUrl),
          'note-abc-1',
        );
        expect(
          StudyNoteMediaHelper.extractNoteId(windowsCachePath),
          'note-abc-1',
        );

        expect(
          StudyNoteMediaHelper.extractOwnerUserId(canonicalNotePath),
          'usr-123',
        );
        expect(
          StudyNoteMediaHelper.extractOwnerUserId(signedNoteHttpsUrl),
          'usr-123',
        );
        expect(
          StudyNoteMediaHelper.extractOwnerUserId(windowsCachePath),
          isNull,
        );
      },
    );

    test(
      'Forces MediaBucket.notesMedia even when fallback bucket belongs to other modules',
      () {
        for (final fallback in [
          MediaBucket.dailyTaskMedia,
          MediaBucket.weeklyTaskMedia,
          MediaBucket.longGoalsMedia,
          MediaBucket.bucketMedia,
          MediaBucket.diaryMedia,
        ]) {
          expect(
            StudyNoteMediaHelper.resolveEffectiveBucket(
              canonicalNotePath,
              fallback,
            ),
            MediaBucket.notesMedia,
          );
          expect(
            StudyNoteMediaHelper.resolveEffectiveBucket(
              signedNoteHttpsUrl,
              fallback,
            ),
            MediaBucket.notesMedia,
          );
          expect(
            StudyNoteMediaHelper.resolveEffectiveBucket(photoPath, fallback),
            fallback,
          );
        }
      },
    );

    test(
      'EnhancedMediaFile detects document type and enables full screen preview',
      () {
        final doc = EnhancedMediaFile.fromUrl(
          id: 'n1',
          url: signedNoteHttpsUrl,
        );
        expect(doc.type, MediaFileType.document);
        expect(doc.supportsFullScreen, isTrue);
      },
    );

    test(
      'StudyNotePdfService generates valid themed PDF bytes in both Dark and Light AppTheme without throwing',
      () async {
        final sample = NoteModel(
          id: 'note-theme-1',
          userId: 'usr-123',
          title: 'Dark & Light Theme PDF Verification',
          content: 'Core summary line • Bullet point one',
          chapterTitle: 'Module 1',
          topicTitle: 'Theming',
          noteType: 'academic',
          checklist: const [
            NoteChecklistItem(
              id: '1',
              text: 'Completed check',
              isCompleted: true,
            ),
            NoteChecklistItem(
              id: '2',
              text: 'Pending check',
              isCompleted: false,
            ),
          ],
          academicMeta: const {
            'paper_tone': 'dark',
            'cornell_cues_text': 'Cue line',
            'cornell_summary': 'Summary line',
          },
          createdAt: DateTime(2026, 11, 24),
          updatedAt: DateTime(2026, 11, 24),
        );

        final darkPdf = await StudyNotePdfService.generateNotePdf(
          note: sample,
          isDarkTheme: true,
        );
        final lightPdf = await StudyNotePdfService.generateNotePdf(
          note: sample,
          isDarkTheme: false,
        );

        expect(darkPdf.length, greaterThan(400));
        expect(lightPdf.length, greaterThan(400));
        expect(
          utf8.decode(darkPdf.take(5).toList(), allowMalformed: true),
          '%PDF-',
        );
        expect(
          utf8.decode(lightPdf.take(5).toList(), allowMalformed: true),
          '%PDF-',
        );
        expect(darkPdf, isNot(equals(lightPdf)));
      },
    );
  });

  group('FeedbackMediaExtractor across ALL 5 Modules', () {
    test(
      '1. DayTaskModel classifies attached Study Note PDF as document (not image)',
      () {
        final now = DateTime(2026, 11, 24, 18, 0);
        final task = dt.DayTaskModel.fromJson({
          'task_id': 'dt-1',
          'user_id': 'usr-123',
          'category_id': 'cat-1',
          'about_task': {
            'task_name': 'Study Python Basics',
            'day_task_url': canonicalNotePath,
          },
          'indicators': {'status': 'completed', 'priority': 'high'},
          'timeline': {
            'task_date': '2026-11-24',
            'starting_time': now
                .subtract(const Duration(hours: 2))
                .toIso8601String(),
            'ending_time': now.toIso8601String(),
            'overdue': false,
          },
          'feedback': {
            'comments': {
              'items': [
                {
                  'feedback_number': '1',
                  'text': 'Attached class notes and workbench photo',
                  'media_urls': [canonicalNotePath, photoPath],
                  'timestamp': now.toIso8601String(),
                },
              ],
            },
          },
          'created_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        });

        final extracted = FeedbackMediaExtractor.extractFromDayTask(task);
        expect(extracted.length, 2);
        final noteItem = extracted.firstWhere(
          (e) => e.url == canonicalNotePath,
        );
        final imgItem = extracted.firstWhere((e) => e.url == photoPath);
        expect(noteItem.isDocument, isTrue);
        expect(noteItem.isVideo, isFalse);
        expect(noteItem.isImage, isFalse);
        expect(noteItem.sourceType, 'daily_task');
        expect(imgItem.isImage, isTrue);
      },
    );

    test(
      '2. WeekTaskModel classifies Study Note PDF cleanly alongside photos',
      () {
        final task = wt.WeekTaskModel(
          id: 'wt-1',
          userId: 'usr-123',
          aboutTask: const wt.AboutTask(taskName: 'Weekly Sprint'),
          feedback: wt.Feedback(
            dailyProgressList: wt.DailyProgressList(
              dailyFeedbacks: [
                wt.DailyFeedback(
                  dayId: 'day_2026_11_24',
                  dayOfWeek: 'Tuesday',
                  scheduledDate: '2026-11-24',
                  content: const wt.FeedbackContent(
                    feedbackText: 'Done',
                    mediaUrls: [
                      wt.MediaUrl(type: 'document', url: canonicalNotePath),
                      wt.MediaUrl(type: 'image', url: photoPath),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

        final extracted = FeedbackMediaExtractor.extractFromWeekTask(task);
        expect(extracted.length, 2);
        expect(extracted.where((e) => e.isDocument).length, 1);
        expect(extracted.where((e) => e.isImage).length, 1);
        expect(extracted.where((e) => e.isVideo).length, 0);
      },
    );

    test(
      '3. LongGoalModel classifies Study Note PDF cleanly even when m.type is unknown or pdf',
      () {
        final goal = lg.LongGoalModel(
          id: 'lg-1',
          userId: 'usr-123',
          title: 'data science',
          feedback: lg.Feedback(
            weeklyLogs: [
              lg.WeeklyLog(
                weekId: 'week_1',
                weekNumber: 1,
                dailyFeedbacks: [
                  lg.DailyFeedbackEntry(
                    dayId: 'day_2026_11_24',
                    dayOfWeek: 'Tuesday',
                    scheduledDate: '2026-11-24',
                    content: const lg.FeedbackContent(
                      feedbackText: '24nov feedback',
                      mediaUrls: [
                        lg.MediaUrl(type: 'document', url: canonicalNotePath),
                        lg.MediaUrl(type: 'image', url: photoPath),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

        final extracted = FeedbackMediaExtractor.extractFromLongGoal(goal);
        expect(extracted.length, 2);
        expect(
          extracted.where((e) => e.isDocument).single.url,
          canonicalNotePath,
        );
        expect(extracted.where((e) => e.isImage).single.url, photoPath);
      },
    );

    test('4. BucketModel classifies Study Note PDF as document', () {
      final now = DateTime(2026, 11, 24);
      final bucket = bm.BucketModel(
        id: 'bk-1',
        userId: 'usr-123',
        title: 'Data Engineering Roadmap',
        details: const bm.BucketDetails(
          description: 'Spark & lakehouse study',
          motivation: 'Master data systems',
          outCome: 'Completed Spark notes',
        ),
        timeline: bm.BucketTimeline(addedDate: now),
        metadata: const bm.BucketMetadata(
          priority: 'high',
          status: 'in_progress',
        ),
        checklist: [
          bm.ChecklistItem(
            id: 'chk-1',
            task: 'Read Spark Internals',
            feedbacks: [
              bm.ChecklistFeedback(
                id: 'fb-1',
                timestamp: now,
                content: const bm.ChecklistFeedbackContent(
                  feedbackText: 'Annotated Spark notes',
                  mediaUrls: [
                    bm.ChecklistFeedbackMedia(
                      type: 'document',
                      url: canonicalNotePath,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );

      final extracted = FeedbackMediaExtractor.extractFromBucket(bucket);
      expect(extracted.length, 1);
      expect(extracted.first.isDocument, isTrue);
      expect(extracted.first.isImage, isFalse);
      expect(extracted.first.sourceType, 'bucket');
    });

    test(
      '5. DiaryEntryModel classifies Study Note PDF as document across model & extractor',
      () {
        final now = DateTime(2026, 11, 24);
        final entry = dm.DiaryEntryModel(
          id: 'diary-1',
          userId: 'usr-123',
          entryDate: now,
          title: 'Data Science Notes Reflection',
          attachments: [
            dm.DiaryAttachment(type: 'document', url: canonicalNotePath),
            dm.DiaryAttachment(type: 'image', url: 'usr-123/diary-1/pic.jpg'),
          ],
          createdAt: now,
          updatedAt: now,
        );

        final mediaFiles = entry.attachments!
            .asMap()
            .entries
            .map((e) => e.value.toMediaFile(e.key, entry.id))
            .toList();
        expect(mediaFiles[0].type, MediaFileType.document);
        expect(mediaFiles[1].type, MediaFileType.image);

        final extracted = FeedbackMediaExtractor.extractFromDiaryEntry(entry);
        expect(extracted.length, 2);
        expect(extracted[0].isDocument, isTrue);
        expect(extracted[0].sourceType, 'diary');
        expect(extracted[1].isImage, isTrue);
      },
    );
  });

  group('Widget & Read-Only Viewer Rendering Tests', () {
    late Directory tempDir;
    late File localImgFile;
    late File localPdfFile;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('study_note_ui_test_');
      localImgFile = File('${tempDir.path}${Platform.pathSeparator}photo.png');
      await localImgFile.writeAsBytes(_kOneByOnePng);

      final notesCacheDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}notes-media',
      );
      await notesCacheDir.create(recursive: true);
      localPdfFile = File(
        '${notesCacheDir.path}${Platform.pathSeparator}note-abc-1.pdf',
      );
      await localPdfFile.writeAsBytes(utf8.encode('%PDF-1.4\n%ReadOnly\n'));
    });

    tearDownAll(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    testWidgets(
      'FeedbackNoteDocumentCard renders READ ONLY badge without edit controls at 320px @ 1.6x',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;

        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 568),
                  textScaler: TextScaler.linear(1.6),
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: FeedbackNoteDocumentCard(
                      documentUrl: localPdfFile.path,
                      isReadOnly: true,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 5));

          expect(find.text('A4 STUDY NOTE'), findsOneWidget);
          expect(find.text('READ ONLY'), findsOneWidget);
          expect(find.text('View Note (Read-Only)'), findsOneWidget);
          expect(find.text('Open in StudyBook'), findsNothing);
          expect(find.byIcon(Icons.close_rounded), findsNothing);
        } finally {
          FlutterError.onError = prevOnError;
          await tester.binding.setSurfaceSize(null);
        }

        expect(errors, isEmpty);
      },
    );

    testWidgets(
      'StudyNoteReadOnlyViewerScreen displays READ ONLY badge & full structured note reader without edit actions',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;

        final note = NoteModel(
          id: 'note-abc-1',
          userId: 'usr-123',
          title: 'Python Variables & Loops Summary',
          content:
              'Lists, dicts, comprehensions, and control flow best practices.',
          chapterTitle: 'Module 2: Core Python',
          topicTitle: 'Control Flow',
          noteType: 'academic',
          tags: const ['python', 'week1'],
          checklist: const [
            NoteChecklistItem(
              id: 'c1',
              text: 'Practice list comprehensions',
              isCompleted: true,
            ),
          ],
          academicMeta: const {
            'cornell_cues_text': 'When to prefer comprehensions over loops?',
            'cornell_summary': 'Use comprehensions for concise transforms.',
          },
          createdAt: DateTime(2026, 11, 24),
          updatedAt: DateTime(2026, 11, 24),
        );

        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.getLightTheme(),
              home: StudyNoteReadOnlyViewerScreen(
                // Use non-existing local path so screen drops cleanly into Reader mode in headless test
                documentUrl: 'usr-123/note-abc-1/notes-media/nonexistent.pdf',
                initialNote: note,
                attachedDate: DateTime(2026, 11, 24),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(seconds: 1));

          expect(find.text('READ ONLY'), findsOneWidget);
          expect(find.text('Python Variables & Loops Summary'), findsWidgets);
          expect(find.text('Loading read-only Study Note...'), findsNothing);

          final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
          expect(
            scaffold.backgroundColor,
            AppTheme.getLightTheme().scaffoldBackgroundColor,
          );

          expect(find.text('Reader'), findsOneWidget);
          await tester.tap(find.text('Reader'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.text('Notes Content'), findsOneWidget);
          expect(
            find.text(
              'Lists, dicts, comprehensions, and control flow best practices.',
            ),
            findsOneWidget,
          );
          expect(find.text('Cornell Cues & Key Questions'), findsOneWidget);
          expect(find.text('Summary & Takeaways'), findsOneWidget);
          expect(find.text('Checklist (1/1)'), findsOneWidget);
          expect(find.text('Save'), findsNothing);
          expect(find.byIcon(Icons.edit), findsNothing);
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(errors, isEmpty);
      },
    );

    testWidgets(
      'StudyNoteReadOnlyViewerScreen strictly follows AppTheme.getDarkTheme colors and chrome',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;
        final darkTheme = AppTheme.getDarkTheme();

        final note = NoteModel(
          id: 'note-dark-theme-check',
          userId: 'usr-123',
          title: 'Dark Theme Canvas Note',
          content: 'Verify Scaffold & AppBar use AppTheme dark surface colors.',
          noteType: 'canvas',
          academicMeta: const {'paper_tone': 'dark', 'app_theme': 'dark'},
          createdAt: DateTime(2026, 11, 24),
          updatedAt: DateTime(2026, 11, 24),
        );

        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: darkTheme,
              home: StudyNoteReadOnlyViewerScreen(
                documentUrl:
                    'usr-123/note-dark-theme-check/notes-media/nonexistent.pdf',
                initialNote: note,
                attachedDate: DateTime(2026, 11, 24),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          await tester.pump(const Duration(milliseconds: 200));

          final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
          final appBar = tester.widget<AppBar>(find.byType(AppBar).last);
          expect(scaffold.backgroundColor, darkTheme.scaffoldBackgroundColor);
          expect(appBar.backgroundColor, darkTheme.appBarTheme.backgroundColor);
          expect(find.text('READ ONLY'), findsOneWidget);
          expect(find.text('Loading read-only Study Note...'), findsNothing);
          expect(find.text('Reader'), findsOneWidget);
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(errors, isEmpty);
      },
    );

    testWidgets(
      'ItemMediaGallerySheet renders Study Note tile cleanly & counts Study Note separately from Photos without Invalid image data error',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;

        final goal = lg.LongGoalModel(
          id: 'lg-ui-1',
          userId: 'usr-123',
          title: 'data science',
          indicators: const lg.Indicators(
            status: 'in_progress',
            priority: 'urgent',
          ),
          feedback: lg.Feedback(
            weeklyLogs: [
              lg.WeeklyLog(
                weekId: 'week_1',
                weekNumber: 1,
                dailyFeedbacks: [
                  lg.DailyFeedbackEntry(
                    dayId: 'day_2026_11_24',
                    dayOfWeek: 'Tuesday',
                    scheduledDate: '2026-11-24',
                    content: lg.FeedbackContent(
                      feedbackText: '24nov feedback',
                      mediaUrls: [
                        lg.MediaUrl(type: 'document', url: localPdfFile.path),
                        lg.MediaUrl(type: 'image', url: localImgFile.path),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: Builder(
                builder: (ctx) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () =>
                          ItemMediaGallerySheet.show(ctx, longGoal: goal),
                      child: const Text('Open Gallery'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Open Gallery'));
          await tester.pumpAndSettle();

          expect(
            find.text('1 Photo, 1 Study Note • Sorted by date'),
            findsOneWidget,
          );
          expect(find.text('STUDY NOTE'), findsOneWidget);

          // Tapping the Study Note tile opens StudyNoteReadOnlyViewerScreen directly (no Invalid image data)
          await tester.tap(find.text('STUDY NOTE'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text('READ ONLY'), findsOneWidget);
        } finally {
          FlutterError.onError = prevOnError;
          await tester.binding.setSurfaceSize(null);
        }

        expect(
          errors.where(
            (e) => e.exceptionAsString().contains('Invalid image data'),
          ),
          isEmpty,
        );
        expect(errors, isEmpty);
      },
    );

    testWidgets(
      'EnhancedMediaDisplay renders Study Note PDF as READ-ONLY NOTE tile and opens StudyNoteReadOnlyViewerScreen on tap',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;

        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 240,
                    height: 160,
                    child: EnhancedMediaDisplay(
                      mediaFiles: [
                        EnhancedMediaFile(
                          id: 'em-doc-1',
                          url: localPdfFile.path,
                          type: MediaFileType.document,
                          fileName: 'note-abc-1.pdf',
                          isLocal: true,
                        ),
                      ],
                      config: const MediaDisplayConfig(
                        layoutMode: MediaLayoutMode.single,
                        mediaBucket: MediaBucket.diaryMedia,
                        allowDelete: false,
                        allowFullScreen: true,
                        enableAnimations: false,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.pump();
          expect(find.text('READ-ONLY NOTE'), findsOneWidget);

          await tester.tap(find.text('READ-ONLY NOTE'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.text('READ ONLY'), findsOneWidget);
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          errors.where(
            (e) => e.exceptionAsString().contains('Invalid image data'),
          ),
          isEmpty,
        );
        expect(errors, isEmpty);
      },
    );

    testWidgets(
      'FullScreenMediaViewer displays Study Note PDF as READ ONLY document card instead of crashing with Invalid image data',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;

        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: FullScreenMediaViewer(
                mediaFiles: [
                  EnhancedMediaFile(
                    id: 'doc-1',
                    url: localPdfFile.path,
                    // Even if a legacy caller passed MediaFileType.image on a .pdf, guard still prevents Image decode crash
                    type: MediaFileType.image,
                    fileName: 'note-abc-1.pdf',
                    isLocal: true,
                    uploadedAt: DateTime(2026, 11, 24),
                  ),
                  EnhancedMediaFile(
                    id: 'img-1',
                    url: localImgFile.path,
                    type: MediaFileType.image,
                    fileName: 'photo.png',
                    isLocal: true,
                    uploadedAt: DateTime(2026, 11, 22),
                  ),
                ],
                initialIndex: 0,
                config: const MediaDisplayConfig(
                  mediaBucket: MediaBucket.longGoalsMedia,
                  allowDelete: false,
                  allowFullScreen: true,
                ),
              ),
            ),
          );

          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          expect(find.text('STUDY NOTE • READ ONLY'), findsOneWidget);
          expect(
            find.text('Open Full A4 Note & PDF (Read-Only)'),
            findsOneWidget,
          );
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(
          errors.where(
            (e) => e.exceptionAsString().contains('Invalid image data'),
          ),
          isEmpty,
        );
        expect(errors, isEmpty);
      },
    );

    testWidgets(
      'FeedbackSection renders attached Study Note in read-only mode on expanded card without overflow at 320px @ 1.6x',
      (tester) async {
        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = errors.add;
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;

        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 568),
                  textScaler: TextScaler.linear(1.6),
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: FeedbackSection(
                      accent: Colors.orange,
                      isOwner: true,
                      mediaBucket: MediaBucket.longGoalsMedia,
                      entries: [
                        FeedbackEntryViewData(
                          date: DateTime(2026, 11, 24),
                          feedbackNumber: 'day_2026_11_24',
                          dayOfWeek: 'Tuesday',
                          dailyTask: 'Learn Python variables and types.',
                          feedbackText: 'Completed with Study Note.',
                          feedbackCount: 1,
                          status: 'completed',
                          media: [
                            FeedbackMediaViewData(
                              type: 'document',
                              url: localPdfFile.path,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          // Tap chevron/card to expand FeedbackSection entry and reveal FeedbackNoteDocumentCard
          await tester.ensureVisible(find.text('Nov 24, 2026'));
          await tester.pump();
          await tester.tap(find.text('Nov 24, 2026'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(seconds: 1));

          expect(find.text('A4 STUDY NOTE'), findsOneWidget);
          expect(find.text('READ ONLY'), findsOneWidget);
          expect(find.text('View Note (Read-Only)'), findsOneWidget);
        } finally {
          FlutterError.onError = prevOnError;
          await tester.binding.setSurfaceSize(null);
        }

        expect(errors, isEmpty);
      },
    );
  });

  group('Executive A4 Study Note PDF Layout & Canvas Composition', () {
    late Directory tempDir;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('a4_pdf_layout_test_');
    });

    tearDownAll(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    int countPdfPages(Uint8List pdfBytes) {
      final raw = latin1.decode(pdfBytes);
      return RegExp(r'/Type\s*/Page(?![s\w])').allMatches(raw).length;
    }

    String extractPdfStreamText(Uint8List pdfBytes) {
      final raw = latin1.decode(pdfBytes);
      final buffer = StringBuffer();
      int searchFrom = 0;
      while (true) {
        final streamStart = raw.indexOf('stream', searchFrom);
        if (streamStart == -1) break;
        var dataStart = streamStart + 6;
        if (dataStart < raw.length && raw.codeUnitAt(dataStart) == 13) {
          dataStart++;
        }
        if (dataStart < raw.length && raw.codeUnitAt(dataStart) == 10) {
          dataStart++;
        }
        final streamEnd = raw.indexOf('endstream', dataStart);
        if (streamEnd == -1) break;
        final slice = pdfBytes.sublist(dataStart, streamEnd);
        try {
          final decoded = zlib.decode(slice);
          buffer.write(latin1.decode(decoded, allowInvalid: true));
          buffer.write('\n');
        } catch (_) {
          buffer.write(latin1.decode(slice, allowInvalid: true));
        }
        searchFrom = streamEnd + 9;
      }
      final streamText = buffer.toString();
      final tokens = RegExp(
        r'\[\(([^)]*)\)\]TJ',
      ).allMatches(streamText).map((m) => m.group(1) ?? '').join(' ');
      return '$tokens\n$streamText';
    }

    File writeSolidPng(
      String name,
      int width,
      int height, {
      int r = 36,
      int g = 99,
      int b = 235,
    }) {
      final image = img.Image(width: width, height: height);
      img.fill(image, color: img.ColorRgb8(r, g, b));
      final f = File('${tempDir.path}/$name');
      f.writeAsBytesSync(img.encodePng(image));
      return f;
    }

    test(
      'Omits self-referential documentUrl banner while keeping external textbook banner and strict A4 MediaBox',
      () async {
        const noteId = 'f95a9afc-397e-4447-80fc-5fa72ba9bc3d';
        final selfDocNote = NoteModel(
          id: noteId,
          userId: 'usr-123',
          title: 'Self Document Omission Check',
          content: 'Short study summary.',
          noteType: 'academic',
          documentUrl: 'usr-123/$noteId/notes-media/$noteId.pdf',
          createdAt: DateTime(2026, 11, 27),
          updatedAt: DateTime(2026, 11, 27),
        );
        final extDocNote = selfDocNote.copyWith(
          documentUrl: 'usr-123/ext-1/notes-media/Algorithms_Ch4_Slides.pdf',
        );

        final selfPdf = await StudyNotePdfService.generateNotePdf(
          note: selfDocNote,
          isDarkTheme: true,
        );
        final extPdf = await StudyNotePdfService.generateNotePdf(
          note: extDocNote,
          isDarkTheme: false,
        );

        expect(
          latin1.decode(selfPdf),
          contains('/MediaBox[0 0 595.27559 841.88976]'),
        );
        expect(countPdfPages(selfPdf), 1);
        final selfStreams = extractPdfStreamText(selfPdf);
        expect(selfStreams, isNot(contains('Attached Textbook')));

        final extStreams = extractPdfStreamText(extPdf);
        expect(extStreams, contains('Algorithms_Ch4_Slides.pdf'));
      },
    );

    test(
      'Renders 2 portrait placed images cleanly side-by-side on 1 A4 page even with stale canvas raster present',
      () async {
        final shot1 = writeSolidPng(
          'shot_pomo.png',
          450,
          1000,
          r: 42,
          g: 58,
          b: 92,
        );
        final shot2 = writeSolidPng(
          'shot_zen.png',
          450,
          1000,
          r: 22,
          g: 82,
          b: 96,
        );
        final staleCanvas = writeSolidPng(
          'canvas_1795800000.png',
          900,
          3500,
          r: 15,
          g: 23,
          b: 42,
        );

        final note = NoteModel(
          id: 'note-dual-portrait',
          userId: 'usr-123',
          title: 'Pomodoro & Zen Study Reference',
          content: '',
          chapterTitle: 'Introduction',
          topicTitle: 'Hello World',
          noteType: 'canvas',
          documentUrl:
              'usr-123/note-dual-portrait/notes-media/note-dual-portrait.pdf',
          mediaUrls: [staleCanvas.path],
          academicMeta: {
            'paper_template': 'ruled',
            'paper_tone': 'dark',
            'canvas_width': 400.0,
            'canvas_height': 1400.0,
            'placed_images': [
              {
                'id': 'p1',
                'path': shot1.path,
                'x': 40.0,
                'y': 300.0,
                'width': 240.0,
                'height': 520.0,
              },
              {
                'id': 'p2',
                'path': shot2.path,
                'x': 40.0,
                'y': 850.0,
                'width': 240.0,
                'height': 520.0,
              },
            ],
          },
          createdAt: DateTime(2026, 11, 27),
          updatedAt: DateTime(2026, 11, 27),
        );

        final pdfBytes = await StudyNotePdfService.generateNotePdf(
          note: note,
          subjectName: 'Data Science',
          isDarkTheme: true,
        );

        expect(
          latin1.decode(pdfBytes),
          contains('/MediaBox[0 0 595.27559 841.88976]'),
        );
        expect(countPdfPages(pdfBytes), 1);
        final text = extractPdfStreamText(pdfBytes);
        expect(text, contains('FIGURE 1'));
        expect(text, contains('FIGURE 2'));
        expect(text, isNot(contains('NOTE SHEET')));
        expect(text, isNot(contains('Attached Textbook')));
      },
    );

    test(
      'Renders vector strokes + placed images accurately across ruled, grid, dots, and cornell templates',
      () async {
        final diagram = writeSolidPng(
          'arch_diag.png',
          480,
          320,
          r: 90,
          g: 130,
          b: 190,
        );
        for (final tpl in ['ruled', 'grid', 'dots', 'cornell']) {
          final note = NoteModel(
            id: 'note-vector-$tpl',
            userId: 'usr-123',
            title: 'Vector Composite ($tpl)',
            content: '',
            noteType: 'canvas',
            academicMeta: {
              'paper_template': tpl,
              'paper_tone': tpl == 'ruled' ? 'dark' : 'ivory',
              'canvas_width': 412.0,
              'canvas_height': 1400.0,
              'placed_images': [
                {
                  'id': 'img1',
                  'path': diagram.path,
                  'x': 36.0,
                  'y': 380.0,
                  'width': 280.0,
                  'height': 186.0,
                },
              ],
              'canvas_strokes': [
                {
                  'points': [
                    [48.0, 395.0],
                    [140.0, 430.0],
                    [250.0, 470.0],
                  ],
                  'color': 0xFFF59E0B,
                  'width': 4.5,
                  'highlighter': true,
                },
                {
                  'points': [
                    [60.0, 620.0],
                    [180.0, 650.0],
                    [300.0, 625.0],
                  ],
                  'color': 0xFF38BDF8,
                  'width': 3.5,
                  'highlighter': false,
                },
              ],
            },
            createdAt: DateTime(2026, 11, 27),
            updatedAt: DateTime(2026, 11, 27),
          );

          final bytes = await StudyNotePdfService.generateNotePdf(
            note: note,
            isDarkTheme: tpl == 'ruled',
          );
          expect(
            utf8.decode(bytes.take(5).toList(), allowMalformed: true),
            '%PDF-',
          );
          expect(
            latin1.decode(bytes),
            contains('/MediaBox[0 0 595.27559 841.88976]'),
          );
          expect(countPdfPages(bytes), 1);
        }
      },
    );

    test(
      'Legacy raster canvas trims leading/trailing empty lined paper to fit 1 clean A4 page',
      () async {
        // Simulate 800x2000 dark ruled PNG with empty rows on y=0..650 and real content on y=680..1120
        final raster = img.Image(width: 800, height: 2000);
        img.fill(raster, color: img.ColorRgb8(15, 23, 42));
        // Draw horizontal 1px rulings every 64px across entire height
        for (int y = 64; y < 2000; y += 64) {
          img.drawLine(
            raster,
            x1: 0,
            y1: y,
            x2: 799,
            y2: y,
            color: img.ColorRgb8(40, 51, 72),
          );
        }
        // Vertical 1px red margin line
        img.drawLine(
          raster,
          x1: 96,
          y1: 0,
          x2: 96,
          y2: 1999,
          color: img.ColorRgb8(102, 36, 44),
        );
        // Actual dense diagram region lower down (y = 680..1120)
        img.fillRect(
          raster,
          x1: 140,
          y1: 680,
          x2: 640,
          y2: 1120,
          color: img.ColorRgb8(96, 165, 250),
        );

        final rasterFile = File('${tempDir.path}/canvas_legacy_trimmed.png');
        rasterFile.writeAsBytesSync(img.encodePng(raster));

        final note = NoteModel(
          id: 'note-legacy-trim',
          userId: 'usr-123',
          title: 'Legacy Top Blank Trim',
          content: '',
          noteType: 'canvas',
          mediaUrls: [rasterFile.path],
          academicMeta: const {'paper_template': 'ruled', 'paper_tone': 'dark'},
          createdAt: DateTime(2026, 11, 27),
          updatedAt: DateTime(2026, 11, 27),
        );

        final bytes = await StudyNotePdfService.generateNotePdf(
          note: note,
          isDarkTheme: true,
        );

        expect(
          latin1.decode(bytes),
          contains('/MediaBox[0 0 595.27559 841.88976]'),
        );
        expect(countPdfPages(bytes), 1);
        expect(extractPdfStreamText(bytes), isNot(contains('NOTE SHEET 1')));
      },
    );
  });
}
