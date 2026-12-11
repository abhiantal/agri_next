import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:powersync/powersync.dart';
import 'package:time_chart/ai_services/constants/ai_constants.dart';
import 'package:time_chart/ai_services/services/nova_offline_engine.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import 'package:time_chart/core/utils/location_timezone_service.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:timezone/timezone.dart' as tz;

class _MockPowerSyncService extends Mock implements PowerSyncService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PowerSync Exclusion & Cross-User Upload Guard', () {
    test(
      'recordLocalSyncExclusion supplies synthetic non-null id and valid columns',
      () async {
        final mockPs = _MockPowerSyncService();
        when(() => mockPs.execute(any(), any())).thenAnswer((_) async {});

        await PowerSyncService.recordLocalSyncExclusion(
          mockPs,
          'bucket_models',
          '70311320-ae64-46c8-9538-607216b93e59',
        );

        final captured = verify(
          () => mockPs.execute(captureAny(), captureAny()),
        ).captured;
        final sql = captured[0] as String;
        final params = captured[1] as List<dynamic>;

        expect(
          sql,
          contains(
            'INSERT OR REPLACE INTO local_sync_exclusions (id, excluded_id, table_name, created_at)',
          ),
        );
        expect(params.length, equals(4));
        expect(
          params[0],
          equals('bucket_models_70311320-ae64-46c8-9538-607216b93e59'),
        );
        expect(params[1], equals('70311320-ae64-46c8-9538-607216b93e59'));
        expect(params[2], equals('bucket_models'));
        expect(DateTime.tryParse(params[3] as String), isNotNull);
      },
    );

    test('shouldSkipCrossUserUploadForTest blocks foreign hydrated writes', () {
      const me = 'user-me-111';
      const peer = 'user-peer-222';

      // Foreign chat PUT must be skipped so trg_guard_chat_creation_billing is never violated
      expect(
        PowerSyncService.shouldSkipCrossUserUploadForTest(
          'chats',
          UpdateType.put,
          {'id': 'c1', 'created_by': peer},
          me,
        ),
        isTrue,
      );

      // Own chat PUT proceeds normally
      expect(
        PowerSyncService.shouldSkipCrossUserUploadForTest(
          'chats',
          UpdateType.put,
          {'id': 'c1', 'created_by': me},
          me,
        ),
        isFalse,
      );

      // Foreign user_profiles hydration must never upload
      expect(
        PowerSyncService.shouldSkipCrossUserUploadForTest(
          'user_profiles',
          UpdateType.put,
          {'user_id': peer},
          me,
        ),
        isTrue,
      );

      // Incoming broadcast chat_messages from peer must never upload under current user
      expect(
        PowerSyncService.shouldSkipCrossUserUploadForTest(
          'chat_messages',
          UpdateType.put,
          {'sender_id': peer},
          me,
        ),
        isTrue,
      );

      // Foreign chat_members PUT must be skipped
      expect(
        PowerSyncService.shouldSkipCrossUserUploadForTest(
          'chat_members',
          UpdateType.put,
          {'user_id': peer},
          me,
        ),
        isTrue,
      );
    });
  });

  group('Timezone Resolution Hardening', () {
    test(
      'resolveTzLocation handles UTC, GMT, auto, empty, legacy names, and invalid names without throwing',
      () {
        LocationTimezoneService.ensureTimeZonesInitialized();
        final kolkata = tz.getLocation('Asia/Kolkata');
        tz.setLocalLocation(kolkata);

        expect(
          LocationTimezoneService.resolveTzLocation('UTC'),
          equals(tz.UTC),
        );
        expect(
          LocationTimezoneService.resolveTzLocation('GMT'),
          equals(tz.UTC),
        );
        expect(
          LocationTimezoneService.resolveTzLocation('Etc/UTC'),
          equals(tz.UTC),
        );
        expect(
          LocationTimezoneService.resolveTzLocation('Asia/Calcutta').name,
          equals('Asia/Kolkata'),
        );
        expect(
          LocationTimezoneService.resolveTzLocation('auto'),
          equals(kolkata),
        );
        expect(LocationTimezoneService.resolveTzLocation(''), equals(kolkata));
        expect(
          LocationTimezoneService.resolveTzLocation(null),
          equals(kolkata),
        );
        expect(
          LocationTimezoneService.resolveTzLocation('Mars/Olympus'),
          equals(kolkata),
        );

        // Repeated ensureTimeZonesInitialized must NOT wipe existing tz.local
        LocationTimezoneService.ensureTimeZonesInitialized();
        expect(tz.local.name, equals('Asia/Kolkata'));
      },
    );
  });

  group('ChatModel Parsing Resilience', () {
    test(
      'ChatModel.fromJson tolerates empty/corrupt metadata, double counts, and null member_role',
      () {
        final model = ChatModel.fromJson({
          'id': '86919ed0-0a77-4801-acda-b77cdbfe8b60',
          'type': 'one_on_one',
          'member_role': null,
          'is_active': 1,
          'total_members': 2.0,
          'unread_count': 1.0,
          'unread_mentions': 0.0,
          'metadata': '{bad-json',
          'last_message_data': 'corrupt-payload',
          'created_at': '2026-12-10T10:00:00Z',
          'updated_at': '2026-12-10T10:00:00Z',
        });

        expect(model.id, equals('86919ed0-0a77-4801-acda-b77cdbfe8b60'));
        expect(model.totalMembers, equals(2));
        expect(model.unreadCount, equals(1));
        expect(model.metadata, isEmpty);
        expect(model.lastMessage, isNull);
        expect(model.myRole, isNull);
      },
    );
  });

  group('NOVA AI Multi-Turn ChatGPT Flow, Error Filtering & Multimodal Safety', () {
    test(
      'buildConversationMessagesForTest builds multi-turn ChatGPT history cleanly',
      () {
        final msgs = UniversalAIService.buildConversationMessagesForTest(
          systemPrompt: 'You are NOVA AI.',
          conversationHistory: const [
            {'role': 'user', 'content': 'Explain recursion simply.'},
            {'role': 'assistant', 'content': 'A function calling itself.'},
          ],
          prompt: 'Give me a Dart example.',
        );

        expect(msgs.length, equals(4));
        expect(
          msgs[0],
          equals({'role': 'system', 'content': 'You are NOVA AI.'}),
        );
        expect(
          msgs[1],
          equals({'role': 'user', 'content': 'Explain recursion simply.'}),
        );
        expect(
          msgs[2],
          equals({
            'role': 'assistant',
            'content': 'A function calling itself.',
          }),
        );
        expect(
          msgs[3],
          equals({'role': 'user', 'content': 'Give me a Dart example.'}),
        );
      },
    );

    test(
      'isPollinationsErrorBody detects budget exhaustion banners and accepts real replies',
      () {
        expect(
          UniversalAIService.isPollinationsErrorBody(
            'The API key used for this request has reached its budget. Please top up.',
          ),
          isTrue,
        );
        expect(
          UniversalAIService.isPollinationsErrorBody('<!DOCTYPE html><html>'),
          isTrue,
        );
        expect(
          UniversalAIService.isPollinationsErrorBody(
            'Here is a concise explanation of photosynthesis.',
          ),
          isFalse,
        );
      },
    );

    test(
      'NovaOfflineEngine and processMultimodalMedia never fabricate image hardware sightings',
      () async {
        final engine = NovaOfflineEngine();
        final offlineVision = engine.generateContextualFallback(
          taskCategory: NovaTaskCategory.visionVerification,
          prompt: 'The user attached an image asset: "photo.jpg" (jpg).',
        );
        expect(
          offlineVision.contains('Hardware / Physical Artifact Evidence'),
          isFalse,
        );
        expect(offlineVision, contains('No Internet Connection'));

        final missingPath =
            '${Directory.systemTemp.path}/nonexistent_test_img_999.jpg';
        final result = await UniversalAIService().processMultimodalMedia(
          mediaPathOrUrl: missingPath,
          mediaType: 'image',
        );
        expect(result, contains('Image Not Accessible'));
        expect(
          result,
          isNot(contains('Hardware / Physical Artifact Evidence')),
        );
      },
    );
  });
}
