// lib/ai_services/services/nova_key_pool_manager.dart
//
// AUTO-DISCOVERS all API keys from .env via EnvConfig.getProviderKeyPool().
// To add new keys: just add them to .env â€” no code changes here needed.
//
import 'dart:math';
import 'package:agri_next/widgets/logger.dart';
import '../../config/env_config.dart';
import '../constants/ai_constants.dart';

class AgroMitraKeyItem {
  final String keyName;
  final String apiKey;
  final AIProvider provider;
  final KeyRole role;

  int successCount;
  int failureCount;
  DateTime? lastUsed;
  DateTime? quarantinedUntil;
  int consecutive429s;

  AgroMitraKeyItem({
    required this.keyName,
    required this.apiKey,
    required this.provider,
    required this.role,
    this.successCount = 0,
    this.failureCount = 0,
    this.lastUsed,
    this.quarantinedUntil,
    this.consecutive429s = 0,
  });

  bool get isQuarantined {
    if (quarantinedUntil == null) return false;
    return DateTime.now().isBefore(quarantinedUntil!);
  }

  bool get isHealthy =>
      !isQuarantined && apiKey.isNotEmpty && apiKey.length > 8;

  int get remainingCooldownSeconds {
    if (!isQuarantined) return 0;
    return quarantinedUntil!.difference(DateTime.now()).inSeconds;
  }
}

class AgroMitraKeyPoolManager {
  static final AgroMitraKeyPoolManager _instance = AgroMitraKeyPoolManager._internal();
  factory AgroMitraKeyPoolManager() => _instance;
  AgroMitraKeyPoolManager._internal() {
    _initPools();
  }

  final Map<AIProvider, List<AgroMitraKeyItem>> _pools = {};

  // ============================================================
  // Role mapping â€” converts .env role suffix â†’ KeyRole enum
  // ============================================================
  static KeyRole _parseRole(String roleStr) {
    switch (roleStr.toLowerCase()) {
      case 'primary':   return KeyRole.primary;
      case 'fast':      return KeyRole.fast;
      case 'reasoning': return KeyRole.reasoning;
      case 'backup':    return KeyRole.backup;
      case 'judge':     return KeyRole.judge;
      case 'vision':    return KeyRole.vision;
      default:          return KeyRole.primary;
    }
  }

  // ============================================================
  // Auto-discovery: reads all keys from .env for every provider
  // ============================================================
  void _initPools() {
    for (final provider in AIProvider.values) {
      _pools[provider] = [];
    }

    // Map provider enum â†’ env key prefix
    final providerNames = {
      AIProvider.groq:     'groq',
      AIProvider.gemini:   'gemini',
      AIProvider.openai:   'openai',
      AIProvider.deepseek: 'deepseek',
      AIProvider.mistral:  'mistral',
      // AIProvider.claude: not in use (Apmix free plan â€” no Claude)
    };

    for (final entry in providerNames.entries) {
      final provider = entry.key;
      final providerStr = entry.value;
      final discovered = EnvConfig.getProviderKeyPool(providerStr);

      final seenKeys = <String>{};
      final items = <AgroMitraKeyItem>[];

      for (final d in discovered) {
        final apiKey = d['key']!;
        if (apiKey.isEmpty || apiKey.length <= 8) continue;
        if (seenKeys.contains(apiKey)) continue; // deduplicate same key
        seenKeys.add(apiKey);
        items.add(AgroMitraKeyItem(
          keyName:  d['name']!,
          apiKey:   apiKey,
          provider: provider,
          role:     _parseRole(d['role']!),
        ));
      }

      _pools[provider] = items;

      if (items.isNotEmpty) {
        logI('ðŸ”‘ ${provider.name.toUpperCase()} pool: ${items.length} keys loaded '
            '[${items.map((k) => k.keyName).join(", ")}]');
      } else {
        logW('âš ï¸  ${provider.name.toUpperCase()} pool: NO keys configured');
      }
    }
  }

  /// Reload all key pools (call after .env changes at runtime)
  void reloadPools() {
    _initPools();
    logI('ðŸ”„ AgroMitra Key Pool reloaded.');
  }

  /// Check if a provider has at least one usable key
  bool hasConfiguredKey(AIProvider provider) {
    final pool = _pools[provider] ?? [];
    return pool.any((k) => k.apiKey.isNotEmpty && k.apiKey.length > 8);
  }

  /// Returns count of healthy (non-quarantined) keys for a provider
  int healthyKeyCount(AIProvider provider) {
    return (_pools[provider] ?? []).where((k) => k.isHealthy).length;
  }

  int _roundRobinCounter = 0;

  /// Get the best available key: prefers requested role, falls back to any healthy key.
  /// Uses least-recently-used selection across the entire pool for high-concurrency load distribution.
  AgroMitraKeyItem? getKey(
    AIProvider provider, {
    KeyRole? preferredRole,
    Set<String>? excludeApiKeys,
  }) {
    final pool = _pools[provider] ?? [];
    if (pool.isEmpty) return null;

    final healthyKeys = pool.where((k) {
      if (!k.isHealthy) return false;
      if (excludeApiKeys != null && excludeApiKeys.contains(k.apiKey)) {
        return false;
      }
      return true;
    }).toList();

    if (healthyKeys.isEmpty) {
      // All quarantined or excluded â€” log the soonest release
      final sorted = List<AgroMitraKeyItem>.from(pool)
        ..sort((a, b) => (a.quarantinedUntil ?? DateTime.now())
            .compareTo(b.quarantinedUntil ?? DateTime.now()));
      final soonest = sorted.firstOrNull;
      if (soonest != null) {
        logW('âš ï¸ All ${provider.name} keys quarantined/exhausted. '
            'Soonest: ${soonest.keyName} releases in ${soonest.remainingCooldownSeconds}s');
      }
      return null;
    }

    // 1. If preferred role requested, check if any preferred role keys are available and fresh (not used in last 2s)
    if (preferredRole != null) {
      final roleMatched = healthyKeys.where((k) => k.role == preferredRole).toList();
      final freshRoleKeys = roleMatched
          .where((k) => k.lastUsed == null || DateTime.now().difference(k.lastUsed!).inSeconds >= 2)
          .toList();
      if (freshRoleKeys.isNotEmpty) {
        return _leastRecentlyUsed(freshRoleKeys);
      }
    }

    // 2. High-throughput distributed round-robin across ALL healthy keys in the provider pool
    return _leastRecentlyUsed(healthyKeys);
  }

  /// LRU selection â€” picks key used longest ago (null lastUsed = highest priority)
  AgroMitraKeyItem _leastRecentlyUsed(List<AgroMitraKeyItem> candidates) {
    if (candidates.length == 1) {
      candidates.first.lastUsed = DateTime.now();
      return candidates.first;
    }

    candidates.sort((a, b) {
      if (a.lastUsed == null && b.lastUsed == null) {
        return a.keyName.compareTo(b.keyName);
      }
      if (a.lastUsed == null) return -1;
      if (b.lastUsed == null) return 1;
      return a.lastUsed!.compareTo(b.lastUsed!);
    });

    final topCandidates = candidates.where((k) {
      if (candidates.first.lastUsed == null) {
        return k.lastUsed == null;
      }
      return k.lastUsed != null &&
          k.lastUsed!.difference(candidates.first.lastUsed!).abs().inSeconds < 1;
    }).toList();

    AgroMitraKeyItem selected;
    if (topCandidates.length > 1) {
      _roundRobinCounter = (_roundRobinCounter + 1) % topCandidates.length;
      selected = topCandidates[_roundRobinCounter];
    } else {
      selected = candidates.first;
    }

    selected.lastUsed = DateTime.now();
    return selected;
  }

  void reportSuccess(AIProvider provider, String apiKey) {
    for (final k in _pools[provider] ?? []) {
      if (k.apiKey == apiKey) {
        k.successCount++;
        k.consecutive429s = 0;
        k.quarantinedUntil = null;
      }
    }
  }

  void reportRateLimit429(AIProvider provider, String apiKey,
      {Duration? customCooldown}) {
    for (final k in _pools[provider] ?? []) {
      if (k.apiKey == apiKey) {
        k.consecutive429s++;
        k.failureCount++;
        // Fast exponential backoff for per-minute rate limits: 15s â†’ 30s â†’ 60s â†’ 120s
        final baseSeconds = 15 * pow(2, min(k.consecutive429s - 1, 3)).toInt();
        final cooldown = customCooldown ?? Duration(seconds: baseSeconds);
        k.quarantinedUntil = DateTime.now().add(cooldown);
        logW('ðŸš« ${k.keyName} (${provider.name}) hit 429. '
            'Quarantined ${cooldown.inSeconds}s (attempt ${k.consecutive429s})');
      }
    }
  }

  void reportError(AIProvider provider, String apiKey, dynamic error) {
    for (final k in _pools[provider] ?? []) {
      if (k.apiKey == apiKey) {
        k.failureCount++;
        final errStr = error.toString().toLowerCase();
        // Auth errors â†’ 10-minute quarantine
        if (errStr.contains('401') ||
            errStr.contains('403') ||
            errStr.contains('invalid api key') ||
            errStr.contains('unauthorized')) {
          k.quarantinedUntil = DateTime.now().add(const Duration(minutes: 10));
          logE('âŒ Auth failure on ${k.keyName} (${provider.name}). Quarantined 10m.');
        } else if (errStr.contains('402') ||
            errStr.contains('insufficient balance') ||
            errStr.contains('insufficient_quota') ||
            errStr.contains('credit_balance_exhausted')) {
          k.quarantinedUntil = DateTime.now().add(const Duration(minutes: 30));
          logW('ðŸ’³ Balance/Quota exhausted on ${k.keyName} (${provider.name}). Quarantined 30m.');
        }
      }
    }
  }

  void resetAllQuarantines() {
    for (final pool in _pools.values) {
      for (final k in pool) {
        k.quarantinedUntil = null;
        k.consecutive429s = 0;
      }
    }
    logI('âœ¨ All quarantines reset.');
  }

  /// Full diagnostics for Settings / debug UI
  Map<AIProvider, List<Map<String, dynamic>>> getDiagnostics() {
    final result = <AIProvider, List<Map<String, dynamic>>>{};
    for (final entry in _pools.entries) {
      result[entry.key] = entry.value.map((k) => {
        'name':           k.keyName,
        'role':           k.role.name,
        'isConfigured':   k.apiKey.isNotEmpty && k.apiKey.length > 8,
        'isHealthy':      k.isHealthy,
        'isQuarantined':  k.isQuarantined,
        'cooldownSeconds': k.remainingCooldownSeconds,
        'successCount':   k.successCount,
        'failureCount':   k.failureCount,
        'lastUsed':       k.lastUsed?.toIso8601String(),
      }).toList();
    }
    return result;
  }

  /// Summary for logging â€” total keys per provider
  Map<String, int> get poolSummary {
    return {
      for (final e in _pools.entries)
        e.key.name: e.value.where((k) => k.isHealthy).length,
    };
  }
}


// Backward compatibility aliases
typedef NovaKeyPoolManager = AgroMitraKeyPoolManager;
typedef NovaKeyItem = AgroMitraKeyItem;
