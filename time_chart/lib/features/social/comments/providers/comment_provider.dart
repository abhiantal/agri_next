// ============================================================
// 📁 providers/comment_provider.dart (ENHANCED)
// Complete Comment Provider with UI State Management
// ============================================================

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../repositories/comment_repository.dart';
import '../models/comments_model.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';

class CommentProvider extends ChangeNotifier {
  final CommentRepository _repository;
  bool _isDisposed = false;

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  // ============================================================
  // STATE - COMMENTS LISTS
  // ============================================================
  final Map<String, CommentsList> _commentsLists = {};
  final Map<String, bool> _repliesLoading = {};
  final Map<String, bool> _expandedComments = {};
  final Map<String, CommentInputState> _inputStates = {};

  String? _activePostId;
  bool _isLoading = false;
  String? _error;

  /// Optional listener for live sync across providers (e.g., PostProvider)
  void Function(String postId, int newCount)? onCommentCountChanged;

  CommentProvider({CommentRepository? repository})
    : _repository = repository ?? CommentRepository();

  // ============================================================
  // GETTERS
  // ============================================================
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get activePostId => _activePostId;

  CommentsList getCommentsList(String postId) {
    return _commentsLists[postId] ?? CommentsList(postId: postId);
  }

  /// Get live comment count for a post with fallback to widget snapshot
  int getCommentCount(String postId, [int fallback = 0]) {
    final list = _commentsLists[postId];
    if (list != null) {
      return list.totalCount;
    }
    return fallback;
  }

  /// Initialize comment count without overwriting if already tracked
  void initializeCommentCount(String postId, int count) {
    if (!_commentsLists.containsKey(postId)) {
      _commentsLists[postId] = CommentsList(postId: postId, totalCount: count);
    }
  }

  CommentInputState getInputState(String postId) {
    return _inputStates[postId] ?? const CommentInputState();
  }

  bool isRepliesLoading(String commentId) {
    return _repliesLoading[commentId] ?? false;
  }

  bool isExpanded(String commentId) {
    return _expandedComments[commentId] ?? false;
  }

  // ============================================================
  // SET ACTIVE POST
  // ============================================================
  void setActivePost(String? postId) {
    _activePostId = postId;
    notifyListeners();
  }

  // ============================================================
  // LOAD COMMENTS
  // ============================================================
  Future<void> loadComments({
    required String postId,
    CommentSortBy sortBy = CommentSortBy.top,
    bool refresh = false,
  }) async {
    if (_isLoading && !refresh) return;

    _isLoading = true;
    _error = null;

    if (refresh) {
      _commentsLists[postId] = CommentsList(postId: postId, isLoading: true);
    } else {
      _commentsLists[postId] =
          (_commentsLists[postId] ?? CommentsList(postId: postId)).copyWith(
            isLoading: true,
          );
    }

    notifyListeners();

    try {
      final comments = await _repository.fetchPostCommentsFromServer(
        postId: postId,
        sortBy: sortBy,
        offset: refresh ? 0 : (_commentsLists[postId]?.offset ?? 0),
      );

      if (refresh ||
          _commentsLists[postId] == null ||
          _commentsLists[postId]!.comments.isEmpty) {
        _commentsLists[postId] = comments;
      } else {
        final existing = _commentsLists[postId]!;
        final existingRootIds = existing.comments.map((c) => c.id).toSet();
        final newRoots = comments.comments
            .where((c) => !existingRootIds.contains(c.id))
            .toList();

        // Update existing roots with any new replies received
        final updatedExistingRoots = existing.comments.map((existingRoot) {
          final incoming = comments.comments.firstWhere(
            (c) => c.id == existingRoot.id,
            orElse: () => CommentModel.empty(),
          );
          if (incoming.isEmpty) return existingRoot;

          final existingReplyIds = existingRoot.replies
              .map((r) => r.id)
              .toSet();
          final newReplies = incoming.replies
              .where((r) => !existingReplyIds.contains(r.id))
              .toList();

          return existingRoot.copyWith(
            replies: [...existingRoot.replies, ...newReplies],
            repliesCount: incoming.repliesCount > existingRoot.repliesCount
                ? incoming.repliesCount
                : existingRoot.repliesCount,
          );
        }).toList();

        _commentsLists[postId] = existing.copyWith(
          comments: [...updatedExistingRoots, ...newRoots],
          offset: comments.offset,
          totalCount: comments.totalCount,
        );
      }
    } catch (e) {
      logW('Error loading comments from server, falling back to local: $e');
      try {
        final localComments = await _repository.getPostComments(
          postId: postId,
          sortBy: sortBy,
          offset: refresh ? 0 : (_commentsLists[postId]?.offset ?? 0),
        );
        if (refresh ||
            _commentsLists[postId] == null ||
            _commentsLists[postId]!.comments.isEmpty) {
          _commentsLists[postId] = localComments;
        } else {
          final existing = _commentsLists[postId]!;
          final existingRootIds = existing.comments.map((c) => c.id).toSet();
          final newRoots = localComments.comments
              .where((c) => !existingRootIds.contains(c.id))
              .toList();
          _commentsLists[postId] = existing.copyWith(
            comments: [...existing.comments, ...newRoots],
            offset: localComments.offset,
            totalCount: localComments.totalCount,
          );
        }
      } catch (localErr) {
        _error = 'Failed to load comments';
      }
    }

    _isLoading = false;
    notifyListeners();
  }

  // ============================================================
  // LOAD REPLIES
  // ============================================================
  Future<void> loadReplies({
    required String postId,
    required String commentId,
  }) async {
    if (_repliesLoading[commentId] == true) return;

    _repliesLoading[commentId] = true;
    notifyListeners();

    try {
      final repliesList = await _repository.fetchPostCommentsFromServer(
        postId: postId,
        parentCommentId: commentId,
        sortBy: CommentSortBy.threaded,
      );
      final replies = repliesList.comments
          .where((c) => c.id != commentId)
          .toList();

      final currentList = _commentsLists[postId];
      if (currentList != null) {
        // Find which root comment contains commentId (or is commentId)
        CommentModel? targetRoot;
        for (final c in currentList.comments) {
          if (c.id == commentId || _findInTree(c, commentId) != null) {
            targetRoot = c;
            break;
          }
        }

        if (targetRoot != null) {
          final existingIds = targetRoot.replies.map((r) => r.id).toSet();
          final newReplies = replies
              .where((r) => !existingIds.contains(r.id))
              .toList();

          final updatedRoot = targetRoot.copyWith(
            replies: [...targetRoot.replies, ...newReplies],
          );

          final finalizedRoot = _updateInTree(
            updatedRoot,
            commentId,
            (c) => c.copyWith(isRepliesLoaded: true, isExpanded: true),
          );

          _commentsLists[postId] = currentList.copyWith(
            comments: currentList.comments.map((c) {
              return c.id == targetRoot!.id ? finalizedRoot : c;
            }).toList(),
          );
        }
      }

      _expandedComments[commentId] = true;
    } catch (e) {
      AppSnackbar.error('Failed to load replies');
    }

    _repliesLoading[commentId] = false;
    notifyListeners();
  }

  Future<void> loadMoreReplies({
    required String postId,
    required String commentId,
  }) async {
    final currentList = _commentsLists[postId];
    if (currentList == null) return;

    final comment = currentList.comments.firstWhere(
      (c) => c.id == commentId,
      orElse: () => CommentModel.empty(),
    );

    if (comment.isEmpty || _repliesLoading[commentId] == true) return;

    _repliesLoading[commentId] = true;
    notifyListeners();

    try {
      final moreRepliesList = await _repository.fetchPostCommentsFromServer(
        postId: postId,
        parentCommentId: commentId,
        offset: comment.replies.length,
        sortBy: CommentSortBy.threaded,
      );
      final moreReplies = moreRepliesList.comments
          .where((c) => c.id != commentId)
          .toList();

      final updatedComments = currentList.comments.map((c) {
        if (c.id == commentId) {
          final existingIds = c.replies.map((r) => r.id).toSet();
          final newReplies = moreReplies
              .where((r) => !existingIds.contains(r.id))
              .toList();
          return c.copyWith(replies: [...c.replies, ...newReplies]);
        }
        return c;
      }).toList();

      _commentsLists[postId] = currentList.copyWith(comments: updatedComments);
    } catch (e) {
      AppSnackbar.error('Failed to load more replies');
    }

    _repliesLoading[commentId] = false;
    notifyListeners();
  }

  // ============================================================
  // TOGGLE REPLIES
  // ============================================================
  void toggleReplies({required String postId, required String commentId}) {
    final comment = _findComment(postId, commentId);
    final isCurrentlyExpanded =
        _expandedComments[commentId] ?? (comment?.isExpanded ?? false);

    if (isCurrentlyExpanded) {
      _expandedComments[commentId] = false;
      _updateCommentInList(
        postId,
        commentId,
        (c) => c.copyWith(isExpanded: false),
      );
    } else {
      _expandedComments[commentId] = true;
      _updateCommentInList(
        postId,
        commentId,
        (c) => c.copyWith(isExpanded: true),
      );

      if (comment != null && !comment.isRepliesLoaded && comment.hasReplies) {
        loadReplies(postId: postId, commentId: commentId);
      }
    }

    notifyListeners();
  }

  bool isAncestorsExpanded(String postId, CommentModel comment) {
    String? currentParentId = comment.parentCommentId;
    while (currentParentId != null) {
      final parent = _findComment(postId, currentParentId);
      if (parent != null) {
        final isExpanded =
            _expandedComments[currentParentId] ?? parent.isExpanded;
        if (!isExpanded) {
          return false;
        }
        currentParentId = parent.parentCommentId;
      } else {
        break;
      }
    }
    return true;
  }

  // ============================================================
  // ADD COMMENT
  // ============================================================
  Future<CommentModel?> addComment({
    required String postId,
    required String content,
    String? parentCommentId,
    List<String>? mentions,
    CommentMedia? media,
  }) async {
    final inputState = _inputStates[postId] ?? const CommentInputState();

    // ⚡ 0ms Optimistic UI: Immediately render comment in UI before waiting for network
    final currentUserId = Supabase.instance.client.auth.currentUser?.id ?? '';
    final now = DateTime.now();
    final tempId = const Uuid().v4();
    final optimisticComment = CommentModel(
      id: tempId,
      userId: currentUserId,
      postId: postId,
      content: content,
      parentCommentId: parentCommentId,
      createdAt: now,
      updatedAt: now,
    );

    final initialList = _commentsLists[postId] ?? CommentsList(postId: postId);
    if (parentCommentId == null) {
      _commentsLists[postId] = initialList.addComment(optimisticComment);
    }
    _inputStates[postId] = const CommentInputState();
    notifyListeners();

    try {
      CommentMedia? finalMedia = media;

      // Upload local media to Supabase in parallel if it's not a URL
      if (media != null) {
        if (media.items != null && media.items!.isNotEmpty) {
          // Upload multiple items (1-3 files) in parallel
          final List<CommentMedia> itemsToUpload = [];
          final List<File> filesToUpload = [];
          final List<CommentMedia> directItems = [];

          for (final item in media.items!) {
            if (!item.url.startsWith('http') && !item.url.startsWith('user/')) {
              itemsToUpload.add(item);
              filesToUpload.add(File(item.url));
            } else {
              directItems.add(item);
            }
          }

          if (filesToUpload.isNotEmpty) {
            final uploadedPaths = await UniversalMediaService().uploadMultiple(
              files: filesToUpload,
              bucket: MediaBucket.socialMedia,
              customPath: '$postId/comment',
            );

            for (int i = 0; i < itemsToUpload.length; i++) {
              if (i < uploadedPaths.length) {
                directItems.add(
                  itemsToUpload[i].copyWith(url: uploadedPaths[i]),
                );
              }
            }
          }

          if (directItems.isNotEmpty) {
            finalMedia = CommentMedia(
              type: directItems.first.type,
              url: directItems.first.url,
              items: directItems,
            );
          }
        } else if (!media.url.startsWith('http') &&
            !media.url.startsWith('user/')) {
          final uploadedPath = await UniversalMediaService().uploadSingle(
            file: File(media.url),
            bucket: MediaBucket.socialMedia,
            customPath: '$postId/comment',
          );

          if (uploadedPath != null) {
            finalMedia = media.copyWith(url: uploadedPath);
          } else {
            logE('Failed to upload comment media');
          }
        }
      }

      final comment = await _repository.addCommentViaServer(
        postId: postId,
        content: content,
        parentCommentId: parentCommentId,
        mentions: mentions,
        mentionedUsernames: _extractUsernames(content),
        media: finalMedia,
      );

      if (comment != null) {
        final currentList =
            _commentsLists[postId] ?? CommentsList(postId: postId);
        if (parentCommentId != null) {
          // Find the root comment ID if parentCommentId is a reply
          String targetRootId = parentCommentId;
          final isReply = currentList.comments
              .expand((c) => c.replies)
              .any((r) => r.id == parentCommentId);

          if (isReply) {
            final root = currentList.comments.firstWhere(
              (c) => c.replies.any((r) => r.id == parentCommentId),
            );
            targetRootId = root.id;
          }

          // Add as reply (deduplicated)
          final updatedComments = currentList.comments.map((c) {
            if (c.id == targetRootId) {
              final existingReplies = c.replies
                  .where((r) => r.id != comment.id)
                  .toList();
              final newReplies = [...existingReplies, comment];
              final newRepliesCount = math.max(
                c.repliesCount + 1,
                newReplies.length,
              );
              return c.copyWith(
                replies: newReplies,
                repliesCount: newRepliesCount,
                isRepliesLoaded: true,
                isExpanded: true,
              );
            }
            return c;
          }).toList();

          _commentsLists[postId] = currentList.copyWith(
            comments: updatedComments,
            totalCount: currentList.totalCount + 1,
          );

          _expandedComments[targetRootId] = true;
          _expandedComments[comment.id] = true;
          _expandedComments[parentCommentId] = true;
        } else {
          // Replace optimistic temp comment with authoritative server comment
          final updated = currentList.comments
              .map((c) => c.id == tempId ? comment : c)
              .toList();
          _commentsLists[postId] = currentList.copyWith(comments: updated);
        }

        final updatedTotal = _commentsLists[postId]?.totalCount ?? 0;
        onCommentCountChanged?.call(postId, updatedTotal);

        // Clear input state
        _inputStates[postId] = const CommentInputState();
        notifyListeners();

        return comment;
      }

      // Rollback optimistic comment when server/local creation returns null
      if (parentCommentId == null) {
        final listNow = _commentsLists[postId];
        if (listNow != null) {
          final updated = listNow.comments
              .where((c) => c.id != tempId)
              .toList();
          _commentsLists[postId] = listNow.copyWith(
            comments: updated,
            totalCount: math.max(0, listNow.totalCount - 1),
          );
        }
      }
    } catch (e) {
      // Rollback optimistic comment on failure
      if (parentCommentId == null) {
        final listNow = _commentsLists[postId];
        if (listNow != null) {
          final updated = listNow.comments
              .where((c) => c.id != tempId)
              .toList();
          _commentsLists[postId] = listNow.copyWith(
            comments: updated,
            totalCount: math.max(0, listNow.totalCount - 1),
          );
        }
      }
      AppSnackbar.error('Failed to add comment');
    }

    _inputStates[postId] = inputState.copyWith(isSubmitting: false);
    notifyListeners();
    return null;
  }

  // ============================================================
  // EDIT COMMENT
  // ============================================================
  Future<bool> editComment({
    required String commentId,
    required String newContent,
    required String postId,
  }) async {
    try {
      final result = await _repository.editComment(
        commentId: commentId,
        newContent: newContent,
      );

      if (result.success) {
        if (result.changed) {
          _updateCommentInList(postId, commentId, (comment) {
            return comment.copyWith(
              content: newContent,
              isEdited: true,
              editedAt: result.editedAt ?? DateTime.now(),
            );
          });
        }

        _inputStates[postId] = const CommentInputState();
        notifyListeners();
        return true;
      }

      return false;
    } catch (e) {
      AppSnackbar.error('Failed to edit comment');
      return false;
    }
  }

  void startEditing(String postId, CommentModel comment) {
    _inputStates[postId] = CommentInputState.editing(comment);
    notifyListeners();
  }

  void cancelEditing(String postId) {
    _inputStates[postId] = const CommentInputState();
    notifyListeners();
  }

  // ============================================================
  // DELETE COMMENT
  // ============================================================
  Future<bool> deleteComment({
    required String commentId,
    required String postId,
  }) async {
    try {
      final result = await _repository.deleteComment(commentId: commentId);

      if (result.success) {
        final currentList = _commentsLists[postId];
        if (currentList != null) {
          final updatedComments = <CommentModel>[];
          for (final c in currentList.comments) {
            if (c.id == commentId) {
              continue; // remove root comment
            }
            if (c.replies.isNotEmpty) {
              final filteredReplies = c.replies
                  .where((r) => r.id != commentId)
                  .toList();
              final replyRemoved = filteredReplies.length < c.replies.length;
              updatedComments.add(
                c.copyWith(
                  replies: filteredReplies,
                  repliesCount: replyRemoved
                      ? (c.repliesCount - 1).clamp(0, 999999)
                      : c.repliesCount,
                ),
              );
            } else {
              updatedComments.add(c);
            }
          }

          _commentsLists[postId] = currentList.copyWith(
            comments: updatedComments,
            pinnedComment: currentList.pinnedComment?.id == commentId
                ? null
                : currentList.pinnedComment,
            totalCount: (currentList.totalCount - 1).clamp(
              0,
              currentList.totalCount,
            ),
          );

          final newTotal = _commentsLists[postId]?.totalCount ?? 0;
          onCommentCountChanged?.call(postId, newTotal);
        }

        _expandedComments.remove(commentId);
        _repliesLoading.remove(commentId);
        notifyListeners();

        return true;
      }

      return false;
    } catch (e) {
      AppSnackbar.error('Failed to delete comment');
      return false;
    }
  }

  // ============================================================
  // PIN/UNPIN COMMENT
  // ============================================================
  Future<bool> togglePinComment({
    required String commentId,
    required String postId,
  }) async {
    try {
      final result = await _repository.togglePinComment(commentId: commentId);

      if (result.success) {
        final currentList = _commentsLists[postId];
        if (currentList != null) {
          if (result.isPinned) {
            _commentsLists[postId] = currentList.pinComment(commentId);
          } else {
            _commentsLists[postId] = currentList.unpinComment();
          }
        }

        notifyListeners();
        return true;
      }

      return false;
    } catch (e) {
      AppSnackbar.error('Failed to pin comment');
      return false;
    }
  }

  // ============================================================
  // HIDE/UNHIDE COMMENT
  // ============================================================
  Future<bool> toggleHideComment({
    required String commentId,
    required String postId,
    bool hide = true,
  }) async {
    try {
      final result = await _repository.toggleHideComment(
        commentId: commentId,
        hide: hide,
      );

      if (result.success) {
        _updateCommentInList(postId, commentId, (comment) {
          return comment.copyWith(isHidden: result.isHidden);
        });

        notifyListeners();
        return true;
      }

      return false;
    } catch (e) {
      AppSnackbar.error('Failed to hide comment');
      return false;
    }
  }

  // ============================================================
  // INPUT STATE MANAGEMENT
  // ============================================================
  void updateInputText(String postId, String text) {
    final currentState = _inputStates[postId] ?? const CommentInputState();

    _inputStates[postId] = currentState.copyWith(
      text: text,
      detectedMentions: CommentInputState.extractMentions(text),
      detectedHashtags: CommentInputState.extractHashtags(text),
    );

    notifyListeners();
  }

  void startReply(String postId, CommentModel comment) {
    _inputStates[postId] = CommentInputState.replying(comment);
    notifyListeners();
  }

  void cancelReply(String postId) {
    final currentState = _inputStates[postId];
    if (currentState != null) {
      _inputStates[postId] = currentState.copyWith(clearReply: true, text: '');
      notifyListeners();
    }
  }

  // ============================================================
  // LIKE / DISLIKE
  // ============================================================

  Future<void> likeComment({
    required String postId,
    required String commentId,
  }) async {
    final comment = _findComment(postId, commentId);
    if (comment == null) return;

    final isCurrentlyLiked = comment.isLikedByMe;
    final isCurrentlyDisliked = comment.isDislikedByMe;

    // Optimistic update
    CommentModel updater(CommentModel c) {
      int newLikes = c.likesCount;
      int newDislikes = c.dislikesCount;

      if (isCurrentlyLiked) {
        newLikes = (newLikes - 1).clamp(0, newLikes);
      } else {
        newLikes++;
        if (isCurrentlyDisliked) {
          newDislikes = (newDislikes - 1).clamp(0, newDislikes);
        }
      }

      final newReactions = Map<String, dynamic>.from(c.reactionsCountRaw ?? {});
      newReactions['like'] = newLikes;
      newReactions['dislike'] = newDislikes;

      return c.copyWith(
        reactionsCountRaw: newReactions,
        isLikedByMe: !isCurrentlyLiked,
        isDislikedByMe: isCurrentlyLiked ? c.isDislikedByMe : false,
      );
    }

    _updateCommentInList(postId, commentId, updater);
    notifyListeners();

    final success = await _repository.likeComment(commentId);
    if (!success) {
      _updateCommentInList(postId, commentId, (_) => comment);
      notifyListeners();
      AppSnackbar.error('Failed to like comment');
    }
  }

  Future<void> dislikeComment({
    required String postId,
    required String commentId,
  }) async {
    final comment = _findComment(postId, commentId);
    if (comment == null) return;

    final isCurrentlyLiked = comment.isLikedByMe;
    final isCurrentlyDisliked = comment.isDislikedByMe;

    // Optimistic update
    CommentModel updater(CommentModel c) {
      int newLikes = c.likesCount;
      int newDislikes = c.dislikesCount;

      if (isCurrentlyDisliked) {
        newDislikes = (newDislikes - 1).clamp(0, newDislikes);
      } else {
        newDislikes++;
        if (isCurrentlyLiked) {
          newLikes = (newLikes - 1).clamp(0, newLikes);
        }
      }

      final newReactions = Map<String, dynamic>.from(c.reactionsCountRaw ?? {});
      newReactions['like'] = newLikes;
      newReactions['dislike'] = newDislikes;

      return c.copyWith(
        reactionsCountRaw: newReactions,
        isDislikedByMe: !isCurrentlyDisliked,
        isLikedByMe: isCurrentlyDisliked ? c.isLikedByMe : false,
      );
    }

    _updateCommentInList(postId, commentId, updater);
    notifyListeners();

    final success = await _repository.dislikeComment(commentId);
    if (!success) {
      _updateCommentInList(postId, commentId, (_) => comment);
      notifyListeners();
      AppSnackbar.error('Failed to dislike comment');
    }
  }

  // ============================================================
  // UTILITY METHODS (RECURSIVE TREE)
  // ============================================================
  CommentModel? _findInTree(CommentModel comment, String commentId) {
    if (comment.id == commentId) return comment;
    for (final reply in comment.replies) {
      final found = _findInTree(reply, commentId);
      if (found != null) return found;
    }
    return null;
  }

  CommentModel? _findComment(String postId, String commentId) {
    // 1. Try provided postId first
    if (postId.isNotEmpty) {
      final list = _commentsLists[postId];
      if (list != null) {
        for (final comment in list.comments) {
          final found = _findInTree(comment, commentId);
          if (found != null) return found;
        }
        if (list.pinnedComment != null) {
          final found = _findInTree(list.pinnedComment!, commentId);
          if (found != null) return found;
        }
      }
    }

    // 2. Fallback: Search across all cached comment lists
    for (final list in _commentsLists.values) {
      for (final comment in list.comments) {
        final found = _findInTree(comment, commentId);
        if (found != null) return found;
      }
      if (list.pinnedComment != null) {
        final found = _findInTree(list.pinnedComment!, commentId);
        if (found != null) return found;
      }
    }

    return null;
  }

  CommentModel _updateInTree(
    CommentModel comment,
    String commentId,
    CommentModel Function(CommentModel) update,
  ) {
    if (comment.id == commentId) {
      return update(comment);
    }
    if (comment.replies.isEmpty) return comment;

    bool hasChanged = false;
    final updatedReplies = comment.replies.map((r) {
      final updated = _updateInTree(r, commentId, update);
      if (updated != r) hasChanged = true;
      return updated;
    }).toList();

    return hasChanged ? comment.copyWith(replies: updatedReplies) : comment;
  }

  void _updateCommentInList(
    String postId,
    String commentId,
    CommentModel Function(CommentModel) update,
  ) {
    // Update the targeted list first if known
    bool foundInTarget = false;
    final currentList = _commentsLists[postId];
    if (currentList != null) {
      final updatedComments = currentList.comments.map((c) {
        return _updateInTree(c, commentId, update);
      }).toList();

      CommentModel? updatedPinned = currentList.pinnedComment;
      if (updatedPinned != null) {
        updatedPinned = _updateInTree(updatedPinned, commentId, update);
      }

      _commentsLists[postId] = currentList.copyWith(
        comments: updatedComments,
        pinnedComment: updatedPinned,
      );
      foundInTarget = true;
    }

    // Also update any other lists in case postId differed
    for (final entry in _commentsLists.entries) {
      if (foundInTarget && entry.key == postId) continue;
      final list = entry.value;
      final updatedComments = list.comments.map((c) {
        return _updateInTree(c, commentId, update);
      }).toList();

      CommentModel? updatedPinned = list.pinnedComment;
      if (updatedPinned != null) {
        updatedPinned = _updateInTree(updatedPinned, commentId, update);
      }

      _commentsLists[entry.key] = list.copyWith(
        comments: updatedComments,
        pinnedComment: updatedPinned,
      );
    }
  }

  List<String> _extractUsernames(String content) {
    final regex = RegExp(r'@(\w+)');
    return regex.allMatches(content).map((m) => m.group(1)!).toList();
  }

  // ============================================================
  // CLEANUP
  // ============================================================
  void clearCommentsForPost(String postId) {
    _commentsLists.remove(postId);
    _inputStates.remove(postId);
    _expandedComments.removeWhere(
      (key, _) => _findComment(postId, key) != null,
    );
    _repliesLoading.removeWhere((key, _) => _findComment(postId, key) != null);

    if (_activePostId == postId) {
      _activePostId = null;
    }

    notifyListeners();
  }

  void clearCache() {
    _commentsLists.clear();
    _repliesLoading.clear();
    _expandedComments.clear();
    _inputStates.clear();
    _activePostId = null;
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    clearCache();
    super.dispose();
  }
}
