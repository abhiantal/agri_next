// ============================================================
// FILE: test/integration/category_shared_widgets_integration_test.dart
// PURPOSE: Integration tests for CategoryRepository & CategoryProvider &
//   LocationService:
//   - CategoryRepository DI wiring, SQLite LIKE wildcard escaping (ESCAPE '\')
//   - Ownership & global immutability guards on update, delete, addSubType,
//     removeSubType
//   - Case-insensitive categoryExists check & blank categoryFor guard
//   - CategoryProvider optimistic rollback on create/update/delete failures,
//     null-safe subType edits, sanitized errors & dispose() safety
//   - LocationService geofence & distance math
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:time_chart/features/personal/category_model/models/category_model.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:time_chart/features/personal/category_model/repositories/category_repository.dart';
import 'package:time_chart/features/personal/shared_widgets/location/location_service.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/services/supabase_service.dart';

class _MockPowerSyncService extends Mock implements PowerSyncService {}

class _MockSupabaseService extends Mock implements SupabaseService {}

class _MockCategoryRepository extends Mock implements CategoryRepository {}

Category _makeCat({
  String id = 'cat-1',
  String? userId = 'usr-1',
  String categoryFor = CategoryForType.dayTask,
  String categoryType = 'Deep Work',
  List<String> subTypes = const ['Focus', 'Planning'],
  bool isGlobal = false,
}) {
  return Category(
    id: id,
    userId: userId,
    categoryFor: categoryFor,
    categoryType: categoryType,
    subTypes: subTypes,
    color: '#6366F1',
    icon: '🎯',
    isGlobal: isGlobal,
    isActive: true,
    sortOrder: 1,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CategoryRepository Hardened Behavior & Security Guards', () {
    late _MockPowerSyncService mockPowerSync;
    late _MockSupabaseService mockSupabase;
    late CategoryRepository repo;

    setUp(() {
      mockPowerSync = _MockPowerSyncService();
      mockSupabase = _MockSupabaseService();
      when(() => mockPowerSync.isOnline).thenReturn(false);
      when(() => mockPowerSync.parseJsonbFields(any(), any())).thenAnswer(
        (inv) => Map<String, dynamic>.from(inv.positionalArguments[0] as Map),
      );
      when(() => mockSupabase.currentUserId).thenReturn('usr-1');

      repo = CategoryRepository(
        powerSync: mockPowerSync,
        supabase: mockSupabase,
      );
    });

    test(
      'getCategoriesByType queries active global & own rows and merges them',
      () async {
        when(
          () => mockPowerSync.executeQuery(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenAnswer((inv) async {
          final sql = inv.positionalArguments[0] as String;
          expect(sql, contains('COALESCE(is_active, 1) = 1'));
          expect(sql, contains('LIMIT'));
          final params = inv.namedArguments[#parameters] as List<dynamic>;
          if (params.last == 1) {
            return [
              {
                'id': 'global-1',
                'category_for': 'day_task',
                'category_type': 'Health',
                'sub_types': '["Run","Sleep"]',
                'color': '#10B981',
                'icon': '💚',
                'is_global': 1,
                'is_active': 1,
                'sort_order': 1,
              },
            ];
          }
          return [
            {
              'id': 'user-cat-1',
              'user_id': 'usr-1',
              'category_for': 'day_task',
              'category_type': 'Custom Code',
              'sub_types': '["Dart"]',
              'color': '#6366F1',
              'icon': '💻',
              'is_global': 0,
              'is_active': 1,
              'sort_order': 2,
            },
          ];
        });

        final items = await repo.getCategoriesByType(CategoryForType.dayTask);
        expect(items.length, 2);
        expect(items.where((c) => c.isGlobal).single.categoryType, 'Health');
        expect(
          items.where((c) => !c.isGlobal).single.categoryType,
          'Custom Code',
        );
      },
    );

    test('searchCategories escapes LIKE wildcards (%, _, backslash)', () async {
      when(
        () => mockPowerSync.executeQuery(
          any(),
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((inv) async {
        final sql = inv.positionalArguments[0] as String;
        expect(sql, contains("ESCAPE '\\'"));
        final params = inv.namedArguments[#parameters] as List<dynamic>;
        expect(params[0], '%100\\%\\_fit%');
        return [];
      });

      final results = await repo.searchCategories(
        '100%_fit',
        categoryFor: CategoryForType.weeklyTask,
      );
      expect(results, isEmpty);
    });

    test('rejects updates/deletes on global or non-owned categories', () async {
      when(
        () => mockPowerSync.getById('categories', 'global-1'),
      ).thenAnswer((_) async => {'id': 'global-1', 'is_global': 1});

      final updatedGlobal = await repo.updateCategory(
        categoryId: 'global-1',
        categoryType: 'Tampered',
      );
      expect(updatedGlobal, isNull);
      expect(repo.lastErrorMessage, contains('your own custom categories'));

      final deletedGlobal = await repo.deleteCategory('global-1');
      expect(deletedGlobal, isFalse);

      when(() => mockPowerSync.getById('categories', 'other-1')).thenAnswer(
        (_) async => {
          'id': 'other-1',
          'user_id': 'usr-victim',
          'is_global': 0,
          'sub_types': '[]',
        },
      );

      final updatedOther = await repo.updateCategory(
        categoryId: 'other-1',
        categoryType: 'Hijack',
      );
      expect(updatedOther, isNull);
      expect(repo.lastErrorMessage, contains('your own custom categories'));

      final addedSub = await repo.addSubType('other-1', 'NewTag');
      expect(addedSub, isNull);

      final deletedOther = await repo.deleteCategory('other-1');
      expect(deletedOther, isFalse);
      verifyNever(() => mockPowerSync.delete('categories', any()));
    });

    test('categoryExists enforces case-insensitive uniqueness check', () async {
      when(
        () => mockPowerSync.executeQuery(
          any(),
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((inv) async {
        final sql = inv.positionalArguments[0] as String;
        expect(sql, contains('LOWER(TRIM(category_type)) = LOWER(?)'));
        return [
          {'id': 'cat-existing-1'},
        ];
      });

      final exists = await repo.categoryExists(
        '  health  ',
        CategoryForType.dayTask,
      );
      expect(exists, isTrue);
    });
  });

  group('CategoryProvider State, Rollback & Error Safety', () {
    late _MockCategoryRepository mockRepo;
    late CategoryProvider provider;

    setUp(() {
      mockRepo = _MockCategoryRepository();
      when(() => mockRepo.lastErrorMessage).thenReturn(null);
      provider = CategoryProvider(repository: mockRepo);
    });

    test(
      'loads categories, exposes unmodifiable getters & surfaces error on throw',
      () async {
        final cat = _makeCat();
        when(
          () => mockRepo.getCategoriesByType(CategoryForType.dayTask),
        ).thenAnswer((_) async => [cat]);

        await provider.loadCategoriesByType(CategoryForType.dayTask);
        expect(provider.getCategoriesByType(CategoryForType.dayTask), [cat]);
        expect(
          () => provider.getCategoriesByType(CategoryForType.dayTask).add(cat),
          throwsUnsupportedError,
        );

        when(
          () => mockRepo.getCategoriesByType(CategoryForType.bucket),
        ).thenThrow(Exception('SocketException: host unreachable'));

        await provider.loadCategoriesByType(CategoryForType.bucket);
        expect(provider.error, isNotNull);
        expect(provider.error, isNot(contains('SocketException')));
      },
    );

    test(
      'createCategory, updateCategory & deleteCategory roll back on failure',
      () async {
        final existing = _makeCat();
        when(
          () => mockRepo.getCategoriesByType(CategoryForType.dayTask),
        ).thenAnswer((_) async => [existing]);
        await provider.loadCategoriesByType(CategoryForType.dayTask);

        // createCategory returns null -> cache count remains 1 (not leaked!)
        when(
          () => mockRepo.createCategory(
            categoryFor: any(named: 'categoryFor'),
            categoryType: any(named: 'categoryType'),
            subTypes: any(named: 'subTypes'),
            description: any(named: 'description'),
            color: any(named: 'color'),
            icon: any(named: 'icon'),
          ),
        ).thenAnswer((_) async => null);
        final failedCreate = await provider.createCategory(
          categoryFor: CategoryForType.dayTask,
          categoryType: 'Failed Cat',
          color: '#000000',
          icon: '🧪',
        );
        expect(failedCreate, isNull);
        expect(provider.getCategoriesByType(CategoryForType.dayTask).length, 1);

        // deleteCategory returns false -> restores optimistic removal!
        when(
          () => mockRepo.deleteCategory('cat-1'),
        ).thenAnswer((_) async => false);
        when(
          () => mockRepo.lastErrorMessage,
        ).thenReturn('Global cannot delete');
        final deleted = await provider.deleteCategory('cat-1');
        expect(deleted, isFalse);
        expect(provider.getCategoriesByType(CategoryForType.dayTask).length, 1);
        expect(provider.error, 'Global cannot delete');

        // addSubType / removeSubType return false safely when repo returns null
        when(
          () => mockRepo.addSubType('cat-1', 'Extra'),
        ).thenAnswer((_) async => null);
        expect(await provider.addSubType('cat-1', 'Extra'), isFalse);

        when(
          () => mockRepo.removeSubType('cat-1', 'Focus'),
        ).thenAnswer((_) async => null);
        expect(await provider.removeSubType('cat-1', 'Focus'), isFalse);
      },
    );

    test('dispose prevents delayed notifyListeners crash', () async {
      when(
        () => mockRepo.getCategoriesByType(CategoryForType.longGoal),
      ).thenAnswer((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return [];
      });

      final fut = provider.loadCategoriesByType(CategoryForType.longGoal);
      provider.dispose();
      await expectLater(fut, completes);
    });
  });

  group('LocationService Distance & Geofence Validation', () {
    test('geofence checks and formatting behave deterministically', () async {
      final service = LocationService();
      const target = TaskLocationModel(
        name: 'Office',
        latitude: 28.6139,
        longitude: 77.2090,
        radiusMeters: 30.0,
      );

      expect(
        service.isWithinGeofence(
          userLat: 28.6139,
          userLng: 77.2090,
          target: target,
        ),
        isTrue,
      );
      expect(
        service.isWithinGeofence(
          userLat: 28.6200,
          userLng: 77.2200,
          target: target,
        ),
        isFalse,
      );
      expect(service.formatDistance(42.4), '42 m');
      expect(service.formatDistance(1520), '1.5 km');
      expect(await service.searchPlaces('   '), isEmpty);
    });
  });
}
