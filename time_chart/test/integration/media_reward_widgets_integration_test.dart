import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/media_utility/drawing_painter.dart';
import 'package:time_chart/media_utility/media_studio/widgets/studio_waveform_visualizer.dart';
import 'package:time_chart/reward_tags/reward_manager.dart';
import 'package:time_chart/reward_tags/reward_scratch_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RewardManager.clearCache();
  });

  group('Media Utility & Reward Tags End-to-End Offline Integration', () {
    testWidgets(
      'RewardManager calculation -> JSON serialization -> PremiumRewardBox tap -> PremiumScratchCardPopup reveal flow',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.reset());

        final calculated = RewardManager.calculate(
          progress: 96,
          rating: 4.8,
          pointsEarned: 88,
          completedDays: 21,
          totalDays: 22,
          hoursPerDay: 3,
          taskStack: 3,
          source: RewardSource.dayTask,
          onTimeCompletion: true,
        );
        final roundTrip = RewardPackage.fromJson(calculated.toJson());
        expect(roundTrip.earned, isTrue);

        var claimed = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getDarkTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(size: const Size(412, 915), disableAnimations: true),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: PremiumRewardBox(
                  taskId: 'int-task-1',
                  taskType: 'day_task',
                  taskTitle: 'Finish Integration Flow',
                  rewardPackage: roundTrip,
                  onRewardClaimed: () => claimed = true,
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.byType(PremiumRewardBox), findsOneWidget);

        // Open scratch popup
        await tester.tap(find.byType(PremiumRewardBox));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));

        expect(find.byType(PremiumScratchCardPopup), findsOneWidget);

        // Swipe across >=32% of 28x28 cells on the card (step <= 20px so every grid cell registers)
        final center = tester.getCenter(find.byType(PremiumScratchCardPopup));
        for (int row = -6; row <= 5; row++) {
          await tester.timedDragFrom(
            center + Offset(-150, row * 30.0),
            const Offset(300, 0),
            const Duration(milliseconds: 280),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }

        // Allow _revealReward async SharedPreferences write + callback to complete
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(claimed, isTrue);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('scratched_int-task-1_day_task'), isTrue);
      },
    );

    testWidgets(
      'DrawingOverlayController + MediaDrawingPainter + StudioWaveformVisualizer integrate live state changes safely',
      (tester) async {
        final drawController = DrawingOverlayController();
        addTearDown(drawController.dispose);

        bool playing = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getDarkTheme(),
            home: StatefulBuilder(
              builder: (context, setState) {
                return Scaffold(
                  body: Column(
                    children: [
                      SizedBox(
                        width: 240,
                        height: 180,
                        child: ListenableBuilder(
                          listenable: drawController,
                          builder: (context, _) {
                            return CustomPaint(
                              painter: MediaDrawingPainter(
                                strokes: drawController.strokes,
                                currentStroke: drawController.currentStroke,
                                currentColor: drawController.currentColor,
                                strokeWidth: drawController.currentStrokeWidth,
                              ),
                            );
                          },
                        ),
                      ),
                      StudioWaveformVisualizer(
                        isPlaying: playing,
                        isRecording: false,
                        barCount: 16,
                      ),
                      ElevatedButton(
                        onPressed: () => setState(() => playing = !playing),
                        child: const Text('ToggleWave'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );

        drawController.startStroke(const Offset(10, 10));
        drawController.addPoint(const Offset(60, 45));
        drawController.addPoint(const Offset(120, 20));
        drawController.endStroke();

        await tester.pump();
        expect(drawController.strokes.length, 1);

        await tester.tap(find.text('ToggleWave'));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.text('ToggleWave'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
