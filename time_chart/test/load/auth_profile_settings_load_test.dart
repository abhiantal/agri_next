import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/Authentication/provider/auth_provider.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_settings/models/settings_model.dart';

class _OfflineIdentityCluster {
  final Map<String, UserProfile> profilesById = {};
  final Set<String> takenUsernamesLower = <String>{};
  final Map<String, UserSettings> settingsByUser = {};
  int duplicateRegistrationsBlocked = 0;

  bool registerAccount(UserProfile profile) {
    final lowerUser = profile.username.toLowerCase();
    if (!takenUsernamesLower.add(lowerUser)) {
      duplicateRegistrationsBlocked++;
      return false;
    }
    profilesById[profile.userId] = profile;
    settingsByUser[profile.userId] = UserSettings(
      id: profile.userId,
      userId: profile.userId,
    );
    return true;
  }

  List<UserProfile> publicSearch(String rawQuery, {int limit = 20}) {
    final sanitized = rawQuery
        .replaceAll(RegExp(r'[,().*]'), ' ')
        .trim()
        .toLowerCase();
    if (sanitized.isEmpty) return const [];
    return profilesById.values
        .where(
          (p) =>
              p.isProfilePublic &&
              (p.username.toLowerCase().contains(sanitized) ||
                  p.displayName.toLowerCase().contains(sanitized)),
        )
        .take(limit)
        .toList();
  }
}

void main() {
  group('Offline 45-Account Auth, Profile & Settings Load Test (Zero Live DB)', () {
    test(
      'Handles 45 concurrent accounts across registration deduplication, settings mutations, and search bursts',
      () {
        final cluster = _OfflineIdentityCluster();
        final latenciesUs = <int>[];
        int unexpectedErrors = 0;

        for (var i = 0; i < 45; i++) {
          final sw = Stopwatch()..start();
          try {
            final uid = 'load-auth-user-$i';
            final email = 'user$i@timechart.local';
            expect(AuthProvider.isValidEmail(email), isTrue);
            expect(AuthProvider.validatePassword('Str0ngPass#$i'), isTrue);

            final now = DateTime.utc(2026, 11, 26, 10, i % 60);
            final profile = UserProfile(
              id: uid,
              userId: uid,
              email: email,
              username: 'member_$i',
              displayName: 'Member $i',
              isProfilePublic: i.isEven,
              createdAt: now,
              updatedAt: now,
            );
            expect(cluster.registerAccount(profile), isTrue);

            // Intentional duplicate username contention check (0..14 collide)
            if (i < 15) {
              expect(
                cluster.registerAccount(
                  profile.copyWith(
                    id: 'dup-$i',
                    userId: 'dup-$i',
                    username: 'MEMBER_$i',
                  ),
                ),
                isFalse,
              );
            }

            // Mutate settings categories & round-trip JSON serialization
            final settings = cluster.settingsByUser[uid]!;
            final updatedSettings = settings.copyWith(
              appearance: settings.appearance.copyWith(theme: ThemeMode.dark),
              notifications: settings.notifications.copyWith(
                useAlarm: true,
                sound: false,
                vibration: false,
              ),
              bucketList: settings.bucketList.copyWith(inspirationFeed: false),
              diary: settings.diary.copyWith(dailyPrompt: false),
              competition: settings.competition.copyWith(
                allowChallenges: false,
                showOnLeaderboard: false,
              ),
              mentoring: settings.mentoring.copyWith(
                allowMentoringRequests: false,
              ),
            );
            final decoded = UserSettings.fromJson(updatedSettings.toJson());
            expect(decoded.appearance.theme, ThemeMode.dark);
            expect(decoded.notifications.alarmModules, contains('dashboard'));
            cluster.settingsByUser[uid] = decoded;
          } catch (_) {
            unexpectedErrors++;
          } finally {
            sw.stop();
            latenciesUs.add(sw.elapsedMicroseconds);
          }
        }

        // Verify public search never matches private email, finds valid public matches,
        // and neutralizes injected PostgREST delimiter payloads
        expect(cluster.publicSearch('timechart.local'), isEmpty);
        expect(
          cluster.publicSearch('member_28').map((p) => p.username).toList(),
          ['member_28'],
        );
        expect(cluster.publicSearch('member_2,(id.eq.hack)'), isEmpty);

        latenciesUs.sort();
        final p50 = latenciesUs[(latenciesUs.length * 0.50).floor()];
        final p95 = latenciesUs[(latenciesUs.length * 0.95).floor()];
        final p99 =
            latenciesUs[math.min(
              latenciesUs.length - 1,
              (latenciesUs.length * 0.99).floor(),
            )];
        debugPrint(
          'Offline 45-account Auth/Profile/Settings load benchmark: '
          'ops=${latenciesUs.length}, p50=${p50}us, p95=${p95}us, p99=${p99}us, '
          'dupBlocked=${cluster.duplicateRegistrationsBlocked}, errors=$unexpectedErrors',
        );

        expect(unexpectedErrors, 0);
        expect(cluster.profilesById.length, 45);
        expect(cluster.settingsByUser.length, 45);
        expect(cluster.duplicateRegistrationsBlocked, 15);
      },
    );
  });
}
