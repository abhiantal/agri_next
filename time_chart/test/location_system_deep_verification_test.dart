import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide Description;
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_selector_card.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart'
    as day;
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart'
    as week;
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/features/personal/task_model/week_task/widgets/grid_task_card.dart';
import 'package:time_chart/features/personal/task_model/long_goal/widgets/long_goal_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('1. TaskLocationModel Core Unit Tests', () {
    test('1.1 Full JSON serialization & deserialization roundtrip', () {
      const original = TaskLocationModel(
        name: 'Google Tech HQ',
        address: '1600 Amphitheatre Pkwy, Mountain View, CA',
        latitude: 37.4220656,
        longitude: -122.0840897,
        radiusMeters: 35.0,
        city: 'Mountain View',
        country: 'USA',
      );

      final json = original.toJson();
      expect(json['name'], 'Google Tech HQ');
      expect(json['address'], '1600 Amphitheatre Pkwy, Mountain View, CA');
      expect(json['latitude'], 37.4220656);
      expect(json['longitude'], -122.0840897);
      expect(json['radius_meters'], 35.0);
      expect(json['city'], 'Mountain View');
      expect(json['country'], 'USA');

      final reconstructed = TaskLocationModel.fromJson(json);
      expect(reconstructed.name, original.name);
      expect(reconstructed.address, original.address);
      expect(reconstructed.latitude, original.latitude);
      expect(reconstructed.longitude, original.longitude);
      expect(reconstructed.radiusMeters, original.radiusMeters);
      expect(reconstructed.city, original.city);
      expect(reconstructed.country, original.country);
      expect(reconstructed.isNotEmpty, isTrue);
      expect(reconstructed.isEmpty, isFalse);
    });

    test('1.2 Default values, null safety and fallback radius', () {
      final json = {
        'name': 'Gym Fitness Center',
        'latitude': 28.6139,
        'longitude': 77.2090,
      };

      final location = TaskLocationModel.fromJson(json);
      expect(location.name, 'Gym Fitness Center');
      expect(location.address, isNull);
      expect(location.radiusMeters, 30.0); // Default geofence radius is 30m
      expect(location.city, isNull);
      expect(location.isNotEmpty, isTrue);
      expect(location.accuracyLabel, 'Building / Venue (25-35m)');
    });

    test('1.3 Empty checks and invalid coordinates verification', () {
      const emptyLoc = TaskLocationModel.empty();
      expect(emptyLoc.isEmpty, isTrue);
      expect(emptyLoc.isNotEmpty, isFalse);

      const zeroCoordsLoc = TaskLocationModel(
        name: '',
        latitude: 0.0,
        longitude: 0.0,
      );
      expect(zeroCoordsLoc.isEmpty, isTrue);
      expect(zeroCoordsLoc.isNotEmpty, isFalse);

      const validLoc = TaskLocationModel(
        name: 'Study Cafe',
        latitude: 12.9716,
        longitude: 77.5946,
      );
      expect(validLoc.isNotEmpty, isTrue);
      expect(validLoc.isEmpty, isFalse);
    });

    test('1.4 copyWith updates target fields accurately', () {
      const base = TaskLocationModel(
        name: 'Old Library',
        latitude: 40.7128,
        longitude: -74.0060,
        radiusMeters: 20.0,
      );

      final updated = base.copyWith(
        name: 'New Central Library',
        radiusMeters: 50.0,
      );

      expect(updated.name, 'New Central Library');
      expect(updated.latitude, 40.7128);
      expect(updated.longitude, -74.0060);
      expect(updated.radiusMeters, 50.0);
    });
  });

  group('2. Day Task Location System Integration', () {
    test('2.1 DayTaskModel embeds and persists location in about_task', () {
      final sampleDayTaskJson = {
        'id': 'day-task-101',
        'task_id': 'day-task-101',
        'user_id': 'user-123',
        'about_task': {
          'task_name': 'Morning High-Intensity Workout',
          'task_description': 'Cardio and strength training',
          'location': {
            'name': 'CrossFit Arena',
            'address': '5th Main Road, Indiranagar',
            'latitude': 12.9784,
            'longitude': 77.6408,
            'radius_meters': 25.0,
          },
        },
        'indicators': {'status': 'pending', 'priority': 'high'},
        'timeline': {
          'start_time': '2026-10-29T06:00:00Z',
          'end_time': '2026-10-29T07:00:00Z',
        },
        'feedback': {},
        'metadata': {},
      };

      final dayTask = day.DayTaskModel.fromJson(sampleDayTaskJson);

      expect(dayTask.location, isNotNull);
      expect(dayTask.location!.name, 'CrossFit Arena');
      expect(dayTask.location!.address, '5th Main Road, Indiranagar');
      expect(dayTask.location!.latitude, 12.9784);
      expect(dayTask.location!.longitude, 77.6408);
      expect(dayTask.location!.radiusMeters, 25.0);

      // Verify toJson() preserves location
      final json = dayTask.toJson();
      final rawAbout = json['about_task'];
      final aboutMap = rawAbout is String
          ? jsonDecode(rawAbout)
          : rawAbout as Map<String, dynamic>;
      expect(aboutMap['location'], isNotNull);
      expect(aboutMap['location']['name'], 'CrossFit Arena');
      expect(aboutMap['location']['radius_meters'], 25.0);

      // Re-hydrate and check consistency
      final rehydrated = day.DayTaskModel.fromJson(json);
      expect(rehydrated.location?.name, 'CrossFit Arena');
      expect(rehydrated.location?.radiusMeters, 25.0);
    });
  });

  group('3. Week Task Location System Integration', () {
    test('3.1 WeekTaskModel embeds and persists location in about_task', () {
      const location = TaskLocationModel(
        name: 'University Innovation Lab',
        address: 'Engineering Block 3, North Campus',
        latitude: 51.5074,
        longitude: -0.1278,
        radiusMeters: 40.0,
      );

      const weekTask = week.WeekTaskModel(
        id: 'week-task-202',
        aboutTask: week.AboutTask(
          taskName: 'Complete Autonomous Drone Assembly',
          location: location,
        ),
      );

      expect(weekTask.location, isNotNull);
      expect(weekTask.location!.name, 'University Innovation Lab');
      expect(weekTask.location!.radiusMeters, 40.0);

      // Verify JSON serialization (handles JSONB string encoding)
      final json = weekTask.toJson();
      final rawAbout = json['about_task'];
      final aboutMap = rawAbout is String
          ? jsonDecode(rawAbout)
          : rawAbout as Map<String, dynamic>;
      expect(aboutMap['location'], isNotNull);
      expect(aboutMap['location']['name'], 'University Innovation Lab');
      expect(aboutMap['location']['radius_meters'], 40.0);

      // Verify deserialization
      final restored = week.WeekTaskModel.fromJson(json);
      expect(restored.location, isNotNull);
      expect(restored.location!.name, 'University Innovation Lab');
      expect(restored.location!.latitude, 51.5074);
      expect(restored.location!.longitude, -0.1278);
      expect(restored.location!.radiusMeters, 40.0);
    });
  });

  group('4. Long Goal Location System Integration', () {
    test('4.1 LongGoalModel embeds and persists location in description', () {
      const location = TaskLocationModel(
        name: 'Silicon Valley AI Campus',
        address: '1 Hacker Way, Menlo Park, CA',
        latitude: 37.4848,
        longitude: -122.1484,
        radiusMeters: 50.0,
      );

      const goal = LongGoalModel(
        id: 'goal-303',
        title: 'Launch Autonomous Startup',
        description: Description(
          need: 'Cutting edge hardware and mentorship',
          motivation: 'Revolutionize personal productivity',
          outcome: 'Fully functioning app deployed worldwide',
          location: location,
        ),
      );

      expect(goal.location, isNotNull);
      expect(goal.location!.name, 'Silicon Valley AI Campus');
      expect(goal.location!.radiusMeters, 50.0);

      // Verify JSON serialization (handles JSONB string encoding)
      final json = goal.toJson();
      final rawDesc = json['description'];
      final descMap = rawDesc is String
          ? jsonDecode(rawDesc)
          : rawDesc as Map<String, dynamic>;
      expect(descMap['location'], isNotNull);
      expect(descMap['location']['name'], 'Silicon Valley AI Campus');
      expect(descMap['location']['radius_meters'], 50.0);

      // Verify deserialization
      final restored = LongGoalModel.fromJson(json);
      expect(restored.location, isNotNull);
      expect(restored.location!.name, 'Silicon Valley AI Campus');
      expect(restored.location!.latitude, 37.4848);
      expect(restored.location!.longitude, -122.1484);
      expect(restored.location!.radiusMeters, 50.0);
    });
  });

  group('5. Bucket List Location System Integration', () {
    test('5.1 BucketModel embeds and persists location in details', () {
      final sampleBucketJson = {
        'id': 'bucket-404',
        'user_id': 'user-123',
        'title': 'Climb Mount Fuji at Sunrise',
        'details': {
          'description':
              'Hike the Yoshida trail and witness the morning sunrise.',
          'motivation': 'Lifetime physical and mental milestone',
          'out_come': 'Reach the summit before dawn',
          'location': {
            'name': 'Mount Fuji Base Camp',
            'address': 'Fujiyoshida, Yamanashi, Japan',
            'latitude': 35.3606,
            'longitude': 138.7274,
            'radius_meters': 50.0,
          },
        },
        'timeline': {
          'added_date': '2026-01-01T00:00:00Z',
          'due_date': '2026-12-31T00:00:00Z',
        },
        'metadata': {'status': 'in_progress', 'priority': 'high'},
        'created_at': '2026-01-01T00:00:00Z',
        'updated_at': '2026-01-01T00:00:00Z',
      };

      final bucket = BucketModel.fromJson(sampleBucketJson);

      expect(bucket.details.location, isNotNull);
      expect(bucket.location, isNotNull);
      expect(bucket.location!.name, 'Mount Fuji Base Camp');
      expect(bucket.location!.radiusMeters, 50.0);
      expect(bucket.location!.latitude, 35.3606);
      expect(bucket.location!.longitude, 138.7274);

      // Verify JSON serialization (handles JSONB string encoding)
      final json = bucket.toJson();
      final rawDetails = json['details'];
      final detailsMap = rawDetails is String
          ? jsonDecode(rawDetails)
          : rawDetails as Map<String, dynamic>;
      expect(detailsMap['location'], isNotNull);
      expect(detailsMap['location']['name'], 'Mount Fuji Base Camp');
      expect(detailsMap['location']['radius_meters'], 50.0);

      // Verify deserialization
      final restored = BucketModel.fromJson(json);
      expect(restored.details.location, isNotNull);
      expect(restored.location!.name, 'Mount Fuji Base Camp');
      expect(restored.location!.latitude, 35.3606);
      expect(restored.location!.longitude, 138.7274);
      expect(restored.location!.radiusMeters, 50.0);
    });
  });

  group('6. Profile Onboarding Location Integration', () {
    test(
      '6.1 ProfileUpdateDto encapsulates user address and organization location',
      () {
        const dto = ProfileUpdateDto(
          displayName: 'Jane Doe',
          address: 'Zurich Central, Switzerland',
          orgName: 'Quantum AI Labs',
          orgLocation: 'Technoparkstrasse 1, Zurich',
          orgRole: 'Lead Architect',
        );

        final json = dto.toRemoteJson();
        expect(json['display_name'], 'Jane Doe');
        expect(json['address'], 'Zurich Central, Switzerland');
        expect(json['organization'], isNotNull);
        expect(json['organization']['name'], 'Quantum AI Labs');
        expect(json['organization']['location'], 'Technoparkstrasse 1, Zurich');
        expect(json['organization']['your_role'], 'Lead Architect');
      },
    );
  });

  group('7. UI Component Tests (TaskLocationSelectorCard)', () {
    testWidgets('7.1 Empty state renders Add Venue / Geofence button', (
      tester,
    ) async {
      TaskLocationModel? selectedLocation;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TaskLocationSelectorCard(
              location: selectedLocation,
              onLocationChanged: (loc) => selectedLocation = loc,
            ),
          ),
        ),
      );

      expect(find.text('Venue & Geofence'), findsOneWidget);
      expect(
        find.text('Add Venue / Location (5m–50m Geofence)'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.add_location_alt_rounded), findsOneWidget);
    });

    testWidgets(
      '7.2 Populated state renders venue name, address, geofence pill, and buttons',
      (tester) async {
        const sampleLoc = TaskLocationModel(
          name: 'Central Tech Park',
          address: '100 Innovation Blvd',
          latitude: 37.7749,
          longitude: -122.4194,
          radiusMeters: 25.0,
        );

        TaskLocationModel? currentLocation = sampleLoc;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  return TaskLocationSelectorCard(
                    location: currentLocation,
                    onLocationChanged: (loc) {
                      setState(() {
                        currentLocation = loc;
                      });
                    },
                  );
                },
              ),
            ),
          ),
        );

        // Verify venue title and address
        expect(find.text('Central Tech Park'), findsOneWidget);
        expect(find.text('100 Innovation Blvd'), findsOneWidget);

        // Verify geofence radius badge
        expect(find.text('🎯 ±25m Geofence Radius'), findsOneWidget);

        // Verify Change button and Delete button
        expect(find.text('Change'), findsOneWidget);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);

        // Tap Delete button and verify location is removed
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();

        expect(currentLocation, isNull);
        expect(
          find.text('Add Venue / Location (5m–50m Geofence)'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '7.3 GridTaskCard renders location chip with pin icon and geofence radius',
      (tester) async {
        const sampleLoc = TaskLocationModel(
          name: 'Gym Arena',
          latitude: 12.9716,
          longitude: 77.5946,
          radiusMeters: 30.0,
        );

        const weekTask = week.WeekTaskModel(
          id: 'week-task-1',
          aboutTask: week.AboutTask(
            taskName: 'Workout Sprint',
            location: sampleLoc,
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: GridTaskCard(task: weekTask)),
          ),
        );

        expect(find.text('Gym Arena (±30m)'), findsOneWidget);
        expect(find.byIcon(Icons.location_on_rounded), findsWidgets);
      },
    );

    testWidgets(
      '7.4 LongGoalCard renders location chip with pin icon and geofence radius',
      (tester) async {
        const sampleLoc = TaskLocationModel(
          name: 'Silicon Valley Labs',
          latitude: 37.7749,
          longitude: -122.4194,
          radiusMeters: 45.0,
        );

        const goal = LongGoalModel(
          id: 'long-goal-1',
          title: 'Launch SaaS Startup',
          description: Description(
            need: 'Mentorship',
            motivation: 'Independence',
            outcome: 'Global Launch',
            location: sampleLoc,
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: LongGoalCard(goal: goal)),
            ),
          ),
        );

        expect(find.text('Silicon Valley Labs (±45m)'), findsOneWidget);
        expect(find.byIcon(Icons.location_on_rounded), findsWidgets);
      },
    );
  });
}
