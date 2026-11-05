class UserProfile {
  final String id;
  final String userId;
  final String email;
  final String fullName;
  final String mobileNumber;
  final String organization;
  final String role; // farmer, buyer, service_provider, agronomist
  final String gender;
  final DateTime? dateOfBirth;
  final String address;
  final String state;
  final String district;
  final String pincode;
  final String? profilePhotoUrl;
  final bool kccVerified;
  final bool onboardingCompleted;
  final List<String> promotedCommunityIds;

  UserProfile({
    required this.id,
    required this.userId,
    required this.email,
    required this.fullName,
    required this.mobileNumber,
    this.organization = '',
    required this.role,
    this.gender = 'other',
    this.dateOfBirth,
    this.address = '',
    this.state = '',
    this.district = '',
    this.pincode = '',
    this.profilePhotoUrl,
    this.kccVerified = false,
    this.onboardingCompleted = false,
    this.promotedCommunityIds = const [],
  });

  String get displayName => fullName;
  String get username => fullName.isNotEmpty ? fullName.toLowerCase().replaceAll(' ', '_') : 'user';
  String? get profileUrl => profilePhotoUrl;
  String? get organizationRole => role.isNotEmpty ? role : null;
  String? get organizationName => organization.isNotEmpty ? organization : null;
  String get subscriptionTier => 'free';
  String? get about => address.isNotEmpty ? address : null;
  ProfileSocialStats get socialStats => const ProfileSocialStats();

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      fullName: json['full_name']?.toString() ?? '',
      mobileNumber: json['mobile_number']?.toString() ?? '',
      organization: json['organization']?.toString() ?? '',
      role: json['role']?.toString() ?? 'farmer',
      gender: json['gender']?.toString() ?? 'other',
      dateOfBirth: json['date_of_birth'] != null
          ? DateTime.tryParse(json['date_of_birth'].toString())
          : null,
      address: json['address']?.toString() ?? '',
      state: json['state']?.toString() ?? '',
      district: json['district']?.toString() ?? '',
      pincode: json['pincode']?.toString() ?? '',
      profilePhotoUrl: json['profile_photo_url']?.toString(),
      kccVerified: json['kcc_verified'] == 1 || json['kcc_verified'] == true,
      onboardingCompleted: json['onboarding_completed'] == 1 ||
          json['onboarding_completed'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'email': email,
      'full_name': fullName,
      'mobile_number': mobileNumber,
      'organization': organization,
      'role': role,
      'gender': gender,
      'date_of_birth': dateOfBirth?.toIso8601String(),
      'address': address,
      'state': state,
      'district': district,
      'pincode': pincode,
      'profile_photo_url': profilePhotoUrl,
      'kcc_verified': kccVerified ? 1 : 0,
      'onboarding_completed': onboardingCompleted ? 1 : 0,
    };
  }

  Map<String, dynamic> toLocalJson() => toJson();

  UserProfile copyWith({
    String? fullName,
    String? mobileNumber,
    String? organization,
    String? role,
    String? gender,
    DateTime? dateOfBirth,
    String? address,
    String? state,
    String? district,
    String? pincode,
    String? profilePhotoUrl,
    bool? kccVerified,
    bool? onboardingCompleted,
    List<String>? promotedCommunityIds,
  }) {
    return UserProfile(
      id: id,
      userId: userId,
      email: email,
      fullName: fullName ?? this.fullName,
      mobileNumber: mobileNumber ?? this.mobileNumber,
      organization: organization ?? this.organization,
      role: role ?? this.role,
      gender: gender ?? this.gender,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      address: address ?? this.address,
      state: state ?? this.state,
      district: district ?? this.district,
      pincode: pincode ?? this.pincode,
      profilePhotoUrl: profilePhotoUrl ?? this.profilePhotoUrl,
      kccVerified: kccVerified ?? this.kccVerified,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      promotedCommunityIds: promotedCommunityIds ?? this.promotedCommunityIds,
    );
  }
}

class ProfileUpdateDto {
  final UserProfile profile;
  ProfileUpdateDto({required this.profile});
  factory ProfileUpdateDto.fromProfile(UserProfile profile) =>
      ProfileUpdateDto(profile: profile);
}

class ProfileSocialStats {
  final int followersCount;
  final int followingCount;
  final int postsCount;

  const ProfileSocialStats({
    this.followersCount = 0,
    this.followingCount = 0,
    this.postsCount = 0,
  });
}

