// ============================================================
// FILE: lib/user_profile/profile_models.dart
// Consolidated: UserProfile + ProfileUpdateDto + Constants
// Handles both PowerSync (SQLite) and Supabase (PostgreSQL) formats
// ============================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:time_chart/widgets/logger.dart';

// ============================================================
// PROFILE CONSTANTS
// ============================================================

/// Constants used throughout the profile system
class ProfileConstants {
  ProfileConstants._();

  // Subscription tiers
  static const List<String> subscriptionTiers = [
    'free',
    'pro',
    'ultimate',
    'creator_vip',
    'elite',
    'vip',
  ];

  // Field length limits
  static const int maxUsernameLength = 30;
  static const int maxDisplayNameLength = 50;
  static const int maxAddressLength = 200;
  static const int maxOrgNameLength = 100;
  static const int maxOrgLocationLength = 100;
  static const int maxOrgRoleLength = 50;
  static const int minUsernameLength = 3;

  // Validation patterns
  static final RegExp usernamePattern = RegExp(r'^[a-zA-Z0-9_]+$');
}

// ============================================================
// PROFILE STATUS ENUM
// ============================================================

enum ProfileStatus { initial, loading, loaded, updating, error }

// ============================================================
// PROFILE AFFILIATION TYPE ENUM
// ============================================================

enum ProfileAffiliationType {
  organization('organization', 'Company / School', Icons.business_rounded),
  freelance('freelance', 'Freelancer / Contractor', Icons.work_outline_rounded),
  creator('creator', 'Solo Creator / Founder', Icons.rocket_launch_rounded),
  student('student', 'Student / Learner', Icons.school_rounded),
  individual(
    'individual',
    'Independent / Personal',
    Icons.person_outline_rounded,
  );

  final String code;
  final String label;
  final IconData icon;

  const ProfileAffiliationType(this.code, this.label, this.icon);

  static ProfileAffiliationType fromCode(String? code) {
    if (code == null || code.trim().isEmpty) {
      return ProfileAffiliationType.individual;
    }
    return ProfileAffiliationType.values.firstWhere(
      (e) => e.code.toLowerCase() == code.toLowerCase().trim(),
      orElse: () => ProfileAffiliationType.individual,
    );
  }
}

// ============================================================
// SOCIAL STATS MODEL
// ============================================================

class SocialStats {
  final int followersCount;
  final int followingCount;
  final int postsCount;
  final int competitionsCount;

  const SocialStats({
    this.followersCount = 0,
    this.followingCount = 0,
    this.postsCount = 0,
    this.competitionsCount = 0,
  });

  factory SocialStats.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SocialStats();
    return SocialStats(
      followersCount: json['followers_count'] as int? ?? 0,
      followingCount: json['following_count'] as int? ?? 0,
      postsCount: json['posts_count'] as int? ?? 0,
      competitionsCount: json['competitions_count'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'followers_count': followersCount,
      'following_count': followingCount,
      'posts_count': postsCount,
      'competitions_count': competitionsCount,
    };
  }

  @override
  String toString() =>
      'SocialStats(followers: $followersCount, following: $followingCount, posts: $postsCount, competitions: $competitionsCount)';
}

// ============================================================
// USER PROFILE MODEL
// ============================================================

class UserProfile {
  final String id;
  final String userId;

  final String email;
  final String username;
  final String displayName;
  final String? profileUrl;
  final String? address;

  // Organization (from JSONB)
  final String?
  affiliationType; // 'organization', 'freelance', 'creator', 'student', 'individual'
  final String? organizationName;
  final String? organizationLocation;
  final String? organizationRole;

  // About
  final String? about;

  // Settings
  final bool isProfilePublic;
  final bool openToChat;
  final List<String>? promotedCommunityIds;
  final String subscriptionTier;
  final DateTime? subscriptionExpiresAt;
  final String? subscriptionStatus;
  final String? badgeType;
  final bool onboardingCompleted;

  // Social Stats (from JSONB)
  final SocialStats socialStats;

  // Analytics fields (computed from other tables in search)
  final int score;
  final int globalRank;

  // Timestamps
  final DateTime createdAt;
  final DateTime? lastLogin;
  final DateTime updatedAt;

  // Timezone
  final String? timezone;

  const UserProfile({
    required this.id,
    required this.userId,

    required this.email,
    required this.username,
    required this.displayName,
    this.profileUrl,
    this.address,
    this.affiliationType,
    this.organizationName,
    this.organizationLocation,
    this.organizationRole,
    this.about,
    this.isProfilePublic = true,
    this.openToChat = true,
    this.promotedCommunityIds,
    this.subscriptionTier = 'free',
    this.subscriptionExpiresAt,
    this.subscriptionStatus,
    this.badgeType,
    this.onboardingCompleted = false,
    this.socialStats = const SocialStats(),
    this.score = 0,
    this.globalRank = 0,
    required this.createdAt,
    this.lastLogin,
    required this.updatedAt,
    this.timezone,
  });

  // ============================================================
  // FACTORY: FROM JSON (Handles both PowerSync & Supabase formats)
  // ============================================================

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    // Parse JSONB fields (may come as String or Map)
    final org = _parseJsonbField(json['organization']);
    final stats = _parseJsonbField(json['social_stats']);

    // Get user_id (may be 'user_id' or 'id')
    final parsedUserId =
        json['user_id'] as String? ?? json['id'] as String? ?? '';

    final rawAffiliation = org['affiliation_type'] as String?;
    final orgName = org['name'] as String?;
    final orgLocation = org['location'] as String?;
    final orgRole = org['your_role'] as String?;

    final effectiveAffiliation =
        rawAffiliation ??
        ((orgName != null && orgName.trim().isNotEmpty)
            ? 'organization'
            : (orgRole != null && orgRole.trim().isNotEmpty
                  ? 'freelance'
                  : 'individual'));

    return UserProfile(
      id: json['id'] as String? ?? parsedUserId,
      userId: parsedUserId,

      email: json['email'] as String? ?? '',
      username: _parseUsername(
        json['username'],
        json['email'],
        userId: parsedUserId,
      ),
      displayName:
          json['display_name'] as String? ??
          json['full_name'] as String? ??
          _parseUsername(json['username'], json['email'], userId: parsedUserId),
      profileUrl: _parseProfileUrl(json['profile_url']),
      address: json['address'] as String?,

      // Organization
      affiliationType: effectiveAffiliation,
      organizationName: orgName,
      organizationLocation: orgLocation,
      organizationRole: orgRole,

      // About
      about: json['about'] as String?,

      // Settings
      isProfilePublic: _parseBool(json['is_profile_public'] ?? true),
      openToChat: _parseBool(json['open_to_chat'] ?? true),
      promotedCommunityIds: _parseStringList(json['promoted_community_ids']),
      subscriptionTier: json['subscription_tier'] as String? ?? 'free',
      subscriptionExpiresAt: _parseDateTime(json['subscription_expires_at']),
      subscriptionStatus: json['subscription_status'] as String?,
      badgeType: json['badge_type'] as String?,
      onboardingCompleted: _parseBool(json['onboarding_completed']),
      socialStats: SocialStats.fromJson(stats),
      score: _parseInt(json['score']),
      globalRank: _parseInt(json['global_rank']),

      // Timestamps
      createdAt: _parseDateTime(json['created_at']) ?? DateTime.now(),
      lastLogin: _parseDateTime(json['last_login']),
      updatedAt: _parseDateTime(json['updated_at']) ?? DateTime.now(),

      // Timezone
      timezone: json['timezone'] as String?,
    );
  }

  // ============================================================
  // TO JSON: For Supabase (Remote) - Native types
  // ============================================================

  Map<String, dynamic> toRemoteJson() {
    return {
      'id': id,
      'user_id': userId,

      'email': email,
      'username': username,
      'display_name': displayName,
      'profile_url': (profileUrl != null && !isLocalPath(profileUrl!))
          ? profileUrl
          : null,
      'address': address,
      'organization': {
        'affiliation_type': affiliationType,
        'name': organizationName,
        'location': organizationLocation,
        'your_role': organizationRole,
      },
      'about': about,
      'is_profile_public': isProfilePublic,
      'open_to_chat': openToChat,
      'promoted_community_ids': promotedCommunityIds,
      'subscription_tier': subscriptionTier,
      'subscription_expires_at': subscriptionExpiresAt?.toIso8601String(),
      'subscription_status': subscriptionStatus,
      'badge_type': badgeType,
      'onboarding_completed': onboardingCompleted,
      'social_stats': socialStats.toJson(),
      'score': score,
      'global_rank': globalRank,
      'created_at': createdAt.toIso8601String(),
      'last_login': lastLogin?.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'timezone': timezone,
    };
  }

  // ============================================================
  // TO JSON: For PowerSync (Local SQLite) - Encoded types
  // ============================================================

  Map<String, dynamic> toLocalJson() {
    return {
      'id': id,
      'user_id': userId,

      'email': email,
      'username': username,
      'display_name': displayName,
      'profile_url': (profileUrl != null && !isLocalPath(profileUrl!))
          ? profileUrl
          : null,
      'address': address,
      // JSONB as encoded strings for SQLite
      'organization': jsonEncode({
        'affiliation_type': affiliationType,
        'name': organizationName,
        'location': organizationLocation,
        'your_role': organizationRole,
      }),
      'about': about,
      // Booleans as integers for SQLite
      'is_profile_public': isProfilePublic ? 1 : 0,
      'open_to_chat': openToChat ? 1 : 0,
      'promoted_community_ids': jsonEncode(promotedCommunityIds ?? []),
      'onboarding_completed': onboardingCompleted ? 1 : 0,
      'subscription_tier': subscriptionTier,
      'subscription_expires_at': subscriptionExpiresAt?.toIso8601String(),
      'subscription_status': subscriptionStatus,
      'badge_type': badgeType,
      'social_stats': jsonEncode(socialStats.toJson()),
      'score': score,
      'global_rank': globalRank,
      'created_at': createdAt.toIso8601String(),
      'last_login': lastLogin?.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'timezone': timezone,
    };
  }

  Map<String, dynamic> toShareSnapshot() => {
    'id': id,
    'user_id': userId,
    'display_name': displayName,
    'username': username,
    'about': about,
    'avatar_url': profileUrl,
    'social_stats': socialStats.toJson(),
  };

  // ============================================================
  // COPY WITH
  // ============================================================

  UserProfile copyWith({
    String? id,
    String? userId,
    String? email,
    String? username,
    String? displayName,
    String? profileUrl,
    bool clearProfileUrl = false,
    String? address,
    String? affiliationType,
    String? organizationName,
    String? organizationLocation,
    String? organizationRole,
    String? about,
    bool? isProfilePublic,
    bool? openToChat,
    List<String>? promotedCommunityIds,
    String? subscriptionTier,
    bool? onboardingCompleted,
    SocialStats? socialStats,
    int? score,
    int? globalRank,
    DateTime? createdAt,
    DateTime? lastLogin,
    DateTime? updatedAt,
    String? timezone,
  }) {
    // 🛡️ SANITIZE profileUrl during copyWith to prevent local path leaks in state
    final sanitizedUrl = clearProfileUrl
        ? null
        : ((profileUrl != null && UserProfile.isLocalPath(profileUrl))
              ? null
              : (profileUrl ?? this.profileUrl));

    return UserProfile(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      email: email ?? this.email,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      profileUrl: sanitizedUrl,
      address: address ?? this.address,
      affiliationType: affiliationType ?? this.affiliationType,
      organizationName: organizationName ?? this.organizationName,
      organizationLocation: organizationLocation ?? this.organizationLocation,
      organizationRole: organizationRole ?? this.organizationRole,
      about: about ?? this.about,
      isProfilePublic: isProfilePublic ?? this.isProfilePublic,
      openToChat: openToChat ?? this.openToChat,
      promotedCommunityIds: promotedCommunityIds ?? this.promotedCommunityIds,
      subscriptionTier: subscriptionTier ?? this.subscriptionTier,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      socialStats: socialStats ?? this.socialStats,
      score: score ?? this.score,
      globalRank: globalRank ?? this.globalRank,
      createdAt: createdAt ?? this.createdAt,
      lastLogin: lastLogin ?? this.lastLogin,
      updatedAt: updatedAt ?? DateTime.now(),
      timezone: timezone ?? this.timezone,
    );
  }

  // ============================================================
  // COMPUTED PROPERTIES
  // ============================================================

  /// Profile completion percentage (0.0 - 1.0)
  double get completionPercentage {
    int completed = 0;
    const int total = 7;

    if (username.isNotEmpty && username.length >= 3) completed++;
    if (profileUrl != null && profileUrl!.isNotEmpty) completed++;
    if (address != null && address!.isNotEmpty) completed++;

    // Adaptive organization / role scoring
    final aff =
        affiliationType ?? (hasOrganization ? 'organization' : 'individual');
    if (aff == 'organization') {
      if (organizationName != null && organizationName!.isNotEmpty) completed++;
      if (organizationRole != null && organizationRole!.isNotEmpty) completed++;
    } else if (aff == 'freelance' || aff == 'creator' || aff == 'student') {
      // Freelancers / Creators / Students prioritize their professional role/headline
      if (organizationRole != null && organizationRole!.isNotEmpty) {
        completed += 2; // Role fulfills professional requirement
      } else if (organizationName != null && organizationName!.isNotEmpty) {
        completed++;
      }
    } else {
      // 'individual': User is explicitly an independent individual.
      // They are not penalized for not having corporate affiliation.
      completed += 2;
    }

    if (about != null && about!.isNotEmpty) completed++;
    if (onboardingCompleted) completed++;

    return (completed / total).clamp(0.0, 1.0);
  }

  /// Check if profile has minimum required data
  bool get isValid {
    return userId.isNotEmpty &&
        email.isNotEmpty &&
        username.isNotEmpty &&
        username.length >= ProfileConstants.minUsernameLength;
  }

  /// Identifies the first missing required field
  String? getFirstMissingField() {
    if (username.isEmpty ||
        username.length < ProfileConstants.minUsernameLength) {
      return 'Username';
    }
    if (displayName.isEmpty) return 'Display Name';
    // profileUrl is optional in code, but user might want it
    if (!onboardingCompleted) return 'Onboarding';
    return null;
  }

  /// Returns the corresponding onboarding step index (0-based) for the first missing field
  int getOnboardingStepIndex({bool isCreateMode = true}) {
    if (!onboardingCompleted && isCreateMode) {
      return 0; // Always start at the very beginning (Welcome screen) for new users
    }
    if (username.isEmpty || displayName.isEmpty) {
      return isCreateMode ? 1 : 0; // Step 1 in Create, Step 0 in Edit
    }
    return 0;
  }

  /// Check if organization is set
  bool get hasOrganization =>
      organizationName != null && organizationName!.isNotEmpty;

  /// Affiliation Helpers
  bool get isIndividual =>
      (affiliationType ?? (hasOrganization ? 'organization' : 'individual')) ==
      'individual';
  bool get isFreelancer => affiliationType == 'freelance';
  bool get isCreator => affiliationType == 'creator';
  bool get isStudent => affiliationType == 'student';
  bool get isCompanyOrg =>
      (affiliationType ?? (hasOrganization ? 'organization' : 'individual')) ==
      'organization';

  /// Display headline or title for cards and headers
  String get displayHeadline {
    final hasR =
        organizationRole != null && organizationRole!.trim().isNotEmpty;
    final hasO =
        organizationName != null && organizationName!.trim().isNotEmpty;
    if (hasR && hasO && isCompanyOrg) {
      return '${organizationRole!.trim()} at ${organizationName!.trim()}';
    }
    if (hasR) return organizationRole!.trim();
    if (hasO) return organizationName!.trim();
    switch (affiliationType) {
      case 'freelance':
        return 'Independent Freelancer';
      case 'creator':
        return 'Solo Creator';
      case 'student':
        return 'Student / Learner';
      case 'individual':
      default:
        return 'Independent Member';
    }
  }

  /// Check if about is set
  bool get hasAbout => about != null && about!.isNotEmpty;

  /// Initials for avatar fallback
  String get initials {
    final name = displayName;
    if (name.isEmpty) return '?';
    final parts = name.split(RegExp(r'[_\s]'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }

  // ============================================================
  // PARSING HELPERS (Static)
  // ============================================================

  static Map<String, dynamic> _parseJsonbField(dynamic field) {
    if (field == null) return {};

    // Already a Map
    if (field is Map) {
      try {
        return Map<String, dynamic>.from(field);
      } catch (_) {
        return {};
      }
    }

    // JSON String
    if (field is String) {
      if (field.isEmpty || field == '{}' || field == 'null') return {};
      try {
        final decoded = jsonDecode(field);
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        // Try to handle malformed JSON gracefully
        return {};
      }
    }

    return {};
  }

  static List<String>? _parseStringList(dynamic value) {
    if (value == null) return null;

    // If it's already a List
    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }

    // If it's a JSON string (PowerSync JSONB)
    if (value is String) {
      if (value.isEmpty || value == '[]' || value == 'null') return [];

      // Check if it looks like a PostgreSQL array format: {uuid, uuid}
      if (value.startsWith('{') && value.endsWith('}')) {
        // Remove braces
        final inner = value.substring(1, value.length - 1);
        if (inner.isEmpty) return [];
        // Split by comma
        return inner.split(',').map((e) => e.trim()).toList();
      }

      try {
        final decoded = jsonDecode(value);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {
        return null;
      }
    }

    return null;
  }

  static bool _parseBool(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is int) return value == 1;
    if (value is String) {
      return value.toLowerCase() == 'true' || value == '1';
    }
    return false;
  }

  static int _parseInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String && value.isNotEmpty) {
      try {
        return DateTime.parse(value);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static List<String> parseStringList(dynamic value) {
    if (value == null) return [];
    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }
    if (value is Map) {
      if (value.containsKey('items')) {
        final items = value['items'];
        if (items is List) {
          return items.map((e) => e.toString()).toList();
        }
      }
    }
    if (value is String) {
      if (value.isEmpty || value == '[]') return [];
      try {
        final decoded = jsonDecode(value);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList();
        }
        if (decoded is Map && decoded.containsKey('items')) {
          final items = decoded['items'];
          if (items is List) {
            return items.map((e) => e.toString()).toList();
          }
        }
      } catch (_) {
        return [];
      }
    }
    return [];
  }

  static String _parseUsername(
    dynamic username,
    dynamic email, {
    String? userId,
  }) {
    if (username is String && username.isNotEmpty) {
      return username;
    }
    if (email is String && email.isNotEmpty) {
      return email.split('@').first;
    }
    if (userId != null && userId.isNotEmpty) {
      // Use short ID suffix for consistent "shadow" names (e.g. user_6c35)
      final suffix = userId.length >= 4 ? userId.substring(0, 4) : userId;
      return 'user_$suffix';
    }
    return 'user';
  }

  static String? _parseProfileUrl(dynamic url) {
    if (url == null) return null;
    if (url is String && url.isNotEmpty && url != 'null') {
      // 🛡️ SANITIZATION: If it is an absolute local path, it's a leak from another session.
      // We should NOT use it as the source of truth storage path.
      if (isLocalPath(url)) {
        return null;
      }
      return url;
    }
    return null;
  }

  /// Helper to detect absolute local file paths (non-portable)
  static bool isLocalPath(String path) {
    return path.startsWith('/') ||
        path.startsWith('file://') ||
        path.contains(':\\') ||
        path.contains('media_cache');
  }

  // ============================================================
  // EMPTY PROFILE FACTORY
  // ============================================================

  factory UserProfile.empty(String userId, String email) {
    final now = DateTime.now();
    return UserProfile(
      id: userId,
      userId: userId,
      email: email,
      username: email.split('@').first,
      displayName: email.split('@').first,
      affiliationType: 'individual',
      createdAt: now,
      updatedAt: now,
      socialStats: const SocialStats(),
      timezone: null,
    );
  }

  @override
  String toString() {
    return 'UserProfile(id: $id, username: $username, email: $email, '
        'completion: ${(completionPercentage * 100).toInt()}%)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UserProfile &&
        other.id == id &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => id.hashCode ^ updatedAt.hashCode;
}

// ============================================================
// PROFILE UPDATE DTO
// ============================================================

class ProfileUpdateDto {
  final String? username;
  final String? displayName;
  final String? profileUrl;
  final String? address;

  // Organization
  final String? affiliationType;
  final String? orgName;
  final String? orgLocation;
  final String? orgRole;

  // About
  final String? about;

  // Settings
  final bool? isProfilePublic;
  final bool? openToChat;
  final List<String>? promotedCommunityIds;
  final String? subscriptionTier;
  final String? subscriptionExpiresAt;
  final String? subscriptionStatus;
  final String? badgeType;
  final bool? onboardingCompleted;
  final String? timezone;

  const ProfileUpdateDto({
    this.username,
    this.displayName,
    this.profileUrl,
    this.address,

    this.affiliationType,
    this.orgName,
    this.orgLocation,
    this.orgRole,
    this.about,
    this.isProfilePublic,
    this.openToChat,
    this.promotedCommunityIds,
    this.subscriptionTier,
    this.subscriptionExpiresAt,
    this.subscriptionStatus,
    this.badgeType,
    this.onboardingCompleted,
    this.timezone,
  });

  // ============================================================
  // FACTORY CONSTRUCTORS
  // ============================================================

  /// Quick update for profile picture only
  factory ProfileUpdateDto.avatar(String url) {
    return ProfileUpdateDto(profileUrl: url);
  }

  /// Complete onboarding update
  factory ProfileUpdateDto.completeOnboarding() {
    return const ProfileUpdateDto(onboardingCompleted: true);
  }

  /// From existing profile (for editing)
  factory ProfileUpdateDto.fromProfile(UserProfile profile) {
    return ProfileUpdateDto(
      username: profile.username,
      displayName: profile.displayName,
      profileUrl: profile.profileUrl,
      address: profile.address,
      affiliationType: profile.affiliationType,
      orgName: profile.organizationName,
      orgLocation: profile.organizationLocation,
      orgRole: profile.organizationRole,
      about: profile.about,
      isProfilePublic: profile.isProfilePublic,
      openToChat: profile.openToChat,
      promotedCommunityIds: profile.promotedCommunityIds,
      subscriptionTier: profile.subscriptionTier,
      subscriptionExpiresAt: profile.subscriptionExpiresAt?.toIso8601String(),
      subscriptionStatus: profile.subscriptionStatus,
      badgeType: profile.badgeType,
      onboardingCompleted: profile.onboardingCompleted,
      timezone: profile.timezone,
    );
  }

  // ============================================================
  // TO JSON: For Supabase (Remote)
  // ============================================================

  Map<String, dynamic> toRemoteJson({UserProfile? existingProfile}) {
    final json = <String, dynamic>{
      'updated_at': DateTime.now().toIso8601String(),
    };

    // Simple fields
    if (username != null) json['username'] = username;
    if (displayName != null) json['display_name'] = displayName;

    // 🛡️ SANITIZATION: Never persist an absolute local path to the database.
    if (profileUrl != null && !UserProfile.isLocalPath(profileUrl!)) {
      json['profile_url'] = profileUrl;
    } else if (profileUrl != null && UserProfile.isLocalPath(profileUrl!)) {
      // If it's a local path, don't include it in update (don't overwrite with bad data)
      logW(
        'ProfileUpdateDto: Skipping local path in toRemoteJson: $profileUrl',
      );
    }

    if (address != null) json['address'] = address;

    // Note: Subscription fields (tier, status, expires_at, badge_type) are strictly
    // governed by the server-side billing system (service_role) and are not updated via direct PostgREST client.
    if (isProfilePublic != null) json['is_profile_public'] = isProfilePublic;
    if (openToChat != null) json['open_to_chat'] = openToChat;
    if (about != null) json['about'] = about;
    if (promotedCommunityIds != null) {
      json['promoted_community_ids'] = promotedCommunityIds;
    }
    if (onboardingCompleted != null) {
      json['onboarding_completed'] = onboardingCompleted;
    }
    if (timezone != null) json['timezone'] = timezone;

    // Organization JSONB (merge with existing)
    if (orgName != null ||
        orgLocation != null ||
        orgRole != null ||
        affiliationType != null) {
      json['organization'] = {
        'affiliation_type': affiliationType ?? existingProfile?.affiliationType,
        'name': orgName ?? existingProfile?.organizationName,
        'location': orgLocation ?? existingProfile?.organizationLocation,
        'your_role': orgRole ?? existingProfile?.organizationRole,
      };
    }

    return json;
  }

  // ============================================================
  // TO JSON: For PowerSync (Local SQLite)
  // ============================================================

  Map<String, dynamic> toLocalJson({UserProfile? existingProfile}) {
    final json = <String, dynamic>{
      'updated_at': DateTime.now().toIso8601String(),
    };

    // Simple fields
    if (username != null) json['username'] = username;
    if (displayName != null) json['display_name'] = displayName;

    // 🛡️ SANITIZATION: Never persist an absolute local path to the database.
    if (profileUrl != null && !UserProfile.isLocalPath(profileUrl!)) {
      json['profile_url'] = profileUrl;
    } else if (profileUrl != null && UserProfile.isLocalPath(profileUrl!)) {
      // If it's a local path, don't include it in update (don't overwrite with bad data)
      logW('ProfileUpdateDto: Skipping local path in toLocalJson: $profileUrl');
    }

    if (address != null) json['address'] = address;
    if (timezone != null) json['timezone'] = timezone;
    if (about != null) json['about'] = about;

    if (subscriptionTier != null) json['subscription_tier'] = subscriptionTier;
    if (subscriptionExpiresAt != null) {
      json['subscription_expires_at'] = subscriptionExpiresAt;
    }
    if (subscriptionStatus != null) {
      json['subscription_status'] = subscriptionStatus;
    }
    if (badgeType != null) json['badge_type'] = badgeType;

    // Booleans as integers for SQLite
    if (isProfilePublic != null) {
      json['is_profile_public'] = isProfilePublic! ? 1 : 0;
    }
    if (openToChat != null) {
      json['open_to_chat'] = openToChat! ? 1 : 0;
    }
    if (promotedCommunityIds != null) {
      json['promoted_community_ids'] = jsonEncode(promotedCommunityIds);
    }
    if (onboardingCompleted != null) {
      json['onboarding_completed'] = onboardingCompleted! ? 1 : 0;
    }

    // Organization JSONB as encoded string
    if (orgName != null ||
        orgLocation != null ||
        orgRole != null ||
        affiliationType != null) {
      json['organization'] = jsonEncode({
        'affiliation_type': affiliationType ?? existingProfile?.affiliationType,
        'name': orgName ?? existingProfile?.organizationName,
        'location': orgLocation ?? existingProfile?.organizationLocation,
        'your_role': orgRole ?? existingProfile?.organizationRole,
      });
    }

    return json;
  }

  /// Check if DTO has any changes
  bool get hasChanges {
    return username != null ||
        displayName != null ||
        profileUrl != null ||
        address != null ||
        affiliationType != null ||
        orgName != null ||
        orgLocation != null ||
        orgRole != null ||
        about != null ||
        isProfilePublic != null ||
        openToChat != null ||
        promotedCommunityIds != null ||
        subscriptionTier != null ||
        onboardingCompleted != null ||
        timezone != null;
  }

  @override
  String toString() {
    final fields = <String>[];
    if (username != null) fields.add('username');
    if (displayName != null) fields.add('displayName');
    if (profileUrl != null) fields.add('profileUrl');
    if (address != null) fields.add('address');
    if (orgName != null) fields.add('orgName');
    if (about != null) fields.add('about');
    if (promotedCommunityIds != null) fields.add('promotedCommunityIds');
    if (onboardingCompleted != null) fields.add('onboardingCompleted');
    return 'ProfileUpdateDto(${fields.join(', ')})';
  }
}

// ============================================================
// PROFILE EXCEPTION
// ============================================================

class ProfileException implements Exception {
  final String message;
  final String? code;
  final dynamic originalError;

  const ProfileException(this.message, {this.code, this.originalError});

  @override
  String toString() => 'ProfileException: $message (code: $code)';

  // Common exceptions
  factory ProfileException.notFound() =>
      const ProfileException('Profile not found', code: 'NOT_FOUND');

  factory ProfileException.notAuthenticated() =>
      const ProfileException('User not authenticated', code: 'NOT_AUTH');

  factory ProfileException.invalidData(String field) =>
      ProfileException('Invalid data: $field', code: 'INVALID_DATA');

  factory ProfileException.networkError([dynamic error]) => ProfileException(
    'Network error. Please check your connection.',
    code: 'NETWORK_ERROR',
    originalError: error,
  );

  factory ProfileException.uploadFailed([dynamic error]) => ProfileException(
    'Failed to upload file',
    code: 'UPLOAD_FAILED',
    originalError: error,
  );

  factory ProfileException.syncFailed([dynamic error]) => ProfileException(
    'Failed to sync profile',
    code: 'SYNC_FAILED',
    originalError: error,
  );
}
