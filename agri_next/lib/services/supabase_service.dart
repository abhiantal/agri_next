import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/env_config.dart';
import '../widgets/logger.dart';

class SupabaseService {
  static SupabaseService? _instance;

  factory SupabaseService() {
    _instance ??= SupabaseService._internal();
    return _instance!;
  }

  SupabaseService._internal();

  static SupabaseService get instance => SupabaseService();

  late SupabaseClient _client;
  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;

  SupabaseClient get client {
    if (!_isInitialized) {
      try {
        return Supabase.instance.client;
      } catch (_) {
        throw Exception('Supabase not initialized. Call initialize() first.');
      }
    }
    return _client;
  }

  String? get currentUserId =>
      _isInitialized ? Supabase.instance.client.auth.currentUser?.id : null;
  bool get isAuthenticated =>
      _isInitialized && Supabase.instance.client.auth.currentUser != null;
  User? get currentUser =>
      _isInitialized ? Supabase.instance.client.auth.currentUser : null;

  Future<void> initialize() async {
    if (_isInitialized) return;

    final url = EnvConfig.supabaseUrl;
    final anonKey = EnvConfig.supabaseAnonKey;

    if (url.isEmpty || anonKey.isEmpty || url.contains('your-project')) {
      logW('⚠️ Supabase credentials not set in .env. Running in offline/mock mode.');
      return;
    }

    try {
      await Supabase.initialize(
        url: url,
        publishableKey: anonKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      );
      _client = Supabase.instance.client;
      _isInitialized = true;
      logI('✅ Supabase initialized successfully');
    } catch (e) {
      logE('❌ Failed to initialize Supabase: $e');
    }
  }
}
