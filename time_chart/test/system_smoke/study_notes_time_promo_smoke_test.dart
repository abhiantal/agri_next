// ============================================================
// FILE: test/system_smoke/study_notes_time_promo_smoke_test.dart
// PURPOSE: End-to-end navigation, module hub rendering, alarm delegation
//   boundaries, and entitlement smoke checks for study_notes & time_promo.
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/study_notes/notebook/providers/note_provider.dart';
import 'package:time_chart/features/study_notes/notebook/repositories/note_repository.dart';
import 'package:time_chart/features/study_notes/studybook/providers/study_library_provider.dart';
import 'package:time_chart/features/study_notes/studybook/repositories/study_subject_repository.dart';
import 'package:time_chart/features/study_notes/studybook/screens/notebook_studybook_home_screen.dart';
import 'package:time_chart/features/time_promo/Timekeeper/screens/pomodoro_timekeeper_home_screen.dart';
import 'package:time_chart/features/time_promo/Timekeeper/services/timekeeper_alarm_service.dart';
import 'package:time_chart/subscription/models/subscription_models.dart';
import 'package:time_chart/subscription/services/entitlement_guard.dart';

class _MockNoteRepo extends Mock implements NoteRepository {}

class _MockSubjectRepo extends Mock implements StudySubjectRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/connectivity'),
          (MethodCall call) async => ['wifi'],
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (MethodCall call) async => 1,
        );
  });

  group('Study Notes & Time Promo System Smoke Contracts', () {
    test(
      'AlarmManagerService delegates 500000..899999 hardware IDs matching TimekeeperAlarmService',
      () {
        final alarmFile = File(
          'lib/notifiations_alarm/alarm_manager_service.dart',
        );
        expect(alarmFile.existsSync(), isTrue);
        final source = alarmFile.readAsStringSync();
        expect(
          source,
          contains('alarmSettings.id >= 500000 && alarmSettings.id < 900000'),
        );
        expect(
          source,
          contains(
            'TimekeeperAlarmService.instance.presentRingingAlarmFromSettings',
          ),
        );

        for (final id in [1, 100, 399998, 500001, 1732567890]) {
          final hwId = TimekeeperAlarmService.instance.getHardwareId(id);
          expect(hwId, greaterThanOrEqualTo(500000));
          expect(hwId, lessThan(900000));
        }
      },
    );

    testWidgets(
      'EntitlementGuard enforces Free, Pro, and Ultimate limits without runtime errors',
      (tester) async {
        late BuildContext capturedCtx;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                capturedCtx = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        const freeEnt = UserEntitlements(tier: SubscriptionTier.free);
        const proEnt = UserEntitlements(tier: SubscriptionTier.pro);
        const ultEnt = UserEntitlements(tier: SubscriptionTier.ultimate);

        expect(
          EntitlementGuard.canCreateSubject(
            context: capturedCtx,
            currentSubjectCount: 0,
            entitlements: freeEnt,
          ),
          isTrue,
        );
        expect(
          EntitlementGuard.canCreateSubject(
            context: capturedCtx,
            currentSubjectCount: 4,
            entitlements: proEnt,
          ),
          isTrue,
        );
        expect(
          EntitlementGuard.canCreateEverydayNote(
            context: capturedCtx,
            currentNoteCount: 14,
            entitlements: freeEnt,
          ),
          isTrue,
        );
        expect(
          EntitlementGuard.canCreateAlarm(
            context: capturedCtx,
            currentAlarmCount: 1,
            entitlements: freeEnt,
          ),
          isTrue,
        );
        expect(
          EntitlementGuard.canAccessSoundscape(
            context: capturedCtx,
            soundscapeId: 'none',
            entitlements: freeEnt,
          ),
          isTrue,
        );
        expect(
          EntitlementGuard.canAccessSoundscape(
            context: capturedCtx,
            soundscapeId: 'binaural40Hz',
            entitlements: ultEnt,
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'NotebookStudybookHomeScreen & PomodoroTimekeeperHomeScreen smoke render & tab switch',
      (tester) async {
        final mockNoteRepo = _MockNoteRepo();
        final mockSubRepo = _MockSubjectRepo();
        when(() => mockNoteRepo.currentUserId).thenReturn('smoke-user');
        when(() => mockNoteRepo.getNotes(any())).thenAnswer((_) async => []);
        when(
          () => mockNoteRepo.watchNotes(any()),
        ).thenAnswer((_) => Stream.value([]));
        when(() => mockSubRepo.currentUserId).thenReturn('smoke-user');
        when(
          () => mockSubRepo.watchSubjects(any()),
        ).thenAnswer((_) => Stream.value([]));

        final noteProv = NoteProvider.withRepository(
          repository: mockNoteRepo,
          autoLoad: false,
        );
        final libProv = StudyLibraryProvider(repository: mockSubRepo);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<NoteProvider>.value(value: noteProv),
              ChangeNotifierProvider<StudyLibraryProvider>.value(
                value: libProv,
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.getLightTheme(),
              home: const NotebookStudybookHomeScreen(),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Everyday Notes'), findsOneWidget);

        await tester.tap(find.text('StudyBook'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getLightTheme(),
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(320, 568),
                disableAnimations: true,
              ),
              child: PomodoroTimekeeperHomeScreen(),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Focus Timer'), findsOneWidget);
        expect(find.text('Alarm Clock'), findsOneWidget);

        // Dispose trees and drain background PowerSync connectivity probe timers.
        await tester.pumpWidget(const SizedBox.shrink());
        noteProv.dispose();
        libProv.dispose();
        await tester.pump(const Duration(seconds: 5));
      },
    );
  });
}
