// ============================================================
// FILE: test/security/bucket_model_security_test.dart
// PURPOSE: Static & runtime security verification for bucket_model:
//   - Secret scan verification across Dart, SQL, and Edge Functions
//   - Hardened SQL RLS, billing quotas, and notification permission checks
//   - Zero raw SnackBars / raw print() / MaterialPageRoute checks
//   - IDOR protection & injection payload sanitization in BucketProvider/Model
// ============================================================

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:time_chart/ai_services/features/personal/bucket_ai_service.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/bucket_model/providers/bucket_provider.dart';
import 'package:time_chart/features/personal/bucket_model/repositories/bucket_repository.dart';
import 'package:time_chart/notifications/services/bucket_notification_service.dart';

class _MockBucketRepository extends Mock implements BucketRepository {}

class _MockBucketAiService extends Mock implements BucketAiService {}

class _MockBucketNotificationService extends Mock
    implements BucketNotificationService {}

BucketModel _makeSecurityBucket({
  String id = 'fb',
  String userId = 'u',
  String title = 'fallback',
  String status = 'pending',
  BucketDetails details = const BucketDetails(
    description: 'Security test bucket',
    motivation: 'Verify isolation',
    outCome: 'No leakage',
  ),
  List<ChecklistItem> checklist = const [],
  BucketTimeline? timeline,
}) {
  final now = DateTime(2026, 1, 1);
  return BucketModel(
    id: id,
    userId: userId,
    title: title,
    details: details,
    checklist: checklist,
    timeline: timeline ?? BucketTimeline(addedDate: now),
    metadata: BucketMetadata(
      status: status,
      progress: status == 'completed' ? 100 : 0,
    ),
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  setUpAll(() {
    registerFallbackValue(_makeSecurityBucket());
  });

  group('SQL & Edge Function Security Hardening Audits', () {
    test(
      'bucket_models.sql enforces RLS and scoped bucket_models_shared_read policy',
      () {
        final sqlFile = File(
          'package/sql_schma_repo/Task_Goal/bucket_models.sql',
        );
        expect(sqlFile.existsSync(), isTrue);
        final sql = sqlFile.readAsStringSync();

        expect(sql, contains('ENABLE ROW LEVEL SECURITY'));
        expect(sql, contains('auth.uid() = user_id'));
        expect(sql, contains("p.source_type = 'bucket_model'"));
        expect(sql, contains("IN ('public', 'followers')"));
        expect(
          sql,
          contains("internal.is_shared_in_my_chats(id, 'bucket_model')"),
        );
      },
    );

    test(
      'bucket_billing.sql enforces quota on BEFORE INSERT OR UPDATE and excludes missed',
      () {
        final sqlFile = File(
          'package/helpers_functions/subscription_helpers_sql/personal/bucket_billing.sql',
        );
        expect(sqlFile.existsSync(), isTrue);
        final sql = sqlFile.readAsStringSync();

        expect(
          sql,
          contains('BEFORE INSERT OR UPDATE ON public.bucket_models'),
        );
        expect(sql, contains("'completed', 'cancelled', 'missed'"));
        expect(
          sql,
          contains(
            'REVOKE EXECUTE ON FUNCTION internal.fn_guard_bucket_model_billing()',
          ),
        );
      },
    );

    test(
      'bucket_notifications.sql dual-reads due_date/dueDate and revokes public execution',
      () {
        final sqlFile = File(
          'package/helpers_functions/notification_helpers_sql/personal/bucket_notifications.sql',
        );
        expect(sqlFile.existsSync(), isTrue);
        final sql = sqlFile.readAsStringSync();

        expect(sql, contains("timeline->>'due_date'"));
        expect(
          sql,
          contains(
            'REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_morning()',
          ),
        );
        expect(
          sql,
          contains(
            'REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_deadlines()',
          ),
        );
        expect(
          sql,
          contains(
            'REVOKE EXECUTE ON FUNCTION internal.fn_notify_bucket_missed_year()',
          ),
        );
      },
    );
  });

  group('Dart Module Hygiene & Secret Absence Verification', () {
    test(
      'Zero default SnackBar, MaterialPageRoute, raw print(), or hardcoded tokens in bucket_model',
      () {
        final dir = Directory('lib/features/personal/bucket_model');
        expect(dir.existsSync(), isTrue);

        final dartFiles = dir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList();
        expect(dartFiles.length, 12);

        final secretRegex = RegExp(
          r'(eyJ[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}|AIza[0-9A-Za-z_-]{20,}|sk-[A-Za-z0-9]{16,}|rzp_(live|test)_[A-Za-z0-9]+|gsk_[A-Za-z0-9]{16,}|postgres(ql)?://)',
        );
        final forbiddenUiRegex = RegExp(
          r'ScaffoldMessenger|showSnackBar|\bSnackBar\b|MaterialPageRoute|\b(print|debugPrint)\s*\(',
        );

        for (final file in dartFiles) {
          final content = file.readAsStringSync();
          expect(
            secretRegex.hasMatch(content),
            isFalse,
            reason: 'Secret pattern matched in ${file.path}',
          );
          expect(
            forbiddenUiRegex.hasMatch(content),
            isFalse,
            reason: 'Forbidden UI/debug pattern matched in ${file.path}',
          );
        }
      },
    );
  });

  group('Authorization, IDOR & Injection Resilience', () {
    test(
      'Locked bucket rejects updates unless explicit isSocialAction = true',
      () async {
        final repo = _MockBucketRepository();
        final ai = _MockBucketAiService();
        final notif = _MockBucketNotificationService();

        when(
          () => notif.scheduleNotificationsForBucket(any()),
        ).thenAnswer((_) async {});
        when(
          () => repo.getPendingFinalisationBuckets(any()),
        ).thenAnswer((_) async => []);
        when(() => repo.watchUserBuckets('user-a')).thenAnswer(
          (_) => Stream.value([
            _makeSecurityBucket(
              id: 'locked-b1',
              userId: 'user-a',
              title: 'Finished Goal',
              status: 'completed',
              timeline: BucketTimeline(
                addedDate: DateTime(2026, 1, 1),
                completeDate: DateTime(2026, 5, 1),
              ),
            ),
          ]),
        );

        final provider = BucketProvider(
          repository: repo,
          aiService: ai,
          notificationService: notif,
        );
        await provider.loadBuckets('user-a');
        await Future<void>.delayed(const Duration(milliseconds: 10));

        final mutated = provider
            .getById('locked-b1')!
            .copyWith(title: 'Tampered Title');
        final blocked = await provider.updateBucket(mutated);
        expect(blocked, isFalse);
        verifyNever(() => repo.updateBucket(any()));

        when(() => repo.updateBucket(any())).thenAnswer((_) async => true);
        final socialOk = await provider.updateBucket(
          mutated,
          isSocialAction: true,
        );
        expect(socialOk, isTrue);
        provider.dispose();
      },
    );

    test(
      'SQL injection & XSS strings serialize and render purely as literal text',
      () {
        const payloads = [
          "'; DROP TABLE bucket_models; --",
          '" OR 1=1; UPDATE bucket_models SET user_id=\'attacker\'; --',
          '<script>alert("xss")</script>',
          '{"status":"completed"}',
          'مرحبًا بك 🚀🔥🎯',
        ];

        for (final p in payloads) {
          final b = _makeSecurityBucket(
            id: 'sec-inj',
            userId: 'user-1',
            title: p,
            details: BucketDetails(description: p, motivation: p, outCome: p),
            checklist: [ChecklistItem(id: 'i1', task: p)],
          );
          final roundTrip = BucketModel.fromJson(b.toJson());
          expect(roundTrip.title, p);
          expect(roundTrip.details.description, p);
          expect(roundTrip.checklist.first.task, p);
        }
      },
    );
  });
}
