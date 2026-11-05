import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';

void main() {
  group('Post System & Post Type Deep Verification', () {
    test(
      '1. All 13 PostType values are defined and text is mapped to article',
      () {
        const expectedTypes = [
          'day_task',
          'weekly_task',
          'long_goal',
          'bucket_model',
          'diary_entry',
          'advertisement',
          'article',
          'video',
          'image',
          'poll',
          'audio',
          'reel',
          'story',
        ];

        expect(PostType.values.length, 13);
        for (final typeName in expectedTypes) {
          final matches = PostType.values.where((e) => e.name == typeName);
          expect(
            matches.length,
            1,
            reason: 'Expected $typeName to exist in PostType',
          );
        }

        // Verify backwards-compatible alias
        expect(PostType.text, equals(PostType.article));
      },
    );

    test('2. _parsePostType correctly maps all raw strings and fallbacks', () {
      for (final type in PostType.values) {
        final parsed = PostModel.fromJson({
          'id': 'test-${type.name}',
          'user_id': 'u1',
          'post_type': type.name,
        }).postType;
        expect(parsed, equals(type), reason: 'Failed for ${type.name}');
      }

      // Legacy 'text' string from DB maps to article
      final legacyTextPost = PostModel.fromJson({
        'id': 'test-legacy',
        'user_id': 'u1',
        'post_type': 'text',
      });
      expect(legacyTextPost.postType, equals(PostType.article));

      // Null or empty falls back to article
      final nullPost = PostModel.fromJson({
        'id': 'test-null',
        'user_id': 'u1',
        'post_type': null,
      });
      expect(nullPost.postType, equals(PostType.article));
    });

    test(
      '3. Article with attached media is NEVER overwritten to image or video',
      () {
        final articleWithMedia = PostModel.fromJson({
          'id': 'article-1',
          'user_id': 'u1',
          'post_type': 'article',
          'media': [
            {'url': 'https://example.com/photo.jpg', 'type': 'image'},
            {'url': 'https://example.com/video.mp4', 'type': 'video'},
          ],
        });

        expect(articleWithMedia.postType, equals(PostType.article));
        expect(articleWithMedia.media.length, 2);
      },
    );

    test('4. Reel and Story postTypes are strictly preserved', () {
      final reelPost = PostModel.fromJson({
        'id': 'reel-1',
        'user_id': 'u1',
        'post_type': 'reel',
        'media': [
          {'url': 'https://example.com/reel.mp4', 'type': 'reel'},
        ],
      });
      expect(reelPost.postType, equals(PostType.reel));
      expect(reelPost.isReel, isTrue);

      final storyPost = PostModel.fromJson({
        'id': 'story-1',
        'user_id': 'u1',
        'post_type': 'story',
        'media': [
          {'url': 'https://example.com/story.jpg', 'type': 'story'},
        ],
      });
      expect(storyPost.postType, equals(PostType.story));
      expect(storyPost.isStory, isTrue);
    });



    test(
      '6. posts.sql check constraint strictly matches all 13 Dart PostTypes',
      () {
        final sqlFile = File('package/sql_schma_repo/Posts/posts.sql');
        expect(sqlFile.existsSync(), isTrue, reason: 'posts.sql must exist');

        final content = sqlFile.readAsStringSync();

        const expectedTypes = [
          'day_task',
          'weekly_task',
          'long_goal',
          'bucket_model',
          'diary_entry',
          'advertisement',
          'article',
          'video',
          'image',
          'poll',
          'audio',
          'reel',
          'story',
        ];

        for (final type in expectedTypes) {
          expect(
            content.contains("'$type'"),
            isTrue,
            reason: "posts.sql must contain post type '$type'",
          );
        }

        // Verify that 'text' is not in the active check constraint
        final checkConstraintRegex = RegExp(
          r'post_type\s+TEXT\s+NOT\s+NULL\s+DEFAULT\s+\x27article\x27\s+CHECK\s*\(\s*post_type\s+IN\s*\(([^)]+)\)\)',
          caseSensitive: false,
        );
        final match = checkConstraintRegex.firstMatch(content);
        expect(
          match,
          isNotNull,
          reason: 'Must have post_type check constraint with DEFAULT article',
        );

        final allowedTypes = match!.group(1)!;
        expect(
          allowedTypes.contains("'text'"),
          isFalse,
          reason: "'text' must not be in check constraint",
        );
        expect(allowedTypes.contains("'article'"), isTrue);
        expect(allowedTypes.contains("'reel'"), isTrue);
        expect(allowedTypes.contains("'story'"), isTrue);
      },
    );
  });
}
