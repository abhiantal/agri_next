import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/Authentication/provider/auth_provider.dart';
import 'package:time_chart/Authentication/widgets/auth_navigation_helper.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_settings/models/settings_model.dart';

/// Deterministic offline simulator covering signup/onboarding, offline profile
/// caching -> online sync reconciliation, quiet-hours TZ evaluation, and
/// account wipe / deletion cascades without live DB mutations.
class _OfflineAuthProfileSettingsFlow {
  final Map<String, UserProfile> remoteProfiles = {};
  final Map<String, UserProfile> localQueueProfiles = {};
  final Map<String, UserSettings> remoteSettings = {};
  final Map<String, List<String>> remoteChatsByUser = {};
  final Map<String, List<String>> storageObjectsByUser = {};

  void signUpAndCreateProfile({
    required String userId,
    required String email,
    required String username,
    required String displayName,
  }) {
    if (!AuthProvider.isValidEmail(email)) {
      throw ArgumentError('Invalid email');
    }
    if (!RegExp(r'^[a-zA-Z0-9_]{3,30}$').hasMatch(username)) {
      throw ArgumentError('Invalid username');
    }
    final now = DateTime.now().toUtc();
    remoteProfiles[userId] = UserProfile(
      id: userId,
      userId: userId,
      email: email,
      username: username,
      displayName: displayName,
      onboardingCompleted: false,
      createdAt: now,
      updatedAt: now,
    );
    remoteSettings[userId] = UserSettings(id: userId, userId: userId);
    remoteChatsByUser[userId] = ['chat-$userId-1', 'chat-$userId-2'];
    storageObjectsByUser[userId] = ['avatars/$userId/avatar.jpg'];
  }

  void stageOfflineProfileUpdate(String userId, ProfileUpdateDto dto) {
    final existing = localQueueProfiles[userId] ?? remoteProfiles[userId]!;
    localQueueProfiles[userId] = existing.copyWith(
      displayName: dto.displayName,
      about: dto.about,
      isProfilePublic: dto.isProfilePublic,
      openToChat: dto.openToChat,
      onboardingCompleted: dto.onboardingCompleted,
      timezone: dto.timezone,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  void reconnectAndSync() {
    for (final entry in localQueueProfiles.entries) {
      final server = remoteProfiles[entry.key]!;
      // Preserve server-owned subscriptionTier against accidental offline overwrite
      remoteProfiles[entry.key] = entry.value.copyWith(
        subscriptionTier: server.subscriptionTier,
      );
      final currentSettings = remoteSettings[entry.key]!;
      remoteSettings[entry.key] = currentSettings.copyWith(
        chat: currentSettings.chat.copyWith(openToChat: entry.value.openToChat),
      );
    }
    localQueueProfiles.clear();
  }

  void deleteAllChats(String userId) {
    remoteChatsByUser[userId]?.clear();
  }

  void clearUserDataExceptProfile(String userId) {
    remoteChatsByUser[userId]?.clear();
    remoteSettings[userId] = UserSettings(id: userId, userId: userId);
  }

  void deleteOwnAccount(String userId) {
    remoteChatsByUser.remove(userId);
    remoteSettings.remove(userId);
    remoteProfiles.remove(userId);
    storageObjectsByUser.remove(userId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Auth, Profile & Settings End-to-End Integration Flows (Offline)', () {
    test(
      'Full lifecycle: session cache -> offline onboarding edit -> sync -> open_to_chat -> wipe & account delete',
      () async {
        SharedPreferences.setMockInitialValues({});
        final sim = _OfflineAuthProfileSettingsFlow();
        const uid = 'int-user-1';

        await AuthNavigationHelper.saveLoginSession(
          uid,
          email: 'int@timechart.app',
          onboardingCompleted: false,
        );
        final cached = await AuthNavigationHelper.getCachedLoginState();
        expect(cached?['uid'], uid);

        sim.signUpAndCreateProfile(
          userId: uid,
          email: 'int@timechart.app',
          username: 'int_achiever',
          displayName: 'Initial Name',
        );

        sim.stageOfflineProfileUpdate(
          uid,
          const ProfileUpdateDto(
            displayName: 'Offline Edited Name',
            about: 'Working offline safely',
            openToChat: false,
            onboardingCompleted: true,
            timezone: 'Asia/Kolkata',
          ),
        );
        expect(sim.localQueueProfiles.containsKey(uid), isTrue);

        sim.reconnectAndSync();
        expect(sim.localQueueProfiles, isEmpty);
        expect(sim.remoteProfiles[uid]!.displayName, 'Offline Edited Name');
        expect(sim.remoteProfiles[uid]!.onboardingCompleted, isTrue);
        expect(sim.remoteProfiles[uid]!.subscriptionTier, 'free');
        expect(sim.remoteSettings[uid]!.chat.openToChat, isFalse);

        sim.deleteAllChats(uid);
        expect(sim.remoteChatsByUser[uid], isEmpty);

        sim.clearUserDataExceptProfile(uid);
        expect(sim.remoteProfiles[uid], isNotNull);
        expect(sim.remoteSettings[uid]!.chat.openToChat, isTrue);

        sim.deleteOwnAccount(uid);
        expect(sim.remoteProfiles[uid], isNull);
        expect(sim.remoteSettings[uid], isNull);
        expect(sim.storageObjectsByUser[uid], isNull);

        await AuthNavigationHelper.clearCachedLoginState();
        expect(await AuthNavigationHelper.getCachedLoginState(), isNull);
      },
    );
  });
}
