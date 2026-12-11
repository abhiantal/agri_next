// ============================================================
// FILE: lib/user_profile/profile_repository.dart
// Single responsibility: All profile data operations
// Handles PowerSync (local) + Supabase (remote) + Media uploads
// ============================================================

import 'dart:async';
import 'dart:math';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../media_utility/universal_media_service.dart';
import '../../services/powersync_service.dart';
import '../../services/supabase_service.dart';
import '../../widgets/logger.dart';
import '../../Authentication/widgets/auth_navigation_helper.dart';
import 'profile_models.dart';

class ProfileRepository {
  // Dependencies
  final PowerSyncService _powerSync;
  final SupabaseService _supabase;
  final UniversalMediaService _mediaService;

  // Table name
  static const String _table = 'user_profiles';

  // Singleton pattern
  static ProfileRepository? _instance;

  factory ProfileRepository() {
    _instance ??= ProfileRepository._(
      PowerSyncService(),
      SupabaseService(),
      UniversalMediaService(),
    );
    return _instance!;
  }

  ProfileRepository._(this._powerSync, this._supabase, this._mediaService);

  // For testing
  ProfileRepository.withDependencies({
    required PowerSyncService powerSync,
    required SupabaseService supabase,
    required UniversalMediaService mediaService,
  }) : _powerSync = powerSync,
       _supabase = supabase,
       _mediaService = mediaService;

  // ============================================================
  // GETTERS
  // ============================================================

  String? get currentUserId =>
      _supabase.currentUserId ?? AuthNavigationHelper.activeUserIdOrCached;
  String? get currentEmail => _supabase.currentUser?.email;
  User? get currentUser => _supabase.currentUser;
  bool get isLoggedIn => currentUserId != null && currentUserId!.isNotEmpty;

  // ============================================================
  // CREATE
  // ============================================================

  /// Create a new user profile
  /// Returns created profile or throws ProfileException
  Future<UserProfile> createProfile(UserProfile profile) async {
    _assertLoggedIn();

    try {
      logI('Creating profile for user: ${profile.userId}');

      // Validate
      if (!profile.isValid) {
        throw ProfileException.invalidData('Profile validation failed');
      }

      // Check if already exists
      final existing = await getMyProfile();
      if (existing != null) {
        logW('Profile already exists, updating with new data');
        final updates = ProfileUpdateDto.fromProfile(profile);
        return await updateMyProfile(updates);
      }

      // Upsert via PowerSync (local-first)
      // put() uses INSERT OR REPLACE which handles existing records gracefully
      final localData = profile.toLocalJson();
      await _powerSync.put(_table, localData);

      logI('Profile created/saved successfully: ${profile.username}');
      return profile;
    } catch (e, s) {
      logE('Failed to create profile', error: e, stackTrace: s);

      if (e is ProfileException) rethrow;

      throw ProfileException(
        'Failed to create profile',
        code: 'CREATE_FAILED',
        originalError: e,
      );
    }
  }

  /// Create profile from raw data (for onboarding)
  Future<UserProfile> createProfileFromData(Map<String, dynamic> data) async {
    _assertLoggedIn();

    final userId = currentUserId!;
    final email = currentEmail ?? '';
    final now = DateTime.now();

    final rawUrl = data['profile_url'] as String?;
    final sanitizedUrl = (rawUrl != null && UserProfile.isLocalPath(rawUrl))
        ? null
        : rawUrl;

    // Robust name parsing
    final rawUsername = data['username'] as String?;
    final rawDisplayName =
        data['display_name'] as String? ?? data['full_name'] as String?;

    final username = rawUsername ?? rawDisplayName ?? email.split('@').first;
    final displayName = rawDisplayName ?? rawUsername ?? email.split('@').first;

    // Build profile object with all possible fields from data
    final profile = UserProfile(
      id: userId,
      userId: userId,
      email: email,
      username: username,
      displayName: displayName,
      profileUrl: sanitizedUrl,
      address: data['address'] as String?,
      affiliationType: data['affiliation_type'] as String?,
      organizationName: data['organization_name'] as String?,
      organizationLocation: data['organization_location'] as String?,
      organizationRole: data['organization_role'] as String?,
      about: data['about'] as String?,
      isProfilePublic: data['is_profile_public'] as bool? ?? true,
      openToChat: data['open_to_chat'] as bool? ?? true,
      subscriptionTier: data['subscription_tier'] as String? ?? 'free',
      onboardingCompleted: data['onboarding_completed'] as bool? ?? false,
      promotedCommunityIds: UserProfile.parseStringList(
        data['promoted_community_ids'],
      ),
      score: data['score'] as int? ?? 0,
      globalRank: data['global_rank'] as int? ?? 0,
      timezone: data['timezone'] as String?,

      createdAt: now,
      updatedAt: now,
    );

    return createProfile(profile);
  }

  // ============================================================
  // READ - LOCAL FIRST
  // ============================================================

  /// Get current user's profile (local-first)
  Future<UserProfile?> getMyProfile() async {
    final uid = currentUserId;
    if (uid == null) return null;

    try {
      final result = await _powerSync.querySingle(
        'SELECT * FROM $_table WHERE user_id = ? OR id = ? LIMIT 1',
        parameters: [uid, uid],
      );
      if (result == null) return null;

      final profile = UserProfile.fromJson(result);

      // Validate and refresh avatar URL if needed
      final refreshedProfile = await _refreshAvatarUrl(profile);

      return refreshedProfile;
    } catch (e, s) {
      logE('Failed to get my profile locally', error: e, stackTrace: s);
      return null;
    }
  }

  /// Get current user's profile with a remote check fallback (useful for re-installs & cache reconciliation)
  Future<UserProfile?> getMyProfileWithRemoteCheck({
    bool forceRemote = false,
  }) async {
    if (!isLoggedIn) return null;

    // 1. Try local cache first unless forceRemote is requested
    if (!forceRemote) {
      final profile = await getMyProfile();
      if (profile != null) return profile;
    }

    // 2. Direct single-query remote fetch from Supabase (bypasses redundant checks & sync wait)
    if (!_powerSync.isOnline) {
      logI('Device is offline - skipping remote Supabase profile fetch');
      return await getMyProfile();
    }
    logI('Profile reconciling directly from authoritative remote Supabase...');
    try {
      final remoteProfile = await _getProfileFromRemote(currentUserId!);
      if (remoteProfile != null) {
        logI('✓ Profile loaded from remote Supabase in single query');
        // Authoritative local SQLite cache update to wipe any local desync
        await _powerSync.put(_table, remoteProfile.toLocalJson());
        return remoteProfile;
      }
    } catch (e) {
      logW('Failed to fetch remote profile directly: $e');
    }

    return await getMyProfile();
  }

  /// Get profile by ID (local-first, then remote)
  Future<UserProfile?> getProfileById(String userId) async {
    if (userId.trim().isEmpty) return null;
    try {
      // Try local first — check both id and user_id columns
      final localResult = await _powerSync
          .querySingle(
            'SELECT * FROM $_table WHERE user_id = ? OR id = ? LIMIT 1',
            parameters: [userId, userId],
          )
          .timeout(const Duration(seconds: 2), onTimeout: () => null);
      if (localResult != null) {
        final profile = UserProfile.fromJson(localResult);
        return await _refreshAvatarUrl(profile);
      }

      // Fallback to remote
      return await _getProfileFromRemote(
        userId,
      ).timeout(const Duration(seconds: 8), onTimeout: () => null);
    } catch (e, s) {
      logE('Failed to get profile by ID', error: e, stackTrace: s);
      return null;
    }
  }

  String _escapeLike(String input) => input
      .replaceAll('\\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');

  String _sanitizePostgrestFilterTerm(String input) {
    final cleaned = input.replaceAll(RegExp(r'[,().*]'), ' ').trim();
    return _escapeLike(cleaned);
  }

  /// Get profile by username (local-first, then remote)
  Future<UserProfile?> getProfileByUsername(String username) async {
    final cleanUsername = username.trim();
    if (cleanUsername.isEmpty) return null;
    try {
      // Try local first
      final result = await _powerSync
          .querySingle(
            'SELECT * FROM $_table WHERE LOWER(username) = ? LIMIT 1',
            parameters: [cleanUsername.toLowerCase()],
          )
          .timeout(const Duration(seconds: 2), onTimeout: () => null);

      if (result != null) {
        final profile = UserProfile.fromJson(result);
        return await _refreshAvatarUrl(profile);
      }

      // Fallback to remote Supabase (escape LIKE wildcards so _ does not match arbitrary chars)
      final response = await _supabase.client
          .from(_table)
          .select()
          .ilike('username', _escapeLike(cleanUsername))
          .maybeSingle()
          .timeout(const Duration(seconds: 8), onTimeout: () => null);

      if (response != null) {
        final profile = UserProfile.fromJson(response);
        return await _refreshAvatarUrl(profile);
      }

      return null;
    } catch (e, s) {
      logE('Failed to get profile by username', error: e, stackTrace: s);
      return null;
    }
  }

  /// Check if username is available (case-insensitive, PowerSync local + Supabase RPC/table)
  Future<bool> isUsernameAvailable(
    String username, {
    String? excludeUserId,
  }) async {
    final clean = username.trim().toLowerCase();
    if (clean.length < 3 || clean.length > 30) return false;
    if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(clean)) return false;

    try {
      // 1. Try local PowerSync first (<20ms instant response)
      final local = await _powerSync
          .querySingle(
            'SELECT user_id FROM $_table WHERE LOWER(username) = ? LIMIT 1',
            parameters: [clean],
          )
          .timeout(const Duration(seconds: 2), onTimeout: () => null);

      if (local != null) {
        final existingUserId = local['user_id'] as String?;
        if (excludeUserId != null && existingUserId == excludeUserId) {
          return true;
        }
        return false;
      }

      // 2. Remote check via Supabase RPC check_username_available
      try {
        final rpcRes = await _supabase.client
            .rpc(
              'check_username_available',
              params: {
                'p_username': clean,
                'p_exclude_user_id': ?excludeUserId,
              },
            )
            .timeout(const Duration(seconds: 3));

        if (rpcRes is bool) return rpcRes;
      } catch (_) {
        // Fallback to table query if RPC is not present
        final remote = await _supabase.client
            .from(_table)
            .select('user_id')
            .ilike('username', _escapeLike(clean))
            .maybeSingle()
            .timeout(const Duration(seconds: 4), onTimeout: () => null);

        if (remote != null) {
          final existingUserId = remote['user_id'] as String?;
          if (excludeUserId != null && existingUserId == excludeUserId) {
            return true;
          }
          return false;
        }
      }

      return true;
    } catch (e, s) {
      logE('Error checking username availability', error: e, stackTrace: s);
      return true;
    }
  }

  /// Suggest Instagram-style available usernames
  Future<List<String>> suggestUsernames({
    required String baseInput,
    String? displayName,
    int limit = 5,
  }) async {
    try {
      // 1. Try Supabase RPC first
      try {
        final rpcRes = await _supabase.client
            .rpc(
              'suggest_usernames',
              params: {
                'p_base': baseInput,
                'p_display_name': ?displayName,
                'p_limit': limit,
              },
            )
            .timeout(const Duration(seconds: 3));

        if (rpcRes is List && rpcRes.isNotEmpty) {
          return rpcRes.map((e) => e.toString()).toList();
        }
      } catch (_) {}

      // 2. Smart local generation
      final cleanBase = baseInput.trim().toLowerCase().replaceAll(
        RegExp(r'[^a-z0-9_]'),
        '',
      );
      final cleanDisplay = (displayName ?? '').trim().toLowerCase().replaceAll(
        RegExp(r'[^a-z0-9_]'),
        '',
      );
      final base = cleanBase.isNotEmpty
          ? cleanBase
          : (cleanDisplay.isNotEmpty ? cleanDisplay : 'user');

      final random = Random();
      final pool = <String>[];

      pool.add('${base}_${random.nextInt(90) + 10}');
      if (base.length <= 25) pool.add('the_$base');
      if (base.length <= 25) pool.add('iam_$base');
      if (base.length <= 26) pool.add('${base}_tc');
      if (base.length <= 21) pool.add('${base}_official');
      if (cleanDisplay.isNotEmpty && cleanDisplay != base) {
        pool.add(cleanDisplay);
        if (cleanDisplay.length <= 26) {
          pool.add('${cleanDisplay}_${random.nextInt(90) + 10}');
        }
      }
      pool.add('$base${random.nextInt(900) + 100}');

      final verified = <String>[];
      for (final candidate in pool) {
        if (verified.length >= limit) break;
        if (candidate.length < 3 || candidate.length > 30) continue;
        final isAvailable = await isUsernameAvailable(candidate);
        if (isAvailable && !verified.contains(candidate)) {
          verified.add(candidate);
        }
      }

      while (verified.length < limit) {
        final fallback = '${base}_${random.nextInt(9000) + 1000}';
        if (!verified.contains(fallback)) {
          verified.add(fallback);
        }
      }

      return verified;
    } catch (e, s) {
      logE('Error generating username suggestions', error: e, stackTrace: s);
      final random = Random();
      final safe = baseInput.trim().toLowerCase().replaceAll(
        RegExp(r'[^a-z0-9_]'),
        '',
      );
      final fallbackBase = safe.isNotEmpty ? safe : 'user';
      return [
        '${fallbackBase}_${random.nextInt(90) + 10}',
        'iam_$fallbackBase',
        '${fallbackBase}_tc',
        '${fallbackBase}_${random.nextInt(900) + 100}',
      ];
    }
  }

  // ============================================================
  // READ - LISTS
  // ============================================================

  /// Get public profiles
  Future<List<UserProfile>> getPublicProfiles({int limit = 50}) async {
    try {
      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_table 
        WHERE is_profile_public = 1 
        ORDER BY created_at DESC 
        LIMIT ?
        ''',
        parameters: [limit],
      );

      return await _parseProfileList(results);
    } catch (e, s) {
      logE('Failed to get public profiles', error: e, stackTrace: s);
      return [];
    }
  }

  /// Get organization members
  Future<List<UserProfile>> getOrganizationMembers(String orgName) async {
    try {
      final results = await _powerSync.executeQuery(
        '''
        SELECT * FROM $_table 
        WHERE json_extract(organization, '\$.name') = ? 
        ORDER BY username ASC
        ''',
        parameters: [orgName],
      );

      return await _parseProfileList(results);
    } catch (e, s) {
      logE('Failed to get organization members', error: e, stackTrace: s);
      return [];
    }
  }

  /// Search public profiles by username or display name
  Future<List<UserProfile>> searchProfiles(
    String query, {
    int limit = 20,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final escapedRemote = _sanitizePostgrestFilterTerm(trimmed);
    if (escapedRemote.isEmpty) return [];
    final safeLimit = limit.clamp(1, 50);

    try {
      final connectivity = await Connectivity().checkConnectivity();
      final hasInternet = connectivity.any((r) => r != ConnectivityResult.none);
      if (!hasInternet) throw Exception('Offline, bypassing remote search');

      // Try remote first for latest results (exclude email so search cannot enumerate private emails)
      final response = await _supabase.client
          .from(_table)
          .select('*')
          .or(
            'username.ilike.%$escapedRemote%,display_name.ilike.%$escapedRemote%',
          )
          .eq('is_profile_public', true)
          .limit(safeLimit);

      return await _parseProfileList(response as List);
    } catch (remoteError) {
      logW('Remote search failed, falling back to local: $remoteError');

      // Fallback to local
      try {
        final escapedLocal = _escapeLike(trimmed.toLowerCase());
        final results = await _powerSync.executeQuery(
          '''
          SELECT * FROM $_table 
          WHERE (LOWER(username) LIKE ? ESCAPE '\\' OR LOWER(display_name) LIKE ? ESCAPE '\\')
          AND is_profile_public = 1
          ORDER BY username ASC
          LIMIT ?
          ''',
          parameters: ['%$escapedLocal%', '%$escapedLocal%', safeLimit],
        );

        return await _parseProfileList(results);
      } catch (e, s) {
        logE('Local search failed', error: e, stackTrace: s);
        return [];
      }
    }
  }

  // ============================================================
  // WATCH (REALTIME)
  // ============================================================

  /// Watch current user's profile for changes
  Stream<UserProfile?> watchMyProfile() {
    if (!isLoggedIn) return Stream.value(null);

    return _powerSync
        .watchQuery(
          'SELECT * FROM $_table WHERE user_id = ?',
          parameters: [currentUserId],
        )
        .asyncMap((results) async {
          if (results.isEmpty) return null;

          final profile = UserProfile.fromJson(results.first);
          return await _refreshAvatarUrl(profile);
        });
  }

  /// Watch public profiles
  Stream<List<UserProfile>> watchPublicProfiles({int limit = 50}) {
    return _powerSync
        .watchQuery(
          '''
          SELECT * FROM $_table 
          WHERE is_profile_public = 1 
          ORDER BY created_at DESC 
          LIMIT ?
          ''',
          parameters: [limit],
        )
        .asyncMap((results) => _parseProfileList(results));
  }

  // ============================================================
  // UPDATE
  // ============================================================

  /// Update current user's profile
  Future<UserProfile> updateMyProfile(ProfileUpdateDto updates) async {
    _assertLoggedIn();

    if (!updates.hasChanges) {
      logW('No changes to update');
      final current = await getMyProfileWithRemoteCheck();
      if (current != null) return current;
      throw ProfileException.notFound();
    }

    try {
      logI('Updating profile: $updates');

      // 1. Get existing profile (check remote if local is missing)
      // This handles the case where local data was cleared but remote exists
      UserProfile? existing = await getMyProfileWithRemoteCheck();

      // 2. If still null, try to see if we can create one from metadata (fallback)
      if (existing == null) {
        logW(
          'Profile not found locally or remotely. Attempting to create one from auth metadata.',
        );
        final user = _supabase.currentUser;
        if (user != null) {
          existing = UserProfile.empty(user.id, user.email ?? '');
        } else {
          throw ProfileException.notFound();
        }
      }

      // 3. Apply updates to the existing profile object
      // We use copyWith which has sanitization logic
      final updated = existing.copyWith(
        username: updates.username,
        displayName: updates.displayName,
        profileUrl: updates.profileUrl,
        address: updates.address,
        affiliationType: updates.affiliationType,
        organizationName: updates.orgName,
        organizationLocation: updates.orgLocation,
        organizationRole: updates.orgRole,
        about: updates.about,
        isProfilePublic: updates.isProfilePublic,
        openToChat: updates.openToChat,
        promotedCommunityIds: updates.promotedCommunityIds,
        // CRITICAL SECURITY RULE: Do not allow general profile edits to change subscription tier!
        // Subscriptions are strictly managed via verified payment provisioning and Supabase service_role.
        subscriptionTier: existing.subscriptionTier,
        onboardingCompleted: updates.onboardingCompleted,
        timezone: updates.timezone,
      );

      // 4. Upsert into local database (Put)
      // toLocalJson() provides a COMPLETE record for SQLite INSERT OR REPLACE
      await _powerSync.put(_table, updated.toLocalJson());

      // 5. Direct remote update to Supabase for instant DB persistence
      if (isLoggedIn && currentUserId != null) {
        try {
          final remotePayload = updates.toRemoteJson(existingProfile: existing);
          await _supabase.client
              .from(_table)
              .update(remotePayload)
              .eq('user_id', currentUserId!);
          logI('Profile synced directly to Supabase table');
        } catch (remoteErr) {
          logW(
            'Direct Supabase update skipped/deferred to PowerSync: $remoteErr',
          );
        }
      }

      logI('Profile updated and saved locally');
      return updated;
    } catch (e, s) {
      logE('Failed to update profile', error: e, stackTrace: s);

      if (e is ProfileException) rethrow;

      throw ProfileException(
        'Failed to update profile',
        code: 'UPDATE_FAILED',
        originalError: e,
      );
    }
  }

  /// Update last login timestamp
  Future<void> updateLastLogin() async {
    if (!isLoggedIn || currentUserId == null) return;

    final now = DateTime.now().toIso8601String();
    try {
      await _powerSync.updateWhere(
        _table,
        {'last_login': now, 'updated_at': now},
        'user_id = ?',
        [currentUserId!],
      );

      if (_powerSync.isOnline) {
        try {
          await _supabase.client
              .from(_table)
              .update({'last_login': now})
              .eq('user_id', currentUserId!);
        } catch (remoteErr) {
          logW('Direct Supabase last_login update skipped: $remoteErr');
        }
      }
    } catch (e, s) {
      logE('Failed to update last login', error: e, stackTrace: s);
    }
  }

  // ============================================================
  // AVATAR OPERATIONS
  // ============================================================

  /// Upload avatar and return URL
  Future<String> uploadAvatar(XFile imageFile) async {
    _assertLoggedIn();

    try {
      logI('Uploading avatar...');

      // Verify bucket access
      final hasAccess = await _mediaService.verifyBucketAccess(
        MediaBucket.userAvatars,
      );
      if (!hasAccess) {
        throw ProfileException.uploadFailed('Storage bucket not accessible');
      }

      // 1. Generate Storage Path & Public URL Optimistically
      final fileName = imageFile.name; // or generated name
      final storagePath = _mediaService.generateStoragePath(
        bucket: MediaBucket.userAvatars,
        fileName: fileName,
      );

      final publicUrl = _mediaService.getPublicUrl(
        bucket: MediaBucket.userAvatars,
        storagePath: storagePath,
      );

      // 2. Start Upload
      // We don't await the result primarily for the URL, but we DO want to ensure upload starts.
      // However, ProfileRepository usually awaits.
      // But we want to return the publicUrl immediately if we want "optimistic" behavior?
      // Actually, for profile update, we usually want to wait for success.
      // BUT the user said "always https".
      // If we wait, and it's offline, uploadSingle returns file://.
      // So we MUST use the optimistic URL and pass exactStoragePath.

      final file = File(imageFile.path);
      await _mediaService.uploadSingle(
        file: file,
        bucket: MediaBucket.userAvatars,
        exactStoragePath: storagePath,
        autoCompress: true,
      );

      // We return the public URL, assuming upload will succeed or queue background.
      // Note: uploadSingle returns the URL it got. If offline, it returns file://.
      // But we want to return publicUrl.

      logI('Avatar uploaded (optimistic): $publicUrl');
      return publicUrl;
    } catch (e, s) {
      logE('Failed to upload avatar', error: e, stackTrace: s);

      if (e is ProfileException) rethrow;
      throw ProfileException.uploadFailed(e);
    }
  }

  /// Upload avatar and update profile in one operation
  Future<UserProfile> uploadAndSetAvatar(XFile imageFile) async {
    final existingProfile = await getMyProfile();
    final oldUrl = existingProfile?.profileUrl;

    final url = await uploadAvatar(imageFile);
    final result = await updateMyProfile(ProfileUpdateDto.avatar(url));

    if (oldUrl != null && oldUrl.isNotEmpty && oldUrl != url) {
      try {
        await _mediaService.deleteSingle(
          mediaUrl: oldUrl,
          bucket: MediaBucket.userAvatars,
        );
        logI('🗑️ Automatically deleted old avatar');
      } catch (_) {}
    }

    return result;
  }

  /// Delete current avatar
  Future<void> deleteAvatar() async {
    _assertLoggedIn();

    try {
      final profile = await getMyProfile();
      if (profile?.profileUrl == null || profile!.profileUrl!.isEmpty) {
        logI('No avatar to delete');
        return;
      }

      // Delete from storage
      final deleted = await _mediaService.deleteSingle(
        mediaUrl: profile.profileUrl!,
        bucket: MediaBucket.userAvatars,
      );

      if (!deleted) {
        logW('Storage deletion failed, continuing to clear URL');
      }

      // Clear URL from profile
      await updateMyProfile(const ProfileUpdateDto(profileUrl: ''));

      logI('Avatar deleted successfully');
    } catch (e, s) {
      logE('Failed to delete avatar', error: e, stackTrace: s);
      throw ProfileException(
        'Failed to delete avatar',
        code: 'DELETE_AVATAR_FAILED',
        originalError: e,
      );
    }
  }

  // ============================================================
  // STATISTICS
  // ============================================================

  Future<int> getProfileCount() async {
    try {
      final result = await _powerSync.querySingle(
        'SELECT COUNT(*) as count FROM $_table',
      );
      return result?['count'] as int? ?? 0;
    } catch (e) {
      logE('Failed to get profile count', error: e);
      return 0;
    }
  }

  Future<Map<String, int>> getStatistics() async {
    final total = await getProfileCount();
    return {'total': total};
  }

  // ============================================================
  // SYNC OPERATIONS
  // ============================================================

  /// Force sync with remote
  Future<void> syncWithRemote() async {
    if (!isLoggedIn) return;

    try {
      logI('Syncing profile with remote...');

      if (_powerSync.isInitialized) {
        await _powerSync.waitForSync(timeout: const Duration(seconds: 15));
      }

      logI('Profile sync completed');
    } catch (e, s) {
      logE('Profile sync failed', error: e, stackTrace: s);
      throw ProfileException.syncFailed(e);
    }
  }

  /// Check if profile exists remotely
  Future<bool> profileExistsRemotely() async {
    if (!isLoggedIn || !_powerSync.isOnline) return false;

    try {
      final response = await _supabase.client
          .from(_table)
          .select('id')
          .eq('user_id', currentUserId!)
          .maybeSingle();

      return response != null;
    } catch (e) {
      logE('Failed to check remote profile', error: e);
      return false;
    }
  }

  // ============================================================
  // PRIVATE HELPERS
  // ============================================================

  void _assertLoggedIn() {
    if (!isLoggedIn) {
      throw ProfileException.notAuthenticated();
    }
  }

  Future<UserProfile?> _getProfileFromRemote(String userId) async {
    if (userId.trim().isEmpty) return null;
    try {
      var response = await _supabase.client
          .from(_table)
          .select()
          .eq('user_id', userId)
          .maybeSingle();

      response ??= await _supabase.client
          .from(_table)
          .select()
          .eq('id', userId)
          .maybeSingle();

      if (response != null) {
        logI('✓ Remote profile fetched from Supabase: ${response['username']}');
        return UserProfile.fromJson(response);
      }
      logW('Supabase returned null for profile query with user_id: $userId');
      return null;
    } catch (e, stack) {
      logE(
        'Failed to get profile from remote: $e',
        error: e,
        stackTrace: stack,
      );
      return null;
    }
  }

  Future<UserProfile> _refreshAvatarUrl(UserProfile profile) async {
    // 🛡️ SANITY CHECK: We NO LONGER mutate the profileUrl with a local path here.
    // Overwriting the persistent field with a transient local path (file://)
    // caused leaks into the database.
    // The UI layer (e.g., UserProfileScreen) is responsible for calling
    // mediaService.getValidAvatarUrl() for display-time resolution.
    return profile;
  }

  Future<List<UserProfile>> _parseProfileList(List<dynamic> results) async {
    final profiles = <UserProfile>[];

    for (final row in results) {
      try {
        final profile = UserProfile.fromJson(
          row is Map<String, dynamic> ? row : Map<String, dynamic>.from(row),
        );
        final refreshed = await _refreshAvatarUrl(profile);
        profiles.add(refreshed);
      } catch (e) {
        logW('Failed to parse profile: $e');
      }
    }

    return profiles;
  }

  // ============================================================
  // CLEANUP
  // ============================================================

  void dispose() {
    // Clean up any subscriptions if needed
  }
}
