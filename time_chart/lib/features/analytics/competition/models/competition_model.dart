// ============================================================
// FILE: lib/features/competition/common/competition_models.dart
// Data models for competition create_post_screens
// ============================================================

import 'package:flutter/material.dart';
import 'dart:convert';
import '../../../../../reward_tags/reward_manager.dart';

// ============================================================
// COMPETITOR DATA MODEL
// ============================================================
class CompetitorData {
  final String id;
  final String name;
  final String? profileUrl;
  final int totalScore;
  final int globalRank;
  final int currentStreak;
  final int longestStreak;
  final double completionRate;
  final int totalRewards;
  final double averageRating;
  final bool isOwner;

  // Task stats
  final int dailyTasksCompleted;
  final int dailyTasksTotal;
  final int weeklyTasksCompleted;
  final int weeklyTasksTotal;
  final double dailyCompletionRate;
  final double weeklyCompletionRate;

  // Goal stats
  final int activeGoals;
  final int completedGoals;
  final double goalsProgress;

  // Bucket stats
  final int bucketsCompleted;
  final int bucketsTotal;
  final double bucketCompletionRate;

  // Diary stats
  final int diaryEntries;
  final double moodAverage;
  final String lastMoodEmoji;

  // Points breakdown
  final int taskPoints;
  final int goalPoints;
  final int bucketPoints;
  final int diaryPoints;
  final int streakPoints;

  const CompetitorData({
    required this.id,
    required this.name,
    this.profileUrl,
    required this.totalScore,
    required this.globalRank,
    required this.currentStreak,
    required this.longestStreak,
    required this.completionRate,
    required this.totalRewards,
    required this.averageRating,
    required this.isOwner,
    required this.dailyTasksCompleted,
    required this.dailyTasksTotal,
    required this.weeklyTasksCompleted,
    required this.weeklyTasksTotal,
    required this.dailyCompletionRate,
    required this.weeklyCompletionRate,
    required this.activeGoals,
    required this.completedGoals,
    required this.goalsProgress,
    required this.bucketsCompleted,
    required this.bucketsTotal,
    required this.bucketCompletionRate,
    required this.diaryEntries,
    required this.moodAverage,
    required this.lastMoodEmoji,
    required this.taskPoints,
    required this.goalPoints,
    required this.bucketPoints,
    required this.diaryPoints,
    required this.streakPoints,
  });

  factory CompetitorData.empty({String id = '', String name = 'Unknown'}) {
    return CompetitorData(
      id: id,
      name: name,
      profileUrl: null,
      totalScore: 0,
      globalRank: 0,
      currentStreak: 0,
      longestStreak: 0,
      completionRate: 0,
      totalRewards: 0,
      averageRating: 0,
      isOwner: false,
      dailyTasksCompleted: 0,
      dailyTasksTotal: 0,
      weeklyTasksCompleted: 0,
      weeklyTasksTotal: 0,
      dailyCompletionRate: 0,
      weeklyCompletionRate: 0,
      activeGoals: 0,
      completedGoals: 0,
      goalsProgress: 0,
      bucketsCompleted: 0,
      bucketsTotal: 0,
      bucketCompletionRate: 0,
      diaryEntries: 0,
      moodAverage: 0,
      lastMoodEmoji: '😐',
      taskPoints: 0,
      goalPoints: 0,
      bucketPoints: 0,
      diaryPoints: 0,
      streakPoints: 0,
    );
  }

  // Helper getters
  int get totalTasks => dailyTasksTotal + weeklyTasksTotal;
  int get completedTasks => dailyTasksCompleted + weeklyTasksCompleted;
  double get tasksCompletionRate =>
      totalTasks > 0 ? (completedTasks / totalTasks * 100) : 0;

  String get rankEmoji {
    if (globalRank == 1) return '🥇';
    if (globalRank == 2) return '🥈';
    if (globalRank == 3) return '🥉';
    return '#$globalRank';
  }

  String get streakEmoji {
    if (currentStreak >= 30) return '🔥🔥🔥';
    if (currentStreak >= 14) return '🔥🔥';
    if (currentStreak >= 7) return '🔥';
    if (currentStreak >= 3) return '⚡';
    return '🌱';
  }
}

// ============================================================
// OVERVIEW SCREEN DATA
// ============================================================
class CompetitionOverviewData {
  AggregateStats get aggregateStats {
    int totalP = currentUser.totalScore;
    int totalR = currentUser.totalRewards;
    double compR = currentUser.completionRate;
    int streak = currentUser.currentStreak;
    int longestStreak = currentUser.longestStreak;
    int totalTasksC = currentUser.dailyTasksCompleted;
    int totalTasksT = currentUser.dailyTasksTotal;
    int totalGoalsC = currentUser.completedGoals;
    int totalGoalsA = currentUser.activeGoals;
    int totalBucketsC = currentUser.bucketsCompleted;
    int totalBucketsT = currentUser.bucketsTotal;

    for (var c in competitors) {
      totalP += c.totalScore;
      totalR += c.totalRewards;
      compR += c.completionRate;
      if (c.currentStreak > streak) streak = c.currentStreak;
      if (c.longestStreak > longestStreak) longestStreak = c.longestStreak;
      totalTasksC += c.dailyTasksCompleted;
      totalTasksT += c.dailyTasksTotal;
      totalGoalsC += c.completedGoals;
      totalGoalsA += c.activeGoals;
      totalBucketsC += c.bucketsCompleted;
      totalBucketsT += c.bucketsTotal;
    }

    if (competitors.isNotEmpty) {
      compR = compR / (competitors.length + 1);
    }

    return AggregateStats(
      totalPoints: totalP,
      totalRewards: totalR,
      averageCompletionRate: compR,
      highestStreak: streak,
      longestHistoricalStreak: longestStreak,
      totalTasksCompleted: totalTasksC,
      totalTasks: totalTasksT > 0 ? totalTasksT : 1,
      tasksCompletionRate: totalTasksT > 0
          ? (totalTasksC / totalTasksT) * 100
          : 0.0,
      totalGoalsCompleted: totalGoalsC,
      totalActiveGoals: totalGoalsA > 0 ? totalGoalsA : 1,
      goalsProgress: totalGoalsA > 0 ? (totalGoalsC / totalGoalsA) * 100 : 0.0,
      totalBucketsCompleted: totalBucketsC,
      totalBuckets: totalBucketsT > 0 ? totalBucketsT : 1,
      bucketCompletionRate: totalBucketsT > 0
          ? (totalBucketsC / totalBucketsT) * 100
          : 0.0,
    );
  }

  final CompetitorData currentUser;
  final List<CompetitorData> competitors;
  final DateTime lastUpdated;

  const CompetitionOverviewData({
    required this.currentUser,
    required this.competitors,
    required this.lastUpdated,
  });

  factory CompetitionOverviewData.empty() {
    return CompetitionOverviewData(
      currentUser: CompetitorData.empty(id: 'user', name: 'You'),
      competitors: [],
      lastUpdated: DateTime.now(),
    );
  }

  // Derived data
  List<CompetitorData> get topCompetitors {
    final list = List<CompetitorData>.from(competitors);
    list.sort((a, b) => b.totalScore.compareTo(a.totalScore));
    return list.take(5).toList();
  }

  List<ChartDataPoint> get scoreComparisonData {
    final points = [
      ChartDataPoint(
        label: 'You',
        value: currentUser.totalScore.toDouble(),
        color: const Color(0xFF8B5CF6),
        profileUrl: currentUser.profileUrl,
        isUser: true,
      ),
      ...topCompetitors.map(
        (c) => ChartDataPoint(
          label: c.name.length > 6 ? '${c.name.substring(0, 5)}...' : c.name,
          value: c.totalScore.toDouble(),
          color: const Color(0xFF3B82F6),
          profileUrl: c.profileUrl,
          isUser: false,
        ),
      ),
    ];

    // Fill empty slots
    while (points.length < 6) {
      points.add(
        ChartDataPoint(
          label: 'Empty',
          value: 0,
          color: Colors.grey.withValues(alpha: 0.3),
        ),
      );
    }

    return points;
  }

  List<ActivityEvent> get recentActivities {
    final events = <ActivityEvent>[];

    // Add user activities
    events.add(
      ActivityEvent(
        userId: currentUser.id,
        userName: currentUser.name,
        userAvatar: currentUser.profileUrl,
        type: ActivityType.streak,
        title: 'Streak Milestone',
        description: '${currentUser.currentStreak} day streak!',
        timestamp: DateTime.now().subtract(const Duration(hours: 2)),
        points: currentUser.currentStreak * 5,
      ),
    );

    // Add competitor activities
    for (final comp in competitors.take(3)) {
      events.add(
        ActivityEvent(
          userId: comp.id,
          userName: comp.name,
          userAvatar: comp.profileUrl,
          type: ActivityType.task,
          title: 'Completed Daily Tasks',
          description: 'All daily tasks completed',
          timestamp: DateTime.now().subtract(
            Duration(hours: 3 + competitors.indexOf(comp)),
          ),
          points: 50,
        ),
      );
    }

    events.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return events;
  }

  Map<String, dynamic> toJson() => {
    'currentUser': currentUser.toJson(),
    'competitors': competitors.map((c) => c.toJson()).toList(),
    'lastUpdated': lastUpdated.toIso8601String(),
  };
}

class StackedBarData {
  final String label;
  final List<double> values;
  final List<Color> colors;

  StackedBarData({
    required this.label,
    required this.values,
    required this.colors,
  });
}

// ============================================================
// DETAIL SCREEN DATA
// ============================================================
class CompetitionDetailData {
  final CompetitorData user;
  final CompetitorData competitor;
  final DateTime lastUpdated;

  const CompetitionDetailData({
    required this.user,
    required this.competitor,
    required this.lastUpdated,
  });

  factory CompetitionDetailData.empty() {
    return CompetitionDetailData(
      user: CompetitorData.empty(id: 'user', name: 'You'),
      competitor: CompetitorData.empty(id: 'comp', name: 'Competitor'),
      lastUpdated: DateTime.now(),
    );
  }

  // Comparison metrics
  bool get isUserWinning => user.totalScore > competitor.totalScore;
  bool get isTied => user.totalScore == competitor.totalScore;
  int get pointDifference => (user.totalScore - competitor.totalScore).abs();

  double get userWinPercentage {
    final total = user.totalScore + competitor.totalScore;
    return total > 0 ? user.totalScore / total : 0.5;
  }

  // Radar chart data for metrics comparison
  List<RadarDataSet> get radarData {
    return [
      RadarDataSet(
        name: user.name,
        values: [
          user.dailyCompletionRate,
          user.weeklyCompletionRate,
          user.goalsProgress,
          user.bucketCompletionRate,
          (user.moodAverage / 10) * 100,
          (user.currentStreak / 30) * 100,
        ],
        color: const Color(0xFF8B5CF6),
      ),
      RadarDataSet(
        name: competitor.name,
        values: [
          competitor.dailyCompletionRate,
          competitor.weeklyCompletionRate,
          competitor.goalsProgress,
          competitor.bucketCompletionRate,
          (competitor.moodAverage / 10) * 100,
          (competitor.currentStreak / 30) * 100,
        ],
        color: const Color(0xFF3B82F6),
      ),
    ];
  }

  List<String> get radarLabels => const [
    'Daily Tasks',
    'Weekly Tasks',
    'Goals',
    'Buckets',
    'Mood',
    'Streak',
  ];

  // Category comparison
  List<MetricComparison> get metricComparisons => [
    MetricComparison(
      category: 'Daily Tasks',
      userValue: '${user.dailyTasksCompleted}/${user.dailyTasksTotal}',
      competitorValue:
          '${competitor.dailyTasksCompleted}/${competitor.dailyTasksTotal}',
      userProgress: user.dailyCompletionRate,
      competitorProgress: competitor.dailyCompletionRate,
      userColor: const Color(0xFF8B5CF6),
      competitorColor: const Color(0xFF3B82F6),
    ),
    MetricComparison(
      category: 'Weekly Tasks',
      userValue: '${user.weeklyTasksCompleted}/${user.weeklyTasksTotal}',
      competitorValue:
          '${competitor.weeklyTasksCompleted}/${competitor.weeklyTasksTotal}',
      userProgress: user.weeklyCompletionRate,
      competitorProgress: competitor.weeklyCompletionRate,
      userColor: const Color(0xFF8B5CF6),
      competitorColor: const Color(0xFF3B82F6),
    ),
    MetricComparison(
      category: 'Goals',
      userValue: '${user.completedGoals}/${user.activeGoals}',
      competitorValue: '${competitor.completedGoals}/${competitor.activeGoals}',
      userProgress: user.goalsProgress,
      competitorProgress: competitor.goalsProgress,
      userColor: const Color(0xFF10B981),
      competitorColor: const Color(0xFF34D399),
    ),
    MetricComparison(
      category: 'Bucket List',
      userValue: '${user.bucketsCompleted}/${user.bucketsTotal}',
      competitorValue:
          '${competitor.bucketsCompleted}/${competitor.bucketsTotal}',
      userProgress: user.bucketCompletionRate,
      competitorProgress: competitor.bucketCompletionRate,
      userColor: const Color(0xFFF97316),
      competitorColor: const Color(0xFFFBBF24),
    ),
    MetricComparison(
      category: 'Diary',
      userValue: '${user.diaryEntries} entries',
      competitorValue: '${competitor.diaryEntries} entries',
      userProgress: (user.diaryEntries / 30) * 100,
      competitorProgress: (competitor.diaryEntries / 30) * 100,
      userColor: Colors.teal,
      competitorColor: Colors.tealAccent,
    ),
    MetricComparison(
      category: 'Streak',
      userValue: '${user.currentStreak} days',
      competitorValue: '${competitor.currentStreak} days',
      userProgress: (user.currentStreak / 30) * 100,
      competitorProgress: (competitor.currentStreak / 30) * 100,
      userColor: Colors.deepOrange,
      competitorColor: Colors.orange,
    ),
  ];
}

// ============================================================
// MY DATA SCREEN (MULTI-COMPARISON) DATA
// ============================================================
class MyCompetitionData {
  final CompetitorData currentUser;
  final List<CompetitorData> competitors;
  final DateTime lastUpdated;

  const MyCompetitionData({
    required this.currentUser,
    required this.competitors,
    required this.lastUpdated,
  });

  factory MyCompetitionData.empty() {
    return MyCompetitionData(
      currentUser: CompetitorData.empty(id: 'user', name: 'You'),
      competitors: [],
      lastUpdated: DateTime.now(),
    );
  }

  // All participants including user
  List<CompetitorData> get allParticipants {
    return [currentUser, ...competitors];
  }

  // Sorted by score
  List<CompetitorData> get rankedParticipants {
    final list = List<CompetitorData>.from(allParticipants);
    list.sort((a, b) => b.totalScore.compareTo(a.totalScore));
    return list;
  }

  // Get rank for a participant
  int getRank(String id) {
    final ranked = rankedParticipants;
    final index = ranked.indexWhere((p) => p.id == id);
    return index >= 0 ? index + 1 : 0;
  }

  // Max score across all participants
  int get maxScore {
    return allParticipants
        .map((p) => p.totalScore)
        .reduce((a, b) => a > b ? a : b);
  }

  // Chart data for category comparison
  List<BarChartData> getBarChartData(ComparisonCategory category) {
    return allParticipants.map((p) {
      double value;
      switch (category) {
        case ComparisonCategory.overall:
          value = p.totalScore.toDouble();
          break;
        case ComparisonCategory.tasks:
          value = p.taskPoints.toDouble();
          break;
        case ComparisonCategory.goals:
          value = p.goalPoints.toDouble();
          break;
        case ComparisonCategory.buckets:
          value = p.bucketPoints.toDouble();
          break;
        case ComparisonCategory.diary:
          value = p.diaryPoints.toDouble();
          break;
        case ComparisonCategory.streaks:
          value = p.streakPoints.toDouble();
          break;
      }
      return BarChartData(
        label: p.id == currentUser.id ? 'You' : p.name,
        value: value,
        color: p.id == currentUser.id
            ? const Color(0xFF8B5CF6)
            : const Color(0xFF3B82F6),
        isUser: p.id == currentUser.id,
      );
    }).toList();
  }

  // Leaderboard entries
  List<LeaderboardEntry> get leaderboard {
    return rankedParticipants.asMap().entries.map((entry) {
      final index = entry.key;
      final p = entry.value;
      return LeaderboardEntry(
        rank: index + 1,
        id: p.id,
        name: p.name,
        profileUrl: p.profileUrl,
        score: p.totalScore,
        isUser: p.id == currentUser.id,
        streak: p.currentStreak,
        completionRate: p.completionRate,
      );
    }).toList();
  }

  // Streak comparison data
  List<StreakData> get streakComparison {
    return allParticipants.map((p) {
      return StreakData(
        name: p.id == currentUser.id ? 'You' : p.name,
        current: p.currentStreak,
        longest: p.longestStreak,
        isUser: p.id == currentUser.id,
        emoji: p.streakEmoji,
      );
    }).toList()..sort((a, b) => b.current.compareTo(a.current));
  }

  // Rewards comparison
  List<RewardsData> get rewardsComparison {
    return allParticipants.map((p) {
      final reward = RewardManager.forDashboardSummary(
        globalRank: p.globalRank,
        pointsToday: p.taskPoints,
        totalPoints: p.totalScore,
        totalRewards: p.totalRewards,
        averageRating: p.averageRating,
        currentStreak: p.currentStreak,
        longestStreak: p.longestStreak,
        averageProgress: p.completionRate.toInt(),
        pointsThisWeek: p.taskPoints + p.goalPoints,
        bestTierAchieved: '',
        completionRateAll: p.completionRate,
        completionRateWeek: p.weeklyCompletionRate,
        completionRateToday: p.dailyCompletionRate,
        dailyTasksPoints: p.taskPoints,
        weeklyTasksPoints: p.taskPoints,
        longGoalsPoints: p.goalPoints,
        bucketListPoints: p.bucketPoints,
      );

      return RewardsData(
        name: p.id == currentUser.id ? 'You' : p.name,
        gold: reward.tier == RewardTier.dashboardGold ? 1 : 0,
        silver: reward.tier == RewardTier.dashboardSilver ? 1 : 0,
        bronze: reward.tier == RewardTier.dashboardBronze ? 1 : 0,
        isUser: p.id == currentUser.id,
        tier: reward.tier,
      );
    }).toList()..sort((a, b) => b.weightedTotal.compareTo(a.weightedTotal));
  }
}

// ============================================================
// SUPPORTING MODELS
// ============================================================

enum ComparisonCategory { overall, tasks, goals, buckets, diary, streaks }

// Chart data point
class ChartDataPoint {
  final String label;
  final double value;
  final Color color;
  final String? tooltip;
  final String? profileUrl;
  final bool isUser;
  final String? userId;

  ChartDataPoint({
    required this.label,
    required this.value,
    required this.color,
    this.tooltip,
    this.profileUrl,
    this.isUser = false,
    this.userId,
  });
}

// Bar chart data
class BarChartData {
  final String label;
  final double value;
  final Color color;
  final bool isUser;

  BarChartData({
    required this.label,
    required this.value,
    required this.color,
    required this.isUser,
  });
}

// Radar data set
class RadarDataSet {
  final String name;
  final List<double> values;
  final Color color;

  RadarDataSet({required this.name, required this.values, required this.color});
}

// Metric comparison
class MetricComparison {
  final String category;
  final String userValue;
  final String competitorValue;
  final double userProgress;
  final double competitorProgress;
  final Color userColor;
  final Color competitorColor;

  MetricComparison({
    required this.category,
    required this.userValue,
    required this.competitorValue,
    required this.userProgress,
    required this.competitorProgress,
    required this.userColor,
    required this.competitorColor,
  });

  bool get isUserWinning {
    if (userProgress > competitorProgress) return true;
    if (userProgress < competitorProgress) return false;

    // If progress equal, compare actual values
    final userNum =
        double.tryParse(userValue.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0;
    final compNum =
        double.tryParse(competitorValue.replaceAll(RegExp(r'[^0-9.]'), '')) ??
        0;
    return userNum > compNum;
  }
}

// Leaderboard entry
class LeaderboardEntry {
  final int rank;
  final String id;
  final String name;
  final String? profileUrl;
  final int score;
  final bool isUser;
  final int streak;
  final double completionRate;

  LeaderboardEntry({
    required this.rank,
    required this.id,
    required this.name,
    this.profileUrl,
    required this.score,
    required this.isUser,
    required this.streak,
    required this.completionRate,
  });

  String get rankEmoji {
    if (rank == 1) return '🥇';
    if (rank == 2) return '🥈';
    if (rank == 3) return '🥉';
    return '#$rank';
  }

  Color get rankColor {
    if (rank == 1) return const Color(0xFFFBBF24);
    if (rank == 2) return const Color(0xFF94A3B8);
    if (rank == 3) return const Color(0xFFCD7F32);
    return Colors.grey;
  }
}

// Streak data
class StreakData {
  final String name;
  final int current;
  final int longest;
  final bool isUser;
  final String emoji;

  StreakData({
    required this.name,
    required this.current,
    required this.longest,
    required this.isUser,
    required this.emoji,
  });
}

// Rewards data
class RewardsData {
  final String name;
  final int gold;
  final int silver;
  final int bronze;
  final bool isUser;
  final RewardTier tier;

  RewardsData({
    required this.name,
    required this.gold,
    required this.silver,
    required this.bronze,
    required this.isUser,
    required this.tier,
  });

  int get weightedTotal => gold * 3 + silver * 2 + bronze;
  int get total => gold + silver + bronze;
}

// Activity event
enum ActivityType { task, goal, bucket, diary, streak }

class ActivityEvent {
  final String userId;
  final String userName;
  final String? userAvatar;
  final ActivityType type;
  final String title;
  final String description;
  final DateTime timestamp;
  final int points;

  ActivityEvent({
    required this.userId,
    required this.userName,
    this.userAvatar,
    required this.type,
    required this.title,
    required this.description,
    required this.timestamp,
    required this.points,
  });

  Color get typeColor {
    switch (type) {
      case ActivityType.task:
        return const Color(0xFF8B5CF6);
      case ActivityType.goal:
        return const Color(0xFF3B82F6);
      case ActivityType.bucket:
        return const Color(0xFFF97316);
      case ActivityType.diary:
        return Colors.teal;
      case ActivityType.streak:
        return Colors.deepOrange;
    }
  }

  IconData get typeIcon {
    switch (type) {
      case ActivityType.task:
        return Icons.task_alt_rounded;
      case ActivityType.goal:
        return Icons.flag_rounded;
      case ActivityType.bucket:
        return Icons.inventory_2_rounded;
      case ActivityType.diary:
        return Icons.book_rounded;
      case ActivityType.streak:
        return Icons.local_fire_department_rounded;
    }
  }

  String get timeAgo {
    final now = DateTime.now();
    final diff = now.difference(timestamp);

    if (diff.inDays > 7) {
      return '${timestamp.day}/${timestamp.month}';
    } else if (diff.inDays > 0) {
      return '${diff.inDays}d ago';
    } else if (diff.inHours > 0) {
      return '${diff.inHours}h ago';
    } else if (diff.inMinutes > 0) {
      return '${diff.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }
}

// Extensions for CompetitorData serialization
extension CompetitorDataX on CompetitorData {
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'profileUrl': profileUrl,
    'totalScore': totalScore,
    'globalRank': globalRank,
    'currentStreak': currentStreak,
    'longestStreak': longestStreak,
    'completionRate': completionRate,
    'totalRewards': totalRewards,
    'averageRating': averageRating,
    'isOwner': isOwner,
    'dailyTasksCompleted': dailyTasksCompleted,
    'dailyTasksTotal': dailyTasksTotal,
    'weeklyTasksCompleted': weeklyTasksCompleted,
    'weeklyTasksTotal': weeklyTasksTotal,
    'dailyCompletionRate': dailyCompletionRate,
    'weeklyCompletionRate': weeklyCompletionRate,
    'activeGoals': activeGoals,
    'completedGoals': completedGoals,
    'goalsProgress': goalsProgress,
    'bucketsCompleted': bucketsCompleted,
    'bucketsTotal': bucketsTotal,
    'bucketCompletionRate': bucketCompletionRate,
    'diaryEntries': diaryEntries,
    'moodAverage': moodAverage,
    'lastMoodEmoji': lastMoodEmoji,
    'taskPoints': taskPoints,
    'goalPoints': goalPoints,
    'bucketPoints': bucketPoints,
    'diaryPoints': diaryPoints,
    'streakPoints': streakPoints,
  };
}

// ============================================================
// BATTLE MODELS
// ============================================================

enum BattleStatus {
  active('active'),
  completed('completed'),
  cancelled('cancelled');

  final String value;
  const BattleStatus(this.value);

  static BattleStatus fromString(String val) {
    return BattleStatus.values.firstWhere(
      (e) => e.value == val,
      orElse: () => BattleStatus.active,
    );
  }
}

class UserSearchResult {
  final String id;
  final String? profileId;
  final String name;
  final String displayName;
  final String username;
  final String? email;
  final String? profileUrl;
  final int score;

  UserSearchResult({
    required this.id,
    this.profileId,
    this.name = 'Unknown',
    this.displayName = 'Unknown',
    this.username = 'Unknown',
    this.email,
    this.profileUrl,
    this.score = 0,
  });
}

class BattleMemberProfile {
  final String id;
  final String name;
  final String? profileUrl;

  BattleMemberProfile({required this.id, required this.name, this.profileUrl});

  factory BattleMemberProfile.fromJson(Map<String, dynamic> json) {
    return BattleMemberProfile(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Unknown',
      profileUrl: json['profileUrl'] as String?,
    );
  }
}

class DiaryMood {
  final String emoji;
  DiaryMood({this.emoji = '😐'});
}

class DiaryStatsMock {
  final DiaryMood? lastdayMood;
  DiaryStatsMock({this.lastdayMood});
}

class BattleMemberStats {
  final String rawUsername;
  String get username => rawUsername.isNotEmpty ? rawUsername : displayName;
  final DateTime? joinedAt;
  final bool hasProgressData;
  final int totalScore;
  final int totalPoints;
  final String displayName;
  final String profileUrl;
  final int progressAverage;
  final BattleMemberProfile profile;
  final int globalRank;
  final int currentStreak;
  final int longestStreak;
  final double completionRate;
  final int totalRewards;
  final double ratingAverage;
  final int tasksCompletedToday;
  final int tasksTotalToday;
  final int weekTasksCompleted;
  final int weekTasksTotal;
  final double todayCompletionRate;
  final double weekTasksCompletionRate;
  final int activeGoals;
  final int completedGoals;
  final double goalsProgress;
  final int bucketsCompleted;
  final int bucketsTotal;
  final double bucketsCompletionRate;
  final int diaryEntriesThisWeek;
  final double moodAverage;
  final DiaryStatsMock diaryStats;
  final int taskScore;
  final int goalScore;
  final int bucketScore;
  final int diaryScore;
  final int streakScore;

  BattleMemberStats({
    this.rawUsername = '',
    this.joinedAt,
    this.hasProgressData = false,
    this.totalScore = 0,
    this.totalPoints = 0,
    this.displayName = 'Unknown',
    this.profileUrl = '',
    this.progressAverage = 0,
    required this.profile,
    this.globalRank = 0,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.completionRate = 0,
    this.totalRewards = 0,
    this.ratingAverage = 0,
    this.tasksCompletedToday = 0,
    this.tasksTotalToday = 0,
    this.weekTasksCompleted = 0,
    this.weekTasksTotal = 0,
    this.todayCompletionRate = 0,
    this.weekTasksCompletionRate = 0,
    this.activeGoals = 0,
    this.completedGoals = 0,
    this.goalsProgress = 0,
    this.bucketsCompleted = 0,
    this.bucketsTotal = 0,
    this.bucketsCompletionRate = 0,
    this.diaryEntriesThisWeek = 0,
    this.moodAverage = 0,
    required this.diaryStats,
    this.taskScore = 0,
    this.goalScore = 0,
    this.bucketScore = 0,
    this.diaryScore = 0,
    this.streakScore = 0,
  });

  factory BattleMemberStats.fromJson(Map<String, dynamic> json) {
    final profileJson = json['profile'] as Map<String, dynamic>? ?? {};
    final overviewJson = json['overview'] as Map<String, dynamic>? ?? {};
    final summaryJson = overviewJson['summary'] as Map<String, dynamic>? ?? {};

    final rawDisplay = (profileJson['display_name'] as String?)?.trim() ?? '';
    final rawUsername = (profileJson['username'] as String?)?.trim() ?? '';
    final resolvedDisplay = rawDisplay.isNotEmpty
        ? rawDisplay
        : (rawUsername.isNotEmpty ? rawUsername : 'Competitor');
    final avgProg =
        (summaryJson['average_progress'] as num?)?.toInt() ??
        (summaryJson['progress_average'] as num?)?.toInt() ??
        (summaryJson['completion_rate_all'] as num?)?.round() ??
        0;
    final hasData =
        summaryJson.containsKey('average_progress') ||
        summaryJson.containsKey('progress_average') ||
        summaryJson.containsKey('completion_rate_all') ||
        summaryJson.containsKey('total_points');

    return BattleMemberStats(
      rawUsername: rawUsername,
      joinedAt: profileJson['joined_at'] != null
          ? DateTime.tryParse(profileJson['joined_at'].toString())
          : null,
      hasProgressData: hasData,
      totalScore: (summaryJson['total_points'] as num?)?.toInt() ?? 0,
      totalPoints: (summaryJson['total_points'] as num?)?.toInt() ?? 0,
      displayName: resolvedDisplay,
      profileUrl: profileJson['profile_url'] as String? ?? '',
      progressAverage: avgProg,
      profile: BattleMemberProfile(
        id: profileJson['id'] as String? ?? '',
        name: resolvedDisplay,
        profileUrl: profileJson['profile_url'] as String?,
      ),
      globalRank: (summaryJson['global_rank'] as num?)?.toInt() ?? 0,
      currentStreak: (summaryJson['current_streak'] as num?)?.toInt() ?? 0,
      longestStreak: (summaryJson['longest_streak'] as num?)?.toInt() ?? 0,
      completionRate:
          (summaryJson['completion_rate_all'] as num?)?.toDouble() ?? 0.0,
      totalRewards: (summaryJson['total_rewards'] as num?)?.toInt() ?? 0,
      diaryStats: DiaryStatsMock(),
    );
  }
}

class BattleLeaderboardEntry {
  final String id;
  final String name;
  final String? profileUrl;
  final int score;

  BattleLeaderboardEntry({
    required this.id,
    required this.name,
    this.profileUrl,
    required this.score,
  });

  static List<BattleLeaderboardEntry> fromBattle(BattleChallenge battle) {
    if (battle.members.isEmpty) return [];
    final list = battle.members.map((m) {
      final s = battle.statsForUser(m.id);
      return BattleLeaderboardEntry(
        id: m.id,
        name: m.name,
        profileUrl: m.profileUrl,
        score: s?.totalScore ?? 0,
      );
    }).toList();
    list.sort((a, b) => b.score.compareTo(a.score));
    return list;
  }
}

class BattleChallenge {
  final String id;
  final String userId;
  final String title;
  final String? description;
  final BattleStatus status;
  final DateTime startsAt;
  final DateTime? endsAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? member1Id;
  final String? member2Id;
  final String? member3Id;
  final String? member4Id;
  final String? member5Id;
  final List<BattleMemberProfile> members;
  final Map<String, BattleMemberStats> stats;

  final BattleMemberStats? userStats;
  final BattleMemberStats? member1Stats;
  final BattleMemberStats? member2Stats;
  final BattleMemberStats? member3Stats;
  final BattleMemberStats? member4Stats;
  final BattleMemberStats? member5Stats;

  BattleChallenge({
    required this.id,
    required this.userId,
    required this.title,
    this.description,
    required this.status,
    required this.startsAt,
    this.endsAt,
    this.createdAt,
    this.updatedAt,
    this.member1Id,
    this.member2Id,
    this.member3Id,
    this.member4Id,
    this.member5Id,
    this.members = const [],
    this.stats = const {},
    this.userStats,
    this.member1Stats,
    this.member2Stats,
    this.member3Stats,
    this.member4Stats,
    this.member5Stats,
  });

  bool get isActive => status == BattleStatus.active;
  List<BattleMemberStats> get allMemberStats => stats.values.toList();
  int get availableSlots => 5 - members.length;
  bool isOwner(String uId) => userId == uId;
  bool get isFull => members.length >= 5;

  bool isParticipant(String uId) {
    return member1Id == uId ||
        member2Id == uId ||
        member3Id == uId ||
        member4Id == uId ||
        member5Id == uId;
  }

  BattleMemberStats? statsForUser(String uId) {
    return stats[uId];
  }

  factory BattleChallenge.fromJson(Map<String, dynamic> json) {
    final Map<String, BattleMemberStats> parsedStats = {};

    BattleMemberStats? parseStat(dynamic data) {
      if (data == null) return null;
      if (data is String) {
        if (data.isEmpty) return null;
        try {
          final decoded = jsonDecode(data);
          if (decoded is Map<String, dynamic>) {
            return BattleMemberStats.fromJson(decoded);
          }
          if (decoded is Map) {
            return BattleMemberStats.fromJson(
              Map<String, dynamic>.from(decoded),
            );
          }
          return null;
        } catch (_) {
          return null;
        }
      } else if (data is Map<String, dynamic>) {
        return BattleMemberStats.fromJson(data);
      } else if (data is Map) {
        return BattleMemberStats.fromJson(Map<String, dynamic>.from(data));
      }
      return null;
    }

    final uStats = parseStat(json['user_stats']);
    final m1Stats = parseStat(json['member1_stats']);
    final m2Stats = parseStat(json['member2_stats']);
    final m3Stats = parseStat(json['member3_stats']);
    final m4Stats = parseStat(json['member4_stats']);
    final m5Stats = parseStat(json['member5_stats']);

    final ownerId = json['user_id'] as String? ?? '';
    final m1Id = json['member1_id'] as String?;
    final m2Id = json['member2_id'] as String?;
    final m3Id = json['member3_id'] as String?;
    final m4Id = json['member4_id'] as String?;
    final m5Id = json['member5_id'] as String?;

    void addStats(String? fallbackId, BattleMemberStats? s) {
      if (s == null) return;
      final key = s.profile.id.isNotEmpty ? s.profile.id : (fallbackId ?? '');
      if (key.isNotEmpty) {
        parsedStats[key] = s;
      }
    }

    addStats(ownerId, uStats);
    addStats(m1Id, m1Stats);
    addStats(m2Id, m2Stats);
    addStats(m3Id, m3Stats);
    addStats(m4Id, m4Stats);
    addStats(m5Id, m5Stats);

    final parsedMembers = <BattleMemberProfile>[];
    void addMember(String? id, BattleMemberStats? s) {
      if (s != null && s.profile.id.isNotEmpty) {
        parsedMembers.add(s.profile);
      } else if (id != null && id.isNotEmpty) {
        parsedMembers.add(BattleMemberProfile(id: id, name: 'Competitor'));
      }
    }

    addMember(m1Id, m1Stats);
    addMember(m2Id, m2Stats);
    addMember(m3Id, m3Stats);
    addMember(m4Id, m4Stats);
    addMember(m5Id, m5Stats);

    DateTime? parseDate(dynamic raw) =>
        raw != null ? DateTime.tryParse(raw.toString()) : null;

    return BattleChallenge(
      id: json['id'] as String? ?? '',
      userId: ownerId,
      title: json['title'] as String? ?? 'Battle',
      description: json['description'] as String?,
      status: BattleStatus.fromString(json['status'] as String? ?? 'active'),
      startsAt: parseDate(json['starts_at']) ?? DateTime.now(),
      endsAt: parseDate(json['ends_at']),
      createdAt: parseDate(json['created_at']),
      updatedAt: parseDate(json['updated_at']),
      member1Id: m1Id,
      member2Id: m2Id,
      member3Id: m3Id,
      member4Id: m4Id,
      member5Id: m5Id,
      members: parsedMembers,
      userStats: uStats,
      member1Stats: m1Stats,
      member2Stats: m2Stats,
      member3Stats: m3Stats,
      member4Stats: m4Stats,
      member5Stats: m5Stats,
      stats: parsedStats,
    );
  }

  BattleChallenge copyWith({
    String? id,
    String? userId,
    String? title,
    String? description,
    BattleStatus? status,
    DateTime? startsAt,
    DateTime? endsAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? member1Id,
    String? member2Id,
    String? member3Id,
    String? member4Id,
    String? member5Id,
    List<BattleMemberProfile>? members,
    Map<String, BattleMemberStats>? stats,
    BattleMemberStats? userStats,
    BattleMemberStats? member1Stats,
    BattleMemberStats? member2Stats,
    BattleMemberStats? member3Stats,
    BattleMemberStats? member4Stats,
    BattleMemberStats? member5Stats,
  }) {
    return BattleChallenge(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      description: description ?? this.description,
      status: status ?? this.status,
      startsAt: startsAt ?? this.startsAt,
      endsAt: endsAt ?? this.endsAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      member1Id: member1Id ?? this.member1Id,
      member2Id: member2Id ?? this.member2Id,
      member3Id: member3Id ?? this.member3Id,
      member4Id: member4Id ?? this.member4Id,
      member5Id: member5Id ?? this.member5Id,
      members: members ?? this.members,
      stats: stats ?? this.stats,
      userStats: userStats ?? this.userStats,
      member1Stats: member1Stats ?? this.member1Stats,
      member2Stats: member2Stats ?? this.member2Stats,
      member3Stats: member3Stats ?? this.member3Stats,
      member4Stats: member4Stats ?? this.member4Stats,
      member5Stats: member5Stats ?? this.member5Stats,
    );
  }
}

class AggregateStats {
  final int totalPoints;
  final int totalRewards;
  final double averageCompletionRate;
  final int highestStreak;
  final double tasksCompletionRate;
  final int totalTasksCompleted;
  final int totalTasks;
  final double goalsProgress;
  final int totalGoalsCompleted;
  final int totalActiveGoals;
  final double bucketCompletionRate;
  final int totalBucketsCompleted;
  final int totalBuckets;
  final int longestHistoricalStreak;

  AggregateStats({
    required this.totalPoints,
    required this.totalRewards,
    required this.averageCompletionRate,
    required this.highestStreak,
    this.tasksCompletionRate = 0.0,
    this.totalTasksCompleted = 0,
    this.totalTasks = 0,
    this.goalsProgress = 0.0,
    this.totalGoalsCompleted = 0,
    this.totalActiveGoals = 0,
    this.bucketCompletionRate = 0.0,
    this.totalBucketsCompleted = 0,
    this.totalBuckets = 0,
    this.longestHistoricalStreak = 0,
  });
}
