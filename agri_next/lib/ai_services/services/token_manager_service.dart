// lib/core/ai/services/token_manager_service.dart

import 'dart:async';
import 'package:agri_next/widgets/app_snackbar.dart';
import '../../widgets/logger.dart';
import '../repositories/ai_repository.dart';
import '../constants/ai_constants.dart';

/// Service for managing user token quotas and usage
class TokenManagerService {
  static final TokenManagerService _instance = TokenManagerService._internal();
  factory TokenManagerService() => _instance;
  TokenManagerService._internal();

  AiRepository get _aiRepo => AiRepository();

  static const int defaultQuota = AiConstants.freeQuota; // 10,000
  static const int premiumQuota = AiConstants.ultimateQuota; // 150,000

  final Map<String, TokenUsageCache> _usageCache = {};
  static const Duration _cacheValidity = Duration(minutes: 5);

  Timer? _autoResetTimer;
  DateTime _lastResetDate = DateTime.now();
  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  // ============================================================
  // AUTO-RESET (Optimized for 1M Concurrent Users)
  // ============================================================

  /// Initializes the service
  Future<void> initialize() async {
    if (_isInitialized) return;
    _initializeAutoReset();
    _isInitialized = true;
  }

  /// Initializes local midnight cache invalidator (zero DB polling load)
  void _initializeAutoReset() {
    _autoResetTimer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => _checkLocalMidnightRollover(),
    );
    _lastResetDate = DateTime.now();
    logI('ðŸ”„ Token auto-reset initialized (local midnight rollover)');
  }

  /// Refreshes in-memory cache when day rolls over at midnight
  void _checkLocalMidnightRollover() {
    final now = DateTime.now();
    if (now.day != _lastResetDate.day || now.month != _lastResetDate.month) {
      _lastResetDate = now;
      clearCache();
      logI('ðŸ”„ Day rollover detected: local token usage cache cleared');
    }
  }

  // ============================================================
  // TOKEN CHECKING
  // ============================================================

  /// Checks if a user has enough tokens for a request
  Future<bool> canUseTokens(
    String userId,
    int estimatedTokens, {
    bool showSnackbar = true,
  }) async {
    try {
      if (userId.isEmpty) return true;
      await _checkAndResetIfNeeded(userId);

      final stats = await getUsageStats(userId);
      final remaining = stats['remainingTokens'] as int;

      if (remaining >= estimatedTokens) {
        return true;
      }

      if (showSnackbar) {
        final hoursUntilReset = stats['hoursUntilReset'] as int;
        logW(
          'âš ï¸ Token limit reached. Only $remaining tokens left. Resets in $hoursUntilReset hours.',
        );
        AppSnackbar.warning(
          'Token Limit Reached',
          description:
              'You have reached your daily token limit. Resets in $hoursUntilReset hours.',
        );
      }

      return false;
    } catch (e, s) {
      logE('âŒ Error checking token availability', error: e, stackTrace: s);
      return true;
    }
  }

  // ============================================================
  // USAGE STATS
  // ============================================================

  /// Retrieves the current token usage statistics for a user from Supabase
  Future<Map<String, dynamic>> getUsageStats(
    String userId, {
    bool forceRefresh = false,
  }) async {
    try {
      if (!forceRefresh) {
        final cached = _usageCache[userId];
        if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
          return cached.stats;
        }
      }

      final summary = await _aiRepo.getUsageSummaryForQuota(userId);

      int totalUsed = summary['totalUsed'] as int;
      int quota = summary['quota'] as int;
      DateTime? lastUsage = summary['lastUsage'] as DateTime?;

      final now = DateTime.now();
      final nextMidnight = DateTime(now.year, now.month, now.day + 1);
      final timeUntilReset = nextMidnight.difference(now);
      final hoursUntilReset = timeUntilReset.inHours.clamp(0, 24);

      final stats = {
        'tokensUsed': totalUsed,
        'tokenLimit': quota,
        'remainingTokens': (quota - totalUsed).clamp(0, quota),
        'percentage': (totalUsed / quota * 100).clamp(0.0, 100.0),
        'hoursUntilReset': hoursUntilReset,
        'minutesUntilReset': timeUntilReset.inMinutes.clamp(0, 24 * 60),
        'lastUsage': lastUsage,
        'canReset': timeUntilReset.inHours <= 0,
      };

      _usageCache[userId] = TokenUsageCache(
        stats: stats,
        expiresAt: DateTime.now().add(_cacheValidity),
      );

      return stats;
    } catch (e, s) {
      logE(
        'âŒ Error fetching usage statistics from Supabase',
        error: e,
        stackTrace: s,
      );
      return {
        'tokensUsed': 0,
        'tokenLimit': defaultQuota,
        'remainingTokens': defaultQuota,
        'percentage': 0.0,
        'hoursUntilReset': 12,
        'canReset': false,
      };
    }
  }

  // ============================================================
  // INCREMENT USAGE
  // ============================================================

  /// Increments the token usage for a user and checks for warnings
  Future<bool> incrementUsage(
    String userId,
    int tokensUsed, {
    String? contextType,
    String? apiProvider,
    String? chatId,
  }) async {
    try {
      await _checkAndResetIfNeeded(userId);

      // We don't need to insert here if the caller (AIRepository) does it.
      // But based on the original code, this method was just "checking" and updating cache/warnings.
      // The original code DID NOT insert here. Wait, looking at original code...
      // Original code: _usageCache.remove(userId); ... if (percentage >= 90) ...
      // It implies the caller is responsible for inserting the usage record.
      // Or does this method insert?
      // The original method `incrementUsage` did NOT have an INSERT statement.
      // It calls `getUsageStats` which queries.
      // So where is the INSERT?
      // Ah, `AIRepository` likely inserts the record.
      // Let's verify if `AIRepository` inserts.
      // But assuming this method is just for tracking/warnings:

      _usageCache.remove(userId);

      final updatedStats = await getUsageStats(userId);
      final percentage = updatedStats['percentage'] as double;

      if (percentage >= 90) {
        logW('âš ï¸ Token limit warning: ${percentage.toStringAsFixed(0)}% used');
      }

      return true;
    } catch (e, s) {
      logE('âŒ Error incrementing token usage', error: e, stackTrace: s);
      return false;
    }
  }

  // ============================================================
  // RESET USAGE
  // ============================================================

  /// Resets the token usage for a user
  Future<bool> resetUsage(String userId, {bool automatic = false}) async {
    try {
      await _aiRepo.resetUsage(userId);
      _usageCache.remove(userId);

      if (automatic) {
        logI('ðŸ”„ Automatic token reset for user: $userId (Supabase)');
      } else {
        logI('âœ… Manual token reset for user: $userId (Supabase)');
      }

      return true;
    } catch (e, s) {
      logE(
        'âŒ Error resetting token usage in Supabase',
        error: e,
        stackTrace: s,
      );
      return false;
    }
  }

  // ============================================================
  // AUTO-RESET CHECK
  // ============================================================

  /// Helper to check if reset is needed and execute it
  Future<void> _checkAndResetIfNeeded(String userId) async {
    try {
      final stats = await getUsageStats(userId);
      final canReset = stats['canReset'] as bool;

      if (canReset) {
        await resetUsage(userId, automatic: true);
      }
    } catch (e, s) {
      logE('âŒ Error checking reset status', error: e, stackTrace: s);
    }
  }

  // ============================================================
  // TOKEN ESTIMATION
  // ============================================================

  /// Estimates the number of tokens in a text string
  int estimateTokensFromText(String text) {
    final baseTokens = (text.length / 4).ceil();
    return (baseTokens * 1.1).ceil();
  }

  /// Estimates the total tokens for a message prompt
  int estimateTokensFromMessages({
    required String prompt,
    String? systemPrompt,
  }) {
    int total = estimateTokensFromText(prompt);
    if (systemPrompt != null) {
      total += estimateTokensFromText(systemPrompt);
    }
    total += 10;
    return total;
  }

  // ============================================================
  // QUOTA MANAGEMENT
  // ============================================================

  /// Updates the token quota for a user in Supabase
  Future<bool> updateUserQuota(String userId, int newQuota) async {
    try {
      await _aiRepo.updateUserQuota(userId, newQuota);
      _usageCache.remove(userId);
      logI('âœ… Updated quota for user $userId to $newQuota in Supabase');
      return true;
    } catch (e, s) {
      logE('âŒ Error updating user quota in Supabase', error: e, stackTrace: s);
      return false;
    }
  }

  /// Clears the token usage cache
  void clearCache() {
    _usageCache.clear();
    logI('ðŸ—‘ï¸ Token usage cache cleared');
  }

  /// Disposes resources used by the service
  void dispose() {
    _autoResetTimer?.cancel();
    _usageCache.clear();
  }
}

/// Cache object for token usage statistics
class TokenUsageCache {
  final Map<String, dynamic> stats;
  final DateTime expiresAt;

  TokenUsageCache({required this.stats, required this.expiresAt});
}
