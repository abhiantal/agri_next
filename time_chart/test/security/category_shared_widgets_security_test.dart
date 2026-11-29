// ============================================================
// FILE: test/security/category_shared_widgets_security_test.dart
// PURPOSE: Static & runtime security verification for category_model &
//   shared_widgets:
//   - Hardened categories.sql RLS policies, COALECE active filter,
//     get_categories_for_type(TEXT, UUID) & least-privilege grants
//   - Idempotent global_categories_data.sql seed guards
//   - Non-destructive additive migration 20261125000600 verification
//   - Zero secrets, legacy snackbarService, ErrorHandler.show*, raw print(),
//     or unguarded Supabase access across all 22 Dart files
//   - IDOR / global-tamper / SQLi / XSS string safety in models
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/personal/category_model/models/category_model.dart';
import 'package:time_chart/features/personal/shared_widgets/location/task_location_model.dart';

void main() {
  group('SQL & Migration Security Hardening Audits', () {
    test(
      'categories.sql enforces deterministic RLS, active filters & scoped RPC',
      () {
        final sqlFile = File(
          'package/sql_schma_repo/feedback_categories/categories.sql',
        );
        expect(sqlFile.existsSync(), isTrue);
        final sql = sqlFile.readAsStringSync();

        expect(sql, contains('ENABLE ROW LEVEL SECURITY'));
        expect(
          sql,
          isNot(contains('IF NOT EXISTS (SELECT 1 FROM pg_policies')),
        );
        expect(
          sql,
          contains('DROP POLICY IF EXISTS "categories_select_global_own"'),
        );
        expect(
          sql,
          contains(
            '(is_global = TRUE AND is_active = TRUE) OR auth.uid() = user_id',
          ),
        );
        expect(sql, contains('TO authenticated'));
        expect(
          sql,
          contains('WITH CHECK (auth.uid() = user_id AND is_global = FALSE)'),
        );
        expect(sql, contains('STABLE'));
        expect(sql, contains('COALESCE(p_user_id, auth.uid())'));
        expect(sql, contains('is_user_owned BOOLEAN'));
        expect(
          sql,
          contains(
            'REVOKE EXECUTE ON FUNCTION public.get_categories_for_type(TEXT, UUID) FROM PUBLIC;',
          ),
        );
        expect(
          sql,
          contains(
            'GRANT EXECUTE ON FUNCTION public.get_categories_for_type(TEXT, UUID) TO authenticated, service_role;',
          ),
        );
        expect(
          sql,
          contains(
            'GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.categories TO authenticated;',
          ),
        );
        expect(
          sql,
          isNot(
            contains('GRANT ALL ON TABLE public.categories TO authenticated'),
          ),
        );
      },
    );

    test(
      'global_categories_data.sql uses idempotent WHERE NOT EXISTS guards',
      () {
        final seedFile = File(
          'package/sql_schma_repo/feedback_categories/global_categories_data.sql',
        );
        expect(seedFile.existsSync(), isTrue);
        final sql = seedFile.readAsStringSync();

        expect(sql, contains('WHERE NOT EXISTS'));
        expect(
          sql,
          contains('AND lower(c.category_type) = lower(v.category_type)'),
        );
        expect(sql, isNot(contains(');\nINSERT INTO public.categories')));
      },
    );

    test('Additive migration 20261125000600 exists and is non-destructive', () {
      final migFile = File(
        'package/supabase/migrations/20261125000600_category_shared_widgets_audit_hardening.sql',
      );
      expect(migFile.existsSync(), isTrue);
      final sql = migFile.readAsStringSync();

      expect(sql, isNot(contains('DROP TABLE')));
      expect(sql, isNot(contains('DROP COLUMN')));
      expect(sql, contains('idx_categories_for_global_active'));
      expect(sql, contains('ENABLE ROW LEVEL SECURITY'));
      expect(
        sql,
        contains(
          'REVOKE EXECUTE ON FUNCTION public.get_categories_for_type(TEXT, UUID) FROM PUBLIC;',
        ),
      );
      expect(
        sql,
        contains(
          'GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.categories TO authenticated;',
        ),
      );
    });
  });

  group('Dart Static Hygiene & Secret Scan', () {
    test(
      'All 22 Dart files pass secret, snackbar, logging & sentinel checks',
      () {
        final categoryDir = Directory('lib/features/personal/category_model');
        final sharedDir = Directory('lib/features/personal/shared_widgets');
        expect(categoryDir.existsSync(), isTrue);
        expect(sharedDir.existsSync(), isTrue);

        final files = [
          ...categoryDir
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart')),
          ...sharedDir
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart')),
        ];
        expect(files.length, 22);

        final secretPatterns = [
          RegExp(r'eyJ[A-Za-z0-9_-]{20,}\.'), // JWT token
          RegExp(r'sb_secret_[A-Za-z0-9_-]+'),
          RegExp(r'AIza[0-9A-Za-z\-_]{30,}'),
          RegExp(r'postgres(ql)?://[^:]+:[^@]+@'),
        ];

        for (final file in files) {
          final content = file.readAsStringSync();
          for (final pat in secretPatterns) {
            expect(
              pat.hasMatch(content),
              isFalse,
              reason: 'Potential secret detected in ${file.path}',
            );
          }

          expect(
            content.contains('snackbarService.show'),
            isFalse,
            reason: 'Legacy snackbarService found in ${file.path}',
          );
          expect(
            content.contains('ScaffoldMessenger.of('),
            isFalse,
            reason: 'Raw ScaffoldMessenger found in ${file.path}',
          );
          expect(
            content.contains('ErrorHandler.showErrorSnackbar'),
            isFalse,
            reason: 'ErrorHandler UI call leaked into ${file.path}',
          );
          expect(
            RegExp(r'(^|\s)print\(').hasMatch(content),
            isFalse,
            reason: 'Raw print() found in ${file.path}',
          );
          expect(
            content.contains('EpochSentinel'),
            isFalse,
            reason: 'Broken EpochSentinel found in ${file.path}',
          );
        }
      },
    );
  });

  group('Model Adversarial Input & SQLi/XSS String Safety', () {
    test('Category preserves SQLi/XSS payloads as literal inert strings', () {
      const sqli = "Work'; DROP TABLE categories; -- <script>alert(1)</script>";
      final cat = Category(
        id: 'sec-cat-1',
        userId: 'usr-sec-1',
        categoryFor: CategoryForType.dayTask,
        categoryType: sqli,
        subTypes: const ["1' OR '1'='1", '<img src=x onerror=alert(1)>'],
        description: '"><svg onload=alert(1)>',
        color: '#4CAF50',
        icon: '🔒',
      );

      final roundTrip = Category.fromJson(
        jsonDecode(jsonEncode(cat.toJson())) as Map<String, dynamic>,
      );
      expect(roundTrip.categoryType, sqli);
      expect(roundTrip.subTypes, hasLength(2));
      expect(roundTrip.subTypes.first, "1' OR '1'='1");
    });

    test('TaskLocationModel safely ignores malicious / malformed inputs', () {
      final fromArray = TaskLocationModel.fromJson('["not","a","map"]');
      expect(fromArray.isEmpty, isTrue);

      final fromInvalidJson = TaskLocationModel.fromJson('{corrupted_json');
      expect(fromInvalidJson.isEmpty, isTrue);

      final fromNan = TaskLocationModel.fromJson({
        'name': 'Lab',
        'latitude': double.nan,
        'longitude': double.infinity,
        'radius_meters': 999999,
      });
      expect(fromNan.latitude, 0.0);
      expect(fromNan.longitude, 0.0);
      expect(fromNan.radiusMeters, 5000.0);
    });
  });
}
