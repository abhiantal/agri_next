class BuyerOfferModel {
  final String id;
  final String requirementId;
  final String farmerId;
  final String farmerName;
  final String farmerPhone;
  final String farmerLocation;
  final double offeredPrice;
  final double offeredQuantity;
  final String priceUnit;
  final String notes;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;

  const BuyerOfferModel({
    required this.id,
    required this.requirementId,
    required this.farmerId,
    required this.farmerName,
    this.farmerPhone = '',
    this.farmerLocation = '',
    required this.offeredPrice,
    required this.offeredQuantity,
    this.priceUnit = 'Quintal',
    this.notes = '',
    this.status = 'pending',
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isPending => status.toLowerCase() == 'pending';
  bool get isAccepted => status.toLowerCase() == 'accepted';
  bool get isRejected => status.toLowerCase() == 'rejected';
  bool get isCountered => status.toLowerCase() == 'countered';

  double get totalOfferValue => offeredPrice * offeredQuantity;

  String get formattedPrice =>
      '₹${offeredPrice.toStringAsFixed(offeredPrice.truncateToDouble() == offeredPrice ? 0 : 2)} / $priceUnit';

  String get formattedQuantity =>
      '${offeredQuantity.toStringAsFixed(offeredQuantity.truncateToDouble() == offeredQuantity ? 0 : 1)} $priceUnit';

  String get statusBadgeText {
    switch (status.toLowerCase()) {
      case 'accepted':
        return 'Offer Accepted';
      case 'rejected':
        return 'Offer Declined';
      case 'countered':
        return 'Countered';
      case 'pending':
      default:
        return 'Under Review';
    }
  }

  factory BuyerOfferModel.fromJson(Map<String, dynamic> json) {
    return BuyerOfferModel(
      id: json['id']?.toString() ?? '',
      requirementId: json['requirement_id']?.toString() ?? '',
      farmerId: json['farmer_id']?.toString() ?? '',
      farmerName: json['farmer_name']?.toString() ?? 'Local Farmer',
      farmerPhone: json['farmer_phone']?.toString() ?? '',
      farmerLocation: json['farmer_location']?.toString() ?? '',
      offeredPrice:
          double.tryParse(json['offered_price']?.toString() ?? '0.0') ?? 0.0,
      offeredQuantity:
          double.tryParse(json['offered_quantity']?.toString() ?? '0.0') ?? 0.0,
      priceUnit: json['price_unit']?.toString() ?? 'Quintal',
      notes: json['notes']?.toString() ?? '',
      status: json['status']?.toString() ?? 'pending',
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
      'requirement_id': requirementId,
      'farmer_id': farmerId,
      'farmer_name': farmerName,
      'farmer_phone': farmerPhone,
      'farmer_location': farmerLocation,
      'offered_price': offeredPrice,
      'offered_quantity': offeredQuantity,
      'price_unit': priceUnit,
      'notes': notes,
      'status': status,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  BuyerOfferModel copyWith({
    String? id,
    String? requirementId,
    String? farmerId,
    String? farmerName,
    String? farmerPhone,
    String? farmerLocation,
    double? offeredPrice,
    double? offeredQuantity,
    String? priceUnit,
    String? notes,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return BuyerOfferModel(
      id: id ?? this.id,
      requirementId: requirementId ?? this.requirementId,
      farmerId: farmerId ?? this.farmerId,
      farmerName: farmerName ?? this.farmerName,
      farmerPhone: farmerPhone ?? this.farmerPhone,
      farmerLocation: farmerLocation ?? this.farmerLocation,
      offeredPrice: offeredPrice ?? this.offeredPrice,
      offeredQuantity: offeredQuantity ?? this.offeredQuantity,
      priceUnit: priceUnit ?? this.priceUnit,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
