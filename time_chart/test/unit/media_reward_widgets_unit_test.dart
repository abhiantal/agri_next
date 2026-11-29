import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/media_utility/color_filters.dart';
import 'package:time_chart/media_utility/drawing_painter.dart';
import 'package:time_chart/media_utility/media_asset_model.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/widgets/error_handler.dart';

class _FakeDayMetrics {
  final dynamic pointsEarned;
  final dynamic progress;
  final dynamic rating;
  const _FakeDayMetrics({this.pointsEarned, this.progress, this.rating});
}

class _FakeWeekDay {
  final _FakeDayMetrics metrics;
  final dynamic isComplete;
  final dynamic feedbacks;
  const _FakeWeekDay({required this.metrics, this.isComplete, this.feedbacks});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (MethodCall methodCall) async => ['wifi'],
      );

  group('RewardManager Hardening & Edge Cases', () {
    setUp(() {
      RewardManager.clearCache();
    });

    test(
      'RewardPackage.fromJson safely handles malformed calculatedAt without throwing',
      () {
        final pkg = RewardPackage.fromJson({
          'earned': true,
          'tier': 'blaze',
          'points': 40,
          'source': 'dayTask',
          'calculatedAt': 'not-a-valid-iso-timestamp',
        });

        expect(pkg.earned, isTrue);
        expect(pkg.tier, RewardTier.blaze);
        expect(pkg.points, 40);
        expect(pkg.calculatedAt.isUtc, isTrue);
      },
    );

    test('forDashboardSummary grants rankBonus only when globalRank > 0', () {
      RewardPackage evalRank(int rank) => RewardManager.forDashboardSummary(
        globalRank: rank,
        pointsToday: 0,
        totalPoints: 500,
        totalRewards: 5,
        averageRating: 4.0,
        currentStreak: 10,
        longestStreak: 10,
        averageProgress: 60,
        pointsThisWeek: 0,
        bestTierAchieved: 'blaze',
        completionRateAll: 75,
        completionRateWeek: 65,
        completionRateToday: 70,
        dailyTasksPoints: 40,
        weeklyTasksPoints: 40,
        longGoalsPoints: 40,
        bucketListPoints: 0,
      );

      final unrankedZero = evalRank(0);
      final unrankedNeg = evalRank(-5);
      final rankOne = evalRank(1);
      final rankHundred = evalRank(100);

      expect(unrankedZero.tierLevel, rankHundred.tierLevel);
      expect(unrankedNeg.tierLevel, rankHundred.tierLevel);
      expect(rankOne.tierLevel, greaterThan(unrankedZero.tierLevel));
    });

    test(
      'forWeekTaskSummary handles empty progress and nullable/double dynamic day fields',
      () {
        final empty = RewardManager.forWeekTaskSummary(
          dailyProgress: const [],
          totalScheduledDays: 7,
          taskStack: 1,
          isOverdue: false,
        );
        expect(empty.earned, isFalse);

        final pkg = RewardManager.forWeekTaskSummary(
          dailyProgress: const [
            _FakeWeekDay(
              metrics: _FakeDayMetrics(
                pointsEarned: 35.0,
                progress: 90.0,
                rating: 5,
              ),
              isComplete: true,
              feedbacks: ['f1', 'f2'],
            ),
            _FakeWeekDay(
              metrics: _FakeDayMetrics(),
              isComplete: null,
              feedbacks: null,
            ),
          ],
          totalScheduledDays: 7,
          taskStack: 2,
          isOverdue: false,
        );

        expect(pkg.earned, isTrue);
        expect(pkg.source, RewardSource.weekTask);
      },
    );
  });

  group('MediaAssetModel, ColorFilters & DrawingPainter Unit Tests', () {
    test(
      'EnhancedMediaFile handles empty pathSegments, cross-platform paths, and URL detection',
      () {
        final rootUrl = EnhancedMediaFile.fromUrl(
          id: 'id-1',
          url: 'https://example.com/',
        );
        expect(rootUrl.fileName, 'media_file');
        expect(rootUrl.type, MediaFileType.image);

        final videoUrl = EnhancedMediaFile.fromUrl(
          id: 'id-2',
          url: 'https://cdn.example.com/clips/intro.mp4?token=abc',
        );
        expect(videoUrl.fileName, 'intro.mp4');
        expect(videoUrl.type, MediaFileType.video);

        final localFile = EnhancedMediaFile.fromFile(
          file: File(r'C:\Users\demo\folder\voice_note.m4a'),
        );
        expect(localFile.fileName, 'voice_note.m4a');
        expect(localFile.type, MediaFileType.audio);
        expect(localFile.isLocal, isTrue);

        final batch = convertUrlsToEnhancedMedia([
          'user-1/task-1/daily-task-media/a.jpg',
          'user-1/note-1/notes-media/doc.pdf',
        ]);
        expect(batch.length, 2);
        expect(batch[0].type, MediaFileType.image);
        expect(batch[1].type, MediaFileType.document);
      },
    );

    test(
      'ColorFilters returns valid 20-element matrices and multiplies matrices deterministically',
      () {
        final filters = ColorFilters.getAllFilters();
        expect(filters.length, greaterThanOrEqualTo(5));

        final b = ColorFilters.brightnessAdjust(0.2);
        final c = ColorFilters.contrastAdjust(0.15);
        final s = ColorFilters.saturationAdjust(-0.3);
        expect(b.length, 20);
        expect(c.length, 20);
        expect(s.length, 20);

        final combined = ColorFilters.multiplyMatrices(b, c);
        expect(combined.length, 20);
        expect(combined.every((v) => v.isFinite), isTrue);
      },
    );

    test(
      'DrawingOverlayController manages strokes and MediaDrawingPainter.shouldRepaint diffs accurately',
      () {
        final controller = DrawingOverlayController();
        var notifications = 0;
        controller.addListener(() => notifications++);

        controller.startStroke(const Offset(10, 10));
        controller.addPoint(const Offset(25, 30));
        controller.endStroke();

        expect(controller.strokes.length, 1);
        expect(controller.canUndo, isTrue);
        expect(notifications, 3);

        final p1 = MediaDrawingPainter(
          strokes: List<DrawStroke>.from(controller.strokes),
          currentStroke: const <Offset>[],
          currentColor: Colors.red,
          strokeWidth: 3.0,
        );
        final pSame = MediaDrawingPainter(
          strokes: List<DrawStroke>.from(controller.strokes),
          currentStroke: const <Offset>[],
          currentColor: Colors.red,
          strokeWidth: 3.0,
        );
        expect(p1.shouldRepaint(pSame), isFalse);

        final pColorChanged = MediaDrawingPainter(
          strokes: List<DrawStroke>.from(controller.strokes),
          currentStroke: const <Offset>[],
          currentColor: Colors.blue,
          strokeWidth: 3.0,
        );
        expect(p1.shouldRepaint(pColorChanged), isTrue);

        controller.undo();
        expect(controller.isEmpty, isTrue);

        controller.dispose();
        // Should remain safe after dispose without throwing
        controller.setColor(Colors.green);
        expect(notifications, 4);
      },
    );
  });

  group('UniversalMediaService & ErrorHandler Unit Tests', () {
    test(
      'UniversalMediaService enforces canonical RLS storage paths and bucket limits',
      () {
        final service = UniversalMediaService();
        const uid = '11111111-1111-4111-8111-111111111111';

        expect(
          service.getCanonicalStoragePath(
            userId: uid,
            bucket: MediaBucket.notesMedia,
            customPath: 'note-42',
            uniqueName: 'abc.pdf',
          ),
          '$uid/note-42/notes-media/abc.pdf',
        );
        expect(
          service.getCanonicalStoragePath(
            userId: uid,
            bucket: MediaBucket.diaryMedia,
            customPath: 'diary-99',
            uniqueName: 'pic.webp',
          ),
          '$uid/diary-99/diary-media/pic.webp',
        );
        expect(MediaBucket.notesMedia.maxSizeMB, 50);

        service.primeLocalCache(
          '$uid/note-42/notes-media/abc.pdf',
          '/tmp/a.pdf',
        );

        final tmp = Directory.systemTemp.createTempSync('media_size_test_');
        addTearDown(() => tmp.deleteSync(recursive: true));
        final smallFile = File('${tmp.path}/small.txt')
          ..writeAsStringSync('hello');
        expect(
          UniversalMediaService.validateFileSize(
            smallFile,
            MediaBucket.userAvatars,
            showWarning: false,
          ),
          isTrue,
        );
      },
    );

    test(
      'ErrorHandler.formatErrorMessage maps technical errors to user-friendly strings',
      () {
        expect(
          ErrorHandler.formatErrorMessage(null, fallback: 'Custom fallback'),
          'Custom fallback',
        );
        expect(
          ErrorHandler.formatErrorMessage(
            'SocketException: Failed host lookup',
          ),
          contains('No internet connection'),
        );
        expect(
          ErrorHandler.formatErrorMessage(FormatException('bad json')),
          contains('Invalid data format'),
        );
        expect(
          ErrorHandler.formatErrorMessage('TimeoutException after 0:00:15'),
          contains('timed out'),
        );
      },
    );
  });
}
