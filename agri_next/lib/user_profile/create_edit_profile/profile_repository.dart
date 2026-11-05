import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/powersync_service.dart';
import '../../services/supabase_service.dart';
import '../../widgets/logger.dart';
import 'profile_models.dart';

class ProfileRepository {
  Future<UserProfile?> getProfile(String userId) async {
    // 1. Check local PowerSync SQLite cache first
    try {
      if (PowerSyncService.instance.isInitialized) {
        final results = await PowerSyncService.instance.db.getAll(
          'SELECT * FROM user_profiles WHERE user_id = ? LIMIT 1',
          [userId],
        );
        if (results.isNotEmpty) {
          logI('⚡ Profile fetched from local PowerSync database');
          return UserProfile.fromJson(results.first);
        }
      }
    } catch (e) {
      logW('⚠️ PowerSync local profile query error: $e');
    }

    // 2. Fall back to Supabase remote database
    try {
      if (SupabaseService.instance.isInitialized) {
        final res = await Supabase.instance.client
            .from('user_profiles')
            .select()
            .eq('user_id', userId)
            .maybeSingle();

        if (res != null) {
          logI('🌐 Profile fetched from remote Supabase');
          return UserProfile.fromJson(res);
        }
      }
    } catch (e) {
      logE('❌ Supabase profile query error: $e');
    }

    return null;
  }

  Future<UserProfile?> getProfileById(String userId) => getProfile(userId);

  Future<bool> saveProfile(UserProfile profile) async {
    final data = profile.toJson();

    // 1. Save to local PowerSync
    try {
      if (PowerSyncService.instance.isInitialized) {
        await PowerSyncService.instance.db.execute(
          '''
          INSERT INTO user_profiles (
            id, user_id, email, full_name, mobile_number, organization, role,
            gender, date_of_birth, address, state, district, pincode,
            profile_photo_url, kcc_verified, onboarding_completed, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, datetime('now'))
          ON CONFLICT(user_id) DO UPDATE SET
            full_name = excluded.full_name,
            mobile_number = excluded.mobile_number,
            organization = excluded.organization,
            role = excluded.role,
            gender = excluded.gender,
            address = excluded.address,
            state = excluded.state,
            district = excluded.district,
            pincode = excluded.pincode,
            kcc_verified = excluded.kcc_verified,
            onboarding_completed = excluded.onboarding_completed,
            updated_at = datetime('now')
          ''',
          [
            profile.id,
            profile.userId,
            profile.email,
            profile.fullName,
            profile.mobileNumber,
            profile.organization,
            profile.role,
            profile.gender,
            profile.dateOfBirth?.toIso8601String(),
            profile.address,
            profile.state,
            profile.district,
            profile.pincode,
            profile.profilePhotoUrl,
            profile.kccVerified ? 1 : 0,
            profile.onboardingCompleted ? 1 : 0,
          ],
        );
      }
    } catch (e) {
      logW('⚠️ PowerSync save profile error: $e');
    }

    // 2. Save to Supabase remote
    try {
      if (SupabaseService.instance.isInitialized) {
        await Supabase.instance.client.from('user_profiles').upsert(data);
      }
      return true;
    } catch (e) {
      logE('❌ Supabase upsert profile error: $e');
      return PowerSyncService.instance.isInitialized; // Return true if local succeeded
    }
  }
}
