import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Calling System Smoke & Structural Integrity Checks', () {
    test(
      'All calling Dart, SQL, Edge Function & sound asset files exist on disk',
      () {
        const requiredFiles = [
          'lib/features/calling/models/call_model.dart',
          'lib/features/calling/providers/call_provider.dart',
          'lib/features/calling/repositories/call_session_repository.dart',
          'lib/features/calling/screens/call_screen.dart',
          'lib/features/calling/screens/group_call_screen.dart',
          'lib/features/calling/services/call_api_service.dart',
          'lib/features/calling/services/call_permission_service.dart',
          'lib/features/calling/services/call_ringtone_service.dart',
          'lib/features/calling/services/call_session.dart',
          'lib/features/calling/services/ice_server_service.dart',
          'lib/features/calling/services/incoming_call_coordinator.dart',
          'lib/features/calling/services/signaling_service.dart',
          'lib/features/calling/services/webrtc_call_service.dart',
          'lib/features/calling/widgets/incoming_call_dialog.dart',
          'package/sql_schma_repo/Chats/call_sessions.sql',
          'package/supabase/migrations/20261127000200_calling_audit_hardening.sql',
          'package/supabase_edge_functions/voip/get-ice-servers/index.ts',
          'package/supabase_edge_functions/voip/send-call-push/index.ts',
          'assets/sounds/chat_outgoing_ringtone.wav',
        ];

        for (final path in requiredFiles) {
          final file = File(path);
          expect(file.existsSync(), isTrue, reason: 'Missing file: $path');
          expect(
            file.lengthSync(),
            greaterThan(0),
            reason: 'Empty file: $path',
          );
        }

        // Proven-unused stub was removed cleanly
        expect(
          File(
            'lib/features/calling/widgets/in_call_minimized_banner.dart',
          ).existsSync(),
          isFalse,
        );
      },
    );

    test(
      'Zero default SnackBar, print, debugPrint, TODO, or MaterialPageRoute in lib/features/calling',
      () {
        final callingDir = Directory('lib/features/calling');
        final forbidden = RegExp(
          r'ScaffoldMessenger|showSnackBar|SnackBar\(|(?<![.\w])print\(|debugPrint\(|TODO|FIXME|MaterialPageRoute',
        );
        final violations = <String>[];
        for (final entity in callingDir.listSync(recursive: true)) {
          if (entity is File && entity.path.endsWith('.dart')) {
            final content = entity.readAsStringSync();
            if (forbidden.hasMatch(content)) {
              violations.add(entity.path);
            }
          }
        }
        expect(violations, isEmpty);
      },
    );

    test(
      'AppRoutes registers callScreen & groupCallScreen; CallApiService invokes deployed send-call-push slug',
      () {
        final routes = File(
          'lib/core/routes/app_routes.dart',
        ).readAsStringSync();
        expect(routes, contains("name: 'callScreen'"));
        expect(routes, contains("name: 'groupCallScreen'"));

        final apiService = File(
          'lib/features/calling/services/call_api_service.dart',
        ).readAsStringSync();
        expect(apiService, contains("invoke('send-call-push'"));

        final fcmCore = File(
          'lib/notifications/core/firebase_notification_core.dart',
        ).readAsStringSync();
        expect(
          fcmCore,
          contains('await cp.handleIncomingCallFromNotification(call)'),
        );
      },
    );
  });
}
