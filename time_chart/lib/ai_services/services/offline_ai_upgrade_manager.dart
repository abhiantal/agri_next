// lib/ai_services/services/offline_ai_upgrade_manager.dart
// AUTOMATIC OFFLINE-TO-ONLINE AI UPGRADE MANAGER
// Detects when user reconnects to the internet and automatically upgrades
// offline fallback responses (heuristics) to genuine, deep online AI responses.

import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/features/personal/bucket_model/repositories/bucket_repository.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/repositories/day_task_repository.dart';
import 'package:time_chart/features/personal/task_model/long_goal/repositories/long_goals_repository.dart';
import 'package:time_chart/features/personal/task_model/week_task/repositories/week_task_repository.dart';
import 'package:time_chart/widgets/logger.dart';

class OfflineAiUpgradeManager {
  static final OfflineAiUpgradeManager _instance =
      OfflineAiUpgradeManager._internal();
  factory OfflineAiUpgradeManager() => _instance;
  OfflineAiUpgradeManager._internal();

  static const String _queueKey = 'pending_offline_ai_upgrades';
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _debounceTimer;
  bool _isProcessing = false;
  bool _isInitialized = false;

  /// Initializes the connectivity listener to automatically process pending upgrades when online
  Future<void> initialize() async {
    if (_isInitialized) return;
    _isInitialized = true;

    // Listen to network transitions
    await _connectivitySub?.cancel();
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final hasInterface = results.any((r) => r != ConnectivityResult.none);
      if (hasInterface) {
        // Debounce slightly to allow socket connection to establish
        _debounceTimer?.cancel();
        _debounceTimer = Timer(const Duration(seconds: 2), () {
          processPendingUpgrades();
        });
      }
    });

    // Check on startup if internet is available
    final isOnline = await UniversalAIService().hasInternet();
    if (isOnline) {
      unawaited(processPendingUpgrades());
    }

    logI('🚀 OfflineAiUpgradeManager initialized');
  }

  /// Queues a record for upgrade when generated offline via NovaOfflineEngine
  Future<void> queueUpgrade({
    required String
    type, // 'week_task_insights' | 'long_goal_insights' | 'day_task_insights' | 'bucket_insights'
    required String recordId,
    required String userId,
    Map<String, dynamic>? extra,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawList = prefs.getStringList(_queueKey) ?? [];

      // Avoid duplicates for the same record and type
      final exists = rawList.any((itemStr) {
        try {
          final item = jsonDecode(itemStr) as Map<String, dynamic>;
          return item['type'] == type && item['recordId'] == recordId;
        } catch (_) {
          return false;
        }
      });

      if (exists) {
        logD('Item already queued for AI upgrade: $type -> $recordId');
        return;
      }

      final payload = jsonEncode({
        'id': '${type}_${recordId}_${DateTime.now().millisecondsSinceEpoch}',
        'type': type,
        'recordId': recordId,
        'userId': userId,
        'extra': extra ?? {},
        'queuedAt': DateTime.now().toIso8601String(),
      });

      rawList.add(payload);
      await prefs.setStringList(_queueKey, rawList);
      logI('📥 Queued offline fallback for real AI upgrade: $type ($recordId)');
    } catch (e) {
      logW('Failed to queue offline AI upgrade: $e');
    }
  }

  /// Iterates through queued offline fallbacks and regenerates them with real AI
  Future<void> processPendingUpgrades() async {
    if (_isProcessing) return;
    final aiService = UniversalAIService();
    final isOnline = await aiService.hasInternet();
    if (!isOnline || aiService.isPollinationsRateLimited) return;

    _isProcessing = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawList = prefs.getStringList(_queueKey) ?? [];
      if (rawList.isEmpty) {
        _isProcessing = false;
        return;
      }

      logI('🔄 Processing ${rawList.length} pending offline AI upgrades...');
      final remaining = <String>[];

      for (var i = 0; i < rawList.length; i++) {
        final itemStr = rawList[i];
        if (aiService.isPollinationsRateLimited) {
          remaining.addAll(rawList.sublist(i));
          break;
        }
        Map<String, dynamic> item;
        try {
          item = jsonDecode(itemStr) as Map<String, dynamic>;
        } catch (_) {
          continue; // Discard malformed entry
        }

        final type = item['type'] as String? ?? '';
        final recordId = item['recordId'] as String? ?? '';
        final userId = item['userId'] as String? ?? '';

        bool upgraded = false;
        try {
          switch (type) {
            case 'week_task_insights':
              await WeekTaskRepository().refreshAllInsights(
                userId: userId,
                taskId: recordId,
              );
              upgraded = true;
              break;

            case 'long_goal_insights':
              await LongGoalsRepository().refreshAllGoalInsights(
                userId: userId,
                goalId: recordId,
              );
              upgraded = true;
              break;

            case 'day_task_insights':
              await DayTaskRepository().refreshTaskInsights(
                userId: userId,
                taskId: recordId,
              );
              upgraded = true;
              break;

            case 'bucket_insights':
              await BucketRepository().refreshBucketInsights(
                bucketId: recordId,
                userId: userId,
              );
              upgraded = true;
              break;

            default:
              upgraded = true; // Unknown type, discard
              break;
          }
        } catch (e) {
          logW('Failed upgrading offline fallback for $type ($recordId): $e');
          upgraded = false;
        }

        if (upgraded) {
          logI(
            '✨ Successfully upgraded offline fallback to genuine AI: $type ($recordId)',
          );
        } else {
          remaining.add(itemStr);
        }
      }

      await prefs.setStringList(_queueKey, remaining);
    } catch (e) {
      logE('Error processing pending offline AI upgrades: $e');
    } finally {
      _isProcessing = false;
    }
  }

  void dispose() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _isInitialized = false;
  }
}
