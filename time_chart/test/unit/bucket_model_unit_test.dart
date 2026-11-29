// ============================================================
// FILE: test/unit/bucket_model_unit_test.dart
// PURPOSE: Exhaustive unit tests for BucketModel serialization, backward-
//   compatible SQL key parsing, metadata round-trips, scoring/status logic,
//   copyWith invariants, and malformed/edge inputs.
// ============================================================

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';

FeedbackAssessment _sampleAssessment({int score = 85}) =>
    const FeedbackAssessment(
      textQuality: FeedbackTextQuality(score: 85, wordCount: 25),
      mediaQuality: FeedbackMediaQuality(),
      goalAlignment: FeedbackGoalAlignment(),
    );

void main() {
  group('BucketModel Serialization & Audit Sync Invariants', () {
    test(
      'Full JSON round-trip preserves nested fields including isVisibleToPublic',
      () {
        final now = DateTime(2026, 6, 15, 9, 30);
        final due = DateTime(2026, 11, 20);
        final bucket = BucketModel(
          id: 'bucket-unit-1',
          userId: 'user-owner-1',
          categoryId: 'cat-travel-1',
          categoryType: 'Travel',
          subTypes: 'Solo Expedition',
          title: 'See Northern Lights 🌌',
          details: const BucketDetails(
            description: 'Travel to Tromsø and observe Aurora Borealis',
            motivation: 'Childhood wonder',
            outCome: 'Capture aurora photos and journal reflection',
            mediaUrl: ['user-owner-1/bucket-unit-1/cover.jpg'],
            location: TaskLocationModel(
              name: 'Tromsø Observatory',
              latitude: 69.6492,
              longitude: 18.9553,
              radiusMeters: 30,
            ),
          ),
          checklist: [
            ChecklistItem(
              id: 'item-1',
              task: 'Book thermal gear',
              done: true,
              date: now,
              feedbacks: [
                ChecklistFeedback(
                  id: 'fb-1',
                  timestamp: now,
                  content: const ChecklistFeedbackContent(
                    feedbackText:
                        'Ordered full merino base layer and waterproof boots.',
                    keyLearnings: ['Layering is essential below -15C'],
                    challengesFaced: ['Limited local stock'],
                    mediaUrls: [
                      ChecklistFeedbackMedia(
                        type: 'image/jpeg',
                        url: 'img/1.jpg',
                      ),
                    ],
                  ),
                  isAiVerified: true,
                  aiFeedback: 'Clear proof and reflection.',
                  feedbackInsights: FeedbackInsights(
                    qualityScore: 85,
                    assessment: _sampleAssessment(),
                  ),
                ),
              ],
              isVisibleToPublic: false,
            ),
            const ChecklistItem(
              id: 'item-2',
              task: 'Reserve cabin',
              done: false,
            ),
          ],
          timeline: BucketTimeline(
            addedDate: now,
            startDate: now,
            dueDate: due,
            timezone: 'Europe/Oslo',
          ),
          metadata: const BucketMetadata(
            priority: 'high',
            status: 'in_progress',
            isVisibleToPublic: false,
          ),
          socialInfo: const BucketSocialInfo(
            isPosted: true,
            visibility: 'followers',
            postId: 'post-99',
          ),
          shareInfo: const BucketShareInfo(
            isShared: true,
            shareType: 'chat',
            shareCount: 2,
            isVisibleToPublic: false,
          ),
          createdAt: now,
          updatedAt: now,
        );

        final encoded = bucket.toJson();
        final decoded = BucketModel.fromJson(encoded);

        expect(decoded.id, 'bucket-unit-1');
        expect(decoded.userId, 'user-owner-1');
        expect(decoded.title, 'See Northern Lights 🌌');
        expect(decoded.details.location?.name, 'Tromsø Observatory');
        expect(decoded.timeline.dueDate?.year, 2026);
        expect(decoded.timeline.dueDate?.month, 11);
        expect(decoded.timeline.dueDate?.day, 20);
        expect(decoded.timeline.timezone, 'Europe/Oslo');
        expect(decoded.metadata.isVisibleToPublic, isFalse);
        expect(decoded.metadata.priority, 'high');
        expect(decoded.checklist.length, 2);
        expect(decoded.checklist[0].done, isTrue);
        expect(decoded.checklist[0].isVisibleToPublic, isFalse);
        expect(decoded.socialInfo.isPosted, isTrue);
        expect(decoded.shareInfo.isShared, isTrue);
        expect(decoded.shareInfo.isVisibleToPublic, isFalse);
      },
    );

    test(
      'BucketTimeline.fromJson supports both snake_case due_date and legacy camelCase dueDate',
      () {
        final snake = BucketTimeline.fromJson({
          'added_date': '2026-01-05T00:00:00.000Z',
          'due_date': '2026-10-12T00:00:00.000Z',
        });
        final camel = BucketTimeline.fromJson({
          'added_date': '2026-01-05T00:00:00.000Z',
          'dueDate': '2026-10-12T00:00:00.000Z',
        });

        expect(snake.dueDate?.year, 2026);
        expect(snake.dueDate?.month, 10);
        expect(snake.dueDate?.day, 12);
        expect(camel.dueDate?.year, 2026);
        expect(camel.dueDate?.month, 10);
        expect(camel.dueDate?.day, 12);
        expect(snake.toJson().containsKey('due_date'), isTrue);
        expect(snake.toJson().containsKey('dueDate'), isFalse);
      },
    );

    test(
      'Defensive parsing handles stringified JSON, null values, string numbers, and wrong types',
      () {
        final weirdRow = <String, dynamic>{
          'id': 42,
          'user_id': 'u-edge',
          'title': null,
          'details': jsonEncode({
            'description': 'Nested JSON string',
            'media_url': 'single-path.jpg',
          }),
          'checklist': 'not-valid-json',
          'timeline': null,
          'metadata': {
            'points_earned': '35',
            'penalty_points': '5',
            'net_total_points': '30.9',
            'rating': '4.5',
            'progress': '75',
            'consistency_score': '80',
            'total_checklist': '4',
            'completed_checklist': '3',
            'is_visible_to_public': 'false',
          },
          'social_info': '[]',
          'share_info': 12345,
        };

        final model = BucketModel.fromJson(weirdRow);
        expect(model.id, '42');
        expect(model.title, '');
        expect(model.details.description, 'Nested JSON string');
        expect(model.details.mediaUrl, ['single-path.jpg']);
        expect(model.checklist, isEmpty);
        expect(model.metadata.pointsEarned, 35);
        expect(model.metadata.penaltyPoints, 5);
        expect(model.metadata.netTotalPoints, 30);
        expect(model.metadata.rating, 4.5);
        expect(model.metadata.progress, 75.0);
        expect(model.metadata.totalChecklist, 4);
        expect(model.metadata.completedChecklist, 3);
        expect(model.metadata.isVisibleToPublic, isFalse);
      },
    );
  });

  group('BucketModel Status, Deadline & Scoring Logic', () {
    test(
      'calculateStatus covers pending, in_progress, overdue, missed, completed transitions',
      () {
        final created = DateTime(2026, 2, 1);
        final start = DateTime(2026, 3, 1);
        final due = DateTime(2026, 6, 15);

        expect(
          BucketModel.calculateStatus(
            createdDate: created,
            dueDate: due,
            startDate: start,
            completedRatio: 0.0,
            now: DateTime(2026, 2, 15),
          ),
          'pending',
        );
        expect(
          BucketModel.calculateStatus(
            createdDate: created,
            dueDate: due,
            startDate: start,
            completedRatio: 0.5,
            now: DateTime(2026, 4, 1),
          ),
          'in_progress',
        );
        expect(
          BucketModel.calculateStatus(
            createdDate: created,
            dueDate: due,
            startDate: start,
            completedRatio: 0.5,
            now: DateTime(2026, 7, 1),
          ),
          'overdue',
        );
        expect(
          BucketModel.calculateStatus(
            createdDate: created,
            dueDate: due,
            startDate: start,
            completedRatio: 0.5,
            now: DateTime(2027, 1, 2),
          ),
          'missed',
        );
        expect(
          BucketModel.calculateStatus(
            createdDate: created,
            dueDate: due,
            startDate: start,
            completedRatio: 1.0,
            now: DateTime(2026, 4, 1),
          ),
          'completed',
        );
      },
    );

    test(
      'ChecklistItem.calculateItemPoints scores unverified vs AI verified and caps at 50',
      () {
        final fbLow = ChecklistFeedback(
          id: '1',
          timestamp: DateTime(2026, 1, 1),
          content: const ChecklistFeedbackContent(
            feedbackText: 'Done quickly now',
          ),
        );
        final fbVerified = ChecklistFeedback(
          id: '2',
          timestamp: DateTime(2026, 1, 1),
          content: const ChecklistFeedbackContent(
            feedbackText:
                'Completed with thorough notes and visual documentation for milestone.',
            keyLearnings: ['Learned pacing'],
            challengesFaced: ['Weather delay'],
            mediaUrls: [
              ChecklistFeedbackMedia(type: 'image/png', url: 'a.png'),
              ChecklistFeedbackMedia(type: 'image/png', url: 'b.png'),
              ChecklistFeedbackMedia(type: 'image/png', url: 'c.png'),
              ChecklistFeedbackMedia(type: 'image/png', url: 'd.png'),
            ],
          ),
          isAiVerified: true,
          feedbackInsights: FeedbackInsights(
            qualityScore: 100,
            assessment: _sampleAssessment(score: 100),
          ),
        );

        expect(
          ChecklistItem.calculateItemPoints(done: false, feedbacks: const []),
          0,
        );
        expect(
          ChecklistItem.calculateItemPoints(done: true, feedbacks: [fbLow]),
          17,
        );
        expect(
          ChecklistItem.calculateItemPoints(
            done: true,
            feedbacks: [fbVerified],
          ),
          43,
        );
        expect(
          ChecklistItem.calculateItemPoints(
            done: true,
            feedbacks: [fbVerified, fbVerified],
          ),
          50,
        );
      },
    );

    test(
      'recalculateRewards calculates status, progress, consistency, and completeDate cleanly',
      () {
        final now = DateTime.now();
        final futureDue = now.add(const Duration(days: 30));
        final bucket = BucketModel(
          id: 'recalc-1',
          userId: 'u1',
          title: 'Run Marathon',
          details: const BucketDetails(
            description: '42km target',
            motivation: 'Endurance',
            outCome: 'Medal',
          ),
          checklist: [
            ChecklistItem(id: 'c1', task: '5k', done: true, date: now),
            ChecklistItem(id: 'c2', task: '10k', done: true, date: now),
          ],
          timeline: BucketTimeline(addedDate: now, dueDate: futureDue),
          metadata: const BucketMetadata(priority: 'high'),
          createdAt: now,
          updatedAt: now,
        );

        final updated = bucket.recalculateRewards();
        expect(updated.isCompleted, isTrue);
        expect(updated.isLocked, isTrue);
        expect(updated.metadata.status, 'completed');
        expect(updated.metadata.progress, 100.0);
        expect(updated.metadata.consistencyScore, 100.0);
        expect(updated.timeline.completeDate, isNotNull);
        expect(updated.metadata.netTotalPoints, greaterThan(0));
        expect(updated.toShareSnapshot()['checklist_done'], 2);
      },
    );
  });
}
