class BuyerRequirementModel {
  final String id;
  final String buyerId;
  final String cropName;
  final String category;
  final String variety;
  final double quantity;
  final double priceMin;
  final double priceMax;
  final String priceUnit;
  final String timeline;
  final String qualityGrade;
  final String deliveryLocation;
  final String deliveryState;
  final String deliveryDistrict;
  final String buyerName;
  final String buyerPhone;
  final String buyerOrganization;
  final String? buyerImage;
  final String paymentTerms;
  final bool isOrganicOnly;
  final String description;
  final bool verified;
  final String status;
  final int offersCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  const BuyerRequirementModel({
    required this.id,
    required this.buyerId,
    required this.cropName,
    this.category = 'Grains',
    this.variety = '',
    required this.quantity,
    required this.priceMin,
    required this.priceMax,
    this.priceUnit = 'Quintal',
    this.timeline = 'Immediate',
    this.qualityGrade = 'Standard',
    this.deliveryLocation = '',
    this.deliveryState = '',
    this.deliveryDistrict = '',
    this.buyerName = 'Institutional Buyer',
    this.buyerPhone = '',
    this.buyerOrganization = '',
    this.buyerImage,
    this.paymentTerms = 'On Delivery',
    this.isOrganicOnly = false,
    this.description = '',
    this.verified = false,
    this.status = 'open',
    this.offersCount = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isOpen => status.toLowerCase() == 'open';
  bool get isInNegotiation => status.toLowerCase() == 'in_negotiation';
  bool get isFulfilled => status.toLowerCase() == 'fulfilled';
  bool get isCancelled => status.toLowerCase() == 'cancelled';

  bool get isUrgent =>
      timeline.toLowerCase().contains('immediate') ||
      timeline.toLowerCase().contains('urgent') ||
      timeline.toLowerCase().contains('24') ||
      timeline.toLowerCase().contains('48') ||
      timeline.toLowerCase().contains('3 day') ||
      timeline.toLowerCase().contains('7 day');

  double get averagePrice => (priceMin + priceMax) / 2;
  double get estimatedBudgetMin => quantity * priceMin;
  double get estimatedBudgetMax => quantity * priceMax;

  String get formattedPriceRange {
    final minStr = priceMin > 0
        ? '₹${priceMin.toStringAsFixed(priceMin.truncateToDouble() == priceMin ? 0 : 2)}'
        : '';
    final maxStr = priceMax > 0
        ? '₹${priceMax.toStringAsFixed(priceMax.truncateToDouble() == priceMax ? 0 : 2)}'
        : '';

    if (minStr.isNotEmpty && maxStr.isNotEmpty) {
      if (priceMin == priceMax) return '$minStr / $priceUnit';
      return '$minStr - $maxStr / $priceUnit';
    } else if (maxStr.isNotEmpty) {
      return 'Up to $maxStr / $priceUnit';
    } else if (minStr.isNotEmpty) {
      return 'From $minStr / $priceUnit';
    }
    return 'Negotiable / $priceUnit';
  }

  String get formattedQuantity {
    final qtyStr = quantity.toStringAsFixed(
        quantity.truncateToDouble() == quantity ? 0 : 1);
    return '$qtyStr $priceUnit';
  }

  String get displayLocation {
    if (deliveryDistrict.isNotEmpty && deliveryState.isNotEmpty) {
      return '$deliveryDistrict, $deliveryState';
    }
    if (deliveryDistrict.isNotEmpty) return deliveryDistrict;
    if (deliveryState.isNotEmpty) return deliveryState;
    if (deliveryLocation.isNotEmpty) return deliveryLocation;
    return 'PAN India / Open';
  }

  String get statusDisplayName {
    switch (status.toLowerCase()) {
      case 'open':
        return 'Accepting Quotes';
      case 'in_negotiation':
        return 'In Negotiation';
      case 'fulfilled':
        return 'Deal Closed';
      case 'cancelled':
        return 'Closed';
      default:
        return status;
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

  factory BuyerRequirementModel.fromJson(Map<String, dynamic> json) {
    return BuyerRequirementModel(
      id: json['id']?.toString() ?? '',
      buyerId: json['buyer_id']?.toString() ?? '',
      cropName: json['crop_name']?.toString() ?? '',
      category: json['category']?.toString() ?? 'Grains',
      variety: json['variety']?.toString() ?? '',
      quantity: double.tryParse(json['quantity']?.toString() ?? '0.0') ?? 0.0,
      priceMin: double.tryParse(json['price_min']?.toString() ?? '0.0') ?? 0.0,
      priceMax: double.tryParse(json['price_max']?.toString() ?? '0.0') ?? 0.0,
      priceUnit: json['price_unit']?.toString() ?? 'Quintal',
      timeline: json['timeline']?.toString() ?? 'Immediate',
      qualityGrade: json['quality_grade']?.toString() ?? 'Standard',
      deliveryLocation: json['delivery_location']?.toString() ??
          json['location']?.toString() ??
          '',
      deliveryState: json['delivery_state']?.toString() ?? '',
      deliveryDistrict: json['delivery_district']?.toString() ?? '',
      buyerName: json['buyer_name']?.toString() ?? 'Institutional Buyer',
      buyerPhone: json['buyer_phone']?.toString() ?? '',
      buyerOrganization: json['buyer_organization']?.toString() ?? '',
      buyerImage: json['buyer_image']?.toString(),
      paymentTerms: json['payment_terms']?.toString() ?? 'On Delivery',
      isOrganicOnly: json['is_organic_only'] == true,
      description: json['description']?.toString() ?? '',
      verified: json['verified'] == true,
      status: json['status']?.toString() ?? 'open',
      offersCount: int.tryParse(json['offers_count']?.toString() ?? '0') ?? 0,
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
      'buyer_id': buyerId,
      'crop_name': cropName,
      'category': category,
      'variety': variety,
      'quantity': quantity,
      'price_min': priceMin,
      'price_max': priceMax,
      'price_unit': priceUnit,
      'timeline': timeline,
      'quality_grade': qualityGrade,
      'delivery_location': deliveryLocation,
      'delivery_state': deliveryState,
      'delivery_district': deliveryDistrict,
      'buyer_name': buyerName,
      'buyer_phone': buyerPhone,
      'buyer_organization': buyerOrganization,
      if (buyerImage != null) 'buyer_image': buyerImage,
      'payment_terms': paymentTerms,
      'is_organic_only': isOrganicOnly,
      'description': description,
      'verified': verified,
      'status': status,
      'offers_count': offersCount,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  BuyerRequirementModel copyWith({
    String? id,
    String? buyerId,
    String? cropName,
    String? category,
    String? variety,
    double? quantity,
    double? priceMin,
    double? priceMax,
    String? priceUnit,
    String? timeline,
    String? qualityGrade,
    String? deliveryLocation,
    String? deliveryState,
    String? deliveryDistrict,
    String? buyerName,
    String? buyerPhone,
    String? buyerOrganization,
    String? buyerImage,
    String? paymentTerms,
    bool? isOrganicOnly,
    String? description,
    bool? verified,
    String? status,
    int? offersCount,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return BuyerRequirementModel(
      id: id ?? this.id,
      buyerId: buyerId ?? this.buyerId,
      cropName: cropName ?? this.cropName,
      category: category ?? this.category,
      variety: variety ?? this.variety,
      quantity: quantity ?? this.quantity,
      priceMin: priceMin ?? this.priceMin,
      priceMax: priceMax ?? this.priceMax,
      priceUnit: priceUnit ?? this.priceUnit,
      timeline: timeline ?? this.timeline,
      qualityGrade: qualityGrade ?? this.qualityGrade,
      deliveryLocation: deliveryLocation ?? this.deliveryLocation,
      deliveryState: deliveryState ?? this.deliveryState,
      deliveryDistrict: deliveryDistrict ?? this.deliveryDistrict,
      buyerName: buyerName ?? this.buyerName,
      buyerPhone: buyerPhone ?? this.buyerPhone,
      buyerOrganization: buyerOrganization ?? this.buyerOrganization,
      buyerImage: buyerImage ?? this.buyerImage,
      paymentTerms: paymentTerms ?? this.paymentTerms,
      isOrganicOnly: isOrganicOnly ?? this.isOrganicOnly,
      description: description ?? this.description,
      verified: verified ?? this.verified,
      status: status ?? this.status,
      offersCount: offersCount ?? this.offersCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
