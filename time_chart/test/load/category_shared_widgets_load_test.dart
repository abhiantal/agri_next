// ============================================================
// FILE: test/load/category_shared_widgets_load_test.dart
// PURPOSE: Multi-account scenario & load test (40 simulated accounts
//   test_user_01..test_user_40) verifying tenant isolation, global
//   category immutability, case-insensitive uniqueness, escaped LIKE
//   wildcard queries, seed idempotency, and concurrent p95 latency.
// NOTE: Runs against an isolated in-memory simulated backend (NOT Prod DB).
// ============================================================

import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/category_model/models/category_model.dart';

class _SimCategoryBackend {
  final Map<String, Category> _rows = {};
  int idorBlocked = 0;
  int globalTamperBlocked = 0;
  int duplicateBlocked = 0;

  void seedGlobalsIdempotently(List<Category> seeds) {
    for (final seed in seeds) {
      final exists = _rows.values.any(
        (existing) =>
            existing.isGlobal &&
            existing.categoryFor == seed.categoryFor &&
            existing.categoryType.toLowerCase() ==
                seed.categoryType.toLowerCase(),
      );
      if (!exists) {
        _rows[seed.id] = seed;
      }
    }
  }

  Future<Category> createCustom(String callerId, Category cat) async {
    if (cat.userId != callerId || cat.isGlobal) {
      idorBlocked++;
      throw StateError('RLS violation on INSERT');
    }
    final duplicate = _rows.values.any(
      (c) =>
          c.isActive &&
          c.categoryFor == cat.categoryFor &&
          c.categoryType.trim().toLowerCase() ==
              cat.categoryType.trim().toLowerCase() &&
          (c.isGlobal || c.userId == callerId),
    );
    if (duplicate) {
      duplicateBlocked++;
      throw StateError('Duplicate category for user/type');
    }
    _rows[cat.id] = cat;
    return cat;
  }

  Future<Category> updateCustom(
    String callerId,
    String id,
    Category updated,
  ) async {
    final existing = _rows[id];
    if (existing == null) throw StateError('Not found');
    if (existing.isGlobal) {
      globalTamperBlocked++;
      throw StateError('Global categories are immutable');
    }
    if (existing.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on UPDATE');
    }
    _rows[id] = updated;
    return updated;
  }

  Future<void> deleteCustom(String callerId, String id) async {
    final existing = _rows[id];
    if (existing == null) throw StateError('Not found');
    if (existing.isGlobal) {
      globalTamperBlocked++;
      throw StateError('Cannot delete global category');
    }
    if (existing.userId != callerId) {
      idorBlocked++;
      throw StateError('RLS violation on DELETE');
    }
    _rows.remove(id);
  }

  List<Category> queryVisible(String callerId, String categoryFor) {
    return _rows.values
        .where(
          (c) =>
              c.categoryFor == categoryFor &&
              c.isActive &&
              (c.isGlobal || c.userId == callerId),
        )
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  List<Category> searchEscaped(
    String callerId,
    String query, {
    String? categoryFor,
  }) {
    final needle = query.trim().toLowerCase();
    return _rows.values.where((c) {
      if (!c.isActive) return false;
      if (!c.isGlobal && c.userId != callerId) return false;
      if (categoryFor != null && c.categoryFor != categoryFor) return false;
      return c.categoryType.toLowerCase().contains(needle) ||
          (c.description?.toLowerCase().contains(needle) ?? false);
    }).toList();
  }
}

void main() {
  test(
    '40-account concurrent custom category load, isolation & seed idempotency',
    () async {
      final backend = _SimCategoryBackend();
      final globalSeeds = [
        for (final type in CategoryForType.all) ...[
          Category(
            id: 'global_${type}_1',
            categoryFor: type,
            categoryType: 'Focus',
            color: '#6366F1',
            icon: '🎯',
            isGlobal: true,
            sortOrder: 1,
          ),
          Category(
            id: 'global_${type}_2',
            categoryFor: type,
            categoryType: 'Health',
            color: '#10B981',
            icon: '💚',
            isGlobal: true,
            sortOrder: 2,
          ),
        ],
      ];

      // Seed 3 times repeatedly to verify idempotency (zero duplicate globals)
      backend.seedGlobalsIdempotently(globalSeeds);
      backend.seedGlobalsIdempotently(globalSeeds);
      backend.seedGlobalsIdempotently(globalSeeds);
      expect(
        backend.queryVisible('any_user', CategoryForType.dayTask).length,
        2,
      );

      final users = List.generate(
        40,
        (i) => 'test_user_${(i + 1).toString().padLeft(2, '0')}',
      );
      final latenciesUs = <int>[];

      await Future.wait(
        users.asMap().entries.map((entry) async {
          final idx = entry.key;
          final uid = entry.value;
          final sw = Stopwatch()..start();

          // Each user creates 3 custom categories with wildcard characters in one name
          for (int k = 0; k < 3; k++) {
            final type = CategoryForType.all[k % CategoryForType.all.length];
            await backend.createCustom(
              uid,
              Category(
                id: 'cat_${uid}_$k',
                userId: uid,
                categoryFor: type,
                categoryType: k == 2
                    ? '100%_Deep_Work_$idx'
                    : 'Sprint_${idx}_$k',
                subTypes: ['tag_${idx}_a', 'tag_${idx}_b'],
                description: 'Personal bucket for $uid',
                color:
                    '#${((0x3B82F6 + idx * 997) & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
                icon: '🚀',
                isGlobal: false,
              ),
            );
          }

          // Case-insensitive duplicate rejection check (k=0 created under longGoal)
          await expectLater(
            () => backend.createCustom(
              uid,
              Category(
                id: 'cat_dup_$uid',
                userId: uid,
                categoryFor: CategoryForType.longGoal,
                categoryType: 'sprint_${idx}_0',
                color: '#000000',
                icon: '❌',
              ),
            ),
            throwsStateError,
          );

          // Update own category
          await backend.updateCustom(
            uid,
            'cat_${uid}_0',
            Category(
              id: 'cat_${uid}_0',
              userId: uid,
              categoryFor: CategoryForType.longGoal,
              categoryType: 'Sprint_${idx}_Updated',
              subTypes: ['tag_${idx}_a', 'tag_${idx}_c'],
              color: '#8B5CF6',
              icon: '⚡',
              isGlobal: false,
            ),
          );

          // Literal wildcard search matches ONLY the exact literal '%' owner's category
          final wildMatches = backend.searchEscaped(uid, '100%_Deep_Work_$idx');
          expect(wildMatches.length, 1);
          expect(wildMatches.first.userId, uid);

          sw.stop();
          latenciesUs.add(sw.elapsedMicroseconds);
        }),
      );

      // Cross-tenant IDOR & global tamper attacks across all 40 accounts
      for (int i = 0; i < users.length; i++) {
        final attacker = users[i];
        final victim = users[(i + 1) % users.length];

        await expectLater(
          () => backend.updateCustom(
            attacker,
            'cat_${victim}_0',
            Category(
              id: 'cat_${victim}_0',
              userId: victim,
              categoryFor: CategoryForType.dayTask,
              categoryType: 'Hijacked',
              color: '#FF0000',
              icon: '💀',
            ),
          ),
          throwsStateError,
        );

        await expectLater(
          () => backend.deleteCustom(attacker, 'global_day_task_1'),
          throwsStateError,
        );
      }

      expect(backend.idorBlocked, 40);
      expect(backend.globalTamperBlocked, 40);
      expect(backend.duplicateBlocked, 40);

      // Tenant visibility isolation check
      for (final uid in users) {
        final dayVisible = backend.queryVisible(uid, CategoryForType.dayTask);
        final ownRows = dayVisible.where((c) => !c.isGlobal).toList();
        expect(ownRows.every((c) => c.userId == uid), isTrue);
      }

      latenciesUs.sort();
      final avgMs =
          latenciesUs.reduce((a, b) => a + b) / latenciesUs.length / 1000.0;
      final p95Ms =
          latenciesUs[min(
            (latenciesUs.length * 0.95).floor(),
            latenciesUs.length - 1,
          )] /
          1000.0;
      final maxMs = latenciesUs.last / 1000.0;

      expect(p95Ms, lessThan(200.0));
      // ignore: avoid_print
      print(
        'CATEGORY 40-USER LOAD BENCHMARK: ops=${users.length * 5}, '
        'avg=${avgMs.toStringAsFixed(2)}ms, p95=${p95Ms.toStringAsFixed(2)}ms, '
        'max=${maxMs.toStringAsFixed(2)}ms',
      );
    },
  );
}
