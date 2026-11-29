// FILE: lib/features/personal/diary_model/providers/diary_provider.dart

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';

import '../models/diary_entry_model.dart';
import '../repositories/diary_repository.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';

class DiaryProvider extends ChangeNotifier {
  final DiaryRepository _repository;
  final PostRepository? _postRepositoryOverride;
  final ChatRepository? _chatRepositoryOverride;
  StreamSubscription<List<DiaryEntryModel>>? _streamSubscription;
  bool _isDisposed = false;

  DiaryProvider({
    DiaryRepository? repository,
    PostRepository? postRepository,
    ChatRepository? chatRepository,
  }) : _repository = repository ?? DiaryRepository(),
       _postRepositoryOverride = postRepository,
       _chatRepositoryOverride = chatRepository;

  PostRepository get _postRepository =>
      _postRepositoryOverride ?? PostRepository();

  ChatRepository get _chatRepository =>
      _chatRepositoryOverride ?? ChatRepository();

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  List<DiaryEntryModel> _entries = [];
  DiaryEntryModel? _currentEntry;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _error;
  String? _userId;
  int _currentPage = 0;
  final int _pageSize = 20;

  // === SECTION ===
  // GETTERS
  // === SECTION ===

  List<DiaryEntryModel> get entries => _entries;
  DiaryEntryModel? get currentEntry => _currentEntry;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  String? get error => _error;
  String? get userId => _userId;
  int get totalEntriesCount => _entries.length;

  List<DiaryEntryModel> get favoriteEntries =>
      _entries.where((e) => e.isFavorite).toList();

  List<DiaryEntryModel> get pinnedEntries =>
      _entries.where((e) => e.isPinned).toList();

  List<DiaryEntryModel> get publicEntries =>
      _entries.where((e) => !e.isPrivate).toList();

  DiaryEntryModel? get todayEntry {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final entry in _entries) {
      final local = entry.entryDate.toLocal();
      final entryDay = DateTime(local.year, local.month, local.day);
      if (entryDay == today) return entry;
    }
    return null;
  }

  DiaryEntryModel? get yesterdayEntry {
    final now = DateTime.now();
    final yesterday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(const Duration(days: 1));
    for (final entry in _entries) {
      final local = entry.entryDate.toLocal();
      final entryDay = DateTime(local.year, local.month, local.day);
      if (entryDay == yesterday) return entry;
    }
    return null;
  }

  int get totalEntries => _entries.length;

  int get totalWordCount =>
      _entries.fold(0, (sum, entry) => sum + entry.wordCount);

  int get totalAttachments => _entries.fold<int>(
    0,
    (sum, entry) => sum + (entry.attachments?.length ?? 0),
  );

  double get averageRating {
    final validRatings = _entries
        .where((e) => e.mood != null)
        .map((e) => e.mood!.rating.toDouble())
        .toList();
    if (validRatings.isEmpty) return 0.0;
    return validRatings.reduce((a, b) => a + b) / validRatings.length;
  }

  double get averageSentiment {
    final validScores = _entries
        .where((e) => e.metadata?.sentimentScore != null)
        .map((e) => e.metadata!.sentimentScore!)
        .toList();
    if (validScores.isEmpty) return 0.0;
    return validScores.reduce((a, b) => a + b) / validScores.length;
  }

  double get consistencyScore {
    if (_entries.isEmpty) return 100.0;
    return _entries.first.metadata?.consistencyScore ?? 100.0;
  }

  int get currentStreak {
    if (_entries.isEmpty) return 0;
    return _repository.calculateStreak(_entries);
  }

  int get totalPointsEarned {
    return _entries.fold<int>(
      0,
      (sum, entry) => sum + (entry.metadata?.pointsEarned ?? 0),
    );
  }

  String get streakStatus {
    final streak = currentStreak;
    if (streak == 0) return 'No streak yet';
    if (streak == 1) return '1 day streak 🔥';
    if (streak >= 7) return '$streak days streak 🔥🔥';
    if (streak >= 3) return '$streak days streak 🔥';
    return '$streak days streak';
  }

  Map<String, int> get moodDistribution {
    final Map<String, int> distribution = {};
    for (final entry in _entries) {
      if (entry.mood?.label != null) {
        distribution[entry.mood!.label!] =
            (distribution[entry.mood!.label!] ?? 0) + 1;
      }
    }
    return distribution;
  }

  // === SECTION ===
  // INITIALIZATION & REAL-TIME SYNC
  // === SECTION ===

  Future<void> initialize(String activeUserId) async {
    if (activeUserId.trim().isEmpty) return;
    if (_userId == activeUserId && _streamSubscription != null) return;
    _userId = activeUserId;
    _entries = [];
    _currentEntry = null;
    _isLoading = true;
    _currentPage = 0;
    _error = null;
    notifyListeners();

    try {
      logI('👤 Initializing DiaryProvider for user: $activeUserId');
      final prevSub = _streamSubscription;
      _streamSubscription = _repository
          .watchUserEntries(activeUserId, limit: 50)
          .listen(
            (updatedEntries) {
              _entries = List<DiaryEntryModel>.from(updatedEntries);
              if (_currentEntry != null) {
                final match = _entries.firstWhere(
                  (e) => e.id == _currentEntry!.id,
                  orElse: () => _currentEntry!,
                );
                _currentEntry = match;
              }
              _isLoading = false;
              _error = null;
              logI('✅ Diary entries synced: ${_entries.length} entries');
              notifyListeners();
            },
            onError: (err) {
              logE('❌ Error in diary stream: $err');
              _error = err.toString();
              _isLoading = false;
              notifyListeners();
            },
          );
      unawaited(prevSub?.cancel());
    } catch (e, stackTrace) {
      logE(
        '❌ Failed to initialize DiaryProvider',
        error: e,
        stackTrace: stackTrace,
      );
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
    }
  }

  // === SECTION ===
  // 📄 PAGINATION
  // === SECTION ===

  Future<void> loadMoreEntries() async {
    if (_isLoadingMore || _userId == null) return;

    _isLoadingMore = true;
    notifyListeners();

    try {
      _currentPage++;
      final newEntries = await _repository.getAllEntries(
        userId: _userId!,
        limit: _pageSize,
        offset: _currentPage * _pageSize,
      );

      if (newEntries.isNotEmpty) {
        _entries.addAll(newEntries);
        logI('📄 Loaded ${newEntries.length} more entries');
      } else {
        _currentPage--; // Reset if no new entries
      }

      _isLoadingMore = false;
      notifyListeners();
    } catch (e, stackTrace) {
      logE('❌ Error loading more entries', error: e, stackTrace: stackTrace);
      _currentPage--;
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  // === SECTION ===
  // MUTATION OPERATIONS
  // === SECTION ===

  Future<DiaryEntryModel?> createEntry({
    required DateTime entryDate,
    String? id,
    String? title,
    DiaryContent? content,
    DiaryMood? mood,
    List<DiaryQnA>? shotQna,
    List<DiaryAttachment>? attachments,
    DiaryLinkedItems? linkedItems,
    DiaryMetadata? metadata,
    DiaryInsights? insights,
    DiarySettings? settings,
  }) async {
    final uid = _userId;
    if (uid == null) {
      AppSnackbar.error("Active user session is required");
      return null;
    }

    final tempId = id ?? const Uuid().v4();
    final tempEntry = DiaryEntryModel(
      id: tempId,
      userId: uid,
      entryDate: entryDate,
      title: title,
      content: content,
      mood: mood,
      shotQna: shotQna,
      attachments: attachments,
      linkedItems: linkedItems,
      metadata: metadata,
      insights: insights,
      settings: settings,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    try {
      // Optimistic update
      _entries.insert(0, tempEntry);
      notifyListeners();

      logI('📝 Creating diary entry...');

      final entry = await _repository.createEntry(
        userId: uid,
        entryDate: entryDate,
        id: tempId,
        title: title,
        content: content,
        mood: mood,
        shotQna: shotQna,
        attachments: attachments,
        linkedItems: linkedItems,
        metadata: metadata,
        insights: insights,
        settings: settings,
      );

      if (entry != null) {
        final idx = _entries.indexOf(tempEntry);
        if (idx != -1) {
          _entries[idx] = entry;
        } else {
          _entries.insert(0, entry);
        }
        AppSnackbar.success('Diary entry created successfully');
        logI('✅ Diary entry created: ${entry.id}');
      } else {
        _entries.remove(tempEntry);
        if ((_repository.lastErrorMessage ?? '').isNotEmpty) {
          _error = _repository.lastErrorMessage;
          AppSnackbar.error(_repository.lastErrorMessage!);
        }
      }

      notifyListeners();
      return entry;
    } catch (e, stackTrace) {
      logE('❌ Error creating entry', error: e, stackTrace: stackTrace);
      _entries.remove(tempEntry);
      _error = e.toString();
      AppSnackbar.error('Failed to create diary entry');
      notifyListeners();
      return null;
    }
  }

  Future<bool> updateEntry({
    required String entryId,
    String? title,
    DiaryContent? content,
    DiaryMood? mood,
    List<DiaryQnA>? shotQna,
    List<DiaryAttachment>? attachments,
    DiaryLinkedItems? linkedItems,
    DiaryMetadata? metadata,
    DiaryInsights? insights,
    DiarySettings? settings,
  }) async {
    final existingIndex = _entries.indexWhere((e) => e.id == entryId);
    final existing = existingIndex != -1 ? _entries[existingIndex] : null;

    try {
      logI('📝 Updating diary entry: $entryId');

      if (existing != null) {
        if (existing.isLocked) {
          AppSnackbar.error("Entry day has ended. No further edits allowed.");
          return false;
        }

        // Optimistic UI
        final tempEntry = DiaryEntryModel(
          id: existing.id,
          userId: existing.userId,
          entryDate: existing.entryDate,
          title: title ?? existing.title,
          content: content ?? existing.content,
          mood: mood ?? existing.mood,
          shotQna: shotQna ?? existing.shotQna,
          attachments: attachments ?? existing.attachments,
          linkedItems: linkedItems ?? existing.linkedItems,
          metadata: metadata ?? existing.metadata,
          insights: insights ?? existing.insights,
          settings: settings ?? existing.settings,
          socialInfo: existing.socialInfo,
          shareInfo: existing.shareInfo,
          createdAt: existing.createdAt,
          updatedAt: DateTime.now(),
        );
        _entries[existingIndex] = tempEntry;
        if (_currentEntry?.id == entryId) _currentEntry = tempEntry;
        notifyListeners();
      }

      final updated = await _repository.updateEntry(
        entryId: entryId,
        title: title,
        content: content,
        mood: mood,
        shotQna: shotQna,
        attachments: attachments,
        linkedItems: linkedItems,
        metadata: metadata,
        insights: insights,
        settings: settings,
      );

      if (updated != null) {
        AppSnackbar.success('Diary entry updated successfully');
        logI('✅ Diary entry updated: $entryId');

        // Update current entry if it's the one being edited
        if (existingIndex != -1) _entries[existingIndex] = updated;
        if (_currentEntry?.id == entryId) {
          _currentEntry = updated;
        }
      } else if (existing != null) {
        // Rollback
        if (existingIndex != -1 && existingIndex < _entries.length) {
          _entries[existingIndex] = existing;
        }
        if (_currentEntry?.id == entryId) _currentEntry = existing;
      }

      notifyListeners();
      return updated != null;
    } catch (e, stackTrace) {
      logE('❌ Error updating entry', error: e, stackTrace: stackTrace);
      if (existing != null) {
        if (existingIndex != -1 && existingIndex < _entries.length) {
          _entries[existingIndex] = existing;
        }
        if (_currentEntry?.id == entryId) _currentEntry = existing;
      }
      _error = e.toString();
      AppSnackbar.error('Failed to update diary entry');
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteEntry(String entryId) async {
    final existingIndex = _entries.indexWhere((e) => e.id == entryId);
    final existing = existingIndex != -1 ? _entries[existingIndex] : null;

    // Instant optimistic UI removal (0ms latency)
    if (existingIndex != -1) {
      _entries.removeAt(existingIndex);
    }
    if (_currentEntry?.id == entryId) {
      _currentEntry = null;
    }
    _error = null;
    notifyListeners();

    try {
      logI('🗑️ Deleting diary entry: $entryId');

      final success = await _repository.deleteEntry(entryId);
      if (success) {
        AppSnackbar.success('Diary entry deleted successfully');
        logI('✅ Diary entry deleted: $entryId');
        return true;
      }

      // Rollback on genuine failure
      if (existing != null) {
        _entries.insert(existingIndex.clamp(0, _entries.length), existing);
        notifyListeners();
      }
      return false;
    } catch (e, stackTrace) {
      logE('❌ Error deleting entry', error: e, stackTrace: stackTrace);
      if (existing != null) {
        _entries.insert(existingIndex.clamp(0, _entries.length), existing);
        notifyListeners();
      }
      _error = e.toString();
      AppSnackbar.error('Failed to delete diary entry');
      return false;
    }
  }

  Future<bool> toggleFavorite(String entryId) async {
    try {
      final entry = _entries.firstWhere(
        (e) => e.id == entryId,
        orElse: () => throw Exception("Entry not found"),
      );
      final newStatus = !entry.isFavorite;

      logI('⭐ Toggling favorite for entry: $entryId to $newStatus');

      final success = await _repository.toggleFavorite(entryId, newStatus);
      if (success) {
        AppSnackbar.success(
          newStatus ? 'Added to favorites' : 'Removed from favorites',
        );
      }
      return success;
    } catch (e, stackTrace) {
      logE('❌ Error toggling favorite', error: e, stackTrace: stackTrace);
      AppSnackbar.error('Failed to toggle favorite');
      return false;
    }
  }

  Future<bool> togglePinned(String entryId) async {
    try {
      final entry = _entries.firstWhere(
        (e) => e.id == entryId,
        orElse: () => throw Exception("Entry not found"),
      );
      final newStatus = !entry.isPinned;

      logI('📌 Toggling pinned for entry: $entryId to $newStatus');

      final success = await _repository.togglePinned(entryId, newStatus);
      if (success) {
        AppSnackbar.success(newStatus ? 'Pinned entry' : 'Unpinned entry');
      }
      return success;
    } catch (e, stackTrace) {
      logE('❌ Error toggling pinned', error: e, stackTrace: stackTrace);
      AppSnackbar.error('Failed to toggle pinned');
      return false;
    }
  }

  Future<bool> togglePrivate(String entryId) async {
    try {
      final entry = _entries.firstWhere(
        (e) => e.id == entryId,
        orElse: () => throw Exception("Entry not found"),
      );
      final newStatus = !entry.isPrivate;

      logI('🔒 Toggling private for entry: $entryId to $newStatus');

      final success = await _repository.togglePrivate(entryId, newStatus);
      if (success) {
        AppSnackbar.success(
          newStatus ? 'Marked as private' : 'Marked as public',
        );
      }
      return success;
    } catch (e, stackTrace) {
      logE('❌ Error toggling private', error: e, stackTrace: stackTrace);
      AppSnackbar.error('Failed to toggle privacy');
      return false;
    }
  }

  Future<bool> addMedia(String entryId, List<File> files) async {
    _isLoading = true;
    notifyListeners();

    try {
      logI('📸 Adding ${files.length} media files to entry: $entryId');

      final attachments = await _repository.addMediaToEntry(
        entryId: entryId,
        mediaFiles: files,
      );

      if (attachments != null) {
        AppSnackbar.success('${files.length} file(s) added successfully');
        logI('✅ Media added to entry: $entryId');
      }

      _isLoading = false;
      notifyListeners();
      return attachments != null;
    } catch (e, stackTrace) {
      logE('❌ Error adding media', error: e, stackTrace: stackTrace);
      _isLoading = false;
      AppSnackbar.error('Failed to add media');
      notifyListeners();
      return false;
    }
  }

  Future<bool> removeMedia(String entryId, String attachmentId) async {
    _isLoading = true;
    notifyListeners();

    try {
      logI('🗑️ Removing media $attachmentId from entry: $entryId');

      final success = await _repository.removeMediaFromEntry(
        entryId: entryId,
        attachmentId: attachmentId,
      );

      if (success) {
        AppSnackbar.success('Media removed successfully');
        logI('✅ Media removed from entry: $entryId');
      }

      _isLoading = false;
      notifyListeners();
      return success;
    } catch (e, stackTrace) {
      logE('❌ Error removing media', error: e, stackTrace: stackTrace);
      _isLoading = false;
      AppSnackbar.error('Failed to remove media');
      notifyListeners();
      return false;
    }
  }

  Future<void> updateAISummary(String entryId, String summary) async {
    try {
      logD('🤖 Updating AI summary for entry: $entryId');
      await _repository.updateAISummary(entryId: entryId, summary: summary);
      logI('✅ AI summary updated');
    } catch (e, stackTrace) {
      logE('❌ Error saving AI summary', error: e, stackTrace: stackTrace);
    }
  }

  Future<void> updateSentimentScore(String entryId, double score) async {
    try {
      logD('🤖 Updating sentiment score for entry: $entryId');
      await _repository.updateSentimentScore(entryId: entryId, score: score);
      logI('✅ Sentiment score updated');
    } catch (e, stackTrace) {
      logE('❌ Error updating sentiment', error: e, stackTrace: stackTrace);
    }
  }

  Future<void> updateInsights(String entryId, DiaryInsights insights) async {
    try {
      logD('🤖 Updating insights for entry: $entryId');
      await _repository.updateInsights(entryId: entryId, insights: insights);
      logI('✅ Insights updated');
    } catch (e, stackTrace) {
      logE('❌ Error updating insights', error: e, stackTrace: stackTrace);
    }
  }

  // === SECTION ===
  // 🔍 QUERY HELPERS
  // === SECTION ===

  Future<List<DiaryEntryModel>> searchEntries(String query) async {
    final uid = _userId;
    if (uid == null) return [];
    logI('🔍 Searching entries with query: "$query"');
    return await _repository.searchEntries(userId: uid, query: query);
  }

  Future<List<DiaryEntryModel>> getEntriesByDateRange(
    DateTime start,
    DateTime end,
  ) async {
    final uid = _userId;
    if (uid == null) return [];
    logI(
      '📅 Fetching entries between ${start.toIso8601String()} and ${end.toIso8601String()}',
    );
    return await _repository.getEntriesByDateRange(
      userId: uid,
      startDate: start,
      endDate: end,
    );
  }

  Future<List<DiaryEntryModel>> getEntriesByMood(String moodLabel) async {
    final uid = _userId;
    if (uid == null) return [];
    logI('😊 Fetching entries with mood: $moodLabel');
    return await _repository.getEntriesByMood(
      userId: uid,
      moodLabel: moodLabel,
    );
  }

  Future<Map<String, dynamic>> getMoodStatistics() async {
    final uid = _userId;
    if (uid == null) return {};
    logD('📊 Fetching mood statistics');
    return await _repository.getMoodStatistics(userId: uid);
  }

  Future<Map<String, dynamic>?> getEntryWithContext(String entryId) async {
    logD('📊 Fetching entry with context: $entryId');
    return await _repository.getEntryWithContext(entryId);
  }

  void setCurrentEntry(DiaryEntryModel? entry) {
    _currentEntry = entry;
    logD('📖 Current entry set to: ${entry?.id ?? "null"}');
    notifyListeners();
  }

  Future<void> refresh() async {
    final uid = _userId;
    if (uid == null) return;

    _isLoading = true;
    _currentPage = 0;
    notifyListeners();

    try {
      logI('🔄 Refreshing diary entries...');
      _entries = await _repository.getUserEntries(uid);
      _isLoading = false;
      logI('✅ Diary entries refreshed: ${_entries.length} entries');
      notifyListeners();
    } catch (e, stackTrace) {
      logE('❌ Error refreshing entries', error: e, stackTrace: stackTrace);
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> deletePost(String entryId) async {
    _isLoading = true;
    notifyListeners();

    try {
      logI('🗑️ Deleting post for entry: $entryId');

      final entry = await _repository.getEntryById(entryId);
      if (entry == null || entry.socialInfo?.postId == null) {
        logW('Entry or post not found');
        return false;
      }

      final success = await _postRepository.deletePost(
        entry.socialInfo!.postId!,
      );

      if (success) {
        final newSocialInfo = DiarySocialInfo(
          isPosted: false,
          visibility: entry.socialInfo?.visibility ?? 'private',
          postId: null,
          likesCount: 0,
          commentsCount: 0,
          sharesCount: 0,
          postedAt: null,
          postInsights: null,
        );

        final updated = await _repository.updateSocialInfo(
          entryId,
          newSocialInfo,
        );

        if (updated != null) {
          final index = _entries.indexWhere((e) => e.id == entryId);
          if (index != -1) _entries[index] = updated;
          if (_currentEntry?.id == entryId) _currentEntry = updated;
          AppSnackbar.success('Post deleted successfully');
          logI('✅ Post deleted for entry: $entryId');
        }
      }

      return success;
    } catch (e, stackTrace) {
      logE('❌ Error deleting post', error: e, stackTrace: stackTrace);
      _error = e.toString();
      AppSnackbar.error('Failed to delete post');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> shareEntryViaChat({
    required String entryId,
    required String chatId,
    required String messageText,
  }) async {
    try {
      logI('💬 Sharing entry $entryId via chat $chatId');

      final entry = await _repository.getEntryById(entryId);

      final chatResult = await _chatRepository.sendSharedContent(
        chatId: chatId,
        contentType: SharedContentType.diaryEntry,
        contentId: entryId,
        caption: messageText,
        metadata: entry?.toShareSnapshot(),
      );

      if (!chatResult.isSuccess) {
        AppSnackbar.error(chatResult.error ?? 'Failed to share entry');
        return false;
      }

      if (entry == null) return true;

      final currentShareInfo = entry.shareInfo ?? const DiaryShareInfo();
      final currentSharedUsers = List<SharedWithUser>.from(
        currentShareInfo.shareAnalytics?.sharedWithUsers ?? [],
      );

      if (!currentSharedUsers.any((u) => u.userId == chatId)) {
        currentSharedUsers.add(
          SharedWithUser(
            userId: chatId,
            displayName: 'Chat',
            sharedAt: DateTime.now(),
          ),
        );
      }

      final updatedShareInfo = currentShareInfo.copyWith(
        isShared: true,
        shareType: 'private',
        shareCount: currentShareInfo.shareCount + 1,
        lastSharedAt: DateTime.now(),
        shareAnalytics:
            (currentShareInfo.shareAnalytics ?? const ShareAnalytics())
                .copyWith(sharedWithUsers: currentSharedUsers),
      );

      final updated = await _repository.updateShareInfo(
        entryId,
        updatedShareInfo,
      );

      if (updated != null) {
        final index = _entries.indexWhere((e) => e.id == entryId);
        if (index != -1) _entries[index] = updated;
        if (_currentEntry?.id == entryId) _currentEntry = updated;
        AppSnackbar.success('Entry shared successfully');
        logI('✅ Entry shared via chat');
        notifyListeners();
      }

      return true;
    } catch (e, stackTrace) {
      logE('❌ Error sharing diary entry', error: e, stackTrace: stackTrace);
      AppSnackbar.error('Failed to share entry');
      return false;
    }
  }

  void reset() {
    _entries = [];
    _currentEntry = null;
    _isLoading = false;
    _isLoadingMore = false;
    _error = null;
    _userId = null;
    _currentPage = 0;
    logI('🔄 DiaryProvider reset');
    notifyListeners();
  }

  Future<bool> updateSocialInfo(
    String entryId,
    DiarySocialInfo socialInfo,
  ) async {
    try {
      final updated = await _repository.updateSocialInfo(entryId, socialInfo);
      if (updated != null) {
        final index = _entries.indexWhere((e) => e.id == entryId);
        if (index != -1) _entries[index] = updated;
        if (_currentEntry?.id == entryId) _currentEntry = updated;
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      logE('Error updating social info', error: e);
      return false;
    }
  }

  void updateEntryLocally(DiaryEntryModel updated) {
    final index = _entries.indexWhere((e) => e.id == updated.id);
    if (index != -1) _entries[index] = updated;
    if (_currentEntry?.id == updated.id) _currentEntry = updated;
    notifyListeners();
  }

  void clear() {
    _streamSubscription?.cancel();
    _streamSubscription = null;
    _entries = [];
    _currentEntry = null;
    _isLoading = false;
    _isLoadingMore = false;
    _error = null;
    _userId = null;
    _currentPage = 0;
    logI('🧹 DiaryProvider cleared');
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _streamSubscription?.cancel();
    _streamSubscription = null;
    logI('🧹 DiaryProvider disposed');
    super.dispose();
  }
}
