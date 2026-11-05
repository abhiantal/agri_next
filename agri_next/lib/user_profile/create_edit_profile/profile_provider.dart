import '../../core/providers/base_provider.dart';
import 'profile_models.dart';
import 'profile_repository.dart';

class ProfileProvider extends BaseProvider {
  final ProfileRepository _repository = ProfileRepository();

  UserProfile? _currentProfile;
  bool _isOnboardingCompleted = false;

  UserProfile? get currentProfile => _currentProfile;
  UserProfile? get myProfile => _currentProfile;
  Future<void> loadMyProfile({String? userId, bool silent = false}) async =>
      loadProfile(userId ?? "");
  bool get isOnboardingCompleted =>
      _currentProfile?.onboardingCompleted ?? _isOnboardingCompleted;
  String get userRole => _currentProfile?.role ?? 'farmer';

  Future<void> loadProfile(String userId, {String? defaultEmail}) async {
    await executeWithLoading(() async {
      var profile = await _repository.getProfile(userId);

      if (profile == null && defaultEmail != null) {
        // Create initial placeholder profile
        profile = UserProfile(
          id: userId,
          userId: userId,
          email: defaultEmail,
          fullName: '',
          mobileNumber: '',
          role: 'farmer',
        );
      }

      _currentProfile = profile;
      _isOnboardingCompleted = profile?.onboardingCompleted ?? false;
      notifyListeners();
    }, errorMessage: 'Failed to load profile');
  }

  Future<bool> saveProfile(UserProfile profile) async {
    return await executeWithLoading<bool>(() async {
      final success = await _repository.saveProfile(profile);
      if (success) {
        _currentProfile = profile;
        _isOnboardingCompleted = profile.onboardingCompleted;
        notifyListeners();
      }
      return success;
    },
        errorMessage: 'Failed to save profile',
        showSuccessSnackbar: true,
        successMessage: 'Profile saved successfully') ??
        false;
  }

  Future<bool> updateProfile(dynamic dto) async {
    final profile = dto is ProfileUpdateDto
        ? dto.profile
        : (dto is UserProfile ? dto : _currentProfile);
    if (profile != null) {
      return saveProfile(profile);
    }
    return false;
  }
}
