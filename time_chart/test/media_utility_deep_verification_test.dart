import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/media_utility/media_asset_model.dart';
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
  });
}
