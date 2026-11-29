import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/reward_tags/animated_reward_emoji.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/reward_tags/reward_scratch_card.dart';
import 'package:time_chart/widgets/bar_progress_indicator.dart';
import 'package:time_chart/widgets/circular_progress_indicator.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/feature_info_widgets.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/metric_indicators.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrapResponsive({
    required Widget child,
    required Size size,
    required double textScale,
    required bool isDark,
    bool disableAnimations = true,
    TextDirection textDirection = TextDirection.ltr,
  }) {
    return MaterialApp(
      theme: AppTheme.getLightTheme(),
      darkTheme: AppTheme.getDarkTheme(),
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      home: Directionality(
        textDirection: textDirection,
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: SingleChildScrollView(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }

  group('Responsive, Theme, RTL & Reduced-Motion Widget Tests', () {
    const viewports = <Size>[
      Size(320, 640),
      Size(360, 740),
      Size(412, 915),
      Size(768, 1024),
      Size(640, 360),
    ];
    const scales = <double>[1.0, 1.3, 1.6];

    final samplePkg = RewardPackage(
      earned: true,
      tier: RewardTier.crystal,
      rewardColor: '#06B6D4',
      tagName: 'Crystal Focus',
      tagReason: 'Consistent high quality completion across multiple blocks.',
      points: 85,
      source: RewardSource.dayTask,
      suggestion: 'Maintain daily focus intervals.',
      calculatedAt: DateTime.utc(2026, 11, 26),
    );

    testWidgets(
      'Widgets settle under disableAnimations across 320-768px viewports, 1.0-1.6x scales & light/dark themes',
      (tester) async {
        for (final size in viewports) {
          for (final scale in scales) {
            for (final isDark in [false, true]) {
              tester.view.physicalSize = size;
              tester.view.devicePixelRatio = 1.0;

              await tester.pumpWidget(
                wrapResponsive(
                  size: size,
                  textScale: scale,
                  isDark: isDark,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StandardBottomSheetHeader(
                        title: 'Media & Reward Overview',
                        subtitle: 'Verified responsive header layout',
                        icon: Icons.auto_awesome_rounded,
                        onClose: () {},
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          PremiumRewardBox(
                            taskId: 'w-1',
                            taskType: 'day_task',
                            taskTitle: 'Responsive Reward',
                            rewardPackage: samplePkg,
                          ),
                          const SizedBox(width: 12),
                          const AnimatedRewardEmoji(
                            tier: RewardTier.crystal,
                            size: 48,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const AdvancedProgressIndicator(
                        progress: 0.72,
                        futuristicStyle: true,
                        name: 'Streak Completion',
                      ),
                      const SizedBox(height: 8),
                      const CustomProgressIndicator(
                        progress: 0.65,
                        progressBarName: 'Weekly Target',
                      ),
                      const SizedBox(height: 8),
                      const FuturisticLoadingIndicator(radius: 14),
                      const SizedBox(height: 6),
                      const FuturisticLinearLoadingIndicator(value: 0.5),
                      const SizedBox(height: 8),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: CustomTextField(
                          label: 'Caption',
                          hint: 'Describe your milestone...',
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Wrap(
                        spacing: 8,
                        children: [
                          TaskMetricIndicator(
                            type: TaskMetricType.status,
                            value: TaskStatus.completed,
                          ),
                          TaskMetricIndicator(
                            type: TaskMetricType.posted,
                            value: {'posted': true, 'live': true},
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );

              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }
          }
        }
        addTearDown(() => tester.view.reset());
      },
    );

    testWidgets(
      'Indicators safely clamp NaN values and handle didUpdateWidget controller switches',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.reset());

        final c1 = TextEditingController(text: 'first');
        final c2 = TextEditingController(text: 'second');
        final f1 = FocusNode();
        final f2 = FocusNode();
        addTearDown(() {
          c1.dispose();
          c2.dispose();
          f1.dispose();
          f2.dispose();
        });

        await tester.pumpWidget(
          wrapResponsive(
            size: const Size(412, 915),
            textScale: 1.0,
            isDark: false,
            child: Column(
              children: [
                const AdvancedProgressIndicator(
                  progress: double.nan,
                  futuristicStyle: true,
                  shape: ProgressShape.circular,
                ),
                const CustomProgressIndicator(
                  progress: double.nan,
                  progressBarName: 'NaN Progress',
                ),
                const FuturisticLoadingIndicator(value: double.nan),
                const FuturisticLinearLoadingIndicator(value: double.infinity),
                CustomTextField(
                  controller: c1,
                  focusNode: f1,
                  obscureText: true,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Switch props via didUpdateWidget
        await tester.pumpWidget(
          wrapResponsive(
            size: const Size(412, 915),
            textScale: 1.0,
            isDark: true,
            textDirection: TextDirection.rtl,
            child: Column(
              children: [
                const AdvancedProgressIndicator(
                  progress: 0.85,
                  futuristicStyle: false,
                  shape: ProgressShape.arc,
                ),
                const CustomProgressIndicator(
                  progress: 0.85,
                  progressBarName: 'NaN Progress',
                ),
                const FuturisticLoadingIndicator(value: 0.85),
                const FuturisticLinearLoadingIndicator(value: 0.85),
                CustomTextField(
                  controller: c2,
                  focusNode: f2,
                  obscureText: false,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('second'), findsOneWidget);
        final editable = tester.widget<EditableText>(find.byType(EditableText));
        expect(editable.obscureText, isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FeatureInfoCard renders EliteFeatures.leaderboard & community cleanly without accidental widgets wording',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.reset());

        expect(EliteFeatures.leaderboard.whatItDoes, contains('community'));
        expect(
          EliteFeatures.leaderboard.whatItDoes.toLowerCase(),
          isNot(contains('widgets')),
        );
        expect(EliteFeatures.community.howItWorks, contains('community'));
        expect(
          EliteFeatures.community.howItHelps.toLowerCase(),
          isNot(contains('widgets')),
        );

        await tester.pumpWidget(
          wrapResponsive(
            size: const Size(360, 800),
            textScale: 1.2,
            isDark: true,
            child: const FeatureInfoCard(feature: EliteFeatures.community),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ELITE COMMUNITIES'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
