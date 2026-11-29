// lib/ai_services/services/token_manager_service.dart
// ZERO-API LOCAL TOKEN & COMPUTATION MANAGER

import 'dart:async';
import '../../widgets/logger.dart';
import '../constants/ai_constants.dart';

/// Service for managing local computation quotas and usage statistics.
/// Operates 100% locally on-device without cloud network calls.
class TokenManagerService {
  static final TokenManagerService _instance = TokenManagerService._internal();
  factory TokenManagerService() => _instance;
  TokenManagerService._internal();

  static const int defaultQuota = AiConstants.freeQuota; // 10,000
  static const int premiumQuota = AiConstants.ultimateQuota; // 150,000

  final Map<String, int> _localUsage = {};
  Timer? _autoResetTimer;
  DateTime _lastResetDate = DateTime.now();
  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  // ============================================================
  // AUTO-RESET (Local Midnight Rollover)
  // ============================================================

  Future<void> initialize() async {
    if (_isInitialized) return;
    _autoResetTimer?.cancel();
    _initializeAutoReset();
    _isInitialized = true;
  }

  void _initializeAutoReset() {
    _autoResetTimer?.cancel();
    _autoResetTimer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => _checkLocalMidnightRollover(),
    );
    _lastResetDate = DateTime.now();
    logI('🔄 Local token auto-reset initialized');
  }

  void _checkLocalMidnightRollover() {
    final now = DateTime.now();
    if (now.day != _lastResetDate.day ||
        now.month != _lastResetDate.month ||
        now.year != _lastResetDate.year) {
      _lastResetDate = now;
      clearCache();
      logI('🔄 Day rollover: local computation quota reset to 0');
    }
  }

  // ============================================================
  // TOKEN CHECKING (Local Zero-API)
  // ============================================================

  /// In zero-API local mode, requests are always permitted
  Future<bool> canUseTokens(
    String userId,
    int estimatedTokens, {
    bool showSnackbar = false,
  }) async {
    return true;
  }

  // ============================================================
  // USAGE STATS (Local On-Device)
  // ============================================================

  /// Returns current local computation stats for UI display
  Future<Map<String, dynamic>> getUsageStats(
    String userId, {
    bool forceRefresh = false,
  }) async {
    final totalUsed = _localUsage[userId] ?? 0;
    const quota = 15000;

    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final timeUntilReset = nextMidnight.difference(now);
    final hoursUntilReset = timeUntilReset.inHours.clamp(0, 24);

    return {
      'tokensUsed': totalUsed,
      'tokenLimit': quota,
      'remainingTokens': (quota - totalUsed).clamp(0, quota),
      'percentage': (totalUsed / quota * 100).clamp(0.0, 100.0),
      'hoursUntilReset': hoursUntilReset,
      'minutesUntilReset': timeUntilReset.inMinutes.clamp(0, 24 * 60),
      'lastUsage': now,
      'canReset': false,
    };
  }

  // ============================================================
  // INCREMENT USAGE
  // ============================================================

  Future<bool> incrementUsage(
    String userId,
    int tokensUsed, {
    String? contextType,
    String? apiProvider,
    String? chatId,
  }) async {
    _localUsage[userId] = (_localUsage[userId] ?? 0) + tokensUsed;
    return true;
  }

  // ============================================================
  // RESET USAGE
  // ============================================================

  Future<bool> resetUsage(String userId, {bool automatic = false}) async {
    _localUsage[userId] = 0;
    logI('✅ Local token usage reset');
    return true;
  }

  // ============================================================
  // TOKEN ESTIMATION
  // ============================================================

  int estimateTokensFromText(String text) {
    return (text.length / 4).ceil();
  }

  int estimateTokensFromMessages({
    required String prompt,
    String? systemPrompt,
  }) {
    int total = estimateTokensFromText(prompt);
    if (systemPrompt != null) {
      total += estimateTokensFromText(systemPrompt);
    }
    return total + 10;
  }

  // ============================================================
  // QUOTA MANAGEMENT
  // ============================================================

  Future<bool> updateUserQuota(String userId, int newQuota) async {
    return true;
  }

  void clearCache() {
    _localUsage.clear();
    logI('🗑️ Local token usage cleared');
  }

  void dispose() {
    _autoResetTimer?.cancel();
    _autoResetTimer = null;
    _localUsage.clear();
    _isInitialized = false;
  }
}
