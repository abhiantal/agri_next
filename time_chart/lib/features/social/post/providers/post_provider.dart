import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/features/chats/repositories/chat_message_repository.dart';
import '../../../../../widgets/logger.dart';
import 'package:flutter/foundation.dart';
import '../models/post_model.dart';
import '../repositories/post_repository.dart';
import '../../../../../widgets/app_snackbar.dart';

class PostProvider extends ChangeNotifier {
  final PostRepository _repository;
  final SupabaseClient? _injectedSupabase;
  SupabaseClient get _supabase => _injectedSupabase ?? Supabase.instance.client;
  bool _isDisposed = false;

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  PostProvider({PostRepository? repository, SupabaseClient? supabase})
    : _repository = repository ?? PostRepository(),
      _injectedSupabase = supabase;

  List<FeedPost> _feedPosts = [];
  List<FeedPost> get feedPosts => _feedPosts;

  List<ExplorePost> _explorePosts = [];
  List<ExplorePost> get explorePosts => _explorePosts;

  // Cache user posts by userId to prevent data leakage between profile views
  final Map<String, List<PostModel>> _userPostsMap = {};
  List<PostModel> get userPosts => _userPostsMap.values
      .expand((element) => element)
      .toList(); // Overall fallback

  // Track posts reposted by the currently authenticated user
  final Set<String> _myRepostedPostIds = <String>{};
  bool hasUserReposted(String postId) => _myRepostedPostIds.contains(postId);

  /// Returns the number of subscription-quota posts created today by the current user.
  /// NOTE: BGDW posts (day_task, weekly_task, long_goal, bucket_model, diary_entry)
  /// and 24-hour stories are completely exempt from post quotas and are NOT counted.
  int getMyPostsCreatedTodayCount(String userId) {
    if (userId.isEmpty) return 0;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final userList = _userPostsMap[userId] ?? [];
    return userList.where((p) {
      if (!p.isCountedInDailyQuota) return false;
      final pub = p.publishedAt.toLocal();
      return pub.isAfter(todayStart);
    }).length;
  }

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _error;
  String? get error => _error;
  bool _isLoadingFeed = false;
  bool get isLoadingFeed => _isLoadingFeed;

  bool _isLoadingExplore = false;
  bool get isLoadingExplore => _isLoadingExplore;

  bool _isLoadingUser = false;
  bool get isLoadingUser => _isLoadingUser;

  bool _hasMoreFeed = true;
  bool get hasMoreFeed => _hasMoreFeed;

  bool _hasMoreExplore = true;
  bool get hasMoreExplore => _hasMoreExplore;

  final Map<String, PostModel> _postCache = {};

  // ============================================================
  // CREATE / SHARE
  // ============================================================
  Future<PostModel?> createPost({
    required String userId,
    String? postId,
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
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final post = await _repository.createPost(
        userId: userId,
        id: postId,
        postType: postType,
        caption: caption,
        media: media,
        visibility: visibility,
        articleData: articleData,
        pollData: pollData,
        durationSeconds: durationSeconds,
        thumbnailUrl: thumbnailUrl,
        adData: adData,
        includeCalendar: includeCalendar,
        isPinned: isPinned,
        sourceType: sourceType,
        sourceId: sourceId,
        repostedByUsername: repostedByUsername,
      );

      if (post != null) {
        _postCache[post.id] = post;
        // Add to user posts map
        if (!_userPostsMap.containsKey(userId)) {
          _userPostsMap[userId] = [];
        }
        _userPostsMap[userId]!.insert(0, post);

        // Add to feed if it's not a 24h story
        if (post.postType != PostType.story && !post.isStory) {
          _feedPosts.insert(0, FeedPost(post: post));
        }
      }
      return post;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<PostModel?> createPostFromSource({
    required String postType,
    required String sourceId,
    String? caption,
    String visibility = 'public',
    bool includeCalendar = false,
    bool includeGallery = false,
    List<PostMedia> media = const [],
    bool isPinned = false,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final post = await _repository.createPostFromSource(
        postType: postType,
        sourceId: sourceId,
        caption: caption,
        visibility: visibility,
        includeCalendar: includeCalendar,
        includeGallery: includeGallery,
        media: media,
        isPinned: isPinned,
      );

      if (post != null) {
        _postCache[post.id] = post;
        if (!_userPostsMap.containsKey(post.userId)) {
          _userPostsMap[post.userId] = [];
        }
        _userPostsMap[post.userId]!.insert(0, post);
        _feedPosts.insert(0, FeedPost(post: post));
      }
      return post;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // FEED LOADING
  // ============================================================
  Future<void> loadHomeFeed({bool refresh = false}) async {
    if (_isLoadingFeed) return;
    _isLoadingFeed = true;
    _error = null;
    if (refresh) {
      _hasMoreFeed = true;
      notifyListeners();
    }

    try {
      final posts = await _repository.getHomeFeed(
        limit: 20,
        offset: refresh ? 0 : _feedPosts.length,
      );

      if (refresh) {
        _feedPosts = posts;
      } else {
        _feedPosts.addAll(posts);
      }

      _hasMoreFeed = posts.length == 20;

      for (var fp in posts) {
        _postCache[fp.post.id] = fp.post;
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoadingFeed = false;
      notifyListeners();
    }
  }

  Future<void> loadExploreFeed({bool refresh = false}) async {
    if (_isLoadingExplore) return;
    _isLoadingExplore = true;
    _error = null;
    if (refresh) {
      _hasMoreExplore = true;
      notifyListeners();
    }

    try {
      final posts = await _repository.getExploreFeed(
        limit: 20,
        offset: refresh ? 0 : _explorePosts.length,
      );

      if (refresh) {
        _explorePosts = posts;
      } else {
        _explorePosts.addAll(posts);
      }

      _hasMoreExplore = posts.length == 20;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoadingExplore = false;
      notifyListeners();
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
    final cached = _postCache[postId];
    final effectivePostType =
        postType ??
        (media != null && media.isNotEmpty
            ? (media.any((m) => m.isVideo)
                  ? PostType.video
                  : (media.any((m) => m.type == 'audio')
                        ? PostType.audio
                        : PostType.image))
            : cached?.postType);

    final updated = cached?.copyWith(
      caption: caption,
      visibility: visibility,
      media: media != null ? PostMediaList(items: media) : null,
      postType: effectivePostType,
      pollData: pollData,
      articleData: articleData,
      adData: adData,
      includeCalendar: includeCalendar ?? cached.includeCalendar,
      includeGallery: includeGallery ?? cached.includeGallery,
      isPinned: isPinned ?? cached.isPinned,
    );

    // Save previous state for rollback
    final previousFeedPosts = List<FeedPost>.from(_feedPosts);

    // 1. Optimistic Update if cached
    if (updated != null) {
      _postCache[postId] = updated;
      final feedIdx = _feedPosts.indexWhere((fp) => fp.post.id == postId);
      if (feedIdx != -1) {
        _feedPosts[feedIdx] = _feedPosts[feedIdx].copyWith(post: updated);
      }
      notifyListeners();
    }

    try {
      // 2. Remote execution
      final success = await _repository.updatePost(
        postId: postId,
        caption: caption,
        visibility: visibility,
        media: media,
        postType: effectivePostType,
        pollData: pollData,
        articleData: articleData,
        adData: adData,
        includeCalendar: includeCalendar ?? cached?.includeCalendar,
        includeGallery: includeGallery ?? cached?.includeGallery,
        isPinned: isPinned,
      );
      if (!success) throw Exception('Update failed on server');
    } catch (e) {
      // 3. Rollback
      if (cached != null) {
        _postCache[postId] = cached;
        _feedPosts = previousFeedPosts;
        _error = 'Failed to update post.';
        notifyListeners();
      }
      return false;
    }

    return true;
  }

  Future<bool> togglePinPost({
    required String postId,
    required bool isPinned,
  }) async {
    final cached = _postCache[postId];
    final updated = cached?.copyWith(isPinned: isPinned);
    final previousFeedPosts = List<FeedPost>.from(_feedPosts);

    if (updated != null) {
      _postCache[postId] = updated;
      final feedIdx = _feedPosts.indexWhere((fp) => fp.post.id == postId);
      if (feedIdx != -1) {
        _feedPosts[feedIdx] = _feedPosts[feedIdx].copyWith(post: updated);
      }
      notifyListeners();
    }

    try {
      final success = await _repository.togglePinPost(postId, isPinned);
      if (!success) throw Exception('Toggle pin failed');
      await loadHomeFeed(refresh: true);
      return true;
    } catch (e) {
      if (cached != null) {
        _postCache[postId] = cached;
        _feedPosts = previousFeedPosts;
        _error = 'Failed to toggle pin post: $e';
        notifyListeners();
      }
      return false;
    }
  }

  Future<bool> deletePost(String postId) async {
    final cached = _postCache[postId];
    if (cached == null) return false;

    // Save previous states
    final previousFeedPosts = List<FeedPost>.from(_feedPosts);
    final previousExplorePosts = List<ExplorePost>.from(_explorePosts);
    final previousUserPosts = {
      for (var k in _userPostsMap.keys)
        k: List<PostModel>.from(_userPostsMap[k]!),
    };

    // 1. Optimistic update
    _feedPosts.removeWhere((fp) => fp.post.id == postId);
    _explorePosts.removeWhere((ep) => ep.post.id == postId);
    _postCache.remove(postId);
    for (var list in _userPostsMap.values) {
      list.removeWhere((p) => p.id == postId);
    }
    notifyListeners();

    try {
      // 2. Remote execution
      final success = await _repository.deletePost(postId);
      if (!success) throw Exception('Failed to delete on server');
    } catch (e) {
      // 3. Rollback
      _postCache[postId] = cached;
      _feedPosts = previousFeedPosts;
      _explorePosts = previousExplorePosts;
      for (var k in previousUserPosts.keys) {
        _userPostsMap[k] = previousUserPosts[k]!;
      }
      _error = 'Failed to delete post.';
      notifyListeners();
      return false;
    }

    return true;
  }

  Future<bool> votePoll({
    required String postId,
    required String optionId,
  }) async {
    final ok = await _repository.votePoll(postId: postId, optionId: optionId);
    if (!ok) return false;
    // Refresh post in cache
    final updated = await _repository.getPostById(postId);
    if (updated != null) {
      _postCache[postId] = updated;
      final idx = _feedPosts.indexWhere((fp) => fp.post.id == postId);
      if (idx != -1) {
        _feedPosts[idx] = _feedPosts[idx].copyWith(post: updated);
      }
      notifyListeners();
    }
    return true;
  }

  PostModel? getCachedPost(String postId) => _postCache[postId];

  PostModel? getPostById(String postId) {
    if (_postCache.containsKey(postId)) {
      return _postCache[postId];
    }
    for (final fp in _feedPosts) {
      if (fp.post.id == postId) return fp.post;
    }
    for (final ep in _explorePosts) {
      if (ep.post.id == postId) return ep.post;
    }
    for (final list in _userPostsMap.values) {
      for (final p in list) {
        if (p.id == postId) return p;
      }
    }
    return null;
  }

  Future<PostModel?> fetchPostById(String postId) async {
    final cached = getPostById(postId);
    if (cached != null) return cached;
    final post = await _repository.getPostById(postId);
    if (post != null) {
      _postCache[postId] = post;
      notifyListeners();
    }
    return post;
  }

  Future<void> loadUserPosts(String userId) async {
    if (_isLoadingUser) return;
    _isLoadingUser = true;
    notifyListeners();

    try {
      final posts = await _repository.getUserPosts(userId);
      _userPostsMap[userId] = posts;
      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      for (final p in posts) {
        _postCache[p.id] = p;
        if (currentUserId != null &&
            (p.hasReposted ||
                p.repostedByUserId == currentUserId ||
                (userId == currentUserId && p.isRepost))) {
          _myRepostedPostIds.add(p.id);
        }
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoadingUser = false;
      notifyListeners();
    }
  }

  List<PostModel> getUserPosts(String userId) => _userPostsMap[userId] ?? [];
  bool isLoadingUserPosts(String userId) => _isLoadingUser;

  Future<int> getPostCount(String userId) => _repository.getPostCount(userId);
  Stream<int> watchPostCount(String userId) =>
      _repository.watchPostCount(userId);

  Future<bool> reportPost({
    required String postId,
    required String reason,
    String? reportedUserId,
  }) async {
    try {
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null || currentUserId.isEmpty) {
        AppSnackbar.error('Please sign in to report a post');
        return false;
      }

      String? targetUserId = reportedUserId ?? _postCache[postId]?.userId;
      if (targetUserId == null || targetUserId.isEmpty) {
        final post = await _repository.getPostById(postId);
        targetUserId = post?.userId;
      }
      if (targetUserId == null || targetUserId.isEmpty) {
        AppSnackbar.error('Could not identify post author to submit report');
        return false;
      }

      await _supabase.from('community_reports').insert({
        'id': const Uuid().v4(),
        'type': 'post',
        'content': postId,
        'reporter_id': currentUserId,
        'reported_id': targetUserId,
        'reported_content': postId,
        'reason': reason,
        'status': 'pending',
        'timestamp': DateTime.now().toIso8601String(),
      });
      AppSnackbar.success(
        'Post reported',
        description:
            'Thank you for reporting. Our moderation team will review it.',
      );
      return true;
    } catch (e) {
      logW('Post report failed: $e');
      AppSnackbar.error('Failed to submit report. Please try again.');
      return false;
    }
  }

  Future<void> removePostBySourceId(String sourceId) async {
    final post = await _repository.getPostBySource(
      postType: 'any',
      sourceId: sourceId,
    );
    if (post != null) {
      await deletePost(post.id);
    }
  }

  // ============================================================
  // SHARE POST
  // ============================================================

  /// Shares a post with multiple chats
  Future<int> sharePostViaChat({
    required PostModel post,
    required List<String> chatIds,
    String? messageText,
  }) async {
    int successCount = 0;
    final messageRepo = ChatMessageRepository();
    final currentUid = Supabase.instance.client.auth.currentUser?.id;
    if (currentUid != null) {
      messageRepo.setCurrentUserId(currentUid);
    }

    final postSnapshot = post.toShareSnapshot();

    for (final chatId in chatIds) {
      try {
        final messageId = await messageRepo.sendSharedContent(
          chatId: chatId,
          type: 'post',
          contentId: post.id,
          textContent: messageText,
          snapshot: postSnapshot,
        );
        if (messageId.isNotEmpty) {
          successCount++;
        }
      } catch (e) {
        logE('Error sharing post ${post.id} to chat $chatId', error: e);
      }
    }

    return successCount;
  }

  // ============================================================
  // LIVE INTERACTION SYNCHRONIZATION
  // ============================================================

  /// Synchronize reaction updates into all cached and active post lists
  void syncPostReaction({
    required String postId,
    required String? userReaction,
    required Map<String, dynamic> reactionsCount,
  }) {
    final totalCount =
        (reactionsCount['total'] as num?)?.toInt() ??
        (reactionsCount['like'] as num?)?.toInt() ??
        0;
    _updatePostInLists(
      postId,
      (p) => p.copyWith(
        userReaction: userReaction,
        hasReacted: userReaction != null,
        likesCount: totalCount,
        reactionsCountRaw: reactionsCount,
      ),
    );
  }

  /// Synchronize save updates into all cached and active post lists
  void syncPostSave({required String postId, required bool hasSaved}) {
    _updatePostInLists(postId, (p) {
      final delta = hasSaved ? (p.hasSaved ? 0 : 1) : (p.hasSaved ? -1 : 0);
      final newSavesCount = (p.savesCount + delta).clamp(0, 9999999);
      return p.copyWith(hasSaved: hasSaved, savesCount: newSavesCount);
    });
  }

  /// Synchronize comment count updates into all cached and active post lists
  void syncPostCommentCount({
    required String postId,
    required int commentsCount,
  }) {
    _updatePostInLists(
      postId,
      (p) => p.copyWith(commentsCount: commentsCount.clamp(0, 9999999)),
    );
  }

  /// Optimistically increments post share count and persists in background
  void incrementPostShare({required String postId}) {
    _updatePostInLists(
      postId,
      (p) => p.copyWith(sharesCount: p.sharesCount + 1),
    );
    _repository.incrementSharesCount(postId);
  }

  /// Synchronize share count updates into all cached and active post lists
  void syncPostShareCount({required String postId, required int sharesCount}) {
    _updatePostInLists(
      postId,
      (p) => p.copyWith(sharesCount: sharesCount.clamp(0, 9999999)),
    );
  }

  // ============================================================
  // REPOST ENGINE (Twitter / X & Threads replacement)
  // ============================================================
  Future<bool> toggleRepost(String postId, {String? quote}) async {
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    if (currentUserId == null) return false;

    final cached = getPostById(postId);
    final previousHasReposted = cached?.hasReposted ?? false;
    final previousCount = cached?.repostsCount ?? 0;
    final previousQuote = cached?.repostQuote;

    final bool newHasReposted = (quote != null && quote.isNotEmpty)
        ? true
        : !previousHasReposted;
    final int newCount = newHasReposted
        ? (previousHasReposted ? previousCount : previousCount + 1)
        : (previousCount > 0 ? previousCount - 1 : 0);

    if (newHasReposted) {
      _myRepostedPostIds.add(postId);
    } else {
      _myRepostedPostIds.remove(postId);
    }

    // Optimistic update
    _updatePostInLists(
      postId,
      (p) => p.copyWith(
        hasReposted: newHasReposted,
        repostsCount: newCount,
        repostQuote: quote ?? (newHasReposted ? p.repostQuote : null),
      ),
    );

    try {
      final result = await _repository.toggleRepost(
        postId: postId,
        userId: currentUserId,
        quote: quote,
      );
      final confirmedHasReposted =
          result['hasReposted'] as bool? ?? newHasReposted;
      if (confirmedHasReposted != newHasReposted) {
        _updatePostInLists(
          postId,
          (p) => p.copyWith(hasReposted: confirmedHasReposted),
        );
      }
      return confirmedHasReposted;
    } catch (e) {
      logE('Failed to toggle repost: $e');
      // Rollback
      if (previousHasReposted) {
        _myRepostedPostIds.add(postId);
      } else {
        _myRepostedPostIds.remove(postId);
      }
      _updatePostInLists(
        postId,
        (p) => p.copyWith(
          hasReposted: previousHasReposted,
          repostsCount: previousCount,
          repostQuote: previousQuote,
        ),
      );
      return previousHasReposted;
    }
  }

  /// Synchronize repost updates into all cached and active post lists
  void syncPostRepost({
    required String postId,
    required bool hasReposted,
    required int repostsCount,
    String? repostQuote,
  }) {
    if (hasReposted) {
      _myRepostedPostIds.add(postId);
    } else {
      _myRepostedPostIds.remove(postId);
    }
    _updatePostInLists(
      postId,
      (p) => p.copyWith(
        hasReposted: hasReposted,
        repostsCount: repostsCount,
        repostQuote: repostQuote,
      ),
    );
  }

  void _updatePostInLists(
    String postId,
    PostModel Function(PostModel) updater,
  ) {
    bool changed = false;
    final cached = _postCache[postId];
    if (cached != null) {
      _postCache[postId] = updater(cached);
      changed = true;
    }

    final feedIdx = _feedPosts.indexWhere((fp) => fp.post.id == postId);
    if (feedIdx != -1) {
      _feedPosts[feedIdx] = _feedPosts[feedIdx].copyWith(
        post: updater(_feedPosts[feedIdx].post),
      );
      changed = true;
    }

    final exploreIdx = _explorePosts.indexWhere((ep) => ep.post.id == postId);
    if (exploreIdx != -1) {
      _explorePosts[exploreIdx] = ExplorePost(
        post: updater(_explorePosts[exploreIdx].post),
      );
      changed = true;
    }

    for (var list in _userPostsMap.values) {
      final userIdx = list.indexWhere((p) => p.id == postId);
      if (userIdx != -1) {
        list[userIdx] = updater(list[userIdx]);
        changed = true;
      }
    }

    if (changed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _postCache.clear();
    _feedPosts.clear();
    _explorePosts.clear();
    _userPostsMap.clear();
    super.dispose();
  }
}
