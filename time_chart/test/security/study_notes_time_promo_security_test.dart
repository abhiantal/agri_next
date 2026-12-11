// ============================================================
// FILE: test/security/study_notes_time_promo_security_test.dart
// PURPOSE: SQL & Migration RLS/Grants/Trigger hardening verification,
//   Dart code hygiene audit across all 64 module files (no ScaffoldMessenger,
//   no ErrorHandler, no print, no secrets, no raw exception snackbars),
//   and injection payload safety.
// ============================================================

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/time_promo/Timekeeper/models/timekeeper_alarm_model.dart';

void main() {
  group('SQL & Migration Security Hardening Verification', () {
    test(
      '20261125000800 migration and StudyBook SQL files enforce RLS, WITH CHECK, grants & search_path',
      () {
        final migFile = File(
          'package/supabase/migrations/20261125000800_study_notes_time_promo_audit_hardening.sql',
        );
        final notesSqlFile = File(
          'package/sql_schma_repo/StudyBook/study_notes.sql',
        );
        final subjectsSqlFile = File(
          'package/sql_schma_repo/StudyBook/study_subjects.sql',
        );
        final billingSqlFile = File(
          'package/helpers_functions/subscription_helpers_sql/personal/study_notes_billing.sql',
        );
        final storageSqlFile = File(
          'package/sql_schma_repo/storage_buckets/storage_buckets_policies.sql',
        );

        expect(migFile.existsSync(), isTrue);
        expect(notesSqlFile.existsSync(), isTrue);
        expect(subjectsSqlFile.existsSync(), isTrue);
        expect(billingSqlFile.existsSync(), isTrue);
        expect(storageSqlFile.existsSync(), isTrue);

        for (final sql in [
          migFile.readAsStringSync(),
          notesSqlFile.readAsStringSync(),
        ]) {
          expect(sql, contains('ENABLE ROW LEVEL SECURITY'));
          expect(sql, contains('TO authenticated'));
          expect(sql, contains('s.id = study_notes.subject_id'));
          expect(sql, contains('s.user_id = auth.uid()'));
          expect(
            sql,
            isNot(contains('GRANT SELECT ON public.study_notes TO anon')),
          );
          expect(
            sql,
            isNot(contains('GRANT ALL ON public.study_notes TO authenticated')),
          );
          expect(sql, contains('SET search_path = storage, public, pg_temp'));
          expect(
            sql,
            contains(
              'REVOKE EXECUTE ON FUNCTION public.handle_delete_study_note_media() FROM PUBLIC, anon, authenticated',
            ),
          );
          // Storage cleanup trigger must never run unscoped LIKE '%' || OLD.id || '%' without user_id/owner
          expect(sql, isNot(contains("OR name LIKE '%' || OLD.id || '%'")));
        }

        for (final sql in [
          migFile.readAsStringSync(),
          subjectsSqlFile.readAsStringSync(),
        ]) {
          expect(sql, contains('WITH CHECK (auth.uid() = user_id)'));
          expect(
            sql,
            isNot(contains('GRANT SELECT ON public.study_subjects TO anon')),
          );
          expect(
            sql,
            isNot(
              contains('GRANT ALL ON public.study_subjects TO authenticated'),
            ),
          );
          expect(sql, contains('trg_study_subjects_updated_at'));
        }

        for (final billing in [
          migFile.readAsStringSync(),
          billingSqlFile.readAsStringSync(),
        ]) {
          expect(
            billing,
            contains('SET search_path = internal, public, pg_temp'),
          );
          expect(billing, contains('NEW.user_id IS DISTINCT FROM auth.uid()'));
        }

        final storageSql = storageSqlFile.readAsStringSync();
        expect(
          storageSql,
          contains("VALUES ('notes-media','notes-media', false"),
        );
        expect(
          storageSql,
          contains('CREATE POLICY "storage_notes_media_read"'),
        );

        // Verify schema convergence & ordering in SQL & standalone migration
        for (final sql in [
          migFile.readAsStringSync(),
          subjectsSqlFile.readAsStringSync(),
        ]) {
          expect(
            sql,
            contains(
              'ALTER TABLE public.study_subjects ADD COLUMN IF NOT EXISTS syllabus_tree',
            ),
          );
        }
        for (final sql in [
          migFile.readAsStringSync(),
          notesSqlFile.readAsStringSync(),
        ]) {
          expect(
            sql,
            contains(
              'ALTER TABLE public.study_notes ADD COLUMN IF NOT EXISTS subject_id',
            ),
          );
        }
        final migText = migFile.readAsStringSync();
        expect(
          migText.indexOf('CREATE TABLE IF NOT EXISTS public.study_subjects'),
          lessThan(
            migText.indexOf('CREATE TABLE IF NOT EXISTS public.study_notes'),
          ),
        );

        // Verify clear_user_data & delete_own_account wipe study_notes & study_subjects
        for (final cleanupPath in [
          'package/sql_schma_repo/Data/clear_user_data.sql',
          'package/sql_schma_repo/Data/delete_own_account.sql',
        ]) {
          final cleanupSql = File(cleanupPath).readAsStringSync();
          expect(cleanupSql, contains('study_notes'));
          expect(cleanupSql, contains('study_subjects'));
        }

        // Verify .gitignore blocks keystores/service accounts & PowerSync client schema aligns
        final gitignore = File('.gitignore').readAsStringSync();
        expect(gitignore, contains('package/terminal_key/'));
        expect(gitignore, contains('*.spl'));
        expect(gitignore, contains('*service_account*.json'));

        final dbSchema = File(
          'lib/config/database_schema.dart',
        ).readAsStringSync();
        expect(dbSchema, contains("'study_notes'"));
        expect(dbSchema, contains("'study_subjects'"));
      },
    );
  });

  group('Dart Hygiene & Secret Leak Audit Across All 64 Module Files', () {
    test(
      'Zero ScaffoldMessenger, banned SnackBar, print, secret, or raw exception snackbars in study_notes & time_promo',
      () {
        final studyDir = Directory('lib/features/study_notes');
        final promoDir = Directory('lib/features/time_promo');
        expect(studyDir.existsSync(), isTrue);
        expect(promoDir.existsSync(), isTrue);

        final files = [
          ...studyDir.listSync(recursive: true),
          ...promoDir.listSync(recursive: true),
        ].whereType<File>().where((f) => f.path.endsWith('.dart')).toList();

        expect(files.length, equals(64));

        final secretRegex = RegExp(
          r'(service_role|BEGIN PRIVATE KEY|sk-[A-Za-z0-9]{20,}|rzp_live_[A-Za-z0-9]+)',
        );
        final rawPrintRegex = RegExp(r'\b(print|debugPrint)\s*\(');
        final rawExceptionLeakRegex = RegExp(
          r'AppSnackbar\.\w+\([^\)]*\$\{?e\.toString\(\)',
        );

        final violations = <String>[];
        for (final file in files) {
          final content = file.readAsStringSync();
          if (rawExceptionLeakRegex.hasMatch(content)) {
            violations.add(
              '${file.path}: raw exception string leak in AppSnackbar',
            );
          }
          final lines = file.readAsLinesSync();
          for (int i = 0; i < lines.length; i++) {
            final line = lines[i].trim();
            if (line.startsWith('//')) continue;

            if (line.contains('ScaffoldMessenger')) {
              violations.add('${file.path}:${i + 1}: ScaffoldMessenger');
            }
            if (line.contains('showSnackBar(') || line.contains('SnackBar(')) {
              violations.add(
                '${file.path}:${i + 1}: default Material SnackBar',
              );
            }
            if (line.contains('ErrorHandler.showErrorSnackbar')) {
              violations.add('${file.path}:${i + 1}: ErrorHandler');
            }
            if (rawPrintRegex.hasMatch(line)) {
              violations.add('${file.path}:${i + 1}: print/debugPrint');
            }
            if (secretRegex.hasMatch(line)) {
              violations.add('${file.path}:${i + 1}: Potential secret');
            }
          }
        }

        expect(
          violations,
          isEmpty,
          reason:
              'Found security/hygiene violations:\n${violations.join('\n')}',
        );
      },
    );

    test(
      'Malicious XSS, SQLi & traversal strings remain inert model literals',
      () {
        const payloads = [
          "'; DROP TABLE study_notes; --",
          "' OR '1'='1",
          '<script>alert(1)</script>',
          '../../etc/passwd',
          'file:///etc/shadow',
        ];
        for (final p in payloads) {
          final note = NoteModel(
            id: 'id-1',
            userId: 'usr-1',
            title: p,
            content: p,
            tags: [p],
            createdAt: DateTime(2026, 11, 25),
            updatedAt: DateTime(2026, 11, 25),
          );
          final restored = NoteModel.fromJson(note.toRow());
          expect(restored.title, equals(p));
          expect(restored.tags.first, equals(p));

          final alarm = TimekeeperAlarmModel.fromJson({
            'id': 10,
            'hour': 8,
            'minute': 0,
            'label': p,
            'soundPath': p,
          });
          expect(alarm.label, equals(p));
          expect(alarm.soundPath, equals(p));
        }
      },
    );
  });
}
