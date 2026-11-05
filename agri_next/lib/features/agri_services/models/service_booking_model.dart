class ServiceBookingModel {
  final String id;
  final String serviceId;
  final String farmerId;
  final String farmerName;
  final String farmerPhone;
  final String farmerLocation;
  final DateTime bookingDate;
  final double areaOrHours;
  final String unit;
  final double estimatedCost;
  final String notes;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Joined service snapshot metadata
  final String? serviceTitle;
  final String? serviceCategory;

  const ServiceBookingModel({
    required this.id,
    required this.serviceId,
    required this.farmerId,
    required this.farmerName,
    this.farmerPhone = '',
    this.farmerLocation = '',
    required this.bookingDate,
    required this.areaOrHours,
    this.unit = 'Acres',
    this.estimatedCost = 0.0,
    this.notes = '',
    this.status = 'pending',
    required this.createdAt,
    required this.updatedAt,
    this.serviceTitle,
    this.serviceCategory,
  });

  bool get isPending => status.toLowerCase() == 'pending';
  bool get isConfirmed => status.toLowerCase() == 'confirmed';
  bool get isCompleted => status.toLowerCase() == 'completed';
  bool get isCancelled => status.toLowerCase() == 'cancelled';

  String get formattedCost => estimatedCost > 0
      ? '₹${estimatedCost.toStringAsFixed(estimatedCost.truncateToDouble() == estimatedCost ? 0 : 2)}'
      : 'Quoted on Inspection';

  String get statusBadgeText {
    switch (status.toLowerCase()) {
      case 'confirmed':
        return 'Confirmed Booking';
      case 'completed':
        return 'Job Completed';
      case 'cancelled':
        return 'Cancelled';
      case 'pending':
      default:
        return 'Pending Approval';
    }
  }

  factory ServiceBookingModel.fromJson(Map<String, dynamic> json) {
    return ServiceBookingModel(
      id: json['id']?.toString() ?? '',
      serviceId: json['service_id']?.toString() ?? '',
      farmerId: json['farmer_id']?.toString() ?? '',
      farmerName: json['farmer_name']?.toString() ?? 'Registered Farmer',
      farmerPhone: json['farmer_phone']?.toString() ?? '',
      farmerLocation: json['farmer_location']?.toString() ?? '',
      bookingDate: json['booking_date'] != null
          ? DateTime.tryParse(json['booking_date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      areaOrHours:
          double.tryParse(json['area_or_hours']?.toString() ?? '1.0') ?? 1.0,
      unit: json['unit']?.toString() ?? 'Acres',
      estimatedCost:
          double.tryParse(json['estimated_cost']?.toString() ?? '0.0') ?? 0.0,
      notes: json['notes']?.toString() ?? '',
      status: json['status']?.toString() ?? 'pending',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      serviceTitle: json['service_title']?.toString(),
      serviceCategory: json['service_category']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'service_id': serviceId,
      'farmer_id': farmerId,
      'farmer_name': farmerName,
      'farmer_phone': farmerPhone,
      'farmer_location': farmerLocation,
      'booking_date': bookingDate.toIso8601String().split('T').first,
      'area_or_hours': areaOrHours,
      'unit': unit,
      'estimated_cost': estimatedCost,
      'notes': notes,
      'status': status,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  ServiceBookingModel copyWith({
    String? id,
    String? serviceId,
    String? farmerId,
    String? farmerName,
    String? farmerPhone,
    String? farmerLocation,
    DateTime? bookingDate,
    double? areaOrHours,
    String? unit,
    double? estimatedCost,
    String? notes,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? serviceTitle,
    String? serviceCategory,
  }) {
    return ServiceBookingModel(
      id: id ?? this.id,
      serviceId: serviceId ?? this.serviceId,
      farmerId: farmerId ?? this.farmerId,
      farmerName: farmerName ?? this.farmerName,
      farmerPhone: farmerPhone ?? this.farmerPhone,
      farmerLocation: farmerLocation ?? this.farmerLocation,
      bookingDate: bookingDate ?? this.bookingDate,
      areaOrHours: areaOrHours ?? this.areaOrHours,
      unit: unit ?? this.unit,
      estimatedCost: estimatedCost ?? this.estimatedCost,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      serviceTitle: serviceTitle ?? this.serviceTitle,
      serviceCategory: serviceCategory ?? this.serviceCategory,
    );
  }
}
