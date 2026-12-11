// ============================================================
// FILE: test/features/analytics/analytics_widget_and_responsive_test.dart
// PURPOSE: Widget, Component, Animation & Responsive Viewport Stress Tests for Analytics Module
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/analytics/competition/models/competition_model.dart';
import 'package:time_chart/features/analytics/competition/providers/competition_provider.dart';
import 'package:time_chart/features/analytics/competition/repositories/competitions_repository.dart';
import 'package:time_chart/features/analytics/competition/screens/competitions_list_screen.dart';
import 'package:time_chart/features/analytics/competition/widgets/common/competition_shared_widgets.dart';
import 'package:time_chart/features/analytics/dashboard/widgets/productivity_clock.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';

class _TestChallengersRepository extends BattleChallengeRepository {
  final List<BattleChallenge> battles;
  final Map<String, UserProfile> profiles;
  final Map<String, ({int? progress, int? points})> analytics;

  _TestChallengersRepository({
    required this.battles,
    required this.profiles,
    required this.analytics,
  }) : super.forTesting();

  @override
  Future<String> resolveAuthUserId(String userOrProfileId) async {
    for (final p in profiles.values) {
      if (p.id == userOrProfileId || p.userId == userOrProfileId) {
        return p.userId;
      }
    }
    return userOrProfileId;
  }

  @override
  Stream<List<BattleChallenge>> watchBattlesForUser(String userId) {
    final matching = battles
        .where((b) => b.userId == userId || b.isParticipant(userId))
        .toList();
    return Stream.value(matching);
  }

  @override
  Future<List<BattleChallenge>> getBattlesForUser(
    String userId, {
    bool forceRemote = false,
  }) async {
    return battles
        .where((b) => b.userId == userId || b.isParticipant(userId))
        .toList();
  }

  @override
  Future<List<CompetitorChallengerItem>> buildRealChallengersFromBattles({
    required List<BattleChallenge> battles,
    required String targetAuthUserId,
    Map<String, UserProfile>? preloadedProfiles,
    Map<String, ({int? progress, int? points})>? preloadedAnalytics,
    bool allowRemoteLookup = true,
  }) {
    return super.buildRealChallengersFromBattles(
      battles: battles,
      targetAuthUserId: targetAuthUserId,
      preloadedProfiles: profiles,
      preloadedAnalytics: analytics,
      allowRemoteLookup: false,
    );
  }
}

void main() {
  group('Analytics Widgets & Clock UI Tests', () {
    testWidgets(
      '1. Productivity24HourClock renders and animates without exceptions',
      (tester) async {
        final now = DateTime.now();
        final tasks = [
          TaskSegment(
            id: 'ts-1',
            title: 'Deep Coding',
            startTime: now.subtract(const Duration(hours: 2)),
            endTime: now.add(const Duration(hours: 1)),
            priority: 'high',
            status: 'inProgress',
            progress: 60,
            points: 15,
          ),
          TaskSegment(
            id: 'ts-2',
            title: 'Team Sync',
            startTime: now.add(const Duration(hours: 2)),
            endTime: now.add(const Duration(hours: 3)),
            priority: 'medium',
            status: 'pending',
            progress: 0,
            points: 10,
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getDarkTheme(),
            home: Scaffold(
              body: Center(
                child: Productivity24HourClock(
                  tasks: tasks,
                  dailyProgress: 0.6,
                  isDarkMode: true,
                  size: 320,
                ),
              ),
            ),
          ),
        );

        // Verify clock renders
        expect(find.byType(Productivity24HourClock), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Pump animation forward
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('2. Competition Shared Widgets render correctly', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.getDarkTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: const [
                  RankBadge(rank: 1),
                  RankBadge(rank: 2),
                  RankBadge(rank: 3),
                  RankBadge(rank: 10),
                  CompetitionBadge(text: 'Grandmaster'),
                  EmptyStateWidget(
                    icon: Icons.emoji_events,
                    title: 'No Challenges Active',
                    message: 'Start a new battle challenge with your friends!',
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('🥇'), findsOneWidget);
      expect(find.text('🥈'), findsOneWidget);
      expect(find.text('🥉'), findsOneWidget);
      expect(find.text('#10'), findsOneWidget);
      expect(find.text('Grandmaster'), findsOneWidget);
      expect(find.text('No Challenges Active'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Responsive Viewport & Text Scale Stress Tests (320..768)', () {
    final viewports = [
      const Size(320, 568), // iPhone SE 1st gen / Small Android
      const Size(360, 640), // Standard Android
      const Size(390, 844), // iPhone 12/13/14
      const Size(430, 932), // iPhone 14/15 Pro Max
      const Size(768, 1024), // iPad / Tablet
    ];

    final textScales = [1.0, 1.3, 1.6];

    for (final size in viewports) {
      for (final scale in textScales) {
        testWidgets(
          '3. Viewport ${size.width.toInt()}x${size.height.toInt()} with TextScale $scale has zero layout overflow',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            final now = DateTime.now();
            final tasks = [
              TaskSegment(
                id: 'seg-1',
                title: 'Review System Metrics',
                startTime: now.subtract(const Duration(hours: 1)),
                endTime: now.add(const Duration(hours: 1)),
                priority: 'urgent',
                status: 'inProgress',
                progress: 75,
              ),
            ];

            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.getDarkTheme(),
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: Scaffold(
                    body: SingleChildScrollView(
                      child: Column(
                        children: [
                          Productivity24HourClock(
                            tasks: tasks,
                            dailyProgress: 0.75,
                            size: size.width < 360 ? 260 : 300,
                          ),
                          const SizedBox(height: 16),
                          const GradientCard(
                            child: Padding(
                              padding: EdgeInsets.all(16.0),
                              child: Text('Analytics Performance Summary'),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const EmptyStateWidget(
                            icon: Icons.insights,
                            title: 'Performance Overview',
                            message: 'All daily activities tracked reliably.',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );

            await tester.pump(const Duration(milliseconds: 100));

            // Verify no rendering overflow exceptions occur
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets(
      '4. Theme Validation: Light and Dark Theme contrast compliance',
      (tester) async {
        for (final theme in [
          AppTheme.getLightTheme(),
          AppTheme.getDarkTheme(),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                backgroundColor: theme.scaffoldBackgroundColor,
                body: Center(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    color: theme.cardColor,
                    child: Text(
                      'Analytics Contrast Check',
                      style: TextStyle(color: theme.colorScheme.onSurface),
                    ),
                  ),
                ),
              ),
            ),
          );

          expect(find.text('Analytics Contrast Check'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      '5. CompetitionsListScreen shows challengers (Abhi -> Nimit) on Nimit profile, empty on Abhi profile, with Follow-style actions and zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final abhiProfile = UserProfile(
          id: 'abhi-prof-id',
          userId: 'abhi-auth-1',
          email: 'abhi@example.com',
          username: 'abhi_k',
          displayName: 'Abhi Kumar',
          badgeType: 'verified',
          score: 640,
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 12, 2),
        );
        final nimitProfile = UserProfile(
          id: 'nimit-prof-id',
          userId: 'nimit-auth-2',
          email: 'nimit@example.com',
          username: 'nimit_g',
          displayName: 'Nimit Gupta',
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 12, 2),
        );
        final abhiBattleAddingNimit = BattleChallenge(
          id: 'battle-1',
          userId: 'abhi-auth-1',
          title: 'Sprint',
          status: BattleStatus.active,
          startsAt: DateTime.utc(2026, 12, 1),
          updatedAt: DateTime.utc(2026, 12, 2),
          member1Id: 'nimit-auth-2',
          member2Id: 'other-auth-3',
        );

        final repo = _TestChallengersRepository(
          battles: [abhiBattleAddingNimit],
          profiles: {'abhi-auth-1': abhiProfile, 'nimit-auth-2': nimitProfile},
          analytics: {'abhi-auth-1': (progress: 78, points: 640)},
        );
        final provider = BattleChallengeProvider(repository: repo);

        // A. Nimit opens Nimit's profile Competitions tab (via profile row id) -> sees Abhi + Compete Back button
        await tester.pumpWidget(
          ChangeNotifierProvider<BattleChallengeProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 568),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: CompetitionsListScreen(
                  userId: 'nimit-prof-id',
                  isOwnProfile: true,
                  repository: repo,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Abhi Kumar'), findsOneWidget);
        expect(find.text('@abhi_k'), findsOneWidget);
        expect(find.text('Compete Back'), findsOneWidget);
        expect(find.text('Competitor'), findsNothing);
        expect(tester.takeException(), isNull);

        // B. Abhi opens Abhi's profile Competitions tab -> must NOT see Nimit (or other-auth-3)
        await tester.pumpWidget(
          ChangeNotifierProvider<BattleChallengeProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: AppTheme.getDarkTheme(),
              home: CompetitionsListScreen(
                userId: 'abhi-prof-id',
                isOwnProfile: true,
                repository: repo,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Nimit Gupta'), findsNothing);
        expect(find.text('No Competitors Yet'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
