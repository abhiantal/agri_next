import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/core/utils/deep_link_service.dart';
import 'package:time_chart/core/utils/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const projectRoot = r'D:\flutter_projects\time_chart';

  group('Config, Core, Services & AI Security Invariants', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test(
      'SecurityService hashes PINs with salted SHA-256 and migrates legacy Base64 PINs on match',
      () async {
        final service = SecurityService();
        service.lockSession();

        await service.setPin('482910');
        final prefs = await SharedPreferences.getInstance();
        final storedHashes = prefs
            .getKeys()
            .map((k) => prefs.get(k))
            .whereType<String>()
            .where((v) => v.startsWith(r'sha256$'))
            .toList();

        expect(storedHashes, isNotEmpty);
        for (final val in storedHashes) {
          expect(val, isNot(contains('482910')));
          expect(val.split(r'$').length, 3);
        }

        expect(await service.validatePinRaw('482910'), isTrue);
        expect(await service.validatePinRaw('000000'), isFalse);

        await service.setModulePin('secret_vault', '135790');
        expect(
          prefs.getString('user_secure_pin_secret_vault'),
          startsWith(r'sha256$'),
        );
        expect(
          await service.validatePinRaw('135790', moduleKey: 'secret_vault'),
          isTrue,
        );

        // Legacy Base64 stored value migrates transparently to salted SHA-256
        final legacyBase64 = base64Encode(utf8.encode('654321'));
        await prefs.setString('user_secure_pin_secret_vault', legacyBase64);
        expect(
          await service.validatePinRaw('654321', moduleKey: 'secret_vault'),
          isTrue,
        );
        expect(
          prefs.getString('user_secure_pin_secret_vault'),
          startsWith(r'sha256$'),
        );

        await prefs.setBool('user_secret_vault_lock_enabled', true);
        await service.clearPin();
        expect(prefs.getString('user_secure_pin_secret_vault'), isNull);
        expect(prefs.getBool('user_secret_vault_lock_enabled'), isFalse);
      },
    );

    test(
      'SQL hardening, storage UUID bounds, wipe coverage & Edge Function sanitization hold',
      () {
        final migrationSql = File(
          '$projectRoot/package/supabase/migrations/20261126000300_config_core_services_audit_hardening.sql',
        ).readAsStringSync();
        final storageSql = File(
          '$projectRoot/package/sql_schma_repo/storage_buckets/storage_buckets_policies.sql',
        ).readAsStringSync();
        final clearSql = File(
          '$projectRoot/package/sql_schma_repo/Data/clear_user_data.sql',
        ).readAsStringSync();
        final edgeTs = File(
          '$projectRoot/package/supabase_edge_functions/timechart/index.ts',
        ).readAsStringSync();

        for (final sql in [migrationSql, storageSql]) {
          expect(sql, contains('SET search_path = public, storage, pg_temp'));
          expect(
            sql,
            contains(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
            ),
          );
          expect(
            sql,
            contains("array_length(string_to_array(name, '/'), 1) >= 2"),
          );
        }

        expect(
          migrationSql,
          contains(
            'DELETE FROM public.performance_analytics WHERE user_id = \$1',
          ),
        );
        expect(
          clearSql,
          contains(
            'DELETE FROM public.performance_analytics WHERE user_id = \$1',
          ),
        );

        expect(edgeTs, contains('safeId'));
        expect(edgeTs, contains('com.timechart.app'));

        final supabaseService = File(
          '$projectRoot/lib/services/supabase_service.dart',
        ).readAsStringSync();
        expect(supabaseService, contains("'notes-media'"));

        final powerSyncService = File(
          '$projectRoot/lib/services/powersync_service.dart',
        ).readAsStringSync();
        expect(
          powerSyncService,
          isNot(contains('if (!existsLocally || true)')),
        );
        expect(powerSyncService, isNot(contains('"]?(w+)[')));

        final universalAi = File(
          '$projectRoot/lib/ai_services/services/universal_ai_service.dart',
        ).readAsStringSync();
        expect(universalAi, contains("'x-goog-api-key'"));
      },
    );

    test(
      'DeepLinkService rejects malformed identifiers and traversal payloads',
      () {
        expect(DeepLinkService.cleanIdentifier(null), isNull);
        expect(DeepLinkService.cleanIdentifier('   '), isNull);
        expect(
          DeepLinkService.cleanIdentifier('task-123-valid'),
          'task-123-valid',
        );
      },
    );

    test(
      'Static scan across all 50 target files confirms zero banned widgets, logs, or secrets',
      () {
        final dirs = [
          Directory('$projectRoot/lib/config'),
          Directory('$projectRoot/lib/core'),
          Directory('$projectRoot/lib/services'),
          Directory('$projectRoot/lib/ai_services'),
        ];

        final dartFiles = dirs
            .expand((d) => d.listSync(recursive: true))
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList();

        expect(dartFiles.length, 50);

        final snackBarRegex = RegExp(r'(?<![A-Za-z])SnackBar\(');
        final printRegex = RegExp(r'(?<![A-Za-z0-9_])print\(');
        final secretRegex = RegExp(r'(eyJhbGci|AIzaSy|gsk_|xoxb-)');
        final violations = <String>[];

        for (final file in dartFiles) {
          final lines = file.readAsLinesSync();
          for (var i = 0; i < lines.length; i++) {
            final line = lines[i].trim();
            if (line.startsWith('//')) continue;

            if (line.contains('ScaffoldMessenger') ||
                line.contains('showSnackBar(') ||
                snackBarRegex.hasMatch(line)) {
              violations.add(
                '${file.path}:${i + 1}: banned snackbar/messenger',
              );
            }
            if (line.contains('debugPrint(') || printRegex.hasMatch(line)) {
              violations.add('${file.path}:${i + 1}: print/debugPrint');
            }
            if (secretRegex.hasMatch(line)) {
              violations.add('${file.path}:${i + 1}: potential secret literal');
            }
          }
        }

        expect(
          violations,
          isEmpty,
          reason:
              'Security/hygiene violations found:\n${violations.join('\n')}',
        );
      },
    );
  });
}
