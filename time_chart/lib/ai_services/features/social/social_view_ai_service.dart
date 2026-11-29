// lib/ai_services/features/social/social_view_ai_service.dart
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

/// Elite AI service dedicated to the Social View Model & Profile Telemetry.
/// Powers dual-perspective intelligence:
/// 1. Deep Creator Studio Audits & algorithmic growth vectors (for profile owners).
/// 2. Community Pulse & Creator Spotlights (for viewers and community discovery).
class SocialViewAIService {
  static final SocialViewAIService _instance = SocialViewAIService._internal();
  factory SocialViewAIService() => _instance;
  SocialViewAIService._internal();

  final UniversalAIService _aiService = UniversalAIService();
  final TokenManagerService _tokenManager = TokenManagerService();

  // In-memory cache with 1-hour TTL per user ID
  final Map<String, (NovaProfileAiInsight, DateTime)> _insightCache = {};

  /// Generates a comprehensive Creator Studio AI Audit for the profile owner.
  Future<NovaProfileAiInsight> generateCreatorStudioAudit({
    required ProfileAnalyticsData data,
    String? currentUserId,
    bool forceRefresh = false,
  }) async {
    final effectiveUserId = currentUserId ?? data.userId;
    final cacheKey = 'creator_${data.userId}';
    final cached = _insightCache[cacheKey];
    if (!forceRefresh && cached != null) {
      if (DateTime.now().difference(cached.$2) < const Duration(hours: 1)) {
        return cached.$1;
      }
    }

    // 1. Connectivity Check
    bool hasInternet = true;
    try {
      final connectivity = await Connectivity().checkConnectivity();
      hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      hasInternet = true;
    }

    if (!hasInternet) {
      logI(
        'SocialViewAIService: Device offline; generating deterministic creator audit',
      );
      AppSnackbar.warning(
        'No Internet Connection',
        description: 'Generating on-device creator audit.',
      );
      final fallback = _buildDeterministicCreatorAudit(data);
      _insightCache[cacheKey] = (fallback, DateTime.now());
      return fallback;
    }

    // 2. Token Quota Check
    final canUse = await _tokenManager.canUseTokens(
      effectiveUserId,
      600,
      showSnackbar: false,
    );

    if (!canUse) {
      logW(
        'SocialViewAIService: Token quota low; using deterministic creator intelligence',
      );
      final fallback = _buildDeterministicCreatorAudit(data);
      _insightCache[cacheKey] = (fallback, DateTime.now());
      return fallback;
    }

    try {
      final prompt =
          '''
Analyze this creator's profile telemetry and generate an executive Creator Studio Audit.

Creator Metrics:
- Creator: "${data.userName}"
- Total Views: ${data.totalViews} (Reels: ${data.reelsViews}, Posts: ${data.postsViews})
- Total Content Count: ${data.totalPosts} posts, ${data.totalReels} reels, ${data.totalStories} stories
- Total Engagement: ${data.totalReactions} reactions, ${data.totalComments} comments, ${data.totalShares} shares
- Average Engagement Rate: ${data.avgEngagementRate.toStringAsFixed(1)}%
- Virality Score: ${data.viralityScore.toStringAsFixed(1)} / 100 (${data.viralityTier.label})
- Recent 7D Views: ${data.views7d} (Today: ${data.viewsToday}, Yesterday: ${data.viewsYesterday})

Respond ONLY with valid JSON in this exact structure:
{
  "creatorHealthScore": 88,
  "viralityTrajectory": "Exponential Breakout",
  "executiveSummary": "Your short-form reels are driving 72% of total reach with exceptional comment depth. Focus on converting explore viewers into active followers.",
  "keyStrength": "High retention across short-form reels with top 5% comment velocity.",
  "growthGap": "Static image posts have a 25% lower engagement rate than video reels.",
  "goldenHourToPost": "6:30 PM - 8:30 PM",
  "actionableHacks": [
    "Repurpose top text insights into 15-second high-energy Reels with on-screen text.",
    "Pin an interactive question in comments within the first 10 minutes of publishing.",
    "Schedule primary posts during peak audience activity window (6:30 PM)."
  ],
  "benchmarkRating": "Top 8% Creator Category Velocity"
}
''';

      final systemPrompt = '''
You are Nova, the elite social media algorithm and creator telemetry AI for TimeChart.
Return ONLY raw valid JSON matching the schema requested. No markdown fences, no explanatory preamble, no extra notes.
''';

      final result = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.deepReasoning,
        contextType: AiConstants.contextGeneration,
        aiUsageSource: 'creator_studio_ai_audit',
        maxTokens: 600,
        temperature: 0.4,
        allowOfflineFallback: true,
      );

      if (result.isSuccess && result.response.trim().isNotEmpty) {
        final parsed = _parseAiJson(result.response);
        if (parsed != null) {
          final insight = NovaProfileAiInsight(
            creatorHealthScore:
                (parsed['creatorHealthScore'] as num?)?.toInt() ?? 85,
            viralityTrajectory:
                parsed['viralityTrajectory'] as String? ?? 'Compound Growth',
            executiveSummary:
                parsed['executiveSummary'] as String? ??
                'Your content maintains solid community momentum with consistent viewer retention.',
            keyStrength:
                parsed['keyStrength'] as String? ??
                'High viewer return rate on video content.',
            growthGap:
                parsed['growthGap'] as String? ??
                'Pacing in the first 3 seconds needs sharper hooks.',
            goldenHourToPost:
                parsed['goldenHourToPost'] as String? ?? '6:00 PM - 8:00 PM',
            actionableHacks:
                (parsed['actionableHacks'] as List?)
                    ?.map((e) => e.toString())
                    .toList() ??
                [
                  'Hook viewers in the first 3 seconds with a visual curiosity gap.',
                  'Reply to early comments to double thread visibility.',
                  'Maintain consistent publishing cadence during peak hours.',
                ],
            benchmarkRating:
                parsed['benchmarkRating'] as String? ??
                'Top 10% Category Velocity',
            communitySpotlight: '',
            audienceVibeTags: const [],
            generatedAt: DateTime.now(),
          );

          _insightCache[cacheKey] = (insight, DateTime.now());
          return insight;
        }
      }
    } catch (e) {
      logW(
        'SocialViewAIService: Failed to generate online audit, using fallback: $e',
      );
    }

    final fallback = _buildDeterministicCreatorAudit(data);
    _insightCache[cacheKey] = (fallback, DateTime.now());
    return fallback;
  }

  /// Generates an engaging Public Community Pulse & Creator Spotlight for viewers visiting this profile.
  Future<NovaProfileAiInsight> generatePublicCommunityPulse({
    required ProfileAnalyticsData data,
    String? currentUserId,
    bool forceRefresh = false,
  }) async {
    final cacheKey = 'public_${data.userId}';
    final cached = _insightCache[cacheKey];
    if (!forceRefresh && cached != null) {
      if (DateTime.now().difference(cached.$2) < const Duration(hours: 1)) {
        return cached.$1;
      }
    }

    // 1. Connectivity Check
    bool hasInternet = true;
    try {
      final connectivity = await Connectivity().checkConnectivity();
      hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      hasInternet = true;
    }

    if (!hasInternet) {
      AppSnackbar.warning(
        'No Internet Connection',
        description: 'Generating on-device community pulse.',
      );
      final fallback = _buildDeterministicPublicPulse(data);
      _insightCache[cacheKey] = (fallback, DateTime.now());
      return fallback;
    }

    try {
      final prompt =
          '''
Generate an engaging public community profile spotlight for this creator based on their public content volume:

Creator: "${data.userName}"
Total Views: ${data.totalViews} (Reels: ${data.reelsViews}, Posts: ${data.postsViews})
Total Published: ${data.totalPosts + data.totalReels} items
Reactions: ${data.totalReactions} | Comments: ${data.totalComments}
Virality Tier: ${data.viralityTier.label} (${data.viralityScore.toStringAsFixed(0)}/100)

Respond ONLY with valid JSON in this exact structure:
{
  "communitySpotlight": "${data.userName} is a high-momentum creator known for actionable timeboxing workflows and consistency sprints with an engaged community.",
  "viralityTrajectory": "${data.viralityTier.label} Creator",
  "audienceVibeTags": ["⚡ High-Impact Reels", "🔥 Active Community", "📈 Rapid Growth"]
}
''';

      final systemPrompt = '''
You are Nova, TimeChart's public social discovery AI.
Generate a concise, inspiring public creator spotlight. Return ONLY raw valid JSON. No markdown.
''';

      final result = await _aiService.generateResponse(
        prompt: prompt,
        systemPrompt: systemPrompt,
        taskCategory: NovaTaskCategory.highVolumeFast,
        contextType: AiConstants.contextGeneration,
        aiUsageSource: 'public_creator_spotlight',
        maxTokens: 300,
        temperature: 0.6,
        allowOfflineFallback: true,
      );

      if (result.isSuccess && result.response.trim().isNotEmpty) {
        final parsed = _parseAiJson(result.response);
        if (parsed != null) {
          final spotlight =
              parsed['communitySpotlight'] as String? ??
              '${data.userName} produces high-focus content with consistent community engagement.';
          final trajectory =
              parsed['viralityTrajectory'] as String? ??
              '${data.viralityTier.label} Creator';
          final vibeTags =
              (parsed['audienceVibeTags'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              ['⚡ High Impact', '💬 Active Discussion', '🔥 Trending'];

          final insight = NovaProfileAiInsight(
            creatorHealthScore: data.viralityScore.round().clamp(10, 100),
            viralityTrajectory: trajectory,
            executiveSummary: spotlight,
            keyStrength: 'Consistently engaging public content.',
            growthGap: '',
            goldenHourToPost: '',
            actionableHacks: const [],
            benchmarkRating: '${data.viralityTier.label} Tier',
            communitySpotlight: spotlight,
            audienceVibeTags: vibeTags,
            generatedAt: DateTime.now(),
          );

          _insightCache[cacheKey] = (insight, DateTime.now());
          return insight;
        }
      }
    } catch (e) {
      logW('SocialViewAIService: Public pulse error, using fallback: $e');
    }

    final fallback = _buildDeterministicPublicPulse(data);
    _insightCache[cacheKey] = (fallback, DateTime.now());
    return fallback;
  }

  // ============================================================
  // DETERMINISTIC HEURISTIC GENERATORS (Offline & High-Speed)
  // ============================================================

  NovaProfileAiInsight _buildDeterministicCreatorAudit(
    ProfileAnalyticsData data,
  ) {
    final reelsRatio = data.totalViews > 0
        ? (data.reelsViews / data.totalViews)
        : 0.0;
    final int score =
        ((data.viralityScore * 0.6) + (data.avgEngagementRate * 3.0) + 40)
            .round()
            .clamp(35, 98);

    String trajectory;
    String strength;
    String gap;
    String summary;
    List<String> hacks = [];

    if (score >= 80) {
      trajectory = 'Hyper-Velocity Compound 🚀';
      strength = reelsRatio > 0.5
          ? 'Reels are outperforming standard posts by ${(reelsRatio * 100).round()}% of total reach.'
          : 'High cross-feed viral velocity with remarkable comment density.';
      gap =
          'Ensure high-frequency viewers are actively guided into your community channels.';
      summary =
          'Your creator profile is experiencing top-tier momentum. Audience retention is solid and comment interaction signals algorithmic affinity.';
      hacks = [
        'Capitalize on top performing topics by releasing multi-part follow-up reels.',
        'Host an interactive community challenge in your next post to spike shares.',
        'Publish during peak student/creator hours (7:00 PM - 9:00 PM).',
      ];
    } else if (score >= 60) {
      trajectory = 'Steady Organic Growth 📈';
      strength =
          'Healthy engagement rate of ${data.avgEngagementRate.toStringAsFixed(1)}% with loyal returning viewers.';
      gap =
          'Discovery reach is currently dependent on existing followers rather than explore recommendations.';
      summary =
          'Consistent engagement baseline. Increasing video hook intrigue will expand discoverability to wider non-follower circles.';
      hacks = [
        'Include a bold visual text hook in the opening 2 seconds of every video post.',
        'Tag 3 to 5 hyper-targeted niche categories to train recommendation engines.',
        'Reply to early comments within the first 15 minutes of publishing.',
      ];
    } else {
      trajectory = 'Emerging Creator Baseline ⚡';
      strength =
          'Dedicated initial audience foundation with ${data.totalViews} total content views.';
      gap =
          'Early drop-off in video watch time limits automatic algorithmic promotion.';
      summary =
          'Foundational audience phase. Focus on concise 15-second Reels and punchy post captions to drive compound retention.';
      hacks = [
        'Keep short-form reels under 20 seconds to maximize 100% completion rate.',
        'End posts with an open, thought-provoking question to generate comment velocity.',
        'Publish at least 3 high-value reels weekly to train the explore algorithm.',
      ];
    }

    return NovaProfileAiInsight(
      creatorHealthScore: score,
      viralityTrajectory: trajectory,
      executiveSummary: summary,
      keyStrength: strength,
      growthGap: gap,
      goldenHourToPost: '6:30 PM - 8:30 PM IST',
      actionableHacks: hacks,
      benchmarkRating: score >= 80
          ? 'Top 5% Category Reach'
          : score >= 60
          ? 'Top 20% Category Reach'
          : 'Growing Creator Baseline',
      communitySpotlight: '',
      audienceVibeTags: const [],
      generatedAt: DateTime.now(),
    );
  }

  NovaProfileAiInsight _buildDeterministicPublicPulse(
    ProfileAnalyticsData data,
  ) {
    final bool hasHighReels = data.reelsViews > data.postsViews;
    final String spotlight = data.totalViews > 1000
        ? '${data.userName} is an active creator in the community with ${data.formattedTotalViews} total content views and high engagement fidelity.'
        : '${data.userName} shares focused personal achievements and productivity routines with their audience.';

    final tags = <String>[
      if (hasHighReels) '⚡ High-Impact Reels' else '📝 Deep Posts',
      if (data.totalReactions > 50)
        '🔥 Active Community'
      else
        '✨ Authentic Focus',
      if (data.viralityScore >= 50) '📈 Fast Rising' else '🎯 Goal Driven',
    ];

    return NovaProfileAiInsight(
      creatorHealthScore: data.viralityScore.round().clamp(20, 100),
      viralityTrajectory: '${data.viralityTier.label} Creator',
      executiveSummary: spotlight,
      keyStrength: 'Consistent creator footprint.',
      growthGap: '',
      goldenHourToPost: '',
      actionableHacks: const [],
      benchmarkRating: '${data.viralityTier.label} Tier',
      communitySpotlight: spotlight,
      audienceVibeTags: tags,
      generatedAt: DateTime.now(),
    );
  }

  Map<String, dynamic>? _parseAiJson(String text) {
    try {
      String clean = text.trim();
      if (clean.startsWith('```json')) {
        clean = clean.substring(7);
      } else if (clean.startsWith('```')) {
        clean = clean.substring(3);
      }
      if (clean.endsWith('```')) {
        clean = clean.substring(0, clean.length - 3);
      }
      clean = clean.trim();
      return jsonDecode(clean) as Map<String, dynamic>?;
    } catch (_) {
      return null;
    }
  }
}
