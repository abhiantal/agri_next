class CropListingModel {
  final String id;
  final String farmerId;
  final String cropName;
  final String category;
  final String variety;
  final double quantity;
  final String qualityGrade;
  final double price;
  final String priceUnit;
  final String description;
  final String? cropImage;
  final String? cropVideo;
  final bool isBulkDiscount;
  final bool verified;
  final String status;
  final String locationState;
  final String locationDistrict;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Farmer metadata (joined or fallback)
  final String? farmerName;
  final String? farmerPhone;

  const CropListingModel({
    required this.id,
    required this.farmerId,
    required this.cropName,
    this.category = 'Grains',
    this.variety = '',
    this.quantity = 1.0,
    this.qualityGrade = 'Standard',
    required this.price,
    this.priceUnit = 'Quintal',
    this.description = '',
    this.cropImage,
    this.cropVideo,
    this.isBulkDiscount = false,
    this.verified = false,
    this.status = 'active',
    this.locationState = '',
    this.locationDistrict = '',
    required this.createdAt,
    required this.updatedAt,
    this.farmerName,
    this.farmerPhone,
  });

  bool get isActive => status.toLowerCase() == 'active';
  bool get isSold => status.toLowerCase() == 'sold';

  double get totalEstimatedValue => quantity * price;

  String get formattedPrice => '₹${price.toStringAsFixed(price.truncateToDouble() == price ? 0 : 2)} / $priceUnit';

  String get formattedQuantity {
    final qtyStr = quantity.toStringAsFixed(quantity.truncateToDouble() == quantity ? 0 : 1);
    return '$qtyStr $priceUnit';
  }

  String get displayLocation {
    if (locationDistrict.isNotEmpty && locationState.isNotEmpty) {
      return '$locationDistrict, $locationState';
    }
    if (locationDistrict.isNotEmpty) return locationDistrict;
    if (locationState.isNotEmpty) return locationState;
    return 'India';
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

  factory CropListingModel.fromJson(Map<String, dynamic> json) {
    return CropListingModel(
      id: json['id']?.toString() ?? '',
      farmerId: json['farmer_id']?.toString() ?? '',
      cropName: json['crop_name']?.toString() ?? '',
      category: json['category']?.toString() ?? 'Grains',
      variety: json['variety']?.toString() ?? '',
      quantity: double.tryParse(json['quantity']?.toString() ?? '1.0') ?? 1.0,
      qualityGrade: json['quality_grade']?.toString() ?? 'Standard',
      price: double.tryParse(json['price']?.toString() ?? '0.0') ?? 0.0,
      priceUnit: json['price_unit']?.toString() ?? 'Quintal',
      description: json['description']?.toString() ?? '',
      cropImage: json['crop_image']?.toString(),
      cropVideo: json['crop_video']?.toString(),
      isBulkDiscount: json['is_bulk_discount'] == true,
      verified: json['verified'] == true,
      status: json['status']?.toString() ?? 'active',
      locationState: json['location_state']?.toString() ?? '',
      locationDistrict: json['location_district']?.toString() ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      farmerName: json['farmer_name']?.toString(),
      farmerPhone: json['farmer_phone']?.toString(),
    );
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'farmer_id': farmerId,
      'crop_name': cropName,
      'category': category,
      'variety': variety,
      'quantity': quantity,
      'quality_grade': qualityGrade,
      'price': price,
      'price_unit': priceUnit,
      'description': description,
      if (cropImage != null && cropImage!.isNotEmpty) 'crop_image': cropImage,
      if (cropVideo != null && cropVideo!.isNotEmpty) 'crop_video': cropVideo,
      'is_bulk_discount': isBulkDiscount,
      'verified': verified,
      'status': status,
      'location_state': locationState,
      'location_district': locationDistrict,
    };
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'farmer_id': farmerId,
      'crop_name': cropName,
      'category': category,
      'variety': variety,
      'quantity': quantity,
      'quality_grade': qualityGrade,
      'price': price,
      'price_unit': priceUnit,
      'description': description,
      'crop_image': cropImage,
      'crop_video': cropVideo,
      'is_bulk_discount': isBulkDiscount,
      'verified': verified,
      'status': status,
      'location_state': locationState,
      'location_district': locationDistrict,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'farmer_name': farmerName,
      'farmer_phone': farmerPhone,
    };
  }

  CropListingModel copyWith({
    String? id,
    String? farmerId,
    String? cropName,
    String? category,
    String? variety,
    double? quantity,
    String? qualityGrade,
    double? price,
    String? priceUnit,
    String? description,
    String? cropImage,
    String? cropVideo,
    bool? isBulkDiscount,
    bool? verified,
    String? status,
    String? locationState,
    String? locationDistrict,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? farmerName,
    String? farmerPhone,
  }) {
    return CropListingModel(
      id: id ?? this.id,
      farmerId: farmerId ?? this.farmerId,
      cropName: cropName ?? this.cropName,
      category: category ?? this.category,
      variety: variety ?? this.variety,
      quantity: quantity ?? this.quantity,
      qualityGrade: qualityGrade ?? this.qualityGrade,
      price: price ?? this.price,
      priceUnit: priceUnit ?? this.priceUnit,
      description: description ?? this.description,
      cropImage: cropImage ?? this.cropImage,
      cropVideo: cropVideo ?? this.cropVideo,
      isBulkDiscount: isBulkDiscount ?? this.isBulkDiscount,
      verified: verified ?? this.verified,
      status: status ?? this.status,
      locationState: locationState ?? this.locationState,
      locationDistrict: locationDistrict ?? this.locationDistrict,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      farmerName: farmerName ?? this.farmerName,
      farmerPhone: farmerPhone ?? this.farmerPhone,
    );
  }
}
