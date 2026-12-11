import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:time_chart/media_utility/color_filters.dart';
import 'package:time_chart/media_utility/drawing_painter.dart';
import 'package:time_chart/media_utility/image_rotation_fixer.dart';
import 'package:time_chart/media_utility/media_asset_model.dart';
import 'package:time_chart/media_utility/media_picker.dart';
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
      'ColorFilters returns top 10 Snapchat emoji filters with valid 20-element matrices and multiplies deterministically',
      () {
        final filters = ColorFilters.getAllFilters();
        expect(filters.length, 10);
        for (final f in filters) {
          expect((f['emoji'] as String?)?.isNotEmpty, isTrue);
        }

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

  group('Media Pipeline Speed & Fast EXIF Orientation Tests', () {
    Uint8List buildJpegWithExifOrientation(int orientation) {
      final raw = img.Image(width: 24, height: 12);
      final baseJpg = Uint8List.fromList(img.encodeJpg(raw, quality: 80));

      // Minimal TIFF APP1 segment with Orientation tag (0x0112) in little-endian ('II')
      final tiff = ByteData(26);
      tiff.setUint8(0, 0x49); // I
      tiff.setUint8(1, 0x49); // I
      tiff.setUint16(2, 0x002A, Endian.little);
      tiff.setUint32(4, 8, Endian.little); // IFD0 offset
      tiff.setUint16(8, 1, Endian.little); // 1 tag entry
      tiff.setUint16(10, 0x0112, Endian.little); // Orientation
      tiff.setUint16(12, 3, Endian.little); // SHORT
      tiff.setUint32(14, 1, Endian.little); // count = 1
      tiff.setUint16(18, orientation, Endian.little); // value

      const exifHeader = [0x45, 0x78, 0x69, 0x66, 0x00, 0x00]; // Exif\0\0
      final segLen = 2 + exifHeader.length + tiff.lengthInBytes;
      final out = BytesBuilder(copy: false);
      out.add(baseJpg.sublist(0, 2)); // FF D8
      out.add([0xFF, 0xE1, (segLen >> 8) & 0xFF, segLen & 0xFF]);
      out.add(exifHeader);
      out.add(tiff.buffer.asUint8List());
      out.add(baseJpg.sublist(2));
      return out.toBytes();
    }

    test(
      'ImageRotationFixer parses EXIF orientation from header bytes and fast-skips upright JPEGs',
      () async {
        final uprightJpg = buildJpegWithExifOrientation(1);
        final rotatedJpg = buildJpegWithExifOrientation(6);
        final rotated270Jpg = buildJpegWithExifOrientation(8);

        expect(
          ImageRotationFixer.readJpegExifOrientationFromBytes(uprightJpg),
          1,
        );
        expect(
          ImageRotationFixer.readJpegExifOrientationFromBytes(rotatedJpg),
          6,
        );
        expect(
          ImageRotationFixer.readJpegExifOrientationFromBytes(rotated270Jpg),
          8,
        );

        final tmp = Directory.systemTemp.createTempSync('media_fast_exif_');
        addTearDown(() => tmp.deleteSync(recursive: true));

        final uprightFile = File('${tmp.path}/upright.jpg')
          ..writeAsBytesSync(uprightJpg);
        final rotatedFile = File('${tmp.path}/rotated.jpg')
          ..writeAsBytesSync(rotatedJpg);

        expect(await ImageRotationFixer.needsRotationFix(uprightFile), isFalse);
        expect(await ImageRotationFixer.needsRotationFix(rotatedFile), isTrue);

        final skipped = await ImageRotationFixer.fixRotation(uprightFile);
        expect(skipped.path, uprightFile.path);
        expect(
          await ImageRotationFixer.fixRotationFromBytes(uprightJpg),
          isNull,
        );

        final fixedBytes = await ImageRotationFixer.fixRotationFromBytes(
          rotatedJpg,
        );
        expect(fixedBytes, isNotNull);
        expect(
          ImageRotationFixer.readJpegExifOrientationFromBytes(fixedBytes!),
          1,
        );
        final decoded = img.decodeImage(fixedBytes);
        expect(decoded, isNotNull);
        expect(decoded!.width, 12);
        expect(decoded.height, 24);
      },
    );

    test(
      'EnhancedMediaCompressor.shouldCompress skips compact images and videos <= 45 MB instantly',
      () async {
        final tmp = Directory.systemTemp.createTempSync('media_compress_skip_');
        addTearDown(() => tmp.deleteSync(recursive: true));

        final smallImg = File('${tmp.path}/photo.jpg')
          ..writeAsBytesSync(List<int>.filled(400 * 1024, 1));
        final largeImg = File('${tmp.path}/large_photo.jpg')
          ..writeAsBytesSync(List<int>.filled(2 * 1024 * 1024, 1));
        final clip25Mb = File('${tmp.path}/clip.mp4')
          ..writeAsBytesSync(List<int>.filled(1024, 2)); // < 45MB fast check

        expect(
          await EnhancedMediaCompressor.shouldCompress(smallImg, 'image'),
          isFalse,
        );
        expect(
          await EnhancedMediaCompressor.shouldCompress(largeImg, 'image'),
          isTrue,
        );
        expect(
          await EnhancedMediaCompressor.shouldCompress(clip25Mb, 'video'),
          isFalse,
        );
      },
    );
  });
}
