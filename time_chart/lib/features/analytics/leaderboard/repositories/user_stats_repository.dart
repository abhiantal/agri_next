// ============================================================
// FILE: lib/features/analytics/leaderboard/repositories/leaderboard_repository.dart
//
// Fetches leaderboard data live from Supabase for ALL authenticated
// users whose profiles are public.
//
// NOT synced via PowerSync — PowerSync only holds the current user's
// own row, so we always go directly to Supabase for a global view.
//
// FETCH FLOW:
//   1. Query performance_analytics (RLS filters to public profiles)
//      selecting only id, user_id, overview, updated_at
//   2. Sort client-side by totalPoints descending
//   3. Assign sequential ranks (1, 2, 3 …) after sort
//   4. Batch-fetch user_profiles for display names / avatars
//   5. Build LeaderboardEntry per row with RewardManager.forGlobalRank()
// ============================================================

import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/services/powersync_service.dart';

import '../../../../widgets/logger.dart';
import '../models/user_stats_model.dart';

class LeaderboardRepository {
  // ── Singleton ─────────────────────────────────────────────────
  static final LeaderboardRepository _instance =
      LeaderboardRepository._internal();
  factory LeaderboardRepository() => _instance;
  LeaderboardRepository._internal();

  SupabaseClient get _supabase => Supabase.instance.client;

  static const String _analyticsTable = 'performance_analytics';
  static const String _profilesTable = 'user_profiles';
  static const String _publicProfileColumns =
      'id, user_id, username, display_name, profile_url, badge_type, score, global_rank, social_stats, organization, address, subscription_tier, updated_at';
  static const String _analyticsColumns =
      'id, user_id, overview, rewards, updated_at';

  // Max rows to fetch per request. 200 covers most apps comfortably.
  static const int _defaultLimit = 200;
  static List<LeaderboardEntry> _cachedLeaderboard = [];

  // ============================================================
  // GET LEADERBOARD (Static)
  // ============================================================

  Future<List<LeaderboardEntry>> getLeaderboard({
    int limit = _defaultLimit,
  }) async {
    try {
      final connectivity = await Connectivity().checkConnectivity();
      final hasInterface = connectivity.any(
        (r) => r != ConnectivityResult.none,
      );

      // If interface is missing or PowerSync indicates offline, load from local SQLite cache cleanly
      if (!hasInterface || !PowerSyncService().isOnline) {
        return await _loadFromLocalCache(limit: limit);
      }

      // 1. Fetch all user profiles from Supabase
      List<dynamic> profiles = [];
      try {
        final profilesRes = await _supabase
            .from(_profilesTable)
            .select(_publicProfileColumns)
            .limit(limit);
        profiles = profilesRes;
      } catch (e) {
        logW('[LeaderboardRepo] user_profiles query offline/fallback: $e');
        return await _loadFromLocalCache(limit: limit);
      }

      // 2. Fetch performance_analytics rows from Supabase
      List<dynamic> analyticsRows = [];
      try {
        final analyticsRes = await _supabase
            .from(_analyticsTable)
            .select(_analyticsColumns)
            .limit(limit);
        analyticsRows = analyticsRes;
      } catch (e) {
        logW('[LeaderboardRepo] performance_analytics query: $e');
      }

      final entries = await _processProfilesAndAnalytics(
        profiles,
        analyticsRows,
      );
      if (entries.isNotEmpty) {
        _cachedLeaderboard = entries;
      }
      return entries.isNotEmpty ? entries : _cachedLeaderboard;
    } catch (e) {
      logW('[LeaderboardRepo] getLeaderboard network fallback: $e');
      return await _loadFromLocalCache(limit: limit);
    }
  }

  Future<List<LeaderboardEntry>> _loadFromLocalCache({
    int limit = _defaultLimit,
  }) async {
    if (PowerSyncService().isInitialized) {
      try {
        final localProfiles = await PowerSyncService().db.getAll(
          'SELECT $_publicProfileColumns FROM $_profilesTable LIMIT $limit',
        );
        final localAnalytics = await PowerSyncService().db.getAll(
          'SELECT $_analyticsColumns FROM $_analyticsTable LIMIT $limit',
        );
        if (localProfiles.isNotEmpty || localAnalytics.isNotEmpty) {
          final entries = await _processProfilesAndAnalytics(
            localProfiles,
            localAnalytics,
          );
          if (entries.isNotEmpty) {
            _cachedLeaderboard = entries;
            return entries;
          }
        }
      } catch (e) {
        logW('[LeaderboardRepo] Local cache fetch: $e');
      }
    }
    return _cachedLeaderboard;
  }

  // ============================================================
  // WATCH LEADERBOARD (Real-time Stream)
  // Merges local PowerSync changes and live Supabase Realtime updates.
  // ============================================================

  Stream<List<LeaderboardEntry>> watchLeaderboard({int limit = _defaultLimit}) {
    late final StreamController<List<LeaderboardEntry>> controller;
    StreamSubscription<dynamic>? psSub;
    StreamSubscription<dynamic>? supaSub;
    bool isClosed = false;

    Future<void> emitLatest() async {
      if (isClosed) return;
      try {
        final entries = await getLeaderboard(limit: limit);
        if (!isClosed) {
          controller.add(entries);
        }
      } catch (e) {
        logW('[LeaderboardRepo] Stream refresh failed: $e');
      }
    }

    controller = StreamController<List<LeaderboardEntry>>(
      onListen: () async {
        // 1. Immediate fetch (from Supabase or local cache if offline)
        await emitLatest();
        if (isClosed) return;

        // 2. Watch local PowerSync performance_analytics updates if available
        if (PowerSyncService().isInitialized) {
          try {
            psSub = PowerSyncService().db
                .watch('SELECT id FROM $_analyticsTable LIMIT 1')
                .listen(
                  (_) => emitLatest(),
                  onError: (e) => logW('[LeaderboardRepo] PowerSync watch: $e'),
                );
          } catch (e) {
            logW('[LeaderboardRepo] PowerSync watch failed: $e');
          }
        }

        // 3. Supabase Realtime stream of analytics changes (when online)
        if (PowerSyncService().isOnline) {
          try {
            supaSub = _supabase
                .from(_analyticsTable)
                .stream(primaryKey: ['id'])
                .limit(limit)
                .listen(
                  (_) => emitLatest(),
                  onError: (e) =>
                      logW('[LeaderboardRepo] Real-time stream: $e'),
                );
          } catch (e) {
            logW('[LeaderboardRepo] Real-time stream failed: $e');
          }
        }
      },
      onCancel: () async {
        isClosed = true;
        await psSub?.cancel();
        await supaSub?.cancel();
      },
    );

    return controller.stream;
  }

  // ============================================================
  // PRIVATE: PROCESS PROFILES AND ANALYTICS
  // Unified logic for all app users ranking with profile enrichment.
  // ============================================================

  Future<List<LeaderboardEntry>> _processProfilesAndAnalytics(
    List<dynamic> profiles,
    List<dynamic> analyticsRows,
  ) async {
    // 1. Map known profiles by user_id
    final Map<String, Map<String, dynamic>> profilesMap = {};
    for (final p in profiles) {
      if (p is Map) {
        final profile = Map<String, dynamic>.from(p);
        final uid =
            profile['user_id']?.toString() ?? profile['id']?.toString() ?? '';
        if (uid.isNotEmpty) {
          profilesMap[uid] = profile;
        }
      }
    }

    // 2. Enrich from local PowerSync SQLite cache if available
    try {
      if (PowerSyncService().isInitialized) {
        final localProfiles = await PowerSyncService().db.getAll(
          'SELECT $_publicProfileColumns FROM $_profilesTable LIMIT 500',
        );
        for (final lp in localProfiles) {
          final uid = lp['user_id']?.toString() ?? lp['id']?.toString() ?? '';
          if (uid.isNotEmpty) {
            final existing = profilesMap[uid];
            if (existing == null ||
                (existing['display_name'] == null ||
                    existing['display_name'].toString().isEmpty)) {
              profilesMap[uid] = {
                ...(existing ?? {}),
                ...Map<String, dynamic>.from(lp),
              };
            }
          }
        }
      }
    } catch (e) {
      logW('[LeaderboardRepo] Local profiles enrichment: $e');
    }

    // 3. Map analytics rows by user_id
    final Map<String, Map<String, dynamic>> analyticsMap = {};
    for (final r in analyticsRows) {
      if (r is Map) {
        final decoded = _decodeRow(Map<String, dynamic>.from(r));
        final uid = decoded['user_id']?.toString() ?? '';
        if (uid.isNotEmpty) {
          analyticsMap[uid] = decoded;
        }
      }
    }

    // 4. If any user in analyticsMap is missing from profilesMap, query Supabase
    final missingUids = analyticsMap.keys
        .where((k) => !profilesMap.containsKey(k))
        .toList();
    if (missingUids.isNotEmpty) {
      try {
        final fetched = await _supabase
            .from(_profilesTable)
            .select(_publicProfileColumns)
            .inFilter('user_id', missingUids)
            .limit(500);
        for (final fp in fetched) {
          final uid = fp['user_id']?.toString() ?? fp['id']?.toString() ?? '';
          if (uid.isNotEmpty) {
            profilesMap[uid] = Map<String, dynamic>.from(fp);
          }
        }
      } catch (e) {
        logW('[LeaderboardRepo] Missing remote profiles fetch: $e');
      }
    }

    // 5. Combine profiles & analytics
    final List<Map<String, dynamic>> combined = [];
    final Set<String> processedUserIds = {};

    // Combine all users found in profilesMap
    for (final entry in profilesMap.entries) {
      final uid = entry.key;
      final profile = entry.value;
      processedUserIds.add(uid);

      final analytics = analyticsMap[uid];
      int points = 0;
      if (analytics != null) {
        points = _summaryInt(analytics, 'total_points');
      }
      if (points <= 0) {
        final score = (profile['score'] as num?)?.toInt() ?? 0;
        if (score > 0) {
          points = score;
        } else {
          final socialStats = profile['social_stats'];
          if (socialStats is Map) {
            points = (socialStats['score'] as num?)?.toInt() ?? 0;
          }
        }
      }

      combined.add({
        'user_id': uid,
        'profile': profile,
        'analytics': analytics,
        'total_points': points,
      });
    }

    // Include any analytics rows that weren't in profilesMap
    for (final entry in analyticsMap.entries) {
      if (!processedUserIds.contains(entry.key)) {
        final analytics = entry.value;
        final points = _summaryInt(analytics, 'total_points');
        combined.add({
          'user_id': entry.key,
          'profile': null,
          'analytics': analytics,
          'total_points': points,
        });
      }
    }

    if (combined.isEmpty) return [];

    // Sort descending by total_points
    combined.sort((a, b) {
      final apts = (a['total_points'] as int?) ?? 0;
      final bpts = (b['total_points'] as int?) ?? 0;
      return bpts.compareTo(apts);
    });

    final total = combined.length;
    final List<LeaderboardEntry> entries = [];
    final currentAuthUid = _supabase.auth.currentUser?.id;

    for (int i = 0; i < combined.length; i++) {
      try {
        final item = combined[i];
        final rank = i + 1;
        final uid = item['user_id'] as String;
        final profile = item['profile'] as Map<String, dynamic>?;
        final analytics = item['analytics'] as Map<String, dynamic>?;
        final points = item['total_points'] as int;

        String? rawDisplayName =
            profile?['display_name'] as String? ??
            profile?['full_name'] as String?;
        String? rawUsername = profile?['username'] as String?;
        String? avatarUrl =
            profile?['profile_url'] as String? ??
            profile?['avatar_url'] as String?;

        // If current auth user, check auth user metadata for latest name / avatar
        if (uid == currentAuthUid) {
          final currentUser = _supabase.auth.currentUser;
          final meta = currentUser?.userMetadata;
          if (meta != null) {
            rawDisplayName ??=
                meta['full_name'] as String? ??
                meta['display_name'] as String? ??
                meta['name'] as String?;
            rawUsername ??= meta['username'] as String?;
            avatarUrl ??=
                meta['avatar_url'] as String? ?? meta['picture'] as String?;
          }
        }

        // Determine user-friendly display name
        String displayName = '';
        if (rawDisplayName != null &&
            rawDisplayName.trim().isNotEmpty &&
            !rawDisplayName.startsWith('user_')) {
          displayName = rawDisplayName.trim();
        }

        String username = '';
        if (rawUsername != null && rawUsername.trim().isNotEmpty) {
          username = rawUsername.trim();
        }

        if (displayName.isEmpty) {
          displayName = 'User ${uid.length >= 6 ? uid.substring(0, 6) : uid}';
        }

        if (username.isEmpty) {
          username = displayName;
        }

        // Extract organization & location
        String? organization;
        String? location;
        if (profile != null) {
          organization = profile['organization_name'] as String?;
          location =
              profile['organization_location'] as String? ??
              profile['address'] as String?;

          final orgData = profile['organization'];
          if (orgData is Map) {
            organization ??= orgData['name'] as String?;
            location ??= orgData['location'] as String?;
          } else if (orgData is String && orgData.isNotEmpty) {
            try {
              final d = jsonDecode(orgData);
              if (d is Map) {
                organization ??= d['name'] as String?;
                location ??= d['location'] as String?;
              }
            } catch (_) {}
          }
        }

        final subTier = profile?['subscription_tier'] as String?;

        if (analytics != null) {
          entries.add(
            LeaderboardEntry.fromRow(
              analytics,
              username: username,
              displayName: displayName,
              avatarUrl: avatarUrl,
              organization: organization,
              location: location,
              subscriptionTier: subTier,
              rank: rank,
              totalParticipants: total,
            ),
          );
        } else {
          final rankReward = RewardManager.forGlobalRank(
            globalRank: rank,
            totalParticipants: total,
            isVerified: true,
          );

          entries.add(
            LeaderboardEntry(
              id: profile?['id']?.toString() ?? uid,
              userId: uid,
              username: username,
              displayName: displayName,
              avatarUrl: avatarUrl,
              organization: organization,
              location: location,
              subscriptionTier: subTier,
              globalRank: rank,
              totalPoints: points,
              pointsToday: 0,
              totalRewards: 0,
              averageRating: 0.0,
              currentStreak: 0,
              longestStreak: 0,
              averageProgress: 0,
              pointsThisWeek: 0,
              bestTierAchieved: 'none',
              completionRateAll: 0.0,
              completionRateWeek: 0.0,
              completionRateToday: 0.0,
              dailyTasksPoints: points,
              weeklyTasksPoints: 0,
              longGoalsPoints: 0,
              bucketListPoints: 0,
              rewards: const [],
              rankReward: rankReward,
              updatedAt:
                  DateTime.tryParse(profile?['updated_at']?.toString() ?? '') ??
                  DateTime.now(),
            ),
          );
        }
      } catch (e) {
        logW('[LeaderboardRepo] Failed to process user $i: $e');
      }
    }

    return entries;
  }

  // ============================================================
  // GET SINGLE USER ENTRY
  // Refreshes just the current user's row and returns their entry
  // with the correct rank from the provided [currentRank].
  // Used by the provider to update the current user tile after they
  // complete a task without re-fetching the entire leaderboard.
  // ============================================================

  Future<LeaderboardEntry?> getUserEntry({
    required String userId,
    required int currentRank,
    required int totalParticipants,
  }) async {
    if (userId.isEmpty) return null;
    try {
      final rows = await _supabase
          .from(_analyticsTable)
          .select(_analyticsColumns)
          .eq('user_id', userId)
          .limit(1);

      if ((rows as List).isEmpty) return null;

      final row = _decodeRow(Map<String, dynamic>.from(rows.first as Map));

      // Fetch profile separately
      String username = '';
      String? displayName;
      String? avatarUrl;
      String? organization;
      String? location;
      String? subscriptionTier;
      try {
        final p = await _supabase
            .from(_profilesTable)
            .select(_publicProfileColumns)
            .eq('user_id', userId)
            .limit(1)
            .maybeSingle();

        if (p != null) {
          username = p['username'] as String? ?? '';
          displayName = p['display_name'] as String?;
          avatarUrl = p['profile_url'] as String?;
          organization = p['organization_name'] as String?;
          location =
              p['organization_location'] as String? ?? p['address'] as String?;
          subscriptionTier = p['subscription_tier'] as String?;
          final orgData = p['organization'];
          if (orgData is Map) {
            organization ??= orgData['name'] as String?;
            location ??= orgData['location'] as String?;
          } else if (orgData is String && orgData.isNotEmpty) {
            try {
              final d = jsonDecode(orgData);
              if (d is Map) {
                organization ??= d['name'] as String?;
                location ??= d['location'] as String?;
              }
            } catch (_) {}
          }
        }
      } catch (_) {}

      return LeaderboardEntry.fromRow(
        row,
        username: username,
        displayName: displayName,
        avatarUrl: avatarUrl,
        organization: organization,
        location: location,
        subscriptionTier: subscriptionTier,
        rank: currentRank > 0 ? currentRank : 1,
        totalParticipants: totalParticipants,
      );
    } catch (e, s) {
      logE('[LeaderboardRepo] getUserEntry error', error: e, stackTrace: s);
      return null;
    }
  }

  // ============================================================
  // PRIVATE HELPERS
  // ============================================================

  /// Decode the overview column: may arrive as a JSON string (SQLite)
  /// or already as a Map (Supabase JSONB).
  Map<String, dynamic> _decodeRow(Map<String, dynamic> row) {
    for (final col in const ['overview', 'rewards']) {
      final raw = row[col];
      if (raw is String && raw.isNotEmpty) {
        try {
          final d = jsonDecode(raw);
          row[col] = d is Map ? Map<String, dynamic>.from(d) : {};
        } catch (_) {
          row[col] = {};
        }
      } else if (raw is Map && raw is! Map<String, dynamic>) {
        row[col] = Map<String, dynamic>.from(raw);
      }
    }
    return row;
  }

  /// Read an int from overview → summary safely.
  int _summaryInt(Map<String, dynamic> row, String key) {
    try {
      final overview = row['overview'];
      if (overview is! Map) return 0;
      final summary = overview['summary'];
      if (summary is! Map) return 0;
      return (summary[key] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }
}
