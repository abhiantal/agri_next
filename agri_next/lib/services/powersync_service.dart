import 'dart:async';
import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/database_schema.dart';
import '../config/env_config.dart';
import '../widgets/logger.dart';

class PowerSyncService {
  static final PowerSyncService _instance = PowerSyncService._internal();
  factory PowerSyncService() => _instance;
  static PowerSyncService get instance => _instance;

  PowerSyncService._internal();

  late PowerSyncDatabase _db;
  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;
  bool get isReady => _isInitialized;
  PowerSyncDatabase get db => _db;
  bool get isOnline => true;
  String? get currentUserId => Supabase.instance.client.auth.currentUser?.id;
  void clearCache([String? pattern]) {}
  Future<void> delete(String table, String id) async {
    if (!_isInitialized) return;
    await _db.execute('DELETE FROM $table WHERE id = ?', [id]);
  }
  Future<void> waitForReady({Duration? timeout}) async {
    final sw = Stopwatch()..start();
    while (!_isInitialized) {
      if (timeout != null && sw.elapsed > timeout) break;
      await Future.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<void> execute(String sql, [List<Object?>? parameters]) async {
    if (!_isInitialized) return;
    await _db.execute(sql, parameters ?? const []);
  }

  Future<Map<String, dynamic>?> querySingle(String sql, {List<Object?>? parameters}) async {
    if (!_isInitialized) return null;
    final rows = await _db.getAll(sql, parameters ?? const []);
    return rows.isNotEmpty ? rows.first : null;
  }

  Future<List<Map<String, dynamic>>> executeQuery(
    String sql, {
    List<Object?>? parameters,
  }) async {
    if (!_isInitialized) return [];
    try {
      final rows = await _db.getAll(sql, parameters ?? const []);
      return rows.map((r) => Map<String, dynamic>.from(r)).toList();
    } catch (e) {
      logE('executeQuery error: $e');
      return [];
    }
  }

  Stream<List<dynamic>> watchQuery(String sql, {List<Object?>? parameters}) {
    if (!_isInitialized) return const Stream.empty();
    return _db.watch(sql, parameters: parameters ?? const []);
  }

  Future<bool> exists(String table, String id) async {
    if (!_isInitialized) return false;
    final rows = await _db.getAll('SELECT id FROM $table WHERE id = ? LIMIT 1', [id]);
    return rows.isNotEmpty;
  }

  Future<String> insert(String table, Map<String, dynamic> data) async {
    final id = data['id']?.toString() ?? '';
    if (!_isInitialized) return id;
    final cols = data.keys.join(', ');
    final placeholders = List.filled(data.length, '?').join(', ');
    await _db.execute('INSERT INTO $table ($cols) VALUES ($placeholders)', data.values.toList());
    return id;
  }

  Future<void> update(String table, dynamic arg2, [dynamic arg3]) async {
    if (!_isInitialized) return;
    Map<String, dynamic> data;
    String id;
    if (arg2 is Map<String, dynamic>) {
      data = arg2;
      id = arg3.toString();
    } else {
      id = arg2.toString();
      data = arg3 as Map<String, dynamic>;
    }
    final setClause = data.keys.map((k) => '$k = ?').join(', ');
    await _db.execute('UPDATE $table SET $setClause WHERE id = ?', [...data.values, id]);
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

    Future<void> clearLocalData({bool reinitialize = true}) async {
    try {
      if (_isInitialized) {
        try {
          await _db.disconnectAndClear(clearLocal: true);
          logI('PowerSync disconnectAndClear executed.');
        } catch (e) {
          logW('disconnectAndClear warning: $e');
        }
      }
    } catch (e) {
      logE('clearLocalData error', error: e);
    }
  }

  Future<void> clearAndResync() async {
    await clearLocalData();
    if (_isInitialized) {
      try {
        await _db.connect(connector: _AgriSupabaseConnector(Supabase.instance.client));
        logI('Resync connected.');
      } catch (e) {
        logW('connect error: $e');
      }
    }
  }

  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      final dir = await getApplicationDocumentsDirectory();
      final path = p.join(dir.path, 'agri_next_offline.db');

      _db = PowerSyncDatabase(schema: appSchema, path: path);
      await _db.initialize();

      _isInitialized = true;
      logI('✅ PowerSync local offline database initialized at $path');

      // Connect to Supabase sync if credentials are configured
      _connectSync();
    } catch (e) {
      logE('❌ Failed to initialize PowerSync: $e');
    }
  }

  void _connectSync() {
    final supabase = Supabase.instance.client;
    final powerSyncUrl = EnvConfig.supabaseUrl;

    if (powerSyncUrl.isEmpty || powerSyncUrl.contains('your-project')) {
      logW('⚠️ PowerSync cloud endpoint not configured. Offline SQLite active.');
      return;
    }

    try {
      final connector = _AgriSupabaseConnector(supabase);
      _db.connect(connector: connector).catchError((e) {
        logW('⚠️ PowerSync background connection: $e');
      });
    } catch (e) {
      logW('⚠️ PowerSync connector setup: $e');
    }
  }
}

class _AgriSupabaseConnector extends PowerSyncBackendConnector {
  final SupabaseClient client;

  _AgriSupabaseConnector(this.client);

  @override
  Future<PowerSyncCredentials?> fetchCredentials() async {
    final session = client.auth.currentSession;
    if (session == null) return null;

    final token = session.accessToken;
    final userId = client.auth.currentUser?.id;
    final endpoint = EnvConfig.supabaseUrl;

    return PowerSyncCredentials(
      endpoint: endpoint,
      token: token,
      userId: userId,
    );
  }

  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    final transaction = await database.getNextCrudTransaction();
    if (transaction == null) return;

    final rest = client;

    try {
      for (var op in transaction.crud) {
        final table = op.table;
        final data = Map<String, dynamic>.from(op.opData ?? {});

        if (op.op == UpdateType.put) {
          await rest.from(table).upsert(data);
        } else if (op.op == UpdateType.patch) {
          await rest.from(table).update(data).eq('id', op.id);
        } else if (op.op == UpdateType.delete) {
          await rest.from(table).delete().eq('id', op.id);
        }
      }
      await transaction.complete();
    } catch (e) {
      logE('❌ PowerSync CRUD upload error: $e');
    }
  }
}
