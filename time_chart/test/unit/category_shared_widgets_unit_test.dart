// ============================================================
// FILE: test/unit/category_shared_widgets_unit_test.dart
// PURPOSE: Exhaustive unit tests for:
//   - Category model SQL/PowerSync JSONB round-trip (isActive, sortOrder,
//     metadata, Postgres array & comma sub_types, bool/int coercions)
//   - Category.parseHexColor (#RGB, #RRGGBB, #AARRGGBB, fallbacks)
//   - Category.contrastTextFor & CategoryForType helpers
//   - TaskLocationModel deserialization, NaN/Infinity/radius bounds
//   - SectionVisibilitySettings SQLite integer/string bool coercion
//   - FeedbackMediaExtractor (WeekTask, LongGoal, Bucket) sorting & video detect
//   - FeedbackNoteDocumentCard.isStudyNotePdf canonical detector
// ============================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/category_model/models/category_model.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';
import 'package:time_chart/features/personal/shared_widgets/media_gallery/item_media_gallery_sheet.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart'
    as lg;
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart'
    as wt;

void main() {
  group('Category Model & SQL/PowerSync Round-Trip', () {
    test(
      'fromJson/toJson round-trips all SQL columns including metadata, sort_order & is_active',
      () {
        final now = DateTime.utc(2026, 6, 15, 10, 30);
        final cat = Category(
          id: 'cat-1',
          userId: 'user-1',
          categoryFor: CategoryForType.weeklyTask,
          categoryType: 'Deep Focus',
          subTypes: const ['Architecture', 'Code Review'],
          description: 'High concentration work blocks',
          color: '#6366F1',
          icon: '🎯',
          isGlobal: false,
          isActive: false,
          sortOrder: 7,
          metadata: const {'badge': 'pro', 'priority_weight': 2},
          createdAt: now,
          updatedAt: now,
        );

        final json = cat.toJson();
        expect(json['is_active'], isFalse);
        expect(json['sort_order'], 7);
        expect(json['metadata'], {'badge': 'pro', 'priority_weight': 2});

        // Simulate PowerSync SQLite string-encoded JSONB + integer booleans
        final sqliteRow = <String, dynamic>{
          ...json,
          'sub_types': jsonEncode(json['sub_types']),
          'metadata': jsonEncode(json['metadata']),
          'is_global': 0,
          'is_active': 0,
          'sort_order': '7',
        };

        final restored = Category.fromJson(sqliteRow);
        expect(restored.id, 'cat-1');
        expect(restored.userId, 'user-1');
        expect(restored.categoryFor, CategoryForType.weeklyTask);
        expect(restored.subTypes, ['Architecture', 'Code Review']);
        expect(restored.isGlobal, isFalse);
        expect(restored.isActive, isFalse);
        expect(restored.sortOrder, 7);
        expect(restored.metadata['badge'], 'pro');
        expect(restored.metadata['priority_weight'], 2);

        final toggled = restored.copyWith(isActive: true, sortOrder: 1);
        expect(toggled.isActive, isTrue);
        expect(toggled.sortOrder, 1);
        expect(toggled.categoryType, 'Deep Focus');
      },
    );

    test(
      'parseSubTypes handles JSON lists, Postgres array literals & comma strings',
      () {
        expect(Category.parseSubTypes(null), isEmpty);
        expect(Category.parseSubTypes(''), isEmpty);
        expect(Category.parseSubTypes('{}'), isEmpty);
        expect(
          Category.parseSubTypes('{"System Design","Algorithms, Advanced"}'),
          ['System Design', 'Algorithms, Advanced'],
        );
        expect(Category.parseSubTypes('Cardio, Strength, Mobility'), [
          'Cardio',
          'Strength',
          'Mobility',
        ]);
        expect(Category.parseSubTypes('["A","B"]'), ['A', 'B']);
      },
    );

    test(
      'parseHexColor and contrastTextFor handle 3/6/8-digit & invalid inputs',
      () {
        expect(Category.parseHexColor('#F0A'), const Color(0xFFFF00AA));
        expect(Category.parseHexColor('10b981'), const Color(0xFF10B981));
        expect(Category.parseHexColor('#80FF5722'), const Color(0x80FF5722));
        expect(
          Category.parseHexColor('not-a-color', fallback: Colors.teal),
          Colors.teal,
        );
        expect(
          Category.parseHexColor(null, fallback: Colors.indigo),
          Colors.indigo,
        );

        expect(Category.contrastTextFor(Colors.white), Colors.black);
        expect(Category.contrastTextFor(const Color(0xFF111827)), Colors.white);
      },
    );

    test('CategoryForType display names, icons & values remain consistent', () {
      expect(CategoryForType.all.length, 5);
      expect(CategoryForType.getDisplayName('weekly_task'), 'Weekly Task');
      expect(CategoryForType.getDisplayName('unknown'), 'unknown');
      expect(CategoryForType.getIcon('bucket'), isNotEmpty);
      expect(CategoryForType.getIcon('unknown'), '📁');
    });
  });

  group('TaskLocationModel & SectionVisibilitySettings Parsing', () {
    test(
      'TaskLocationModel recovers safely from malformed JSON and extreme numbers',
      () {
        expect(TaskLocationModel.fromJson(null).isEmpty, isTrue);
        expect(TaskLocationModel.fromJson('   ').isEmpty, isTrue);
        expect(TaskLocationModel.fromJson('[1,2,3]').isEmpty, isTrue);
        expect(TaskLocationModel.fromJson('{bad').isEmpty, isTrue);

        final parsed = TaskLocationModel.fromJson(
          jsonEncode({
            'name': 'Library',
            'latitude': '37.7749',
            'longitude': '-122.4194',
            'radius_meters': 1.5, // should clamp up to 5.0
          }),
        );
        expect(parsed.name, 'Library');
        expect(parsed.latitude, closeTo(37.7749, 0.0001));
        expect(parsed.longitude, closeTo(-122.4194, 0.0001));
        expect(parsed.radiusMeters, 5.0);
        expect(parsed.hasCoordinates, isTrue);
      },
    );

    test(
      'SectionVisibilitySettings parses mixed SQLite ints, strings and defaults',
      () {
        final settings = SectionVisibilitySettings.fromJson({
          'show_overview': 1,
          'show_weekly_info': 0,
          'show_feedback': 'false',
          'show_metadata': 'true',
          'show_rewards': '0',
          'allow_reactions': 'no',
          'allow_comments': 'yes',
        });

        expect(settings.showOverview, isTrue);
        expect(settings.showWeeklyInfo, isFalse);
        expect(settings.showFeedback, isFalse);
        expect(settings.showMetadata, isTrue);
        expect(settings.showRewards, isFalse);
        expect(settings.allowReactions, isFalse);
        expect(settings.allowComments, isTrue);
        // Unspecified keys default to true
        expect(settings.allowSharing, isTrue);
        expect(settings.allowForking, isTrue);

        final roundTrip = SectionVisibilitySettings.fromJson(settings.toJson());
        expect(roundTrip.showWeeklyInfo, isFalse);
        expect(roundTrip.allowComments, isTrue);
      },
    );
  });

  group('FeedbackMediaExtractor & Note PDF Helper', () {
    test(
      'extractFromWeekTask extracts photos & videos sorted newest first',
      () {
        final task = wt.WeekTaskModel(
          id: 'wt-1',
          userId: 'u1',
          aboutTask: const wt.AboutTask(taskName: 'Workout Sprint'),
          feedback: wt.Feedback(
            dailyProgressList: wt.DailyProgressList(
              dailyFeedbacks: [
                const wt.DailyFeedback(
                  dayId: 'd1',
                  dayOfWeek: 'Monday',
                  scheduledDate: '2026-06-01',
                  content: wt.FeedbackContent(
                    feedbackText: 'Day 1 clip',
                    mediaUrls: [
                      wt.MediaUrl(
                        type: 'video',
                        url: 'usr/wt1/clip.mp4?token=123',
                      ),
                    ],
                  ),
                ),
                const wt.DailyFeedback(
                  dayId: 'd2',
                  dayOfWeek: 'Wednesday',
                  scheduledDate: '2026-06-03',
                  content: wt.FeedbackContent(
                    feedbackText: 'Day 2 snap',
                    mediaUrls: [
                      wt.MediaUrl(type: 'image/jpeg', url: 'usr/wt1/snap.jpg'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

        final items = FeedbackMediaExtractor.extractFromWeekTask(task);
        expect(items.length, 2);
        expect(items.first.url, 'usr/wt1/snap.jpg');
        expect(items.first.isVideo, isFalse);
        expect(items.first.sourceType, 'weekly_task');
        expect(items.last.url, contains('clip.mp4'));
        expect(items.last.isVideo, isTrue);
      },
    );

    test('extractFromLongGoal & extractFromBucket extract media properly', () {
      final goal = lg.LongGoalModel(
        id: 'lg-1',
        title: 'Launch MVP',
        feedback: lg.Feedback(
          weeklyLogs: [
            lg.WeeklyLog(
              weekId: 'w1',
              dailyFeedbacks: [
                const lg.DailyFeedbackEntry(
                  dayId: '1',
                  dayOfWeek: 'Friday',
                  feedbackDate: '2026-06-05T10:00:00Z',
                  content: lg.FeedbackContent(
                    feedbackText: 'Demo video',
                    mediaUrls: [
                      lg.MediaUrl(type: 'video/mp4', url: 'goals/demo.mov'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      );

      final goalMedia = FeedbackMediaExtractor.extractFromLongGoal(goal);
      expect(goalMedia.length, 1);
      expect(goalMedia.first.sourceType, 'long_goal');
      expect(goalMedia.first.isVideo, isTrue);

      final created = DateTime(2026, 6, 4);
      final bucket = BucketModel(
        id: 'b-1',
        userId: 'u1',
        title: 'Skydiving',
        details: const BucketDetails(
          description: 'First jump',
          motivation: 'Experience freefall',
          outCome: 'Complete first solo jump',
        ),
        timeline: BucketTimeline(addedDate: created),
        metadata: const BucketMetadata(),
        createdAt: created,
        updatedAt: created,
        checklist: [
          ChecklistItem(
            id: 'c1',
            task: 'Ground school',
            feedbacks: [
              ChecklistFeedback(
                id: 'f1',
                timestamp: created,
                content: const ChecklistFeedbackContent(
                  feedbackText: 'Cert photo',
                  mediaUrls: [
                    ChecklistFeedbackMedia(type: 'image', url: 'b/cert.png'),
                  ],
                ),
              ),
            ],
          ),
        ],
      );

      final bucketMedia = FeedbackMediaExtractor.extractFromBucket(bucket);
      expect(bucketMedia.length, 1);
      expect(bucketMedia.first.sourceType, 'bucket');
      expect(bucketMedia.first.isVideo, isFalse);

      expect(
        FeedbackNoteDocumentCard.isStudyNotePdf(
          'https://x.supabase.co/storage/v1/object/public/notes-media/n1.pdf',
        ),
        isTrue,
      );
      expect(
        FeedbackNoteDocumentCard.isStudyNotePdf(
          'https://x.co/random/photo.jpg',
        ),
        isFalse,
      );
    });
  });
}
