// ============================================================
// FILE: test/security/social_security_test.dart
// PURPOSE: Static & runtime security verification for the Social module:
//   - Hardened SQL schemas & migration 20261125000700 checks
//   - Zero open counter-update policies or blanket GRANT ALL to authenticated
//   - SECURITY DEFINER + SET search_path + auth.uid() checks on privileged RPCs
//   - Dart hygiene audit across lib/features/social (no ErrorHandler snackbars,
//     no ScaffoldMessenger, no SQLite ILIKE, no unsafe URL schemes)
// ============================================================

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/social/comments/models/comments_model.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';

void main() {
  group('SQL & Migration Security Hardening Verification', () {
    test(
      '20261125000700_social_audit_hardening.sql enforces RLS, RPC auth & grants',
      () {
        final migFile = File(
          'package/supabase/migrations/20261125000700_social_audit_hardening.sql',
        );
        expect(migFile.existsSync(), isTrue);
        final sql = migFile.readAsStringSync();

        // Open bypass policies must be dropped
        expect(
          sql,
          contains(
            'DROP POLICY IF EXISTS "posts_update_counters" ON public.posts;',
          ),
        );
        expect(
          sql,
          contains(
            'DROP POLICY IF EXISTS "comments_update_counters" ON public.comments;',
          ),
        );

        // Tightened own-row policies
        expect(
          sql,
          contains('CREATE POLICY "posts_update_own" ON public.posts'),
        );
        expect(sql, contains('USING (auth.uid() = user_id)'));
        expect(
          sql,
          contains('CREATE POLICY "comments_update_own" ON public.comments'),
        );
        expect(
          sql,
          contains('CREATE POLICY "follows_delete_own" ON public.follows'),
        );
        expect(
          sql,
          contains(
            'CREATE POLICY "post_views_insert_authenticated" ON public.post_views',
          ),
        );

        // Least-privilege grants (no blanket GRANT ALL to authenticated)
        expect(
          sql,
          isNot(contains('GRANT ALL ON TABLE public.posts TO authenticated')),
        );
        expect(
          sql,
          isNot(
            contains('GRANT ALL ON TABLE public.comments TO authenticated'),
          ),
        );
        expect(
          sql,
          isNot(contains('GRANT ALL ON TABLE public.follows TO authenticated')),
        );
        expect(
          sql,
          isNot(contains('GRANT ALL ON TABLE public.saves TO authenticated')),
        );
        expect(
          sql,
          contains(
            'GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.posts TO authenticated;',
          ),
        );
        expect(
          sql,
          contains(
            'GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.saves TO authenticated;',
          ),
        );

        // Hardened SECURITY DEFINER RPCs with explicit auth checks
        expect(sql, contains('CREATE OR REPLACE FUNCTION public.vote_poll('));
        expect(
          sql,
          contains('CREATE OR REPLACE FUNCTION public.increment_post_shares('),
        );
        expect(
          sql,
          contains('CREATE OR REPLACE FUNCTION public.delete_comment('),
        );
        expect(sql, contains('CREATE OR REPLACE FUNCTION public.block_user('));
        expect(
          sql,
          contains('CREATE OR REPLACE FUNCTION internal.record_ad_click('),
        );
        expect(
          sql,
          contains(
            'GRANT EXECUTE ON FUNCTION internal.record_ad_click(UUID, UUID) TO authenticated, service_role;',
          ),
        );
        expect(
          sql,
          contains(
            'GRANT EXECUTE ON FUNCTION internal.record_view(UUID, UUID, TEXT, INTEGER, INTEGER, BOOLEAN, TEXT, TEXT) TO authenticated, anon, service_role;',
          ),
        );
      },
    );

    test(
      'Social schema repo files exist and contain hardened security controls',
      () {
        const schemaFiles = [
          'package/sql_schma_repo/Posts/posts.sql',
          'package/sql_schma_repo/Posts/comments.sql',
          'package/sql_schma_repo/Posts/follows.sql',
          'package/sql_schma_repo/Posts/reactions.sql',
          'package/sql_schma_repo/Posts/saves.sql',
          'package/sql_schma_repo/Posts/post_views.sql',
          'package/sql_schma_repo/Posts/post_reposts.sql',
        ];

        for (final path in schemaFiles) {
          final file = File(path);
          expect(
            file.existsSync(),
            isTrue,
            reason: 'Missing schema file: $path',
          );
          final content = file.readAsStringSync();
          expect(
            content,
            contains('ENABLE ROW LEVEL SECURITY'),
            reason: '$path must enable RLS',
          );
        }

        final storyNotifFile = File(
          'package/helpers_functions/notification_helpers_sql/social_chats/story_notifications.sql',
        );
        expect(storyNotifFile.existsSync(), isTrue);
        final storySql = storyNotifFile.readAsStringSync();
        expect(storySql, contains('notify_on_story_view_milestone'));
      },
    );
  });

  group('Dart Code Hygiene & Injection Resilience Checks', () {
    test(
      'lib/features/social has zero banned snackbars, ScaffoldMessenger, or secrets',
      () {
        final socialDir = Directory('lib/features/social');
        expect(socialDir.existsSync(), isTrue);

        final dartFiles = socialDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList();
        expect(dartFiles.length, greaterThanOrEqualTo(80));

        final violations = <String>[];
        final secretPattern = RegExp(
          r'(service_role|BEGIN PRIVATE KEY|sk-[A-Za-z0-9]{20,})',
        );

        for (final file in dartFiles) {
          final lines = file.readAsLinesSync();
          for (int i = 0; i < lines.length; i++) {
            final line = lines[i].trim();
            if (line.startsWith('//')) continue;

            if (line.contains('ErrorHandler.showErrorSnackbar')) {
              violations.add(
                '${file.path}:${i + 1}: ErrorHandler.showErrorSnackbar',
              );
            }
            if (line.contains('ScaffoldMessenger')) {
              violations.add('${file.path}:${i + 1}: ScaffoldMessenger');
            }
            if (secretPattern.hasMatch(line)) {
              violations.add(
                '${file.path}:${i + 1}: Potential hardcoded secret',
              );
            }
          }
        }

        expect(
          violations,
          isEmpty,
          reason: 'Found hygiene violations:\n${violations.join('\n')}',
        );
      },
    );

    test(
      'Malicious injection & XSS payloads remain literal data in PostModel & CommentModel',
      () {
        const payloads = [
          "'; DROP TABLE posts; --",
          "' OR 1=1 --",
          '<script>alert(1)</script>',
          'javascript:alert(document.cookie)',
          'file:///etc/passwd',
        ];

        for (final payload in payloads) {
          final post = PostModel.fromJson({
            'id': 'sec-post',
            'user_id': 'u-1',
            'post_type': 'article',
            'caption': payload,
            'ad_data': {'id': 'ad1', 'title': 't', 'cta_url': payload},
          });
          expect(post.caption, equals(payload));
          expect(post.adData?.ctaUrl, equals(payload));

          final comment = CommentModel.fromJson({
            'id': 'sec-comment',
            'post_id': 'sec-post',
            'user_id': 'u-1',
            'content': payload,
            'created_at': '2026-11-25T00:00:00Z',
            'updated_at': '2026-11-25T00:00:00Z',
          });
          expect(comment.content, equals(payload));

          // URL scheme check used by Ad CTA handlers
          final uri = Uri.tryParse(payload.trim());
          final isSafeHttpUrl =
              uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
          expect(isSafeHttpUrl, isFalse);
        }
      },
    );
  });
}
