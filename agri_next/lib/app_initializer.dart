import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'config/env_config.dart';
import 'services/powersync_service.dart';
import 'services/supabase_service.dart';
import 'widgets/logger.dart';

class AppInitializer {
  AppInitializer._();

  static Future<void> initialize() async {
    WidgetsFlutterBinding.ensureInitialized();

    // 1. Status bar style
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );

    // 2. Load Environment Variables
    try {
      await EnvConfig.load();
      logI('✅ Environment configuration loaded');
    } catch (e) {
      logW('⚠️ Failed to load .env: $e');
    }

    // 3. Initialize Supabase in background
    SupabaseService.instance.initialize().ignore();

    // 4. Initialize PowerSync Offline SQLite in background
    PowerSyncService.instance.initialize().ignore();
  }
}
