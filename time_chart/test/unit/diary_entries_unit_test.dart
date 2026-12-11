// ============================================================
// FILE: test/unit/diary_entries_unit_test.dart
// PURPOSE: Exhaustive unit tests for DiaryEntryModel serialization,
//   SQL/PowerSync string-encoded JSONB round-trip, unsafe-cast/null
//   resilience, calculateQualityScore, evaluateRewards, isLocked,
//   DiaryAIService.getInstantQuestions, and DiaryNotificationService guards.
// ============================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/features/personal/diary_ai_service.dart';
import 'package:time_chart/ai_services/models/ai_response_model.dart';
import 'package:time_chart/ai_services/services/nova_offline_engine.dart';
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/notifications/services/diary_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DiaryEntryModel Serialization & SQL/PowerSync Round-Trip', () {
    test('Full JSON & PowerSync string-encoded JSONB round-trip', () {
      final today = DateTime(2026, 11, 25);
      final now = DateTime(2026, 11, 25, 21, 15);
      final model = DiaryEntryModel(
        id: '11111111-2222-4333-8444-555555555555',
        userId: 'usr-diary-unit-1',
        entryDate: today,
        title: 'Deep Focus Breakthrough ✨',
        content: DiaryContent(
          feedbackText:
              'Shipped offline sync hardening and reviewed all RLS boundaries in detail.',
          keyLearnings: const ['Prefer allowlists for dynamic ORDER BY'],
          challengesFaced: const ['Time-zone midnight boundary alignment'],
        ),
        mood: DiaryMood(rating: 8, label: 'Good', score: 0.82, emoji: '😊'),
        shotQna: [
          DiaryQnA(
            qnaNumber: '1',
            type: 'mcq',
            question: 'How aligned were actions today?',
            options: 'High|Medium|Low',
            answer: 'High',
          ),
          DiaryQnA(
            qnaNumber: '2',
            type: 'short_answer',
            question: 'Biggest win?',
            answer: 'Zero analyzer issues after full module cleanup.',
          ),
        ],
        attachments: [
          DiaryAttachment(
            type: 'image',
            url: 'usr-diary-unit-1/entry-1/sketch.png',
          ),
        ],
        linkedItems: DiaryLinkedItems(
          longGoals: [LinkedItem(id: 'goal-1', title: 'Ship v2.0')],
          dayTasks: [LinkedItem(id: 'dt-1', title: 'Audit SQL policies')],
        ),
        metadata: DiaryMetadata(
          taskColor: '#4CAF50',
          wordCount: 12,
          hasAttachments: true,
          sentimentScore: 0.82,
          consistencyScore: 95.0,
          qualityScore: 85.0,
          submissionQuality: 'exceptional',
          pointsEarned: 140,
          rating: 4.6,
          entryNumber: 12,
          isVisibleToPublic: true,
        ),
        insights: DiaryInsights(
          summary: 'High-clarity engineering reflection.',
          sentiment: const SentimentAnalysis(
            overallTone: 'focused',
            sentimentScore: 0.85,
            emotionalKeywords: ['clarity', 'momentum'],
          ),
          strengths: const ['Strong technical rigor'],
          areasForImprovement: const ['Take earlier breaks'],
          patterns: const InsightPatterns(
            recurringTheme: 'Architecture quality',
            writingStyle: 'Structured analytical',
            comparedToRecentEntries: 'Higher specificity',
            commonMoodThisWeek: 'Good',
          ),
          goalAlignment: const [
            GoalAlignment(
              goalId: 'goal-1',
              goalTitle: 'Ship v2.0',
              relevance: 'high',
              note: 'Direct delivery progress.',
            ),
          ],
          achievementsMentioned: const ['Zero analyzer issues'],
          recommendations: const ['Keep reflection streak alive'],
          streakContext: const StreakContext(
            currentStreakDays: 7,
            note: '7-day milestone!',
          ),
        ),
        settings: DiarySettings(
          isPrivate: true,
          isFavorite: true,
          isPinned: true,
        ),
        socialInfo: DiarySocialInfo(
          isPosted: true,
          visibility: 'followers',
          postId: 'post-99',
          likesCount: 4,
          commentsCount: 2,
          sharesCount: 1,
          postedAt: now,
          visibilitySettings: const SectionVisibilitySettings(
            showOverview: true,
            showSocialInfo: false,
          ),
        ),
        shareInfo: DiaryShareInfo(
          isShared: true,
          shareType: 'private',
          shareLink: 'https://timechart.app/diary/11111111',
          shareCount: 2,
          lastSharedAt: now,
          isVisibleToPublic: true,
          shareAnalytics: ShareAnalytics(
            views: 10,
            uniqueViewers: 6,
            clickThroughRate: '60%',
            sharedWithUsers: [
              SharedWithUser(
                userId: 'usr-peer-2',
                displayName: 'Peer',
                sharedAt: now,
              ),
            ],
          ),
        ),
        createdAt: now,
        updatedAt: now,
      );

      final map = model.toJson();
      final decoded = DiaryEntryModel.fromJson(map);
      expect(decoded.id, model.id);
      expect(decoded.userId, model.userId);
      expect(decoded.title, model.title);
      expect(decoded.content?.feedbackText, model.content?.feedbackText);
      expect(decoded.content?.keyLearnings, [
        'Prefer allowlists for dynamic ORDER BY',
      ]);
      expect(decoded.mood?.rating, 8);
      expect(decoded.shotQna?.length, 2);
      expect(decoded.shotQna?.first.isMCQ, isTrue);
      expect(decoded.shotQna?.first.optionsList, ['High', 'Medium', 'Low']);
      expect(decoded.attachments?.length, 1);
      expect(decoded.linkedItems?.totalCount, 2);
      expect(decoded.metadata?.entryNumber, 12);
      expect(decoded.insights?.sentiment?.overallTone, 'focused');
      expect(decoded.settings?.isPinned, isTrue);
      expect(decoded.socialInfo?.likesCount, 4);
      expect(decoded.socialInfo?.visibilitySettings?.showSocialInfo, isFalse);
      expect(
        decoded.shareInfo?.shareAnalytics?.sharedWithUsers?.first.userId,
        'usr-peer-2',
      );

      // Simulate SQLite/PowerSync stringified JSONB columns + stringified numbers/booleans
      final powerSyncRow = <String, dynamic>{
        'id': model.id,
        'user_id': model.userId,
        'entry_date': '2026-11-25',
        'title': model.title,
        'content': jsonEncode(model.content!.toJson()),
        'mood': jsonEncode({
          'rating': '8',
          'label': 'Good',
          'score': '0.82',
          'emoji': '😊',
        }),
        'shot_qna': jsonEncode([
          {
            'qna_number': '1',
            'type': 'short_answer',
            'question': 'Q?',
            'answer': 'null',
          },
        ]),
        'attachments': jsonEncode(
          model.attachments!.map((e) => e.toJson()).toList(),
        ),
        'linked_items': jsonEncode(model.linkedItems!.toJson()),
        'metadata': jsonEncode({
          'word_count': '12',
          'has_attachments': 1,
          'points_earned': '140',
          'entry_number': '12',
          'is_visible_to_public': 'false',
        }),
        'insights': jsonEncode(model.insights!.toJson()),
        'settings': jsonEncode({
          'is_private': 1,
          'is_favorite': 'true',
          'is_pinned': false,
        }),
        'social_info': jsonEncode({
          'is_posted': 1,
          'likes_count': '4',
          'comments_count': '2',
          'shares_count': '1',
        }),
        'share_info': jsonEncode({
          'is_shared': 1,
          'share_count': '2',
          'is_visible_to_public': 'true',
          'share_analytics': {
            'shared_with_users': [
              {
                'user_id': 'usr-peer-2',
                'display_name': 'Peer',
                'shared_at': 'not-a-date',
              },
            ],
          },
        }),
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      };

      final psDecoded = DiaryEntryModel.fromJson(powerSyncRow);
      expect(psDecoded.mood?.rating, 8);
      expect(psDecoded.mood?.score, closeTo(0.82, 0.001));
      expect(psDecoded.shotQna?.first.answer, isEmpty);
      expect(psDecoded.metadata?.wordCount, 12);
      expect(psDecoded.metadata?.pointsEarned, 140);
      expect(psDecoded.metadata?.entryNumber, 12);
      expect(psDecoded.metadata?.hasAttachments, isTrue);
      expect(psDecoded.metadata?.isVisibleToPublic, isFalse);
      expect(psDecoded.socialInfo?.likesCount, 4);
      expect(psDecoded.shareInfo?.shareCount, 2);
      expect(
        psDecoded.shareInfo?.shareAnalytics?.sharedWithUsers?.first.userId,
        'usr-peer-2',
      );
    });

    test(
      'Missing or unparseable entry_date throws FormatException cleanly',
      () {
        expect(
          () => DiaryEntryModel.fromJson({'id': 'bad-1', 'user_id': 'u-1'}),
          throwsFormatException,
        );
        expect(
          () => DiaryEntryModel.fromJson({
            'id': 'bad-2',
            'user_id': 'u-1',
            'entry_date': 'invalid-date',
          }),
          throwsFormatException,
        );
      },
    );

    test(
      'DiaryAttachment.toMediaFile generates deterministic IDs when idPrefix omitted',
      () {
        final attachment = DiaryAttachment(
          type: 'image',
          url: 'usr-1/entry-1/photo.jpg',
        );
        final m1 = attachment.toMediaFile();
        final m2 = attachment.toMediaFile();
        final mPrefixed = attachment.toMediaFile(0, 'entry_1');

        expect(m1.id, equals(m2.id));
        expect(mPrefixed.id, 'entry_1_photo.jpg_0');
      },
    );
  });

  group('Diary Business Scoring & Locking Logic', () {
    test(
      'calculateQualityScore and mapQualityScoreToTier enforce documented weights and caps',
      () {
        expect(
          DiaryEntryModel.calculateQualityScore(
            wordCount: 0,
            attachmentCount: 0,
          ),
          0,
        );
        expect(DiaryEntryModel.mapQualityScoreToTier(0), 'insufficient');

        final maxScore = DiaryEntryModel.calculateQualityScore(
          wordCount: 120,
          attachmentCount: 5,
          hasQnA: true,
          answeredQnACount: 5,
          linkedItemsCount: 10,
          sentimentScore: 0.9,
        );
        // 40 (words) + 25 (media) + 20 (QnA) + 15 capped (links+sentiment) = 100
        expect(maxScore, 100);
        expect(DiaryEntryModel.mapQualityScoreToTier(maxScore), 'exceptional');
        expect(DiaryEntryModel.mapQualityScoreToTier(70), 'strong');
        expect(DiaryEntryModel.mapQualityScoreToTier(50), 'good');
        expect(DiaryEntryModel.mapQualityScoreToTier(35), 'fair');
        expect(DiaryEntryModel.mapQualityScoreToTier(20), 'poor');
      },
    );

    test(
      'evaluateRewards & recalculateRewards produce clamped points, rating [1..5], progress [0..100]',
      () {
        final res = DiaryEntryModel.evaluateRewards(
          hasContent: true,
          wordCount: 90,
          attachmentCount: 2,
          linkedItemsCount: 2,
          sentimentScore: 0.8,
          consistencyScore: 100.0,
          hasQnA: true,
          answeredQnACount: 4,
        );
        expect(res['pointsEarned'], isA<int>());
        expect(res['qualityScore'], 95);
        expect(res['submissionQuality'], 'exceptional');
        expect(res['rating'], inInclusiveRange(1.0, 5.0));
        expect(res['progress'], inInclusiveRange(0, 100));

        final baseEntry = DiaryEntryModel(
          id: 'eval-1',
          userId: 'u-1',
          entryDate: DateTime.now(),
          content: DiaryContent(
            feedbackText: List.filled(45, 'reflection').join(' '),
          ),
          mood: DiaryMood(rating: 8, label: 'Good', score: 0.75, emoji: '😊'),
          attachments: [
            DiaryAttachment(type: 'image', url: 'u-1/eval-1/a.png'),
          ],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        final evaluated = baseEntry.recalculateRewards(customConsistency: 80.0);
        expect(evaluated.metadata?.pointsEarned, greaterThan(0));
        expect(evaluated.metadata?.consistencyScore, 80.0);
        expect(evaluated.metadata?.qualityScore, greaterThan(0));
      },
    );

    test('isLocked returns true for past dates and false for today', () {
      final now = DateTime.now();
      final yesterday = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(days: 1));
      final today = DateTime(now.year, now.month, now.day);

      final lockedEntry = DiaryEntryModel(
        id: 'lock-1',
        userId: 'u-1',
        entryDate: yesterday,
        createdAt: yesterday,
        updatedAt: yesterday,
      );
      final openEntry = DiaryEntryModel(
        id: 'open-1',
        userId: 'u-1',
        entryDate: today,
        createdAt: today,
        updatedAt: today,
      );

      expect(lockedEntry.isLocked, isTrue);
      expect(openEntry.isLocked, isFalse);
      expect(openEntry.getCardGradient(isDarkMode: false), isA<List<Color>>());
    });
  });

  group('DiaryAIService & DiaryNotificationService Unit Tests', () {
    test(
      'getInstantQuestions generates weekend, early-week, and mid-week sets cleanly',
      () {
        // Saturday -> weekend questions
        final saturday = DateTime(2026, 11, 21);
        final weekendQ = DiaryAIService.getInstantQuestions(date: saturday);
        expect(weekendQ.length, 5);
        expect(weekendQ.first.isMCQ, isTrue);
        expect(weekendQ.first.optionsList.length, 4);

        // Monday -> early-week questions
        final monday = DateTime(2026, 11, 23);
        final mondayQ = DiaryAIService.getInstantQuestions(date: monday);
        expect(mondayQ.length, 5);
        expect(mondayQ.last.isShortAnswer, isTrue);

        // Wednesday -> mid-week questions
        final wednesday = DateTime(2026, 11, 25);
        final midQ = DiaryAIService.getInstantQuestions(date: wednesday);
        expect(midQ.length, 5);
      },
    );

    test(
      'getRefreshedInstantQuestions rotates non-repeating goal/task-aware questions across refreshes',
      () {
        final date = DateTime(2026, 12, 1);
        final goals = [
          {'id': 'g1', 'title': 'Ship Production Release'},
        ];
        final tasks = [
          {'id': 't1', 'title': 'Write Integration Tests'},
        ];

        final initial = DiaryAIService.getInstantQuestions(date: date);
        final refresh1 = DiaryAIService.getRefreshedInstantQuestions(
          date: date,
          variation: 1,
          count: 6,
          linkedGoals: goals,
          linkedTasks: tasks,
          excludeQuestions: initial.map((q) => q.question).toList(),
        );
        final refresh2 = DiaryAIService.getRefreshedInstantQuestions(
          date: date,
          variation: 2,
          count: 6,
          linkedGoals: goals,
          linkedTasks: tasks,
          excludeQuestions: [
            ...initial.map((q) => q.question),
            ...refresh1.map((q) => q.question),
          ],
        );

        expect(refresh1.length, 6);
        expect(refresh2.length, 6);
        expect(
          refresh1.any((q) => q.question.contains('Ship Production Release')),
          isTrue,
        );
        expect(
          refresh1
              .map((q) => q.question)
              .toSet()
              .intersection(initial.map((q) => q.question).toSet()),
          isEmpty,
        );
        expect(
          refresh2
              .map((q) => q.question)
              .toSet()
              .intersection(refresh1.map((q) => q.question).toSet()),
          isEmpty,
        );
      },
    );

    test(
      'DiaryAIService normalizes multiple_choice, pipe-separated options, and filters duplicates safely',
      () {
        final ai = DiaryAIService();
        final normalized = ai.parseAndNormalizeQuestionsForTest(
          jsonEncode([
            {
              'qna_number': null,
              'type': 'multiple_choice',
              'question': 'How focused were you today?',
              'options': ['Laser sharp', 'Steady', 'Scattered', 'Drained'],
              'answer': null,
            },
            {
              'qna_number': 2,
              'type': 'MCQ',
              'question': 'What shaped your energy?',
              'options': 'Sleep|Exercise|Nutrition|Focus blocks',
              'answer': '',
            },
            {
              'qna_number': 3,
              'type': 'mcq',
              // Too few options -> safely promoted to short_answer instead of crashing
              'question': 'What is one lesson from today?',
              'options': ['Single item'],
            },
            {
              'qna_number': 4,
              'type': 'short_answer',
              'question': 'Duplicate question',
            },
          ]),
          excludeQuestions: ['Duplicate question'],
        );

        expect(normalized.length, 3);
        expect(normalized[0]['type'], 'mcq');
        expect(
          normalized[0]['options'],
          'Laser sharp|Steady|Scattered|Drained',
        );
        expect(normalized[1]['type'], 'mcq');
        expect(
          normalized[1]['options'],
          'Sleep|Exercise|Nutrition|Focus blocks',
        );
        expect(normalized[2]['type'], 'short_answer');
        expect(normalized[2].containsKey('options'), isFalse);
      },
    );

    test(
      'DiaryNotificationService rejects empty userId and non-positive streaks without throwing',
      () async {
        SharedPreferences.setMockInitialValues({});
        final service = DiaryNotificationService();
        await service.scheduleReminders('');
        await service.scheduleReminders('   ');
        await service.cancelTodayReminders('');
        await service.triggerStreakNotification('', 7);
        await service.triggerStreakNotification('u-1', 0);
        await service.cancelAllNotifications('');
      },
    );

    test(
      'nextVariationSeed + excludeRecent produce fresh non-repeating questions across consecutive openings',
      () {
        final date = DateTime(2026, 12, 1);
        final first = DiaryAIService.getRefreshedInstantQuestions(
          date: date,
          variation: DiaryAIService.nextVariationSeed(),
          count: 5,
          excludeRecent: true,
        );
        DiaryAIService.recordShownQuestions(first.map((q) => q.question));

        final second = DiaryAIService.getRefreshedInstantQuestions(
          date: date,
          variation: DiaryAIService.nextVariationSeed(),
          count: 5,
          excludeRecent: true,
        );

        expect(first.length, 5);
        expect(second.length, 5);
        expect(
          second
              .map((q) => q.question)
              .toSet()
              .intersection(first.map((q) => q.question).toSet()),
          isEmpty,
        );
      },
    );

    test(
      'AiResponseModel preserves isOfflineFallback JSON round-trip and defaults to false',
      () {
        final ts = DateTime.utc(2026, 12, 2, 1, 0);
        final fallback = AiResponseModel(
          isSuccess: true,
          response: '[]',
          totalTokens: 12,
          provider: AIProvider.mempalace,
          processingTime: const Duration(milliseconds: 45),
          isOfflineFallback: true,
          timestamp: ts,
        );

        final jsonMap = fallback.toJson();
        expect(jsonMap['isOfflineFallback'], isTrue);
        final decoded = AiResponseModel.fromJson(jsonMap);
        expect(decoded.isOfflineFallback, isTrue);
        expect(decoded.provider, AIProvider.mempalace);

        final legacyJson = Map<String, dynamic>.from(jsonMap)
          ..remove('isOfflineFallback');
        final decodedLegacy = AiResponseModel.fromJson(legacyJson);
        expect(decodedLegacy.isOfflineFallback, isFalse);
      },
    );

    test(
      'DiaryAIService treats MemPalace offline fallback as non-cloud and rotates fallback questions without repeats',
      () {
        final memPalaceOfflineFallback = AiResponseModel(
          isSuccess: true,
          response: '[]',
          totalTokens: 10,
          provider: AIProvider.mempalace,
          processingTime: const Duration(milliseconds: 20),
          isOfflineFallback: true,
        );
        final realCloudResponse = AiResponseModel(
          isSuccess: true,
          response: '[]',
          totalTokens: 80,
          provider: AIProvider.novaOnline,
          processingTime: const Duration(milliseconds: 420),
          isOfflineFallback: false,
        );
        final localOfflineResponse = AiResponseModel(
          isSuccess: true,
          response: '[]',
          totalTokens: 0,
          provider: AIProvider.localOffline,
          processingTime: const Duration(milliseconds: 5),
        );

        expect(
          DiaryAIService.isRealAiResponse(memPalaceOfflineFallback),
          isFalse,
        );
        expect(DiaryAIService.isRealAiResponse(localOfflineResponse), isFalse);
        expect(DiaryAIService.isRealAiResponse(realCloudResponse), isTrue);

        final service = DiaryAIService();
        final date = DateTime(2026, 12, 2);
        final batch1 = service.buildFallbackQuestionsForTest(
          date: date,
          count: 5,
          variation: DiaryAIService.nextVariationSeed(),
          linkedGoals: const [],
          linkedTasks: const [],
        );
        DiaryAIService.recordShownQuestions(
          batch1.map((q) => q['question'] ?? ''),
        );

        final batch2 = service.buildFallbackQuestionsForTest(
          date: date,
          count: 5,
          variation: DiaryAIService.nextVariationSeed(),
          linkedGoals: const [],
          linkedTasks: const [],
        );

        expect(batch1.length, 5);
        expect(batch2.length, 5);
        expect(
          batch2
              .map((q) => q['question'])
              .toSet()
              .intersection(batch1.map((q) => q['question']).toSet()),
          isEmpty,
        );
      },
    );

    test(
      'NovaOfflineEngine generates structured Diary Insights & Sentiment JSON cleanly without returning questions array',
      () {
        final engine = NovaOfflineEngine();
        final insightsRaw = engine.generateContextualFallback(
          taskCategory: NovaTaskCategory.reflectionCoach,
          prompt:
              'Perform an elite behavioral and cognitive analysis.\nDiary Content:\nFocused session.\n- Ship v2.0\n"goal_alignment" "primary_emotions"',
        );
        final decodedInsights = jsonDecode(insightsRaw);
        expect(decodedInsights, isA<Map<String, dynamic>>());
        expect(decodedInsights['summary'], isNotEmpty);
        expect(decodedInsights['strengths'], isA<List>());
        expect(decodedInsights['goal_alignment'], isA<List>());

        final sentimentRaw = engine.generateContextualFallback(
          taskCategory: NovaTaskCategory.strictJudge,
          prompt:
              'Analyze the emotional tone and sentiment of this text. "emotional_state"\nText:\nFelt grateful and focused today.',
        );
        final decodedSentiment = jsonDecode(sentimentRaw);
        expect(decodedSentiment, isA<Map<String, dynamic>>());
        expect(decodedSentiment['score'], isA<num>());
        expect(decodedSentiment['emotional_state'], isNotEmpty);
      },
    );
  });
}
