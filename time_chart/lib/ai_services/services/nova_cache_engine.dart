// lib/ai_services/services/nova_cache_engine.dart
import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:time_chart/widgets/logger.dart';

class NovaCachedItem {
  final String response;
  final int tokens;
  final DateTime expiresAt;
  final DateTime createdAt;

  NovaCachedItem({
    required this.response,
    required this.tokens,
    required this.expiresAt,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

class NovaCacheEngine {
  static final NovaCacheEngine _instance = NovaCacheEngine._internal();
  factory NovaCacheEngine() => _instance;
  NovaCacheEngine._internal();

  final Map<String, NovaCachedItem> _memoryCache = {};
  final Map<String, Completer<Map<String, dynamic>?>> _inFlightRequests = {};

  static const int _maxCacheSize = 250;
  static const Duration _defaultTTL = Duration(hours: 2);

  /// Generates a deterministic, collision-resistant SHA-256 cache key scoped by user.
  String generateKey({
    required String prompt,
    String? systemPrompt,
    String contextType = 'general',
    String? userId,
  }) {
    final combined =
        '${userId ?? 'anon'}:$contextType:${systemPrompt ?? ''}:$prompt';
    return sha256.convert(utf8.encode(combined)).toString();
  }

  /// Get cached response if still valid
  NovaCachedItem? get(String key) {
    final item = _memoryCache[key];
    if (item == null) return null;

    if (item.isExpired) {
      _memoryCache.remove(key);
      return null;
    }

    return item;
  }

  /// Put response into cache with TTL
  void put({
    required String key,
    required String response,
    required int tokens,
    Duration? ttl,
  }) {
    if (_memoryCache.length >= _maxCacheSize &&
        !_memoryCache.containsKey(key)) {
      _memoryCache.removeWhere((_, v) => v.isExpired);
      if (_memoryCache.length >= _maxCacheSize) {
        final oldestKey = _memoryCache.keys.first;
        _memoryCache.remove(oldestKey);
      }
    }

    _memoryCache[key] = NovaCachedItem(
      response: response,
      tokens: tokens,
      expiresAt: DateTime.now().add(ttl ?? _defaultTTL),
    );
  }

  /// SingleFlight pattern: Executes `fetcher` only once for concurrent identical calls
  Future<Map<String, dynamic>?> singleFlight({
    required String key,
    required Future<Map<String, dynamic>?> Function() fetcher,
  }) async {
    // 1. Check existing in-flight request
    if (_inFlightRequests.containsKey(key)) {
      logD('✈️ SingleFlight coalescing identical in-flight AI request: $key');
      return await _inFlightRequests[key]!.future;
    }

    // 2. Create completer for new in-flight request
    final completer = Completer<Map<String, dynamic>?>();
    _inFlightRequests[key] = completer;

    try {
      final result = await fetcher();
      completer.complete(result);
      return result;
    } catch (e, stack) {
      completer.completeError(e, stack);
      rethrow;
    } finally {
      _inFlightRequests.remove(key);
    }
  }

  /// Clear the entire memory cache
  void clear() {
    _memoryCache.clear();
    _inFlightRequests.clear();
    logI('🗑️ NovaCacheEngine cleared.');
  }

  int get size => _memoryCache.length;
}
