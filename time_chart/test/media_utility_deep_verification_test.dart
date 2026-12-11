import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:time_chart/media_utility/color_filters.dart';
import 'package:time_chart/media_utility/image_rotation_fixer.dart';
import 'package:time_chart/media_utility/media_asset_model.dart';
import 'package:time_chart/media_utility/media_editor_suite_screen.dart';
import 'package:time_chart/media_utility/media_studio/widgets/studio_visual_fx_lab.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/media_utility/media_display.dart'
    hide convertUrlsToEnhancedMedia;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Mock connectivity channel so PowerSyncService can initialize safely in unit tests
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (MethodCall methodCall) async {
          return ['wifi'];
        },
      );

  group('Media Utility Deep Verification & Stored Media Paths Test', () {
    const testUserId = 'user-abc-123';
    const testUniqueHash = 'a1b2c3d4e5f6.jpg';
    final mediaService = UniversalMediaService();

    // ============================================================
    // 1. ALL 9 BUCKET SPECIFICATIONS & POLICIES AS PER PLAN
    // ============================================================
    test(
      '1. Verify all 9 MediaBucket values, size limits, and access policies',
      () {
        expect(MediaBucket.values.length, 9);

        final buckets = {
          MediaBucket.userAvatars: {
            'name': 'user-avatars',
            'sizeMB': 15,
            'isPublic': true,
          },
          MediaBucket.bucketMedia: {
            'name': 'bucket-media',
            'sizeMB': 50,
            'isPublic': false,
          },
          MediaBucket.dailyTaskMedia: {
            'name': 'daily-task-media',
            'sizeMB': 50,
            'isPublic': false,
          },
          MediaBucket.weeklyTaskMedia: {
            'name': 'weekly-task-media',
            'sizeMB': 50,
            'isPublic': false,
          },
          MediaBucket.longGoalsMedia: {
            'name': 'long-goals-media',
            'sizeMB': 50,
            'isPublic': false,
          },
          MediaBucket.socialMedia: {
            'name': 'social-media',
            'sizeMB': 100,
            'isPublic': false,
          },
          MediaBucket.chatMedia: {
            'name': 'chat-media',
            'sizeMB': 50,
            'isPublic': false,
          },
          MediaBucket.diaryMedia: {
            'name': 'diary-media',
            'sizeMB': 50,
            'isPublic': false,
          },
          MediaBucket.notesMedia: {
            'name': 'notes-media',
            'sizeMB': 50,
            'isPublic': false,
          },
        };

        for (final entry in buckets.entries) {
          final bucket = entry.key;
          final expected = entry.value;

          expect(bucket.bucketName, equals(expected['name']));
          expect(bucket.maxSizeMB, equals(expected['sizeMB']));
          expect(bucket.isPublic, equals(expected['isPublic']));
          expect(
            bucket.maxSizeBytes,
            equals((expected['sizeMB'] as int) * 1024 * 1024),
          );
          expect(bucket.displayName.isNotEmpty, isTrue);
        }
      },
    );

    // ============================================================
    // 2. STORED MEDIA CANONICAL PATH GENERATION AS PER PLAN
    // ============================================================
    group('2. Stored Media Paths Canonical Structure (Plan Verification)', () {
      test(
        '2.1 userAvatars: User Avatar -> {userId}/general/user-avatars/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.userAvatars,
            uniqueName: testUniqueHash,
          );
          expect(
            path,
            equals('$testUserId/general/user-avatars/$testUniqueHash'),
          );
        },
      );

      test(
        '2.2 userAvatars: Chat Wallpaper -> {userId}/{chatId}/chat-wallpaper/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.userAvatars,
            uniqueName: testUniqueHash,
            customPath: 'chat-999',
            overrideBucketFolder: 'chat-wallpaper',
          );
          expect(
            path,
            equals('$testUserId/chat-999/chat-wallpaper/$testUniqueHash'),
          );
        },
      );

      test(
        '2.3 userAvatars: Group Avatar -> {userId}/{groupId}/group-avatars/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.userAvatars,
            uniqueName: testUniqueHash,
            customPath: 'group-42',
            overrideBucketFolder: 'group-avatars',
          );
          expect(
            path,
            equals('$testUserId/group-42/group-avatars/$testUniqueHash'),
          );
        },
      );

      test(
        '2.4 userAvatars: Community Avatar -> {userId}/{communityId}/community-avatars/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.userAvatars,
            uniqueName: testUniqueHash,
            customPath: 'community-77',
            overrideBucketFolder: 'community-avatars',
          );
          expect(
            path,
            equals(
              '$testUserId/community-77/community-avatars/$testUniqueHash',
            ),
          );
        },
      );

      test(
        '2.5 userAvatars: Community Background -> {userId}/{communityId}/community-background/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.userAvatars,
            uniqueName: testUniqueHash,
            customPath: 'community-77',
            overrideBucketFolder: 'community-background',
          );
          expect(
            path,
            equals(
              '$testUserId/community-77/community-background/$testUniqueHash',
            ),
          );
        },
      );

      test(
        '2.6 bucketMedia: Main -> {userId}/{bucketId}/bucket-media/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.bucketMedia,
            uniqueName: testUniqueHash,
            customPath: 'bucket-101',
          );
          expect(
            path,
            equals('$testUserId/bucket-101/bucket-media/$testUniqueHash'),
          );
        },
      );

      test(
        '2.7 bucketMedia: Feedback -> {userId}/{bucketId}/feedback-1/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.bucketMedia,
            uniqueName: testUniqueHash,
            customPath: 'bucket-101/feedback-1',
          );
          expect(
            path,
            equals('$testUserId/bucket-101/feedback-1/$testUniqueHash'),
          );
        },
      );

      test(
        '2.8 dailyTaskMedia: Main -> {userId}/{taskId}/daily-task-media/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.dailyTaskMedia,
            uniqueName: testUniqueHash,
            customPath: 'task-55',
          );
          expect(
            path,
            equals('$testUserId/task-55/daily-task-media/$testUniqueHash'),
          );
        },
      );

      test(
        '2.9 dailyTaskMedia: Feedback -> {userId}/{taskId}/feedback-2/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.dailyTaskMedia,
            uniqueName: testUniqueHash,
            customPath: 'task-55/feedback-2',
          );
          expect(
            path,
            equals('$testUserId/task-55/feedback-2/$testUniqueHash'),
          );
        },
      );

      test(
        '2.10 weeklyTaskMedia: Main -> {userId}/{taskId}/weekly-task-media/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.weeklyTaskMedia,
            uniqueName: testUniqueHash,
            customPath: 'week-12',
          );
          expect(
            path,
            equals('$testUserId/week-12/weekly-task-media/$testUniqueHash'),
          );
        },
      );

      test(
        '2.11 weeklyTaskMedia: Feedback -> {userId}/{taskId}/feedback-1/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.weeklyTaskMedia,
            uniqueName: testUniqueHash,
            customPath: 'week-12/feedback-1',
          );
          expect(
            path,
            equals('$testUserId/week-12/feedback-1/$testUniqueHash'),
          );
        },
      );

      test(
        '2.12 longGoalsMedia: Main -> {userId}/{goalId}/long-goals-media/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.longGoalsMedia,
            uniqueName: testUniqueHash,
            customPath: 'goal-3',
          );
          expect(
            path,
            equals('$testUserId/goal-3/long-goals-media/$testUniqueHash'),
          );
        },
      );

      test(
        '2.13 longGoalsMedia: Feedback -> {userId}/{goalId}/feedback-3/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.longGoalsMedia,
            uniqueName: testUniqueHash,
            customPath: 'goal-3/feedback-3',
          );
          expect(path, equals('$testUserId/goal-3/feedback-3/$testUniqueHash'));
        },
      );

      test('2.14 socialMedia: Post -> {userId}/{postId}/social/{hash}.ext', () {
        final path = mediaService.getCanonicalStoragePath(
          userId: testUserId,
          bucket: MediaBucket.socialMedia,
          uniqueName: testUniqueHash,
          customPath: 'post-909',
        );
        expect(path, equals('$testUserId/post-909/social/$testUniqueHash'));
      });

      test(
        '2.15 socialMedia: Comment -> {userId}/{postId}/comment/{hash}.ext',
        () {
          final path = mediaService.getCanonicalStoragePath(
            userId: testUserId,
            bucket: MediaBucket.socialMedia,
            uniqueName: testUniqueHash,
            customPath: 'post-909/comment',
          );
          expect(path, equals('$testUserId/post-909/comment/$testUniqueHash'));
        },
      );

      test('2.16 chatMedia: -> {userId}/{chatId}/chat-media/{hash}.ext', () {
        final path = mediaService.getCanonicalStoragePath(
          userId: testUserId,
          bucket: MediaBucket.chatMedia,
          uniqueName: testUniqueHash,
          customPath: 'chat-777',
        );
        expect(path, equals('$testUserId/chat-777/chat-media/$testUniqueHash'));
      });

      test('2.17 diaryMedia: -> {userId}/{diaryId}/diary-media/{hash}.ext', () {
        final path = mediaService.getCanonicalStoragePath(
          userId: testUserId,
          bucket: MediaBucket.diaryMedia,
          uniqueName: testUniqueHash,
          customPath: 'diary-entry-1',
        );
        expect(
          path,
          equals('$testUserId/diary-entry-1/diary-media/$testUniqueHash'),
        );
      });

      test('2.18 notesMedia: -> {userId}/{noteId}/notes-media/{hash}.ext', () {
        final path = mediaService.getCanonicalStoragePath(
          userId: testUserId,
          bucket: MediaBucket.notesMedia,
          uniqueName: testUniqueHash,
          customPath: 'note-cyber-4',
        );
        expect(
          path,
          equals('$testUserId/note-cyber-4/notes-media/$testUniqueHash'),
        );
      });
    });

    // ============================================================
    // 3. MEDIA TYPE DETECTION COVERAGE
    // ============================================================
    group('3. EnhancedMediaFile.detectMediaType Deep Coverage', () {
      test(
        '3.1 Accurately detects all image formats (including HEIC & HEIF)',
        () {
          const imageExtensions = [
            'jpg',
            'jpeg',
            'png',
            'gif',
            'webp',
            'heic',
            'heif',
            'bmp',
          ];
          for (final ext in imageExtensions) {
            expect(
              EnhancedMediaFile.detectMediaType('sample_photo.$ext'),
              equals(MediaFileType.image),
              reason: 'Failed for extension .$ext',
            );
            expect(
              EnhancedMediaFile.detectMediaType(
                'sample_photo.${ext.toUpperCase()}',
              ),
              equals(MediaFileType.image),
              reason: 'Failed for uppercase .$ext',
            );
          }
        },
      );

      test(
        '3.2 Accurately detects all video formats (including 3GP, M4V, FLV)',
        () {
          const videoExtensions = [
            'mp4',
            'mov',
            'avi',
            'mkv',
            'webm',
            '3gp',
            'm4v',
            'flv',
          ];
          for (final ext in videoExtensions) {
            expect(
              EnhancedMediaFile.detectMediaType('sample_clip.$ext'),
              equals(MediaFileType.video),
              reason: 'Failed for extension .$ext',
            );
            expect(
              EnhancedMediaFile.detectMediaType(
                'sample_clip.${ext.toUpperCase()}',
              ),
              equals(MediaFileType.video),
              reason: 'Failed for uppercase .$ext',
            );
          }
        },
      );

      test('3.3 Accurately detects all audio formats (including OPUS)', () {
        const audioExtensions = [
          'mp3',
          'wav',
          'aac',
          'flac',
          'ogg',
          'm4a',
          'opus',
        ];
        for (final ext in audioExtensions) {
          expect(
            EnhancedMediaFile.detectMediaType('sample_track.$ext'),
            equals(MediaFileType.audio),
            reason: 'Failed for extension .$ext',
          );
          expect(
            EnhancedMediaFile.detectMediaType(
              'sample_track.${ext.toUpperCase()}',
            ),
            equals(MediaFileType.audio),
            reason: 'Failed for uppercase .$ext',
          );
        }
      });

      test('3.4 Accurately detects document formats', () {
        const docExtensions = ['pdf', 'doc', 'docx', 'txt'];
        for (final ext in docExtensions) {
          expect(
            EnhancedMediaFile.detectMediaType('sample_document.$ext'),
            equals(MediaFileType.document),
            reason: 'Failed for extension .$ext',
          );
        }
      });

      test('3.5 Correctly handles URLs with query strings and fragments', () {
        expect(
          EnhancedMediaFile.detectMediaType(
            'https://storage.supabase.co/v1/object/video.mp4?token=xyz123&download=1',
          ),
          equals(MediaFileType.video),
        );
        expect(
          EnhancedMediaFile.detectMediaType(
            'https://images.unsplash.com/photo-1.jpg#section2',
          ),
          equals(MediaFileType.image),
        );
        expect(
          EnhancedMediaFile.detectMediaType(
            '/storage/emulated/0/DCIM/Camera/20261024_114200.HEIC',
          ),
          equals(MediaFileType.image),
        );
        expect(
          EnhancedMediaFile.detectMediaType(
            'D:\\flutter_projects\\time_chart\\assets\\audio.mp3',
          ),
          equals(MediaFileType.audio),
        );
      });
    });

    // ============================================================
    // 4. MODEL CREATION & INTEGRITY
    // ============================================================
    group('4. EnhancedMediaFile Model Lifecycle', () {
      test('4.1 fromUrl creates valid non-local instance', () {
        final media = EnhancedMediaFile.fromUrl(
          id: 'test-id',
          url: 'https://example.com/photo.jpg',
          fileName: 'photo.jpg',
        );

        expect(media.id, equals('test-id'));
        expect(media.url, equals('https://example.com/photo.jpg'));
        expect(media.type, equals(MediaFileType.image));
        expect(media.isLocal, isFalse);
        expect(media.supportsFullScreen, isTrue);
      });

      test('4.2 convertUrlsToEnhancedMedia maps list of paths correctly', () {
        final list = convertUrlsToEnhancedMedia([
          'https://example.com/1.jpg',
          'https://example.com/2.mp4',
          'https://example.com/3.mp3',
        ]);

        expect(list.length, 3);
        expect(list[0].type, equals(MediaFileType.image));
        expect(list[1].type, equals(MediaFileType.video));
        expect(list[2].type, equals(MediaFileType.audio));
      });
    });

    // ============================================================
    // 5. MEDIA DISPLAY CONFIG & WATERMARK PARSING
    // ============================================================
    group('5. MediaDisplayConfig & Watermark Plan', () {
      test('5.1 Default values are production-ready', () {
        const config = MediaDisplayConfig();
        expect(config.layoutMode, equals(MediaLayoutMode.grid));
        expect(config.allowDelete, isFalse);
        expect(config.allowFullScreen, isTrue);
        expect(config.showDate, isTrue);
        expect(config.autoPlay, isFalse);
      });

      test('5.2 Feedback watermark pattern matches plan regex', () {
        final regex = RegExp(r'/feedback-(\d+)/');
        const sampleUrl = 'user-1/goal-3/feedback-2/hash123.jpg';
        final match = regex.firstMatch(sampleUrl);

        expect(match, isNotNull);
        expect(match!.group(1), equals('2'));
      });
    });

    // ============================================================
    // 6. COLOR FILTERS COMPLETENESS & MATRIX COMPOSITION
    // ============================================================
    group('6. ColorFilters Completeness & Composition Accuracy', () {
      test(
        '6.1 Exposes top 10 Snapchat-style presets with emojis and valid 20-element matrices',
        () {
          final filters = ColorFilters.getAllFilters();
          expect(filters.length, equals(10));

          final original = filters.first;
          expect(original['name'], equals('Original'));
          expect(original['emoji'], equals('✨'));
          expect(original['filter'], isNull);
          expect(original['matrix'], isNull);

          final seenNames = <String>{};
          for (final f in filters.skip(1)) {
            final name = f['name'] as String;
            final emoji = f['emoji'] as String?;
            final matrix = f['matrix'] as List<double>?;
            final colorFilter = f['filter'] as ColorFilter?;
            expect(
              seenNames.add(name),
              isTrue,
              reason: 'Duplicate filter: $name',
            );
            expect(emoji, isNotNull, reason: 'Missing emoji for $name');
            expect(emoji!.trim(), isNotEmpty, reason: 'Empty emoji for $name');
            expect(
              colorFilter,
              isNotNull,
              reason: 'Missing ColorFilter: $name',
            );
            expect(matrix, isNotNull, reason: 'Missing matrix: $name');
            expect(
              matrix!.length,
              equals(20),
              reason: 'Invalid matrix length: $name',
            );
            expect(
              matrix.every((v) => v.isFinite),
              isTrue,
              reason: 'Non-finite value in $name',
            );
            expect(
              ColorFilters.isIdentityMatrix(matrix),
              isFalse,
              reason: 'Filter $name should not be identity',
            );
            expect(
              ColorFilters.getFilterMatrix(name),
              equals(matrix),
              reason: 'Lookup mismatch for $name',
            );
          }

          // Legacy presets still resolve cleanly for existing media assets
          expect(ColorFilters.getFilterMatrix('Moon'), isNotNull);
          expect(ColorFilters.getFilterMatrix('Lark'), isNotNull);
          expect(ColorFilters.getFilterEmoji('Clarendon'), equals('⚡'));
        },
      );

      test(
        '6.2 Identity/no-filter normalization and aliases resolve accurately',
        () {
          expect(ColorFilters.isIdentityOrNoFilter(null), isTrue);
          expect(ColorFilters.isIdentityOrNoFilter(''), isTrue);
          expect(ColorFilters.isIdentityOrNoFilter('Original'), isTrue);
          expect(ColorFilters.isIdentityOrNoFilter('Normal'), isTrue);
          expect(ColorFilters.isIdentityOrNoFilter(' none '), isTrue);
          expect(ColorFilters.isIdentityOrNoFilter('Clarendon'), isFalse);

          final bw = ColorFilters.getFilterMatrix('Black & White');
          expect(bw, isNotNull);
          expect(ColorFilters.getFilterMatrix('B&W'), equals(bw));
          expect(ColorFilters.getFilterMatrix('bw'), equals(bw));
          expect(ColorFilters.getFilterMatrix('grayscale'), equals(bw));
          expect(ColorFilters.getFilterMatrix('mono'), equals(bw));
          expect(ColorFilters.getColorFilter('Sepia'), isNotNull);
          expect(ColorFilters.getColorFilter('Original'), isNull);
        },
      );

      test(
        '6.3 composeMatrix applies brightness -> contrast -> saturation -> filter in preview order',
        () {
          List<double> applyMatrix(List<double> m, List<double> rgba) {
            return [
              m[0] * rgba[0] +
                  m[1] * rgba[1] +
                  m[2] * rgba[2] +
                  m[3] * rgba[3] +
                  m[4],
              m[5] * rgba[0] +
                  m[6] * rgba[1] +
                  m[7] * rgba[2] +
                  m[8] * rgba[3] +
                  m[9],
              m[10] * rgba[0] +
                  m[11] * rgba[1] +
                  m[12] * rgba[2] +
                  m[13] * rgba[3] +
                  m[14],
              m[15] * rgba[0] +
                  m[16] * rgba[1] +
                  m[17] * rgba[2] +
                  m[18] * rgba[3] +
                  m[19],
            ];
          }

          const b = 0.25;
          const c = 0.30;
          const s = -0.20;
          const filterName = 'Sepia';

          final composed = ColorFilters.composeMatrix(
            filterName: filterName,
            brightness: b,
            contrast: c,
            saturation: s,
          );
          expect(composed, isNotNull);

          const sample = [120.0, 80.0, 40.0, 255.0];
          var sequential = applyMatrix(
            ColorFilters.brightnessAdjust(b),
            sample,
          );
          sequential = applyMatrix(ColorFilters.contrastAdjust(c), sequential);
          sequential = applyMatrix(
            ColorFilters.saturationAdjust(s),
            sequential,
          );
          sequential = applyMatrix(
            ColorFilters.getFilterMatrix(filterName)!,
            sequential,
          );

          final direct = applyMatrix(composed!, sample);
          for (int i = 0; i < 4; i++) {
            expect(direct[i], closeTo(sequential[i], 1e-6));
          }

          expect(ColorFilters.composeMatrix(filterName: 'Original'), isNull);
        },
      );

      test(
        '6.4 Monochrome filters have zero gray-haze overlay and Canvas overlay helper runs cleanly',
        () {
          expect(ColorFilters.getLiveOverlaySpec('Original'), isNull);
          expect(ColorFilters.getLiveOverlaySpec('Moon'), isNull);
          expect(ColorFilters.getLiveOverlaySpec('Black & White'), isNull);
          expect(ColorFilters.getLiveOverlaySpec('B&W'), isNull);
          expect(ColorFilters.getLiveOverlaySpec('Warm')?.color, isNotNull);
          expect(
            ColorFilters.getLiveOverlaySpec('Slumber')?.gradientColors,
            isNotNull,
          );

          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          ColorFilters.paintOverlayOnCanvas(
            canvas,
            const Rect.fromLTWH(0, 0, 120, 120),
            'Slumber',
          );
          ColorFilters.paintOverlayOnCanvas(
            canvas,
            const Rect.fromLTWH(0, 0, 120, 120),
            'Warm',
          );
          final picture = recorder.endRecording();
          picture.dispose();
        },
      );
    });

    // ============================================================
    // 7. FAST RAW-RGBA TO JPEG ENCODING & EDIT STATE
    // ============================================================
    group('7. Fast Raw-RGBA JPEG Encoding & MediaAssetModel Edit Tracking', () {
      test(
        '7.1 ImageRotationFixer.encodeRgbaToJpeg encodes raw RGBA directly into bounded JPEG',
        () async {
          const width = 400;
          const height = 200;
          final rgba = Uint8List(width * height * 4);
          for (int i = 0; i < width * height; i++) {
            rgba[i * 4 + 0] = 210; // R
            rgba[i * 4 + 1] = 110; // G
            rgba[i * 4 + 2] = 60; // B
            rgba[i * 4 + 3] = 255; // A
          }

          final jpg = await ImageRotationFixer.encodeRgbaToJpeg(
            rgba,
            width: width,
            height: height,
            maxDimension: 160,
            quality: 85,
          );

          expect(jpg.length, greaterThan(100));
          expect(jpg[0], equals(0xFF));
          expect(jpg[1], equals(0xD8));

          final decoded = img.decodeJpg(jpg);
          expect(decoded, isNotNull);
          expect(decoded!.width, equals(160));
          expect(decoded.height, equals(80));
        },
      );

      test(
        '7.2 MediaAssetModel.hasEdits distinguishes Original from real edits',
        () {
          final asset = MediaAssetModel(
            id: 'a1',
            file: File('sample.jpg'),
            type: MediaType.image,
          );
          expect(asset.hasEdits, isFalse);

          asset.filterName = 'Original';
          expect(asset.hasEdits, isFalse);

          asset.filterName = 'Normal';
          expect(asset.hasEdits, isFalse);

          asset.filterName = 'Clarendon';
          expect(asset.hasEdits, isTrue);

          asset.filterName = null;
          expect(asset.hasEdits, isFalse);

          asset.brightness = 0.2;
          expect(asset.hasEdits, isTrue);
        },
      );
    });

    // ============================================================
    // 8. UI & FILTER WIDGET VERIFICATION
    // ============================================================
    group('8. StudioVisualFxLab & MediaEditorScreen Widget Verification', () {
      testWidgets(
        '8.1 StudioVisualFxLab selects presets, Original, and Clear Filter cleanly across viewports',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() => tester.view.reset());

          String? selectedName = 'Sepia';
          ColorFilter? selectedFilter = ColorFilters.sepia();
          double brightness = 0.25;
          double contrast = 0.0;
          double saturation = 0.0;

          final asset = MediaAssetModel(
            id: 'fx-1',
            file: File('nonexistent_preview.jpg'),
            type: MediaType.video,
          );

          Widget buildHost() {
            return StatefulBuilder(
              builder: (context, setState) {
                return MaterialApp(
                  home: MediaQuery(
                    data: const MediaQueryData(
                      size: Size(320, 640),
                      textScaler: TextScaler.linear(1.4),
                      disableAnimations: true,
                    ),
                    child: Scaffold(
                      body: StudioVisualFxLab(
                        assets: [asset],
                        activeIndex: 0,
                        activeFilterName: selectedName,
                        onFilterChanged: (name, filter) {
                          setState(() {
                            selectedName = name;
                            selectedFilter = filter;
                          });
                        },
                        brightness: brightness,
                        onBrightnessChanged: (v) =>
                            setState(() => brightness = v),
                        contrast: contrast,
                        onContrastChanged: (v) => setState(() => contrast = v),
                        saturation: saturation,
                        onSaturationChanged: (v) =>
                            setState(() => saturation = v),
                        onAssetsUpdated: (_) {},
                      ),
                    ),
                  ),
                );
              },
            );
          }

          await tester.pumpWidget(buildHost());
          await tester.pump();

          expect(find.text('Clear Filter'), findsOneWidget);
          expect(find.text('Reset'), findsOneWidget);
          expect(find.text('Original'), findsOneWidget);
          expect(find.text('✨'), findsOneWidget);

          await tester.tap(find.text('Clarendon'));
          await tester.pump();
          expect(selectedName, equals('Clarendon'));
          expect(selectedFilter, isNotNull);

          await tester.tap(find.text('Clear Filter'));
          await tester.pump();
          expect(selectedName, isNull);
          expect(selectedFilter, isNull);

          await tester.tap(find.text('Reset'));
          await tester.pump();
          expect(brightness, equals(0.0));
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        '8.2 MediaEditorScreen renders Original without transparent BlendMode.multiply and toggles filters/adjustments cleanly',
        (tester) async {
          final tmp = Directory.systemTemp.createTempSync(
            'editor_filter_test_',
          );
          addTearDown(() => tmp.deleteSync(recursive: true));

          final raw = img.Image(width: 64, height: 48);
          img.fill(raw, color: img.ColorRgb8(180, 120, 90));
          final jpgBytes = img.encodeJpg(raw, quality: 85);
          final imgFile = File('${tmp.path}/photo.jpg')
            ..writeAsBytesSync(jpgBytes);

          final asset = MediaAssetModel(
            id: 'ed-1',
            file: imgFile,
            type: MediaType.image,
          );

          tester.view.physicalSize = const Size(412, 915);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() => tester.view.reset());

          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(412, 915),
                  disableAnimations: true,
                ),
                child: MediaEditorScreen(mediaAssets: [asset]),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));

          // Open Filters mode
          await tester.tap(find.text('Filters'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 450));

          expect(find.text('Original'), findsOneWidget);
          expect(find.text('Clarendon'), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(SnapchatFilterLensCard),
              matching: find.byType(Image),
            ),
            findsNothing,
          );

          // Ensure no BlendMode.multiply transparent bug exists on Original thumbnail
          final multiplyTransparent = find.byWidgetPredicate(
            (w) =>
                w is ColorFiltered &&
                w.colorFilter ==
                    const ColorFilter.mode(
                      Colors.transparent,
                      BlendMode.multiply,
                    ),
          );
          expect(multiplyTransparent, findsNothing);

          await tester.tap(find.text('Clarendon'));
          await tester.pump();
          expect(asset.filterName, equals('Clarendon'));
          expect(asset.appliedFilter, isNotNull);

          await tester.tap(find.text('Original'));
          await tester.pump();
          expect(asset.filterName, isNull);
          expect(asset.appliedFilter, isNull);
          expect(asset.hasEdits, isFalse);

          // Open Adjust mode
          await tester.tap(find.text('Adjust'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.text('Brightness'), findsOneWidget);
          expect(find.text('Contrast'), findsOneWidget);
          expect(find.text('Saturation'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    });
  });
}
