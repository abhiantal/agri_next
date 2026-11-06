// ============================================================
// 📁 repositories/social/comment_repository.dart
// Complete Comment Repository with PowerSync + Supabase
// ============================================================

import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/social/comments/models/comments_model.dart';
import 'package:time_chart/services/powersync_service.dart';

import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/widgets/logger.dart';

class CommentRepository {
  final PowerSyncService _powerSync;
  final SupabaseClient _supabase;

  // ============================================================
  // SINGLETON
  // ============================================================

  static CommentRepository? _instance;

  factory CommentRepository() {
    _instance ??= CommentRepository._internal(
      PowerSyncService(),
      Supabase.instance.client,
    );
    return _instance!;
  }

  CommentRepository._internal(this._powerSync, this._supabase);

  // ============================================================
  // HELPERS
  // ============================================================

  String? get _currentUserId => Supabase.instance.client.auth.currentUser?.id;

  void _ensureAuthenticated() {
    if (_currentUserId == null) {
      throw PowerSyncException('User not authenticated');
    }
  }

  static const List<String> _jsonbColumns = ['media', 'reactions_count'];

  Map<String, dynamic> _parseRow(Map<String, dynamic> row) {
    return _powerSync.parseJsonbFields(
      Map<String, dynamic>.from(row),
      _jsonbColumns,
    );
  }

  List<Map<String, dynamic>> _parseRows(List<Map<String, dynamic>> rows) {
    return rows.map(_parseRow).toList();
  }

  bool _parseBool(dynamic val, {bool defaultValue = false}) {
    if (val == null) return defaultValue;
    if (val is bool) return val;
    if (val is num) return val != 0;
    if (val is String) {
      final s = val.toLowerCase().trim();
      if (s == 'true' || s == '1') return true;
      if (s == 'false' || s == '0') return false;
    }
    return defaultValue;
  }

  // ============================================================
  // ADD COMMENT
  // ============================================================

  /// Add a root comment or reply to a post
  Future<CommentModel?> addComment({
    required String postId,
    required String content,
    String? parentCommentId,
    List<String>? mentions,
    List<String>? mentionedUsernames,
    CommentMedia? media,
  }) async {
    _ensureAuthenticated();

    try {
      // Verify post exists and allows comments (look up by ID or source_id in PowerSync)
      var post = await _powerSync.querySingle(
        'SELECT id, user_id, allow_comments FROM posts WHERE id = ? OR source_id = ?',
        parameters: [postId, postId],
      );

      // Fallback to Supabase if not yet synced to local PowerSync SQLite
      if (post == null && _powerSync.isOnline) {
        try {
          final res = await _supabase
              .from('posts')
              .select('id, user_id, allow_comments')
              .or('id.eq.$postId,source_id.eq.$postId')
              .maybeSingle();
          if (res != null) {
            post = res;
          }
        } catch (e) {
          logW('Failed to check post online: $e');
        }
      }

      if (post == null) {
        AppSnackbar.error('Post not found');
        return null;
      }

      final actualPostId = post['id'] as String;

      final bool allowsComments = _parseBool(
        post['allow_comments'],
        defaultValue: true,
      );
      if (!allowsComments) {
        AppSnackbar.error('Comments are disabled on this post');
        return null;
      }

      // Handle threading
      int threadDepth = 0;
      String? threadPath;
      String? replyToUserId;

      if (parentCommentId != null) {
        // 1. Try local PowerSync SQLite first
        Map<String, dynamic>? parent = await _powerSync.querySingle(
          'SELECT * FROM comments WHERE id = ? LIMIT 1',
          parameters: [parentCommentId],
        );

        // 2. Fallback to Supabase if not yet synced locally
        if (parent == null && _powerSync.isOnline) {
          try {
            final res = await _supabase
                .from('comments')
                .select('*')
                .eq('id', parentCommentId)
                .maybeSingle();
            if (res != null) {
              parent = Map<String, dynamic>.from(res);
            }
          } catch (e) {
            logW('Failed to check parent comment online: $e');
          }
        }

        if (parent == null) {
          AppSnackbar.error('Parent comment not found');
          return null;
        }

        final parentDepth = (parent['thread_depth'] as num?)?.toInt() ?? 0;
        if (parentDepth >= 4) {
          AppSnackbar.error('Maximum reply depth reached');
          return null;
        }

        replyToUserId = parent['user_id'] as String?;
        threadDepth = parentDepth + 1;

        // Calculate thread path
        final parentPath = parent['thread_path'] as String? ?? '0001';

        int siblings = 0;
        try {
          final siblingCount = await _powerSync.executeQuery(
            'SELECT COUNT(*) as count FROM comments WHERE parent_comment_id = ?',
            parameters: [parentCommentId],
          );
          siblings = (siblingCount.first['count'] as num?)?.toInt() ?? 0;
        } catch (_) {}

        if (siblings == 0 && parent['replies_count'] != null) {
          siblings = (parent['replies_count'] as num?)?.toInt() ?? 0;
        }

        if (siblings == 0 && _powerSync.isOnline) {
          try {
            final onlineSiblings = await _supabase
                .from('comments')
                .select('id')
                .eq('parent_comment_id', parentCommentId);
            siblings = (onlineSiblings as List).length;
          } catch (_) {}
        }

        final segment = (siblings + 1).toString().padLeft(4, '0');
        threadPath = '$parentPath/$segment';
      } else {
        // Root comment
        int roots = 0;
        try {
          final rootCount = await _powerSync.executeQuery(
            'SELECT COUNT(*) as count FROM comments WHERE post_id = ? AND parent_comment_id IS NULL',
            parameters: [actualPostId],
          );
          roots = (rootCount.first['count'] as num?)?.toInt() ?? 0;
        } catch (_) {}

        if (roots == 0 && _powerSync.isOnline) {
          try {
            final onlineRoots = await _supabase
                .from('comments')
                .select('id')
                .eq('post_id', actualPostId)
                .isFilter('parent_comment_id', null);
            roots = (onlineRoots as List).length;
          } catch (_) {}
        }

        threadPath = (roots + 1).toString().padLeft(4, '0');
      }

      // Check if commenter is the post author
      final isByAuthor = post['user_id'] == _currentUserId;

      final data = <String, dynamic>{
        'user_id': _currentUserId,
        'post_id': actualPostId,
        'parent_comment_id': parentCommentId,
        'reply_to_user_id': replyToUserId,
        'thread_depth': threadDepth,
        'thread_path': threadPath,
        'content': content,
        if (mentions != null && mentions.isNotEmpty)
          'mentions': jsonEncode(mentions),
        if (mentionedUsernames != null && mentionedUsernames.isNotEmpty)
          'mentioned_usernames': jsonEncode(mentionedUsernames),
        if (media != null) 'media': media.toJson(),
        'reactions_count': {'like': 0, 'dislike': 0},
        'replies_count': 0,
        'is_edited': 0,
        'is_deleted': 0,
        'is_hidden': 0,
        'is_pinned': 0,
        'is_by_author': isByAuthor ? 1 : 0,
      };

      String commentId;
      Map<String, dynamic>? createdOnlineRow;

      if (_powerSync.isOnline) {
        try {
          final res = await _supabase
              .from('comments')
              .insert(data)
              .select('*')
              .single();
          commentId = res['id'] as String;
          createdOnlineRow = Map<String, dynamic>.from(res);
        } catch (e) {
          logW(
            'Direct Supabase comment insert failed, inserting via PowerSync: $e',
          );
          commentId = await _powerSync.insert('comments', data);
        }
      } else {
        commentId = await _powerSync.insert('comments', data);
      }

      // Recalculate post & parent reply counts asynchronously in background — never block response
      unawaited(_recalculatePostCommentCount(actualPostId));
      if (parentCommentId != null) {
        unawaited(_recalculateParentRepliesCount(parentCommentId));
      }

      // Fast-construct created comment without extra network queries
      final parsed = _parseRow(
        createdOnlineRow ??
            (Map<String, dynamic>.from(data)..['id'] = commentId),
      );
      try {
        final userProfile = await _powerSync.querySingle(
          'SELECT username, display_name, profile_url FROM user_profiles WHERE user_id = ? OR id = ? LIMIT 1',
          parameters: [_currentUserId, _currentUserId],
        );
        parsed['username'] = userProfile?['username'];
        parsed['display_name'] = userProfile?['display_name'];
        parsed['profile_url'] = userProfile?['profile_url'];
      } catch (_) {}
      return CommentModel.fromJson(parsed);
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace, 'addComment');
      ErrorHandler.showErrorSnackbar(
        ErrorHandler.formatErrorMessage(error),
        title: 'Failed to add comment',
      );
      return null;
    }
  }

  // ============================================================
  // GET COMMENT BY ID
  // ============================================================

  /// Get a single comment with author profile
  Future<CommentModel?> getCommentById(String commentId) async {
    try {
      final row = await _powerSync.querySingle(
        '''
        SELECT c.*, 
               up.username, 
               up.profile_url,
               rtu.username as reply_to_username
        FROM comments c
        LEFT JOIN user_profiles up ON up.user_id = c.user_id
        LEFT JOIN user_profiles rtu ON rtu.user_id = c.reply_to_user_id
        WHERE c.id = ?
        ''',
        parameters: [commentId],
      );

      if (row == null) {
        if (_powerSync.isOnline) {
          try {
            final res = await _supabase
                .from('comments')
                .select('*')
                .eq('id', commentId)
                .maybeSingle();
            if (res != null) {
              final parsed = _parseRow(res);
              final authorId = res['user_id']?.toString();
              if (authorId != null) {
                final profile = await _supabase
                    .from('user_profiles')
                    .select('username, display_name, profile_url')
                    .eq('user_id', authorId)
                    .maybeSingle();
                if (profile != null) {
                  parsed['username'] = profile['username'];
                  parsed['display_name'] = profile['display_name'];
                  parsed['profile_url'] = profile['profile_url'];
                }
              }
              return CommentModel.fromJson(parsed);
            }
          } catch (_) {}
        }
        return null;
      }

      final parsed = _parseRow(row);

      // Check user interaction
      if (_currentUserId != null) {
        final likedBy = row['liked_by_users'];
        final dislikedBy = row['disliked_by_users'];
        parsed['is_liked'] =
            likedBy?.toString().contains(_currentUserId!) ?? false;
        parsed['is_disliked'] =
            dislikedBy?.toString().contains(_currentUserId!) ?? false;
      }

      return CommentModel.fromJson(parsed);
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace, 'getCommentById');
      return null;
    }
  }

  // ============================================================
  // GET POST COMMENTS
  // ============================================================

  /// Get comments for a post (threaded, with sorting)
  Future<CommentsList> getPostComments({
    required String postId,
    CommentSortBy sortBy = CommentSortBy.newest,
    int limit = 50,
    int offset = 0,
    String? parentCommentId,
  }) async {
    try {
      String orderClause;
      switch (sortBy) {
        case CommentSortBy.oldest:
          orderClause = 'c.created_at ASC';
          break;
        case CommentSortBy.top:
          orderClause =
              "COALESCE(json_extract(c.reactions_count, '\$.total'), 0) DESC, c.created_at DESC";
          break;
        case CommentSortBy.threaded:
          orderClause = 'c.thread_path ASC';
          break;
        case CommentSortBy.newest:
          orderClause = 'c.is_pinned DESC, c.created_at DESC';
          break;
      }

      String parentFilter = '';
      final params = <dynamic>[postId, postId];

      if (parentCommentId != null) {
        parentFilter =
            "AND (c.thread_path LIKE (SELECT thread_path FROM comments WHERE id = ?) || '/%' OR c.id = ?)";
        params.addAll([parentCommentId, parentCommentId]);
      }

      params.addAll([limit, offset]);

      final rows = await _powerSync.executeQuery('''
        SELECT c.*, 
               up.username, 
               up.profile_url,
               rtu.username as reply_to_username
        FROM comments c
        LEFT JOIN user_profiles up ON up.user_id = c.user_id
        LEFT JOIN user_profiles rtu ON rtu.user_id = c.reply_to_user_id
        WHERE (c.post_id = ? OR c.post_id = (SELECT id FROM posts WHERE source_id = ? LIMIT 1))
        $parentFilter
        ORDER BY $orderClause
        LIMIT ? OFFSET ?
        ''', parameters: params);

      final parsed = _parseRows(rows);

      // Add user interaction state
      if (_currentUserId != null) {
        for (final row in parsed) {
          final likedBy = row['liked_by_users'];
          final dislikedBy = row['disliked_by_users'];
          row['is_liked'] =
              likedBy?.toString().contains(_currentUserId!) ?? false;
          row['is_disliked'] =
              dislikedBy?.toString().contains(_currentUserId!) ?? false;
        }
      }

      // Get total count
      final countResult = await _powerSync.querySingle(
        'SELECT COUNT(*) as count FROM comments WHERE (post_id = ? OR post_id = (SELECT id FROM posts WHERE source_id = ? LIMIT 1)) AND is_deleted = 0',
        parameters: [postId, postId],
      );
      final totalCount = countResult?['count'] as int? ?? 0;

      return CommentsList.fromJsonList(
        postId,
        parsed,
        sortBy: sortBy,
        offset: offset,
        limit: limit,
        totalCount: totalCount,
        parentCommentId: parentCommentId,
      );
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace, 'getPostComments');
      return CommentsList(postId: postId);
    }
  }

  /// Get replies to a specific comment
  Future<List<CommentModel>> getCommentReplies({
    required String commentId,
    required String postId,
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final rows = await _powerSync.executeQuery(
        '''
        SELECT c.*, 
               up.username, 
               up.profile_url,
               rtu.username as reply_to_username
        FROM comments c
        LEFT JOIN user_profiles up ON up.user_id = c.user_id
        LEFT JOIN user_profiles rtu ON rtu.user_id = c.reply_to_user_id
        WHERE (c.thread_path LIKE (SELECT thread_path FROM comments WHERE id = ?) || '/%')
          AND (c.post_id = ? OR c.post_id = (SELECT id FROM posts WHERE source_id = ? LIMIT 1))
          AND c.is_deleted = 0
        ORDER BY c.thread_path ASC
        LIMIT ? OFFSET ?
        ''',
        parameters: [commentId, postId, postId, limit, offset],
      );

      final parsed = _parseRows(rows);

      if (_currentUserId != null) {
        for (final row in parsed) {
          final likedBy = row['liked_by_users'];
          final dislikedBy = row['disliked_by_users'];
          row['is_liked'] =
              likedBy?.toString().contains(_currentUserId!) ?? false;
          row['is_disliked'] =
              dislikedBy?.toString().contains(_currentUserId!) ?? false;
        }
      }

      return parsed.map((row) => CommentModel.fromJson(row)).toList();
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace, 'getCommentReplies');
      return [];
    }
  }

  // ============================================================
  // WATCH COMMENTS (Live Updates)
  // ============================================================

  /// Watch comments on a post (live stream)
  Stream<List<CommentModel>> watchPostComments({
    required String postId,
    int limit = 50,
  }) {
    return _powerSync
        .watchQuery(
          '''
          SELECT c.*, 
                 up.username, 
                 up.profile_url,
                 rtu.username as reply_to_username
          FROM comments c
          LEFT JOIN user_profiles up ON up.user_id = c.user_id
          LEFT JOIN user_profiles rtu ON rtu.user_id = c.reply_to_user_id
          WHERE c.post_id = ? OR c.post_id = (SELECT id FROM posts WHERE source_id = ? LIMIT 1)
          ORDER BY c.is_pinned DESC, c.created_at DESC
          LIMIT ?
          ''',
          parameters: [postId, postId, limit],
        )
        .map(
          (rows) => _parseRows(
            rows,
          ).map((row) => CommentModel.fromJson(row)).toList(),
        );
  }

  /// Watch comment count on a post
  Stream<int> watchCommentCount(String postId) {
    return _powerSync
        .watchQuery(
          'SELECT COUNT(*) as count FROM comments WHERE (post_id = ? OR post_id = (SELECT id FROM posts WHERE source_id = ? LIMIT 1)) AND is_deleted = 0',
          parameters: [postId, postId],
        )
        .map(
          (rows) => rows.isNotEmpty ? (rows.first['count'] as int? ?? 0) : 0,
        );
  }

  // ============================================================
  // EDIT COMMENT
  // ============================================================

  /// Edit a comment's content
  Future<EditCommentResult> editComment({
    required String commentId,
    required String newContent,
  }) async {
    _ensureAuthenticated();

    try {
      var comment = await _powerSync.querySingle(
        'SELECT * FROM comments WHERE id = ? AND is_deleted = 0',
        parameters: [commentId],
      );

      if (comment == null && _powerSync.isOnline) {
        try {
          final res = await _supabase
              .from('comments')
              .select('*')
              .eq('id', commentId)
              .eq('is_deleted', false)
              .maybeSingle();
          if (res != null) {
            comment = res;
          }
        } catch (e) {
          logW('Supabase online fetch comment for edit error: $e');
        }
      }

      if (comment == null) {
        AppSnackbar.error('Comment not found');
        return const EditCommentResult(success: false);
      }

      final authorId = comment['user_id'] as String;
      if (authorId != _currentUserId) {
        AppSnackbar.error('Unauthorized to edit this comment');
        return const EditCommentResult(success: false);
      }

      final oldContent = comment['content'] as String?;

      if (oldContent == newContent) {
        return const EditCommentResult(success: true, changed: false);
      }

      final nowIso = DateTime.now().toIso8601String();

      await _powerSync.update('comments', {
        'content': newContent,
        'is_edited': 1,
        'edited_at': nowIso,
      }, commentId);

      if (_powerSync.isOnline) {
        try {
          await _supabase
              .from('comments')
              .update({
                'content': newContent,
                'is_edited': true,
                'edited_at': nowIso,
              })
              .eq('id', commentId);
        } catch (e) {
          logW('Supabase online edit comment error: $e');
        }
      }

      return EditCommentResult(
        success: true,
        changed: true,
        commentId: commentId,
        oldContent: oldContent,
        newContent: newContent,
        editedAt: DateTime.now(),
      );
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace, 'editComment');
      ErrorHandler.showErrorSnackbar(
        ErrorHandler.formatErrorMessage(error),
        title: 'Failed to edit comment',
      );
      return const EditCommentResult(success: false);
    }
  }

  // ============================================================
  // DELETE COMMENT (Soft Delete)
  // ============================================================

  /// Delete a comment (by comment author or post author)
  Future<DeleteCommentResult> deleteComment({required String commentId}) async {
    _ensureAuthenticated();

    try {
      var comment = await _powerSync.querySingle(
        '''
        SELECT c.*, p.user_id as post_author_id
        FROM comments c
        LEFT JOIN posts p ON p.id = c.post_id
        WHERE c.id = ?
        ''',
        parameters: [commentId],
      );

      if (comment == null && _powerSync.isOnline) {
        try {
          final res = await _supabase
              .from('comments')
              .select('*, posts!comments_post_id_fkey(user_id)')
              .eq('id', commentId)
              .maybeSingle();
          if (res != null) {
            final p = res['posts'] as Map<String, dynamic>?;
            res['post_author_id'] = p?['user_id'];
            comment = res;
          }
        } catch (e) {
          logW('Supabase online fetch comment for delete error: $e');
        }
      }

      if (comment == null) {
        AppSnackbar.error('Comment not found');
        return const DeleteCommentResult(success: false);
      }

      final commentAuthorId = comment['user_id'] as String;
      final postAuthorId = comment['post_author_id'] as String?;
      final postId = comment['post_id'] as String;
      final parentId = comment['parent_comment_id'] as String?;

      // Check authorization
      final isCommentAuthor = commentAuthorId == _currentUserId;
      final isPostAuthor =
          postAuthorId != null && postAuthorId == _currentUserId;

      if (!isCommentAuthor && !isPostAuthor) {
        AppSnackbar.error('Unauthorized to delete this comment');
        return const DeleteCommentResult(success: false);
      }

      // Soft delete locally
      await _powerSync.update('comments', {'is_deleted': 1}, commentId);

      // Soft delete online
      if (_powerSync.isOnline) {
        try {
          await _supabase
              .from('comments')
              .update({'is_deleted': true})
              .eq('id', commentId);
        } catch (e) {
          logW('Supabase online delete comment error: $e');
        }
      }

      // Recalculate counts
      await _recalculatePostCommentCount(postId);
      if (parentId != null) {
        await _recalculateParentRepliesCount(parentId);
      }

      AppSnackbar.success('Comment deleted');

      return DeleteCommentResult(
        success: true,
        commentId: commentId,
        deletedBy: isPostAuthor && !isCommentAuthor
            ? 'post_author'
            : 'comment_author',
      );
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace, 'deleteComment');
      ErrorHandler.showErrorSnackbar(
        ErrorHandler.formatErrorMessage(error),
        title: 'Failed to delete comment',
      );
      return const DeleteCommentResult(success: false);
    }
  }

  // ============================================================
  // PIN COMMENT (Post author only)
  // ============================================================

  /// Pin or unpin a comment (only 1 pinned comment per post)
  Future<PinCommentResult> togglePinComment({required String commentId}) async {
    _ensureAuthenticated();

    try {
      var comment = await _powerSync.querySingle(
        '''
        SELECT c.*, p.user_id as post_author_id
        FROM comments c
        LEFT JOIN posts p ON p.id = c.post_id
        WHERE c.id = ?
        ''',
        parameters: [commentId],
      );

      if (comment == null && _powerSync.isOnline) {
        try {
          final res = await _supabase
              .from('comments')
              .select('*, posts!comments_post_id_fkey(user_id)')
              .eq('id', commentId)
              .maybeSingle();
          if (res != null) {
            final p = res['posts'] as Map<String, dynamic>?;
            res['post_author_id'] = p?['user_id'];
            comment = res;
          }
        } catch (_) {}
      }

      if (comment == null) {
        AppSnackbar.error('Comment not found');
        return const PinCommentResult(success: false);
      }

      final postAuthorId = comment['post_author_id'] as String?;
      if (postAuthorId != _currentUserId) {
        AppSnackbar.error('Only the post author can pin comments');
        return const PinCommentResult(success: false);
      }

      final isPinned = _parseBool(comment['is_pinned']);
      final postId = comment['post_id'] as String;

      if (!isPinned) {
        // Unpin existing pinned comment
        await _powerSync.execute(
          'UPDATE comments SET is_pinned = 0, updated_at = ? WHERE post_id = ? AND is_pinned = 1',
          [DateTime.now().toIso8601String(), postId],
        );
        if (_powerSync.isOnline) {
          try {
            await _supabase
                .from('comments')
                .update({'is_pinned': false})
                .eq('post_id', postId)
                .eq('is_pinned', true);
          } catch (_) {}
        }
      }

      // Toggle pin
      await _powerSync.update('comments', {
        'is_pinned': isPinned ? 0 : 1,
      }, commentId);

      if (_powerSync.isOnline) {
        try {
          await _supabase
              .from('comments')
              .update({'is_pinned': !isPinned})
              .eq('id', commentId);
        } catch (_) {}
      }

      AppSnackbar.success(isPinned ? 'Comment unpinned' : 'Comment pinned');

      return PinCommentResult(
        success: true,
        commentId: commentId,
        isPinned: !isPinned,
      );
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace, 'togglePinComment');
      return const PinCommentResult(success: false);
    }
  }

  // ============================================================
  // HIDE COMMENT (Post author moderation)
  // ============================================================

  /// Hide or unhide a comment (post author moderation)
  Future<HideCommentResult> toggleHideComment({
    required String commentId,
    bool hide = true,
  }) async {
    _ensureAuthenticated();

    try {
      var comment = await _powerSync.querySingle(
        '''
        SELECT c.*, p.user_id as post_author_id
        FROM comments c
        LEFT JOIN posts p ON p.id = c.post_id
        WHERE c.id = ?
        ''',
        parameters: [commentId],
      );

      if (comment == null && _powerSync.isOnline) {
        try {
          final res = await _supabase
              .from('comments')
              .select('*, posts!comments_post_id_fkey(user_id)')
              .eq('id', commentId)
              .maybeSingle();
          if (res != null) {
            final p = res['posts'] as Map<String, dynamic>?;
            res['post_author_id'] = p?['user_id'];
            comment = res;
          }
        } catch (_) {}
      }

      if (comment == null) {
        AppSnackbar.error('Comment not found');
        return const HideCommentResult(success: false);
      }

      final postAuthorId = comment['post_author_id'] as String?;
      if (postAuthorId != _currentUserId) {
        AppSnackbar.error('Only the post author can hide comments');
        return const HideCommentResult(success: false);
      }

      await _powerSync.update('comments', {
        'is_hidden': hide ? 1 : 0,
      }, commentId);

      if (_powerSync.isOnline) {
        try {
          await _supabase
              .from('comments')
              .update({'is_hidden': hide})
              .eq('id', commentId);
        } catch (_) {}
      }

      AppSnackbar.success(hide ? 'Comment hidden' : 'Comment visible');

      return HideCommentResult(
        success: true,
        commentId: commentId,
        isHidden: hide,
      );
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace, 'toggleHideComment');
      return const HideCommentResult(success: false);
    }
  }

  // ============================================================
  // COMMENT COUNT
  // ============================================================

  /// Get comment count for a post
  Future<int> getCommentCount(String postId) async {
    try {
      final result = await _powerSync.querySingle(
        'SELECT COUNT(*) as count FROM comments WHERE (post_id = ? OR post_id = (SELECT id FROM posts WHERE source_id = ? LIMIT 1)) AND is_deleted = 0',
        parameters: [postId, postId],
      );
      return result?['count'] as int? ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Get reply count for a comment
  Future<int> getReplyCount(String commentId) async {
    try {
      final result = await _powerSync.querySingle(
        'SELECT COUNT(*) as count FROM comments WHERE parent_comment_id = ? AND is_deleted = 0',
        parameters: [commentId],
      );
      return result?['count'] as int? ?? 0;
    } catch (_) {
      return 0;
    }
  }

  // ============================================================
  // LIKE & DISLIKE
  // ============================================================

  Set<String> _parseUserIdsSet(dynamic raw) {
    if (raw == null) return {};
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toSet();
    }
    if (raw is String) {
      final str = raw.trim();
      if (str.isEmpty || str == '{}' || str == '[]') return {};
      if (str.startsWith('[') && str.endsWith(']')) {
        try {
          final decoded = jsonDecode(str);
          if (decoded is List) {
            return decoded
                .map((e) => e.toString().trim())
                .where((s) => s.isNotEmpty)
                .toSet();
          }
        } catch (_) {}
      }
      if (str.startsWith('{') && str.endsWith('}')) {
        final inner = str.substring(1, str.length - 1);
        return inner
            .split(',')
            .map((e) => e.replaceAll('"', '').trim())
            .where((s) => s.isNotEmpty)
            .toSet();
      }
    }
    return {};
  }

  Map<String, dynamic> _parseReactionsCountMap(dynamic raw) {
    if (raw == null) return {'total': 0, 'like': 0, 'dislike': 0};
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return {'total': 0, 'like': 0, 'dislike': 0};
  }

  Future<bool> likeComment(String commentId) async {
    _ensureAuthenticated();
    final userId = _currentUserId!;
    bool rpcSuccess = false;

    // 1. Try server RPC first if online
    if (_powerSync.isOnline) {
      try {
        await _supabase.rpc(
          'like_comment',
          params: {'p_comment_id': commentId, 'p_user_id': userId},
        );
        rpcSuccess = true;
      } catch (e) {
        logW('likeComment RPC failed ($e), executing local and table fallback');
      }
    }

    // 2. Fallback / Local sync: update liked_by_users & reactions_count
    try {
      Map<String, dynamic>? commentRow;
      try {
        commentRow = await _powerSync.querySingle(
          'SELECT id, liked_by_users, disliked_by_users, reactions_count FROM comments WHERE id = ?',
          parameters: [commentId],
        );
      } catch (_) {}

      if (commentRow == null && _powerSync.isOnline) {
        try {
          commentRow = await _supabase
              .from('comments')
              .select('id, liked_by_users, disliked_by_users, reactions_count')
              .eq('id', commentId)
              .maybeSingle();
        } catch (_) {}
      }

      final likedSet = _parseUserIdsSet(commentRow?['liked_by_users']);
      final dislikedSet = _parseUserIdsSet(commentRow?['disliked_by_users']);
      final reactionsMap = _parseReactionsCountMap(
        commentRow?['reactions_count'],
      );

      final wasLiked = likedSet.contains(userId);
      if (wasLiked) {
        likedSet.remove(userId);
      } else {
        likedSet.add(userId);
        dislikedSet.remove(userId);
      }

      final likesCount = likedSet.length;
      final dislikesCount = dislikedSet.length;
      reactionsMap['like'] = likesCount;
      reactionsMap['dislike'] = dislikesCount;
      reactionsMap['total'] = likesCount + dislikesCount;

      final likedList = likedSet.toList();
      final dislikedList = dislikedSet.toList();

      final updatePayload = {
        'liked_by_users': likedList,
        'disliked_by_users': dislikedList,
        'reactions_count': reactionsMap,
      };

      // Update PowerSync local database so UI and offline state stay consistent
      try {
        await _powerSync.update('comments', updatePayload, commentId);
      } catch (e) {
        logW('PowerSync update comment like failed: $e');
      }

      // If RPC didn't succeed and online, try direct table update on Supabase
      if (!rpcSuccess && _powerSync.isOnline) {
        try {
          await _supabase
              .from('comments')
              .update(updatePayload)
              .eq('id', commentId);
        } catch (e) {
          logW('Direct Supabase comment like update failed: $e');
        }
      }

      return true;
    } catch (e) {
      logW('likeComment error: $e');
      return rpcSuccess;
    }
  }

  Future<bool> dislikeComment(String commentId) async {
    _ensureAuthenticated();
    final userId = _currentUserId!;
    bool rpcSuccess = false;

    // 1. Try server RPC first if online
    if (_powerSync.isOnline) {
      try {
        await _supabase.rpc(
          'dislike_comment',
          params: {'p_comment_id': commentId, 'p_user_id': userId},
        );
        rpcSuccess = true;
      } catch (e) {
        logW(
          'dislikeComment RPC failed ($e), executing local and table fallback',
        );
      }
    }

    // 2. Fallback / Local sync: update disliked_by_users & reactions_count
    try {
      Map<String, dynamic>? commentRow;
      try {
        commentRow = await _powerSync.querySingle(
          'SELECT id, liked_by_users, disliked_by_users, reactions_count FROM comments WHERE id = ?',
          parameters: [commentId],
        );
      } catch (_) {}

      if (commentRow == null && _powerSync.isOnline) {
        try {
          commentRow = await _supabase
              .from('comments')
              .select('id, liked_by_users, disliked_by_users, reactions_count')
              .eq('id', commentId)
              .maybeSingle();
        } catch (_) {}
      }

      final likedSet = _parseUserIdsSet(commentRow?['liked_by_users']);
      final dislikedSet = _parseUserIdsSet(commentRow?['disliked_by_users']);
      final reactionsMap = _parseReactionsCountMap(
        commentRow?['reactions_count'],
      );

      final wasDisliked = dislikedSet.contains(userId);
      if (wasDisliked) {
        dislikedSet.remove(userId);
      } else {
        dislikedSet.add(userId);
        likedSet.remove(userId);
      }

      final likesCount = likedSet.length;
      final dislikesCount = dislikedSet.length;
      reactionsMap['like'] = likesCount;
      reactionsMap['dislike'] = dislikesCount;
      reactionsMap['total'] = likesCount + dislikesCount;

      final likedList = likedSet.toList();
      final dislikedList = dislikedSet.toList();

      final updatePayload = {
        'liked_by_users': likedList,
        'disliked_by_users': dislikedList,
        'reactions_count': reactionsMap,
      };

      // Update PowerSync local database so UI and offline state stay consistent
      try {
        await _powerSync.update('comments', updatePayload, commentId);
      } catch (e) {
        logW('PowerSync update comment dislike failed: $e');
      }

      // If RPC didn't succeed and online, try direct table update on Supabase
      if (!rpcSuccess && _powerSync.isOnline) {
        try {
          await _supabase
              .from('comments')
              .update(updatePayload)
              .eq('id', commentId);
        } catch (e) {
          logW('Direct Supabase comment dislike update failed: $e');
        }
      }

      return true;
    } catch (e) {
      logW('dislikeComment error: $e');
      return rpcSuccess;
    }
  }

  // ============================================================
  // SUPABASE RPC (Online)
  // ============================================================

  /// Add comment via Supabase RPC
  Future<CommentModel?> addCommentViaServer({
    required String postId,
    required String content,
    String? parentCommentId,
    List<String>? mentions,
    List<String>? mentionedUsernames,
    CommentMedia? media,
  }) async {
    _ensureAuthenticated();

    try {
      return await addComment(
        postId: postId,
        content: content,
        parentCommentId: parentCommentId,
        mentions: mentions,
        mentionedUsernames: mentionedUsernames,
        media: media,
      );
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace, 'addCommentViaServer');
      return null;
    }
  }

  /// Fetch post comments directly from Supabase (Online) with profile joins and fallback to local SQLite
  Future<CommentsList> fetchPostCommentsFromServer({
    required String postId,
    CommentSortBy sortBy = CommentSortBy.newest,
    int limit = 50,
    int offset = 0,
    String? parentCommentId,
  }) async {
    try {
      // 1. Resolve actualPostId from postId (in case postId passed in is source_id)
      String actualPostId = postId;
      final localPost = await _powerSync.querySingle(
        'SELECT id FROM posts WHERE id = ? OR source_id = ? LIMIT 1',
        parameters: [postId, postId],
      );
      if (localPost != null && localPost['id'] != null) {
        actualPostId = localPost['id'] as String;
      } else {
        try {
          final res = await _supabase
              .from('posts')
              .select('id')
              .or('id.eq.$postId,source_id.eq.$postId')
              .limit(1)
              .maybeSingle();
          if (res != null && res['id'] != null) {
            actualPostId = res['id'] as String;
          }
        } catch (_) {}
      }

      // 2. Query comments from Supabase
      dynamic query = _supabase
          .from('comments')
          .select()
          .eq('post_id', actualPostId)
          .eq('is_deleted', false);

      if (parentCommentId != null) {
        String? parentPath;
        try {
          final pComment = await _powerSync.querySingle(
            'SELECT thread_path FROM comments WHERE id = ? LIMIT 1',
            parameters: [parentCommentId],
          );
          parentPath = pComment?['thread_path'] as String?;
        } catch (_) {}

        if (parentPath != null && parentPath.isNotEmpty) {
          query = query.or(
            'thread_path.like.$parentPath/%,parent_comment_id.eq.$parentCommentId,id.eq.$parentCommentId',
          );
        } else {
          query = query.or(
            'parent_comment_id.eq.$parentCommentId,id.eq.$parentCommentId',
          );
        }
      }

      switch (sortBy) {
        case CommentSortBy.oldest:
          query = query.order('created_at', ascending: true);
          break;
        case CommentSortBy.top:
          query = query.order('created_at', ascending: false);
          break;
        case CommentSortBy.threaded:
          query = query.order('thread_path', ascending: true);
          break;
        case CommentSortBy.newest:
          query = query
              .order('is_pinned', ascending: false)
              .order('created_at', ascending: false);
          break;
      }

      final data = await query.range(offset, offset + limit - 1);
      if (data is List && data.isNotEmpty) {
        final rawComments = List<Map<String, dynamic>>.from(data);

        // Fetch user profiles for commenters and reply recipients
        final userIds = rawComments
            .map((c) => c['user_id']?.toString())
            .whereType<String>()
            .toSet()
            .toList();

        final replyUserIds = rawComments
            .map((c) => c['reply_to_user_id']?.toString())
            .whereType<String>()
            .toSet()
            .toList();

        final allProfileIds = {...userIds, ...replyUserIds}.toList();

        Map<String, Map<String, dynamic>> profilesMap = {};
        if (allProfileIds.isNotEmpty) {
          try {
            final List<dynamic> profiles = await _supabase
                .from('user_profiles')
                .select('id, user_id, username, display_name, profile_url')
                .filter('user_id', 'in', allProfileIds);

            for (final p in profiles) {
              final map = p as Map<String, dynamic>;
              final uid = map['user_id']?.toString() ?? map['id']?.toString();
              if (uid != null) {
                profilesMap[uid] = map;
              }
            }
          } catch (e) {
            logW('Failed to fetch user profiles for comments: $e');
          }
        }

        final parsed = rawComments.map((c) {
          final authorId = c['user_id']?.toString();
          final replyId = c['reply_to_user_id']?.toString();
          final authorProfile = authorId != null ? profilesMap[authorId] : null;
          final replyProfile = replyId != null ? profilesMap[replyId] : null;

          final map = Map<String, dynamic>.from(c);
          map['username'] = authorProfile?['username'];
          map['display_name'] = authorProfile?['display_name'];
          map['profile_url'] = authorProfile?['profile_url'];
          map['reply_to_username'] = replyProfile?['username'];
          map['reply_to_display_name'] = replyProfile?['display_name'];

          if (_currentUserId != null) {
            final likedBy = c['liked_by_users'];
            final dislikedBy = c['disliked_by_users'];
            map['is_liked'] =
                likedBy?.toString().contains(_currentUserId!) ?? false;
            map['is_disliked'] =
                dislikedBy?.toString().contains(_currentUserId!) ?? false;
          }

          return map;
        }).toList();

        // Get total count from Supabase
        int totalCount = parsed.length;
        if (parentCommentId == null) {
          try {
            final List<dynamic> countRes = await _supabase
                .from('comments')
                .select('id')
                .eq('post_id', actualPostId)
                .eq('is_deleted', false);
            totalCount = countRes.length;
          } catch (_) {}
        } else {
          totalCount = parsed.where((c) => c['id'] != parentCommentId).length;
        }

        return CommentsList.fromJsonList(
          postId,
          parsed,
          sortBy: sortBy,
          offset: offset,
          limit: limit,
          totalCount: totalCount,
          parentCommentId: parentCommentId,
        );
      }
    } catch (error) {
      logW(
        'fetchPostCommentsFromServer online error, falling back to local: $error',
      );
    }

    // Fallback to local SQLite PowerSync
    return await getPostComments(
      postId: postId,
      sortBy: sortBy,
      limit: limit,
      offset: offset,
      parentCommentId: parentCommentId,
    );
  }

  // ============================================================
  // PRIVATE: COUNT RECALCULATION
  // ============================================================

  /// Recalculate comment count on a post
  Future<void> _recalculatePostCommentCount(String postId) async {
    try {
      int count = 0;
      final result = await _powerSync.querySingle(
        'SELECT COUNT(*) as count FROM comments WHERE post_id = ? AND is_deleted = 0',
        parameters: [postId],
      );
      count = (result?['count'] as num?)?.toInt() ?? 0;

      if (_powerSync.isOnline) {
        try {
          final countRes = await _supabase
              .from('comments')
              .select('id')
              .eq('post_id', postId)
              .eq('is_deleted', false);
          count = (countRes as List).length;
          await _supabase
              .from('posts')
              .update({'comments_count': count})
              .eq('id', postId);
        } catch (_) {}
      }

      await _powerSync.update('posts', {'comments_count': count}, postId);
    } catch (e) {
      logW('Failed to recalculate post comment count: $e');
    }
  }

  /// Recalculate replies count on a parent comment
  Future<void> _recalculateParentRepliesCount(String parentCommentId) async {
    try {
      int count = 0;
      final result = await _powerSync.querySingle(
        'SELECT COUNT(*) as count FROM comments WHERE parent_comment_id = ? AND is_deleted = 0',
        parameters: [parentCommentId],
      );
      count = (result?['count'] as num?)?.toInt() ?? 0;

      if (_powerSync.isOnline) {
        try {
          final countRes = await _supabase
              .from('comments')
              .select('id')
              .eq('parent_comment_id', parentCommentId)
              .eq('is_deleted', false);
          count = (countRes as List).length;
          await _supabase
              .from('comments')
              .update({'replies_count': count})
              .eq('id', parentCommentId);
        } catch (_) {}
      }

      await _powerSync.update('comments', {
        'replies_count': count,
      }, parentCommentId);
    } catch (e) {
      logW('Failed to recalculate parent replies count: $e');
    }
  }

  /// Force recalculate all counts for a post's comments
  Future<void> recalculateAllCounts(String postId) async {
    try {
      await _recalculatePostCommentCount(postId);

      final parents = await _powerSync.executeQuery(
        'SELECT DISTINCT parent_comment_id FROM comments WHERE post_id = ? AND parent_comment_id IS NOT NULL',
        parameters: [postId],
      );

      for (final row in parents) {
        final parentId = row['parent_comment_id'] as String;
        await _recalculateParentRepliesCount(parentId);
      }

      logI('Recalculated all comment counts for post $postId');
    } catch (error, stackTrace) {
      ErrorHandler.handleError(error, stackTrace, 'recalculateAllCounts');
    }
  }
}
