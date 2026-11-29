// ============================================================
// FILE: lib/features/mentoring/providers/mentorship_provider.dart
// Provider for mentorship_connections
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../../services/supabase_service.dart';
import '../../../../../widgets/error_handler.dart';
import '../../../../../widgets/logger.dart';
import '../../../../user_profile/create_edit_profile/profile_models.dart';
import '../../../../user_profile/create_edit_profile/profile_repository.dart';
import '../models/mentorship_model.dart';
import '../repositories/mentorship_repository.dart';

class MentorshipProvider extends ChangeNotifier {
  final MentorshipRepository _repository = MentorshipRepository();
  final ProfileRepository _profileRepo = ProfileRepository();

  // Profile Cache for Mentor/Mentee Names and Avatars
  final Map<String, UserProfile> _profilesCache = {};
  UserProfile? getUserProfile(String userId) => _profilesCache[userId];

  Future<void> loadProfilesForUsers(Iterable<String> userIds) async {
    final uniqueIds = userIds
        .where((id) => !_profilesCache.containsKey(id))
        .toSet();
    if (uniqueIds.isEmpty) return;

    final futures = uniqueIds.map((id) async {
      try {
        final profile = await _profileRepo.getProfileById(id);
        if (profile != null) {
          _profilesCache[id] = profile;
        }
      } catch (e) {
        logW('Failed to load profile for $id: $e');
      }
    });

    await Future.wait(futures);
    notifyListeners();
  }

  // ============================================================
  // STATE
  // ============================================================

  bool _isDisposed = false;
  List<MentorshipConnection> _myMentors = [];
  List<MentorshipConnection> _myMentees = [];
  List<MentorshipConnection> _allIncomingRequests = [];
  List<MentorshipConnection> _allOutgoingRequests = [];
  List<MentorshipConnection> _pendingOffers = [];
  Map<String, int> _stats = {};
  MentorshipConnection? _selectedConnection;
  bool _isLoading = false;
  String? _error;

  // Stream subscriptions & Realtime
  StreamSubscription<List<MentorshipConnection>>? _mentorsSubscription;
  StreamSubscription<List<MentorshipConnection>>? _menteesSubscription;
  StreamSubscription<List<MentorshipConnection>>? _incomingSubscription;
  StreamSubscription<List<MentorshipConnection>>? _outgoingSubscription;
  StreamSubscription<List<MentorshipConnection>>? _pendingOffersSubscription;
  ManagedRealtimeSubscription? _supabaseRealtimeSub;
  Timer? _realtimeDebounce;
  String? _activeUserId;

  // ============================================================
  // GETTERS
  // ============================================================

  List<MentorshipConnection> get myMentors => List.unmodifiable(_myMentors);
  List<MentorshipConnection> get myMentees => List.unmodifiable(_myMentees);
  List<MentorshipConnection> get allIncomingRequests =>
      List.unmodifiable(_allIncomingRequests);
  List<MentorshipConnection> get allOutgoingRequests =>
      List.unmodifiable(_allOutgoingRequests);

  List<MentorshipConnection> get incomingRequests => _allIncomingRequests
      .where((r) => r.requestStatus == RequestStatus.pending)
      .toList();

  List<MentorshipConnection> get outgoingRequests => _allOutgoingRequests
      .where((r) => r.requestStatus == RequestStatus.pending)
      .toList();

  List<MentorshipConnection> get pendingOffers =>
      List.unmodifiable(_pendingOffers);
  Map<String, int> get stats => Map.unmodifiable(_stats);
  MentorshipConnection? get selectedConnection => _selectedConnection;
  bool get isLoading => _isLoading;
  String? get error => _error;

  // Computed getters
  List<MentorshipConnection> get activeMentors =>
      _myMentors.where((m) => m.accessStatus == AccessStatus.active).toList();

  List<MentorshipConnection> get activeMentees =>
      _myMentees.where((m) => m.accessStatus == AccessStatus.active).toList();

  List<MentorshipConnection> get pausedMentors =>
      _myMentors.where((m) => m.accessStatus == AccessStatus.paused).toList();

  List<MentorshipConnection> get pausedMentees =>
      _myMentees.where((m) => m.accessStatus == AccessStatus.paused).toList();

  List<MentorshipConnection> get inactiveMentees => _myMentees.where((m) {
    if (m.lastViewedAt == null) return false;
    final daysSinceView = DateTime.now().difference(m.lastViewedAt!).inDays;
    return daysSinceView >= m.inactiveThresholdDays;
  }).toList();

  int get pendingIncomingCount => incomingRequests.length;
  int get pendingOutgoingCount => outgoingRequests.length;
  int get pendingOffersCount => _pendingOffers.length;
  int get totalPendingCount =>
      pendingIncomingCount + pendingOutgoingCount + pendingOffersCount;

  bool get hasAnyMentorship => _myMentors.isNotEmpty || _myMentees.isNotEmpty;
  bool get hasPendingRequests => totalPendingCount > 0;

  int get totalMentors => _stats['total_mentors'] ?? 0;
  int get totalMentees => _stats['total_mentees'] ?? 0;
  int get activeMentorsCount => _stats['active_mentors'] ?? 0;
  int get activeMenteesCount => _stats['active_mentees'] ?? 0;

  /// Total active or pending connections counting against user plan quota
  int get activeConnectionsCount {
    final activeMentors = _myMentors
        .where((m) => (m.isActive || m.isPaused) && !m.isExpired)
        .length;
    final activeMentees = _myMentees
        .where((m) => (m.isActive || m.isPaused) && !m.isExpired)
        .length;
    final pendingOutgoing = outgoingRequests.length;
    return activeMentors + activeMentees + pendingOutgoing;
  }

  // ============================================================
  // INITIALIZATION
  // ============================================================

  Future<void> initialize(String? userId) async {
    if (userId == null || userId.isEmpty) {
      logW('⚠️ MentorshipProvider: No user ID provided');
      return;
    }

    if (_activeUserId == userId && _mentorsSubscription != null) {
      logI(
        '🔄 MentorshipProvider already initialized for $userId, refreshing silently',
      );
      refreshAll(silent: true);
      return;
    }

    if (_activeUserId != null && _activeUserId != userId) {
      _stopWatching();
      _myMentors = [];
      _myMentees = [];
      _allIncomingRequests = [];
      _allOutgoingRequests = [];
      _pendingOffers = [];
      _profilesCache.clear();
      _stats = {};
      _selectedConnection = null;
    }

    try {
      _setLoading(true);
      _clearError();
      _activeUserId = userId;

      logI('🚀 Initializing MentorshipProvider for user: $userId');

      // Load all data
      await Future.wait([
        _loadMyMentors(userId),
        _loadMyMentees(userId),
        _loadIncomingRequests(userId),
        _loadOutgoingRequests(userId),
        _loadPendingOffers(userId),
        _loadStats(userId),
      ]);
      if (_isDisposed || _activeUserId != userId) return;

      // Check for expired connections
      await _repository.checkExpiredConnections();
      if (_isDisposed || _activeUserId != userId) return;

      // Start watching real-time streams
      _startWatching(userId);

      logI('✅ MentorshipProvider initialized');
    } catch (e, stack) {
      logE(
        '❌ MentorshipProvider initialization failed',
        error: e,
        stackTrace: stack,
      );
      _setError('Failed to load mentorship data');
    } finally {
      _setLoading(false);
    }
  }

  Future<void> refreshAll({bool silent = false}) async {
    final userId = _activeUserId ?? _repository.currentUserId;
    if (userId.isEmpty) {
      logW('⚠️ Cannot refresh: No user ID');
      return;
    }

    try {
      if (!silent) {
        _setLoading(true);
        _clearError();
      }

      await Future.wait([
        _loadMyMentors(userId),
        _loadMyMentees(userId),
        _loadIncomingRequests(userId),
        _loadOutgoingRequests(userId),
        _loadPendingOffers(userId),
        _loadStats(userId),
      ]);

      await _repository.checkExpiredConnections();

      // Ensure streams are active
      if (_mentorsSubscription == null) {
        _startWatching(userId);
      }

      logI('✅ All data refreshed (silent=$silent)');
    } catch (e, stack) {
      logE('❌ Refresh failed', error: e, stackTrace: stack);
      if (!silent) _setError('Failed to refresh data');
    } finally {
      if (!silent) _setLoading(false);
    }
  }

  // ============================================================
  // LOAD METHODS
  // ============================================================

  Future<void> _loadMyMentors(String userId) async {
    try {
      _myMentors = await _repository.getMyMentors(userId);
      await loadProfilesForUsers(_myMentors.map((m) => m.mentorId));
      notifyListeners();
      logI('✅ Loaded ${_myMentors.length} mentors');
    } catch (e, stack) {
      logE('❌ Failed to load mentors', error: e, stackTrace: stack);
      rethrow;
    }
  }

  Future<void> _loadMyMentees(String userId) async {
    try {
      _myMentees = await _repository.getMyMentees(userId);
      await loadProfilesForUsers(_myMentees.map((m) => m.ownerId));
      notifyListeners();
      logI('✅ Loaded ${_myMentees.length} mentees');
    } catch (e, stack) {
      logE('❌ Failed to load mentees', error: e, stackTrace: stack);
      rethrow;
    }
  }

  Future<void> _loadIncomingRequests(String userId) async {
    try {
      _allIncomingRequests = await _repository.getIncomingRequests(userId);
      loadProfilesForUsers(_allIncomingRequests.map((r) => r.mentorId));
      notifyListeners();
      logI('✅ Loaded ${_allIncomingRequests.length} incoming requests');
    } catch (e, stack) {
      logE('❌ Failed to load incoming requests', error: e, stackTrace: stack);
      rethrow;
    }
  }

  Future<void> _loadOutgoingRequests(String userId) async {
    try {
      _allOutgoingRequests = await _repository.getOutgoingRequests(userId);
      loadProfilesForUsers(_allOutgoingRequests.map((r) => r.ownerId));
      notifyListeners();
      logI('✅ Loaded ${_allOutgoingRequests.length} outgoing requests');
    } catch (e, stack) {
      logE('❌ Failed to load outgoing requests', error: e, stackTrace: stack);
      rethrow;
    }
  }

  Future<void> _loadPendingOffers(String userId) async {
    try {
      _pendingOffers = await _repository.getPendingOffersToMe(userId);
      loadProfilesForUsers(_pendingOffers.map((o) => o.ownerId));
      notifyListeners();
      logI('✅ Loaded ${_pendingOffers.length} pending offers');
    } catch (e, stack) {
      logE('❌ Failed to load pending offers', error: e, stackTrace: stack);
      rethrow;
    }
  }

  Future<void> _loadStats(String userId) async {
    try {
      _stats = await _repository.getStats(userId);
      notifyListeners();
      logI('✅ Loaded leaderboard');
    } catch (e, stack) {
      logE('❌ Failed to load leaderboard', error: e, stackTrace: stack);
      rethrow;
    }
  }

  // ============================================================
  // STREAM WATCHING & REALTIME
  // ============================================================

  void _startWatching(String userId) {
    _stopWatching();

    _mentorsSubscription = _repository.watchMyMentors(userId).listen((mentors) {
      _myMentors = mentors;
      loadProfilesForUsers(mentors.map((m) => m.mentorId));
      notifyListeners();
    }, onError: (e) => logE('Mentors stream error', error: e));

    _menteesSubscription = _repository.watchMyMentees(userId).listen((mentees) {
      _myMentees = mentees;
      loadProfilesForUsers(mentees.map((m) => m.ownerId));
      notifyListeners();
    }, onError: (e) => logE('Mentees stream error', error: e));

    _incomingSubscription = _repository.watchIncomingRequests(userId).listen((
      requests,
    ) {
      _allIncomingRequests = requests;
      loadProfilesForUsers(requests.map((r) => r.mentorId));
      notifyListeners();
    }, onError: (e) => logE('Incoming requests stream error', error: e));

    _outgoingSubscription = _repository.watchOutgoingRequests(userId).listen((
      requests,
    ) {
      _allOutgoingRequests = requests;
      loadProfilesForUsers(requests.map((r) => r.ownerId));
      notifyListeners();
    }, onError: (e) => logE('Outgoing requests stream error', error: e));

    _pendingOffersSubscription = _repository
        .watchPendingOffersToMe(userId)
        .listen((offers) {
          _pendingOffers = offers;
          loadProfilesForUsers(offers.map((o) => o.ownerId));
          notifyListeners();
        }, onError: (e) => logE('Pending offers stream error', error: e));

    _setupSupabaseRealtime(userId);

    logI('✅ Started watching mentorship streams and Supabase Realtime');
  }

  void _setupSupabaseRealtime(String userId) {
    final supabase = SupabaseService();
    if (!supabase.isInitialized) return;

    _supabaseRealtimeSub?.disposeSync();
    final channelName = 'public:mentorship_connections:$userId';
    _supabaseRealtimeSub = ManagedRealtimeSubscription(
      tag: 'MentorshipProvider',
      clientResolver: () => supabase.isInitialized ? supabase.client : null,
      buildChannel: (client) => client
          .channel(channelName)
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'mentorship_connections',
            callback: (payload) {
              if (_isDisposed) return;
              logI(
                '⚡ [Realtime] mentorship_connections change detected: ${payload.eventType.name}',
              );
              _realtimeDebounce?.cancel();
              _realtimeDebounce = Timer(const Duration(milliseconds: 350), () {
                if (!_isDisposed) {
                  refreshAll(silent: true);
                }
              });
            },
          ),
    )..start();

    logI(
      '✅ Subscribed to Supabase Realtime channel for mentorship_connections',
    );
  }

  void _stopWatching() {
    _mentorsSubscription?.cancel();
    _menteesSubscription?.cancel();
    _incomingSubscription?.cancel();
    _outgoingSubscription?.cancel();
    _pendingOffersSubscription?.cancel();
    _mentorsSubscription = null;
    _menteesSubscription = null;
    _incomingSubscription = null;
    _outgoingSubscription = null;
    _pendingOffersSubscription = null;

    _supabaseRealtimeSub?.disposeSync();
    _supabaseRealtimeSub = null;
  }

  // ============================================================
  // REQUEST ACTIONS
  // ============================================================

  /// Send access request (I want to monitor someone)
  Future<MentorshipConnection?> sendAccessRequest({
    required String targetUserId,
    required RelationshipType relationshipType,
    String? relationshipLabel,
    List<AccessibleScreen> screens = const [AccessibleScreen.dashboard],
    MentorshipPermissions? permissions,
    AccessDuration duration = AccessDuration.oneMonth,
    String? message,
  }) async {
    MentorshipConnection? connection;
    try {
      final currentUserId = _repository.currentUserId;
      if (currentUserId.isEmpty) {
        ErrorHandler.showErrorSnackbar('Not authenticated');
        return null;
      }

      if (targetUserId == currentUserId) {
        ErrorHandler.showErrorSnackbar('Cannot request access to yourself');
        return null;
      }

      // Check if connection already exists
      final existing = await _repository.getConnectionForPair(
        targetUserId,
        currentUserId,
      );
      if (existing != null) {
        if (existing.isPending) {
          ErrorHandler.showErrorSnackbar('Request already pending');
          return null;
        }
        if (existing.isActive) {
          ErrorHandler.showErrorSnackbar('You already have access');
          return null;
        }
      }

      connection = MentorshipConnection.forRequestAccess(
        ownerId: targetUserId,
        mentorId: currentUserId,
        relationshipType: relationshipType,
        relationshipLabel: relationshipLabel,
        screens: screens,
        permissions: permissions,
        duration: duration,
        message: message,
      );

      // Optimistic update
      _allOutgoingRequests.add(connection);
      notifyListeners();

      final result = await _repository.createAccessRequest(connection);
      if (result != null) {
        final idx = _allOutgoingRequests.indexWhere(
          (r) => r.id == connection!.id,
        );
        if (idx != -1) {
          _allOutgoingRequests[idx] = result;
        } else {
          _allOutgoingRequests.add(result);
        }
        notifyListeners();
        logI('✅ Access request successfully completed and recorded');
        return result;
      } else {
        _allOutgoingRequests.removeWhere((r) => r.id == connection!.id);
        notifyListeners();
        return null;
      }
    } catch (e, stack) {
      final conn = connection;
      if (conn != null) {
        _allOutgoingRequests.removeWhere((r) => r.id == conn.id);
        notifyListeners();
      }
      logE('❌ Failed to send access request', error: e, stackTrace: stack);
      ErrorHandler.showErrorSnackbar('Failed to setup request');
      return null;
    }
  }

  /// Share access (I want to share my data with someone)
  Future<MentorshipConnection?> shareAccessWith({
    required String viewerId,
    required RelationshipType relationshipType,
    String? relationshipLabel,
    List<AccessibleScreen> screens = const [AccessibleScreen.dashboard],
    MentorshipPermissions? permissions,
    AccessDuration duration = AccessDuration.always,
    bool isLiveEnabled = true,
  }) async {
    MentorshipConnection? connection;
    try {
      final currentUserId = _repository.currentUserId;
      if (currentUserId.isEmpty) {
        ErrorHandler.showErrorSnackbar('Not authenticated');
        return null;
      }

      if (viewerId == currentUserId) {
        ErrorHandler.showErrorSnackbar('Cannot share access with yourself');
        return null;
      }

      // Check if connection already exists
      final existing = await _repository.getConnectionForPair(
        currentUserId,
        viewerId,
      );
      if (existing != null) {
        if (existing.isActive) {
          ErrorHandler.showErrorSnackbar('Already sharing with this user');
          return null;
        }
      }

      connection = MentorshipConnection.forOfferShare(
        ownerId: currentUserId,
        mentorId: viewerId,
        relationshipType: relationshipType,
        relationshipLabel: relationshipLabel,
        screens: screens,
        permissions: permissions,
        duration: duration,
        isLiveEnabled: isLiveEnabled,
      );

      // Optimistic update
      _myMentors.add(connection);
      notifyListeners();

      final result = await _repository.createShareOffer(connection);
      if (result != null) {
        final idx = _myMentors.indexWhere((r) => r.id == connection!.id);
        if (idx != -1) {
          _myMentors[idx] = result;
        } else {
          _myMentors.add(result);
        }
        notifyListeners();
        logI('✅ Access share successfully completed and recorded');
        return result;
      } else {
        _myMentors.removeWhere((r) => r.id == connection!.id);
        notifyListeners();
        return null;
      }
    } catch (e, stack) {
      final conn = connection;
      if (conn != null) {
        _myMentors.removeWhere((r) => r.id == conn.id);
        notifyListeners();
      }
      logE('❌ Failed to setup share access', error: e, stackTrace: stack);
      ErrorHandler.showErrorSnackbar('Failed to share access');
      return null;
    }
  }

  Future<bool> approveRequest(
    String connectionId, {
    MentorshipPermissions? customPermissions,
    List<AccessibleScreen>? customScreens,
    String? responseMessage,
  }) async {
    try {
      final incomingIndex = _allIncomingRequests.indexWhere(
        (r) => r.id == connectionId,
      );
      if (incomingIndex == -1) return false;

      final originalRequest = _allIncomingRequests[incomingIndex];
      final optimisticRequest = originalRequest.copyWith(
        requestStatus: RequestStatus.approved,
        accessStatus: AccessStatus.active,
        allowedScreens: customScreens != null
            ? AllowedScreens(screens: customScreens)
            : originalRequest.allowedScreens,
        permissions: customPermissions ?? originalRequest.permissions,
        respondedAt: DateTime.now(),
      );

      // Optimistic update
      _allIncomingRequests[incomingIndex] = optimisticRequest;
      final mentorIndex = _myMentors.indexWhere((m) => m.id == connectionId);
      if (mentorIndex == -1) {
        _myMentors.add(optimisticRequest);
      }
      notifyListeners();

      unawaited(
        (() async {
          void rollbackApprove() {
            if (_isDisposed) return;
            final curIdx = _allIncomingRequests.indexWhere(
              (r) => r.id == connectionId,
            );
            if (curIdx != -1) {
              _allIncomingRequests[curIdx] = originalRequest;
            }
            if (mentorIndex == -1) {
              _myMentors.removeWhere((m) => m.id == connectionId);
            }
            notifyListeners();
          }

          try {
            final success = await _repository.approveRequest(
              connectionId,
              customPermissions: customPermissions,
              customScreens: customScreens,
              responseMessage: responseMessage,
            );
            if (_isDisposed) return;

            if (success) {
              await _loadStats(_repository.currentUserId);
              if (!_isDisposed) notifyListeners();
            } else {
              rollbackApprove();
              ErrorHandler.showErrorSnackbar('Failed to approve request');
            }
          } catch (e, stack) {
            rollbackApprove();
            logE('❌ Failed to approve request', error: e, stackTrace: stack);
          }
        })(),
      );

      return true;
    } catch (e, stack) {
      logE('❌ Failed to approve request', error: e, stackTrace: stack);
      return false;
    }
  }

  Future<bool> rejectRequest(String connectionId, {String? reason}) async {
    try {
      final index = _allIncomingRequests.indexWhere(
        (r) => r.id == connectionId,
      );
      if (index == -1) return false;

      final originalRequest = _allIncomingRequests[index];
      final optimisticRequest = originalRequest.copyWith(
        requestStatus: RequestStatus.rejected,
        respondedAt: DateTime.now(),
      );

      // Optimistic update
      _allIncomingRequests[index] = optimisticRequest;
      notifyListeners();

      unawaited(
        (() async {
          try {
            final success = await _repository.rejectRequest(
              connectionId,
              responseMessage: reason,
            );

            if (_isDisposed) return;

            if (success) {
              await _loadStats(_repository.currentUserId);
              if (!_isDisposed) notifyListeners();
            } else {
              final curIdx = _allIncomingRequests.indexWhere(
                (r) => r.id == connectionId,
              );
              if (curIdx != -1) {
                _allIncomingRequests[curIdx] = originalRequest;
              }
              notifyListeners();
              ErrorHandler.showErrorSnackbar('Failed to reject request');
            }
          } catch (e, stack) {
            if (!_isDisposed) {
              final curIdx = _allIncomingRequests.indexWhere(
                (r) => r.id == connectionId,
              );
              if (curIdx != -1) {
                _allIncomingRequests[curIdx] = originalRequest;
              }
              notifyListeners();
            }
            logE('❌ Failed to reject request', error: e, stackTrace: stack);
          }
        })(),
      );

      return true;
    } catch (e, stack) {
      logE('❌ Failed to reject request', error: e, stackTrace: stack);
      return false;
    }
  }

  Future<bool> cancelRequest(String connectionId) async {
    try {
      final index = _allOutgoingRequests.indexWhere(
        (r) => r.id == connectionId,
      );
      if (index == -1) return false;

      final originalRequest = _allOutgoingRequests[index];
      final optimisticRequest = originalRequest.copyWith(
        requestStatus: RequestStatus.cancelled,
        updatedAt: DateTime.now(),
      );

      // Optimistic update
      _allOutgoingRequests[index] = optimisticRequest;
      notifyListeners();

      unawaited(
        (() async {
          try {
            final success = await _repository.cancelRequest(connectionId);
            if (_isDisposed) return;
            if (success) {
              await _loadStats(_repository.currentUserId);
              if (!_isDisposed) notifyListeners();
            } else {
              final curIdx = _allOutgoingRequests.indexWhere(
                (r) => r.id == connectionId,
              );
              if (curIdx != -1) {
                _allOutgoingRequests[curIdx] = originalRequest;
              }
              notifyListeners();
              ErrorHandler.showErrorSnackbar('Failed to cancel request');
            }
          } catch (e, stack) {
            if (!_isDisposed) {
              final curIdx = _allOutgoingRequests.indexWhere(
                (r) => r.id == connectionId,
              );
              if (curIdx != -1) {
                _allOutgoingRequests[curIdx] = originalRequest;
              }
              notifyListeners();
            }
            logE('❌ Failed to cancel request', error: e, stackTrace: stack);
          }
        })(),
      );

      return true;
    } catch (e, stack) {
      logE('❌ Failed to cancel request', error: e, stackTrace: stack);
      return false;
    }
  }

  // ============================================================
  // ACCESS MANAGEMENT
  // ============================================================

  Future<bool> revokeAccess(String connectionId) async {
    try {
      final mentorIndex = _myMentors.indexWhere((m) => m.id == connectionId);
      final menteeIndex = _myMentees.indexWhere((m) => m.id == connectionId);
      if (mentorIndex == -1 && menteeIndex == -1) return false;

      final originalMentor = mentorIndex != -1 ? _myMentors[mentorIndex] : null;
      final originalMentee = menteeIndex != -1 ? _myMentees[menteeIndex] : null;

      // Optimistic update
      if (mentorIndex != -1) _myMentors.removeAt(mentorIndex);
      if (menteeIndex != -1) _myMentees.removeAt(menteeIndex);
      notifyListeners();

      unawaited(
        (() async {
          void rollbackRevoke() {
            if (_isDisposed) return;
            if (originalMentor != null &&
                !_myMentors.any((m) => m.id == connectionId)) {
              _myMentors.insert(
                mentorIndex.clamp(0, _myMentors.length),
                originalMentor,
              );
            }
            if (originalMentee != null &&
                !_myMentees.any((m) => m.id == connectionId)) {
              _myMentees.insert(
                menteeIndex.clamp(0, _myMentees.length),
                originalMentee,
              );
            }
            notifyListeners();
          }

          try {
            final success = await _repository.revokeAccess(connectionId);
            if (_isDisposed) return;
            if (success) {
              await _loadStats(_repository.currentUserId);
              if (!_isDisposed) notifyListeners();
            } else {
              rollbackRevoke();
              ErrorHandler.showErrorSnackbar('Failed to revoke access');
            }
          } catch (e, stack) {
            rollbackRevoke();
            logE('❌ Failed to revoke access', error: e, stackTrace: stack);
          }
        })(),
      );

      return true;
    } catch (e, stack) {
      logE('❌ Failed to revoke access', error: e, stackTrace: stack);
      return false;
    }
  }

  Future<bool> pauseAccess(String connectionId) async {
    try {
      final mentorIndex = _myMentors.indexWhere((m) => m.id == connectionId);
      final menteeIndex = _myMentees.indexWhere((m) => m.id == connectionId);
      if (mentorIndex == -1 && menteeIndex == -1) return false;

      final originalMentor = mentorIndex != -1 ? _myMentors[mentorIndex] : null;
      final originalMentee = menteeIndex != -1 ? _myMentees[menteeIndex] : null;

      // Optimistic update
      if (mentorIndex != -1) {
        _myMentors[mentorIndex] = _myMentors[mentorIndex].copyWith(
          accessStatus: AccessStatus.paused,
        );
      }
      if (menteeIndex != -1) {
        _myMentees[menteeIndex] = _myMentees[menteeIndex].copyWith(
          accessStatus: AccessStatus.paused,
        );
      }
      notifyListeners();

      unawaited(
        (() async {
          void rollbackPause() {
            if (_isDisposed) return;
            if (originalMentor != null) {
              final curM = _myMentors.indexWhere((m) => m.id == connectionId);
              if (curM != -1) _myMentors[curM] = originalMentor;
            }
            if (originalMentee != null) {
              final curMe = _myMentees.indexWhere((m) => m.id == connectionId);
              if (curMe != -1) _myMentees[curMe] = originalMentee;
            }
            notifyListeners();
          }

          try {
            final success = await _repository.pauseAccess(connectionId);
            if (_isDisposed) return;
            if (success) {
              await _loadStats(_repository.currentUserId);
              if (!_isDisposed) notifyListeners();
            } else {
              rollbackPause();
              ErrorHandler.showErrorSnackbar('Failed to pause access');
            }
          } catch (e, stack) {
            rollbackPause();
            logE('❌ Failed to pause access', error: e, stackTrace: stack);
          }
        })(),
      );

      return true;
    } catch (e, stack) {
      logE('❌ Failed to pause access', error: e, stackTrace: stack);
      return false;
    }
  }

  Future<bool> resumeAccess(String connectionId) async {
    try {
      final mentorIndex = _myMentors.indexWhere((m) => m.id == connectionId);
      final menteeIndex = _myMentees.indexWhere((m) => m.id == connectionId);
      if (mentorIndex == -1 && menteeIndex == -1) return false;

      final originalMentor = mentorIndex != -1 ? _myMentors[mentorIndex] : null;
      final originalMentee = menteeIndex != -1 ? _myMentees[menteeIndex] : null;

      // Optimistic update
      if (mentorIndex != -1) {
        _myMentors[mentorIndex] = _myMentors[mentorIndex].copyWith(
          accessStatus: AccessStatus.active,
        );
      }
      if (menteeIndex != -1) {
        _myMentees[menteeIndex] = _myMentees[menteeIndex].copyWith(
          accessStatus: AccessStatus.active,
        );
      }
      notifyListeners();

      unawaited(
        (() async {
          try {
            final success = await _repository.resumeAccess(connectionId);
            if (_isDisposed) return;
            if (success) {
              await _loadStats(_repository.currentUserId);
              if (!_isDisposed) notifyListeners();
            } else {
              final curM = _myMentors.indexWhere((m) => m.id == connectionId);
              if (originalMentor != null && curM != -1) {
                _myMentors[curM] = originalMentor;
              }
              final curMe = _myMentees.indexWhere((m) => m.id == connectionId);
              if (originalMentee != null && curMe != -1) {
                _myMentees[curMe] = originalMentee;
              }
              notifyListeners();
              ErrorHandler.showErrorSnackbar('Failed to resume access');
            }
          } catch (e, stack) {
            if (!_isDisposed) {
              final curM = _myMentors.indexWhere((m) => m.id == connectionId);
              if (originalMentor != null && curM != -1) {
                _myMentors[curM] = originalMentor;
              }
              final curMe = _myMentees.indexWhere((m) => m.id == connectionId);
              if (originalMentee != null && curMe != -1) {
                _myMentees[curMe] = originalMentee;
              }
              notifyListeners();
            }
            logE('❌ Failed to resume access', error: e, stackTrace: stack);
          }
        })(),
      );

      return true;
    } catch (e, stack) {
      logE('❌ Failed to resume access', error: e, stackTrace: stack);
      return false;
    }
  }

  /// Update permissions
  Future<bool> updatePermissions(
    String connectionId, {
    MentorshipPermissions? permissions,
    List<AccessibleScreen>? screens,
    bool? isLiveEnabled,
  }) async {
    try {
      _setLoading(true);

      final success = await _repository.updatePermissions(
        connectionId,
        permissions: permissions,
        screens: screens,
        isLiveEnabled: isLiveEnabled,
      );

      if (success) {
        final index = _myMentors.indexWhere((m) => m.id == connectionId);
        if (index != -1) {
          _myMentors[index] = _myMentors[index].copyWith(
            permissions: permissions ?? _myMentors[index].permissions,
            allowedScreens: screens != null
                ? AllowedScreens(screens: screens)
                : _myMentors[index].allowedScreens,
            isLiveEnabled: isLiveEnabled ?? _myMentors[index].isLiveEnabled,
          );
        }
        notifyListeners();
      }

      return success;
    } catch (e, stack) {
      logE('❌ Failed to update permissions', error: e, stackTrace: stack);
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Extend access duration
  Future<bool> extendAccess(
    String connectionId,
    AccessDuration newDuration,
  ) async {
    try {
      _setLoading(true);

      final success = await _repository.extendDuration(
        connectionId,
        newDuration,
      );

      if (success) {
        final index = _myMentors.indexWhere((m) => m.id == connectionId);
        if (index != -1) {
          _myMentors[index] = _myMentors[index].copyWith(
            duration: newDuration,
            accessStatus: AccessStatus.active,
            expiresAt: newDuration.calculateExpiresAt(),
          );
        }
        notifyListeners();
      }

      return success;
    } catch (e, stack) {
      logE('❌ Failed to extend access', error: e, stackTrace: stack);
      return false;
    } finally {
      _setLoading(false);
    }
  }

  // ============================================================
  // VIEWING ACTIONS
  // ============================================================

  /// Log screen view (when viewing mentee's data)
  Future<bool> logScreenView(String connectionId, {String? screen}) async {
    try {
      final success = await _repository.logView(connectionId, screen: screen);

      if (success) {
        final index = _myMentees.indexWhere((m) => m.id == connectionId);
        if (index != -1) {
          _myMentees[index] = _myMentees[index].copyWith(
            viewCount: _myMentees[index].viewCount + 1,
            lastViewedAt: DateTime.now(),
            lastViewedScreen: screen,
          );
          notifyListeners();
        }
      }

      return success;
    } catch (e, stack) {
      logE('❌ Failed to log view', error: e, stackTrace: stack);
      return false;
    }
  }

  /// Update cached snapshot
  Future<bool> updateSnapshot(
    String connectionId,
    Map<String, dynamic> snapshot,
  ) async {
    try {
      final success = await _repository.updateSnapshot(connectionId, snapshot);

      if (success) {
        final index = _myMentees.indexWhere((m) => m.id == connectionId);
        if (index != -1) {
          _myMentees[index] = _myMentees[index].copyWith(
            cachedSnapshot: snapshot,
            snapshotCapturedAt: DateTime.now(),
          );
          notifyListeners();
        }
      }

      return success;
    } catch (e, stack) {
      logE('❌ Failed to update snapshot', error: e, stackTrace: stack);
      return false;
    }
  }

  /// Send encouragement to mentee
  Future<bool> sendEncouragement(
    String connectionId, {
    String type = 'emoji',
    String? message,
  }) async {
    try {
      final success = await _repository.sendEncouragement(
        connectionId,
        type: type,
        message: message,
      );

      if (success) {
        final index = _myMentees.indexWhere((m) => m.id == connectionId);
        if (index != -1) {
          _myMentees[index] = _myMentees[index].copyWith(
            lastEncouragementAt: DateTime.now(),
            lastEncouragementType: type,
            lastEncouragementMessage: message,
            encouragementCount: _myMentees[index].encouragementCount + 1,
          );
          // Notifications are now handled by the backend/modular architecture
          notifyListeners();
        }
      }

      return success;
    } catch (e, stack) {
      logE('❌ Failed to send encouragement', error: e, stackTrace: stack);
      return false;
    }
  }

  // ============================================================
  // PERMISSION CHECKS
  // ============================================================

  /// Check if I can view a specific user's data
  bool canIViewUser(String userId) {
    return _myMentees.any((m) => m.ownerId == userId && m.canAccess);
  }

  /// Check if a user can view my data
  bool canUserViewMe(String userId) {
    return _myMentors.any((m) => m.mentorId == userId && m.canAccess);
  }

  /// Get my access to a specific user
  MentorshipConnection? getMyAccessTo(String userId) {
    try {
      return _myMentees.firstWhere((m) => m.ownerId == userId && m.canAccess);
    } catch (_) {
      return null;
    }
  }

  /// Get a user's access to me
  MentorshipConnection? getUserAccessToMe(String userId) {
    try {
      return _myMentors.firstWhere((m) => m.mentorId == userId && m.canAccess);
    } catch (_) {
      return null;
    }
  }

  /// Check if I can view a specific screen of a user
  bool canViewScreen(String userId, AccessibleScreen screen) {
    final access = getMyAccessTo(userId);
    if (access == null) return false;
    return access.canViewScreen(screen);
  }

  /// Check if I can view a specific screen by name
  bool canViewScreenByName(String userId, String screenName) {
    final access = getMyAccessTo(userId);
    if (access == null) return false;
    return access.canViewScreenByName(screenName);
  }

  // ============================================================
  // SELECTION
  // ============================================================

  void selectConnection(MentorshipConnection connection) {
    _selectedConnection = connection;
    notifyListeners();
  }

  void clearSelectedConnection() {
    _selectedConnection = null;
    notifyListeners();
  }

  Future<MentorshipConnection?> getConnectionById(String connectionId) async {
    // First check local cache
    final local = [
      ..._myMentors,
      ..._myMentees,
      ..._allIncomingRequests,
      ..._allOutgoingRequests,
    ].where((c) => c.id == connectionId).firstOrNull;

    if (local != null) return local;

    // Fetch from repository
    return await _repository.getById(connectionId);
  }

  // ============================================================
  // UTILITY METHODS
  // ============================================================

  /// Get mentees filtered by relationship type
  List<MentorshipConnection> getMenteesByRelationship(RelationshipType type) {
    return _myMentees.where((m) => m.relationshipType == type).toList();
  }

  /// Get mentors filtered by relationship type
  List<MentorshipConnection> getMentorsByRelationship(RelationshipType type) {
    return _myMentors.where((m) => m.relationshipType == type).toList();
  }

  /// Get mentees that need attention (inactive)
  List<MentorshipConnection> getMenteesNeedingAttention() {
    return _myMentees.where((m) {
      if (!m.canAccess) return false;
      if (m.lastViewedAt == null) return true;
      final daysSinceView = DateTime.now().difference(m.lastViewedAt!).inDays;
      return daysSinceView >= m.inactiveThresholdDays;
    }).toList();
  }

  /// Get mentees expiring soon (within 7 days)
  List<MentorshipConnection> getMenteesExpiringSoon() {
    return _myMentees.where((m) {
      if (!m.hasExpiration) return false;
      final remaining = m.remainingTime;
      if (remaining == null) return false;
      return remaining.inDays <= 7 && remaining.inDays > 0;
    }).toList();
  }

  /// Get mentors expiring soon (within 7 days)
  List<MentorshipConnection> getMentorsExpiringSoon() {
    return _myMentors.where((m) {
      if (!m.hasExpiration) return false;
      final remaining = m.remainingTime;
      if (remaining == null) return false;
      return remaining.inDays <= 7 && remaining.inDays > 0;
    }).toList();
  }

  // ============================================================
  // STATE HELPERS
  // ============================================================

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void _setError(String error) {
    _error = error;
    notifyListeners();
  }

  void _clearError() {
    _error = null;
  }

  void clear() {
    _stopWatching();
    _myMentors.clear();
    _myMentees.clear();
    _allIncomingRequests.clear();
    _allOutgoingRequests.clear();
    _pendingOffers.clear();
    _stats.clear();
    _selectedConnection = null;
    _error = null;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _realtimeDebounce?.cancel();
    _stopWatching();
    super.dispose();
  }
}
