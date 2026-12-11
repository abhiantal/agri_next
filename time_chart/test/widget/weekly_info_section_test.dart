import 'package:flutter/material.dart' hide Feedback;
import 'package:flutter_test/flutter_test.dart' hide Description;
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/weekly_info_section.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart'
    as wt;

Widget _wrap({
  required Widget child,
  ThemeData? theme,
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.getDarkTheme(),
    home: MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
        disableAnimations: true,
      ),
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

void main() {
  group('LongGoalModel & WeekTaskModel Day-by-Day Builders', () {
    test(
      'LongGoalModel.buildWeekDayPlans resolves Completed, Overdue, Missed, Pending, Upcoming & Rest days accurately',
      () {
        // Fixed reference Wednesday 2026-12-02 10:00 AM
        final now = DateTime(2026, 12, 2, 10, 0);

        final goal = LongGoalModel(
          id: 'lg-day-status-1',
          title: 'Distributed Systems Sprint',
          timeline: const Timeline(
            workingDays: [
              'Monday',
              'Tuesday',
              'Wednesday',
              'Thursday',
              'Friday',
            ],
            startDate: '2026-11-30',
            endDate: '2026-12-20',
            dailyTimeSlot: DailyTimeSlot(startTime: '08:00', endTime: '20:00'),
          ),
          weeklyInfo: const WeeklyInfo(
            currentWeek: 'week_1',
            totalWeeks: 1,
            weeks: [
              Weeks(
                weekId: 'week_1',
                weekNumber: 1,
                weeklyGoal: 'Complete consensus & state machine drills',
                startDate: '2026-11-30',
                endDate: '2026-12-06',
                weeklyPlan: WeeklyPlan(
                  milestone: 'Ship Raft prototype',
                  focusAreas: ['Raft', 'Testing'],
                  dailyBreakdown: {
                    'Monday': 'Read Raft paper section 5',
                    'tue': 'Code leader election',
                    'Wednesday': 'Write safety invariants',
                    'Thursday': 'Benchmark replication',
                    'Friday': 'Final chaos run',
                  },
                ),
              ),
            ],
          ),
          feedback: const Feedback(
            weeklyLogs: [
              WeeklyLog(
                weekId: 'week_1',
                weekNumber: 1,
                dailyFeedbacks: [
                  DailyFeedbackEntry(
                    dayId: 'day_2026_11_30',
                    scheduledDate: '2026-11-30',
                    feedbackDate: '2026-11-30T18:00:00',
                    content: FeedbackContent(
                      feedbackCount: 1,
                      feedbackText: 'Finished notes and state diagram.',
                    ),
                    metrics: DailyMetrics(
                      isComplete: true,
                      status: 'completed',
                      progress: 100,
                      pointsEarned: 40,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

        final weeks = goal.buildWeekViewDataList(now: now);
        expect(weeks, hasLength(1));

        final w = weeks.first;
        expect(w.isCurrentWeek, isTrue);
        expect(w.dayPlans, hasLength(7));
        expect(w.completedDays, 1);
        expect(w.overdueDays, 1);
        expect(w.pendingDays, 3); // Wed (pending) + Thu + Fri (upcoming)
        expect(w.totalScheduledDays, 5);

        // Monday Nov 30 -> Completed
        expect(w.dayPlans[0].dayName, 'Monday');
        expect(w.dayPlans[0].status, WeekDayPlanStatus.completed);
        expect(w.dayPlans[0].planText, 'Read Raft paper section 5');
        expect(w.dayPlans[0].pointsEarned, 40);

        // Tuesday Dec 01 -> Overdue (past, active goal window, no feedback)
        expect(w.dayPlans[1].dayName, 'Tuesday');
        expect(w.dayPlans[1].status, WeekDayPlanStatus.overdue);
        expect(w.dayPlans[1].planText, 'Code leader election');
        expect(w.dayPlans[1].penaltyPoints, greaterThan(0));

        // Wednesday Dec 02 -> Pending (today before 20:00 deadline)
        expect(w.dayPlans[2].dayName, 'Wednesday');
        expect(w.dayPlans[2].status, WeekDayPlanStatus.pending);
        expect(w.dayPlans[2].isToday, isTrue);
        expect(w.dayPlans[2].planText, 'Write safety invariants');

        // Thursday Dec 03 & Friday Dec 04 -> Upcoming
        expect(w.dayPlans[3].status, WeekDayPlanStatus.upcoming);
        expect(w.dayPlans[4].status, WeekDayPlanStatus.upcoming);

        // Saturday Dec 05 & Sunday Dec 06 -> Rest Day
        expect(w.dayPlans[5].status, WeekDayPlanStatus.restDay);
        expect(w.dayPlans[5].isScheduled, isFalse);
        expect(w.dayPlans[6].status, WeekDayPlanStatus.restDay);
        expect(w.dayPlans[6].isScheduled, isFalse);

        // Once goal ends without Tue feedback, Tuesday transitions to Missed
        final endedWeeks = goal.buildWeekViewDataList(
          now: DateTime(2026, 12, 22, 12, 0),
        );
        expect(endedWeeks.first.dayPlans[1].status, WeekDayPlanStatus.missed);
        expect(endedWeeks.first.missedDays, 4); // Tue, Wed, Thu, Fri
      },
    );

    test(
      'LongGoalModel handles date-less dailyBreakdown fallback & weeklyLogs-only goals',
      () {
        final datelessGoal = LongGoalModel(
          id: 'lg-dateless',
          weeklyInfo: const WeeklyInfo(
            weeks: [
              Weeks(
                weekNumber: 2,
                isCompleted: true,
                weeklyPlan: WeeklyPlan(
                  dailyBreakdown: {
                    'Friday': 'Review week notes',
                    'Monday': 'Kickoff setup',
                  },
                ),
              ),
            ],
          ),
        );
        final list = datelessGoal.buildWeekViewDataList(
          now: DateTime(2026, 12, 2),
        );
        expect(list, hasLength(1));
        expect(list.first.dayPlans.map((d) => d.dayName).toList(), [
          'Monday',
          'Friday',
        ]);
        expect(
          list.first.dayPlans.every(
            (d) => d.status == WeekDayPlanStatus.completed,
          ),
          isTrue,
        );

        final logsOnlyGoal = LongGoalModel(
          id: 'lg-logs-only',
          feedback: const Feedback(
            weeklyLogs: [
              WeeklyLog(
                weekNumber: 1,
                dailyFeedbacks: [
                  DailyFeedbackEntry(
                    dayOfWeek: 'Monday',
                    scheduledDate: '2026-11-30',
                    metrics: DailyMetrics(status: 'missed', penaltyPoints: 100),
                  ),
                ],
              ),
            ],
          ),
        );
        final logsWeeks = logsOnlyGoal.buildWeekViewDataList(
          now: DateTime(2026, 12, 2),
        );
        expect(logsWeeks, hasLength(1));
        expect(logsWeeks.first.dayPlans.first.status, WeekDayPlanStatus.missed);
        expect(logsWeeks.first.missedDays, 1);
      },
    );

    test(
      'WeekTaskModel.buildWeekViewDataList maps scheduled, missed, completed & pending days',
      () {
        final now = DateTime(2026, 12, 2, 10, 0);
        final task = wt.WeekTaskModel(
          id: 'wt-day-1',
          aboutTask: const wt.AboutTask(taskName: 'Deep Focus Algorithms'),
          timeline: const wt.Timeline(
            startDate: '2026-11-30',
            endDate: '2026-12-06',
            workingDays: ['Monday', 'Tuesday', 'Wednesday', 'Friday'],
            dailyTimeSlot: wt.DailyTimeSlot(
              startTime: '09:00',
              endTime: '18:00',
            ),
          ),
          weeklyInfo: const wt.WeeklyInfo(
            weeks: [
              wt.Week(
                weekId: 'w1',
                weekNumber: 1,
                startDate: '2026-11-30',
                endDate: '2026-12-06',
              ),
            ],
          ),
          feedback: const wt.Feedback(
            dailyProgressList: wt.DailyProgressList(
              dailyFeedbacks: [
                wt.DailyFeedback(
                  dayId: 'day_1',
                  dayOfWeek: 'Monday',
                  scheduledDate: '2026-11-30',
                  feedbackCount: 1,
                  content: wt.FeedbackContent(
                    feedbackText: 'Solved graph problems',
                  ),
                  metrics: wt.DailyMetrics(
                    isComplete: true,
                    status: 'completed',
                    progress: 100,
                    pointsEarned: 30,
                  ),
                ),
              ],
            ),
          ),
        );

        final weekList = task.buildWeekViewDataList(now: now);
        expect(weekList, hasLength(1));
        final plans = weekList.first.dayPlans;
        expect(plans, hasLength(7));
        expect(plans[0].status, WeekDayPlanStatus.completed); // Mon
        expect(plans[1].status, WeekDayPlanStatus.missed); // Tue past
        expect(plans[2].status, WeekDayPlanStatus.inProgress); // Wed 10:00 AM
        expect(plans[3].status, WeekDayPlanStatus.restDay); // Thu unscheduled
        expect(plans[4].status, WeekDayPlanStatus.upcoming); // Fri future
      },
    );
  });

  group('WeeklyInfoSection Day-by-Day UI, Distinct Colors & Filters', () {
    List<WeekViewData> richMixedWeeks() => [
      WeekViewData(
        weekLabel: 'Week 1',
        weekNumber: 1,
        startDate: DateTime(2026, 11, 30),
        endDate: DateTime(2026, 12, 6),
        isCurrentWeek: true,
        goalText: 'Complete architecture milestones & daily checkpoints.',
        milestone: 'Zero missed critical sessions',
        progress: 60,
        completedDays: 2,
        missedDays: 1,
        overdueDays: 1,
        pendingDays: 2,
        totalScheduledDays: 6,
        pointsEarned: 90,
        penaltyPoints: 20,
        netPoints: 70,
        streakDays: 2,
        rating: 4.5,
        consistencyPercentage: 75,
        dayPlans: [
          WeekDayPlanItem(
            dayName: 'Monday',
            date: DateTime(2026, 11, 30),
            status: WeekDayPlanStatus.completed,
            planText: 'Draft event schema & indexes',
            note: 'Completed on schedule',
            pointsEarned: 45,
            progress: 100,
          ),
          WeekDayPlanItem(
            dayName: 'Tuesday',
            date: DateTime(2026, 12, 1),
            status: WeekDayPlanStatus.missed,
            planText: 'Write RLS policy matrix',
            note: 'Missed · -100 pts',
            penaltyPoints: 100,
          ),
          WeekDayPlanItem(
            dayName: 'Wednesday',
            date: DateTime(2026, 12, 2),
            status: WeekDayPlanStatus.overdue,
            planText: 'Benchmark query planner latency',
            note: 'Overdue · -10 pts',
            penaltyPoints: 10,
          ),
          WeekDayPlanItem(
            dayName: 'Thursday',
            date: DateTime(2026, 12, 3),
            status: WeekDayPlanStatus.pending,
            planText: 'Implement retry queue backoff',
            note: 'Pending today · due by 08:00 PM',
            isToday: true,
          ),
          WeekDayPlanItem(
            dayName: 'Friday',
            date: DateTime(2026, 12, 4),
            status: WeekDayPlanStatus.upcoming,
            planText: 'Run end-to-end load simulation',
            note: 'Upcoming scheduled session',
          ),
          WeekDayPlanItem(
            dayName: 'Saturday',
            date: DateTime(2026, 12, 5),
            status: WeekDayPlanStatus.restDay,
            note: 'Rest / off day',
            isScheduled: false,
          ),
        ],
      ),
    ];

    testWidgets(
      'Renders day-by-day status cards with distinct colors, TODAY badge, and interactive filter chips',
      (tester) async {
        WeekDayPlanItem? tappedDay;

        await tester.pumpWidget(
          _wrap(
            theme: AppTheme.getDarkTheme(),
            child: WeeklyInfoSection(
              weeks: richMixedWeeks(),
              accent: const Color(0xFF06B6D4),
              currentWeekLabel: 'Week 1',
              isOwner: true,
              onDayTap: (_, day) => tappedDay = day,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Day-by-Day Status Overview'), findsOneWidget);
        expect(find.text('Daily Action Plan'), findsOneWidget);
        expect(find.text('TODAY'), findsOneWidget);
        expect(find.text('Draft event schema & indexes'), findsOneWidget);
        expect(find.text('Write RLS policy matrix'), findsOneWidget);
        expect(find.text('Benchmark query planner latency'), findsOneWidget);
        expect(find.text('Implement retry queue backoff'), findsOneWidget);
        expect(find.text('Run end-to-end load simulation'), findsOneWidget);

        // Verify distinct status pill colors are rendered inside day cards
        Color pillColor(String text) =>
            (tester.widget<Text>(find.text(text).first).style!.color)!;
        final cCompleted = pillColor('Completed');
        final cMissed = pillColor('Missed');
        final cOverdue = pillColor('Overdue');
        final cPending = pillColor('Pending');
        final cUpcoming = pillColor('Upcoming');
        expect({
          cCompleted,
          cMissed,
          cOverdue,
          cPending,
          cUpcoming,
        }, hasLength(5));

        // Filter to Missed only
        final missedFilter = find.text('Missed (1)');
        expect(missedFilter, findsOneWidget);
        await tester.ensureVisible(missedFilter);
        await tester.tap(missedFilter);
        await tester.pumpAndSettle();

        expect(find.text('Write RLS policy matrix'), findsOneWidget);
        expect(find.text('Draft event schema & indexes'), findsNothing);

        // Tapping a day card triggers onDayTap
        await tester.tap(find.text('Write RLS policy matrix'));
        await tester.pumpAndSettle();
        expect(tappedDay?.dayName, 'Tuesday');

        // Restore All
        await tester.tap(find.text('All (6)'));
        await tester.pumpAndSettle();
        expect(find.text('Draft event schema & indexes'), findsOneWidget);
      },
    );

    testWidgets(
      'Renders cleanly across 320..768px & 1.0x/1.6x text scale in Light and Dark themes without overflow',
      (tester) async {
        final matrix = <(Size, double, Brightness)>[
          (const Size(320, 568), 1.0, Brightness.light),
          (const Size(320, 568), 1.6, Brightness.dark),
          (const Size(360, 640), 1.3, Brightness.light),
          (const Size(768, 1024), 1.6, Brightness.dark),
          (const Size(844, 390), 1.3, Brightness.light),
        ];

        for (final (size, scale, brightness) in matrix) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            _wrap(
              theme: brightness == Brightness.dark
                  ? AppTheme.getDarkTheme()
                  : AppTheme.getLightTheme(),
              size: size,
              textScale: scale,
              child: WeeklyInfoSection(
                weeks: richMixedWeeks(),
                accent: const Color(0xFF00BCD4),
                isOwner: true,
                currentWeekLabel: 'Week 1',
              ),
            ),
          );
          await tester.pumpAndSettle();
        }
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'Handles privacy lock, empty state, and fallback dailyBreakdown',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            child: const WeeklyInfoSection(
              weeks: [],
              accent: Color(0xFF00BCD4),
              isVisible: false,
              isOwner: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Weekly info is Private'), findsOneWidget);
        expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);

        await tester.pumpWidget(
          _wrap(
            child: const WeeklyInfoSection(
              weeks: [],
              accent: Color(0xFF00BCD4),
              isVisible: true,
              isOwner: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('No Weekly Data'), findsOneWidget);

        // Fallback without explicit dayPlans uses dailyBreakdown + pendingDates
        await tester.pumpWidget(
          _wrap(
            child: WeeklyInfoSection(
              accent: const Color(0xFF00BCD4),
              weeks: [
                WeekViewData(
                  weekLabel: 'Week 1',
                  weekNumber: 1,
                  isCurrentWeek: true,
                  startDate: DateTime(2026, 6, 1),
                  endDate: DateTime(2026, 6, 7),
                  dailyBreakdown: const {
                    'Monday': 'Read spec',
                    'Wednesday': 'Build tests',
                  },
                  pendingDates: const ['2026-06-03'],
                  completedDays: 1,
                  missedDays: 0,
                  totalScheduledDays: 2,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Read spec'), findsOneWidget);
        expect(find.text('Build tests'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
