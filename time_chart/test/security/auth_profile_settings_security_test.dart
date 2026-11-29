import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const projectRoot = r'D:\flutter_projects\time_chart';

  group('Auth, Profile & Settings Security Invariants', () {
    test(
      'Migration 20261126000200 and modular SQL lock down anon scraping, storage IDOR, and RPC ownership',
      () {
        final migrationSql = File(
          '$projectRoot/package/supabase/migrations/20261126000200_auth_profile_settings_audit_hardening.sql',
        ).readAsStringSync();

        expect(
          migrationSql,
          contains(
            'CREATE POLICY "user_profiles_select_public" ON public.user_profiles\n    FOR SELECT TO authenticated',
          ),
        );
        expect(
          migrationSql,
          contains('REVOKE ALL ON TABLE public.user_profiles FROM anon'),
        );
        expect(migrationSql, contains('SET search_path = public, pg_temp'));
        expect(migrationSql, contains('v_attempts < 50'));
        expect(
          migrationSql,
          contains(
            'REVOKE ALL ON FUNCTION public.delete_storage_object(TEXT, TEXT) FROM PUBLIC, anon, authenticated',
          ),
        );
        expect(
          migrationSql,
          contains(
            'REVOKE ALL ON FUNCTION internal.delete_storage_object(TEXT, TEXT) FROM PUBLIC, anon, authenticated',
          ),
        );
        expect(
          migrationSql,
          contains(
            'REVOKE ALL ON FUNCTION internal.clear_user_data(UUID) FROM PUBLIC, anon, authenticated',
          ),
        );
        expect(
          migrationSql,
          contains(
            'REVOKE ALL ON FUNCTION internal.delete_own_account_internal(uuid) FROM PUBLIC, anon, authenticated',
          ),
        );
        expect(migrationSql, contains('internal.fn_get_user_tz(p_user_id)'));

        final profilesSql = File(
          '$projectRoot/package/sql_schma_repo/Core/user_profiles.sql',
        ).readAsStringSync();
        expect(
          profilesSql,
          contains('REVOKE ALL ON TABLE public.user_profiles FROM anon'),
        );
        expect(profilesSql, contains('FOR SELECT TO authenticated'));
        expect(
          profilesSql,
          isNot(contains('GRANT SELECT ON TABLE public.user_profiles TO anon')),
        );
        expect(
          profilesSql,
          contains(
            'GRANT EXECUTE ON FUNCTION public.check_username_available(TEXT, UUID) TO authenticated, anon, service_role',
          ),
        );

        final settingsSql = File(
          '$projectRoot/package/sql_schma_repo/Core/user_settings.sql',
        ).readAsStringSync();
        expect(settingsSql, isNot(contains('WHERE user_id IS NULL LIMIT 1')));
        expect(settingsSql, contains('p_user_id IS DISTINCT FROM auth.uid()'));
        expect(
          settingsSql,
          contains(
            'REVOKE ALL ON TABLE public.user_settings FROM PUBLIC, anon',
          ),
        );

        final storageCleanupSql = File(
          '$projectRoot/package/sql_schma_repo/Data/selective_storage_cleanup.sql',
        ).readAsStringSync();
        expect(
          storageCleanupSql,
          contains(
            'REVOKE ALL ON FUNCTION public.delete_storage_object(TEXT, TEXT) FROM PUBLIC, anon, authenticated',
          ),
        );

        final clearUserDataSql = File(
          '$projectRoot/package/sql_schma_repo/Data/clear_user_data.sql',
        ).readAsStringSync();
        expect(
          clearUserDataSql,
          contains('CREATE OR REPLACE FUNCTION public.clear_user_data()'),
        );
        expect(clearUserDataSql, contains('SECURITY DEFINER'));
        expect(
          clearUserDataSql,
          contains(
            'REVOKE ALL ON FUNCTION internal.clear_user_data(UUID) FROM PUBLIC, anon, authenticated',
          ),
        );

        final deleteAccountSql = File(
          '$projectRoot/package/sql_schma_repo/Data/delete_own_account.sql',
        ).readAsStringSync();
        expect(
          deleteAccountSql,
          contains(
            'REVOKE ALL ON FUNCTION internal.delete_own_account_internal(uuid) FROM PUBLIC, anon, authenticated',
          ),
        );
      },
    );

    test(
      'Dart modules enforce privacy boundaries, injection escaping, and banned-pattern hygiene',
      () {
        final searchRepo = File(
          '$projectRoot/lib/user_profile/create_edit_profile/profile_repository.dart',
        ).readAsStringSync();
        expect(searchRepo, isNot(contains('email.ilike')));
        expect(searchRepo, isNot(contains('LOWER(email) LIKE')));
        expect(searchRepo, contains('_sanitizePostgrestFilterTerm'));
        expect(searchRepo, contains('_escapeLike'));

        final profileCard = File(
          '$projectRoot/lib/user_profile/view_profile/widgets/user_profile_card.dart',
        ).readAsStringSync();
        expect(
          profileCard,
          contains('if (isOwnProfile && profile.email.trim().isNotEmpty)'),
        );

        final authProvider = File(
          '$projectRoot/lib/Authentication/provider/auth_provider.dart',
        ).readAsStringSync();
        expect(authProvider, isNot(contains(r'Attempting signup for: $email')));
        expect(authProvider, isNot(contains(r'Attempting signin for: $email')));
        expect(
          authProvider,
          isNot(contains(r'Google user obtained: ${googleUser.email}')),
        );
        expect(authProvider, contains("'check_username_available'"));

        final dirs = [
          Directory('$projectRoot/lib/Authentication'),
          Directory('$projectRoot/lib/user_profile'),
          Directory('$projectRoot/lib/user_settings'),
        ];

        final dartFiles = dirs
            .expand((d) => d.listSync(recursive: true))
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList();

        expect(dartFiles.length, greaterThanOrEqualTo(40));

        for (final file in dartFiles) {
          final content = file.readAsStringSync();
          expect(
            content,
            isNot(contains('ScaffoldMessenger')),
            reason: 'Banned ScaffoldMessenger found in ${file.path}',
          );
          expect(
            content,
            isNot(contains('eyJhbGci')),
            reason: 'Hardcoded JWT token found in ${file.path}',
          );
          expect(
            RegExp(r'\bprint\(').hasMatch(content),
            isFalse,
            reason: 'Raw print() found in ${file.path}',
          );
          expect(
            content,
            isNot(contains('debugPrint(')),
            reason: 'debugPrint() found in ${file.path}',
          );
        }
      },
    );
  });
}
