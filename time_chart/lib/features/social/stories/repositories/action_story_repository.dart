// ============================================================
// FILE: lib/features/social/stories/repositories/action_story_repository.dart
// PURPOSE: PowerSync SQLite & Supabase persistence for 24h Action Stories using unified 'posts' table
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import '../models/action_story_model.dart';

class ActionStoryRepository {
  static final ActionStoryRepository _instance =
      ActionStoryRepository._internal();
  factory ActionStoryRepository({
    PowerSyncService? powerSync,
    SupabaseClient? supabase,
  }) {
    if (powerSync != null || supabase != null) {
      return ActionStoryRepository._internal(
        powerSync: powerSync,
        supabase: supabase,
      );
    }
    return _instance;
  }
  ActionStoryRepository._internal({
    PowerSyncService? powerSync,
    SupabaseClient? supabase,
  }) : _powerSync = powerSync ?? PowerSyncService(),
       _injectedSupabase = supabase;

  final PowerSyncService _powerSync;
  final SupabaseClient? _injectedSupabase;
  SupabaseClient get _supabase => _injectedSupabase ?? Supabase.instance.client;
  static const String _postsTable = 'posts';

  String get currentUserId =>
      _powerSync.currentUserId ?? _supabase.auth.currentUser?.id ?? '';

  /// Create and publish a new 24h Proof-of-Action Story in the posts table (post_type = 'story').
  Future<ActionStoryItem?> createStory(ActionStoryItem story) async {
    try {
      final effectiveUserId = story.userId.isNotEmpty
          ? story.userId
          : currentUserId;
      final storyId = story.id.isNotEmpty ? story.id : const Uuid().v4();
      final now = DateTime.now().toUtc();

      final model = story.copyWith(
        id: storyId,
        userId: effectiveUserId,
        createdAt: now,
        expiresAt: story.expiresAt ?? now.add(const Duration(hours: 24)),
      );

      final isVideo =
          model.mediaUrl.toLowerCase().endsWith('.mp4') ||
          model.mediaUrl.toLowerCase().endsWith('.mov') ||
          model.mediaUrl.toLowerCase().endsWith('.avi');

      final mediaItem = {
        'id': '',
        'url': model.mediaUrl,
        'type': isVideo ? 'video' : 'image',
        'thumbnail': null,
      };

      final articleData = {
        'story_type': model.type.name,
        'duration_seconds': model.durationSeconds,
        if (model.taskTitle != null) 'task_title': model.taskTitle,
        if (model.completionPercentage != null)
          'completion_percentage': model.completionPercentage,
        ...model.metadata,
      };

      final row = {
        'id': storyId,
        'user_id': effectiveUserId,
        'post_type': 'story',
        'caption': model.caption,
        'media': jsonEncode([mediaItem]),
        'media_count': 1,
        'article_data': jsonEncode(articleData),
        'visibility': 'public',
        'views_count': model.viewsCount,
        'reactions_count': jsonEncode({'total': model.cheersCount}),
        'created_at': now.toIso8601String(),
        'published_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      };

      await _powerSync.insert(_postsTable, row);
      logI(
        '📸 Created action story in posts table: $storyId (${model.type.name})',
      );

      if (_powerSync.isOnline) {
        try {
          await _supabase.from(_postsTable).upsert({
            ...row,
            'media': [mediaItem],
            'article_data': articleData,
            'reactions_count': {'total': model.cheersCount},
          });
          logI('✓ Story synced directly to Supabase posts: $storyId');
        } catch (supaErr) {
          logW('Direct Supabase story insert warning: $supaErr');
        }
      }

      return model;
    } catch (e) {
      logE('❌ Failed to insert story post', error: e);
      return null;
    }
  }

  /// Deletes associated story media file from Supabase storage and local cache
  Future<void> _deleteMediaFromStorage(String rawUrlOrPath) async {
    if (rawUrlOrPath.trim().isEmpty) return;
    try {
      final bucketName = MediaBucket.socialMedia.bucketName;
      String storagePath = rawUrlOrPath.trim();

      // Normalize if full URL or contains bucket prefix
      if (storagePath.contains('/$bucketName/')) {
        storagePath = storagePath.split('/$bucketName/').last;
      } else if (storagePath.startsWith('$bucketName/')) {
        storagePath = storagePath.substring('$bucketName/'.length);
      }
      if (storagePath.contains('?')) {
        storagePath = storagePath.split('?').first;
      }

      // 1. Delete from UniversalMediaService local cache, index, and background remote
      await UniversalMediaService().deleteSingle(
        mediaUrl: storagePath,
        bucket: MediaBucket.socialMedia,
      );

      // 2. Also directly remove from Supabase Storage bucket
      if (_powerSync.isOnline) {
        await _supabase.storage.from(bucketName).remove([storagePath]);
        logI(
          '🗑️ Deleted story storage media: $storagePath from bucket $bucketName',
        );
      }
    } catch (e) {
      logW('Warning deleting story storage media $rawUrlOrPath: $e');
    }
  }

  /// Delete a story (owned by current user) and its storage bucket media.
  /// Postgres ON DELETE CASCADE removes associated child records safely.
  Future<bool> deleteStory(String storyId) async {
    try {
      final ownUid = currentUserId;
      if (ownUid.isEmpty) return false;

      // 1. Delete media from storage bucket only for own story
      List<dynamic> mediaItems = [];
      String? ownerId;
      if (_powerSync.isInitialized) {
        try {
          final rows = await _powerSync.executeQuery(
            'SELECT user_id, media FROM posts WHERE id = ?',
            parameters: [storyId],
          );
          if (rows.isNotEmpty) {
            ownerId = rows.first['user_id']?.toString();
            if (ownerId != null && ownerId != ownUid) {
              return false;
            }
            if (rows.first['media'] != null) {
              final m = rows.first['media'];
              if (m is String) {
                try {
                  mediaItems = jsonDecode(m);
                } catch (_) {}
              } else if (m is List) {
                mediaItems = m;
              }
            }
          }
        } catch (_) {}
      }

      if (mediaItems.isEmpty && _powerSync.isOnline) {
        try {
          final res = await _supabase
              .from(_postsTable)
              .select('user_id, media')
              .eq('id', storyId)
              .eq('user_id', ownUid)
              .maybeSingle();
          if (res != null && res['media'] != null) {
            ownerId = res['user_id']?.toString();
            final m = res['media'];
            if (m is String) {
              try {
                mediaItems = jsonDecode(m);
              } catch (_) {}
            } else if (m is List) {
              mediaItems = m;
            }
          }
        } catch (_) {}
      }

      for (final item in mediaItems) {
        final url = (item is Map) ? item['url']?.toString() : item?.toString();
        if (url != null && url.isNotEmpty) {
          await _deleteMediaFromStorage(url);
        }
      }

      // 2. Delete ONLY own posts row (server FK cascades reactions/comments/views)
      await _powerSync.delete(_postsTable, storyId);
      if (_powerSync.isOnline) {
        try {
          await _supabase
              .from(_postsTable)
              .delete()
              .eq('id', storyId)
              .eq('user_id', ownUid);
        } catch (_) {}
      }
      logI('🗑️ Deleted story post and storage media: $storyId');
      return true;
    } catch (e) {
      logE('❌ Failed to delete story post $storyId', error: e);
      return false;
    }
  }

  /// Automatically deletes the current user's expired story posts (>24 hours)
  /// and their storage bucket media; global expired stories are cleaned server-side via RPC.
  Future<void> cleanupExpiredStories() async {
    try {
      final ownUid = currentUserId;
      final now = DateTime.now().toUtc();
      final cutoffIso = now
          .subtract(const Duration(hours: 24))
          .toIso8601String();

      final Set<String> expiredIds = {};
      final List<String> mediaUrlsToDelete = [];

      if (ownUid.isNotEmpty) {
        // 1. Identify ONLY current user's expired stories in local SQLite
        if (_powerSync.isInitialized) {
          try {
            final rows = await _powerSync.executeQuery(
              '''
              SELECT id, media FROM posts
              WHERE user_id = ?
                AND LOWER(TRIM(post_type)) = 'story'
                AND (
                  (julianday('now') - julianday(created_at)) * 24 > 24
                  OR created_at < ?
                )
              ''',
              parameters: [ownUid, cutoffIso],
            );
            for (final r in rows) {
              final id = r['id']?.toString();
              if (id != null && id.isNotEmpty) expiredIds.add(id);

              final m = r['media'];
              if (m != null) {
                List<dynamic> items = [];
                if (m is String) {
                  try {
                    items = jsonDecode(m);
                  } catch (_) {}
                } else if (m is List) {
                  items = m;
                }
                for (final item in items) {
                  final url = (item is Map)
                      ? item['url']?.toString()
                      : item?.toString();
                  if (url != null && url.isNotEmpty) mediaUrlsToDelete.add(url);
                }
              }
            }
          } catch (sqliteErr) {
            logW('Local expired stories query error: $sqliteErr');
          }
        }

        // 2. Identify ONLY current user's expired stories in Supabase (if online)
        if (_powerSync.isOnline) {
          try {
            final onlineExpired = await _supabase
                .from(_postsTable)
                .select('id, media')
                .eq('user_id', ownUid)
                .eq('post_type', 'story')
                .lt('created_at', cutoffIso)
                .limit(200);
            for (final r in onlineExpired) {
              final id = r['id']?.toString();
              if (id != null && id.isNotEmpty) expiredIds.add(id);

              final m = r['media'];
              if (m != null) {
                List<dynamic> items = [];
                if (m is String) {
                  try {
                    items = jsonDecode(m);
                  } catch (_) {}
                } else if (m is List) {
                  items = m;
                }
                for (final item in items) {
                  final url = (item is Map)
                      ? item['url']?.toString()
                      : item?.toString();
                  if (url != null && url.isNotEmpty) mediaUrlsToDelete.add(url);
                }
              }
            }
          } catch (supaErr) {
            logW('Online expired stories lookup warning: $supaErr');
          }
        }
      }

      if (expiredIds.isNotEmpty) {
        logI(
          '🧹 Auto-deleting ${expiredIds.length} own expired stories (>24h) and ${mediaUrlsToDelete.length} storage files...',
        );

        // 3. Delete own media files from Supabase Storage bucket and local cache
        for (final url in mediaUrlsToDelete) {
          await _deleteMediaFromStorage(url);
        }

        // 4. Delete ONLY own expired story post rows locally (never queue cross-user child row deletes)
        if (_powerSync.isInitialized) {
          for (final id in expiredIds) {
            try {
              await _powerSync.delete(_postsTable, id);
            } catch (e) {
              logW('Error auto-deleting local expired story $id: $e');
            }
          }
        }
      }

      // 5. Execute server-side story cleanup RPC (or own-row fallback)
      if (_powerSync.isOnline) {
        try {
          final res = await _supabase.rpc('cron_cleanup_expired_stories');
          logI('✓ Server-side story cleanup executed successfully: $res');
        } catch (rpcErr) {
          logW('Server-side story cleanup RPC fallback: $rpcErr');
          if (ownUid.isNotEmpty && expiredIds.isNotEmpty) {
            try {
              await _supabase
                  .from(_postsTable)
                  .delete()
                  .eq('user_id', ownUid)
                  .inFilter('id', expiredIds.toList());
            } catch (supaErr) {
              logW('Supabase own expired stories delete error: $supaErr');
            }
          }
        }
      }
    } catch (e) {
      logE('❌ Error during cleanupExpiredStories', error: e);
    }
  }

  /// Record a view for a story using unified post_views and posts.views_count
  Future<void> recordView(String storyId, String viewerId) async {
    if (storyId.isEmpty || viewerId.isEmpty) return;
    try {
      final existing = await _powerSync.executeQuery(
        'SELECT id FROM post_views WHERE post_id = ? AND user_id = ? LIMIT 1',
        parameters: [storyId, viewerId],
      );

      if (existing.isEmpty) {
        final viewId = const Uuid().v4();
        final nowStr = DateTime.now().toUtc().toIso8601String();
        final viewData = {
          'id': viewId,
          'post_id': storyId,
          'user_id': viewerId,
          'view_date': nowStr.split('T').first,
          'view_source': 'story',
          'completed': 1,
          'created_at': nowStr,
          'updated_at': nowStr,
        };

        await _powerSync.insert('post_views', viewData);

        if (_powerSync.isOnline) {
          try {
            await _supabase.rpc(
              'record_view',
              params: {
                'p_post_id': storyId,
                'p_user_id': viewerId,
                'p_view_source': 'story',
                'p_completed': true,
              },
            );
          } catch (_) {
            try {
              await _supabase.from('post_views').upsert(viewData);
            } catch (_) {}
          }
        }
      }

      logI('👀 Recorded view for story $storyId by $viewerId');
    } catch (e) {
      logW('Warning recording story view: $e');
    }
  }

  /// Record a cheer (reaction emoji like 🔥, ⚡, 👏) using unified reactions table
  Future<void> recordCheer(
    String storyId,
    String viewerId,
    String cheerEmoji,
  ) async {
    if (storyId.isEmpty || viewerId.isEmpty) return;
    try {
      final reactionId = const Uuid().v4();
      final nowStr = DateTime.now().toUtc().toIso8601String();
      // Map emojis to valid check constraint reaction_type values:
      // ('like', 'love', 'celebrate', 'support', 'insightful', 'curious', 'haha', 'wow', 'sad', 'angry', 'dislike')
      String validReactionType = 'celebrate';
      if (cheerEmoji == '⚡') {
        validReactionType = 'insightful';
      } else if (cheerEmoji == '👏') {
        validReactionType = 'support';
      } else if (const [
        'like',
        'love',
        'celebrate',
        'support',
        'insightful',
        'curious',
        'haha',
        'wow',
        'sad',
        'angry',
        'dislike',
      ].contains(cheerEmoji)) {
        validReactionType = cheerEmoji;
      }

      final reactionData = {
        'id': reactionId,
        'user_id': viewerId,
        'target_type': 'post',
        'target_id': storyId,
        'reaction_type': validReactionType,
        'created_at': nowStr,
        'updated_at': nowStr,
      };

      await _powerSync.insert('reactions', reactionData);

      if (_powerSync.isOnline) {
        try {
          await _supabase.from('reactions').upsert(reactionData);
        } catch (_) {}
      }

      logI('🔥 Cheered story $storyId with $cheerEmoji');
    } catch (e) {
      logE('❌ Failed to record cheer', error: e);
    }
  }

  List<UserStoryGroup> _cachedStoryGroups = [];
  List<UserStoryGroup> get cachedStoryGroups => _cachedStoryGroups;

  List<UserStoryGroup> _buildGroups(
    Iterable<Map<String, dynamic>> rows,
    bool Function(String) isMyStory,
  ) {
    final Map<String, List<ActionStoryItem>> userStories = {};
    final Map<String, Map<String, dynamic>> userMeta = {};

    for (final row in rows) {
      final uid = row['user_id']?.toString() ?? '';
      if (uid.isEmpty) continue;

      final isViewed =
          row['is_viewed_by_me'] == 1 || row['is_viewed_by_me'] == true;
      final item = ActionStoryItem.fromPostRow(row, isViewed);

      // Filter expired stories (>24h) safely in Dart
      if (item.isExpired) continue;

      userStories.putIfAbsent(uid, () => []).add(item);
      userMeta.putIfAbsent(
        uid,
        () => {
          'username': row['username']?.toString() ?? 'creator',
          'display_name':
              row['display_name']?.toString() ??
              row['username']?.toString() ??
              'Creator',
          'profile_url': row['profile_url']?.toString(),
        },
      );
    }

    final List<UserStoryGroup> groups = [];
    String? primaryMyUid;
    for (final uid in userStories.keys) {
      if (isMyStory(uid)) {
        primaryMyUid = uid;
        break;
      }
    }

    // If current user has active stories, put them first
    if (primaryMyUid != null) {
      final myStories = userStories[primaryMyUid]!;
      final meta = userMeta[primaryMyUid]!;
      groups.add(
        UserStoryGroup(
          userId: primaryMyUid,
          username: meta['username'],
          displayName: meta['display_name'],
          avatarUrl: meta['profile_url'],
          isCurrentUser: true,
          stories: myStories,
        ),
      );
    }

    // Add other users' stories
    userStories.forEach((uid, stories) {
      if (uid == primaryMyUid || isMyStory(uid)) return;
      final meta = userMeta[uid]!;
      groups.add(
        UserStoryGroup(
          userId: uid,
          username: meta['username'],
          displayName: meta['display_name'],
          avatarUrl: meta['profile_url'],
          isCurrentUser: false,
          stories: stories,
        ),
      );
    });

    _cachedStoryGroups = groups;
    return groups;
  }

  /// Direct fetch of active stories combining local SQLite and online Supabase
  Future<List<UserStoryGroup>> fetchActiveStoryGroups(
    String currentUserId,
  ) async {
    // Automatically trigger background deletion of any stories older than 24h
    unawaited(cleanupExpiredStories());

    final authUid = Supabase.instance.client.auth.currentUser?.id ?? '';
    final psUid = _powerSync.currentUserId ?? '';
    final effectiveUid = currentUserId.isNotEmpty
        ? currentUserId
        : (authUid.isNotEmpty ? authUid : psUid);

    final myUids = {
      if (effectiveUid.isNotEmpty) effectiveUid,
      if (authUid.isNotEmpty) authUid,
      if (psUid.isNotEmpty) psUid,
    };

    bool isMyStory(String uid) {
      if (uid.isEmpty) return false;
      return myUids.contains(uid);
    }

    final Map<String, Map<String, dynamic>> combinedRows = {};

    // 1. Query PowerSync SQLite if initialized (strictly last 24h)
    try {
      if (_powerSync.isInitialized) {
        final sqliteRows = await _powerSync.executeQuery(
          '''
          SELECT 
            p.*,
            ui.username,
            ui.display_name,
            ui.profile_url,
            (SELECT 1 FROM post_views pv WHERE pv.post_id = p.id AND pv.user_id = ?) as is_viewed_by_me
          FROM posts p
          LEFT JOIN user_profiles ui ON (p.user_id = ui.user_id OR p.user_id = ui.id)
          WHERE LOWER(TRIM(p.post_type)) = 'story'
            AND (julianday('now') - julianday(p.created_at)) * 24 <= 24
          ORDER BY p.created_at ASC
          LIMIT 200
          ''',
          parameters: [effectiveUid],
        );
        for (final row in sqliteRows) {
          final id = row['id']?.toString() ?? '';
          if (id.isNotEmpty) combinedRows[id] = row;
        }
      }
    } catch (e) {
      logW('Error querying stories from local SQLite: $e');
    }

    // 2. Query Supabase directly (strictly last 24h, guarantees newly posted stories are immediately found)
    try {
      final supaClient = Supabase.instance.client;
      final cutoffIso = DateTime.now()
          .toUtc()
          .subtract(const Duration(hours: 24))
          .toIso8601String();
      final onlineRows = await supaClient
          .from('posts')
          .select('*')
          .eq('post_type', 'story')
          .gte('created_at', cutoffIso)
          .order('created_at', ascending: false)
          .limit(200);

      for (final row in (onlineRows as List).reversed) {
        final rowMap = Map<String, dynamic>.from(row as Map);
        final id = rowMap['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        if (!combinedRows.containsKey(id)) {
          combinedRows[id] = {...rowMap, 'is_viewed_by_me': 0};
        }
      }
    } catch (supaErr) {
      logW('Error querying stories from Supabase: $supaErr');
    }

    // 3. For any rows missing username or display_name, look up profiles
    final missingProfileUids = combinedRows.values
        .where((r) => r['username'] == null || r['display_name'] == null)
        .map((r) => r['user_id']?.toString() ?? '')
        .where((uid) => uid.isNotEmpty)
        .toSet();

    if (missingProfileUids.isNotEmpty) {
      try {
        final profileRows = await Supabase.instance.client
            .from('user_profiles')
            .select('user_id, username, display_name, profile_url')
            .inFilter('user_id', missingProfileUids.toList());
        final Map<String, Map<String, dynamic>> profilesByUid = {};
        for (final p in profileRows) {
          final uid = p['user_id']?.toString() ?? '';
          if (uid.isNotEmpty) profilesByUid[uid] = p;
        }
        for (final id in combinedRows.keys) {
          final uid = combinedRows[id]!['user_id']?.toString() ?? '';
          if (profilesByUid.containsKey(uid)) {
            final p = profilesByUid[uid]!;
            combinedRows[id] = {
              ...combinedRows[id]!,
              'username': p['username'],
              'display_name': p['display_name'],
              'profile_url': p['profile_url'],
            };
          }
        }
      } catch (_) {}
    }

    final groups = _buildGroups(combinedRows.values, isMyStory);
    logI(
      '📸 Active stories loaded: groups=${groups.length}, totalStories=${combinedRows.length}',
    );
    return groups;
  }

  /// Stream active stories from posts table grouped by user in real time
  Stream<List<UserStoryGroup>> watchActiveStoryGroups(
    String currentUserId,
  ) async* {
    if (_cachedStoryGroups.isNotEmpty) {
      yield _cachedStoryGroups;
    }

    // Fetch combined initial data
    final initial = await fetchActiveStoryGroups(currentUserId);
    yield initial;

    // Listen to SQLite updates
    if (_powerSync.isInitialized) {
      yield* _powerSync
          .watchQuery(
            '''
        SELECT 
          p.*,
          ui.username,
          ui.display_name,
          ui.profile_url,
          (SELECT 1 FROM post_views pv WHERE pv.post_id = p.id AND pv.user_id = ?) as is_viewed_by_me
        FROM posts p
        LEFT JOIN user_profiles ui ON (p.user_id = ui.user_id OR p.user_id = ui.id)
        WHERE LOWER(TRIM(p.post_type)) = 'story'
          AND (julianday('now') - julianday(p.created_at)) * 24 <= 24
        ORDER BY p.created_at ASC
        LIMIT 200
        ''',
            parameters: [currentUserId],
          )
          .asyncMap((_) async {
            return await fetchActiveStoryGroups(currentUserId);
          });
    }
  }
}
