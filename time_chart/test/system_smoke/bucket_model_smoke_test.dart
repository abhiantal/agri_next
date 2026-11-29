// ============================================================
// FILE: test/system_smoke/bucket_model_smoke_test.dart
// PURPOSE: System smoke tests for Bucket List module launch paths:
//   - Deep link route resolution via AppRoutes.resolveAppPathToWidget
//   - Notification payload & localized content building across all 9 bucket
//     notification types + billing limit notice
//   - Core screen/dialog widgets smoke mounting
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/bucket_model/providers/bucket_provider.dart';
import 'package:time_chart/features/personal/bucket_model/widgets/bucket_card_widget.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';
import 'package:time_chart/notifications/core/notification_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Bucket Deep Links & Notification Routing Smoke Tests', () {
    test(
      'AppRoutes.resolveAppPathToWidget resolves bucket deep link paths safely',
      () {
        final detailLoader = AppRoutes.resolveAppPathToWidget(
          '/bucket/bkt-999',
        );
        expect(detailLoader, isA<BucketDeepLinkLoader>());

        final emptyLoader = AppRoutes.resolveAppPathToWidget('/bucket');
        expect(emptyLoader, isA<BucketDeepLinkLoader>());
      },
    );

    test(
      'All Bucket notification types and billing alert generate valid NotificationCopy',
      () {
        const bucketTypes = [
          'bucket_morning_reminder',
          'bucket_deadline',
          'bucket_milestone',
          'bucket_status',
          'bucket_reward_tier_earned',
          'bucket_completed',
          'bucket_overdue_evening',
          'bucket_missed_year',
          'bucket_reminder',
          'subscription_bucket_limit_reached',
        ];

        for (final typeValue in bucketTypes) {
          final copy = NotificationContentBuilder.build(
            typeValue: typeValue,
            itemName: 'Climb Kilimanjaro',
            time: DateTime(2026, 7, 1, 7, 0),
          );
          expect(
            copy.title.trim(),
            isNotEmpty,
            reason: 'Empty title for $typeValue',
          );
          expect(
            copy.body.trim(),
            isNotEmpty,
            reason: 'Empty body for $typeValue',
          );
        }

        final emptyTitleCopy = NotificationContentBuilder.build(
          typeValue: 'bucket_deadline',
          itemName: '',
          time: DateTime(2026, 7, 1, 19, 0),
        );
        expect(emptyTitleCopy.body.trim(), isNotEmpty);

        expect(NotificationType.bucketMorningReminder.channelId, 'bucket_list');
        expect(NotificationType.bucketCompleted.channelId, 'bucket_list');
      },
    );
  });

  group('Module Core Widget Mount Smoke Tests', () {
    testWidgets(
      'BucketCardWidget mounts & navigates callback smoothly in AppTheme',
      (tester) async {
        var tapped = false;
        final now = DateTime(2026, 1, 1);
        final bucket = BucketModel(
          id: 'smoke-b1',
          userId: 'u-smoke',
          title: 'Learn Scuba Diving',
          details: const BucketDetails(
            description: 'Dive trip',
            motivation: 'Explore ocean',
            outCome: 'Certified diver',
          ),
          timeline: BucketTimeline(
            addedDate: now,
            dueDate: DateTime(2026, 12, 31),
          ),
          checklist: const [
            ChecklistItem(id: '1', task: 'Pool orientation', done: true),
            ChecklistItem(id: '2', task: 'Open water dive', done: false),
          ],
          metadata: const BucketMetadata(),
          createdAt: now,
          updatedAt: now,
        );

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<CategoryProvider>.value(
                value: CategoryProvider(),
              ),
              ChangeNotifierProvider(create: (_) => BucketProvider()),
            ],
            child: MaterialApp(
              theme: AppTheme.getLightTheme(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: BucketCardWidget(
                    bucket: bucket,
                    isListView: true,
                    onTap: () => tapped = true,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 550));
        await tester.pump();

        await tester.tap(find.text('View Details'));
        await tester.pump();

        expect(tapped, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
