import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/Authentication/provider/auth_provider.dart';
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
}
