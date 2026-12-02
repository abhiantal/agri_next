import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/media_utility/color_filters.dart';
import 'package:time_chart/media_utility/media_asset_model.dart';
import 'package:time_chart/media_utility/media_studio/models/studio_media_model.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/reward_tags/animated_reward_emoji.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/reward_tags/reward_scratch_card.dart';
import 'package:time_chart/user_settings/screens/all_plans_screen.dart';
import 'package:time_chart/widgets/bar_progress_indicator.dart';
import 'package:time_chart/widgets/circular_progress_indicator.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/widgets/feature_info_widgets.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/global_sync_status_banner.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/metric_indicators.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (MethodCall methodCall) async => ['wifi'],
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RewardManager.clearCache();
  });

  group('Media Utility, Reward Tags & Shared Widgets System Smoke Tests', () {
    test(
      'Core singletons, studio models, filters, logger, and AllPlans route resolve cleanly',
      () {
        logD('smoke debug');
        logI('smoke info');
        logW('smoke warn');
        logE('smoke error');

        expect(UniversalMediaService(), same(mediaService));
        expect(ColorFilters.getAllFilters(), isNotEmpty);

        final track = StudioAudioTrack(
          id: 'trk-1',
          title: 'Focus Ambient',
          artist: 'TimeChart',
          duration: '01:30',
          pathOrUrl: 'local/ambient.m4a',
          isLocal: true,
        );
        expect(track.copyWith(volume: 0.5).volume, 0.5);

        final studioResult = MediaStudioResult(
          assets: <MediaAssetModel>[],
          mediaFiles: <EnhancedMediaFile>[],
          audioTrack: track,
        );
        expect(studioResult.audioTrack?.id, 'trk-1');

        final routeWidget = AppRoutes.resolveAppPathToWidget('/squad');
        expect(routeWidget, isA<AllPlansScreen>());
        expect(
          ErrorHandler.formatErrorMessage('Failed host lookup'),
          contains('No internet connection'),
        );
      },
    );

    testWidgets(
      'Primary public widgets across all 3 modules mount together in one smoke tree without exception',
      (tester) async {
        final pkg = RewardManager.calculate(
          progress: 80,
          rating: 4.5,
          pointsEarned: 60,
          completedDays: 7,
          totalDays: 8,
          hoursPerDay: 2,
          taskStack: 2,
          source: RewardSource.weekTask,
          onTimeCompletion: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getLightTheme(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(412, 915),
                disableAnimations: true,
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      const GlobalSyncStatusBanner(),
                      const StandardBottomSheetHeader(
                        title: 'Smoke Sheet',
                        subtitle: 'Smoke Verification',
                      ),
                      const FeatureInfoCard(feature: EliteFeatures.dayTasks),
                      PremiumRewardBox(
                        taskId: 'smoke-r1',
                        taskType: 'week_task',
                        taskTitle: 'Smoke Test',
                        rewardPackage: pkg,
                      ),
                      const AnimatedRewardEmoji(tier: RewardTier.ember),
                      const AdvancedProgressIndicator(progress: 0.8),
                      const CustomProgressIndicator(
                        progress: 0.8,
                        progressBarName: 'Smoke Progress',
                      ),
                      const FuturisticLoadingIndicator(value: 0.8),
                      const FuturisticLinearLoadingIndicator(value: 0.8),
                      const CustomTextField(label: 'Smoke Field'),
                      const TaskMetricIndicator(
                        type: TaskMetricType.rating,
                        value: 4.8,
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 98,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: ColorFilters.getAllFilters().map((f) {
                            final name = f['name'] as String;
                            return SnapchatFilterLensCard(
                              filterName: name,
                              emoji: f['emoji'] as String?,
                              accentColor: f['accent'] as Color?,
                              isSelected: name == 'Clarendon',
                              previewChild: const ColoredBox(
                                color: Color(0xFF1E293B),
                              ),
                              onTap: () {},
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
