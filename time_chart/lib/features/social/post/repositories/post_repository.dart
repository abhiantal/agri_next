import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/post_model.dart';
import '../../../../widgets/logger.dart';
import '../../../../services/powersync_service.dart';
import '../../../../notifications/services/subscription_notification_service.dart';

class PostRepository {
  final PowerSyncService _powerSync;
  final SupabaseClient? _injectedSupabase;
  SupabaseClient get _supabase => _injectedSupabase ?? Supabase.instance.client;
  static bool _hasRepairedLegacy = false;

  PostRepository({PowerSyncService? powerSync, SupabaseClient? supabase})
    : _powerSync = powerSync ?? PowerSyncService(),
      _injectedSupabase = supabase;

  void _ensureRepaired() {
    if (_hasRepairedLegacy) return;
    _hasRepairedLegacy = true;
    repairLegacyTextPostsWithMedia();
  }

  // ============================================================
  // CREATE POST
  // ============================================================
  Future<PostModel?> createPost({
    required String userId,
    String? id,
    PostType? postType,
    String? caption,
    List<PostMedia> media = const [],
    PostVisibility visibility = PostVisibility.public,
    ArticleData? articleData,
    PollData? pollData,
    int? durationSeconds,
    String? thumbnailUrl,
    AdData? adData,
    bool? includeCalendar,
    bool isPinned = false,
    String? sourceType,
    String? sourceId,
    String? repostedByUsername,
  }) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();

      final typeResolved = _resolvePostType(postType, media, pollData != null);
      final insertData = {
        'id': id ?? const Uuid().v4(),
        'user_id': userId,
        'post_type': typeResolved,
        'caption': caption,
        'media': jsonEncode(media.map((m) => m.toJson()).toList()),
        'media_count': media.length,
        'visibility': visibility.name,
        'article_data': articleData != null
            ? jsonEncode(articleData.toJson())
            : null,
        'poll_data': pollData != null ? jsonEncode(pollData.toJson()) : null,
        'published_at': now,
        'created_at': now,
        'updated_at': now,
        'comments_count': 0,
        'reposts_count': 0,
        'views_count': 0,
        'ad_data': adData != null ? jsonEncode(adData.toJson()) : null,
        'is_sponsored': adData != null ? 1 : 0,
        'include_calendar': includeCalendar == true ? 1 : 0,
        'include_gallery': 0,
        'is_pinned': isPinned ? 1 : 0,
        'source_type': ?sourceType,
        'source_id': ?sourceId,
      };

      await _powerSync.insert('posts', insertData);
      SubscriptionNotificationService()
          .checkSocialPostLimitsOffline(userId)
          .ignore();

      if (_powerSync.isOnline) {
        try {
          final supabaseData = Map<String, dynamic>.from(insertData);
          if (supabaseData['media'] is String) {
            supabaseData['media'] = jsonDecode(supabaseData['media'] as String);
          }
          if (supabaseData['article_data'] is String) {
            supabaseData['article_data'] = jsonDecode(
              supabaseData['article_data'] as String,
            );
          }
          if (supabaseData['poll_data'] is String) {
            supabaseData['poll_data'] = jsonDecode(
              supabaseData['poll_data'] as String,
            );
          }
          if (supabaseData['ad_data'] is String) {
            supabaseData['ad_data'] = jsonDecode(
              supabaseData['ad_data'] as String,
            );
          }
          supabaseData['is_pinned'] = isPinned;
          supabaseData['is_sponsored'] = adData != null;
          supabaseData['include_calendar'] = includeCalendar == true;
          supabaseData['include_gallery'] = false;
          await Supabase.instance.client.from('posts').upsert(supabaseData);
        } catch (supaErr) {
          logW('Direct Supabase insert warning: $supaErr');
        }
      }

      // Fetch the created post back
      return await getPostById(insertData['id'] as String);
    } catch (e) {
      logE('creating post: $e');
      return null;
    }
  }

  Future<PostModel?> createPostFromSource({
    required String postType,
    required String? sourceId,
    String? caption,
    String visibility = 'public',
    bool includeCalendar = false,
    bool includeGallery = false,
    List<PostMedia> media = const [],
    bool isPinned = false,
  }) async {
    final actualCaption = caption;
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return null;

      final now = DateTime.now().toUtc().toIso8601String();

      final insertData = {
        'id': const Uuid().v4(),
        'user_id': userId,
        'post_type': postType,
        'source_type': postType,
        'source_id': (sourceId != null && sourceId.isNotEmpty)
            ? sourceId
            : null,
        'caption': actualCaption,
        'visibility': visibility,
        'published_at': now,
        'created_at': now,
        'updated_at': now,
        'comments_count': 0,
        'reposts_count': 0,
        'views_count': 0,
        'allow_comments': 1,
        'allow_reactions': 1,
        'allow_reposts': 1,
        'allow_saves': 1,
        'media': jsonEncode(media.map((m) => m.toJson()).toList()),
        'media_count': media.length,
        'include_calendar': includeCalendar ? 1 : 0,
        'include_gallery': includeGallery ? 1 : 0,
        'is_pinned': isPinned ? 1 : 0,
      };

      await _powerSync.insert('posts', insertData);

      if (_powerSync.isOnline) {
        try {
          final supabaseData = Map<String, dynamic>.from(insertData);
          if (supabaseData['media'] is String) {
            supabaseData['media'] = jsonDecode(supabaseData['media'] as String);
          }
          supabaseData['allow_comments'] = true;
          supabaseData['allow_reactions'] = true;
          supabaseData['allow_reposts'] = true;
          supabaseData['allow_saves'] = true;
          supabaseData['include_calendar'] = includeCalendar;
          supabaseData['include_gallery'] = includeGallery;
          supabaseData['is_pinned'] = isPinned;
          await Supabase.instance.client.from('posts').upsert(supabaseData);
        } catch (supaErr) {
          logW('Direct Supabase insert warning: $supaErr');
        }
      }

      // Update the source item's social_info if applicable
      final postId = insertData['id'] as String;
      String? tableName;
      switch (postType) {
        case 'day_task':
          tableName = 'day_tasks';
          break;
        case 'weekly_task':
          tableName = 'weekly_tasks';
          break;
        case 'long_goal':
          tableName = 'long_goals';
          break;
        case 'bucket_model':
          tableName = 'bucket_models';
          break;
        case 'diary_entry':
          tableName = 'diary_entries';
          break;
      }
      if (tableName != null && sourceId != null && sourceId.isNotEmpty) {
        final socialInfoMap = {
          'is_posted': true,
          'post_id': postId,
          'posted_at': now,
          'visibility': visibility,
          'likes_count': 0,
          'comments_count': 0,
          'shares_count': 0,
        };
        final socialInfoJson = jsonEncode(socialInfoMap);
        try {
          await _powerSync.update(tableName, {
            'social_info': socialInfoJson,
            'updated_at': now,
          }, sourceId);
        } catch (updateErr) {
          logW(
            'Could not update source social_info via powersync update: $updateErr',
          );
          await _powerSync.db.execute(
            'UPDATE $tableName SET social_info = ?, updated_at = ? WHERE id = ?',
            [socialInfoJson, now, sourceId],
          );
        }

        if (_powerSync.isOnline) {
          try {
            await Supabase.instance.client
                .from(tableName)
                .update({'social_info': socialInfoMap, 'updated_at': now})
                .eq('id', sourceId);
          } catch (supaUpdateErr) {
            logW('Direct Supabase source update warning: $supaUpdateErr');
          }
        }
      }

      return await getPostById(postId);
    } catch (e, s) {
      logE('❌ Error sharing source: $e\n$s');
      return null;
    }
  }

  // ============================================================
  // FETCH POSTS
  // ============================================================
  Future<PostModel?> getPostById(String postId) async {
    _ensureRepaired();
    await _powerSync.waitForReady();
    try {
      final localData = await _powerSync.querySingle(
        'SELECT * FROM posts WHERE id = ? OR source_id = ?',
        parameters: [postId, postId],
      );

      if (localData != null) {
        final parsed = _powerSync.parseJsonbFields(localData, [
          'media',
          'reactions_count',
          'poll_data',
          'article_data',
        ]);
        return PostModel.fromJson(parsed);
      }

      if (_powerSync.isOnline) {
        final onlineRes = await Supabase.instance.client
            .from('posts')
            .select('*')
            .or('id.eq.$postId,source_id.eq.$postId')
            .maybeSingle();
        if (onlineRes != null) {
          return PostModel.fromJson(onlineRes);
        }
      }

      return null;
    } catch (e) {
      logE('fetching post by id: $e');
      return null;
    }
  }

  Future<FeedPost?> getFeedPostById(String postId) async {
    try {
      if (!_powerSync.isInitialized) {
        await _powerSync.waitForReady(
          timeout: const Duration(milliseconds: 1500),
        );
      }
    } catch (_) {}

    try {
      if (_powerSync.isInitialized) {
        final result = await _powerSync
            .querySingle(
              '''
          SELECT p.*, ui.username, ui.display_name, ui.profile_url
          FROM posts p
          LEFT JOIN user_profiles ui ON (p.user_id = ui.user_id OR p.user_id = ui.id)
          WHERE p.id = ? OR p.source_id = ?
          ''',
              parameters: [postId, postId],
            )
            .timeout(const Duration(seconds: 2), onTimeout: () => null);

        if (result != null) {
          final parsed = _powerSync.parseJsonbFields(result, [
            'media',
            'reactions_count',
            'poll_data',
            'article_data',
          ]);
          final post = PostModel.fromJson(parsed);
          return FeedPost(
            post: post,
            username: result['username'],
            displayName: result['display_name'],
            profileUrl: result['profile_url'],
          );
        }
      }

      // Online fallback from Supabase
      try {
        dynamic onlineRes;
        try {
          onlineRes = await Supabase.instance.client
              .from('posts')
              .select('*, user_profiles(username, display_name, profile_url)')
              .or('id.eq.$postId,source_id.eq.$postId')
              .maybeSingle()
              .timeout(const Duration(seconds: 8), onTimeout: () => null);
        } catch (_) {
          onlineRes = await Supabase.instance.client
              .from('posts')
              .select('*')
              .or('id.eq.$postId,source_id.eq.$postId')
              .maybeSingle()
              .timeout(const Duration(seconds: 8), onTimeout: () => null);
        }
        if (onlineRes != null) {
          final rawMap = Map<String, dynamic>.from(onlineRes);
          await _enrichPostsWithUserProfiles([rawMap]);
          final ui = rawMap['user_profiles'] is List
              ? (rawMap['user_profiles'].isNotEmpty
                    ? rawMap['user_profiles'][0] as Map<String, dynamic>
                    : null)
              : rawMap['user_profiles'] as Map<String, dynamic>?;
          rawMap['username'] = ui?['username'] ?? rawMap['username'];
          rawMap['display_name'] =
              ui?['display_name'] ?? rawMap['display_name'];
          rawMap['profile_url'] = ui?['profile_url'] ?? rawMap['profile_url'];
          final post = PostModel.fromJson(rawMap);
          return FeedPost(
            post: post,
            username: rawMap['username'] as String?,
            displayName: rawMap['display_name'] as String?,
            profileUrl: rawMap['profile_url'] as String?,
          );
        }
      } catch (e) {
        logE('Remote post fallback error', error: e);
      }

      return null;
    } catch (e) {
      logE('Error fetching feed post by id', error: e);
      return null;
    }
  }

  /// Enriches raw post records with creator profiles (username, display_name, profile_url)
  /// from local PowerSync SQLite or remote Supabase if join was not performed or returned null.
  Future<void> _enrichPostsWithUserProfiles(
    List<Map<String, dynamic>> rawPosts,
  ) async {
    final missingUserIds = <String>{};
    for (final p in rawPosts) {
      final ui = p['user_profiles'];
      final hasProfile =
          (ui is Map && ui.isNotEmpty) || (ui is List && ui.isNotEmpty);
      if (!hasProfile &&
          (p['username'] == null || p['username'] == 'Unknown User')) {
        final uid = p['user_id']?.toString();
        if (uid != null && uid.isNotEmpty) {
          missingUserIds.add(uid);
        }
      }
    }

    if (missingUserIds.isEmpty) return;

    final profileMap = <String, Map<String, dynamic>>{};

    // 1. Query local PowerSync SQLite first
    try {
      final placeholders = List.filled(missingUserIds.length, '?').join(',');
      final localProfiles = await _powerSync.executeQuery(
        '''
        SELECT id, user_id, username, display_name, profile_url 
        FROM user_profiles 
        WHERE id IN ($placeholders) OR user_id IN ($placeholders)
        ''',
        parameters: [...missingUserIds, ...missingUserIds],
      );
      for (final row in localProfiles) {
        if (row['id'] != null) profileMap[row['id'].toString()] = row;
        if (row['user_id'] != null) profileMap[row['user_id'].toString()] = row;
      }
    } catch (_) {}

    // 2. Query remote Supabase if online and some are still missing
    final stillMissing = missingUserIds
        .where((uid) => !profileMap.containsKey(uid))
        .toList();
    if (stillMissing.isNotEmpty && _powerSync.isOnline) {
      try {
        final formattedIds = stillMissing.map((id) => '"$id"').join(',');
        final remoteProfiles = await Supabase.instance.client
            .from('user_profiles')
            .select('id, user_id, username, display_name, profile_url')
            .or('id.in.($formattedIds),user_id.in.($formattedIds)');

        for (final row in remoteProfiles) {
          if (row['id'] != null) {
            profileMap[row['id'].toString()] = row;
          }
          if (row['user_id'] != null) {
            profileMap[row['user_id'].toString()] = row;
          }
        }
      } catch (_) {}
    }

    // 3. Attach found profile info to rawPosts
    for (final p in rawPosts) {
      final uid = p['user_id']?.toString();
      if (uid != null && profileMap.containsKey(uid)) {
        final prof = profileMap[uid]!;
        p['username'] = prof['username'] ?? p['username'];
        p['display_name'] = prof['display_name'] ?? p['display_name'];
        p['profile_url'] = prof['profile_url'] ?? p['profile_url'];
        p['user_profiles'] = prof;
      }
    }
  }

  Future<List<FeedPost>> getHomeFeed({int limit = 20, int offset = 0}) async {
    _ensureRepaired();
    await _powerSync.waitForReady();
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;

    List<FeedPost> posts = [];
    if (_powerSync.isOnline) {
      logI('📡 Fetching home feed live from Supabase...');
      try {
        dynamic response;
        try {
          response = await Supabase.instance.client
              .from('posts')
              .select('*, user_profiles(username, display_name, profile_url)')
              .not('published_at', 'is', null)
              .neq('post_type', 'story')
              .order('is_pinned', ascending: false)
              .order('is_sponsored', ascending: false)
              .order('published_at', ascending: false)
              .range(offset, offset + limit - 1);
        } catch (e1) {
          logW('Supabase join query failed, trying plain select: $e1');
          response = await Supabase.instance.client
              .from('posts')
              .select('*')
              .not('published_at', 'is', null)
              .neq('post_type', 'story')
              .order('is_pinned', ascending: false)
              .order('is_sponsored', ascending: false)
              .order('published_at', ascending: false)
              .range(offset, offset + limit - 1);
        }

        if (response is List) {
          final rawList = response
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          await _enrichPostsWithUserProfiles(rawList);

          posts = rawList.map((e) {
            final ui = e['user_profiles'] is List
                ? (e['user_profiles'].isNotEmpty
                      ? e['user_profiles'][0] as Map<String, dynamic>
                      : null)
                : e['user_profiles'] as Map<String, dynamic>?;
            e['username'] = ui?['username'] ?? e['username'];
            e['display_name'] = ui?['display_name'] ?? e['display_name'];
            e['profile_url'] = ui?['profile_url'] ?? e['profile_url'];

            final post = PostModel.fromJson(e);
            return FeedPost(
              post: post,
              username: e['username'] as String?,
              displayName: e['display_name'] as String?,
              profileUrl: e['profile_url'] as String?,
            );
          }).toList();

          // 🔄 Ingest Reposts into Home Feed so they appear in Home Feed and Reels
          try {
            final repostResponse = await Supabase.instance.client
                .from('post_reposts')
                .select('id, user_id, quote, created_at, post_id')
                .order('created_at', ascending: false)
                .range(offset, offset + limit - 1);

            if (repostResponse.isNotEmpty) {
              final repostList = (repostResponse as List)
                  .map((r) => Map<String, dynamic>.from(r))
                  .toList();
              final postIds = repostList
                  .map((r) => r['post_id']?.toString())
                  .where((id) => id != null && id.isNotEmpty)
                  .toSet()
                  .toList();
              final reposterIds = repostList
                  .map((r) => r['user_id']?.toString())
                  .where((id) => id != null && id.isNotEmpty)
                  .toSet()
                  .toList();

              if (postIds.isNotEmpty) {
                final Map<String, Map<String, dynamic>> reposterProfilesMap =
                    {};
                if (reposterIds.isNotEmpty) {
                  try {
                    final repProfiles = await Supabase.instance.client
                        .from('user_profiles')
                        .select(
                          'id, user_id, username, display_name, profile_url',
                        )
                        .or(
                          reposterIds
                              .map((id) => 'id.eq.$id,user_id.eq.$id')
                              .join(','),
                        );
                    for (final prof in repProfiles) {
                      final uid =
                          prof['user_id']?.toString() ?? prof['id']?.toString();
                      if (uid != null) {
                        reposterProfilesMap[uid] = Map<String, dynamic>.from(
                          prof,
                        );
                      }
                      if (prof['id'] != null) {
                        reposterProfilesMap[prof['id'].toString()] =
                            Map<String, dynamic>.from(prof);
                      }
                    }
                  } catch (_) {}
                }

                final Map<String, Map<String, dynamic>> originalPostsMap = {};
                final List<String> missingPostIds = [];
                for (final pid in postIds) {
                  final found = rawList
                      .where((p) => p['id']?.toString() == pid)
                      .firstOrNull;
                  if (found != null) {
                    originalPostsMap[pid!] = Map<String, dynamic>.from(found);
                  } else if (pid != null) {
                    missingPostIds.add(pid);
                  }
                }

                if (missingPostIds.isNotEmpty) {
                  try {
                    dynamic missingResponse;
                    try {
                      missingResponse = await Supabase.instance.client
                          .from('posts')
                          .select(
                            '*, user_profiles(username, display_name, profile_url)',
                          )
                          .inFilter('id', missingPostIds)
                          .not('published_at', 'is', null)
                          .neq('post_type', 'story');
                    } catch (_) {
                      missingResponse = await Supabase.instance.client
                          .from('posts')
                          .select('*')
                          .inFilter('id', missingPostIds)
                          .not('published_at', 'is', null)
                          .neq('post_type', 'story');
                    }
                    if (missingResponse is List) {
                      final missingRaw = missingResponse
                          .map((e) => Map<String, dynamic>.from(e))
                          .toList();
                      await _enrichPostsWithUserProfiles(missingRaw);
                      for (final p in missingRaw) {
                        final id = p['id']?.toString();
                        if (id != null) originalPostsMap[id] = p;
                      }
                    }
                  } catch (_) {}
                }

                final currentUserId =
                    Supabase.instance.client.auth.currentUser?.id;

                for (final rep in repostList) {
                  final pid = rep['post_id']?.toString();
                  final reposterUid = rep['user_id']?.toString();
                  if (pid != null && originalPostsMap.containsKey(pid)) {
                    final postCopy = Map<String, dynamic>.from(
                      originalPostsMap[pid]!,
                    );
                    final repProfile = reposterUid != null
                        ? reposterProfilesMap[reposterUid]
                        : null;
                    final reposterName =
                        repProfile?['username'] ??
                        repProfile?['display_name'] ??
                        'User';
                    final reposterDisplayName =
                        repProfile?['display_name'] ?? reposterName;
                    final reposterProfileUrl =
                        repProfile?['profile_url'] as String?;

                    final ui = postCopy['user_profiles'] is List
                        ? (postCopy['user_profiles'].isNotEmpty
                              ? postCopy['user_profiles'][0]
                                    as Map<String, dynamic>
                              : null)
                        : postCopy['user_profiles'] as Map<String, dynamic>?;

                    // Preserve original author data
                    final origUserId = postCopy['user_id']?.toString() ?? '';
                    final origUsername =
                        ui?['username'] ?? postCopy['username'] ?? '';
                    final origDisplayName =
                        ui?['display_name'] ?? postCopy['display_name'];
                    final origProfileUrl =
                        ui?['profile_url'] ?? postCopy['profile_url'];

                    postCopy['repost_id'] = rep['id']?.toString();
                    postCopy['reposted_by_user_id'] = reposterUid;
                    postCopy['reposted_by_username'] = reposterName;
                    postCopy['reposted_by_display_name'] = reposterDisplayName;
                    postCopy['reposted_by_profile_url'] = reposterProfileUrl;
                    postCopy['repost_quote'] = rep['quote'];
                    if (rep['created_at'] != null) {
                      postCopy['reposted_at'] = rep['created_at'];
                    }

                    postCopy['original_author_user_id'] = origUserId;
                    postCopy['original_author_username'] = origUsername;
                    postCopy['original_author_display_name'] = origDisplayName;
                    postCopy['original_author_profile_url'] = origProfileUrl;

                    postCopy['has_reposted'] =
                        (currentUserId != null && reposterUid == currentUserId);

                    final postModel = PostModel.fromJson(postCopy);
                    posts.add(
                      FeedPost(
                        post: postModel,
                        username: reposterName,
                        displayName: reposterDisplayName,
                        profileUrl: reposterProfileUrl,
                      ),
                    );
                  }
                }

                // Populate has_reposted for original posts if current user has reposted them
                if (currentUserId != null && posts.isNotEmpty) {
                  try {
                    final allPostIds = posts
                        .map((p) => p.post.id)
                        .toSet()
                        .toList();
                    final repostedRows = await Supabase.instance.client
                        .from('post_reposts')
                        .select('post_id')
                        .eq('user_id', currentUserId)
                        .inFilter('post_id', allPostIds);
                    final repostedSet = {
                      for (final r in repostedRows) r['post_id']?.toString(),
                    };
                    posts = posts.map((fp) {
                      if (repostedSet.contains(fp.post.id)) {
                        return fp.copyWith(
                          post: fp.post.copyWith(hasReposted: true),
                        );
                      }
                      return fp;
                    }).toList();
                  } catch (_) {}
                }

                posts.sort((a, b) {
                  if (a.post.isPinned && !b.post.isPinned) return -1;
                  if (!a.post.isPinned && b.post.isPinned) return 1;
                  final aTime = a.post.repostedAt ?? a.post.publishedAt;
                  final bTime = b.post.repostedAt ?? b.post.publishedAt;
                  return bTime.compareTo(aTime);
                });
              }
            }
          } catch (repostFeedErr) {
            logW('Feed reposts Supabase fetch warning: $repostFeedErr');
          }
        }
      } catch (e) {
        logE(
          '❌ Error fetching home feed live from Supabase, falling back to local: $e',
        );
      }
    }

    if (posts.isEmpty) {
      logI('🔌 Fetching home feed from local PowerSync SQLite...');
      try {
        final whereClause = _getVisibilityWhereClause(currentUserId);

        final results = await _powerSync.executeQuery(
          '''
          SELECT p.*, ui.username, ui.display_name, ui.profile_url
          FROM posts p
          LEFT JOIN user_profiles ui ON (p.user_id = ui.user_id OR p.user_id = ui.id)
          WHERE p.published_at IS NOT NULL AND (p.post_type IS NULL OR p.post_type != 'story') AND $whereClause
          ORDER BY p.is_pinned DESC, p.is_sponsored DESC, p.published_at DESC
          LIMIT ? OFFSET ?
          ''',
          parameters: [limit, offset],
        );

        List<Map<String, dynamic>> repostResults = [];
        try {
          repostResults = await _powerSync.executeQuery(
            '''
            SELECT p.*, ui.username, ui.display_name, ui.profile_url,
                   pr.id as repost_id,
                   reposter.id as reposted_by_user_id,
                   reposter.username as reposted_by_username,
                   reposter.display_name as reposted_by_display_name,
                   reposter.profile_url as reposted_by_profile_url,
                   pr.quote as repost_quote,
                   pr.created_at as reposted_at
            FROM post_reposts pr
            JOIN posts p ON pr.post_id = p.id
            LEFT JOIN user_profiles ui ON (p.user_id = ui.user_id OR p.user_id = ui.id)
            LEFT JOIN user_profiles reposter ON (pr.user_id = reposter.user_id OR pr.user_id = reposter.id)
            WHERE p.published_at IS NOT NULL AND (p.post_type IS NULL OR p.post_type != 'story')
            ORDER BY pr.created_at DESC
            LIMIT ? OFFSET ?
            ''',
            parameters: [limit, offset],
          );
        } catch (e) {
          logW('Local SQLite post_reposts query error in home feed: $e');
        }

        final combined = [...results, ...repostResults];
        final curUid = PowerSyncService().currentUserId;
        posts = combined.map((e) {
          final parsed = _powerSync.parseJsonbFields(e, [
            'media',
            'reactions_count',
            'poll_data',
            'article_data',
          ]);
          final isRep = e['reposted_by_username'] != null;
          if (isRep) {
            parsed['repost_id'] = e['repost_id'];
            parsed['reposted_by_user_id'] = e['reposted_by_user_id'];
            parsed['reposted_by_username'] = e['reposted_by_username'];
            parsed['reposted_by_display_name'] = e['reposted_by_display_name'];
            parsed['reposted_by_profile_url'] = e['reposted_by_profile_url'];
            parsed['repost_quote'] = e['repost_quote'];
            parsed['reposted_at'] = e['reposted_at'];
            parsed['original_author_user_id'] = e['user_id'];
            parsed['original_author_username'] = e['username'];
            parsed['original_author_display_name'] = e['display_name'];
            parsed['original_author_profile_url'] = e['profile_url'];
            parsed['has_reposted'] =
                (curUid != null && e['reposted_by_user_id'] == curUid) ? 1 : 0;
          }
          final post = PostModel.fromJson(parsed);
          return FeedPost(
            post: post,
            username: isRep
                ? (e['reposted_by_username'] ?? e['username'])
                : e['username'],
            displayName: isRep
                ? (e['reposted_by_display_name'] ?? e['display_name'])
                : e['display_name'],
            profileUrl: isRep
                ? (e['reposted_by_profile_url'] ?? e['profile_url'])
                : e['profile_url'],
          );
        }).toList();

        posts.sort((a, b) {
          if (a.post.isPinned && !b.post.isPinned) return -1;
          if (!a.post.isPinned && b.post.isPinned) return 1;
          final aTime = a.post.repostedAt ?? a.post.publishedAt;
          final bTime = b.post.repostedAt ?? b.post.publishedAt;
          return bTime.compareTo(aTime);
        });
      } catch (e) {
        logE('❌ Error fetching home feed from local PowerSync: $e');
      }
    }

    return posts;
  }

  Future<List<ExplorePost>> getExploreFeed({
    int limit = 20,
    int offset = 0,
  }) async {
    await _powerSync.waitForReady();

    try {
      if (_powerSync.isOnline) {
        logI('📡 Fetching explore feed live from Supabase...');
        dynamic response;
        try {
          response = await Supabase.instance.client
              .from('posts')
              .select('*, user_profiles(username, display_name, profile_url)')
              .not('published_at', 'is', null)
              .neq('post_type', 'story')
              .eq('visibility', 'public')
              .order('views_count', ascending: false)
              .order('published_at', ascending: false)
              .range(offset, offset + limit - 1);
        } catch (_) {
          response = await Supabase.instance.client
              .from('posts')
              .select('*')
              .not('published_at', 'is', null)
              .neq('post_type', 'story')
              .eq('visibility', 'public')
              .order('views_count', ascending: false)
              .order('published_at', ascending: false)
              .range(offset, offset + limit - 1);
        }

        if (response is List) {
          final rawList = response
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          await _enrichPostsWithUserProfiles(rawList);

          return rawList.map((e) {
            final ui = e['user_profiles'] is List
                ? (e['user_profiles'].isNotEmpty
                      ? e['user_profiles'][0] as Map<String, dynamic>
                      : null)
                : e['user_profiles'] as Map<String, dynamic>?;
            e['username'] = ui?['username'] ?? e['username'];
            e['display_name'] = ui?['display_name'] ?? e['display_name'];
            e['profile_url'] = ui?['profile_url'] ?? e['profile_url'];
            return ExplorePost(post: PostModel.fromJson(e));
          }).toList();
        }
        return [];
      } else {
        logI('🔌 Fetching explore feed from local PowerSync SQLite...');
        final results = await _powerSync.db.getAll(
          '''
          SELECT p.*, ui.username, ui.display_name, ui.profile_url
          FROM posts p 
          LEFT JOIN user_profiles ui ON (p.user_id = ui.user_id OR p.user_id = ui.id)
          WHERE p.published_at IS NOT NULL AND (p.post_type IS NULL OR p.post_type != 'story') AND p.visibility = 'public'
          ORDER BY p.views_count DESC, p.published_at DESC
          LIMIT ? OFFSET ?
          ''',
          [limit, offset],
        );

        return results.map((e) {
          final parsed = _powerSync.parseJsonbFields(e, [
            'media',
            'reactions_count',
            'poll_data',
            'article_data',
          ]);
          return ExplorePost(post: PostModel.fromJson(parsed));
        }).toList();
      }
    } catch (e) {
      logE('❌ Error fetching explore feed: $e');
      return [];
    }
  }

  Future<List<PostModel>> getUserPosts(String profileUserId) async {
    await _powerSync.waitForReady();
    final currentUserId = PowerSyncService().currentUserId;

    try {
      if (_powerSync.isOnline) {
        logI(
          '📡 Fetching user posts live from Supabase for: $profileUserId...',
        );
        List<Map<String, dynamic>> rawList = [];
        try {
          final response = await Supabase.instance.client
              .from('posts')
              .select('*, user_profiles(username, display_name, profile_url)')
              .eq('user_id', profileUserId)
              .not('published_at', 'is', null)
              .neq('post_type', 'story')
              .order('is_pinned', ascending: false)
              .order('published_at', ascending: false)
              .limit(100);
          rawList = response.map((e) => Map<String, dynamic>.from(e)).toList();
        } catch (_) {
          try {
            final response = await Supabase.instance.client
                .from('posts')
                .select('*')
                .eq('user_id', profileUserId)
                .not('published_at', 'is', null)
                .neq('post_type', 'story')
                .order('is_pinned', ascending: false)
                .order('published_at', ascending: false)
                .limit(100);
            rawList = response
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          } catch (_) {}
        }

        // Fetch Reposts made by this profile user from Supabase
        try {
          final repostResponse = await Supabase.instance.client
              .from('post_reposts')
              .select('id, quote, created_at, post_id')
              .eq('user_id', profileUserId)
              .order('created_at', ascending: false)
              .limit(100);

          if (repostResponse.isNotEmpty) {
            final postIds = repostResponse
                .map((r) => r['post_id']?.toString())
                .where((id) => id != null && id.isNotEmpty)
                .toSet()
                .toList();

            if (postIds.isNotEmpty) {
              // Fetch the profile user's full profile details for the reposter header
              String reposterName = 'User';
              String? reposterDisplayName;
              String? reposterProfileUrl;
              try {
                final reposterProfile = await Supabase.instance.client
                    .from('user_profiles')
                    .select('id, user_id, username, display_name, profile_url')
                    .or('id.eq.$profileUserId,user_id.eq.$profileUserId')
                    .maybeSingle();
                reposterName =
                    reposterProfile?['username'] ??
                    reposterProfile?['display_name'] ??
                    'User';
                reposterDisplayName =
                    reposterProfile?['display_name'] ?? reposterName;
                reposterProfileUrl = reposterProfile?['profile_url'] as String?;
              } catch (_) {}

              dynamic originalPostsResponse;
              try {
                originalPostsResponse = await Supabase.instance.client
                    .from('posts')
                    .select(
                      '*, user_profiles(username, display_name, profile_url)',
                    )
                    .inFilter('id', postIds)
                    .not('published_at', 'is', null)
                    .neq('post_type', 'story');
              } catch (_) {
                originalPostsResponse = await Supabase.instance.client
                    .from('posts')
                    .select('*')
                    .inFilter('id', postIds)
                    .not('published_at', 'is', null)
                    .neq('post_type', 'story');
              }

              if (originalPostsResponse is List) {
                final originalPostsMap = {
                  for (final p in originalPostsResponse)
                    p['id']?.toString(): Map<String, dynamic>.from(p),
                };

                final curAuthId = Supabase.instance.client.auth.currentUser?.id;

                for (final rep in repostResponse) {
                  final pid = rep['post_id']?.toString();
                  if (pid != null && originalPostsMap.containsKey(pid)) {
                    final postCopy = Map<String, dynamic>.from(
                      originalPostsMap[pid]!,
                    );
                    final origUi = postCopy['user_profiles'] is List
                        ? (postCopy['user_profiles'].isNotEmpty
                              ? postCopy['user_profiles'][0]
                                    as Map<String, dynamic>
                              : null)
                        : postCopy['user_profiles'] as Map<String, dynamic>?;

                    // Preserve original author information for watermark & original post routing
                    final origUserId = postCopy['user_id']?.toString() ?? '';
                    final origUsername =
                        origUi?['username'] ?? postCopy['username'] ?? '';
                    final origDisplayName =
                        origUi?['display_name'] ?? postCopy['display_name'];
                    final origProfileUrl =
                        origUi?['profile_url'] ?? postCopy['profile_url'];

                    postCopy['repost_id'] = rep['id']?.toString();
                    postCopy['reposted_by_user_id'] = profileUserId;
                    postCopy['reposted_by_username'] = reposterName;
                    postCopy['reposted_by_display_name'] = reposterDisplayName;
                    postCopy['reposted_by_profile_url'] = reposterProfileUrl;
                    postCopy['repost_quote'] = rep['quote'];
                    if (rep['created_at'] != null) {
                      postCopy['reposted_at'] = rep['created_at'];
                    }

                    postCopy['original_author_user_id'] = origUserId;
                    postCopy['original_author_username'] = origUsername;
                    postCopy['original_author_display_name'] = origDisplayName;
                    postCopy['original_author_profile_url'] = origProfileUrl;

                    postCopy['has_reposted'] =
                        (curAuthId != null && profileUserId == curAuthId);
                    rawList.add(postCopy);
                  }
                }
              }
            }
          }
        } catch (repostErr) {
          logW('Error fetching user reposts from Supabase: $repostErr');
        }

        if (rawList.isNotEmpty) {
          await _enrichPostsWithUserProfiles(rawList);

          // Populate has_reposted for current user
          final curAuthId = Supabase.instance.client.auth.currentUser?.id;
          if (curAuthId != null) {
            try {
              final allPids = rawList
                  .map((p) => p['id']?.toString())
                  .where((id) => id != null)
                  .toSet()
                  .toList();
              final repostedRows = await Supabase.instance.client
                  .from('post_reposts')
                  .select('post_id')
                  .eq('user_id', curAuthId)
                  .inFilter('post_id', allPids);
              final repostedSet = {
                for (final r in repostedRows) r['post_id']?.toString(),
              };
              for (final p in rawList) {
                if (repostedSet.contains(p['id']?.toString())) {
                  p['has_reposted'] = true;
                }
              }
            } catch (_) {}
          }

          final postModels = rawList.map((e) {
            final ui = e['user_profiles'] is List
                ? (e['user_profiles'].isNotEmpty
                      ? e['user_profiles'][0] as Map<String, dynamic>
                      : null)
                : e['user_profiles'] as Map<String, dynamic>?;
            e['username'] = ui?['username'] ?? e['username'];
            e['display_name'] = ui?['display_name'] ?? e['display_name'];
            e['profile_url'] = ui?['profile_url'] ?? e['profile_url'];
            return PostModel.fromJson(e);
          }).toList();

          postModels.sort((a, b) {
            if (a.isPinned && !b.isPinned) return -1;
            if (!a.isPinned && b.isPinned) return 1;
            return b.publishedAt.compareTo(a.publishedAt);
          });

          return postModels;
        }
      }

      logI(
        '🔌 Fetching user posts from local PowerSync SQLite for: $profileUserId...',
      );
      final whereClause = _getVisibilityWhereClause(currentUserId);

      final results = await _powerSync.db.getAll(
        'SELECT p.*, ui.username, ui.display_name, ui.profile_url FROM posts p LEFT JOIN user_profiles ui ON (p.user_id = ui.user_id OR p.user_id = ui.id) WHERE (p.user_id = ? OR ui.id = ? OR ui.user_id = ?) AND p.published_at IS NOT NULL AND (p.post_type IS NULL OR p.post_type != \'story\') AND $whereClause ORDER BY p.is_pinned DESC, p.published_at DESC',
        [profileUserId, profileUserId, profileUserId],
      );

      List<Map<String, dynamic>> repostResults = [];
      try {
        repostResults = await _powerSync.db.getAll(
          '''
          SELECT p.*, ui.username, ui.display_name, ui.profile_url,
                 pr.id as repost_id,
                 reposter.id as reposted_by_user_id,
                 reposter.username as reposted_by_username,
                 reposter.display_name as reposted_by_display_name,
                 reposter.profile_url as reposted_by_profile_url,
                 pr.quote as repost_quote,
                 pr.created_at as reposted_at
          FROM post_reposts pr
          JOIN posts p ON pr.post_id = p.id
          LEFT JOIN user_profiles ui ON (p.user_id = ui.user_id OR p.user_id = ui.id)
          LEFT JOIN user_profiles reposter ON (pr.user_id = reposter.user_id OR pr.user_id = reposter.id)
          WHERE pr.user_id = ? AND p.published_at IS NOT NULL AND (p.post_type IS NULL OR p.post_type != 'story')
          ORDER BY pr.created_at DESC
          ''',
          [profileUserId],
        );
      } catch (e) {
        logW('Local SQLite post_reposts query error: $e');
      }

      final combined = [...results, ...repostResults];
      final curUid = PowerSyncService().currentUserId;
      final parsedList = combined.map((e) {
        final parsed = _powerSync.parseJsonbFields(e, [
          'media',
          'reactions_count',
          'poll_data',
          'article_data',
        ]);
        if (e['reposted_by_username'] != null) {
          parsed['repost_id'] = e['repost_id'];
          parsed['reposted_by_user_id'] = e['reposted_by_user_id'];
          parsed['reposted_by_username'] = e['reposted_by_username'];
          parsed['reposted_by_display_name'] = e['reposted_by_display_name'];
          parsed['reposted_by_profile_url'] = e['reposted_by_profile_url'];
          parsed['repost_quote'] = e['repost_quote'];
          parsed['reposted_at'] = e['reposted_at'];
          parsed['original_author_user_id'] = e['user_id'];
          parsed['original_author_username'] = e['username'];
          parsed['original_author_display_name'] = e['display_name'];
          parsed['original_author_profile_url'] = e['profile_url'];
          parsed['has_reposted'] =
              (curUid != null && e['reposted_by_user_id'] == curUid) ? 1 : 0;
        }
        return PostModel.fromJson(parsed);
      }).toList();

      parsedList.sort((a, b) {
        if (a.isPinned && !b.isPinned) return -1;
        if (!a.isPinned && b.isPinned) return 1;
        return b.publishedAt.compareTo(a.publishedAt);
      });

      return parsedList;
    } catch (e) {
      logE('❌ Error fetching user posts (attempting fallback): $e');
      try {
        final whereClause = _getVisibilityWhereClause(currentUserId);
        final results = await _powerSync.db.getAll(
          'SELECT p.*, ui.username, ui.display_name, ui.profile_url FROM posts p LEFT JOIN user_profiles ui ON (p.user_id = ui.user_id OR p.user_id = ui.id) WHERE (p.user_id = ? OR ui.id = ? OR ui.user_id = ?) AND p.published_at IS NOT NULL AND $whereClause ORDER BY p.published_at DESC',
          [profileUserId, profileUserId, profileUserId],
        );
        return results.map((e) {
          final parsed = _powerSync.parseJsonbFields(e, [
            'media',
            'reactions_count',
            'poll_data',
            'article_data',
          ]);
          return PostModel.fromJson(parsed);
        }).toList();
      } catch (_) {
        return [];
      }
    }
  }

  // ============================================================
  // INTERACTIONS
  // ============================================================
  Future<bool> updatePost({
    required String postId,
    String? caption,
    PostVisibility? visibility,
    List<PostMedia>? media,
    PostType? postType,
    PollData? pollData,
    ArticleData? articleData,
    AdData? adData,
    bool? includeCalendar,
    bool? includeGallery,
    bool? isPinned,
  }) async {
    await _powerSync.waitForReady();
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final updates = <String, dynamic>{};
      if (caption != null) updates['caption'] = caption;
      if (visibility != null) updates['visibility'] = visibility.name;
      if (media != null) {
        updates['media'] = jsonEncode(media.map((m) => m.toJson()).toList());
        updates['media_count'] = media.length;
        final resolvedType = _resolvePostType(
          postType,
          media,
          pollData != null,
        );
        updates['post_type'] = resolvedType;
      } else if (postType != null) {
        updates['post_type'] = postType.name;
      }
      if (pollData != null) {
        updates['poll_data'] = jsonEncode(pollData.toJson());
        updates['post_type'] = 'poll';
      }
      if (articleData != null) {
        updates['article_data'] = jsonEncode(articleData.toJson());
        updates['post_type'] = 'article';
      }
      if (adData != null) {
        updates['ad_data'] = jsonEncode(adData.toJson());
        updates['post_type'] = 'advertisement';
        updates['is_sponsored'] = 1;
      }
      if (includeCalendar != null) {
        updates['include_calendar'] = includeCalendar ? 1 : 0;
      }
      if (includeGallery != null) {
        updates['include_gallery'] = includeGallery ? 1 : 0;
      }
      if (isPinned != null) {
        updates['is_pinned'] = isPinned ? 1 : 0;
      }

      if (updates.isEmpty) return true;

      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null || currentUserId.isEmpty) return false;

      await _powerSync.execute(
        '''
        UPDATE posts
        SET caption = COALESCE(?, caption),
            visibility = COALESCE(?, visibility),
            media = COALESCE(?, media),
            media_count = COALESCE(?, media_count),
            post_type = COALESCE(?, post_type),
            poll_data = COALESCE(?, poll_data),
            article_data = COALESCE(?, article_data),
            ad_data = COALESCE(?, ad_data),
            is_sponsored = COALESCE(?, is_sponsored),
            include_calendar = COALESCE(?, include_calendar),
            include_gallery = COALESCE(?, include_gallery),
            is_pinned = COALESCE(?, is_pinned),
            updated_at = ?
        WHERE id = ? AND user_id = ?
        ''',
        [
          caption,
          visibility?.name,
          updates['media'],
          updates['media_count'],
          updates['post_type'],
          updates['poll_data'],
          updates['article_data'],
          updates['ad_data'],
          updates['is_sponsored'],
          updates['include_calendar'],
          updates['include_gallery'],
          updates['is_pinned'],
          now,
          postId,
          currentUserId,
        ],
      );

      if (_powerSync.isOnline) {
        try {
          final supabaseUpdates = <String, dynamic>{'updated_at': now};
          if (caption != null) {
            supabaseUpdates['caption'] = caption;
          }
          if (visibility != null) {
            supabaseUpdates['visibility'] = visibility.name;
          }
          if (updates['media'] != null) {
            supabaseUpdates['media'] = jsonDecode(updates['media'] as String);
          }
          if (updates['post_type'] != null) {
            supabaseUpdates['post_type'] = updates['post_type'];
          }
          if (pollData != null) {
            supabaseUpdates['poll_data'] = pollData.toJson();
          }
          if (articleData != null) {
            supabaseUpdates['article_data'] = articleData.toJson();
          }
          if (adData != null) {
            supabaseUpdates['ad_data'] = adData.toJson();
            supabaseUpdates['is_sponsored'] = true;
          }
          if (includeCalendar != null) {
            supabaseUpdates['include_calendar'] = includeCalendar;
          }
          if (includeGallery != null) {
            supabaseUpdates['include_gallery'] = includeGallery;
          }
          if (isPinned != null) {
            supabaseUpdates['is_pinned'] = isPinned;
          }

          await _supabase
              .from('posts')
              .update(supabaseUpdates)
              .eq('id', postId)
              .eq('user_id', currentUserId);
        } catch (supaErr) {
          logW('Direct Supabase update post warning: $supaErr');
        }
      }

      return true;
    } catch (e) {
      logE('updating post: $e');
      return false;
    }
  }

  /// Toggles post pinned status in both SQLite and Supabase (owner only)
  Future<bool> togglePinPost(String postId, bool isPinned) async {
    await _powerSync.waitForReady();
    try {
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null || currentUserId.isEmpty) return false;

      final now = DateTime.now().toUtc().toIso8601String();
      await _powerSync.execute(
        '''
        UPDATE posts
        SET is_pinned = ?, updated_at = ?
        WHERE id = ? AND user_id = ?
        ''',
        [isPinned ? 1 : 0, now, postId, currentUserId],
      );

      if (_powerSync.isOnline) {
        try {
          await _supabase
              .from('posts')
              .update({'is_pinned': isPinned, 'updated_at': now})
              .eq('id', postId)
              .eq('user_id', currentUserId);
        } catch (supaErr) {
          logW('Direct Supabase update pin warning: $supaErr');
        }
      }
      return true;
    } catch (e) {
      logE('toggling pin post: $e');
      return false;
    }
  }

  /// Self-healing query: Fixes legacy local posts owned by current user that have media but are marked as 'text'
  Future<void> repairLegacyTextPostsWithMedia() async {
    try {
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null || currentUserId.isEmpty) return;

      await _powerSync.waitForReady();
      await _powerSync.execute(
        '''
        UPDATE posts
        SET post_type = CASE
              WHEN media LIKE '%"type":"video"%' OR media LIKE '%.mp4%' OR media LIKE '%.mov%' THEN 'video'
              WHEN media LIKE '%"type":"audio"%' OR media LIKE '%.mp3%' OR media LIKE '%.wav%' THEN 'audio'
              ELSE 'image'
            END,
            media_count = CASE
              WHEN media_count > 0 THEN media_count
              WHEN media IS NOT NULL AND media != '[]' AND media != '' THEN 1
              ELSE 0
            END
        WHERE user_id = ?
          AND post_type = 'text'
          AND media IS NOT NULL
          AND media != '[]'
          AND media != ''
      ''',
        [currentUserId],
      );
    } catch (e) {
      logW('repairLegacyTextPostsWithMedia non-fatal error: $e');
    }
  }

  Future<bool> deletePost(String postId) async {
    await _powerSync.waitForReady();
    try {
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null || currentUserId.isEmpty) return false;
      final post = await getPostById(postId);

      // REPOST DELETION BRANCH: If user does not own the original post, delete only their repost record
      if (post == null || post.userId != currentUserId) {
        try {
          if (_powerSync.isInitialized) {
            await _powerSync.execute(
              'DELETE FROM post_reposts WHERE post_id = ? AND user_id = ?',
              [postId, currentUserId],
            );
          }
          if (_powerSync.isOnline) {
            await _supabase
                .from('post_reposts')
                .delete()
                .eq('post_id', postId)
                .eq('user_id', currentUserId);
          }
          return true;
        } catch (repostDelErr) {
          logW('Deleting repost warning: $repostDelErr');
          return false;
        }
      }

      await _powerSync.execute(
        'DELETE FROM posts WHERE id = ? AND user_id = ?',
        [postId, currentUserId],
      );
      if (_powerSync.isOnline) {
        try {
          await _supabase
              .from('posts')
              .delete()
              .eq('id', postId)
              .eq('user_id', currentUserId);
        } catch (_) {}
      }

      // If this post was created from a source, we should also clear the source's social_info
      if (post.isShared && post.sourceId != null) {
        String? tableName;
        switch (post.postType.name) {
          case 'day_task':
            tableName = 'day_tasks';
            break;
          case 'weekly_task':
            tableName = 'weekly_tasks';
            break;
          case 'long_goal':
            tableName = 'long_goals';
            break;
          case 'bucket_model':
            tableName = 'bucket_models';
            break;
          case 'diary_entry':
            tableName = 'diary_entries';
            break;
        }
        if (tableName != null) {
          final socialInfoJson = jsonEncode({
            'is_posted': false,
            'post_id': null,
            'posted_at': null,
          });
          await _powerSync.execute(
            'UPDATE $tableName SET social_info = ? WHERE id = ?',
            [socialInfoJson, post.sourceId],
          );
        }
      }

      return true;
    } catch (e) {
      logE('deleting post: $e');
      return false;
    }
  }

  Future<bool> votePoll({
    required String postId,
    required String optionId,
  }) async {
    await _powerSync.waitForReady();
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return false;

      final post = await getPostById(postId);
      if (post == null || post.pollData == null) return false;

      final poll = post.pollData!;
      if (poll.voters.contains(userId)) return true;

      final updatedOptions = poll.options.map((o) {
        if (o.id == optionId) {
          final optVoters = o.voters.contains(userId)
              ? o.voters
              : [...o.voters, userId];
          return PollOption(
            id: o.id,
            text: o.text,
            votes: optVoters.length,
            voters: optVoters,
          );
        }
        return o;
      }).toList();

      final updatedVoters = poll.voters.contains(userId)
          ? poll.voters
          : [...poll.voters, userId];
      final updatedPoll = PollData(
        question: poll.question,
        options: updatedOptions,
        voters: updatedVoters,
        endsAt: poll.endsAt,
      );

      final pollJson = updatedPoll.toJson();
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId != userId) {
        logW('votePoll rejected: caller mismatch ($currentUserId vs $userId)');
        return false;
      }

      if (_powerSync.isOnline) {
        await _supabase.rpc(
          'vote_poll',
          params: {
            'p_post_id': postId,
            'p_user_id': userId,
            'p_option_id': optionId,
          },
        );
        return true;
      }

      // Local-only vote mutation if user owns the poll post
      if (post.userId == userId && _powerSync.isInitialized) {
        await _powerSync.execute(
          'UPDATE posts SET poll_data = ? WHERE id = ?',
          [jsonEncode(pollJson), postId],
        );
        return true;
      }
      return false;
    } catch (e) {
      logE('voting poll: $e');
      return false;
    }
  }

  // ============================================================
  // COMPATIBILITY HELPERS
  // ============================================================
  Future<bool> isSourcePosted({
    required String postType,
    required String sourceId,
  }) async {
    await _powerSync.waitForReady();
    final sql = postType == 'any'
        ? 'SELECT id FROM posts WHERE source_id = ? LIMIT 1'
        : 'SELECT id FROM posts WHERE post_type = ? AND source_id = ? LIMIT 1';
    final params = postType == 'any' ? [sourceId] : [postType, sourceId];

    final result = await _powerSync.db.getOptional(sql, params);
    return result != null;
  }

  Future<PostModel?> getPostBySource({
    required String postType,
    required String sourceId,
  }) async {
    final sql = postType == 'any'
        ? 'SELECT * FROM posts WHERE source_id = ? LIMIT 1'
        : 'SELECT * FROM posts WHERE post_type = ? AND source_id = ? LIMIT 1';
    final params = postType == 'any' ? [sourceId] : [postType, sourceId];

    final result = await _powerSync.db.getOptional(sql, params);
    if (result == null) return null;
    final parsed = _powerSync.parseJsonbFields(result, [
      'media',
      'reactions_count',
      'poll_data',
      'article_data',
    ]);
    return PostModel.fromJson(parsed);
  }

  Future<int> getPostCount(String userId) async {
    // 0. Wait for PowerSync to be ready
    await _powerSync.waitForReady();

    try {
      // 1. Try to get from cached profile social_stats field first
      final profile = await _powerSync.db.getOptional(
        'SELECT social_stats FROM user_profiles WHERE id = ?',
        [userId],
      );

      int cachedCount = 0;
      if (profile != null && profile['social_stats'] != null) {
        final rawStats = profile['social_stats'];
        try {
          final Map<String, dynamic> stats;
          if (rawStats is String) {
            stats = jsonDecode(rawStats);
          } else {
            stats = Map<String, dynamic>.from(rawStats as Map);
          }
          cachedCount = stats['posts_count'] as int? ?? 0;
        } catch (e) {
          logE('parsing social_stats for post count: $e');
        }
      }

      // 2. If cached is 0 or missing, OR we want accuracy, count from posts table
      // We always count from posts table for the current user for accuracy
      final currentUserId = PowerSyncService().currentUserId;
      if (cachedCount == 0 || userId == currentUserId) {
        final whereClause = _getVisibilityWhereClause(currentUserId);
        final result = await _powerSync.querySingle(
          'SELECT COUNT(*) as count FROM posts p WHERE p.user_id = ? AND p.published_at IS NOT NULL AND $whereClause',
          parameters: [userId],
        );
        int localCount = result?['count'] as int? ?? 0;

        // Also add reposts count
        try {
          final repostCountRes = await _powerSync.querySingle(
            'SELECT COUNT(*) as count FROM post_reposts WHERE user_id = ?',
            parameters: [userId],
          );
          localCount += (repostCountRes?['count'] as int? ?? 0);
        } catch (_) {}

        // Return whichever is higher to account for potentially delayed sync or local additions
        return localCount > cachedCount ? localCount : cachedCount;
      }

      return cachedCount;
    } catch (e) {
      logE('getting post count: $e');
      return 0;
    }
  }

  Stream<int> watchPostCount(String userId) {
    // 0. Wait for PowerSync to be ready
    if (!_powerSync.isReady) {
      logI('watchPostCount: Waiting for PowerSync...');
      return Stream.fromFuture(
        _powerSync.waitForReady(),
      ).asyncExpand((_) => watchPostCount(userId));
    }

    // We watch user_profiles for this user since that's where stats are cached
    return _powerSync
        .watchQuery(
          'SELECT social_stats FROM user_profiles WHERE id = ?',
          parameters: [userId],
        )
        .asyncMap((results) async {
          int cachedCount = 0;
          if (results.isNotEmpty && results.first['social_stats'] != null) {
            final rawStats = results.first['social_stats'];
            final Map<String, dynamic> stats;

            if (rawStats is String) {
              stats = jsonDecode(rawStats);
            } else {
              stats = Map<String, dynamic>.from(rawStats as Map);
            }

            cachedCount = stats['posts_count'] as int? ?? 0;
          }

          // Fallback/Verify with local count
          final currentUserId = PowerSyncService().currentUserId;
          if (cachedCount == 0 || userId == currentUserId) {
            final whereClause = _getVisibilityWhereClause(currentUserId);
            final result = await _powerSync.db.getOptional(
              'SELECT COUNT(*) as count FROM posts p WHERE p.user_id = ? AND p.published_at IS NOT NULL AND $whereClause',
              [userId],
            );
            int localCount = result?['count'] as int? ?? 0;
            try {
              final repostRes = await _powerSync.db.getOptional(
                'SELECT COUNT(*) as count FROM post_reposts WHERE user_id = ?',
                [userId],
              );
              localCount += (repostRes?['count'] as int? ?? 0);
            } catch (_) {}
            return localCount > cachedCount ? localCount : cachedCount;
          }

          return cachedCount;
        });
  }

  String _resolvePostType(PostType? type, List<PostMedia> media, bool isPoll) {
    if (isPoll || type == PostType.poll) return 'poll';
    if (type == PostType.article) return 'article';
    if (type == PostType.advertisement) return 'advertisement';
    if (type == PostType.day_task) return 'day_task';
    if (type == PostType.long_goal) return 'long_goal';
    if (type == PostType.weekly_task) return 'weekly_task';
    if (type == PostType.bucket_model) return 'bucket_model';
    if (type == PostType.diary_entry) return 'diary_entry';
    if (type == PostType.reel) return 'reel';
    if (type == PostType.story) return 'story';
    if (type == PostType.audio) return 'audio';
    if (type == PostType.video) return 'video';
    if (type == PostType.image) return 'image';

    // If type is not explicitly set, infer from media
    if (media.isNotEmpty) {
      if (media.any((m) => m.type == 'reel')) return 'reel';
      if (media.any((m) => m.type == 'story')) return 'story';
      if (media.any((m) => m.isVideo)) return 'video';
      if (media.any((m) => m.type == 'audio')) return 'audio';
      return 'image';
    }

    // Default to 'article' for text content
    return 'article';
  }

  String _getVisibilityWhereClause(String? currentUserId) {
    if (currentUserId == null || currentUserId.trim().isEmpty) {
      return "p.visibility = 'public'";
    }
    final safeUid = currentUserId.replaceAll("'", "''").trim();
    if (!RegExp(r'^[0-9a-fA-F-]+$').hasMatch(safeUid)) {
      return "p.visibility = 'public'";
    }

    return '''
      (
        p.visibility = 'public' OR 
        p.user_id = '$safeUid' OR
        (p.visibility = 'followers' AND EXISTS (
          SELECT 1 FROM follows f 
          WHERE f.follower_id = '$safeUid' 
          AND f.following_id = p.user_id 
          AND f.status = 'active'
        )) OR
        (p.visibility = 'following' AND EXISTS (
          SELECT 1 FROM follows f 
          WHERE f.follower_id = p.user_id 
          AND f.following_id = '$safeUid' 
          AND f.status = 'active'
        )) OR
        (p.visibility = 'friends' AND EXISTS (
          SELECT 1 FROM follows f 
          WHERE f.follower_id = '$safeUid' 
          AND f.following_id = p.user_id 
          AND f.status = 'active' 
          AND f.relationship IN ('friend', 'close_friend', 'favorite')
        )) OR
        (p.visibility = 'custom' AND (
          (p.visible_to IS NOT NULL AND p.visible_to LIKE '%$safeUid%') OR
          (p.visible_to IS NULL AND p.hide_from IS NOT NULL AND p.hide_from NOT LIKE '%$safeUid%')
        ))
      )
    ''';
  }

  // ============================================================
  // REPOST / RETWEET ENGINE (Twitter / X & Threads Replacement)
  // ============================================================
  Future<Map<String, dynamic>> toggleRepost({
    required String postId,
    required String userId,
    String? quote,
  }) async {
    try {
      bool alreadyReposted = false;
      String? existingId;

      if (_powerSync.isInitialized) {
        try {
          final res = await _powerSync.querySingle(
            'SELECT id FROM post_reposts WHERE post_id = ? AND user_id = ? LIMIT 1',
            parameters: [postId, userId],
          );
          if (res != null) {
            alreadyReposted = true;
            existingId = res['id'] as String?;
          }
        } catch (_) {}
      }

      if (!alreadyReposted && _powerSync.isOnline) {
        try {
          final online = await Supabase.instance.client
              .from('post_reposts')
              .select('id')
              .eq('post_id', postId)
              .eq('user_id', userId)
              .maybeSingle();
          if (online != null) {
            alreadyReposted = true;
            existingId = online['id'] as String?;
          }
        } catch (_) {}
      }

      // If user already reposted and no new quote was passed, this is an UNDO
      if (alreadyReposted && quote == null) {
        if (_powerSync.isInitialized && existingId != null) {
          try {
            await _powerSync.delete('post_reposts', existingId);
          } catch (_) {}
        }

        if (_powerSync.isOnline) {
          try {
            await Supabase.instance.client
                .from('post_reposts')
                .delete()
                .eq('post_id', postId)
                .eq('user_id', userId);
          } catch (e) {
            logW('Online delete repost warning: $e');
          }
        }

        return {'hasReposted': false, 'quote': null};
      } else {
        // Create new Repost or update Quote Repost
        final repostId = existingId ?? const Uuid().v4();
        final now = DateTime.now().toUtc().toIso8601String();
        final insertData = {
          'id': repostId,
          'user_id': userId,
          'post_id': postId,
          'quote': quote,
          'created_at': now,
        };

        if (_powerSync.isInitialized) {
          try {
            await _powerSync.insert('post_reposts', insertData);
          } catch (_) {}
        }

        if (_powerSync.isOnline) {
          try {
            await Supabase.instance.client
                .from('post_reposts')
                .upsert(insertData);
          } catch (e) {
            logW('Online upsert repost warning: $e');
          }
        }

        return {'hasReposted': true, 'quote': quote};
      }
    } catch (e) {
      logE('Error toggling repost', error: e);
      rethrow;
    }
  }

  Future<bool> hasUserReposted(String postId, String userId) async {
    try {
      if (_powerSync.isInitialized) {
        final res = await _powerSync.querySingle(
          'SELECT 1 FROM post_reposts WHERE post_id = ? AND user_id = ? LIMIT 1',
          parameters: [postId, userId],
        );
        if (res != null) return true;
      }

      if (_powerSync.isOnline) {
        final online = await Supabase.instance.client
            .from('post_reposts')
            .select('id')
            .eq('post_id', postId)
            .eq('user_id', userId)
            .maybeSingle();
        return online != null;
      }
    } catch (e) {
      logW('Error checking hasUserReposted: $e');
    }
    return false;
  }

  /// Increments the share count for a post via SECURITY DEFINER RPC on Supabase
  Future<void> incrementSharesCount(String postId) async {
    try {
      if (_powerSync.isOnline) {
        await _supabase.rpc(
          'increment_post_shares',
          params: {'p_post_id': postId},
        );
      }
    } catch (e) {
      logW('Error incrementing shares count: $e');
    }
  }
}
