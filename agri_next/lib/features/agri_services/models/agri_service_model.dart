class AgriServiceModel {
  final String id;
  final String providerId;
  final String title;
  final String description;
  final String category;
  final String equipmentModel;
  final double priceRate;
  final String priceRange;
  final String priceUnit;
  final String availability;
  final String region;
  final String state;
  final String district;
  final String providerName;
  final String providerPhone;
  final String? providerImage;
  final List<String> serviceImages;
  final bool negotiable;
  final bool verified;
  final double rating;
  final int reviewsCount;
  final int bookingsCount;
  final List<String> specialTags;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AgriServiceModel({
    required this.id,
    required this.providerId,
    required this.title,
    this.description = '',
    this.category = 'Machinery',
    this.equipmentModel = '',
    this.priceRate = 0.0,
    required this.priceRange,
    this.priceUnit = 'Per Acre',
    this.availability = 'Immediate',
    this.region = '',
    this.state = '',
    this.district = '',
    this.providerName = 'Certified Operator',
    this.providerPhone = '',
    this.providerImage,
    this.serviceImages = const [],
    this.negotiable = true,
    this.verified = false,
    this.rating = 4.8,
    this.reviewsCount = 0,
    this.bookingsCount = 0,
    this.specialTags = const [],
    this.status = 'active',
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isActive => status.toLowerCase() == 'active';
  bool get isBusy => status.toLowerCase() == 'busy';
  bool get isMaintenance => status.toLowerCase() == 'maintenance';

  String get formattedPrice {
    if (priceRange.isNotEmpty) {
      if (priceRange.contains('Per') || priceRange.contains('/')) {
        return priceRange;
      }
      return '$priceRange / $priceUnit';
    }
    if (priceRate > 0) {
      final rateStr = priceRate.toStringAsFixed(
          priceRate.truncateToDouble() == priceRate ? 0 : 2);
      return '₹$rateStr / $priceUnit';
    }
    return 'Contact for Rates';
  }

  String get displayLocation {
    if (district.isNotEmpty && state.isNotEmpty) {
      return '$district, $state';
    }
    if (district.isNotEmpty) return district;
    if (state.isNotEmpty) return state;
    if (region.isNotEmpty) return region;
    return 'Local Region / Available Nearby';
  }

  String get availabilityBadgeText {
    switch (availability.toLowerCase()) {
      case 'immediate':
        return 'Available Today';
      case 'within 24 hours':
        return '24h Notice';
      default:
        return availability;
    }
  }

  String get timeAgo {
    final now = DateTime.now();
    final difference = now.difference(createdAt);
    if (difference.inDays > 30) {
      return '${(difference.inDays / 30).floor()} mo ago';
    } else if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    }
    return 'Just now';
  }

  factory AgriServiceModel.fromJson(Map<String, dynamic> json) {
    return AgriServiceModel(
      id: json['id']?.toString() ?? '',
      providerId: json['provider_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? 'Machinery',
      equipmentModel: json['equipment_model']?.toString() ?? '',
      priceRate:
          double.tryParse(json['price_rate']?.toString() ?? '0.0') ?? 0.0,
      priceRange: json['price_range']?.toString() ?? '',
      priceUnit: json['price_unit']?.toString() ?? 'Per Acre',
      availability: json['availability']?.toString() ?? 'Immediate',
      region: json['region']?.toString() ?? '',
      state: json['state']?.toString() ?? '',
      district: json['district']?.toString() ?? '',
      providerName: json['provider_name']?.toString() ?? 'Certified Operator',
      providerPhone: json['provider_phone']?.toString() ?? '',
      providerImage: json['provider_image']?.toString(),
      serviceImages: (json['service_images'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      negotiable: json['negotiable'] ?? true,
      verified: json['verified'] == true || json['verified_'] == true,
      rating: double.tryParse(json['rating']?.toString() ?? '4.8') ?? 4.8,
      reviewsCount:
          int.tryParse(json['reviews_count']?.toString() ?? '0') ?? 0,
      bookingsCount:
          int.tryParse(json['bookings_count']?.toString() ?? '0') ?? 0,
      specialTags: (json['special_tags'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      status: json['status']?.toString() ?? 'active',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'provider_id': providerId,
      'title': title,
      'description': description,
      'category': category,
      'equipment_model': equipmentModel,
      'price_rate': priceRate,
      'price_range': priceRange,
      'price_unit': priceUnit,
      'availability': availability,
      'region': region,
      'state': state,
      'district': district,
      'provider_name': providerName,
      'provider_phone': providerPhone,
      if (providerImage != null) 'provider_image': providerImage,
      'service_images': serviceImages,
      'negotiable': negotiable,
      'verified': verified,
      'rating': rating,
      'reviews_count': reviewsCount,
      'bookings_count': bookingsCount,
      'special_tags': specialTags,
      'status': status,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  AgriServiceModel copyWith({
    String? id,
    String? providerId,
    String? title,
    String? description,
    String? category,
    String? equipmentModel,
    double? priceRate,
    String? priceRange,
    String? priceUnit,
    String? availability,
    String? region,
    String? state,
    String? district,
    String? providerName,
    String? providerPhone,
    String? providerImage,
    List<String>? serviceImages,
    bool? negotiable,
    bool? verified,
    double? rating,
    int? reviewsCount,
    int? bookingsCount,
    List<String>? specialTags,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return AgriServiceModel(
      id: id ?? this.id,
      providerId: providerId ?? this.providerId,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      equipmentModel: equipmentModel ?? this.equipmentModel,
      priceRate: priceRate ?? this.priceRate,
      priceRange: priceRange ?? this.priceRange,
      priceUnit: priceUnit ?? this.priceUnit,
      availability: availability ?? this.availability,
      region: region ?? this.region,
      state: state ?? this.state,
      district: district ?? this.district,
      providerName: providerName ?? this.providerName,
      providerPhone: providerPhone ?? this.providerPhone,
      providerImage: providerImage ?? this.providerImage,
      serviceImages: serviceImages ?? this.serviceImages,
      negotiable: negotiable ?? this.negotiable,
      verified: verified ?? this.verified,
      rating: rating ?? this.rating,
      reviewsCount: reviewsCount ?? this.reviewsCount,
      bookingsCount: bookingsCount ?? this.bookingsCount,
      specialTags: specialTags ?? this.specialTags,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
