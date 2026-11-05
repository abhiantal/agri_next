// ============================================================
// FILE: lib/subscription/services/squad_service.dart
// PURPOSE: Complete management service for the 4-Account Squad
//          (Family Pack) plan backed 100% authoritatively by
//          payment_transactions (squad_members JSONB & metadata).
//          Guarantees zero fake active plans without real payment.
// ============================================================

import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../services/powersync_service.dart';
import '../../widgets/logger.dart';

class SquadMember {
  final String userId;
  final String name;
  final String username;
  final String? avatarUrl;
  final bool isOwner;
  final DateTime joinedAt;
  final int slotIndex;

  const SquadMember({
    required this.userId,
    required this.name,
    required this.username,
    this.avatarUrl,
    required this.isOwner,
    required this.joinedAt,
    required this.slotIndex,
  });

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'name': name,
    'username': username,
    'avatar_url': avatarUrl,
    'is_owner': isOwner,
    'joined_at': joinedAt.toIso8601String(),
    'slot_index': slotIndex,
  };

  factory SquadMember.fromJson(Map<String, dynamic> json) {
    return SquadMember(
      userId: json['user_id']?.toString() ?? '',
      name: json['name']?.toString() ?? json['display_name']?.toString() ?? 'Squad Member',
      username: json['username']?.toString() ?? 'user',
      avatarUrl: json['avatar_url']?.toString() ?? json['profile_url']?.toString(),
      isOwner: json['is_owner'] == true || json['role']?.toString() == 'owner',
      joinedAt: json['joined_at'] != null
          ? DateTime.tryParse(json['joined_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      slotIndex: json['slot_index'] as int? ?? 0,
    );
  }
}

class Squad {
  final String id;
  final String ownerId;
  final String ownerName;
  final String inviteCode;
  final DateTime createdAt;
  final DateTime expiresAt;
  /// 'monthly' or 'annual'
  final String billingCycle;
  final List<SquadMember> members;

  static const int maxSlots = 4;

  Squad({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    required this.inviteCode,
    required this.createdAt,
    required this.expiresAt,
    String? billingCycle,
    required this.members,
  }) : billingCycle = billingCycle ?? 'monthly';

  int get filledSlots => members.length;
  int get availableSlots => (maxSlots - members.length).clamp(0, maxSlots);
  bool get isFull => members.length >= maxSlots;
  bool get isExpired => DateTime.now().isAfter(expiresAt);

  Map<String, dynamic> toJson() => {
    'id': id,
    'owner_id': ownerId,
    'owner_name': ownerName,
    'invite_code': inviteCode,
    'created_at': createdAt.toIso8601String(),
    'expires_at': expiresAt.toIso8601String(),
    'billing_cycle': billingCycle,
    'members': members.map((m) => m.toJson()).toList(),
  };

  factory Squad.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'] as List<dynamic>? ?? [];
    String parseBillingCycle() {
      final raw = json['billing_cycle'];
      if (raw == null) return 'monthly';
      final s = raw.toString().toLowerCase().trim();
      return s == 'annual' ? 'annual' : 'monthly';
    }

    return Squad(
      id: json['id']?.toString() ?? const Uuid().v4(),
      ownerId: json['owner_id']?.toString() ?? '',
      ownerName: json['owner_name']?.toString() ?? 'Squad Host',
      inviteCode: json['invite_code']?.toString() ?? '',
      billingCycle: parseBillingCycle(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'].toString()) ??
              DateTime.now().add(const Duration(days: 30))
          : DateTime.now().add(const Duration(days: 30)),
      members: rawMembers
          .map((m) => SquadMember.fromJson(m as Map<String, dynamic>))
          .toList(),
    );
  }

  Squad copyWith({
    String? inviteCode,
    DateTime? expiresAt,
    String? billingCycle,
    List<SquadMember>? members,
  }) {
    return Squad(
      id: id,
      ownerId: ownerId,
      ownerName: ownerName,
      inviteCode: inviteCode ?? this.inviteCode,
      createdAt: createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      billingCycle: billingCycle ?? this.billingCycle,
      members: members ?? this.members,
    );
  }
}

// Backward-compatibility aliases
typedef StudySquadMember = SquadMember;
typedef StudySquad = Squad;
typedef StudySquadService = SquadService;

class SquadService {
  static final SquadService _instance = SquadService._internal();
  factory SquadService() => _instance;
  SquadService._internal();

  static const String _prefsKeyPrefix = 'study_squad_cache_';
  final _random = Random();

  /// Generates a human-friendly 6-character squad code (e.g. TC9842)
  String generateCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final code = List.generate(4, (_) => chars[_random.nextInt(chars.length)]).join();
    final digits = List.generate(2, (_) => _random.nextInt(10)).join();
    return '$code$digits';
  }

  /// Completely clears any local squad caches from SharedPreferences.
  Future<void> clearAllSquadCaches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_prefsKeyPrefix)).toList();
      for (final k in keys) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }

  // ──────────────────────────────────────────────────────────────
  // LOAD AUTHORITATIVE SQUAD
  // ──────────────────────────────────────────────────────────────

  /// Authoritatively fetches the squad for a given user from payment_transactions.
  /// If no valid paid transaction exists, returns null. Never falls back to fake squads.
  Future<Squad?> getSquadForUser(String userId) async {
    final client = Supabase.instance.client;
    final authId = client.auth.currentUser?.id;
    final candidateIds = <String>{
      if (userId.trim().isNotEmpty) userId.trim(),
      if (authId != null && authId.trim().isNotEmpty) authId.trim(),
    }.toList();

    if (candidateIds.isEmpty) return null;

    final prefs = await SharedPreferences.getInstance();

    try {
      // 1. Authoritative check in payment_transactions: Owner
      Map<String, dynamic>? ownerTxn;
      for (final cid in candidateIds) {
        try {
          final rows = await client
              .from('payment_transactions')
              .select()
              .eq('user_id', cid)
              .or('plan_type.eq.study_squad,plan_id.eq.study_squad')
              .eq('status', 'success')
              .order('created_at', ascending: false)
              .limit(1);

          if (rows.isNotEmpty) {
            ownerTxn = rows.first;
            break;
          }
        } catch (e) {
          logD('Payment transactions owner query note: $e');
        }
      }

      if (ownerTxn != null) {
        final meta = (ownerTxn['metadata'] as Map<dynamic, dynamic>? ?? {}).cast<String, dynamic>();
        final createdAt = DateTime.tryParse(meta['started_at']?.toString() ?? ownerTxn['created_at']?.toString() ?? '') ?? DateTime.now();
        final expiresAt = DateTime.tryParse(meta['expires_at']?.toString() ?? '') ?? createdAt.add(const Duration(days: 30));

        if (DateTime.now().isAfter(expiresAt)) {
          logW('Squad transaction ${ownerTxn['id']} is expired on $expiresAt');
          for (final cid in candidateIds) {
            await prefs.remove('$_prefsKeyPrefix$cid');
          }
          return null;
        }

        final squad = _squadFromTxn(ownerTxn);
        await _cacheSquadLocally(squad);
        return squad;
      }

      // 2. Authoritative check in payment_transactions: Member in squad_members JSONB
      try {
        for (final cid in candidateIds) {
          final rows = await client
              .from('payment_transactions')
              .select()
              .or('plan_type.eq.study_squad,plan_id.eq.study_squad')
              .eq('status', 'success')
              .filter('squad_members', 'cs', '[{"user_id":"$cid"}]')
              .order('created_at', ascending: false)
              .limit(1);

          if (rows.isNotEmpty) {
            final row = rows.first;
            final meta = (row['metadata'] as Map<dynamic, dynamic>? ?? {}).cast<String, dynamic>();
            final createdAt = DateTime.tryParse(meta['started_at']?.toString() ?? row['created_at']?.toString() ?? '') ?? DateTime.now();
            final expiresAt = DateTime.tryParse(meta['expires_at']?.toString() ?? '') ?? createdAt.add(const Duration(days: 30));

            if (DateTime.now().isBefore(expiresAt)) {
              final squad = _squadFromTxn(row);
              await _cacheSquadLocally(squad);
              return squad;
            }
          }
        }
      } catch (e) {
        logD('Payment transactions member query note: $e');
      }

      // 3. User is neither owner nor active member of any paid squad
      for (final cid in candidateIds) {
        await prefs.remove('$_prefsKeyPrefix$cid');
      }
      return null;
    } catch (e) {
      logE('Supabase getSquadForUser error: $e');
      for (final cid in candidateIds) {
        await prefs.remove('$_prefsKeyPrefix$cid');
      }
      return null;
    }
  }

  /// Retrieves the squad for an owner who purchased the plan.
  /// If no payment transaction exists, this NEVER creates a fake active plan.
  Future<Squad?> createOrGetSquad({
    required String ownerId,
    required String ownerName,
    required String ownerUsername,
    String? ownerAvatarUrl,
    Duration duration = const Duration(days: 30),
    String billingCycle = 'monthly',
  }) async {
    final client = Supabase.instance.client;

    // Check if the user has an actual successful study_squad transaction in database
    try {
      final txnRes = await client
          .from('payment_transactions')
          .select('id, user_id, own_name, metadata, squad_members, created_at')
          .eq('user_id', ownerId)
          .eq('plan_type', 'study_squad')
          .eq('status', 'success')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (txnRes != null) {
        final existingSquad = _squadFromTxn(txnRes);

        // If transaction has no invite_code yet in metadata, update it
        final meta = Map<String, dynamic>.from(
          (txnRes['metadata'] as Map<dynamic, dynamic>? ?? {}).cast<String, dynamic>(),
        );

        if (meta['invite_code'] == null || meta['invite_code'].toString().isEmpty) {
          final newCode = generateCode();
          meta['invite_code'] = newCode;
          meta['started_at'] = meta['started_at'] ?? DateTime.now().toIso8601String();
          meta['expires_at'] = meta['expires_at'] ?? DateTime.now().add(duration).toIso8601String();
          meta['billing_cycle'] = billingCycle;

          await client.from('payment_transactions').update({
            'metadata': meta,
            'squad_members': existingSquad.members.map((m) => m.toJson()).toList(),
          }).eq('id', txnRes['id']);

          final updated = existingSquad.copyWith(inviteCode: newCode);
          await _cacheSquadLocally(updated);
          return updated;
        }

        await _cacheSquadLocally(existingSquad);
        return existingSquad;
      }
    } catch (e) {
      logE('Error checking squad payment transaction: $e');
    }

    // No payment transaction found! Do NOT create a fake squad.
    logW('User $ownerId does not have a verified paid Squad transaction.');
    return null;
  }

  // ──────────────────────────────────────────────────────────────
  // JOIN SQUAD
  // ──────────────────────────────────────────────────────────────

  /// Adds a member to an existing squad using the 6-digit Invite Code.
  Future<({bool success, String message, Squad? squad})> joinSquadWithCode({
    required String inviteCode,
    required String userId,
    required String name,
    required String username,
    String? avatarUrl,
  }) async {
    final cleanCode = inviteCode.trim().toUpperCase().replaceAll(' ', '').replaceAll('-', '');
    if (cleanCode.length < 6) {
      return (success: false, message: 'Please enter a valid 6-character Squad Code', squad: null);
    }

    try {
      final client = Supabase.instance.client;

      // 1. Try atomic database RPC function first
      try {
        final rpcRes = await client.rpc('fn_join_squad_by_code', params: {
          'p_invite_code': cleanCode,
        });

        if (rpcRes is Map) {
          final isSuccess = rpcRes['success'] == true;
          final msg = rpcRes['message']?.toString() ?? '';
          if (isSuccess) {
            final reloaded = await getSquadForUser(userId);
            return (success: true, message: msg, squad: reloaded);
          } else {
            return (success: false, message: msg, squad: null);
          }
        }
      } catch (rpcErr) {
        logD('RPC fn_join_squad_by_code unavailable or error, falling back to direct table update: $rpcErr');
      }

      // 2. Direct database query fallback
      final rows = await client
          .from('payment_transactions')
          .select('id, user_id, own_name, metadata, squad_members, created_at')
          .eq('plan_type', 'study_squad')
          .eq('status', 'success')
          .filter('metadata->>invite_code', 'eq', cleanCode)
          .limit(1);

      if (rows.isEmpty) {
        return (
          success: false,
          message: 'Invalid Squad Code. Please verify with the squad host.',
          squad: null,
        );
      }

      final res = rows.first;
      final targetSquad = _squadFromTxn(res);
      final txnId = res['id']?.toString();

      if (targetSquad.isExpired) {
        return (
          success: false,
          message: 'This Squad subscription has expired.',
          squad: null,
        );
      }

      // Already member?
      if (targetSquad.members.any((m) => m.userId == userId)) {
        return (
          success: true,
          message: 'You are already a member of this Squad!',
          squad: targetSquad,
        );
      }

      // Already in any active squad?
      final anySquad = await isUserInAnySquad(userId);
      if (anySquad.isInSquad) {
        return (
          success: false,
          message: 'You are already part of an active Squad.',
          squad: null,
        );
      }

      // Squad full?
      if (targetSquad.members.length >= Squad.maxSlots) {
        return (
          success: false,
          message: 'This Squad is full (All 4 slots occupied).',
          squad: null,
        );
      }

      // Append new member
      final newMember = SquadMember(
        userId: userId,
        name: name,
        username: username,
        avatarUrl: avatarUrl,
        isOwner: false,
        joinedAt: DateTime.now(),
        slotIndex: targetSquad.members.length,
      );

      final updatedSquad = targetSquad.copyWith(
        members: [...targetSquad.members, newMember],
      );

      // Provision Ultimate entitlement to member
      await _provisionMemberUltimateAccess(userId: userId, expiresAt: updatedSquad.expiresAt);

      // Cache locally
      await _cacheSquadLocally(updatedSquad);

      // Update payment_transactions row
      if (txnId != null) {
        await client.from('payment_transactions').update({
          'squad_members': updatedSquad.members.map((m) => m.toJson()).toList(),
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', txnId);
      }

      return (
        success: true,
        message: 'Successfully joined ${updatedSquad.ownerName}\'s Squad! Ultimate Elite unlocked.',
        squad: updatedSquad,
      );
    } catch (e) {
      logE('Error joining squad with code: $e');
      return (success: false, message: 'Failed to join squad: $e', squad: null);
    }
  }

  // ──────────────────────────────────────────────────────────────
  // REMOVE MEMBER
  // ──────────────────────────────────────────────────────────────

  Future<bool> removeMember({
    required Squad squad,
    required String memberUserId,
    required String hostUserId,
  }) async {
    if (squad.ownerId != hostUserId) {
      logW('Only the squad owner can remove members');
      return false;
    }
    if (memberUserId == squad.ownerId) {
      logW('Cannot remove the squad owner');
      return false;
    }

    try {
      final client = Supabase.instance.client;

      // 1. Try RPC fn_remove_squad_member
      try {
        final rpcRes = await client.rpc('fn_remove_squad_member', params: {
          'p_txn_id': squad.id,
          'p_member_user_id': memberUserId,
        });
        if (rpcRes is Map && rpcRes['success'] == true) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove('$_prefsKeyPrefix$memberUserId');
          return true;
        }
      } catch (rpcErr) {
        logD('RPC fn_remove_squad_member note: $rpcErr');
      }

      // 2. Direct fallback
      final updatedMembers = squad.members.where((m) => m.userId != memberUserId).toList();
      final reindexed = <SquadMember>[];
      for (int i = 0; i < updatedMembers.length; i++) {
        final m = updatedMembers[i];
        reindexed.add(SquadMember(
          userId: m.userId,
          name: m.name,
          username: m.username,
          avatarUrl: m.avatarUrl,
          isOwner: m.isOwner,
          joinedAt: m.joinedAt,
          slotIndex: i,
        ));
      }

      final updatedSquad = squad.copyWith(members: reindexed);
      await _cacheSquadLocally(updatedSquad);

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_prefsKeyPrefix$memberUserId');

      // Update payment_transactions
      await client.from('payment_transactions').update({
        'squad_members': updatedSquad.members.map((m) => m.toJson()).toList(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', squad.id);

      // Revert removed member's subscription tier to free
      await client.from('user_profiles').update({
        'subscription_tier': 'free',
        'badge_type': null,
        'subscription_status': 'inactive',
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('user_id', memberUserId);

      return true;
    } catch (e) {
      logE('Error removing squad member: $e');
      return false;
    }
  }

  // ──────────────────────────────────────────────────────────────
  // REGENERATE CODE
  // ──────────────────────────────────────────────────────────────

  Future<String> regenerateCode({required Squad squad, required String hostUserId}) async {
    if (squad.ownerId != hostUserId) return squad.inviteCode;

    final newCode = generateCode();
    final updated = squad.copyWith(inviteCode: newCode);
    await _cacheSquadLocally(updated);

    try {
      final client = Supabase.instance.client;
      final txnRes = await client
          .from('payment_transactions')
          .select('id, metadata')
          .eq('user_id', hostUserId)
          .eq('plan_type', 'study_squad')
          .eq('status', 'success')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (txnRes != null) {
        final meta = Map<String, dynamic>.from(
          (txnRes['metadata'] as Map<dynamic, dynamic>? ?? {}).cast<String, dynamic>(),
        );
        meta['invite_code'] = newCode;
        await client.from('payment_transactions').update({
          'metadata': meta,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', txnRes['id']);
      }
    } catch (e) {
      logE('Error regenerating squad code: $e');
    }

    return newCode;
  }

  // ──────────────────────────────────────────────────────────────
  // CHECK ACTIVE MEMBERSHIP GLOBALLY
  // ──────────────────────────────────────────────────────────────

  Future<({bool isInSquad, String? squadName, bool isOwner})> isUserInAnySquad(
    String userId,
  ) async {
    if (userId.isEmpty) {
      return (isInSquad: false, squadName: null, isOwner: false);
    }

    final client = Supabase.instance.client;

    // 1. Try RPC fn_is_user_in_any_squad
    try {
      final rpcRes = await client.rpc('fn_is_user_in_any_squad', params: {
        'p_user_id': userId,
      });

      if (rpcRes is Map) {
        return (
          isInSquad: rpcRes['is_in_squad'] == true,
          squadName: rpcRes['squad_name']?.toString(),
          isOwner: rpcRes['is_owner'] == true,
        );
      }
    } catch (_) {}

    // 2. Direct fallback
    try {
      // Owner check
      final ownerRes = await client
          .from('payment_transactions')
          .select('id, own_name, metadata')
          .eq('user_id', userId)
          .eq('plan_type', 'study_squad')
          .eq('status', 'success')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (ownerRes != null) {
        final meta = ownerRes['metadata'] as Map<dynamic, dynamic>? ?? {};
        final createdAt = DateTime.tryParse(meta['started_at']?.toString() ?? ownerRes['created_at']?.toString() ?? '') ?? DateTime.now();
        final expiresStr = meta['expires_at']?.toString();
        final expires = expiresStr != null ? DateTime.tryParse(expiresStr) : createdAt.add(const Duration(days: 30));
        if (expires != null && DateTime.now().isBefore(expires)) {
          return (
            isInSquad: true,
            squadName: ownerRes['own_name']?.toString() ?? 'Squad',
            isOwner: true,
          );
        }
      }

      // Member check
      final memberRes = await client
          .from('payment_transactions')
          .select('id, own_name, metadata, created_at')
          .eq('plan_type', 'study_squad')
          .eq('status', 'success')
          .filter('squad_members', 'cs', '[{"user_id":"$userId"}]')
          .limit(1);

      if (memberRes.isNotEmpty) {
        final row = memberRes.first;
        final meta = row['metadata'] as Map<dynamic, dynamic>? ?? {};
        final createdAt = DateTime.tryParse(meta['started_at']?.toString() ?? row['created_at']?.toString() ?? '') ?? DateTime.now();
        final expiresStr = meta['expires_at']?.toString();
        final expires = expiresStr != null ? DateTime.tryParse(expiresStr) : createdAt.add(const Duration(days: 30));
        if (expires != null && DateTime.now().isBefore(expires)) {
          return (
            isInSquad: true,
            squadName: row['own_name']?.toString() ?? 'Squad',
            isOwner: false,
          );
        }
      }
    } catch (e) {
      logD('isUserInAnySquad check note: $e');
    }

    return (isInSquad: false, squadName: null, isOwner: false);
  }

  // ──────────────────────────────────────────────────────────────
  // SEARCH USERS GLOBALLY
  // ──────────────────────────────────────────────────────────────

  /// Live search user profiles by username, display_name, or email globally across the cloud
  Future<List<Map<String, dynamic>>> searchUsers(String query) async {
    final clean = query.trim();
    if (clean.length < 2) return [];

    final client = Supabase.instance.client;
    final currentUserId = client.auth.currentUser?.id;
    final List<Map<String, dynamic>> results = [];
    final Set<String> seenUserIds = {};

    void addCandidate(Map<String, dynamic> raw) {
      final id = raw['id']?.toString() ?? '';
      final uid = raw['user_id']?.toString() ?? id;
      final key = uid.isNotEmpty ? uid : id;
      if (key.isEmpty) return;

      if (currentUserId != null && currentUserId.isNotEmpty) {
        if (id == currentUserId || uid == currentUserId) return;
      }

      if (!seenUserIds.contains(key)) {
        seenUserIds.add(key);
        results.add({
          'id': id,
          'user_id': uid,
          'display_name': raw['display_name'] ?? raw['username'] ?? 'User',
          'username': raw['username'] ?? 'user',
          'profile_url': raw['profile_url'] ?? raw['avatar_url'],
          'email': raw['email'],
        });
      }
    }

    // 1. Supabase remote search
    try {
      final res = await client
          .from('user_profiles')
          .select('id, user_id, display_name, username, profile_url, email')
          .or('username.ilike.%$clean%,display_name.ilike.%$clean%,email.ilike.%$clean%')
          .limit(40);

      for (final row in res) {
        addCandidate(row);
      }
    } catch (e) {
      logD('Supabase user search note: $e');
    }

    // 2. PowerSync local fallback
    try {
      final lower = clean.toLowerCase();
      final localRows = await PowerSyncService().executeQuery(
        '''
        SELECT id, user_id, display_name, username, profile_url, email
        FROM user_profiles
        WHERE LOWER(username) LIKE ? OR LOWER(display_name) LIKE ? OR LOWER(email) LIKE ?
        LIMIT 40
        ''',
        parameters: ['%$lower%', '%$lower%', '%$lower%'],
      );

      for (final row in localRows) {
        addCandidate(row);
      }
    } catch (e) {
      logD('PowerSync user search note: $e');
    }

    return results;
  }

  // ──────────────────────────────────────────────────────────────
  // PRIVATE HELPERS
  // ──────────────────────────────────────────────────────────────

  /// Build a [Squad] from a payment_transactions row.
  Squad _squadFromTxn(Map<String, dynamic> row) {
    final meta = (row['metadata'] as Map<dynamic, dynamic>? ?? {}).cast<String, dynamic>();
    final rawMembers = row['squad_members'] as List<dynamic>? ?? [];

    final members = rawMembers.map<SquadMember>((m) {
      final map = (m as Map<dynamic, dynamic>).cast<String, dynamic>();
      return SquadMember(
        userId: map['user_id']?.toString() ?? '',
        name: map['display_name']?.toString() ?? map['name']?.toString() ?? 'Member',
        username: map['username']?.toString() ?? 'user',
        avatarUrl: map['profile_url']?.toString() ?? map['avatar_url']?.toString(),
        isOwner: (map['role']?.toString() == 'owner') || (map['is_owner'] == true),
        joinedAt: DateTime.tryParse(map['joined_at']?.toString() ?? '') ?? DateTime.now(),
        slotIndex: map['slot_index'] as int? ?? 0,
      );
    }).toList();

    final ownerId = row['user_id']?.toString() ?? '';
    if (members.isEmpty || !members.any((m) => m.isOwner)) {
      members.insert(
        0,
        SquadMember(
          userId: ownerId,
          name: row['own_name']?.toString() ?? 'Squad Host',
          username: meta['owner_username']?.toString() ?? 'host',
          isOwner: true,
          joinedAt: DateTime.tryParse(row['created_at']?.toString() ?? '') ?? DateTime.now(),
          slotIndex: 0,
        ),
      );
    }

    final createdAt = DateTime.tryParse(meta['started_at']?.toString() ?? row['created_at']?.toString() ?? '') ?? DateTime.now();
    final expiresAt = DateTime.tryParse(meta['expires_at']?.toString() ?? '') ?? createdAt.add(const Duration(days: 30));

    return Squad(
      id: row['id']?.toString() ?? meta['squad_id']?.toString() ?? const Uuid().v4(),
      ownerId: ownerId,
      ownerName: row['own_name']?.toString() ?? 'Squad Host',
      inviteCode: meta['invite_code']?.toString() ?? generateCode(),
      billingCycle: row['billing_cycle']?.toString() ?? meta['billing_cycle']?.toString() ?? 'monthly',
      createdAt: createdAt,
      expiresAt: expiresAt,
      members: members,
    );
  }

  Future<void> _cacheSquadLocally(Squad squad) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final serialized = jsonEncode(squad.toJson());
      await prefs.setString('$_prefsKeyPrefix${squad.ownerId}', serialized);
      for (final m in squad.members) {
        await prefs.setString('$_prefsKeyPrefix${m.userId}', serialized);
      }
    } catch (_) {}
  }

  Future<void> _provisionMemberUltimateAccess({
    required String userId,
    required DateTime expiresAt,
  }) async {
    try {
      await Supabase.instance.client.from('user_profiles').update({
        'subscription_tier': 'ultimate',
        'subscription_status': 'active',
        'subscription_expires_at': expiresAt.toIso8601String(),
        'badge_type': 'gold_crown',
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('user_id', userId);
    } catch (e) {
      logD('Supabase entitlement update for squad member note: $e');
    }
  }
}
