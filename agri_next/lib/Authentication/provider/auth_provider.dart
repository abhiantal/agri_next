import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:agri_next/core/providers/base_provider.dart';
import 'package:agri_next/services/supabase_service.dart';

class AuthProvider extends BaseProvider {
  User? _currentUser;
  String _userRole = 'farmer';

  User? get currentUser => _currentUser ?? SupabaseService.instance.currentUser;
  bool get isAuthenticated =>
      _currentUser != null || SupabaseService.instance.isAuthenticated;
  String get userRole => _userRole;

  AuthProvider() {
    _initAuth();
  }

  void _initAuth() {
    if (SupabaseService.instance.isInitialized) {
      _currentUser = SupabaseService.instance.currentUser;
    }
  }

  Future<bool> signIn({required String email, required String password}) async {
    return await executeWithLoading<bool>(() async {
          final supabase = SupabaseService.instance;
          if (!supabase.isInitialized) return true; // Mock mode fallback

          final res = await supabase.client.auth.signInWithPassword(
            email: email,
            password: password,
          );
          _currentUser = res.user;
          notifyListeners();
          return _currentUser != null;
        }, errorMessage: 'Sign in failed') ??
        false;
  }

  Future<bool> signUp({
    required String email,
    required String password,
    String? role,
  }) async {
    return await executeWithLoading<bool>(() async {
          final supabase = SupabaseService.instance;
          if (!supabase.isInitialized) return true;

          final res = await supabase.client.auth.signUp(
            email: email,
            password: password,
            data: {'role': role ?? 'farmer'},
          );
          _currentUser = res.user;
          if (role != null) _userRole = role;
          notifyListeners();
          return _currentUser != null;
        }, errorMessage: 'Account creation failed') ??
        false;
  }

  Future<void> signOut() async {
    await executeWithLoading(() async {
      final supabase = SupabaseService.instance;
      if (supabase.isInitialized) {
        await supabase.client.auth.signOut();
      }
      _currentUser = null;
      notifyListeners();
    });
  }
}
