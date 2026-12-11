import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:time_chart/features/chats/model/chat_invite_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';

class ChatInviteRepository {
  final SupabaseClient? _injectedSupabase;
  SupabaseClient get _supabase => _injectedSupabase ?? Supabase.instance.client;
  Future<SupabaseClient> get _supaClient async {
    final connectivity = await Connectivity().checkConnectivity();
    if (!connectivity.any((r) => r != ConnectivityResult.none)) {
      throw Exception('Offline');
    }
    return _supabase;
  }

  ChatInviteRepository({SupabaseClient? supabase})
    : _injectedSupabase = supabase;

  // ---------------------------------------------------------------------------
  // UTILITIES
  // ---------------------------------------------------------------------------

  bool isInviteLink(String text) {
    return text.contains('/join') ||
        text.contains('timechart://join') ||
        text.contains('chat.invite');
  }

  String? extractCodeFromLink(String link) {
    final uri = Uri.tryParse(link);
    if (uri == null) return null;

    if (uri.pathSegments.contains('join')) {
      final index = uri.pathSegments.indexOf('join');
      if (index + 1 < uri.pathSegments.length &&
          uri.pathSegments[index + 1].isNotEmpty) {
        return uri.pathSegments[index + 1];
      }
    } else if (uri.host == 'join' && uri.pathSegments.isNotEmpty) {
      return uri.pathSegments.first;
    }
    return uri.queryParameters['c'] ??
        uri.queryParameters['code'] ??
        uri.queryParameters['invite'];
  }

  // ---------------------------------------------------------------------------
  // ACTIONS
  // ---------------------------------------------------------------------------

  Future<ChatResult<ChatInviteModel>> createInvite({
    required String chatId,
    ChatInviteType type = ChatInviteType.multiUse,
    int? maxUses,
    DateTime? expiresAt,
  }) async {
    try {
      final response = await (await _supaClient).rpc(
        'create_chat_invite',
        params: {
          'p_chat_id': chatId,
          'p_type': type.toJson(),
          'p_max_uses': maxUses,
          'p_expires_at': expiresAt?.toUtc().toIso8601String(),
        },
      );

      ChatInviteModel invite;
      if (response is Map) {
        invite = ChatInviteModel.fromJson(Map<String, dynamic>.from(response));
      } else {
        invite = await _fetchInviteById(response.toString());
      }
      return ChatResult.success(invite);
    } catch (e) {
      return ChatResult.fail(e.toString());
    }
  }

  Future<ChatResult<ChatInviteModel>> createQuickInvite({
    required String chatId,
    required InvitePreset preset,
  }) async {
    int? maxUses = preset.maxUses;
    DateTime? expiresAt;

    if (preset.duration != null) {
      expiresAt = DateTime.now().add(preset.duration!);
    }

    return createInvite(chatId: chatId, maxUses: maxUses, expiresAt: expiresAt);
  }

  Future<ChatInviteModel?> getInviteByCode(String code) async {
    final response = await _supabase
        .rpc('get_chat_invite_by_code', params: {'p_code': code})
        .maybeSingle();

    if (response == null) return null;
    return ChatInviteModel.fromJson(Map<String, dynamic>.from(response));
  }

  Future<InviteLinkInfo> previewInvite(String code) async {
    final invite = await getInviteByCode(code);
    if (invite == null || !invite.isValid) {
      final reason = invite == null
          ? 'Invalid or expired code'
          : (invite.isRevoked
                ? 'This invite link has been revoked'
                : invite.isExpired
                ? 'This invite link has expired'
                : invite.isLimitReached
                ? 'This invite link has reached its member limit'
                : 'Invalid invite link');
      return InviteLinkInfo(isValid: false, error: reason);
    }
    return InviteLinkInfo(isValid: true, invite: invite);
  }

  Future<JoinResult> joinViaCode(String code) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        return JoinResult.fail('Not authenticated');
      }

      final result = await (await _supaClient).rpc(
        'join_chat_via_invite',
        params: {'p_code': code, 'p_user_id': user.id},
      );

      if (result is Map) {
        final success = result['success'] == true;
        if (success) {
          final chatId = result['chat_id']?.toString();
          return JoinResult.success(chatId);
        } else {
          return JoinResult.fail(
            result['error']?.toString() ?? 'Failed to join chat',
          );
        }
      }

      return JoinResult.success(result.toString());
    } catch (e) {
      return JoinResult.fail(e.toString());
    }
  }

  Future<JoinResult> joinViaLink(String link) async {
    final code = extractCodeFromLink(link);
    if (code == null) return JoinResult.fail('Invalid link');
    return joinViaCode(code);
  }

  Future<ChatResult<void>> revokeInvite(String inviteId) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return ChatResult.fail('Not authenticated');

      await (await _supaClient).rpc(
        'revoke_chat_invite',
        params: {'p_invite_id': inviteId, 'p_user_id': user.id},
      );
      // Return success with null data
      return ChatResult.success(null);
    } catch (e) {
      return ChatResult.fail(e.toString());
    }
  }

  Future<List<ChatInviteModel>> getChatInvites(
    String chatId, {
    bool activeOnly = true,
  }) async {
    var builder = _supabase.from('chat_invites').select().eq('chat_id', chatId);

    if (activeOnly) {
      builder = builder.eq('is_active', true);
    }

    final response = await builder
        .order('created_at', ascending: false)
        .limit(50);
    return (response as List).map((e) => ChatInviteModel.fromJson(e)).toList();
  }

  Future<ChatInviteModel> _fetchInviteById(String id) async {
    final response = await _supabase
        .from('chat_invites')
        .select()
        .eq('id', id)
        .single();
    return ChatInviteModel.fromJson(response);
  }

  void dispose() {}
}
