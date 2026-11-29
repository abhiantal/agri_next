import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/calling/models/call_model.dart';
import 'package:time_chart/features/calling/providers/call_provider.dart';
import 'package:time_chart/features/calling/services/call_ringtone_service.dart';
import 'package:time_chart/features/calling/services/ice_server_service.dart';
import 'package:time_chart/services/supabase_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Calling Unit Tests — CallModel Edge Cases & Sync', () {
    test(
      'copyWith preserves offerSdp, answerSdp, callerCandidates & receiverCandidates',
      () {
        const original = CallModel(
          callId: 'c-sdp-1',
          callerId: 'u-1',
          callerName: 'Alice',
          receiverId: 'u-2',
          receiverName: 'Bob',
          chatId: 'chat-1',
          type: CallType.video,
          status: CallStatus.calling,
          offerSdp: 'v=0 offer',
          answerSdp: 'v=0 answer',
          callerCandidates: [
            {'candidate': 'cand-a'},
          ],
          receiverCandidates: [
            {'candidate': 'cand-b'},
          ],
        );

        final updated = original.copyWith(status: CallStatus.connected);
        expect(updated.status, equals(CallStatus.connected));
        expect(updated.offerSdp, equals('v=0 offer'));
        expect(updated.answerSdp, equals('v=0 answer'));
        expect(updated.callerCandidates?.length, equals(1));
        expect(updated.receiverCandidates?.length, equals(1));

        final overridden = original.copyWith(offerSdp: 'v=0 offer-2');
        expect(overridden.offerSdp, equals('v=0 offer-2'));
      },
    );

    test(
      'fromJson handles empty metadata strings, snake_case flags, malformed dates and JSON',
      () {
        final parsed = CallModel.fromJson({
          'id': 'call-edge-1',
          'caller_id': 'u-caller',
          'receiver_id': 'u-receiver',
          'chat_id': 'chat-edge',
          'is_video': 1,
          'status': 'invalid_unknown_status',
          'duration_seconds': '42',
          'started_at': 'not-a-date',
          'is_muted': 1,
          'is_camera_off': 'true',
          'is_speaker_on': true,
          'offer_sdp': 'v=0 sdp',
          'metadata': '{invalid-json',
          'caller_name': 'PriorityFallbackName',
        });

        expect(parsed.callId, equals('call-edge-1'));
        expect(parsed.isVideo, isTrue);
        expect(parsed.status, equals(CallStatus.calling)); // safe default
        expect(parsed.durationSeconds, equals(42));
        expect(parsed.startedAt, isNull);
        expect(parsed.isMuted, isTrue);
        expect(parsed.isCameraOff, isTrue);
        expect(parsed.isSpeakerOn, isTrue);
        expect(parsed.offerSdp, equals('v=0 sdp'));
        expect(parsed.callerName, equals('PriorityFallbackName'));

        // Empty metadata string name falls back cleanly to non-empty top-level name
        final withEmptyMetaName = CallModel.fromJson({
          'id': 'call-edge-2',
          'caller_id': 'u-1',
          'receiver_id': 'u-2',
          'chat_id': 'c-2',
          'is_video': false,
          'metadata': {'caller_name': '   ', 'receiver_name': ''},
          'caller_name': 'Fallback Alice',
          'receiver_name': 'Fallback Bob',
        });
        expect(withEmptyMetaName.callerName, equals('Fallback Alice'));
        expect(withEmptyMetaName.receiverName, equals('Fallback Bob'));
      },
    );
  });

  group('Calling Unit Tests — IceServerService & RingtoneService', () {
    test(
      'IceServerService returns Google STUN fallback and clears cache cleanly',
      () async {
        final ice = IceServerService();
        ice.invalidateCache();
        final servers = await ice.getIceServers();
        expect(servers, isNotEmpty);
        expect(servers.first['urls'], contains('stun:stun.l.google.com:19302'));
        ice.invalidateCache();
      },
    );

    test(
      'CallRingtoneService stop resets state safely without platform audio',
      () async {
        final ringtone = CallRingtoneService();
        await ringtone.playIncomingRingtone(callId: 'call-tone-1');
        await ringtone.stop();
        expect(ringtone.isPlaying, isFalse);
      },
    );
  });

  group('Supabase Realtime Expired JWT Recovery & CallProvider Resilience', () {
    setUpAll(() {
      registerFallbackValue(_StubRealtimeChannel('fallback'));
    });

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (_) async => ['wifi'],
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('flutter_callkit_incoming'),
        (_) async => null,
      );
    });

    String buildTestJwt(int expUnixSeconds) {
      final header = base64Url
          .encode(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})))
          .replaceAll('=', '');
      final payload = base64Url
          .encode(
            utf8.encode(
              jsonEncode({'sub': 'u-jwt-1', 'exp': expUnixSeconds}),
            ),
          )
          .replaceAll('=', '');
      return '$header.$payload.sig';
    }

    Session buildSession({required int offsetSeconds}) {
      final exp =
          (DateTime.now().millisecondsSinceEpoch ~/ 1000) + offsetSeconds;
      return Session(
        accessToken: buildTestJwt(exp),
        expiresIn: 3600,
        refreshToken: 'refresh-tok-1',
        tokenType: 'bearer',
        user: const User(
          id: 'u-jwt-1',
          appMetadata: {},
          userMetadata: {},
          aud: 'authenticated',
          createdAt: '2026-11-28T00:00:00Z',
        ),
      );
    }

    test('isJwtExpiredError & isSessionExpiringSoon classify tokens accurately', () {
      expect(
        SupabaseService.isJwtExpiredError(
          Exception('"InvalidJWTToken: Token has expired 5285 seconds ago"'),
        ),
        isTrue,
      );
      expect(SupabaseService.isJwtExpiredError(Exception('JWT expired')), isTrue);
      expect(
        SupabaseService.isJwtExpiredError(Exception('SocketException')),
        isFalse,
      );
      expect(SupabaseService.isJwtExpiredError(null), isFalse);

      expect(
        SupabaseService.isSessionExpiringSoon(buildSession(offsetSeconds: -5285)),
        isTrue,
      );
      expect(
        SupabaseService.isSessionExpiringSoon(buildSession(offsetSeconds: 15)),
        isTrue,
      );
      expect(
        SupabaseService.isSessionExpiringSoon(buildSession(offsetSeconds: 3600)),
        isFalse,
      );
      expect(SupabaseService.isSessionExpiringSoon(null), isFalse);
    });

    test('refreshSessionLocked coalesces concurrent expired-token refreshes onto 1 call', () async {
      final mockClient = _MockSupabaseClient();
      final mockAuth = _MockGoTrueClient();
      final mockRealtime = _MockRealtimeClient();

      final expired = buildSession(offsetSeconds: -5285);
      final fresh = buildSession(offsetSeconds: 3600);
      Session? activeSession = expired;

      when(() => mockClient.auth).thenReturn(mockAuth);
      when(() => mockClient.realtime).thenReturn(mockRealtime);
      when(() => mockAuth.currentSession).thenAnswer((_) => activeSession);
      when(() => mockRealtime.setAuth(any())).thenAnswer((_) async {});
      when(() => mockAuth.refreshSession()).thenAnswer((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        activeSession = fresh;
        return AuthResponse(session: fresh, user: fresh.user);
      });

      final results = await Future.wait([
        SupabaseService.refreshSessionLocked(mockClient),
        SupabaseService.refreshSessionLocked(mockClient),
        SupabaseService.refreshSessionLocked(mockClient),
        SupabaseService.refreshSessionLocked(mockClient),
      ]);

      for (final res in results) {
        expect(res.error, isNull);
        expect(res.session?.accessToken, equals(fresh.accessToken));
      }
      verify(() => mockAuth.refreshSession()).called(1);
      verify(() => mockRealtime.setAuth(fresh.accessToken)).called(1);
    });

    test('CallProvider skips expired-JWT subscribe on startup, waits for token refresh, and recovers from channelError', () async {
      final mockClient = _MockSupabaseClient();
      final mockAuth = _MockGoTrueClient();
      final mockRealtime = _MockRealtimeClient();
      final authController = StreamController<AuthState>.broadcast();
      addTearDown(authController.close);

      final expired = buildSession(offsetSeconds: -5285);
      final fresh = buildSession(offsetSeconds: 3600);
      final fresher = buildSession(offsetSeconds: 7200);
      Session? activeSession = expired;
      var allowRefreshSuccess = false;

      when(() => mockClient.auth).thenReturn(mockAuth);
      when(() => mockClient.realtime).thenReturn(mockRealtime);
      when(() => mockAuth.currentSession).thenAnswer((_) => activeSession);
      when(() => mockAuth.onAuthStateChange).thenAnswer((_) => authController.stream);
      when(() => mockRealtime.setAuth(any())).thenAnswer((_) async {});
      when(() => mockClient.removeChannel(any())).thenAnswer((_) async => 'ok');
      when(() => mockAuth.refreshSession()).thenAnswer((_) async {
        if (!allowRefreshSuccess) {
          throw const AuthException('offline at startup');
        }
        activeSession = fresher;
        return AuthResponse(session: fresher, user: fresher.user);
      });

      final List<_StubRealtimeChannel> createdChannels = [];
      when(() => mockClient.channel(any())).thenAnswer((invocation) {
        final ch = _StubRealtimeChannel(
          invocation.positionalArguments.first as String,
        );
        createdChannels.add(ch);
        return ch;
      });

      final provider = CallProvider(supabaseClient: mockClient);
      provider.initialize(userId: 'u-jwt-1');

      // Initial startup is offline with expired JWT -> MUST NOT open channel yet!
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(createdChannels, isEmpty);
      expect(provider.isIncomingRealtimeSubscribed, isFalse);

      // Auth recovers (e.g. tokenRefreshed event fires) -> subscribes immediately with fresh token
      activeSession = fresh;
      authController.add(AuthState(AuthChangeEvent.tokenRefreshed, fresh));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(createdChannels.length, 1);
      expect(createdChannels.first.topic, 'user_incoming_calls_u-jwt-1');
      createdChannels.first.emitStatus(RealtimeSubscribeStatus.subscribed);
      expect(provider.isIncomingRealtimeSubscribed, isTrue);

      // Simulate later InvalidJWTToken channelError -> refreshes and auto-resubscribes cleanly
      allowRefreshSuccess = true;
      createdChannels.first.emitStatus(
        RealtimeSubscribeStatus.channelError,
        Exception('"InvalidJWTToken: Token has expired 120 seconds ago"'),
      );
      expect(provider.isIncomingRealtimeSubscribed, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 420));
      expect(createdChannels.length, 2);
      createdChannels.last.emitStatus(RealtimeSubscribeStatus.subscribed);
      expect(provider.isIncomingRealtimeSubscribed, isTrue);

      provider.dispose();
    });
  });
}

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockGoTrueClient extends Mock implements GoTrueClient {}

class _MockRealtimeClient extends Mock implements RealtimeClient {}

class _StubRealtimeChannel extends Fake implements RealtimeChannel {
  @override
  final String topic;

  void Function(RealtimeSubscribeStatus status, Object? error)? _statusCallback;

  _StubRealtimeChannel(this.topic);

  @override
  RealtimeChannel onPostgresChanges({
    required PostgresChangeEvent event,
    String? schema,
    String? table,
    PostgresChangeFilter? filter,
    List<PostgresChangeFilter>? filters,
    List<String>? select,
    required void Function(PostgresChangePayload payload) callback,
  }) {
    return this;
  }

  @override
  RealtimeChannel subscribe([
    void Function(RealtimeSubscribeStatus status, Object? error)? callback,
    Duration? timeout,
  ]) {
    _statusCallback = callback;
    return this;
  }

  void emitStatus(RealtimeSubscribeStatus status, [Object? error]) {
    _statusCallback?.call(status, error);
  }

  @override
  Future<String> unsubscribe([Duration? timeout]) async => 'ok';
}
