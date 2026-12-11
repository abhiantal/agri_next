// ============================================================
// FILE: lib/services/powersync_service.dart
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:sqlite_async/sqlite_async.dart';
import 'package:flutter/foundation.dart';

import '../config/database_schema.dart';
import '../config/env_config.dart';
import '../widgets/logger.dart';
import 'supabase_service.dart';

// ============================================================
// SERVER SYNC STATE
// ============================================================

/// Represents high-level cloud synchronization and backend server status.
enum ServerSyncState {
  /// Connected and fully synchronized.
  synced,

  /// Actively uploading or downloading data.
  syncing,

  /// Device has no network connection.
  offline,

  /// Device is online, but Supabase DNS / Host lookup failed or database is paused / locked.
  serverPaused,

  /// Authentication token has expired and cannot be refreshed from the server.
  authExpired,

  /// Transient state when connectivity / sync is restored before returning to synced.
  restored,
}

// ============================================================
// POWERSYNC SERVICE
// ============================================================

class PowerSyncService {
  static final PowerSyncService _instance = PowerSyncService._internal();
  late PowerSyncDatabase _db;
  late _SupabaseConnector _connector;

  bool _isInitialized = false;
  bool _hasDbInstance = false;
  DateTime? _lastInitAttempt;
  Object? _lastInitError;
  bool _isSyncConnected = false;
  bool _syncEnabled = false;
  bool _isOnline = true;

  final Map<String, List<Map<String, dynamic>>> _queryCache = {};
  final Map<String, DateTime> _cacheTimestamps = {};
  static const int _maxQueryCacheEntries = 200;
  static const Duration _cacheExpiry = Duration(minutes: 5);

  void _putQueryCache(String key, List<Map<String, dynamic>> rows) {
    if (!_queryCache.containsKey(key) &&
        _queryCache.length >= _maxQueryCacheEntries) {
      final oldestKey = _queryCache.keys.first;
      _queryCache.remove(oldestKey);
      _cacheTimestamps.remove(oldestKey);
    }
    _queryCache[key] = rows;
    _cacheTimestamps[key] = DateTime.now();
  }

  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  Future<void>? _initializing;
  Future<void>? _connecting;
  StreamSubscription<SyncStatus>? _syncStatusSubscription;

  final _syncStatusController = StreamController<SyncStatus>.broadcast();
  Stream<SyncStatus> get syncStatus => _syncStatusController.stream;

  final _syncStateNotifier = ValueNotifier<ServerSyncState>(
    ServerSyncState.synced,
  );
  ValueListenable<ServerSyncState> get syncStateNotifier => _syncStateNotifier;
  ServerSyncState get currentSyncState => _syncStateNotifier.value;
  Timer? _restoredTimer;

  void _setSyncState(ServerSyncState newState) {
    if (_syncStateNotifier.value == newState) return;

    _restoredTimer?.cancel();
    _restoredTimer = null;

    if (newState == ServerSyncState.restored) {
      _syncStateNotifier.value = ServerSyncState.restored;
      _restoredTimer = Timer(const Duration(seconds: 4), () {
        if (_syncStateNotifier.value == ServerSyncState.restored) {
          _syncStateNotifier.value = ServerSyncState.synced;
        }
      });
      return;
    }

    _syncStateNotifier.value = newState;
  }

  factory PowerSyncService() => _instance;
  PowerSyncService._internal() {
    _initConnectivityListener();
  }

  bool get isInitialized => _isInitialized;
  bool get isSyncConnected => _isSyncConnected;
  String? get currentUserId =>
      SupabaseService().tryClient?.auth.currentUser?.id;
  bool get isOnline => _isOnline;
  bool get isReady => _isInitialized;

  PowerSyncDatabase get db {
    if (!_isInitialized) {
      throw PowerSyncException(
        'PowerSync not initialized. Call initialize() first.',
      );
    }
    return _db;
  }

  Future<void> waitForReady({
    Duration timeout = const Duration(seconds: 30),
  }) async {
    if (_isInitialized) return;
    try {
      if (_initializing != null) {
        await _initializing!.timeout(timeout);
        return;
      }
      await initialize().timeout(timeout);
    } catch (e) {
      logW('waitForReady timed out or failed: $e');
    }
  }

  // ============================================================
  // NETWORK & CONNECTIVITY
  // ============================================================

  void _initConnectivityListener() {
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((
      _,
    ) {
      checkConnectivity();
    });
    checkConnectivity();
  }

  Future<bool> checkConnectivity() async {
    final connectivityResult = await Connectivity().checkConnectivity();
    final hasInterface = connectivityResult.any(
      (r) => r != ConnectivityResult.none,
    );
    if (!hasInterface) {
      _updateOnlineStatus(false);
      _setSyncState(ServerSyncState.offline);
      return false;
    }

    final supabaseReachable = await PowerSyncService.checkSupabaseReachable();
    if (supabaseReachable) {
      _updateOnlineStatus(true);
      if (_syncStateNotifier.value == ServerSyncState.serverPaused ||
          _syncStateNotifier.value == ServerSyncState.offline ||
          _syncStateNotifier.value == ServerSyncState.authExpired) {
        _setSyncState(ServerSyncState.restored);
      }
      return true;
    }

    // Fallback: If DNS lookup for Supabase failed, check if internet generally works
    if (await PowerSyncService.checkDNS()) {
      _updateOnlineStatus(true);
      if (_syncStateNotifier.value == ServerSyncState.offline) {
        _setSyncState(ServerSyncState.restored);
      }
      return true;
    }

    // Both lookups failed: Interface is connected (e.g. WiFi/Cellular), but no internet/DNS is available
    _updateOnlineStatus(false);
    _setSyncState(ServerSyncState.offline);
    return false;
  }

  void _updateOnlineStatus(bool status) {
    final oldOnline = _isOnline;
    _isOnline = status;

    if (oldOnline != status) {
      logI(status ? '🌐 Network ONLINE' : '🔌 Network OFFLINE');
    }

    // ⭐ CRITICAL: If we are online, ensure sync is connected
    if (status && _syncEnabled && !_isSyncConnected) {
      logI('🔄 Re-connecting PowerSync (Network Available)...');
      _db
          .connect(connector: _connector)
          .then((_) {
            _isSyncConnected = true;
          })
          .catchError((e) {
            logW('Re-connect attempt failed: $e');
            _isSyncConnected = false;
          });
    }
  }

  static Future<bool> checkDNS() async {
    try {
      final result = await InternetAddress.lookup(
        'google.com',
      ).timeout(const Duration(milliseconds: 4000));
      return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> checkSupabaseReachable() async {
    try {
      final url = EnvConfig.supabaseUrl;
      if (url.isEmpty) return false;
      final uri = Uri.tryParse(url);
      if (uri == null || uri.host.isEmpty) return false;
      final result = await InternetAddress.lookup(
        uri.host,
      ).timeout(const Duration(milliseconds: 4000));
      return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> checkPowerSyncReachable() async {
    try {
      final url = EnvConfig.powerSyncUrl;
      if (url.isEmpty) return false;
      final uri = Uri.tryParse(url);
      if (uri == null || uri.host.isEmpty) return false;
      final result = await InternetAddress.lookup(
        uri.host,
      ).timeout(const Duration(milliseconds: 4000));
      return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Manually retry connectivity check and reconnect PowerSync + Supabase
  Future<void> retryConnection() async {
    logI('🔄 User requested manual sync retry...');
    final online = await checkConnectivity();
    if (!online) {
      _setSyncState(ServerSyncState.offline);
      return;
    }

    final supabaseReachable = await checkSupabaseReachable();
    if (!supabaseReachable) {
      final dnsOk = await checkDNS();
      if (!dnsOk) {
        logW('⚠️ Device offline during retry');
        _setSyncState(ServerSyncState.offline);
        return;
      }
      logW('⚠️ Supabase still unreachable during retry');
      _setSyncState(ServerSyncState.serverPaused);
      return;
    }

    final supaClient = SupabaseService().tryClient;
    if (supaClient == null) {
      logW('⚠️ Supabase not initialized during retry');
      return;
    }

    // Supabase is reachable! Try refreshing auth session (coalesced across services)
    final retryRefresh = await SupabaseService.refreshSessionLocked(
      supaClient,
      forceRefresh: true,
    );
    if (retryRefresh.error == null) {
      logI('✅ Session refreshed successfully on retry');
    } else {
      logW('Session refresh failed during retry: ${retryRefresh.error}');
    }

    if (_isInitialized && _syncEnabled) {
      try {
        await _db.disconnect();
        await _db.connect(connector: _connector);
        _isSyncConnected = true;
        _setSyncState(ServerSyncState.restored);
        logI('✅ PowerSync reconnected successfully on retry');
      } catch (e) {
        logW('PowerSync reconnect failed during retry: $e');
      }
    }
  }

  // ============================================================
  // INITIALIZATION
  // ============================================================

  Future<void> initialize() async {
    if (_isInitialized) return;
    if (_initializing != null) {
      await _initializing;
      return;
    }
    if (_lastInitError != null && _lastInitAttempt != null) {
      final elapsed = DateTime.now().difference(_lastInitAttempt!);
      if (elapsed < const Duration(seconds: 10)) {
        throw PowerSyncException(
          'PowerSync initialization in cooldown: $_lastInitError',
        );
      }
    }
    _initializing = _doInitialize();
    try {
      await _initializing;
    } finally {
      _initializing = null;
    }
  }

  Future<void> _doInitialize() async {
    _lastInitAttempt = DateTime.now();
    try {
      final dbPath = await _getDatabasePath();
      if (!_hasDbInstance) {
        _db = PowerSyncDatabase(schema: schema, path: dbPath);
        _connector = _SupabaseConnector(this);
        _hasDbInstance = true;
      }

      await _db.initialize();
      _lastInitError = null;

      _isInitialized = true;
      logI('✓ PowerSync initialized at: $dbPath');
    } catch (error, stackTrace) {
      _lastInitError = error;
      logE(
        'PowerSync Initialization Error',
        error: error,
        stackTrace: stackTrace,
      );

      if (error.toString().contains('SqliteException') ||
          error.toString().contains('powersync_replace_schema')) {
        logW('Attempting to recover by clearing local database...');
        try {
          try {
            await _db.close();
          } catch (_) {}
          await _deleteAllDatabaseFiles();

          _db = PowerSyncDatabase(
            schema: schema,
            path: await _getDatabasePath(),
          );
          _connector = _SupabaseConnector(this);
          await _db.initialize();
          await _cleanupOrphanChatData();
          _isInitialized = true;
          logI('✓ PowerSync re-initialized successfully');
          return;
        } catch (cleanupError) {
          logE('Failed to recover database', error: cleanupError);
        }
      }

      throw PowerSyncException('Failed to initialize PowerSync: $error');
    }
  }

  // ============================================================
  // SYNC CONNECTION
  // ============================================================

  Future<void> connectSync() async {
    if (!_isInitialized) {
      logI(
        'PowerSync not yet initialized. Waiting for initialization before connecting sync...',
      );
      await waitForReady(timeout: const Duration(seconds: 30));
    }
    if (!_isInitialized) {
      logW(
        '⚠️ PowerSync is still not initialized. Cannot connect sync at this time.',
      );
      return;
    }
    if (_isSyncConnected) return;
    if (_connecting != null) {
      await _connecting;
      return;
    }
    _connecting = _doConnectSync();
    try {
      await _connecting;
    } finally {
      _connecting = null;
    }
  }

  Future<void> _doConnectSync() async {
    try {
      _syncEnabled = true;

      if (!await checkConnectivity()) {
        logW(
          '⚠️ Network unavailable. Sync will automatically start when online.',
        );
        return;
      }

      logI('🔗 Attempting PowerSync connection...');

      final session = SupabaseService().tryClient?.auth.currentSession;
      if (session == null) {
        logI('⚠️ Cannot connect sync - user not authenticated');
        return;
      }

      await _db.connect(connector: _connector);
      _isSyncConnected = true;

      _syncStatusSubscription = _db.statusStream.listen(
        (status) {
          _syncStatusController.add(status);
          if (status.anyError != null) {
            final errStr = status.anyError.toString();
            if (errStr.contains('PSYNC_S2103') ||
                errStr.contains('JWT has expired') ||
                errStr.contains('Authorization error') ||
                errStr.contains('401')) {
              _setSyncState(ServerSyncState.authExpired);
            } else if (errStr.contains('503') ||
                errStr.contains('Project is paused') ||
                errStr.contains('project_paused')) {
              _setSyncState(ServerSyncState.serverPaused);
            } else if (!_isOnline) {
              _setSyncState(ServerSyncState.offline);
            }
          } else if (status.connected) {
            if (_syncStateNotifier.value == ServerSyncState.serverPaused ||
                _syncStateNotifier.value == ServerSyncState.offline ||
                _syncStateNotifier.value == ServerSyncState.authExpired) {
              _setSyncState(ServerSyncState.restored);
            } else if (_syncStateNotifier.value != ServerSyncState.restored) {
              _setSyncState(
                (status.uploading || status.downloading)
                    ? ServerSyncState.syncing
                    : ServerSyncState.synced,
              );
            }
          }
        },
        onError: (error) {
          final e = error.toString();
          if (e.contains('ClientException') ||
              e.contains('SocketException') ||
              e.contains('Connection closed') ||
              e.contains('Failed host lookup')) {
            logW('Sync connection interruption (will retry): $e');
            if (!_isOnline) {
              _setSyncState(ServerSyncState.offline);
            }
          } else {
            logE('Sync status error', error: error);
          }
        },
      );

      logI('✓ PowerSync sync connected');
    } catch (error, stackTrace) {
      final e = error.toString();
      if (e.contains('Failed host lookup') ||
          e.contains('SocketException') ||
          e.contains('ClientException')) {
        logW(
          '⚠️ PowerSync connect failed (network). Will retry when online: $e',
        );
        _isSyncConnected = false;
        return;
      }
      logE(
        'PowerSync Sync Connection Error',
        error: error,
        stackTrace: stackTrace,
      );
      throw PowerSyncException('Failed to connect PowerSync sync: $error');
    }
  }

  // ============================================================
  // DISCONNECTION & CLEANUP
  // ============================================================

  Future<void> disconnectSync() async {
    try {
      _syncEnabled = false;
      if (_isSyncConnected) {
        await _syncStatusSubscription?.cancel();
        _syncStatusSubscription = null;
        await _db.disconnect();
        _isSyncConnected = false;
        logI('✓ PowerSync sync disconnected');
      }
    } catch (error) {
      logE('Disconnect sync error', error: error);
    }
  }

  Future<void> disconnect() async {
    try {
      if (_isInitialized) {
        await disconnectSync();
        try {
          await _db.close();
        } catch (_) {}
        _isInitialized = false;
        _connectivitySubscription?.cancel();
        _queryCache.clear();
        _cacheTimestamps.clear();
        logI('✓ PowerSync fully disconnected');
      }
    } catch (error) {
      logE('Disconnect error', error: error);
    }
  }

  // ============================================================
  // CLEAR LOCAL DATA — FULLY WIPES ALL DB FILES ON DEVICE
  // ============================================================

  Future<void> clearLocalData({bool reinitialize = true}) async {
    try {
      logI('🧹 Starting deep local data wipe...');

      // 1. First, natively wipe all synced tables inside SQLite via PowerSync
      if (_isInitialized) {
        try {
          await _db.disconnectAndClear(clearLocal: true);
          logI(
            '✓ PowerSync disconnectAndClear(clearLocal: true) executed successfully.',
          );
        } catch (e) {
          logW('⚠️ disconnectAndClear warning: $e');
        }
      }

      // 2. Disconnect and close DB handle
      await disconnectSync();
      try {
        await _db.close();
      } catch (_) {}
      await Future.delayed(
        const Duration(milliseconds: 300),
      ); // Ensure OS file locks are released
      _isInitialized = false;
      _queryCache.clear();
      _cacheTimestamps.clear();

      // 3. Delete every database file we can find
      await _deleteAllDatabaseFiles();

      // 4. Re-initialize so the app stays functional offline (if requested)
      if (reinitialize) {
        await initialize();
      }

      logI('✓ Clear local data completed.');
    } catch (e) {
      logE('Clear local data failed', error: e);
    }
  }

  /// Deletes ALL SQLite / PowerSync database files across every location
  /// Android might write them to. This is the core fix for the "User data
  /// still showing 122 MB after clear" issue.
  Future<void> _deleteAllDatabaseFiles() async {
    final pathsToDelete = <String>{};

    // ── Primary path (getApplicationSupportDirectory) ──
    try {
      final supportDir = await getApplicationSupportDirectory();
      final primaryPath = p.join(supportDir.path, 'powersync_database.db');
      pathsToDelete.addAll([
        primaryPath,
        '$primaryPath-wal',
        '$primaryPath-shm',
      ]);

      // Scan the entire support dir for any .db files
      if (await supportDir.exists()) {
        await for (final entity in supportDir.list(recursive: true)) {
          if (entity is File) {
            final name = p.basename(entity.path).toLowerCase();
            if (name.endsWith('.db') ||
                name.endsWith('.db-wal') ||
                name.endsWith('.db-shm') ||
                name.endsWith('.sqlite') ||
                name.endsWith('.sqlite-wal') ||
                name.endsWith('.sqlite-shm') ||
                name.contains('powersync')) {
              pathsToDelete.add(entity.path);
            }
          }
        }
      }
    } catch (e) {
      logW('Support dir scan error (non-critical): $e');
    }

    // ── Android: databases/ directory (the real culprit for "User data") ──
    // Android stores SQLite files in  /data/data/<pkg>/databases/
    // path_provider does NOT expose this directly, but it is always
    // exactly one level up from getApplicationSupportDirectory() on Android.
    if (Platform.isAndroid) {
      try {
        final supportDir = await getApplicationSupportDirectory();
        final appDataRoot = supportDir.parent; // /data/data/<pkg>/

        // /data/data/<pkg>/databases/
        final databasesDir = Directory(p.join(appDataRoot.path, 'databases'));
        if (await databasesDir.exists()) {
          await for (final entity in databasesDir.list(recursive: true)) {
            if (entity is File) {
              final name = p.basename(entity.path).toLowerCase();
              if (name.contains('powersync') ||
                  name.contains('sqlite') ||
                  name.contains('cachedimage') ||
                  name.startsWith('time_chart')) {
                pathsToDelete.add(entity.path);
              }
            }
          }
          logI('Found Android databases/ dir: ${databasesDir.path}');
        }

        // /data/data/<pkg>/files/ (some PowerSync versions write here)
        final filesDir = Directory(p.join(appDataRoot.path, 'files'));
        if (await filesDir.exists()) {
          await for (final entity in filesDir.list(recursive: true)) {
            if (entity is File) {
              final name = p.basename(entity.path).toLowerCase();
              if (name.endsWith('.db') ||
                  name.endsWith('.db-wal') ||
                  name.endsWith('.db-shm') ||
                  name.endsWith('.sqlite') ||
                  name.contains('powersync')) {
                pathsToDelete.add(entity.path);
              }
            }
          }
        }

        // /data/data/<pkg>/app_flutter/ (Flutter's preferred files dir on old APIs)
        final flutterDir = Directory(p.join(appDataRoot.path, 'app_flutter'));
        if (await flutterDir.exists()) {
          await for (final entity in flutterDir.list(recursive: true)) {
            if (entity is File) {
              final name = p.basename(entity.path).toLowerCase();
              if (name.endsWith('.db') ||
                  name.endsWith('.sqlite') ||
                  name.contains('powersync')) {
                pathsToDelete.add(entity.path);
              }
            }
          }
        }
      } catch (e) {
        logW('Android databases/ scan error (non-critical): $e');
      }

      // Also check getApplicationDocumentsDirectory (maps to app_flutter on some devices)
      try {
        final docDir = await getApplicationDocumentsDirectory();
        if (await docDir.exists()) {
          await for (final entity in docDir.list(recursive: true)) {
            if (entity is File) {
              final name = p.basename(entity.path).toLowerCase();
              if (name.endsWith('.db') ||
                  name.endsWith('.db-wal') ||
                  name.endsWith('.db-shm') ||
                  name.endsWith('.sqlite') ||
                  name.contains('powersync')) {
                pathsToDelete.add(entity.path);
              }
            }
          }
        }
      } catch (e) {
        logW('Documents dir scan error (non-critical): $e');
      }
    }

    // ── Delete every file we collected ──
    int deleted = 0;
    int failed = 0;
    for (final path in pathsToDelete) {
      try {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
          logD('🗑️ Deleted: $path');
          deleted++;
        }
      } catch (e) {
        logD('Could not delete $path (in-use or already removed): $e');
        failed++;
      }
    }
    logI(
      '✓ Database file wipe complete — deleted: $deleted, skipped/failed: $failed',
    );
  }

  Future<void> clearAndResync() async {
    try {
      await clearLocalData();
      await connectSync();
      logI('Resync triggered.');
    } catch (e) {
      logE('Clear and resync failed', error: e);
      throw PowerSyncException('Clear and resync failed: $e');
    }
  }

  void dispose() {
    _restoredTimer?.cancel();
    _restoredTimer = null;
    _syncStatusController.close();
    _syncStatusSubscription?.cancel();
    _connectivitySubscription?.cancel();
    _queryCache.clear();
    _cacheTimestamps.clear();
  }

  // ── Primary DB path (used at init time) ──
  Future<String> _getDatabasePath() async {
    final dir = await getApplicationSupportDirectory();
    return p.join(dir.path, 'powersync_database.db');
  }

  Future<double> getDatabaseSize() async {
    try {
      final dbPath = await _getDatabasePath();
      final files = [File(dbPath), File('$dbPath-wal'), File('$dbPath-shm')];
      int totalBytes = 0;
      for (var file in files) {
        if (await file.exists()) {
          totalBytes += await file.length();
        }
      }
      return totalBytes / (1024 * 1024);
    } catch (e) {
      logW('Failed to get database size: $e');
      return 0.0;
    }
  }

  // ============================================================
  // QUERY METHODS WITH CACHING
  // ============================================================

  Stream<List<Map<String, dynamic>>> watchQuery(
    String sql, {
    List<dynamic>? parameters,
  }) {
    if (!_isInitialized) {
      return Stream.fromFuture(
        waitForReady(),
      ).asyncExpand((_) => watchQuery(sql, parameters: parameters));
    }

    final cacheKey = '$sql|${parameters?.join(',')}';

    final liveStream = _db
        .watch(sql, parameters: parameters ?? [])
        .map((results) {
          final mapped = results
              .map((row) => Map<String, dynamic>.from(row))
              .toList();
          _putQueryCache(cacheKey, mapped);
          return mapped;
        })
        .handleError((error, stackTrace) {
          logW(
            'Watch query error (using cache if available)',
            error: error,
            stackTrace: stackTrace,
          );
          if (_queryCache.containsKey(cacheKey)) {
            logI('Returning cached data due to watch query error');
            return _queryCache[cacheKey]!;
          }
          return <Map<String, dynamic>>[];
        });

    if (_queryCache.containsKey(cacheKey)) {
      final cacheAge = DateTime.now().difference(_cacheTimestamps[cacheKey]!);
      if (cacheAge < _cacheExpiry) {
        return Stream.value(
          _queryCache[cacheKey]!,
        ).asyncExpand((_) => liveStream);
      }
    }

    return liveStream;
  }

  Future<List<Map<String, dynamic>>> executeQuery(
    String sql, {
    List<dynamic>? parameters,
  }) async {
    await waitForReady();
    _ensureInitialized();

    final cacheKey = '$sql|${parameters?.join(',')}';

    try {
      final results = await _db.getAll(sql, parameters ?? []);
      final mapped = results
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
      _putQueryCache(cacheKey, mapped);
      return mapped;
    } catch (error) {
      if (error.toString().contains('connection pool is closed') ||
          error.toString().contains('closed')) {
        logD('PowerSync connection pool closed during query');
        return <Map<String, dynamic>>[];
      }
      if (!error.toString().contains('no such table')) {
        logE('Query error', error: error);
      }
      if (_queryCache.containsKey(cacheKey)) {
        final cacheAge = DateTime.now().difference(_cacheTimestamps[cacheKey]!);
        if (cacheAge < _cacheExpiry) {
          logI('Returning cached data (${cacheAge.inSeconds}s old)');
          return _queryCache[cacheKey]!;
        }
      }
      if (error.toString().contains('no such table')) {
        logD('Table not synced yet, returning empty result');
        return <Map<String, dynamic>>[];
      }
      throw PowerSyncException('Query failed: $error');
    }
  }

  Future<Map<String, dynamic>?> querySingle(
    String sql, {
    List<dynamic>? parameters,
  }) async {
    await waitForReady();
    _ensureInitialized();
    try {
      final result = await _db.getOptional(sql, parameters ?? []);
      if (result == null) return null;
      return Map<String, dynamic>.from(result);
    } catch (error) {
      if (error.toString().contains('connection pool is closed') ||
          error.toString().contains('closed')) {
        logD('PowerSync connection pool closed during querySingle');
        return null;
      }
      logE('Query single error', error: error);
      throw PowerSyncException('Query single failed: $error');
    }
  }

  Future<Map<String, dynamic>?> getById(String table, String id) async {
    final cacheKey = 'getById|$table|$id';
    if (_queryCache.containsKey(cacheKey) &&
        _queryCache[cacheKey]!.isNotEmpty) {
      final cacheAge = DateTime.now().difference(_cacheTimestamps[cacheKey]!);
      if (cacheAge < _cacheExpiry) return _queryCache[cacheKey]!.first;
    }
    final result = await querySingle(
      'SELECT * FROM $table WHERE id = ?',
      parameters: [id],
    );
    if (result != null) {
      _putQueryCache(cacheKey, [result]);
    }
    return result;
  }

  Future<bool> exists(String table, String id) async {
    await waitForReady();
    _ensureInitialized();
    try {
      final result = await _db.getOptional(
        'SELECT 1 FROM $table WHERE id = ?',
        [id],
      );
      return result != null;
    } catch (error) {
      logE('Exists check error', error: error);
      return false;
    }
  }

  bool _tableHasColumn(String tableName, String columnName) {
    try {
      final table = schema.tables.firstWhere((t) => t.name == tableName);
      return table.columns.any((c) => c.name == columnName);
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // CRUD OPERATIONS
  // ============================================================

  Future<String> insert(String table, Map<String, dynamic> data) async {
    await waitForReady();
    _ensureInitialized();
    try {
      if (!data.containsKey('id') || data['id'] == null) {
        data['id'] = const Uuid().v4();
      }
      final processedData = _processJsonbFields(data);
      final now = DateTime.now().toIso8601String();
      if (_tableHasColumn(table, 'created_at') &&
          !processedData.containsKey('created_at')) {
        processedData['created_at'] = now;
      }
      if (_tableHasColumn(table, 'updated_at') &&
          !processedData.containsKey('updated_at')) {
        processedData['updated_at'] = now;
      }

      final columns = processedData.keys.join(', ');
      final placeholders = List.generate(
        processedData.length,
        (_) => '?',
      ).join(', ');
      final values = processedData.values.toList();

      await _db.writeTransaction((tx) async {
        await tx.execute(
          'INSERT INTO $table ($columns) VALUES ($placeholders)',
          values,
        );
      });

      _invalidateCacheForTable(table);
      logI('✓ Inserted into $table: ${data['id']}');
      return data['id'] as String;
    } catch (error, stackTrace) {
      logE('Insert error in $table', error: error, stackTrace: stackTrace);
      throw PowerSyncException('Insert failed: $error');
    }
  }

  Future<void> update(
    String table,
    Map<String, dynamic> data,
    String id,
  ) async {
    await waitForReady();
    _ensureInitialized();
    try {
      final processedData = _processJsonbFields(data);
      processedData.remove('id');
      if (_tableHasColumn(table, 'updated_at')) {
        processedData['updated_at'] = DateTime.now().toIso8601String();
      }
      if (processedData.isEmpty) return;

      final updateParts = processedData.keys
          .map((key) => '$key = ?')
          .join(', ');
      final values = [...processedData.values, id];

      await _db.writeTransaction((tx) async {
        await tx.execute('UPDATE $table SET $updateParts WHERE id = ?', values);
      });

      _invalidateCacheForTable(table);
      _queryCache.remove('getById|$table|$id');
      logI('✓ Updated $table: $id');
    } catch (error, stackTrace) {
      logE('Update error in $table', error: error, stackTrace: stackTrace);
      throw PowerSyncException('Update failed: $error');
    }
  }

  /// Upsert (Insert or Replace) a record
  Future<void> put(String table, Map<String, dynamic> data) async {
    await waitForReady();
    _ensureInitialized();

    try {
      final processedData = _processJsonbFields(data);
      if (!processedData.containsKey('id') ||
          processedData['id'] == null ||
          processedData['id'].toString().trim().isEmpty) {
        processedData['id'] = const Uuid().v4();
      }
      final now = DateTime.now().toIso8601String();
      if (_tableHasColumn(table, 'created_at') &&
          !processedData.containsKey('created_at')) {
        processedData['created_at'] = now;
      }
      if (_tableHasColumn(table, 'updated_at')) {
        processedData['updated_at'] = now;
      }

      final columns = processedData.keys.join(', ');
      final placeholders = List.generate(
        processedData.length,
        (_) => '?',
      ).join(', ');
      final values = processedData.values.toList();

      await _db.writeTransaction((tx) async {
        await tx.execute(
          'INSERT OR REPLACE INTO $table ($columns) VALUES ($placeholders)',
          values,
        );
      });

      _invalidateCacheForTable(table);
      final id = data['id'];
      if (id != null) _queryCache.remove('getById|$table|$id');
      logI('✓ Put (upsert) $table: $id');
    } catch (error, stackTrace) {
      logE('Put error in $table', error: error, stackTrace: stackTrace);
      throw PowerSyncException('Put failed: $error');
    }
  }

  Future<void> delete(String table, String id) async {
    await waitForReady();
    _ensureInitialized();
    try {
      await _db.writeTransaction((tx) async {
        await tx.execute('DELETE FROM $table WHERE id = ?', [id]);
      });
      _invalidateCacheForTable(table);
      _queryCache.remove('getById|$table|$id');
      logI('✓ Deleted from $table: $id');
    } catch (error, stackTrace) {
      logE('Delete error in $table', error: error, stackTrace: stackTrace);
      throw PowerSyncException('Delete failed: $error');
    }
  }

  Future<void> execute(String sql, [List<dynamic>? parameters]) async {
    await waitForReady();
    _ensureInitialized();
    try {
      await _db.writeTransaction((tx) async {
        await tx.execute(sql, parameters ?? []);
      });
      logI('✓ Executed SQL: $sql');
    } catch (error, stackTrace) {
      if (error.toString().contains('connection pool is closed') ||
          error.toString().contains('closed')) {
        logD('PowerSync connection pool closed during execute');
        return;
      }
      logE('Execute error', error: error, stackTrace: stackTrace);
      throw PowerSyncException('Execute failed: $error');
    }
  }

  Future<void> updateWhere(
    String table,
    Map<String, dynamic> data,
    String whereClause, [
    List<dynamic>? parameters,
  ]) async {
    await waitForReady();
    _ensureInitialized();
    try {
      final processedData = _processJsonbFields(data);
      processedData.remove('id');
      if (_tableHasColumn(table, 'updated_at')) {
        processedData['updated_at'] = DateTime.now().toIso8601String();
      }
      if (processedData.isEmpty) return;

      final updateParts = processedData.keys
          .map((key) => '$key = ?')
          .join(', ');
      final values = [...processedData.values, ...(parameters ?? [])];

      await _db.writeTransaction((tx) async {
        await tx.execute(
          'UPDATE $table SET $updateParts WHERE $whereClause',
          values,
        );
      });

      _invalidateCacheForTable(table);
      logI('✓ Updated $table where $whereClause');
    } catch (error, stackTrace) {
      logE('UpdateWhere error in $table', error: error, stackTrace: stackTrace);
      throw PowerSyncException('UpdateWhere failed: $error');
    }
  }

  Future<void> deleteWhere(
    String table,
    String whereClause, [
    List<dynamic>? parameters,
  ]) async {
    await waitForReady();
    _ensureInitialized();
    try {
      await _db.writeTransaction((tx) async {
        await tx.execute(
          'DELETE FROM $table WHERE $whereClause',
          parameters ?? [],
        );
      });
      _invalidateCacheForTable(table);
      logI('✓ Deleted from $table where $whereClause');
    } catch (error, stackTrace) {
      logE('DeleteWhere error in $table', error: error, stackTrace: stackTrace);
      throw PowerSyncException('DeleteWhere failed: $error');
    }
  }

  Future<void> waitForSync({
    Duration timeout = const Duration(seconds: 15),
    bool quiet = false,
  }) async {
    _ensureInitialized();
    if (_isSyncConnected && _db.currentStatus.hasSynced == true) {
      logI('Already synced');
      return;
    }
    try {
      await _db.statusStream
          .firstWhere((status) => status.hasSynced == true)
          .timeout(timeout);
      logI('Sync completed');
    } on TimeoutException catch (_) {
      if (quiet) {
        logI(
          'Sync timeout after ${timeout.inSeconds}s (continued in background)',
        );
      } else {
        logW('Sync timeout after ${timeout.inSeconds}s (may still be syncing)');
      }
    } catch (e) {
      logW('Sync wait failed: $e');
    }
  }

  Future<bool> hasSyncedData() async {
    _ensureInitialized();
    try {
      final result = await _db.getOptional(
        'SELECT 1 FROM user_profiles LIMIT 1',
      );
      return result != null;
    } catch (e) {
      return false;
    }
  }

  Future<T> transaction<T>(
    Future<T> Function(SqliteWriteContext) action,
  ) async {
    await waitForReady();
    _ensureInitialized();
    return await _db.writeTransaction(action);
  }

  // ============================================================
  // CACHE MANAGEMENT
  // ============================================================

  void _invalidateCacheForTable(String table) {
    final keysToRemove = _queryCache.keys
        .where((key) => key.contains(table))
        .toList();
    for (final key in keysToRemove) {
      _queryCache.remove(key);
      _cacheTimestamps.remove(key);
    }
  }

  void clearCache() {
    _queryCache.clear();
    _cacheTimestamps.clear();
    logI('✓ Cache cleared');
  }

  /// Records a local deletion tombstone in `local_sync_exclusions` with a
  /// synthetic primary key (`<table>_<excludedId>`) required by PowerSync SQLite.
  static Future<void> recordLocalSyncExclusion(
    PowerSyncService powerSync,
    String tableName,
    String excludedId,
  ) async {
    final exclusionId = '${tableName}_$excludedId';
    await powerSync.execute(
      'INSERT OR REPLACE INTO local_sync_exclusions (id, excluded_id, table_name, created_at) VALUES (?, ?, ?, ?)',
      [exclusionId, excludedId, tableName, DateTime.now().toIso8601String()],
    );
  }

  /// No-op: deleting rows from synced chat tables on startup before chats finish
  /// syncing queues destructive `DELETE` operations back to Supabase.
  Future<void> _cleanupOrphanChatData() async {
    logD(
      'ℹ️ Skipping startup orphan chat delete to protect synced chat_members',
    );
  }

  // ============================================================
  // HELPERS
  // ============================================================

  void _ensureInitialized() {
    if (!_isInitialized) throw PowerSyncException('PowerSync not initialized');
  }

  /// Columns on `user_profiles` protected by the server-side anti-tamper trigger.
  /// Client PowerSync uploads must never modify these directly on UPDATE/UPSERT.
  static const Set<String> protectedUserProfileColumns = <String>{
    'subscription_tier',
    'subscription_expires_at',
    'subscription_status',
    'badge_type',
    'score',
    'global_rank',
    'social_stats',
  };

  /// Core user & chat cache tables whose local SQLite records must never be wiped on upload error.
  static const Set<String> neverDeleteLocalTables = <String>{
    'user_profiles',
    'user_settings',
    'chats',
    'chat_members',
    'chat_messages',
  };

  /// Test hook delegating to [_SupabaseConnector._sanitizeDataForSupabaseStatic].
  @visibleForTesting
  static Map<String, dynamic> sanitizeUploadDataForTest(
    String tableName,
    Map<String, dynamic> rawData,
  ) => _SupabaseConnector._sanitizeDataForSupabaseStatic(tableName, rawData);

  /// Test hook checking whether a Postgrest error is a server anti-tamper rejection
  /// on `user_profiles`.
  @visibleForTesting
  static bool isProtectedUserProfileRejectionForTest(
    String tableName,
    String? code,
    String message,
  ) => _SupabaseConnector._isProtectedUserProfileRejection(
    tableName,
    code,
    message,
  );

  /// Test hook verifying whether local deletion is blocked for a core table.
  @visibleForTesting
  static bool shouldPreserveLocalRecordForTest(String tableName) =>
      neverDeleteLocalTables.contains(tableName);

  /// Test hook verifying whether a PowerSync CRUD entry is a cross-user
  /// hydrated cache write that must not be uploaded back to Supabase.
  @visibleForTesting
  static bool shouldSkipCrossUserUploadForTest(
    String tableName,
    UpdateType op,
    Map<String, dynamic>? opData,
    String? currentUserId,
  ) => _SupabaseConnector._shouldSkipCrossUserUpload(
    tableName,
    op,
    opData,
    currentUserId,
  );

  static dynamic normalizeNumericValues(dynamic value) {
    if (value == null) return null;
    if (value is Map) {
      return value.map(
        (k, v) => MapEntry(k.toString(), normalizeNumericValues(v)),
      );
    } else if (value is List) {
      return value.map((v) => normalizeNumericValues(v)).toList();
    } else if (value is double) {
      final rounded = value.round();
      if ((value - rounded).abs() < 1e-9 && !value.isInfinite && !value.isNaN) {
        return rounded;
      }
      return value;
    } else if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return value;
      if (trimmed.contains('.')) {
        try {
          final doubleVal = double.parse(trimmed);
          final rounded = doubleVal.round();
          if ((doubleVal - rounded).abs() < 1e-9 &&
              !doubleVal.isInfinite &&
              !doubleVal.isNaN) {
            return rounded;
          }
        } catch (_) {}
      }
    }
    return value;
  }

  dynamic _normalizeNumericValues(dynamic value) =>
      normalizeNumericValues(value);

  dynamic _deepNormalize(dynamic value) => _normalizeNumericValues(value);

  Map<String, dynamic> _processJsonbFields(Map<String, dynamic> data) {
    final processed = <String, dynamic>{};
    data.forEach((key, value) {
      final normalizedValue = _normalizeNumericValues(value);
      if (normalizedValue is Map || normalizedValue is List) {
        try {
          processed[key] = jsonEncode(
            normalizedValue,
            toEncodable: (nonEncodable) {
              if (nonEncodable is DateTime) {
                return nonEncodable.toIso8601String();
              }
              return nonEncodable.toString();
            },
          );
        } catch (e) {
          logE('JSON Encode error for key $key', error: e);
          processed[key] = '{}';
        }
      } else if (normalizedValue is DateTime) {
        processed[key] = normalizedValue.toIso8601String();
      } else if (normalizedValue == null) {
        processed[key] = null;
      } else {
        processed[key] = normalizedValue;
      }
    });
    return processed;
  }

  Map<String, dynamic> parseJsonbFields(
    Map<String, dynamic> data,
    List<String> jsonbColumns,
  ) {
    final parsed = Map<String, dynamic>.from(data);
    for (final column in jsonbColumns) {
      if (parsed[column] != null && parsed[column] is String) {
        try {
          parsed[column] = jsonDecode(parsed[column]);
        } catch (e) {
          // Keep as string if parsing fails
        }
      }
    }
    return parsed;
  }
}

// ============================================================
// SUPABASE CONNECTOR
// ============================================================

class _SupabaseConnector extends PowerSyncBackendConnector {
  final PowerSyncService service;
  int _retryAttempt = 0;
  bool _lastFailureWasNetwork = false;

  bool _isNetworkError(dynamic error) {
    final errStr = error.toString().toLowerCase();
    return errStr.contains('socketexception') ||
        errStr.contains('clientexception') ||
        errStr.contains('connection aborted') ||
        errStr.contains('connection closed') ||
        errStr.contains('failed host lookup') ||
        errStr.contains('network is unreachable') ||
        errStr.contains('software caused connection abort') ||
        errStr.contains('handshakeexception');
  }

  _SupabaseConnector(this.service);

  int _compareCrudEntriesForUpload(CrudEntry a, CrudEntry b) {
    int tablePriority(String table) {
      switch (table) {
        case 'chats':
          return 0;
        case 'chat_members':
        case 'chat_invites':
          return 1;
        case 'chat_messages':
        case 'chat_message_attachments':
          return 2;
        default:
          return 10;
      }
    }

    int opPriority(UpdateType op) {
      switch (op) {
        case UpdateType.put:
          return 0;
        case UpdateType.patch:
          return 1;
        case UpdateType.delete:
          return 2;
      }
    }

    final ta = tablePriority(a.table);
    final tb = tablePriority(b.table);
    if (ta != tb) return ta.compareTo(tb);
    final oa = opPriority(a.op);
    final ob = opPriority(b.op);
    if (oa != ob) return oa.compareTo(ob);
    return 0;
  }

  static const _tablesWithoutUserIdColumn = <String>{
    'chats',
    'chat_messages',
    'chat_message_attachments',
    'chat_invites',
    'mentorship_connections',
  };

  static const _excludedColumnsPerTable = <String, Set<String>>{
    'mentorship_connections': {'user_id'},
    'chats': {'user_id'},
    'chat_messages': {
      'user_id',
      'starred_at',
      'attachments',
      'sender_name',
      'sender_avatar',
      'shared_content_mode',
      'shared_content_snapshot',
      'shared_mode',
      'shared_snapshot',
    },
    'chat_invites': {'user_id'},
    'chat_message_attachments': {'user_id'},
    'user_profiles': {
      'created_at',
      'updated_at',
      'id',
      'push_token',
      'last_login',
      ...PowerSyncService.protectedUserProfileColumns,
    },
    'bucket_models': {'search_vector'},
    'long_goals': {'search_vector'},
    'diary_entries': {'search_vector'},
  };

  static const _boolFieldsPerTable = <String, Set<String>>{
    'user_profiles': {
      'is_profile_public',
      'onboarding_completed',
      'open_to_chat',
    },
    'chats': {
      'disappearing_messages',
      'is_community',
      'is_public',
      'is_discoverable',
    },
    'chat_messages': {'is_edited', 'is_deleted', 'is_pinned'},
    'chat_members': {
      'is_pinned',
      'is_muted',
      'is_archived',
      'is_blocked',
      'is_active',
    },
    'chat_invites': {'is_active', 'is_revoked'},
    'chat_polls': {'is_multi_select', 'is_anonymous'},
    'post_views': {'completed', 'clicked_cta'},
    'posts': {
      'is_sponsored',
      'allow_comments',
      'allow_reactions',
      'allow_reposts',
      'allow_saves',
      'is_pinned',
      'include_calendar',
      'include_gallery',
    },
    'comments': {
      'is_edited',
      'is_deleted',
      'is_hidden',
      'is_pinned',
      'is_by_author',
    },
    'follows': {'show_in_feed'},
    'notifications': {'is_read'},
    'categories': {'is_global', 'is_active'},
    'mentorship_connections': {
      'is_live_enabled',
      'notify_owner_on_view',
      'notify_mentor_on_update',
      'notify_mentor_on_inactive',
    },
    'study_notes': {'is_pinned'},

    'fcm_tokens': {'is_active'},
    'call_sessions': {'is_video'},
  };

  @override
  Future<PowerSyncCredentials?> fetchCredentials() async {
    try {
      final supaClient = SupabaseService().tryClient;
      if (supaClient == null) {
        logD('fetchCredentials: Supabase not initialized yet, returning null');
        return null;
      }
      var session = supaClient.auth.currentSession;
      if (session == null) {
        logD('fetchCredentials: No active session, returning null');
        return null;
      }

      if (SupabaseService.isSessionExpiringSoon(
        session,
        buffer: const Duration(seconds: 60),
      )) {
        logI('Session expired/expiring — refreshing...');
        final refreshResult = await SupabaseService.refreshSessionLocked(
          supaClient,
          expiryBuffer: const Duration(seconds: 60),
        );
        session = refreshResult.session;
        final refreshError = refreshResult.error;
        if (refreshError != null) {
          logW('Session refresh failed: $refreshError');
          final errStr = refreshError.toString();
          if (errStr.contains('503') || errStr.contains('project_paused')) {
            service._setSyncState(ServerSyncState.serverPaused);
          } else if (!service.isOnline) {
            service._setSyncState(ServerSyncState.offline);
          }
        }
      }

      if (session == null) return null;

      // ⭐ CRITICAL FIX: If session is expired and refresh failed, DO NOT pass expired token!
      if (session.isExpired) {
        logW(
          'fetchCredentials: Session is expired and could not be refreshed. Pausing sync credentials.',
        );
        service._setSyncState(ServerSyncState.authExpired);
        return null;
      }

      final url = EnvConfig.powerSyncUrl;
      if (url.isEmpty) {
        logE('❌ POWERSYNC_URL is not configured in environment');
        return null;
      }

      logI('🔑 fetchCredentials: session credentials acquired');

      return PowerSyncCredentials(
        endpoint: url,
        token: session.accessToken,
        userId: session.user.id,
        expiresAt: session.expiresAt != null
            ? DateTime.fromMillisecondsSinceEpoch(session.expiresAt! * 1000)
            : null,
      );
    } catch (error) {
      logE('Credential fetch error', error: error);
      return null;
    }
  }

  @override
  void invalidateCredentials() {
    final supaClient = SupabaseService().tryClient;
    if (service.isOnline && supaClient != null) {
      logI('Credentials invalidated - refreshing...');
      SupabaseService.refreshSessionLocked(supaClient, forceRefresh: true).then(
        (res) {
          if (res.error == null) {
            logI('Credentials refreshed successfully.');
          } else {
            final errStr = res.error.toString();
            logW('Background credential refresh failed: $errStr');
            if (errStr.contains('503') || errStr.contains('project_paused')) {
              service._setSyncState(ServerSyncState.serverPaused);
            } else if (!service.isOnline) {
              service._setSyncState(ServerSyncState.offline);
            }
          }
        },
      );
    }
  }

  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    final batch = await database.getCrudBatch();
    if (batch == null) return;

    if (!service.isOnline) {
      logD('Offline: Pausing upload batch...');
      await _waitForOnline();
      if (!service.isOnline) {
        logD('Offline: Deferring upload batch until connectivity is restored.');
        return;
      }
    }

    final sortedCrud = List<CrudEntry>.from(batch.crud)
      ..sort(_compareCrudEntriesForUpload);

    try {
      int successfulUploads = 0;
      final failedOps = <CrudEntry>[];
      bool encounteredNetworkError = false;

      for (var op in sortedCrud) {
        if (encounteredNetworkError) {
          failedOps.add(op);
          continue;
        }

        final success = await _safeUploadOperation(op, sortedCrud);
        if (success) {
          successfulUploads++;
        } else {
          if (_lastFailureWasNetwork) {
            encounteredNetworkError = true;
            logW(
              '⏸️ Network interrupted during upload of ${op.table}/${op.id}. Pausing batch upload.',
            );
          } else {
            logE(
              '🚨 BATCH BLOCKER: Operation failed -> ${op.op.name} ${op.table}/${op.id}',
            );
          }
          failedOps.add(op);
        }
      }

      if (failedOps.isEmpty) {
        await batch.complete();
        _retryAttempt = 0;
        logI('✓ Upload batch completed ($successfulUploads items)');
      } else {
        if (successfulUploads > 0) {
          logW(
            '⚠️ Batch partially completed ($successfulUploads/${batch.crud.length}). Retrying failed items immediately.',
          );
        } else {
          await _applyBackoff();
        }
        throw PowerSyncException(
          'Batch upload incomplete (${failedOps.length} failed) - retrying',
        );
      }
    } catch (e) {
      if (e is PowerSyncException) rethrow;
      logE('Upload batch error', error: e);
      await _applyBackoff();
      rethrow;
    }
  }

  static bool _shouldSkipCrossUserUpload(
    String tableName,
    UpdateType op,
    Map<String, dynamic>? opData,
    String? currentUserId,
  ) {
    if (opData == null || currentUserId == null || currentUserId.isEmpty) {
      return false;
    }
    if (tableName == 'chats' && op == UpdateType.put) {
      final createdBy = opData['created_by']?.toString();
      if (createdBy != null &&
          createdBy.isNotEmpty &&
          createdBy != currentUserId) {
        return true;
      }
    }
    if (tableName == 'user_profiles' &&
        (op == UpdateType.put || op == UpdateType.patch)) {
      final rowUid = opData['user_id']?.toString();
      if (rowUid != null && rowUid.isNotEmpty && rowUid != currentUserId) {
        return true;
      }
    }
    if (tableName == 'chat_messages' &&
        (op == UpdateType.put || op == UpdateType.patch)) {
      final senderId = opData['sender_id']?.toString();
      if (senderId != null &&
          senderId.isNotEmpty &&
          senderId != currentUserId) {
        return true;
      }
    }
    if (tableName == 'chat_members' && op == UpdateType.put) {
      final memberUid = opData['user_id']?.toString();
      if (memberUid != null &&
          memberUid.isNotEmpty &&
          memberUid != currentUserId) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _safeUploadOperation(
    CrudEntry op,
    List<CrudEntry> allOpEntries,
  ) async {
    try {
      // 🛡️ S1 FIX: call_sessions state changes go ONLY through Supabase RPCs.
      // PowerSync is READ-ONLY for call history. Never upload local call_sessions writes.
      if (op.table == 'call_sessions' || op.table == 'call_signals') {
        logI(
          '🛡️ Skipping PowerSync upload for ${op.table}/${op.id} (handled exclusively via Supabase RPC)',
        );
        return true;
      }

      final supaClient = SupabaseService().tryClient;
      if (supaClient == null) {
        logW(
          '⏳ Supabase client not initialized yet, deferring ${op.table}/${op.id}',
        );
        return false;
      }

      final currentUid = supaClient.auth.currentUser?.id;
      if (_shouldSkipCrossUserUpload(op.table, op.op, op.opData, currentUid)) {
        logI(
          '🛡️ Skipping cross-user hydrated write upload for ${op.table}/${op.id}',
        );
        return true;
      }

      // ⭐ OPTIMIZATION: Removed aggressive pre-checks (checkSupabaseReachable).
      // We are better off just trying the operation and catching the SocketException.
      // This allows the app to work on networks that block ICMP/DNS lookups.

      final data = _sanitizeDataForSupabase(op.table, op.opData ?? {});
      final opId = op.id;
      final table = supaClient.from(op.table);

      logI(
        'SYNC: ${op.op.name.toUpperCase()} ${op.table}/$opId → ${data.keys.toList()}',
      );

      switch (op.op) {
        case UpdateType.put:
          await _executePut(table, op.table, opId, data);
          logI('✓ Synced PUT ${op.table}/$opId');
          break;
        case UpdateType.patch:
          await _updateForTable(table, op.table, data, opId);
          logI('✓ Synced PATCH ${op.table}/$opId');
          break;
        case UpdateType.delete:
          const preservedTables = [
            'day_tasks',
            'weekly_tasks',
            'long_goals',
            'bucket_models',
            'user_profiles',
            'user_settings',
            'fcm_tokens',
            'chats',
            'chat_members',
            'chat_invites',
            'chat_messages',
          ];
          if (preservedTables.contains(op.table)) {
            logI(
              '🛡️ Preserving ${op.table}/$opId on Supabase (local-only delete)',
            );
          } else {
            await table.delete().eq('id', opId);
            logI('✓ Synced DELETE ${op.table}/$opId');
          }
          break;
      }

      return true;
    } on PostgrestException catch (e) {
      _lastFailureWasNetwork = false;
      logE(
        '🚨 PostgrestException in _safeUploadOperation for ${op.table}/${op.id}: ${e.message}',
      );
      return await _handlePostgrestError(e, op, allOpEntries);
    } catch (error) {
      if (_isNetworkError(error)) {
        _lastFailureWasNetwork = true;
        return _handleGenericError(error, op);
      }
      _lastFailureWasNetwork = false;
      logE(
        '🚨 Generic error in _safeUploadOperation for ${op.table}/${op.id}: $error',
      );
      return _handleGenericError(error, op);
    }
  }

  static bool _isProtectedUserProfileRejection(
    String tableName,
    String? code,
    String rawMessage,
  ) {
    final normalizedCode = (code ?? '').toLowerCase();
    final message = rawMessage.toLowerCase();
    if (message.contains('protected subscription') ||
        message.contains('cannot be modified directly') ||
        message.contains('user_id cannot be reassigned')) {
      return true;
    }
    return tableName == 'user_profiles' &&
        normalizedCode == 'p0001' &&
        message.contains('unauthorized');
  }

  Map<String, dynamic> _sanitizeDataForSupabase(
    String tableName,
    Map<String, dynamic> rawData,
  ) => _sanitizeDataForSupabaseStatic(tableName, rawData);

  static Map<String, dynamic> _sanitizeDataForSupabaseStatic(
    String tableName,
    Map<String, dynamic> rawData,
  ) {
    final sanitized = <String, dynamic>{};
    final excluded = _excludedColumnsPerTable[tableName] ?? <String>{};
    final boolFields = _boolFieldsPerTable[tableName] ?? <String>{};
    final shouldRemoveUserId = _tablesWithoutUserIdColumn.contains(tableName);

    if (shouldRemoveUserId && rawData.containsKey('user_id')) {
      logD('⚠️ FOUND user_id in $tableName - WILL REMOVE');
    }

    rawData.forEach((key, value) {
      var effectiveKey = key;
      if (tableName == 'chat_messages') {
        if (key == 'shared_id') {
          effectiveKey = 'shared_content_id';
          logW('🔄 Mapping legacy shared_id -> shared_content_id');
        } else if (key == 'shared_mode') {
          effectiveKey = 'shared_content_mode';
          logW('🔄 Mapping legacy shared_mode -> shared_content_mode');
        } else if (key == 'shared_snapshot') {
          effectiveKey = 'shared_content_snapshot';
          logW('🔄 Mapping legacy shared_snapshot -> shared_content_snapshot');
        }
      }

      if (tableName == 'chat_messages' &&
          effectiveKey == 'mentioned_user_ids') {
        var m = value;
        bool isEmpty = false;

        if (m == null) {
          isEmpty = true;
        } else {
          if (m is String) {
            try {
              m = jsonDecode(m);
            } catch (_) {}
          }
          if (m is List) {
            if (m.isEmpty) {
              isEmpty = true;
            } else {
              sanitized['mentioned_user_ids'] = {'items': m};
            }
          } else if (m is Map && m.containsKey('user_ids')) {
            final list = m['user_ids'] as List;
            if (list.isEmpty) {
              isEmpty = true;
            } else {
              sanitized['mentioned_user_ids'] = {'items': list};
            }
          } else if (m is Map && m.containsKey('items')) {
            final list = m['items'] as List;
            if (list.isEmpty) {
              isEmpty = true;
            } else {
              sanitized['mentioned_user_ids'] = m;
            }
          } else {
            isEmpty = true;
          }
        }

        if (isEmpty) {
          sanitized['mentioned_user_ids'] = {'items': []};
        }
        return;
      }

      if (effectiveKey == 'user_id' && shouldRemoveUserId) {
        logD('✅ Removed PowerSync user_id from $tableName');
        return;
      }
      if (excluded.contains(effectiveKey)) {
        logD('ℹ️ Excluded "$effectiveKey" from $tableName');
        return;
      }
      if (value == null) {
        sanitized[effectiveKey] = null;
        return;
      }
      if (boolFields.contains(effectiveKey)) {
        if (value is int) {
          sanitized[effectiveKey] = value == 1;
          return;
        }
        if (value is bool) {
          sanitized[effectiveKey] = value;
          return;
        }
      }

      dynamic finalValue = value;
      if (value is String) {
        try {
          finalValue = jsonDecode(value);
        } catch (_) {}
      }

      if (finalValue is DateTime) {
        sanitized[effectiveKey] = finalValue.toIso8601String();
      } else {
        final normalized = PowerSyncService.normalizeNumericValues(finalValue);
        sanitized[effectiveKey] = normalized;
      }
    });

    if (shouldRemoveUserId && sanitized.containsKey('user_id')) {
      sanitized.remove('user_id');
      logW('🚨 SAFETY NET: Removed stray user_id from $tableName');
    }

    if (sanitized.containsKey('search_vector')) {
      sanitized.remove('search_vector');
      logD('ℹ️ Excluded generated search_vector from $tableName');
    }

    if (tableName == 'chat_messages') {
      if (sanitized.containsKey('mentioned_user_ids')) {
        final val = sanitized['mentioned_user_ids'];
        if (val == null ||
            (val is List && val.isEmpty) ||
            (val is Map &&
                val.containsKey('items') &&
                (val['items'] as List).isEmpty)) {
          sanitized.remove('mentioned_user_ids');
        }
      }

      if (sanitized.containsKey('reactions')) {
        final val = sanitized['reactions'];
        if (val == null) {
          sanitized['reactions'] = <String, dynamic>{};
        } else if (val is String) {
          try {
            sanitized['reactions'] = jsonDecode(val);
          } catch (_) {
            sanitized['reactions'] = <String, dynamic>{};
          }
        } else if (val is Map) {
          sanitized['reactions'] = val;
        }
      }
    }

    return sanitized;
  }

  dynamic _deepNormalize(dynamic value) => service._deepNormalize(value);

  Future<void> _upsertForTable(
    SupabaseQueryBuilder table,
    String tableName,
    Map<String, dynamic> data,
    String opId,
  ) async {
    final payload = Map<String, dynamic>.from(data);
    if (tableName == 'user_profiles' || tableName == 'user_settings') {
      payload.remove('id');
      if (tableName == 'user_profiles') {
        _injectEmailIfMissing(payload);
        for (final col in PowerSyncService.protectedUserProfileColumns) {
          payload.remove(col);
        }
      }
      final existingUid = payload['user_id'] as String?;
      if (existingUid == null || existingUid.isEmpty) {
        final currentUid = SupabaseService().tryClient?.auth.currentUser?.id;
        if (currentUid != null && currentUid.isNotEmpty) {
          payload['user_id'] = currentUid;
        }
      }
      await table.upsert(payload, onConflict: 'user_id');
    } else if (tableName == 'fcm_tokens') {
      payload.remove('id');
      await table.upsert(payload, onConflict: 'user_id, token');
    } else if (tableName == 'chat_members' &&
        payload.containsKey('chat_id') &&
        payload.containsKey('user_id')) {
      payload.remove('id');
      await table.upsert(payload, onConflict: 'chat_id, user_id');
    } else if (tableName == 'mentorship_connections') {
      if (payload.containsKey('owner_id') && payload.containsKey('mentor_id')) {
        await table.upsert(payload, onConflict: 'owner_id, mentor_id');
      } else {
        await _updateForTable(table, tableName, payload, opId);
      }
    } else {
      if (!payload.containsKey('id')) payload['id'] = opId;
      await table.upsert(payload);
    }
  }

  Future<void> _updateForTable(
    SupabaseQueryBuilder table,
    String tableName,
    Map<String, dynamic> data,
    String opId,
  ) async {
    final updateData = Map<String, dynamic>.from(data)..remove('id');
    if (tableName == 'user_profiles' || tableName == 'user_settings') {
      if (tableName == 'user_profiles') {
        for (final col in PowerSyncService.protectedUserProfileColumns) {
          updateData.remove(col);
        }
      }
      final ownerUserId =
          (updateData.remove('user_id') as String?) ??
          SupabaseService().tryClient?.auth.currentUser?.id;
      if (updateData.isEmpty) {
        logI('SYNC: Skipping empty UPDATE $tableName/$opId after sanitization');
        return;
      }
      if (ownerUserId != null && ownerUserId.isNotEmpty) {
        await table.update(updateData).eq('user_id', ownerUserId);
      } else {
        await table.update(updateData).eq('id', opId);
      }
      return;
    }

    if (updateData.isEmpty) {
      logI('SYNC: Skipping empty UPDATE $tableName/$opId after sanitization');
      return;
    }

    if (tableName == 'mentorship_connections' &&
        updateData.containsKey('owner_id') &&
        updateData.containsKey('mentor_id')) {
      await table
          .update(updateData)
          .eq('owner_id', updateData['owner_id'])
          .eq('mentor_id', updateData['mentor_id']);
    } else if (tableName == 'chat_members' &&
        updateData.containsKey('chat_id') &&
        updateData.containsKey('user_id')) {
      final chatId = updateData['chat_id'];
      final userId = updateData['user_id'];
      await table
          .update(updateData)
          .eq('chat_id', chatId)
          .eq('user_id', userId);
    } else {
      await table.update(updateData).eq('id', opId);
    }
  }

  Future<void> _executePut(
    SupabaseQueryBuilder table,
    String tableName,
    String opId,
    Map<String, dynamic> data,
  ) async {
    if (tableName == 'user_profiles' || tableName == 'user_settings') {
      data.remove('id');
      if (tableName == 'user_profiles') _injectEmailIfMissing(data);
    } else if (tableName == 'fcm_tokens') {
      data.remove('id');
    } else {
      if (!data.containsKey('id')) data['id'] = opId;
    }

    if (_tablesWithoutUserIdColumn.contains(tableName) &&
        data.containsKey('user_id')) {
      logW('🚨 Removing user_id from $tableName in _executePut');
      data.remove('user_id');
    }

    logI('SYNC: Upserting $tableName → ${data.keys.join(', ')}');

    try {
      await _upsertForTable(table, tableName, data, opId);
    } catch (e) {
      if (e is PostgrestException) {
        final code = (e.code ?? '').toLowerCase();
        final message = e.message.toLowerCase();

        if (code == '42501' ||
            code == '23505' ||
            message.contains('duplicate key') ||
            (tableName == 'chats' &&
                code == 'p0001' &&
                message.contains('created_by must match authenticated user'))) {
          logI(
            '⚠️ Upsert conflict/guard for $tableName/$opId → UPDATE fallback',
          );
          try {
            await _updateForTable(table, tableName, data, opId);
            return;
          } catch (updateError) {
            logE('❌ UPDATE fallback failed', error: updateError);
          }
        }

        final isColumnMismatch =
            code == '42703' ||
            (message.contains('column') &&
                (message.contains('does not exist') ||
                    message.contains('schema cache')));
        if (isColumnMismatch) {
          await _retryWithoutBadColumn(table, tableName, opId, data, e);
          return;
        }
      }
      rethrow;
    }
  }

  Future<void> _retryWithoutBadColumn(
    SupabaseQueryBuilder table,
    String tableName,
    String opId,
    Map<String, dynamic> data,
    PostgrestException originalError,
  ) async {
    final match = RegExp(
      r'(?:column "(\w+)" does not exist|Could not find the ['
      '"]?(\\w+)['
      '"]? column)',
      caseSensitive: false,
    ).firstMatch(originalError.message);

    if (match != null) {
      final badColumn = match.group(1) ?? match.group(2)!;
      if (!data.containsKey(badColumn)) {
        logE(
          '🚨 Server database error: column "$badColumn" does not exist, but "$badColumn" is NOT in upload payload for $tableName (keys: ${data.keys.toList()}). This is an internal server trigger/function issue in Supabase.',
        );
        throw originalError;
      }
      logW('⚠️ Auto-removing "$badColumn" from $tableName and retrying...');
      data.remove(badColumn);
      try {
        await _upsertForTable(table, tableName, data, opId);
        logI('✓ Retry without "$badColumn" succeeded for $tableName/$opId');
      } catch (retryError) {
        logE('❌ Retry without "$badColumn" also failed', error: retryError);
        if (badColumn == 'user_id' ||
            retryError.toString().contains('user_id')) {
          logW(
            '⚠️ CRITICAL: user_id error persists. Deleting local $tableName/$opId to prevent queue block.',
          );
          await _deleteLocalRecord(tableName, opId);
          return;
        }
        rethrow;
      }
    } else {
      logE(
        '⛔ Column error but could not parse column name: ${originalError.message}',
      );
      if (originalError.message.contains('user_id')) {
        logW(
          '⚠️ Skipping likely user_id error for $tableName/$opId and deleting local record.',
        );
        await _deleteLocalRecord(tableName, opId);
        return;
      }
      throw originalError;
    }
  }

  Future<bool> _handlePostgrestError(
    PostgrestException e,
    CrudEntry op,
    List<CrudEntry> allOpEntries,
  ) async {
    final code = (e.code ?? '').toLowerCase();
    final message = e.message.toLowerCase();

    // ── Handle "cannot extract elements from an object" & "not a composite type" ──
    if (message.contains('cannot extract elements from an object') ||
        message.contains('not a composite type')) {
      logE('⛔ ⛔ SCHEMA MISMATCH for ${op.table}/${op.id}: ${e.message}');
      logE('🔍 FAIL PAYLOAD: ${jsonEncode(op.opData)}');
      logW(
        '⚠️ PostgREST threw a schema/parsing error. Swallowing to unblock sync queue; local data is safely preserved.',
      );

      if (op.table == 'bucket_models') {
        logW(
          '💡 Suggestion: Check if bucket_models.metadata or checklist is an array vs object or if a trigger is broken.',
        );
      }
      return true; // Return true so other tables & tasks are NOT blocked!
    }

    // ── Handle Pro Entitlement / Feature Restriction Errors ──
    // e.g. "Competitions and Battle Challenges are a Pro feature. Upgrade your plan to participate."
    if (message.contains('pro feature') ||
        message.contains('upgrade your plan') ||
        message.contains('competitions and battle challenges') ||
        message.contains('plan to participate') ||
        message.contains('entitlement')) {
      logW(
        '⚠️ Plan entitlement restriction on ${op.table}/${op.id}: ${e.message}',
      );
      if (op.table == 'battle_challenges' || op.table == 'competitions') {
        logW(
          '⚠️ Removing unentitled local ${op.table} record to rescue sync queue.',
        );
        await _deleteLocalRecord(op.table, op.id);
      } else {
        logW(
          '⚠️ Preserving local user data for ${op.table}/${op.id} and unblocking sync queue.',
        );
      }
      return true;
    }

    // ── Handle Server-Side Trigger / Missing Type / Internal Function Errors ──
    // e.g. type "internal.analytics_job_type" does not exist (PostgreSQL code 42704 / 42883)
    if (code == '42704' ||
        code == '42883' ||
        message.contains('analytics_job_type') ||
        message.contains('internal.') ||
        (message.contains('type') && message.contains('does not exist')) ||
        (message.contains('function') && message.contains('does not exist'))) {
      logE(
        '🚨 Supabase server-side defect (${e.code}): ${e.message} on ${op.table}/${op.id}.',
      );
      logW(
        '⚠️ Swallowing server-side defect to prevent BATCH BLOCKER; local data is safely preserved.',
      );
      return true;
    }

    final isColumnMismatch =
        code == '42703' ||
        (message.contains('column') &&
            (message.contains('does not exist') ||
                message.contains('schema cache')));
    if (isColumnMismatch) {
      logE('⛔ COLUMN MISMATCH ${op.table}/${op.id}: ${e.message}');
      final match = RegExp(
        r'(?:column "(\w+)" does not exist|Could not find the ['
        '"]?(\\w+)['
        '"]? column)',
        caseSensitive: false,
      ).firstMatch(e.message);

      if (match != null) {
        final badColumn = match.group(1) ?? match.group(2)!;
        final data = _sanitizeDataForSupabase(op.table, op.opData ?? {});

        if (!data.containsKey(badColumn)) {
          logE(
            '🚨 Database error: column "$badColumn" does not exist, but "$badColumn" is NOT in upload payload for ${op.table} (keys: ${data.keys.toList()}). This is a server-side trigger/foreign table issue in Supabase.',
          );
          // Don't drop or skip user data if the error was caused by a server trigger
          return false;
        }

        logW('⚠️ Retrying ${op.table} without "$badColumn"...');
        try {
          data.remove(badColumn);
          final supa = SupabaseService().tryClient;
          if (supa == null) return false;
          final table = supa.from(op.table);
          if (op.op == UpdateType.put) {
            await _upsertForTable(table, op.table, data, op.id);
          } else if (op.op == UpdateType.patch) {
            await _updateForTable(table, op.table, data, op.id);
          }
          logI('✓ Retry succeeded for ${op.table}/${op.id}');
          return true;
        } catch (retryError) {
          logE(
            '❌ Retry also failed for ${op.table}/${op.id}',
            error: retryError,
          );
          if (badColumn == 'user_id' ||
              retryError.toString().contains('user_id')) {
            logW(
              '⚠️ SKIPPING unrecoverable user_id error for ${op.table}/${op.id}',
            );
            await _deleteLocalRecord(op.table, op.id);
            return true;
          }
          if (retryError.toString().contains('42703') ||
              retryError.toString().contains('does not exist')) {
            logW(
              '⚠️ SKIPPING unrecoverable column mismatch error for ${op.table}/${op.id} to unblock queue.',
            );
            return true;
          }
          return false;
        }
      }
      if (message.contains('user_id')) {
        await _deleteLocalRecord(op.table, op.id);
        return true;
      }
      return false;
    }

    if (code == '23502') {
      logE('⛔ NULL required field in ${op.table}/${op.id}: ${e.message}');
      await _deleteLocalRecord(op.table, op.id);
      return true;
    }

    if (code == '23503') {
      logE('⛔ Foreign Key Violation for ${op.table}/${op.id}: ${e.message}');
      Future<bool> parentExistsLocally(
        String parentTable,
        String parentId,
      ) async {
        try {
          final res = await service.db.getOptional(
            'SELECT id FROM $parentTable WHERE id = ?',
            [parentId],
          );
          return res != null;
        } catch (e) {
          return false;
        }
      }

      final opData = op.opData ?? {};
      if ((op.table == 'chat_messages' ||
              op.table == 'chat_members' ||
              op.table == 'chat_invites') &&
          message.contains('chat_id')) {
        final chatId = opData['chat_id'];
        if (chatId != null) {
          final pid = chatId.toString();
          final existsLocally = await parentExistsLocally('chats', pid);
          if (!existsLocally) {
            await _deleteLocalRecord(op.table, op.id);
            return true;
          }
        }
      }
      return false;
    }

    if (code == '42501' ||
        code == '23505' ||
        message.contains('duplicate key')) {
      if (op.op == UpdateType.delete) {
        logW(
          '⚠️ DELETE failed with permission error for ${op.table}/${op.id}. Treating as local-only delete.',
        );
        return true;
      }
      logI('⚠️ Permission/conflict for ${op.table}/${op.id} → UPDATE fallback');
      try {
        final data = _sanitizeDataForSupabase(op.table, op.opData ?? {});
        final supa = SupabaseService().tryClient;
        if (supa == null) return false;
        final table = supa.from(op.table);
        await _updateForTable(table, op.table, data, op.id);
        return true;
      } catch (updateError) {
        logE('❌ Fallback UPDATE failed', error: updateError);
        final errStr = updateError.toString().toLowerCase();
        if (errStr.contains('42501') ||
            errStr.contains('permission denied') ||
            errStr.contains('pro feature') ||
            errStr.contains('upgrade your plan')) {
          logW(
            '⚠️ Permanent permission/plan restriction on ${op.table}/${op.id}. Unblocking queue.',
          );
          return true;
        }
        return false;
      }
    }

    if (code == '22p02' ||
        message.contains('invalid input syntax') ||
        message.contains('array on right side')) {
      logW(
        '⚠️ Invalid input syntax or array error for ${op.table}/${op.id}: ${e.message}',
      );
      try {
        final aggressiveData = Map<String, dynamic>.from(
          _deepNormalize(_sanitizeDataForSupabase(op.table, op.opData ?? {}))
              as Map,
        );
        final supa = SupabaseService().tryClient;
        if (supa == null) return false;
        final table = supa.from(op.table);
        if (op.op == UpdateType.put) {
          await _upsertForTable(table, op.table, aggressiveData, op.id);
        } else if (op.op == UpdateType.patch) {
          await _updateForTable(table, op.table, aggressiveData, op.id);
        }
        logI(
          '✓ Retry with aggressive normalization succeeded for ${op.table}/${op.id}',
        );
        return true;
      } catch (retryError) {
        logE(
          '❌ Retry with normalized data also failed for ${op.table}/${op.id}. Dropping record.',
          error: retryError,
        );
        await _deleteLocalRecord(op.table, op.id);
        return true;
      }
    }

    if (code == '42p10' ||
        message.contains(
          'there is no unique or exclusion constraint matching the on conflict',
        )) {
      logE(
        '⛔ Missing ON CONFLICT constraint for ${op.table}/${op.id}: ${e.message}',
      );
      logW(
        '⚠️ This record is blocking the sync queue. Deleting local record to rescue sync flow.',
      );
      await _deleteLocalRecord(op.table, op.id);
      return true;
    }

    if (_isProtectedUserProfileRejection(op.table, code, e.message)) {
      logW(
        '⚠️ Protected field rejection on ${op.table}/${op.id} (${e.message}) → stripping protected columns & retrying UPDATE',
      );
      try {
        final sanitized = _sanitizeDataForSupabase(op.table, op.opData ?? {});
        for (final col in PowerSyncService.protectedUserProfileColumns) {
          sanitized.remove(col);
        }
        final supa = SupabaseService().tryClient;
        if (supa == null) return false;
        final table = supa.from(op.table);
        await _updateForTable(table, op.table, sanitized, op.id);
        logI(
          '✓ Protected-field recovery UPDATE succeeded for ${op.table}/${op.id}',
        );
      } catch (retryError, st) {
        logE(
          '⚠️ Protected-field recovery failed for ${op.table}/${op.id}; preserving local record & skipping rejected mutation',
          error: retryError,
          stackTrace: st,
        );
      }
      return true;
    }

    if (code == '23514' ||
        message.contains('violates check constraint') ||
        code == 'p0001' ||
        message.contains('unauthorized') ||
        message.contains('free plan allows') ||
        message.contains('pro plan allows') ||
        message.contains('upgrade to pro') ||
        message.contains('upgrade to ultimate') ||
        message.contains('limit reached') ||
        message.contains('billing gate')) {
      logE(
        '⛔ Check constraint, auth guard, or limit rejection for ${op.table}/${op.id}: ${e.message}',
      );
      if (PowerSyncService.neverDeleteLocalTables.contains(op.table) ||
          message.contains('unauthorized')) {
        logW(
          '⚠️ Preserving local ${op.table}/${op.id} despite constraint/guard rejection.',
        );
        return true;
      }
      logW(
        '⚠️ Record rejected by database constraint. Deleting un-synced local record to unblock sync queue.',
      );
      await _deleteLocalRecord(op.table, op.id);
      return true;
    }

    if (code == '0a000' ||
        message.contains('set-returning functions are not allowed in case') ||
        message.contains('feature_not_supported')) {
      logE('⛔ Database trigger error for ${op.table}/${op.id}: ${e.message}');
      logW(
        '⚠️ Record blocked by database trigger error. Deleting local record to rescue sync flow.',
      );
      await _deleteLocalRecord(op.table, op.id);
      return true;
    }

    logE('⛔ Unhandled Postgrest error for ${op.table}/${op.id}: ${e.message}');
    return false;
  }

  bool _handleGenericError(dynamic error, CrudEntry op) {
    if (_isNetworkError(error)) {
      logW('🌐 Network error uploading ${op.table}: $error');
      final errStr = error.toString().toLowerCase();
      if (errStr.contains('503') || errStr.contains('project_paused')) {
        service._setSyncState(ServerSyncState.serverPaused);
      } else if (!service.isOnline) {
        service._setSyncState(ServerSyncState.offline);
      }
      return false;
    }
    final errStr = error.toString().toLowerCase();
    if (errStr.contains('42703') ||
        errStr.contains('0a000') ||
        errStr.contains('set-returning functions are not allowed in case') ||
        errStr.contains('record "new" has no field') ||
        errStr.contains('user_id') ||
        errStr.contains('cannot extract elements from an object') ||
        errStr.contains('not a composite type')) {
      logE('⛔ SCHEMA/TRIGGER ERROR in ${op.table}: $error');
      _deleteLocalRecord(op.table, op.id);
      return true; // Return true to unblock the queue!
    }
    logE('❌ Upload failed for ${op.table}/${op.id}: $error');
    return false;
  }

  void _injectEmailIfMissing(Map<String, dynamic> data) {
    if (!data.containsKey('email') || data['email'] == null) {
      final currentUser = SupabaseService().tryClient?.auth.currentUser;
      if (currentUser?.email != null) {
        data['email'] = currentUser!.email;
        logI('SYNC: Injected email into user_profiles');
      }
    }
  }

  Future<void> _deleteLocalRecord(String tableName, String id) async {
    if (PowerSyncService.neverDeleteLocalTables.contains(tableName)) {
      logW(
        '⚠️ Skipping local delete for protected core table $tableName/$id; preserving local cache.',
      );
      return;
    }
    try {
      await service.db.writeTransaction((tx) async {
        await tx.execute('DELETE FROM $tableName WHERE id = ?', [id]);
      });
      logW('🗑️ Deleted invalid local record: $tableName/$id');
    } catch (delError) {
      logE('❌ Failed to delete local record: $tableName/$id', error: delError);
    }
  }

  Future<void> _waitForOnline() async {
    int attempts = 0;
    const maxAttempts = 3;
    while (!service.isOnline && attempts < maxAttempts) {
      await Future.delayed(const Duration(seconds: 1));
      if (await service.checkConnectivity()) break;
      attempts++;
    }
  }

  Future<void> _applyBackoff() async {
    _retryAttempt++;
    final delaySeconds =
        (_retryAttempt == 0 ? 0 : (10 * (1 << (_retryAttempt - 1)))).clamp(
          10,
          60,
        );
    logW('Upload failed. Backing off for $delaySeconds seconds...');
    await Future.delayed(Duration(seconds: delaySeconds));
  }
}

// ============================================================
// POWERSYNC EXCEPTION
// ============================================================

class PowerSyncException implements Exception {
  final String message;
  PowerSyncException(this.message);

  @override
  String toString() => 'PowerSyncException: $message';
}
