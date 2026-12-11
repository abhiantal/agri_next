// ============================================================
// FILE: lib/user_profile/services/profile_action_skills_ai_service.dart
// PURPOSE: Dedicated AI Service for Verified Action Skills & Expertise
// OPTIMIZATION:
//   - TokenManager quota estimation & verification
//   - Input truncation and deduplication (minimal tokens)
//   - NovaCacheEngine deterministic response caching (0 tokens on hit)
//   - SharedPreferences persistent local cache
//   - Offline rule-based fallback from real tasks & goals
// ============================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/services/nova_cache_engine.dart';
import 'package:time_chart/ai_services/services/token_manager_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

/// Model representing a verified skill earned from proof-of-action
class VerifiedActionSkill {
  final String title;
  final String badge;
  final bool isAi;
  final Color accentColor;
  final String category;

  const VerifiedActionSkill({
    required this.title,
    required this.badge,
    this.isAi = false,
    this.accentColor = const Color(0xFF6366F1),
    this.category = 'General',
  });

  Map<String, dynamic> toJson() => {
    'title': title,
    'badge': badge,
    'isAi': isAi,
    'colorHex': accentColor.toARGB32(),
    'category': category,
  };

  factory VerifiedActionSkill.fromJson(Map<String, dynamic> json) =>
      VerifiedActionSkill(
        title: json['title'] as String? ?? '',
        badge: json['badge'] as String? ?? 'Verified',
        isAi: json['isAi'] as bool? ?? false,
        accentColor: json['colorHex'] != null
            ? Color(json['colorHex'] as int)
            : const Color(0xFF6366F1),
        category: json['category'] as String? ?? 'General',
      );
}

class _SkillAggregator {
  final String name;
  int count = 0;
  int points = 0;
  bool isGoal;
  final Color accentColor;

  _SkillAggregator({
    required this.name,
    this.isGoal = false,
    required this.accentColor,
  });
}

class ProfileActionSkillsAIService {
  static final ProfileActionSkillsAIService _instance =
      ProfileActionSkillsAIService._internal();
  factory ProfileActionSkillsAIService() => _instance;
  ProfileActionSkillsAIService._internal();

  final UniversalAIService _aiService = UniversalAIService();
  final TokenManagerService _tokenManager = TokenManagerService();

  // ────────────────────────────────────────────────────────────
  // PERSISTENT CACHING
  // ────────────────────────────────────────────────────────────

  Future<List<VerifiedActionSkill>> getCachedSkills(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'verified_ai_skills_$userId';
      final raw = prefs.getString(key);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .map(
                (e) => VerifiedActionSkill.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .where((item) => item.title.isNotEmpty)
              .toList();
        }
      }
    } catch (e) {
      logE('Error loading cached verified skills: $e');
    }
    return [];
  }

  Future<void> saveSkillsToCache(
    String userId,
    List<VerifiedActionSkill> skills,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'verified_ai_skills_$userId';
      await prefs.setString(
        key,
        jsonEncode(skills.map((s) => s.toJson()).toList()),
      );
    } catch (e) {
      logE('Error saving verified skills to cache: $e');
    }
  }

  // ────────────────────────────────────────────────────────────
  // RULE-BASED EXTRACTION (Deterministic, 0 tokens, instant)
  // ────────────────────────────────────────────────────────────

  List<VerifiedActionSkill> extractSkillsFromCompletedActions({
    required List<LongGoalModel> completedGoals,
    required List<DayTaskModel> completedTasks,
    required List<WeekTaskModel> completedWeekTasks,
  }) {
    final Map<String, _SkillAggregator> aggregated = {};

    // 1. Long Goals (Milestone Achievements)
    for (final goal in completedGoals) {
      final raw =
          (goal.subTypes != null &&
              goal.subTypes!.trim().isNotEmpty &&
              goal.subTypes!.toLowerCase() != 'general')
          ? goal.subTypes!.trim()
          : (goal.categoryType != null &&
                goal.categoryType!.trim().isNotEmpty &&
                goal.categoryType!.toLowerCase() != 'general')
          ? goal.categoryType!.trim()
          : (goal.title != null && goal.title!.trim().isNotEmpty)
          ? goal.title!.trim()
          : '';
      final skill = formatSkillName(raw);
      if (skill.isNotEmpty) {
        final entry = aggregated.putIfAbsent(
          skill,
          () => _SkillAggregator(
            name: skill,
            isGoal: true,
            accentColor: const Color(0xFF6366F1),
          ),
        );
        entry.count += 1;
        entry.points += goal.totalPointsEarned;
        entry.isGoal = true;
      }
    }

    // 2. Day Tasks (Action Volume)
    for (final task in completedTasks) {
      final raw =
          (task.subTypes.trim().isNotEmpty &&
              task.subTypes.toLowerCase() != 'general')
          ? task.subTypes.trim()
          : (task.categoryType.trim().isNotEmpty &&
                task.categoryType.toLowerCase() != 'general')
          ? task.categoryType.trim()
          : '';
      final skill = formatSkillName(raw);
      if (skill.isNotEmpty) {
        final entry = aggregated.putIfAbsent(
          skill,
          () => _SkillAggregator(
            name: skill,
            isGoal: false,
            accentColor: const Color(0xFF06B6D4),
          ),
        );
        entry.count += 1;
        entry.points += task.metadata.pointsEarned;
      }
    }

    // 3. Weekly Sprints
    for (final sprint in completedWeekTasks) {
      final raw =
          (sprint.subTypes != null &&
              sprint.subTypes!.trim().isNotEmpty &&
              sprint.subTypes!.toLowerCase() != 'general')
          ? sprint.subTypes!.trim()
          : (sprint.categoryType != null &&
                sprint.categoryType!.trim().isNotEmpty &&
                sprint.categoryType!.toLowerCase() != 'general')
          ? sprint.categoryType!.trim()
          : '';
      final skill = formatSkillName(raw);
      if (skill.isNotEmpty) {
        final entry = aggregated.putIfAbsent(
          skill,
          () => _SkillAggregator(
            name: skill,
            isGoal: false,
            accentColor: const Color(0xFF8B5CF6),
          ),
        );
        entry.count += 1;
        entry.points += sprint.metadata?.netTotalPoints ?? 0;
      }
    }

    // If subTypes/categories are blank but tasks exist, extract skills from clean task names
    if (aggregated.isEmpty && completedTasks.isNotEmpty) {
      for (final task in completedTasks.take(5)) {
        final name = task.aboutTask.taskName.trim();
        if (name.isNotEmpty) {
          final skill = name.length > 20 ? '${name.substring(0, 18)}..' : name;
          final entry = aggregated.putIfAbsent(
            skill,
            () => _SkillAggregator(
              name: skill,
              isGoal: false,
              accentColor: const Color(0xFF10B981),
            ),
          );
          entry.count += 1;
        }
      }
    }

    final sortedEntries = aggregated.values.toList()
      ..sort((a, b) {
        final scoreA = (a.isGoal ? 100 : 0) + (a.count * 10) + a.points;
        final scoreB = (b.isGoal ? 100 : 0) + (b.count * 10) + b.points;
        return scoreB.compareTo(scoreA);
      });

    return sortedEntries.take(6).map((agg) {
      String badge;
      if (agg.isGoal) {
        badge = agg.points > 0 ? '+${agg.points} XP • Goal' : 'Milestone 100%';
      } else {
        badge =
            '${agg.count} ${agg.count == 1 ? 'Action' : 'Actions'} • Verified';
      }
      return VerifiedActionSkill(
        title: agg.name,
        badge: badge,
        isAi: false,
        accentColor: agg.accentColor,
      );
    }).toList();
  }

  // ────────────────────────────────────────────────────────────
  // NOVA AI SKILL IDENTIFICATION (Token-Optimized)
  // ────────────────────────────────────────────────────────────

  Future<List<VerifiedActionSkill>> identifySkillsWithAI({
    required String userId,
    required List<LongGoalModel> goals,
    required List<DayTaskModel> dayTasks,
    required List<WeekTaskModel> weekTasks,
  }) async {
    if (goals.isEmpty && dayTasks.isEmpty && weekTasks.isEmpty) {
      return [];
    }

    // 1. Truncate inputs to minimize prompt token usage
    final goalTitles = goals
        .map((g) => g.title?.trim() ?? '')
        .where((s) => s.isNotEmpty)
        .take(8)
        .map((s) => s.length > 50 ? s.substring(0, 50) : s)
        .toList();
    final taskNames = dayTasks
        .map((t) => t.aboutTask.taskName.trim())
        .where((s) => s.isNotEmpty)
        .take(12)
        .map((s) => s.length > 50 ? s.substring(0, 50) : s)
        .toList();
    final sprintNames = weekTasks
        .map((w) => w.aboutTask?.taskName?.trim() ?? '')
        .where((s) => s.isNotEmpty)
        .take(4)
        .map((s) => s.length > 50 ? s.substring(0, 50) : s)
        .toList();

    // 2. Check deterministic cache engine (0 tokens on hit)
    final cacheSignature =
        '${userId}_${goalTitles.join('_').hashCode}_${taskNames.join('_').hashCode}';
    final cacheKey = 'nova_profile_skills_$cacheSignature';
    final cached = NovaCacheEngine().get(cacheKey);

    if (cached != null) {
      try {
        final decoded = jsonDecode(cached.response);
        if (decoded is List) {
          logI(
            '⚡ ProfileActionSkillsAIService: Returning cached AI skills (0 tokens)',
          );
          final skills = decoded
              .map(
                (e) => VerifiedActionSkill.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ),
              )
              .toList();
          return skills;
        }
      } catch (_) {}
    }

    // 3. Settings & Connectivity check
    try {
      final aiSettings = SettingsProvider().ai;
      if (!aiSettings.enabled) {
        return extractSkillsFromCompletedActions(
          completedGoals: goals,
          completedTasks: dayTasks,
          completedWeekTasks: weekTasks,
        );
      }

      final connectivity = await Connectivity().checkConnectivity();
      final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      if (!hasInternet) {
        AppSnackbar.warning(
          'No Internet Connection',
          description: 'Generating on-device verified action skills.',
        );
        return extractSkillsFromCompletedActions(
          completedGoals: goals,
          completedTasks: dayTasks,
          completedWeekTasks: weekTasks,
        );
      }
    } catch (_) {}

    // 4. Token Quota Check
    if (userId.isNotEmpty) {
      final canUse = await _tokenManager.canUseTokens(userId, 280);
      if (!canUse) {
        logI(
          '⚠️ Token limit reached. Falling back to rule-based skill extraction.',
        );
        return extractSkillsFromCompletedActions(
          completedGoals: goals,
          completedTasks: dayTasks,
          completedWeekTasks: weekTasks,
        );
      }
    }

    // 5. Construct Compact Prompt
    final prompt =
        '''
Analyze these verified completed actions and goals achieved by the user:
Goals: ${goalTitles.isEmpty ? 'None' : goalTitles.join(' | ')}
Day Tasks: ${taskNames.isEmpty ? 'None' : taskNames.join(' | ')}
Sprints: ${sprintNames.isEmpty ? 'None' : sprintNames.join(' | ')}

Identify 3 to 5 real, concrete professional skills demonstrated by these completed tasks.
Return ONLY a valid JSON array of objects with the exact schema:
[
  {
    "title": "Short Skill Title (1-3 words)",
    "badge": "Verified badge (e.g. 'Verified 100%', 'Mastery', 'Top 5%', '10+ Actions')",
    "accent": "indigo"
  }
]
Allowed accents: indigo, emerald, cyan, amber, purple, rose.
DO NOT invent fictional skills. Extract solely what the user proved with their completed work. Output valid JSON ONLY.
''';

    final response = await _aiService.generateResponse(
      prompt: prompt,
      systemPrompt:
          'You are Nova AI Action Verification Engine. You analyze verified user proof-of-work and extract real action skills.',
      taskCategory: NovaTaskCategory.highVolumeFast,
      maxTokens: 280,
      temperature: 0.2,
      aiUsageSource: 'profile_verified_skills',
    );

    if (response.isSuccess && response.response.isNotEmpty) {
      final cleanText = response.response
          .replaceAll('```json', '')
          .replaceAll('```', '')
          .trim();
      try {
        final decoded = jsonDecode(cleanText);
        if (decoded is List) {
          final parsedSkills = <VerifiedActionSkill>[];
          for (final item in decoded) {
            if (item is Map) {
              final title = item['title']?.toString().trim() ?? '';
              final badge = item['badge']?.toString().trim() ?? 'Verified';
              final accentStr = item['accent']?.toString().trim() ?? 'indigo';
              if (title.isNotEmpty) {
                parsedSkills.add(
                  VerifiedActionSkill(
                    title: title,
                    badge: badge,
                    isAi: true,
                    accentColor: getAccentColor(accentStr),
                  ),
                );
              }
            }
          }

          if (parsedSkills.isNotEmpty) {
            // Save to persistent cache & memory cache
            await saveSkillsToCache(userId, parsedSkills);
            NovaCacheEngine().put(
              key: cacheKey,
              response: jsonEncode(
                parsedSkills.map((s) => s.toJson()).toList(),
              ),
              tokens: response.totalTokens,
            );
            return parsedSkills;
          }
        }
      } catch (e) {
        logE('Failed to parse AI skills response: $e');
      }
    }

    // Fallback to rule-based extraction
    return extractSkillsFromCompletedActions(
      completedGoals: goals,
      completedTasks: dayTasks,
      completedWeekTasks: weekTasks,
    );
  }

  // ────────────────────────────────────────────────────────────
  // UTILITIES
  // ────────────────────────────────────────────────────────────

  static Color getAccentColor(String name) {
    switch (name.toLowerCase()) {
      case 'emerald':
      case 'green':
        return const Color(0xFF10B981);
      case 'cyan':
      case 'blue':
        return const Color(0xFF06B6D4);
      case 'amber':
      case 'orange':
        return const Color(0xFFF59E0B);
      case 'purple':
      case 'violet':
        return const Color(0xFF8B5CF6);
      case 'rose':
      case 'red':
        return const Color(0xFFF43F5E);
      case 'indigo':
      default:
        return const Color(0xFF6366F1);
    }
  }

  static String formatSkillName(String input) {
    final clean = input.replaceAll(RegExp(r'[_-]'), ' ').trim();
    if (clean.isEmpty) return '';
    return clean
        .split(' ')
        .map((word) {
          if (word.isEmpty) return '';
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        })
        .join(' ');
  }
}
