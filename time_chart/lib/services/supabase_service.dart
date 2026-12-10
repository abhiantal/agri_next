// lib/services/supabase_service.dart
import 'dart:async';
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/logger.dart';
import '../config/env_config.dart';

/// Singleton Supabase service wrapper for database, auth, storage, and realtime.
class SupabaseService {
  static SupabaseService? _instance;

  factory SupabaseService() {
    _instance ??= SupabaseService._internal();
    return _instance!;
  }

  SupabaseService._internal();

  static SupabaseService get instance {
    if (_instance == null) {
      throw Exception(
        'SupabaseService not initialized. Call SupabaseService().initialize() first.',
      );
    }
    return _instance!;
  }

  late SupabaseClient _client;
  bool _isInitialized = false;
  Completer<void>? _initCompleter;

  static Completer<({Session? session, Object? error})>? _inflightRefresh;

  /// Returns `true` when [error] indicates an expired or invalid Realtime JWT.
  static bool isJwtExpiredError(Object? error) {
    if (error == null) return false;
    final msg = error.toString().toLowerCase();
    return msg.contains('invalidjwttoken') ||
        msg.contains('token has expired') ||
        (msg.contains('jwt') && msg.contains('expired'));
  }

  /// Returns `true` when [error] indicates a permanent server/table Realtime
  /// configuration mismatch (e.g. table missing from `supabase_realtime`).
  static bool isNonRetryableRealtimeError(Object? error) {
    if (error == null) return false;
    final msg = error.toString().toLowerCase();
    return msg.contains(
          'unable to subscribe to changes with given parameters',
        ) ||
        msg.contains('please check realtime is enabled') ||
        msg.contains('realtime is not enabled') ||
        msg.contains('not in publication');
  }

  /// Returns `true` when [session] is already expired or expires within [buffer].
  static bool isSessionExpiringSoon(
    Session? session, {
    Duration buffer = const Duration(seconds: 30),
  }) {
    if (session == null) return false;
    if (session.isExpired) return true;
    final expiresAt = session.expiresAt;
    if (expiresAt == null) return false;
    final expiryTime = DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000);
    return expiryTime.isBefore(DateTime.now().add(buffer));
  }

  /// Safely synchronizes [token] with `client.realtime`, ignoring stale token format errors.
  static Future<void> syncRealtimeAuthToken(
    SupabaseClient client,
    String? token,
  ) async {
    if (token == null || token.isEmpty) return;
    try {
      await client.realtime.setAuth(token);
    } on FormatException catch (e) {
      if (!isJwtExpiredError(e)) {
        logW('⚠️ Realtime setAuth format notice: $e');
      }
    } catch (e) {
      logW('⚠️ Realtime setAuth sync notice: $e');
    }
  }

  /// Coalesces concurrent `auth.refreshSession()` calls across services so an
  /// expired cold-start token only triggers a single refresh-token rotation.
  static Future<({Session? session, Object? error})> refreshSessionLocked(
    SupabaseClient client, {
    bool forceRefresh = false,
    Duration expiryBuffer = const Duration(seconds: 30),
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final existing = client.auth.currentSession;
    if (existing == null && !forceRefresh) {
      return (session: null, error: null);
    }

    if (!forceRefresh &&
        existing != null &&
        !isSessionExpiringSoon(existing, buffer: expiryBuffer)) {
      await syncRealtimeAuthToken(client, existing.accessToken);
      return (session: existing, error: null);
    }

    final inflight = _inflightRefresh;
    if (inflight != null && !inflight.isCompleted) {
      return inflight.future;
    }

    final completer = Completer<({Session? session, Object? error})>();
    _inflightRefresh = completer;

    try {
      final response = await client.auth.refreshSession().timeout(timeout);
      final refreshed = response.session ?? client.auth.currentSession;
      if (refreshed != null && !refreshed.isExpired) {
        await syncRealtimeAuthToken(client, refreshed.accessToken);
      }
      final result = (session: refreshed, error: null);
      if (!completer.isCompleted) completer.complete(result);
      return result;
    } catch (e) {
      final current = client.auth.currentSession;
      if (current != null && !current.isExpired) {
        await syncRealtimeAuthToken(client, current.accessToken);
      }
      final result = (session: current, error: e);
      if (!completer.isCompleted) completer.complete(result);
      return result;
    } finally {
      if (identical(_inflightRefresh, completer)) {
        _inflightRefresh = null;
      }
    }
  }

  /// Ensures `client.auth.currentSession` is fresh and synced to Realtime before
  /// subscribing to authenticated channels. Returns `false` if session remains expired.
  static Future<bool> ensureFreshRealtimeSession(
    SupabaseClient client, {
    bool forceRefresh = false,
  }) async {
    final current = client.auth.currentSession;
    if (current == null && !forceRefresh) return false;
    final res = await refreshSessionLocked(client, forceRefresh: forceRefresh);
    final session = res.session;
    return session != null && !session.isExpired;
  }

  bool get isInitialized => _isInitialized;

  /// Returns the Supabase client if initialized, or `null` during early startup.
  SupabaseClient? get tryClient {
    if (_isInitialized) return _client;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  SupabaseClient get client {
    if (!_isInitialized) {
      try {
        return Supabase.instance.client;
      } catch (_) {
        throw Exception('Supabase not initialized. Call initialize() first.');
      }
    }
    return _client;
  }

  // Auth getters
  String? get currentUserId =>
      _isInitialized ? Supabase.instance.client.auth.currentUser?.id : null;
  bool get isAuthenticated =>
      _isInitialized && Supabase.instance.client.auth.currentUser != null;
  Session? get currentSession =>
      _isInitialized ? _client.auth.currentSession : null;
  User? get currentUser =>
      _isInitialized ? Supabase.instance.client.auth.currentUser : null;

  // Initialization
  Future<void> initialize() async {
    if (_isInitialized) return;
    if (_initCompleter != null) {
      return _initCompleter!.future;
    }
    _initCompleter = Completer<void>();
    _initCompleter!.future
        .ignore(); // Prevent unhandled zone exception if completeError is invoked

    try {
      try {
        _client = Supabase.instance.client;
        _isInitialized = true;
        if (!(_initCompleter?.isCompleted ?? true)) {
          _initCompleter?.complete();
        }
        return;
      } catch (_) {}

      // Ensure environment configuration is fully loaded before inspecting keys
      await EnvConfig.load();

      final supabaseUrl = EnvConfig.supabaseUrl;
      final supabaseAnonKey = EnvConfig.supabaseAnonKey;

      if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
        throw Exception(
          'Invalid Supabase environment configuration: URL or AnonKey missing',
        );
      }

      await Supabase.initialize(
        url: supabaseUrl,
        publishableKey: supabaseAnonKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          autoRefreshToken: true,
        ),
      );

      _client = Supabase.instance.client;
      _isInitialized = true;
      if (!(_initCompleter?.isCompleted ?? true)) {
        _initCompleter?.complete();
      }

      logD('✓ Supabase initialized successfully');
      logD('User ID: ${currentUserId ?? "Not logged in"}');
    } catch (error, stackTrace) {
      // Check if it's a network error during initialization (likely session recovery)
      if (error.toString().contains('Failed host lookup') ||
          error.toString().contains('SocketException') ||
          error.toString().contains('AuthRetryableFetchException')) {
        logW(
          '⚠️ Network error during Supabase initialization (offline mode likely)',
        );

        // Attempt to recover instance if possible
        try {
          _client = Supabase.instance.client;
          _isInitialized = true;
          logI('✓ Supabase instance recovered despite network error');
          if (!(_initCompleter?.isCompleted ?? true)) {
            _initCompleter?.complete();
          }
          return;
        } catch (e) {
          logE('❌ Critical: Supabase instance not available', error: e);
          if (!(_initCompleter?.isCompleted ?? true)) {
            _initCompleter?.completeError(e);
          }
          _initCompleter = null;
          rethrow;
        }
      } else {
        logE(
          'Supabase Initialization Error',
          error: error,
          stackTrace: stackTrace,
        );
        if (!(_initCompleter?.isCompleted ?? true)) {
          _initCompleter?.completeError(error);
        }
        _initCompleter = null;
        rethrow;
      }
    }
  }

  // Auth methods
  Future<AuthResponse> signUpWithPassword({
    required String email,
    required String password,
  }) async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      final response = await _client.auth
          .signUp(email: email, password: password)
          .timeout(const Duration(seconds: 20));
      logD('✓ Sign up successful');
      return response;
    } catch (error, stackTrace) {
      logE('Sign up error', error: error, stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      final response = await _client.auth
          .signInWithPassword(email: email, password: password)
          .timeout(const Duration(seconds: 20));
      logD('✓ Sign in successful');
      return response;
    } catch (error, stackTrace) {
      logE('Sign in error', error: error, stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<void> signOut() async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      await _client.auth.signOut();
      logD('✓ Signed out successfully');
    } catch (error, stackTrace) {
      logE('Sign out error', error: error, stackTrace: stackTrace);
      rethrow;
    }
  }

  Stream<AuthState> get authStateChanges {
    if (!_isInitialized) throw Exception('Supabase not initialized');
    return _client.auth.onAuthStateChange;
  }

  // Storage methods
  Future<String> uploadFile({
    required String bucket,
    required String path,
    required Uint8List fileBytes,
    required String contentType,
  }) async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      await _client.storage
          .from(bucket)
          .uploadBinary(
            path,
            fileBytes,
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );

      // Always use signed URL for private buckets
      final url = await getFileUrl(bucket: bucket, path: path);
      logD('✓ File uploaded: $path');
      return url;
    } catch (error, stackTrace) {
      logE('Upload file error', error: error, stackTrace: stackTrace);
      rethrow;
    }
  }

  // Renamed from getFilePublicUrl and made async
  Future<String> getFileUrl({
    required String bucket,
    required String path,
  }) async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      // Always use signed URL with 1 year expiry
      return await _client.storage
          .from(bucket)
          .createSignedUrl(path, 60 * 60 * 24 * 365);
    } catch (error, stackTrace) {
      logE('Get file URL error', error: error, stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<void> deleteFile({
    required String bucket,
    required String path,
  }) async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      await _client.storage.from(bucket).remove([path]);
      logD('✓ File deleted: $path');
    } catch (error, stackTrace) {
      logE('Delete file error', error: error, stackTrace: stackTrace);
      rethrow;
    }
  }

  /// Wipes all user storage across all app buckets.
  /// If [includeProfile] is false, 'user-avatars' is skipped.
  Future<void> wipeAllUserStorage({bool includeProfile = false}) async {
    if (!_isInitialized) return;
    final userId = currentUserId;
    if (userId == null) return;

    final bucketsToWipe = [
      'bucket-media',
      'daily-task-media',
      'weekly-task-media',
      'long-goals-media',
      'social-media',
      'chat-media',
      'diary-media',
      'notes-media',
    ];
    if (includeProfile) {
      bucketsToWipe.add('user-avatars');
    }

    // Wipe all buckets in parallel.
    await Future.wait(
      bucketsToWipe.map((bucket) async {
        await _wipeFolderRecursively(bucket, userId);
      }),
    ).timeout(const Duration(seconds: 30), onTimeout: () => []);
  }

  /// Helper to recursively walk through sub-folders and delete all files inside a bucket path
  Future<void> _wipeFolderRecursively(
    String bucket,
    String path, {
    int depth = 0,
  }) async {
    if (depth >= 10) {
      logW('Max storage wipe recursion depth reached for $bucket/$path');
      return;
    }
    try {
      // List all items (files and folders) at this path
      final items = await _client.storage
          .from(bucket)
          .list(path: path, searchOptions: const SearchOptions(limit: 1000))
          .timeout(const Duration(seconds: 15));

      if (items.isEmpty) return;

      final List<String> filesToDelete = [];

      for (final item in items) {
        // In Supabase, folders returned by list() typically have a null ID.
        // If it's a folder (id is null or empty string), recursively dig into it.
        if (item.id == null || item.id!.isEmpty) {
          await _wipeFolderRecursively(
            bucket,
            '$path/${item.name}',
            depth: depth + 1,
          );
        } else {
          // It's a file, mark it for deletion
          filesToDelete.add('$path/${item.name}');
        }
      }

      // Delete all files in this directory in one bulk API call
      if (filesToDelete.isNotEmpty) {
        await _client.storage.from(bucket).remove(filesToDelete);
        logD('✓ Wiped ${filesToDelete.length} files from $bucket/$path');
      }
    } catch (e) {
      logW('⚠️ Storage wipe skip for $bucket/$path: $e');
    }
  }

  // Database methods
  Future<List<Map<String, dynamic>>> query({
    required String table,
    String select = '*',
    Map<String, dynamic>? filters,
    int? limit = 200,
  }) async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      var query = _client.from(table).select(select);
      filters?.forEach((key, value) {
        query = query.eq(key, value);
      });

      final data = (limit != null && limit > 0)
          ? await query.limit(limit)
          : await query;
      return List<Map<String, dynamic>>.from(data as List);
    } catch (error, stackTrace) {
      logE('Query error', error: error, stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> insert({
    required String table,
    required Map<String, dynamic> data,
  }) async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      final response = await _client.from(table).insert(data).select().single();
      logD('✓ Data inserted into $table');
      return Map<String, dynamic>.from(response as Map);
    } catch (error, stackTrace) {
      logE('Insert error', error: error, stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> update({
    required String table,
    required Map<String, dynamic> data,
    required String id,
  }) async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      final response = await _client
          .from(table)
          .update(data)
          .eq('id', id)
          .select()
          .single();
      logD('✓ Data updated in $table');
      return Map<String, dynamic>.from(response as Map);
    } catch (error, stackTrace) {
      logE('Update error', error: error, stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<void> delete({required String table, required String id}) async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      await _client.from(table).delete().eq('id', id);
      logD('✓ Data deleted from $table');
    } catch (error, stackTrace) {
      logE('Delete error', error: error, stackTrace: stackTrace);
      rethrow;
    }
  }

  // Realtime
  RealtimeChannel subscribeToTable(
    String table, {
    void Function(PostgresChangePayload)? onInsert,
    void Function(PostgresChangePayload)? onUpdate,
    void Function(PostgresChangePayload)? onDelete,
  }) {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      final channel = _client.channel('public:$table');

      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (payload) {
          switch (payload.eventType) {
            case PostgresChangeEvent.insert:
              onInsert?.call(payload);
              break;
            case PostgresChangeEvent.update:
              onUpdate?.call(payload);
              break;
            case PostgresChangeEvent.delete:
              onDelete?.call(payload);
              break;
            case PostgresChangeEvent.all:
              logD('Realtime event (ALL): ${payload.newRecord}');
              break;
          }

          logD('Realtime update: $table - ${payload.eventType.name}');
        },
      );

      final session = _client.auth.currentSession;
      if (session != null && isSessionExpiringSoon(session)) {
        unawaited(
          ensureFreshRealtimeSession(_client).then((fresh) {
            if (fresh) channel.subscribe();
          }),
        );
      } else {
        channel.subscribe();
      }

      logD('✓ Subscribed to $table realtime');
      return channel;
    } catch (error, stackTrace) {
      logE('Subscribe error', error: error, stackTrace: stackTrace);
      rethrow;
    }
  }

  void unsubscribeFromTable(String table) {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      final channel = _client.channel('public:$table');
      _client.removeChannel(channel);
      logD('✓ Unsubscribed from $table');
    } catch (error, stackTrace) {
      logE('Unsubscribe error', error: error, stackTrace: stackTrace);
    }
  }

  // Edge Functions / RPC
  Future<dynamic> callFunction({
    required String functionName,
    Map<String, dynamic>? params,
  }) async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      final response = await _client.functions
          .invoke(functionName, body: params ?? {})
          .timeout(const Duration(seconds: 25));
      logD('✓ Function called: $functionName');
      return response.data;
    } catch (error, stackTrace) {
      logE(
        'Function call error: $functionName',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  Future<dynamic> callRpc({
    required String functionName,
    Map<String, dynamic>? params,
  }) async {
    if (!_isInitialized) throw Exception('Supabase not initialized');

    try {
      final response = await _client
          .rpc(functionName, params: params ?? {})
          .timeout(const Duration(seconds: 20));
      logD('✓ RPC called: $functionName');
      return response;
    } catch (error, stackTrace) {
      logE(
        'RPC call error: $functionName',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}

// Singleton getter
SupabaseService get supabaseService => SupabaseService.instance;

/// Lifecycle manager for authenticated Supabase Realtime channels.
///
/// Prevents `InvalidJWTToken` startup errors when opening channels before an
/// expired persisted session has refreshed, listens for `tokenRefreshed` /
/// `signedIn` auth events, and automatically retries on transient or JWT errors.
class ManagedRealtimeSubscription {
  final SupabaseClient? Function() _clientResolver;
  final RealtimeChannel Function(SupabaseClient client) _buildChannel;
  final Future<bool> Function(SupabaseClient client, {bool forceRefresh})
  _ensureFreshSession;
  final String tag;
  final void Function(RealtimeSubscribeStatus status, Object? error)?
  onStatusChanged;

  RealtimeChannel? _channel;
  StreamSubscription<AuthState>? _authSub;
  Timer? _retryTimer;
  int _generation = 0;
  int _retryCount = 0;
  bool _isSubscribed = false;
  bool _isActive = false;
  bool _disabledByConfig = false;

  ManagedRealtimeSubscription({
    required SupabaseClient? Function() clientResolver,
    required RealtimeChannel Function(SupabaseClient client) buildChannel,
    Future<bool> Function(SupabaseClient client, {bool forceRefresh})?
    ensureFreshSession,
    required this.tag,
    this.onStatusChanged,
  }) : _clientResolver = clientResolver,
       _buildChannel = buildChannel,
       _ensureFreshSession =
           ensureFreshSession ?? SupabaseService.ensureFreshRealtimeSession;

  RealtimeChannel? get channel => _channel;
  bool get isSubscribed => _isSubscribed;
  bool get isDisabledByConfig => _disabledByConfig;

  /// Starts the managed subscription, deferring channel join if the session JWT
  /// is currently expired until auth refresh succeeds.
  void start() {
    _isActive = true;
    _disabledByConfig = false;
    _retryCount = 0;
    _retryTimer?.cancel();
    _retryTimer = null;
    final int gen = ++_generation;
    _attachAuthListener();

    final client = _safeClient();
    if (client == null) return;

    final session = client.auth.currentSession;
    if (session != null && SupabaseService.isSessionExpiringSoon(session)) {
      unawaited(_refreshAndConnect(client, gen, forceRefresh: false));
    } else {
      if (session != null && session.accessToken.isNotEmpty) {
        unawaited(
          SupabaseService.syncRealtimeAuthToken(client, session.accessToken),
        );
      }
      _openChannel(client, gen);
    }
  }

  SupabaseClient? _safeClient() {
    try {
      return _clientResolver();
    } catch (_) {
      return null;
    }
  }

  void _attachAuthListener() {
    if (_authSub != null) return;
    final client = _safeClient();
    if (client == null) return;
    try {
      _authSub = client.auth.onAuthStateChange.listen((authState) {
        if (!_isActive) return;
        final event = authState.event;
        final session = authState.session;
        if (event == AuthChangeEvent.tokenRefreshed ||
            event == AuthChangeEvent.signedIn) {
          if (session == null || session.isExpired) return;
          _retryCount = 0;
          _retryTimer?.cancel();
          _retryTimer = null;
          unawaited(
            SupabaseService.syncRealtimeAuthToken(client, session.accessToken),
          );
          if (!_isSubscribed && !_disabledByConfig) {
            logI(
              '🔄 [$tag] Auth session refreshed — resubscribing Realtime channel',
            );
            final nextGen = ++_generation;
            _openChannel(client, nextGen);
          }
        } else if (event == AuthChangeEvent.signedOut) {
          _isSubscribed = false;
          _retryTimer?.cancel();
          _retryTimer = null;
          _teardownChannel(client);
        }
      }, onError: (_) {});
    } catch (_) {}
  }

  Future<void> _refreshAndConnect(
    SupabaseClient client,
    int gen, {
    required bool forceRefresh,
  }) async {
    if (!_isActive || gen != _generation) return;

    final hasFresh = await _ensureFreshSession(
      client,
      forceRefresh: forceRefresh,
    );
    if (!_isActive || gen != _generation) return;

    final refreshed = client.auth.currentSession;
    if (!hasFresh || (refreshed != null && refreshed.isExpired)) {
      logI(
        '⏳ [$tag] Deferring Realtime subscription until expired JWT session refreshes',
      );
      _scheduleRetry(gen, forceRefresh: true);
      return;
    }

    _openChannel(client, gen);
  }

  void _openChannel(SupabaseClient client, int gen) {
    if (!_isActive || gen != _generation) return;
    _teardownChannel(client);
    _isSubscribed = false;

    try {
      final channel = _buildChannel(client);
      _channel = channel;
      channel.subscribe((status, [error]) {
        if (!_isActive || gen != _generation || !identical(_channel, channel)) {
          return;
        }
        onStatusChanged?.call(status, error);
        if (status == RealtimeSubscribeStatus.subscribed) {
          _isSubscribed = true;
          _retryCount = 0;
          _retryTimer?.cancel();
          _retryTimer = null;
        } else if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut ||
            status == RealtimeSubscribeStatus.closed) {
          _isSubscribed = false;
          final bool jwtErr = SupabaseService.isJwtExpiredError(error);
          if (jwtErr) {
            logI(
              '🔄 [$tag] Realtime token expired ($error) — refreshing auth and resubscribing',
            );
            // Tear down current failing channel so supabase_flutter's internal
            // rejoin timer cannot race ahead of our controlled retry timer.
            _teardownChannel(client);
            _scheduleRetry(gen, forceRefresh: true, immediateFirst: true);
          } else if (SupabaseService.isNonRetryableRealtimeError(error)) {
            _disabledByConfig = true;
            _retryTimer?.cancel();
            _retryTimer = null;
            _teardownChannel(client);
            logW(
              '⚠️ [$tag] Realtime disabled for this channel (table/publication not enabled on server): $error',
            );
          } else if (status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut) {
            if (error != null) {
              logW('⚠️ [$tag] Realtime channel subscription note: $error');
            }
            // Prevent supabase_flutter's internal ~1s rejoin loop from hammering
            // ahead of our exponential backoff or after max retries.
            _teardownChannel(client);
            _scheduleRetry(gen);
          }
        }
      });
    } catch (e) {
      if (SupabaseService.isNonRetryableRealtimeError(e)) {
        _disabledByConfig = true;
        _teardownChannel(client);
        logW('⚠️ [$tag] Realtime disabled for this channel: $e');
        return;
      }
      logW('⚠️ [$tag] Realtime subscribe note: $e');
      _teardownChannel(client);
      _scheduleRetry(gen, forceRefresh: SupabaseService.isJwtExpiredError(e));
    }
  }

  void _scheduleRetry(
    int gen, {
    bool forceRefresh = false,
    bool immediateFirst = false,
  }) {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (!_isActive || gen != _generation || _retryCount >= 6) return;

    const backoffMs = [1000, 2000, 5000, 10000, 20000, 30000];
    final delay = (immediateFirst && _retryCount == 0)
        ? const Duration(milliseconds: 300)
        : Duration(milliseconds: backoffMs[_retryCount]);
    _retryCount++;

    _retryTimer = Timer(delay, () {
      if (!_isActive || gen != _generation) return;
      final client = _safeClient();
      if (client == null) return;
      unawaited(_refreshAndConnect(client, gen, forceRefresh: forceRefresh));
    });
  }

  void _teardownChannel(SupabaseClient? client) {
    final ch = _channel;
    _channel = null;
    if (ch == null) return;
    try {
      unawaited(ch.unsubscribe());
    } catch (_) {}
    if (client != null) {
      try {
        unawaited(client.removeChannel(ch));
      } catch (_) {}
    }
  }

  /// Immediately stops the managed subscription and releases channel/timer/listener resources.
  void disposeSync() {
    _isActive = false;
    _isSubscribed = false;
    ++_generation;
    _retryTimer?.cancel();
    _retryTimer = null;
    _authSub?.cancel();
    _authSub = null;
    _teardownChannel(_safeClient());
  }
}
