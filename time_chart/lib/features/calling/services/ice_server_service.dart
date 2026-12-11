// ==============================================================================
// FILE: lib/features/calling/services/ice_server_service.dart
// PURPOSE: Fetch & Cache Ephemeral STUN/TURN Configurations
// ==============================================================================

import 'dart:async';
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/logger.dart';

class IceServerService {
  static final IceServerService _instance = IceServerService._internal();
  factory IceServerService() => _instance;
  IceServerService._internal();

  List<Map<String, dynamic>>? _cachedServers;
  DateTime? _cacheExpiry;
  Future<List<Map<String, dynamic>>>? _inflightFetch;

  static const List<Map<String, dynamic>> _fallbackStunServers = [
    {
      'urls': ['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302'],
    },
  ];

  Future<List<Map<String, dynamic>>> getIceServers() {
    // Return valid in-memory cached servers immediately (0ms)
    if (_cachedServers != null &&
        _cacheExpiry != null &&
        DateTime.now().isBefore(_cacheExpiry!)) {
      return Future.value(_cachedServers!);
    }

    if (_inflightFetch != null) {
      return _inflightFetch!;
    }

    final future = _fetchIceServers();
    _inflightFetch = future;
    future.whenComplete(() {
      if (identical(_inflightFetch, future)) {
        _inflightFetch = null;
      }
    });
    return future;
  }

  Future<List<Map<String, dynamic>>> _fetchIceServers() async {
    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session != null) {
        final response = await Supabase.instance.client.functions
            .invoke('get-ice-servers')
            .timeout(const Duration(milliseconds: 2200));

        if (response.status == 200 && response.data != null) {
          final data = response.data is String
              ? jsonDecode(response.data as String) as Map<String, dynamic>
              : Map<String, dynamic>.from(response.data as Map);
          final rawServers = data['iceServers'] as List<dynamic>?;
          if (rawServers != null && rawServers.isNotEmpty) {
            final parsed = rawServers
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
            _cachedServers = parsed;
            _cacheExpiry = DateTime.now().add(const Duration(minutes: 15));
            logI(
              '🧊 [IceServerService] Successfully retrieved ${parsed.length} ICE server configs',
            );
            return parsed;
          }
        }
      }
    } catch (e) {
      logW(
        '⚠️ [IceServerService] Dynamic ICE fetch failed/timed out, using STUN fallback: $e',
      );
    }

    // Default fallback
    _cachedServers = _fallbackStunServers;
    _cacheExpiry = DateTime.now().add(const Duration(minutes: 2));
    return _fallbackStunServers;
  }

  void invalidateCache() {
    _cachedServers = null;
    _cacheExpiry = null;
    _inflightFetch = null;
  }
}
