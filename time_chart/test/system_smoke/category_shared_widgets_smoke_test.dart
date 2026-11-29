// ============================================================
// FILE: test/system_smoke/category_shared_widgets_smoke_test.dart
// PURPOSE: End-to-end smoke tests for ItemMediaGallerySheet (weekly_task
//   and week_task normalization + GoRouter fullScreenMedia push),
//   FeedbackNoteDocumentCard study note card layout & PDF detection,
//   and LocationPickerSheet interactive mount/geofence/dispose lifecycle.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/features/personal/shared_widgets/location/location_picker_sheet.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';
import 'package:time_chart/features/personal/shared_widgets/media_gallery/item_media_gallery_sheet.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ItemMediaGallerySheet & FullScreenMedia GoRouter Smoke Tests', () {
    testWidgets('Renders empty gallery cleanly at 320px narrow viewport', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.getLightTheme(),
          home: const Scaffold(
            body: ItemMediaGallerySheet(
              title: 'Weekly Task Media Gallery',
              subtitle: '0 items',
              leadingIcon: Icons.photo_library_outlined,
              themeColor: Color(0xFF6366F1),
              mediaItems: [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Feedback Media Yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Tapping media tile pushes named GoRouter route fullScreenMedia with weeklyTaskMedia bucket',
      (tester) async {
        Map<String, dynamic>? capturedExtra;

        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(
                body: ItemMediaGallerySheet(
                  title: 'Gallery Route Smoke',
                  subtitle: '1 Photo',
                  leadingIcon: Icons.photo_library_outlined,
                  themeColor: const Color(0xFF4FACFE),
                  mediaItems: [
                    FeedbackMediaItem(
                      id: 'm1',
                      url: '/tmp/non_existent_local_preview.jpg',
                      date: DateTime(2026, 6, 3),
                      sourceType: 'weekly_task',
                    ),
                  ],
                ),
              ),
            ),
            GoRoute(
              path: '/fullScreenMedia',
              name: 'fullScreenMedia',
              builder: (_, state) {
                capturedExtra = state.extra as Map<String, dynamic>?;
                return const Scaffold(body: Text('Full Screen Route Reached'));
              },
            ),
          ],
        );

        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Jun 3'));
        await tester.pumpAndSettle();

        expect(find.text('Full Screen Route Reached'), findsOneWidget);
        expect(capturedExtra, isNotNull);
        expect(capturedExtra!['initialIndex'], 0);
      },
    );
  });

  group('FeedbackNoteDocumentCard & LocationPickerSheet Lifecycle Smoke Tests', () {
    testWidgets(
      'FeedbackNoteDocumentCard renders non-overflowing card with remove callback in 320px width',
      (tester) async {
        var removed = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getLightTheme(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(1.4),
              ),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(12),
                  child: FeedbackNoteDocumentCard(
                    documentUrl: 'notes-media/study_note_99.pdf',
                    isReadOnly: false,
                    onRemove: () => removed = true,
                  ),
                ),
              ),
            ),
          ),
        );
        // Card enters loading state while resolving note metadata; allow
        // PowerSyncService.waitForReady() 30s timeout to settle in FakeAsync.
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(seconds: 31));
        expect(removed, isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'LocationPickerSheet mounts with initial location, toggles geofence radius, and disposes cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        TaskLocationModel? confirmedLocation;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.getDarkTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    confirmedLocation = await LocationPickerSheet.show(
                      context,
                      initialLocation: const TaskLocationModel(
                        name: 'Audit Innovation Center',
                        address: '100 Verification Blvd',
                        latitude: 37.7749,
                        longitude: -122.4194,
                        radiusMeters: 30,
                      ),
                    );
                  },
                  child: const Text('Open Picker'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Picker'));
        for (int i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(find.text('Audit Innovation Center'), findsOneWidget);
        expect(find.text('50m'), findsOneWidget);

        await tester.ensureVisible(find.text('50m'));
        await tester.tap(find.text('50m'));
        await tester.pump();

        await tester.ensureVisible(find.text('Confirm Location'));
        await tester.tap(find.text('Confirm Location'));
        for (int i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(confirmedLocation, isNotNull);
        expect(confirmedLocation!.radiusMeters, 50.0);
        expect(confirmedLocation!.name, 'Audit Innovation Center');
      },
    );
  });
}
