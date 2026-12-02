import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/Authentication/provider/auth_provider.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_settings/models/settings_model.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/user_settings/repositories/settings_repository.dart';

class _FakeSettingsRepository implements SettingsRepository {
  bool cacheCleared = false;

  @override
  void clearCache() {
    cacheCleared = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Auth Validators & Profile/Settings Models Unit Tests', () {
    test('AuthProvider email and password validation enforce baselines', () {
      expect(AuthProvider.isValidEmail('student@timechart.app'), isTrue);
      expect(AuthProvider.isValidEmail('a.b+1@sub.domain.co'), isTrue);
      expect(AuthProvider.isValidEmail('invalid-email'), isFalse);
      expect(AuthProvider.isValidEmail('missing@tld'), isFalse);

      expect(AuthProvider.validatePassword('12345'), isFalse);
      expect(AuthProvider.validatePassword('123456'), isTrue);
    });

    test(
      'UserProfile copyWith clears profileUrl and sanitizes local filesystem paths',
      () {
        final now = DateTime.utc(2026, 11, 26, 12, 0);
        final original = UserProfile(
          id: 'u1',
          userId: 'u1',
          email: 'owner@timechart.app',
          username: 'alex_focus',
          displayName: 'Alex Focus',
          profileUrl: 'https://cdn.example.com/u1/avatar.jpg',
          createdAt: now,
          updatedAt: now,
        );

        final withSameUrl = original.copyWith(displayName: 'Alex Updated');
        expect(withSameUrl.profileUrl, 'https://cdn.example.com/u1/avatar.jpg');

        final cleared = original.copyWith(clearProfileUrl: true);
        expect(cleared.profileUrl, isNull);

        final localLeaked = original.copyWith(
          profileUrl: '/data/user/0/app/cache/media_cache/tmp.jpg',
        );
        expect(localLeaked.profileUrl, isNull);

        final parsedFromLocal = UserProfile.fromJson({
          'id': 'u2',
          'user_id': 'u2',
          'email': 'u2@timechart.app',
          'username': 'maya_study',
          'display_name': 'Maya',
          'profile_url': r'C:\Users\temp\avatar.png',
          'created_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        });
        expect(parsedFromLocal.profileUrl, isNull);
      },
    );

    test('SocialStats and ProfileAffiliationType serialize and map safely', () {
      const stats = SocialStats(
        followersCount: 12,
        followingCount: 8,
        postsCount: 4,
        competitionsCount: 2,
      );
      final roundTrip = SocialStats.fromJson(stats.toJson());
      expect(roundTrip.followersCount, 12);
      expect(roundTrip.followingCount, 8);
      expect(roundTrip.postsCount, 4);
      expect(roundTrip.competitionsCount, 2);

      expect(
        ProfileAffiliationType.fromCode('creator'),
        ProfileAffiliationType.creator,
      );
      expect(
        ProfileAffiliationType.fromCode('unknown_code'),
        ProfileAffiliationType.individual,
      );
    });

    test(
      'NotificationSettings aligns dashboard alarmModule across constructor and fromJson',
      () {
        final defaults = NotificationSettings();
        expect(
          defaults.alarmModules,
          containsAll([
            'day_task',
            'weekly_task',
            'long_goal',
            'bucket',
            'diary',
            'dashboard',
          ]),
        );

        final parsed = NotificationSettings.fromJson({});
        expect(parsed.alarmModules, equals(defaults.alarmModules));
      },
    );

    test(
      'Module settings models round-trip flags used in ModulesSettingsScreen',
      () {
        final bucket = BucketListSettings(inspirationFeed: false);
        expect(
          BucketListSettings.fromJson(bucket.toJson()).inspirationFeed,
          isFalse,
        );

        final diary = DiarySettings(dailyPrompt: false);
        expect(DiarySettings.fromJson(diary.toJson()).dailyPrompt, isFalse);

        final social = SocialSettings(showActivityOnProfile: false);
        expect(
          SocialSettings.fromJson(social.toJson()).showActivityOnProfile,
          isFalse,
        );

        final competition = CompetitionSettings(
          allowChallenges: false,
          showOnLeaderboard: false,
        );
        final parsedComp = CompetitionSettings.fromJson(competition.toJson());
        expect(parsedComp.allowChallenges, isFalse);
        expect(parsedComp.showOnLeaderboard, isFalse);

        final mentoring = MentoringSettings(allowMentoringRequests: false);
        expect(
          MentoringSettings.fromJson(mentoring.toJson()).allowMentoringRequests,
          isFalse,
        );
      },
    );

    test(
      'SettingsProvider.clearCache removes persisted cached_user_settings cleanly',
      () async {
        SharedPreferences.setMockInitialValues({
          'cached_user_settings': '{"user_id":"user-a"}',
        });
        SettingsProvider.reset();
        final provider = SettingsProvider();
        final fakeRepo = _FakeSettingsRepository();
        provider.repository = fakeRepo;
        await provider.loadLocalPreferences();
        expect(provider.settings?.userId, 'user-a');

        provider.clearCache();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(fakeRepo.cacheCleared, isTrue);
        expect(provider.settings, isNull);
        expect(provider.isInitialized, isFalse);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('cached_user_settings'), isNull);
        SettingsProvider.reset();
      },
    );
  });

  group('PowerSync user_profiles Anti-Tamper & Local-Cache Protection', () {
    test(
      'sanitizeUploadDataForTest strips all server-protected user_profiles fields including social_stats while keeping mutable fields',
      () {
        final now = DateTime.utc(2026, 12, 1, 10, 0);
        final profile = UserProfile(
          id: '2fd29b3c-56e1-4ca9-8831-722b4dfbf7e7',
          userId: '2fd29b3c-56e1-4ca9-8831-722b4dfbf7e7',
          email: 'user@timechart.app',
          username: 'focus_master',
          displayName: 'Focus Master',
          profileUrl: 'https://cdn.example.com/u1/avatar.jpg',
          address: 'Bengaluru',
          affiliationType: 'creator',
          organizationName: 'TimeChart',
          about: 'Building habits',
          isProfilePublic: true,
          openToChat: false,
          promotedCommunityIds: const ['11111111-1111-1111-1111-111111111111'],
          subscriptionTier: 'pro',
          subscriptionStatus: 'active',
          subscriptionExpiresAt: now.add(const Duration(days: 30)),
          badgeType: 'verified',
          onboardingCompleted: true,
          socialStats: const SocialStats(
            followersCount: 15,
            followingCount: 9,
            postsCount: 3,
            competitionsCount: 1,
          ),
          score: 420,
          globalRank: 12,
          createdAt: now,
          lastLogin: now,
          updatedAt: now,
          timezone: 'Asia/Kolkata',
        );

        final sanitized = PowerSyncService.sanitizeUploadDataForTest(
          'user_profiles',
          {...profile.toLocalJson(), 'push_token': 'fcm-token-123'},
        );

        for (final protectedCol
            in PowerSyncService.protectedUserProfileColumns) {
          expect(
            sanitized.containsKey(protectedCol),
            isFalse,
            reason:
                'Protected column "$protectedCol" must be stripped before Supabase upload',
          );
        }
        expect(sanitized.containsKey('social_stats'), isFalse);
        expect(sanitized.containsKey('subscription_tier'), isFalse);
        expect(sanitized.containsKey('subscription_status'), isFalse);
        expect(sanitized.containsKey('subscription_expires_at'), isFalse);
        expect(sanitized.containsKey('badge_type'), isFalse);
        expect(sanitized.containsKey('score'), isFalse);
        expect(sanitized.containsKey('global_rank'), isFalse);
        expect(sanitized.containsKey('id'), isFalse);
        expect(sanitized.containsKey('created_at'), isFalse);
        expect(sanitized.containsKey('updated_at'), isFalse);
        expect(sanitized.containsKey('last_login'), isFalse);
        expect(sanitized.containsKey('push_token'), isFalse);

        expect(sanitized['user_id'], '2fd29b3c-56e1-4ca9-8831-722b4dfbf7e7');
        expect(sanitized['email'], 'user@timechart.app');
        expect(sanitized['username'], 'focus_master');
        expect(sanitized['display_name'], 'Focus Master');
        expect(sanitized['about'], 'Building habits');
        expect(sanitized['address'], 'Bengaluru');
        expect(sanitized['timezone'], 'Asia/Kolkata');
        expect(sanitized['is_profile_public'], isTrue);
        expect(sanitized['open_to_chat'], isFalse);
        expect(sanitized['onboarding_completed'], isTrue);
        expect(sanitized['organization'], isA<Map>());
        expect(
          sanitized['promoted_community_ids'],
          equals(['11111111-1111-1111-1111-111111111111']),
        );
      },
    );

    test(
      'protected-field P0001 classifier and local-delete guard protect user_profiles and user_settings',
      () {
        expect(
          PowerSyncService.isProtectedUserProfileRejectionForTest(
            'user_profiles',
            'P0001',
            'Unauthorized: Protected subscription, badge, and leaderboard fields cannot be modified directly.',
          ),
          isTrue,
        );
        expect(
          PowerSyncService.isProtectedUserProfileRejectionForTest(
            'user_profiles',
            'p0001',
            'Unauthorized: user_id cannot be reassigned.',
          ),
          isTrue,
        );
        expect(
          PowerSyncService.isProtectedUserProfileRejectionForTest(
            'day_tasks',
            'P0001',
            'You have reached the Free limit of 10 tasks this week.',
          ),
          isFalse,
        );

        expect(
          PowerSyncService.shouldPreserveLocalRecordForTest('user_profiles'),
          isTrue,
        );
        expect(
          PowerSyncService.shouldPreserveLocalRecordForTest('user_settings'),
          isTrue,
        );
        expect(
          PowerSyncService.shouldPreserveLocalRecordForTest('day_tasks'),
          isFalse,
        );
      },
    );
  });
}
