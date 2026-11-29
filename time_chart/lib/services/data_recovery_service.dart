// lib/services/data_recovery_service.dart
import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/database_schema.dart';
import '../services/powersync_service.dart';
import '../widgets/logger.dart';

class DataRecoveryService {
  SupabaseClient get _supabase => Supabase.instance.client;
  final _powerSync = PowerSyncService();

  Future<void> restoreFromCloud({Function(String status)? onProgress}) async {
    try {
      onProgress?.call('Preparing to restore from cloud...');
      // clearAndResync wipes local and pulls fresh from cloud
      await _powerSync.clearAndResync();
      onProgress?.call('Restore completed successfully!');
    } catch (e) {
      logE('Restore from cloud failed', error: e);
      rethrow;
    }
  }

  Future<void> clearLocalData({Function(String status)? onProgress}) async {
    try {
      onProgress?.call('Wiping local data...');
      await _powerSync.clearLocalData();
      onProgress?.call('Local data wiped successfully.');
    } catch (e) {
      logE('Clear local data failed', error: e);
      rethrow;
    }
  }

  static const Set<String> _excludedRecoveryTables = {
    'call_sessions',
    'community_reports',
    'notifications',
  };

  static const Set<String> _tablesWithoutUserId = {
    'chats',
    'chat_messages',
    'chat_message_attachments',
    'chat_invites',
    'mentorship_connections',
  };

  Future<void> backupDatabase({Function(String status)? onProgress}) async {
    if (_supabase.auth.currentUser == null) {
      throw Exception('User must be authenticated to backup database');
    }

    final tables = schema.tables;

    for (final table in tables) {
      // Skip local-only or server-authoritative tables
      if (table.localOnly || _excludedRecoveryTables.contains(table.name)) {
        logD('Skipping table during backup: ${table.name}');
        continue;
      }

      try {
        onProgress?.call('Recovering table: ${table.name}...');

        // Fetch all local records
        final rows = await _powerSync.executeQuery(
          'SELECT * FROM ${table.name}',
        );

        if (rows.isEmpty) {
          logD('Table ${table.name} is empty locally, skipping.');
          continue;
        }

        logI('Recovering ${rows.length} records for table: ${table.name}');

        // Prepare data for Supabase (strip PowerSync internals & generated/non-existent columns)
        final List<Map<String, dynamic>> cleanRows = rows.map((row) {
          final map = Map<String, dynamic>.from(row);
          map.removeWhere((key, _) => key.startsWith('ps_'));
          map.remove('search_vector');
          if (_tablesWithoutUserId.contains(table.name)) {
            map.remove('user_id');
          }
          return map;
        }).toList();

        // Push to Supabase in bounded chunks to avoid payload limits or socket hangs
        const chunkSize = 200;
        for (var i = 0; i < cleanRows.length; i += chunkSize) {
          final end = (i + chunkSize < cleanRows.length)
              ? i + chunkSize
              : cleanRows.length;
          final chunk = cleanRows.sublist(i, end);
          await _supabase
              .from(table.name)
              .upsert(chunk)
              .timeout(const Duration(seconds: 30));
        }
        logI('✓ Table ${table.name} recovered successfully');
      } catch (e) {
        logE('Failed to recover table: ${table.name}', error: e);
        // Continue with other tables even if one fails
      }
    }
  }

  Future<void> recoverStorage({Function(String status)? onProgress}) async {
    try {
      // PowerSync stores media index in media_cache_index
      final mediaRows = await _powerSync.executeQuery(
        'SELECT * FROM media_cache_index',
      );

      if (mediaRows.isEmpty) {
        logI('No local media found to recover.');
        return;
      }

      int recoveredCount = 0;
      for (final row in mediaRows) {
        final localPath = row['local_path'] as String?;
        final storagePath = row['storage_path'] as String?;
        final bucketName = row['bucket_name'] as String?;

        if (localPath == null || storagePath == null || bucketName == null) {
          continue;
        }

        final file = File(localPath);
        if (await file.exists()) {
          onProgress?.call(
            'Recovering file: ${storagePath.split('/').last}...',
          );
          try {
            await _supabase.storage
                .from(bucketName)
                .upload(
                  storagePath,
                  file,
                  fileOptions: const FileOptions(upsert: true),
                );
            recoveredCount++;
            logD('✓ Recovered file: $storagePath to $bucketName');
          } catch (e) {
            logW('Failed to upload file $storagePath: $e');
          }
        }
      }
      logI(
        '✓ Storage recovery finished. Files recovered: $recoveredCount/${mediaRows.length}',
      );
    } catch (e) {
      logE('Storage recovery failed', error: e);
    }
  }
}
