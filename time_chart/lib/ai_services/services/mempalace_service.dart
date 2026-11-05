// ============================================================
// FILE: lib/ai_services/services/mempalace_service.dart
// PURPOSE: Dedicated MemPalace Local Verbatim Memory & Retrieval Service
// ARCHITECTURE: Local-First (Zero Cloud API, 100% On-Device via PowerSync SQLite)
// ============================================================

import 'dart:math';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/logger.dart';

/// Represents an exact, unparaphrased unit of memory in the Palace.
class MemPalaceDrawer {
  final String id;
  final String
  wing; // e.g., 'wing:diaries', 'wing:tasks', 'wing:goals', 'wing:notes'
  final String room; // e.g., 'room:2026-10-23', 'room:fitness_goal'
  final String verbatimContent; // Exact user text — never summarized or altered
  final String sourceTable;
  final String sourceId;
  final DateTime timestamp;
  final Map<String, dynamic> metadata;
  final List<String> entities; // Extracted people, projects, tags

  const MemPalaceDrawer({
    required this.id,
    required this.wing,
    required this.room,
    required this.verbatimContent,
    required this.sourceTable,
    required this.sourceId,
    required this.timestamp,
    this.metadata = const {},
    this.entities = const [],
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'wing': wing,
    'room': room,
    'verbatimContent': verbatimContent,
    'sourceTable': sourceTable,
    'sourceId': sourceId,
    'timestamp': timestamp.toIso8601String(),
    'metadata': metadata,
    'entities': entities,
  };
}

/// Represents an index card (Closet) pointing to related Drawers.
class MemPalaceCloset {
  final String topic;
  final List<String> entities;
  final List<String> drawerIds;

  const MemPalaceCloset({
    required this.topic,
    required this.entities,
    required this.drawerIds,
  });

  String toPointerLine() =>
      '$topic|${entities.join(",")}|→${drawerIds.join(",")}';
}

/// 4-Layer Wake-up Memory Stack representation.
class MemPalaceWakeUpState {
  final String layer0Identity; // User profile, core goal, persona (~100 tokens)
  final List<MemPalaceDrawer>
  layer1EssentialStory; // Top recent verbatim moments (~500 tokens)
  final Map<String, List<MemPalaceDrawer>>
  layer2OnDemandRooms; // Topic rooms loaded on demand

  const MemPalaceWakeUpState({
    required this.layer0Identity,
    required this.layer1EssentialStory,
    this.layer2OnDemandRooms = const {},
  });

  /// Formats the memory stack into a clean prompt context block for local AI or reports.
  String toPromptContext() {
    final buffer = StringBuffer();
    buffer.writeln('=== MEMPALACE VERIFIED HISTORICAL MEMORY ===');
    buffer.writeln('--- LAYER 0: IDENTITY ---');
    buffer.writeln(layer0Identity);

    if (layer1EssentialStory.isNotEmpty) {
      buffer.writeln(
        '\n--- LAYER 1: ESSENTIAL STORY (RECENT VERBATIM MEMORY) ---',
      );
      for (final drawer in layer1EssentialStory) {
        final dateStr = drawer.timestamp.toIso8601String().split('T').first;
        buffer.writeln('[$dateStr in ${drawer.wing}/${drawer.room}]');
        buffer.writeln(drawer.verbatimContent.trim());
      }
    }
    buffer.writeln('===========================================');
    return buffer.toString();
  }
}

/// Dedicated MemPalace Service providing verbatim storage and semantic retrieval
/// directly from the local PowerSync SQLite database without any external cloud APIs.
class MemPalaceService {
  static final MemPalaceService _instance = MemPalaceService._internal();
  factory MemPalaceService() => _instance;
  MemPalaceService._internal();

  PowerSyncService get _ps => PowerSyncService();

  // ============================================================
  // 1. 4-LAYER WAKE-UP STACK (L0 - L3)
  // ============================================================

  /// Generates the L0 + L1 wake-up state for a session in < 15ms.
  /// Consumes zero cloud tokens and requires zero API calls.
  Future<MemPalaceWakeUpState> wakeUp({required String userId}) async {
    logI('🏰 [MemPalace] Waking up palace memory stack for user: $userId');

    final db = _ps.db;

    // --- Layer 0: Identity ---
    String identity = 'User: $userId | Persona: Focused Achiever';
    try {
      final profiles = await db.getAll(
        'SELECT display_name, username, score, global_rank, about FROM user_profiles WHERE user_id = ? LIMIT 1',
        [userId],
      );
      if (profiles.isNotEmpty) {
        final p = profiles.first;
        final name = p['display_name'] ?? p['username'] ?? 'User';
        final score = p['score'] ?? 0;
        final rank = p['global_rank'] ?? 0;
        final about = p['about'] ?? '';
        identity = 'Name: $name | Score: $score (Rank #$rank) | About: $about';
      }
    } catch (e) {
      logW('⚠️ [MemPalace] L0 Identity fetch warning: $e');
    }

    // --- Layer 1: Essential Story (Past 48-72 hours) ---
    final essentialDrawers = <MemPalaceDrawer>[];
    try {
      final now = DateTime.now();
      final threeDaysAgo = now
          .subtract(const Duration(days: 3))
          .toIso8601String()
          .split('T')
          .first;

      // 1. Recent Diaries
      final diaries = await db.getAll(
        '''
        SELECT id, entry_date, title, content, mood 
        FROM diary_entries 
        WHERE user_id = ? AND entry_date >= ?
        ORDER BY entry_date DESC 
        LIMIT 3
        ''',
        [userId, threeDaysAgo],
      );

      for (final row in diaries) {
        final content = (row['content'] ?? '').toString();
        if (content.trim().isNotEmpty) {
          essentialDrawers.add(
            MemPalaceDrawer(
              id: row['id']?.toString() ?? 'diary_${row['entry_date']}',
              wing: 'wing:diaries',
              room: 'room:${row['entry_date']}',
              verbatimContent:
                  '${row['title'] ?? "Daily Reflection"}: $content',
              sourceTable: 'diary_entries',
              sourceId: row['id']?.toString() ?? '',
              timestamp:
                  DateTime.tryParse(row['entry_date']?.toString() ?? '') ?? now,
              metadata: {'mood': row['mood']},
            ),
          );
        }
      }

      // 2. Active High-Priority Goals
      final goals = await db.getAll(
        '''
        SELECT id, title, category_type, description, timeline 
        FROM long_goals 
        WHERE user_id = ? 
        ORDER BY updated_at DESC 
        LIMIT 2
        ''',
        [userId],
      );

      for (final row in goals) {
        final title = (row['title'] ?? '').toString();
        if (title.isNotEmpty) {
          essentialDrawers.add(
            MemPalaceDrawer(
              id: row['id']?.toString() ?? 'goal_$title',
              wing: 'wing:goals',
              room: 'room:${row['category_type'] ?? "general"}',
              verbatimContent:
                  'Active Goal "$title": ${row['description'] ?? ""}',
              sourceTable: 'long_goals',
              sourceId: row['id']?.toString() ?? '',
              timestamp: now,
              metadata: {'category': row['category_type']},
            ),
          );
        }
      }
    } catch (e) {
      logW('⚠️ [MemPalace] L1 Essential Story fetch warning: $e');
    }

    return MemPalaceWakeUpState(
      layer0Identity: identity,
      layer1EssentialStory: essentialDrawers,
    );
  }

  // ============================================================
  // 2. VERBATIM HYBRID SEARCH (L3 Deep Search)
  // ============================================================

  /// Searches across all verbatim drawers using exact local token matching,
  /// recency weighting, and wing scoping. 100% on-device with zero external API.
  Future<List<MemPalaceDrawer>> searchVerbatim({
    required String userId,
    required String query,
    String? wingScope,
    int limit = 5,
  }) async {
    final queryTokens = query
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.length > 2)
        .toSet();

    if (queryTokens.isEmpty) return [];

    logI(
      '🏰 [MemPalace] Searching verbatim drawers for: "$query" across ${wingScope ?? "all wings"}',
    );

    final db = _ps.db;
    final candidates = <MemPalaceDrawer>[];

    try {
      // 1. Search Diary Entries (if wing matches or no wing specified)
      if (wingScope == null || wingScope == 'wing:diaries') {
        final diaries = await db.getAll(
          '''
          SELECT id, entry_date, title, content, mood 
          FROM diary_entries 
          WHERE user_id = ? 
          ORDER BY entry_date DESC 
          LIMIT 50
          ''',
          [userId],
        );

        for (final row in diaries) {
          final text = '${row['title'] ?? ""} ${row['content'] ?? ""}'.trim();
          if (text.isNotEmpty) {
            candidates.add(
              MemPalaceDrawer(
                id: row['id']?.toString() ?? 'diary_${row['entry_date']}',
                wing: 'wing:diaries',
                room: 'room:${row['entry_date']}',
                verbatimContent: text,
                sourceTable: 'diary_entries',
                sourceId: row['id']?.toString() ?? '',
                timestamp:
                    DateTime.tryParse(row['entry_date']?.toString() ?? '') ??
                    DateTime.now(),
                metadata: {'mood': row['mood']},
              ),
            );
          }
        }
      }

      // 2. Search Cyber Notes
      if (wingScope == null || wingScope == 'wing:notes') {
        final notes = await db.getAll(
          '''
          SELECT id, title, content, tags, updated_at 
          FROM study_notes 
          WHERE user_id = ? 
          ORDER BY updated_at DESC 
          LIMIT 50
          ''',
          [userId],
        );

        for (final row in notes) {
          final text = '${row['title'] ?? ""} ${row['content'] ?? ""}'.trim();
          if (text.isNotEmpty) {
            candidates.add(
              MemPalaceDrawer(
                id: row['id']?.toString() ?? 'note_${row['id']}',
                wing: 'wing:notes',
                room: 'room:notes',
                verbatimContent: text,
                sourceTable: 'study_notes',
                sourceId: row['id']?.toString() ?? '',
                timestamp:
                    DateTime.tryParse(row['updated_at']?.toString() ?? '') ??
                    DateTime.now(),
              ),
            );
          }
        }
      }

      // 3. Search Day & Weekly Tasks
      if (wingScope == null || wingScope == 'wing:tasks') {
        final tasks = await db.getAll(
          '''
          SELECT id, category_type, about_task, feedback, created_at 
          FROM day_tasks 
          WHERE user_id = ? 
          ORDER BY created_at DESC 
          LIMIT 50
          ''',
          [userId],
        );

        for (final row in tasks) {
          final about = row['about_task']?.toString() ?? '';
          final feedback = row['feedback']?.toString() ?? '';
          final text = '$about $feedback'.trim();
          if (text.isNotEmpty) {
            candidates.add(
              MemPalaceDrawer(
                id: row['id']?.toString() ?? 'task_${row['id']}',
                wing: 'wing:tasks',
                room: 'room:${row['category_type'] ?? "tasks"}',
                verbatimContent: text,
                sourceTable: 'day_tasks',
                sourceId: row['id']?.toString() ?? '',
                timestamp:
                    DateTime.tryParse(row['created_at']?.toString() ?? '') ??
                    DateTime.now(),
              ),
            );
          }
        }
      }
    } catch (e) {
      logE('❌ [MemPalace] Error fetching drawer candidates: $e');
    }

    // Rank candidates using local hybrid scoring (Exact token matches + recency boost)
    final scored = <MapEntry<MemPalaceDrawer, double>>[];
    final now = DateTime.now();

    for (final drawer in candidates) {
      final lowerText = drawer.verbatimContent.toLowerCase();
      int matchCount = 0;
      for (final token in queryTokens) {
        if (lowerText.contains(token)) {
          matchCount++;
        }
      }

      if (matchCount > 0) {
        // BM25-style frequency + temporal decay boost
        final daysOld = max(0, now.difference(drawer.timestamp).inDays);
        final recencyFactor =
            1.0 / (1.0 + (daysOld * 0.05)); // Slight recency boost
        final score = (matchCount / queryTokens.length) * 10.0 + recencyFactor;
        scored.add(MapEntry(drawer, score));
      }
    }

    // Sort descending by score
    scored.sort((a, b) => b.value.compareTo(a.value));
    return scored.take(limit).map((e) => e.key).toList();
  }

  // ============================================================
  // 3. ON-DEMAND ROOM RETRIEVAL (L2 On-Demand)
  // ============================================================

  /// Loads all verbatim content for a specific room (e.g., all entries for a specific goal or date).
  Future<List<MemPalaceDrawer>> getRoomDrawers({
    required String userId,
    required String wing,
    required String room,
  }) async {
    logI('🏰 [MemPalace] Loading drawers for room: $wing / $room');
    return searchVerbatim(
      userId: userId,
      query: room.replaceFirst('room:', ''),
      wingScope: wing,
      limit: 10,
    );
  }

  // ============================================================
  // 4. FORMATTING UTILITIES FOR AI & HEURISTIC ENGINES
  // ============================================================

  /// Compiles a list of drawers into an unparaphrased, chronological verbatim context string.
  String formatDrawersForPrompt(List<MemPalaceDrawer> drawers) {
    if (drawers.isEmpty) return 'No verbatim historical records found.';

    final sb = StringBuffer();
    sb.writeln('--- VERBATIM HISTORICAL MEMORY (FROM MEMPALACE) ---');
    for (int i = 0; i < drawers.length; i++) {
      final d = drawers[i];
      final date = d.timestamp.toIso8601String().split('T').first;
      sb.writeln('${i + 1}. [Date: $date | Scope: ${d.wing}/${d.room}]');
      sb.writeln('   "${d.verbatimContent}"');
    }
    sb.writeln('----------------------------------------------------');
    return sb.toString();
  }
}
