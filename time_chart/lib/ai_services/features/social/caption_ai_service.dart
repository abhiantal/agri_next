// FILE: lib/features/social/services/caption_ai_service.dart

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';

class _ItemDetails {
  final String title;
  final String category;
  final String progressSummary;
  final String contextDetails;
  final List<String> fallbackTags;

  _ItemDetails({
    required this.title,
    required this.category,
    required this.progressSummary,
    required this.contextDetails,
    required this.fallbackTags,
  });
}

class CaptionAIService {
  static final CaptionAIService _instance = CaptionAIService._internal();
  factory CaptionAIService() => _instance;
  CaptionAIService._internal();

  final UniversalAIService _aiService = UniversalAIService();
  final TokenManagerService _tokenManager = TokenManagerService();

  /// Generates a professional, high-impact caption with relevant hashtags
  /// tailored directly to the specific task, goal, bucket, or diary item.
  Future<String?> generatePostCaption({
    required String userId,
    required String postType,
    required dynamic item,
  }) async {
    try {
      final details = _extractDetails(postType, item);

      // Check connectivity
      bool hasInternet = true;
      try {
        final connectivity = await Connectivity().checkConnectivity();
        hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      } catch (_) {
        hasInternet = true;
      }
      if (!hasInternet) {
        logI(
          'Device offline; using intelligent deterministic caption generator',
        );
        AppSnackbar.warning(
          'No Internet Connection',
          description: 'Generating on-device offline caption.',
        );
        return _buildDeterministicCaption(details, postType);
      }

      // Check token quota
      final canUse = await _tokenManager.canUseTokens(
        userId,
        500,
        showSnackbar: false,
      );
      if (!canUse) {
        logW(
          '⚠️ AI Token quota exhausted for caption generation. Using local fallback.',
        );
        return _buildDeterministicCaption(details, postType);
      }

      final prompt =
          '''
Create an inspiring 2-sentence social media post caption celebrating this completed achievement, followed by 3 to 5 curated hashtags on a new line.

Milestone Details:
- Title: "${details.title}"
- Type: ${_formatPostType(postType)}
- Category: ${details.category}
- Progress: ${details.progressSummary}
- Details: ${details.contextDetails}

Rules:
- Exactly 2 powerful, punchy sentences celebrating discipline, focus, and compound momentum.
- Followed by 3 to 5 relevant hashtags on a new line.
- Total length under 260 characters.
- Output ONLY the final caption text and hashtags. Do not include intro remarks, thinking process, quotes, or headers.

Example output:
Executed today's focus goals with relentless consistency. Daily discipline is the foundation of compound momentum.

#DailyWin #Discipline #DeepWork #TimeChart
''';

      final systemPrompt = '''
You are the elite copywriter for TimeChart high-achievers.
Produce ONLY the final publish-ready social post caption with hashtags.
CRITICAL MANDATES:
- NEVER output reasoning, scratchpads, planning, or thought processes.
- NEVER write "Let's craft", "We need to", "Sentence 1:", "Thinking Process:", or draft notes.
- NEVER repeat or quote the instructions.
- Start IMMEDIATELY with the very first word of the caption.
''';

      final result = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.highVolumeFast,
        contextType: AiConstants.contextGeneration,
        aiUsageSource: 'post_caption_generation',
        sourceTable: _mapSourceTable(postType),
        maxTokens: 500,
        temperature: 0.6,
        allowOfflineFallback: true,
      );

      if (result.isSuccess && result.response.trim().isNotEmpty) {
        final cleanCaption = _cleanCaption(result.response);
        if (_isValidCaption(cleanCaption)) {
          logI(
            '✅ Successfully generated AI post caption with hashtags: "$cleanCaption"',
          );
          return cleanCaption;
        } else {
          final preview = result.response.length > 100
              ? '${result.response.substring(0, 100)}...'
              : result.response;
          logW(
            '⚠️ AI response could not be validated (raw: "$preview"). Using deterministic fallback.',
          );
          return _buildDeterministicCaption(details, postType);
        }
      }

      return _buildDeterministicCaption(details, postType);
    } catch (e, stackTrace) {
      logE(
        '❌ Error generating post caption: $e',
        error: e,
        stackTrace: stackTrace,
      );
      final details = _extractDetails(postType, item);
      return _buildDeterministicCaption(details, postType);
    }
  }

  _ItemDetails _extractDetails(String postType, dynamic item) {
    if (item is DayTaskModel) {
      final taskName = item.aboutTask.taskName;
      final category = item.categoryType.isNotEmpty
          ? item.categoryType
          : 'Productivity';
      final progress = '${item.metadata.progress}% complete';
      final status = item.indicators.status.isNotEmpty
          ? item.indicators.status
          : 'Active';
      final desc =
          (item.aboutTask.taskDescription != null &&
              item.aboutTask.taskDescription!.isNotEmpty)
          ? item.aboutTask.taskDescription!
          : 'Task execution completed';

      return _ItemDetails(
        title: taskName,
        category: category,
        progressSummary:
            '$progress (Status: $status, Rating: ${item.metadata.rating}/5)',
        contextDetails: desc,
        fallbackTags: [
          '#DailyWin',
          '#DisciplineOverMotivation',
          '#DeepWork',
          '#${_formatTag(category)}',
          '#TimeChart',
        ],
      );
    }

    if (item is WeekTaskModel) {
      final taskName = item.aboutTask?.taskName ?? 'Weekly Task';
      final category = item.categoryType ?? 'DeepWork';
      final totalDays = item.timeline?.totalDays ?? 7;
      final completedDays = item.summary.completedDays;
      final progress = '${item.summary.progress}% complete';

      return _ItemDetails(
        title: taskName,
        category: category,
        progressSummary: '$progress ($completedDays/$totalDays days completed)',
        contextDetails:
            item.aboutTask?.taskDescription ?? 'Weekly target discipline',
        fallbackTags: [
          '#WeeklyMilestone',
          '#ConsistencyWins',
          '#CompoundGrowth',
          '#${_formatTag(category)}',
          '#TimeChart',
        ],
      );
    }

    if (item is LongGoalModel) {
      final title = item.title ?? 'Long Goal';
      final category = item.categoryType ?? 'StrategicGoal';
      final progress =
          '${item.metadata?.overallStats?.totalProgress ?? 0}% completed';

      return _ItemDetails(
        title: title,
        category: category,
        progressSummary: progress,
        contextDetails:
            item.description?.toString() ?? 'Strategic milestone in motion',
        fallbackTags: [
          '#GoalCrusher',
          '#StrategicExecution',
          '#LongTermVision',
          '#${_formatTag(category)}',
          '#TimeChart',
        ],
      );
    }

    if (item is BucketModel) {
      final title = item.title;
      final category =
          (item.categoryType != null && item.categoryType!.isNotEmpty)
          ? item.categoryType!
          : 'LifeMilestone';
      final doneCount = item.checklist.where((c) => c.done).length;
      final totalCount = item.checklist.length;
      final progress = item.isCompleted
          ? 'Completed'
          : '${item.metadata.progress.toInt()}% complete ($doneCount/$totalCount items)';

      return _ItemDetails(
        title: title,
        category: category,
        progressSummary: progress,
        contextDetails: item.details.description.isNotEmpty
            ? item.details.description
            : 'Life bucket list accomplishment',
        fallbackTags: [
          '#BucketListUnlocked',
          '#LifeMilestone',
          '#DreamToReality',
          '#${_formatTag(category)}',
          '#TimeChart',
        ],
      );
    }

    if (item is DiaryEntryModel) {
      final title = item.title ?? 'Daily Reflection';
      final mood = item.mood?.label ?? 'Reflective';
      final snippet = item.content?.feedbackText ?? '';
      final cleanSnippet = snippet.length > 80
          ? '${snippet.substring(0, 80)}...'
          : snippet;

      return _ItemDetails(
        title: title,
        category: mood,
        progressSummary: 'Daily chronicle recorded (Mood: $mood)',
        contextDetails: cleanSnippet.isNotEmpty
            ? cleanSnippet
            : 'Mindful self-awareness and productivity journaling',
        fallbackTags: [
          '#DailyReflection',
          '#MindfulGrowth',
          '#SelfMastery',
          '#Clarity',
          '#TimeChart',
        ],
      );
    }

    if (item is Map) {
      final title =
          item['title'] ??
          item['task_name'] ??
          item['name'] ??
          'Task Milestone';
      final category = item['category'] ?? item['category_type'] ?? 'General';
      final progress = item['progress'] != null
          ? '${item['progress']}% complete'
          : 'Milestone logged';

      return _ItemDetails(
        title: title.toString(),
        category: category.toString(),
        progressSummary: progress,
        contextDetails:
            item['description']?.toString() ?? 'Disciplined progress update',
        fallbackTags: [
          '#MilestoneAchieved',
          '#FocusAndExecution',
          '#HighAgency',
          '#${_formatTag(category.toString())}',
          '#TimeChart',
        ],
      );
    }

    // Default generic
    final title = item?.toString() ?? 'Daily Achievement';
    return _ItemDetails(
      title: title,
      category: 'Productivity',
      progressSummary: 'Target reached',
      contextDetails: 'Dedicated personal progress',
      fallbackTags: ['#DisciplineInMotion', '#DailyProgress', '#TimeChart'],
    );
  }

  String _buildDeterministicCaption(_ItemDetails details, String postType) {
    final tags = details.fallbackTags.join(' ');

    switch (postType) {
      case 'day_task':
        return 'Executed on "${details.title}" with unwavering discipline (${details.progressSummary}). Consistency is the foundation of compound momentum.\n\n$tags';
      case 'weekly_task':
        return 'Locked in another weekly milestone for "${details.title}"—${details.progressSummary}. Showing up every single scheduled day creates real transformation.\n\n$tags';
      case 'long_goal':
        return 'Strategic progress on "${details.title}": currently at ${details.progressSummary}. Relentless execution over long horizons always wins.\n\n$tags';
      case 'bucket_model':
        return 'Checked off "${details.title}" from the bucket list—a deliberate milestone that turned shared ambition into concrete reality.\n\n$tags';
      case 'diary_entry':
        return 'Documented key insights on "${details.title}". Self-awareness and structured reflection are the greatest catalysts for growth.\n\n$tags';
      default:
        return 'Milestone accomplished: "${details.title}". Progress is built on quiet, consistent daily execution.\n\n$tags';
    }
  }

  bool _isValidCaption(String text) {
    if (text.isEmpty || text.length < 20) return false;
    final lower = text.toLowerCase();
    // Reject only if the text is pure meta-commentary that could not be stripped
    if (lower.startsWith('thinking process') ||
        lower.startsWith('thought process') ||
        lower.startsWith('<think>') ||
        lower.startsWith("let's craft") ||
        lower.startsWith('we need to craft')) {
      return false;
    }
    // Must contain normal letters and sentences
    return text.contains(RegExp(r'[a-zA-Z]'));
  }

  String _cleanCaption(String response) {
    var text = response.trim();

    // 1. Remove reasoning / think tags (<think>...</think>, <thought>...</thought>, <reasoning>...)
    text = text
        .replaceAll(
          RegExp(r'<think>[\s\S]*?<\/think>', caseSensitive: false),
          '',
        )
        .trim();
    text = text
        .replaceAll(
          RegExp(r'<thought>[\s\S]*?<\/thought>', caseSensitive: false),
          '',
        )
        .trim();
    text = text
        .replaceAll(
          RegExp(r'<reasoning>[\s\S]*?<\/reasoning>', caseSensitive: false),
          '',
        )
        .trim();

    // In case thinking tag wasn't closed before max tokens
    if (text.toLowerCase().startsWith('<think>') ||
        text.toLowerCase().startsWith('<thought>')) {
      final closeIdx = text.indexOf('>');
      if (closeIdx != -1) text = text.substring(closeIdx + 1).trim();
    }

    // 2. Remove markdown code blocks
    text = text
        .replaceAll('```json', '')
        .replaceAll('```markdown', '')
        .replaceAll('```', '')
        .trim();

    // 3. Extract final caption if explicit marker exists
    final markerPatterns = [
      RegExp(
        r'(?:final\s+caption|caption|publish-ready\s+caption|post)\s*:\s*',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:here\s+is\s+(?:the|a)\s+caption)\s*:\s*',
        caseSensitive: false,
      ),
    ];
    for (final pattern in markerPatterns) {
      final matches = pattern.allMatches(text).toList();
      if (matches.isNotEmpty) {
        final lastMatch = matches.last;
        final candidate = text.substring(lastMatch.end).trim();
        if (candidate.length > 20) {
          text = candidate;
          break;
        }
      }
    }

    // 4. Handle "Thinking Process:" or "Thought:" or "Draft:" blocks without XML tags
    if (text.toLowerCase().contains('thinking process') ||
        text.toLowerCase().contains('thought process') ||
        text.toLowerCase().startsWith('thought:') ||
        text.toLowerCase().startsWith('thinking:')) {
      final hashtagIndex = text.lastIndexOf('#');
      if (hashtagIndex != -1) {
        final lines = text.split('\n');
        final meaningfulLines = <String>[];
        bool inThinking = false;

        for (final line in lines) {
          final trimmed = line.trim();
          final lower = trimmed.toLowerCase();
          if (lower.startsWith('thinking') ||
              lower.startsWith('thought:') ||
              lower.startsWith('*thinking') ||
              lower.startsWith('analysis:') ||
              lower.startsWith('draft:') ||
              lower.startsWith('we need to') ||
              lower.startsWith("let's craft") ||
              lower.startsWith('sentence 1:') ||
              lower.startsWith('sentence 2:')) {
            inThinking = true;
            if (lower.startsWith('sentence 1:') ||
                lower.startsWith('sentence 2:')) {
              final colonIdx = trimmed.indexOf(':');
              if (colonIdx != -1) {
                final sentence = trimmed.substring(colonIdx + 1).trim();
                if (sentence.isNotEmpty) meaningfulLines.add(sentence);
              }
            }
            continue;
          }
          if (trimmed.startsWith('#')) {
            inThinking = false;
            meaningfulLines.add(trimmed);
            continue;
          }
          if (trimmed.isEmpty) {
            inThinking = false;
            continue;
          }
          if (!inThinking && trimmed.length > 10) {
            meaningfulLines.add(trimmed);
          }
        }
        if (meaningfulLines.isNotEmpty) {
          text = meaningfulLines.join('\n\n').trim();
        }
      }
    }

    // 5. Clean up "Sentence 1: ... Sentence 2: ..." if present
    if (text.contains('Sentence 1:') || text.contains('Sentence 2:')) {
      final s1Match = RegExp(
        r'Sentence\s*1:\s*(.*?)(?=Sentence\s*2:|\n\n|#|$)',
        dotAll: true,
      ).firstMatch(text);
      final s2Match = RegExp(
        r'Sentence\s*2:\s*(.*?)(?=\n\n|#|$)',
        dotAll: true,
      ).firstMatch(text);
      final hashMatch = RegExp(r'(#\w+[\s#\w]*)').firstMatch(text);

      final s1 =
          s1Match
              ?.group(1)
              ?.replaceAll(
                RegExp(r'Sentence length:.*', caseSensitive: false),
                '',
              )
              .trim() ??
          '';
      final s2 =
          s2Match
              ?.group(1)
              ?.replaceAll(
                RegExp(r'Sentence length:.*', caseSensitive: false),
                '',
              )
              .trim() ??
          '';
      final tags = hashMatch?.group(1)?.trim() ?? '';

      if (s1.isNotEmpty) {
        text =
            [s1, if (s2.isNotEmpty) s2].join(' ') +
            (tags.isNotEmpty ? '\n\n$tags' : '');
      }
    }

    // 6. Remove conversational intros / conversational filler at the start
    final badStartPrefixes = [
      RegExp(
        r"^here('s|\s+is)\s+(a|the)?\s*(caption|post)?:\s*",
        caseSensitive: false,
      ),
      RegExp(r"^sure[!,.]?\s*(here('s|\s+is).*)?:\s*", caseSensitive: false),
      RegExp(r"^certainly[!,.]?\s*:\s*", caseSensitive: false),
      RegExp(r"^let's\s+craft\s+[^:]*:\s*", caseSensitive: false),
      RegExp(r"^we\s+need\s+to\s+[^:]*:\s*", caseSensitive: false),
      RegExp(r"^(post\s+caption|caption|output)\s*:\s*", caseSensitive: false),
    ];
    for (final reg in badStartPrefixes) {
      text = text.replaceFirst(reg, '').trim();
    }

    // 7. Strip enclosing quotes if model wrapped everything in ""
    if (text.startsWith('"') && text.endsWith('"') && text.length > 2) {
      text = text.substring(1, text.length - 1).trim();
    }

    // 8. Normalise excessive blank lines and sanitize into clean human language
    text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();

    return AiMarkdownCleaner.clean(text);
  }

  String _formatPostType(String postType) {
    switch (postType) {
      case 'day_task':
        return 'Day Task';
      case 'weekly_task':
        return 'Weekly Task';
      case 'long_goal':
        return 'Long Goal';
      case 'bucket_model':
        return 'Bucket List Item';
      case 'diary_entry':
        return 'Diary Reflection';
      default:
        return postType;
    }
  }

  String _mapSourceTable(String postType) {
    switch (postType) {
      case 'day_task':
        return 'day_tasks';
      case 'weekly_task':
        return 'weekly_tasks';
      case 'long_goal':
        return 'long_goals';
      case 'bucket_model':
        return 'bucket_models';
      case 'diary_entry':
        return 'diary_entries';
      default:
        return 'social_posts';
    }
  }

  String _formatTag(String? text) {
    if (text == null) return 'Productivity';
    final alphanumeric = text.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    return alphanumeric.isNotEmpty ? alphanumeric : 'Productivity';
  }
}
