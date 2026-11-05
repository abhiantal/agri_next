class MonitoredCropModel {
  final String id;
  final String farmerId;
  final String fieldName;
  final String cropName;
  final String variety;
  final double areaAcres;
  final DateTime sowingDate;
  final DateTime expectedHarvestDate;
  final String currentStage;
  final double stageProgress; // 0.0 to 1.0
  final String healthStatus; // 'excellent', 'good', 'warning', 'critical'
  final int healthScore; // 0 to 100
  final double soilMoisturePercent; // e.g., 68.0%
  final String nitrogenLevel; // 'deficient', 'low', 'optimal', 'excess'
  final double ndviScore; // 0.0 to 1.0 (e.g. 0.78)
  final String pestRisk; // 'low', 'medium', 'high', 'critical'
  final String nextAction;
  final String location;
  final String state;
  final String district;
  final String? cropImageUrl;
  final String notes;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  const MonitoredCropModel({
    required this.id,
    required this.farmerId,
    required this.fieldName,
    required this.cropName,
    this.variety = '',
    this.areaAcres = 1.0,
    required this.sowingDate,
    required this.expectedHarvestDate,
    this.currentStage = 'Germination',
    this.stageProgress = 0.15,
    this.healthStatus = 'good',
    this.healthScore = 85,
    this.soilMoisturePercent = 65.0,
    this.nitrogenLevel = 'optimal',
    this.ndviScore = 0.75,
    this.pestRisk = 'low',
    this.nextAction = '',
    this.location = '',
    this.state = '',
    this.district = '',
    this.cropImageUrl,
    this.notes = '',
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  int get daysAfterSowing {
    final diff = DateTime.now().difference(sowingDate).inDays;
    return diff < 0 ? 0 : diff;
  }

  int get daysUntilHarvest {
    final diff = expectedHarvestDate.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff;
  }

  int get totalCropDurationDays {
    final diff = expectedHarvestDate.difference(sowingDate).inDays;
    return diff <= 0 ? 120 : diff;
  }

  double get calculatedProgress {
    if (totalCropDurationDays <= 0) return 0.0;
    final progress = daysAfterSowing / totalCropDurationDays;
    return progress.clamp(0.0, 1.0);
  }

  bool get isHealthy =>
      healthStatus == 'excellent' || healthStatus == 'good';

  bool get needsAttention =>
      healthStatus == 'warning' || healthStatus == 'critical';

  String get healthBadgeLabel {
    switch (healthStatus.toLowerCase()) {
      case 'excellent':
        return 'Healthy / उत्तम';
      case 'good':
        return 'Normal / सामान्य';
      case 'warning':
        return 'Alert / ध्यान दें';
      case 'critical':
        return 'Critical / गंभीर';
      default:
        return 'Monitoring';
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'farmer_id': farmerId,
      'field_name': fieldName,
      'crop_name': cropName,
      'variety': variety,
      'area_acres': areaAcres,
      'sowing_date': sowingDate.toIso8601String().split('T')[0],
      'expected_harvest_date':
          expectedHarvestDate.toIso8601String().split('T')[0],
      'current_stage': currentStage,
      'stage_progress': stageProgress,
      'health_status': healthStatus,
      'health_score': healthScore,
      'soil_moisture_percent': soilMoisturePercent,
      'nitrogen_level': nitrogenLevel,
      'ndvi_score': ndviScore,
      'pest_risk': pestRisk,
      'next_action': nextAction,
      'location': location,
      'state': state,
      'district': district,
      'crop_image_url': cropImageUrl,
      'notes': notes,
      'is_active': isActive,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory MonitoredCropModel.fromMap(Map<String, dynamic> map) {
    return MonitoredCropModel(
      id: map['id']?.toString() ?? '',
      farmerId: map['farmer_id']?.toString() ?? '',
      fieldName: map['field_name']?.toString() ?? 'Plot 1',
      cropName: map['crop_name']?.toString() ?? 'Wheat',
      variety: map['variety']?.toString() ?? '',
      areaAcres: (map['area_acres'] is num)
          ? (map['area_acres'] as num).toDouble()
          : double.tryParse(map['area_acres']?.toString() ?? '1.0') ?? 1.0,
      sowingDate: DateTime.tryParse(map['sowing_date']?.toString() ?? '') ??
          DateTime.now().subtract(const Duration(days: 30)),
      expectedHarvestDate: DateTime.tryParse(
              map['expected_harvest_date']?.toString() ?? '') ??
          DateTime.now().add(const Duration(days: 90)),
      currentStage: map['current_stage']?.toString() ?? 'Vegetative',
      stageProgress: (map['stage_progress'] is num)
          ? (map['stage_progress'] as num).toDouble()
          : double.tryParse(map['stage_progress']?.toString() ?? '0.3') ?? 0.3,
      healthStatus: map['health_status']?.toString() ?? 'good',
      healthScore: (map['health_score'] is num)
          ? (map['health_score'] as num).toInt()
          : int.tryParse(map['health_score']?.toString() ?? '85') ?? 85,
      soilMoisturePercent: (map['soil_moisture_percent'] is num)
          ? (map['soil_moisture_percent'] as num).toDouble()
          : double.tryParse(
                  map['soil_moisture_percent']?.toString() ?? '65.0') ??
              65.0,
      nitrogenLevel: map['nitrogen_level']?.toString() ?? 'optimal',
      ndviScore: (map['ndvi_score'] is num)
          ? (map['ndvi_score'] as num).toDouble()
          : double.tryParse(map['ndvi_score']?.toString() ?? '0.75') ?? 0.75,
      pestRisk: map['pest_risk']?.toString() ?? 'low',
      nextAction: map['next_action']?.toString() ?? '',
      location: map['location']?.toString() ?? '',
      state: map['state']?.toString() ?? '',
      district: map['district']?.toString() ?? '',
      cropImageUrl: map['crop_image_url']?.toString(),
      notes: map['notes']?.toString() ?? '',
      isActive: map['is_active'] == true || map['is_active'] == 1,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(map['updated_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  MonitoredCropModel copyWith({
    String? fieldName,
    String? cropName,
    String? variety,
    double? areaAcres,
    DateTime? sowingDate,
    DateTime? expectedHarvestDate,
    String? currentStage,
    double? stageProgress,
    String? healthStatus,
    int? healthScore,
    double? soilMoisturePercent,
    String? nitrogenLevel,
    double? ndviScore,
    String? pestRisk,
    String? nextAction,
    String? location,
    String? state,
    String? district,
    String? cropImageUrl,
    String? notes,
    bool? isActive,
  }) {
    return MonitoredCropModel(
      id: id,
      farmerId: farmerId,
      fieldName: fieldName ?? this.fieldName,
      cropName: cropName ?? this.cropName,
      variety: variety ?? this.variety,
      areaAcres: areaAcres ?? this.areaAcres,
      sowingDate: sowingDate ?? this.sowingDate,
      expectedHarvestDate: expectedHarvestDate ?? this.expectedHarvestDate,
      currentStage: currentStage ?? this.currentStage,
      stageProgress: stageProgress ?? this.stageProgress,
      healthStatus: healthStatus ?? this.healthStatus,
      healthScore: healthScore ?? this.healthScore,
      soilMoisturePercent: soilMoisturePercent ?? this.soilMoisturePercent,
      nitrogenLevel: nitrogenLevel ?? this.nitrogenLevel,
      ndviScore: ndviScore ?? this.ndviScore,
      pestRisk: pestRisk ?? this.pestRisk,
      nextAction: nextAction ?? this.nextAction,
      location: location ?? this.location,
      state: state ?? this.state,
      district: district ?? this.district,
      cropImageUrl: cropImageUrl ?? this.cropImageUrl,
      notes: notes ?? this.notes,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
    );
  }
}

class CropActivityLogModel {
  final String id;
  final String cropId;
  final String activityType; // 'irrigation', 'fertilizer', 'pesticide', etc.
  final String title;
  final String description;
  final DateTime activityDate;
  final double costIncurred;
  final String? photoUrl;
  final String notes;
  final DateTime createdAt;

  const CropActivityLogModel({
    required this.id,
    required this.cropId,
    required this.activityType,
    required this.title,
    this.description = '',
    required this.activityDate,
    this.costIncurred = 0.0,
    this.photoUrl,
    this.notes = '',
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'crop_id': cropId,
      'activity_type': activityType,
      'title': title,
      'description': description,
      'activity_date': activityDate.toIso8601String().split('T')[0],
      'cost_incurred': costIncurred,
      'photo_url': photoUrl,
      'notes': notes,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory CropActivityLogModel.fromMap(Map<String, dynamic> map) {
    return CropActivityLogModel(
      id: map['id']?.toString() ?? '',
      cropId: map['crop_id']?.toString() ?? '',
      activityType: map['activity_type']?.toString() ?? 'inspection',
      title: map['title']?.toString() ?? 'Activity',
      description: map['description']?.toString() ?? '',
      activityDate: DateTime.tryParse(map['activity_date']?.toString() ?? '') ??
          DateTime.now(),
      costIncurred: (map['cost_incurred'] is num)
          ? (map['cost_incurred'] as num).toDouble()
          : double.tryParse(map['cost_incurred']?.toString() ?? '0') ?? 0.0,
      photoUrl: map['photo_url']?.toString(),
      notes: map['notes']?.toString() ?? '',
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

class CropHealthAlertModel {
  final String id;
  final String cropId;
  final String severity; // 'info', 'warning', 'critical'
  final String title;
  final String message;
  final String recommendation;
  final bool isResolved;
  final DateTime createdAt;

  const CropHealthAlertModel({
    required this.id,
    required this.cropId,
    this.severity = 'info',
    required this.title,
    required this.message,
    this.recommendation = '',
    this.isResolved = false,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'crop_id': cropId,
      'severity': severity,
      'title': title,
      'message': message,
      'recommendation': recommendation,
      'is_resolved': isResolved,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory CropHealthAlertModel.fromMap(Map<String, dynamic> map) {
    return CropHealthAlertModel(
      id: map['id']?.toString() ?? '',
      cropId: map['crop_id']?.toString() ?? '',
      severity: map['severity']?.toString() ?? 'info',
      title: map['title']?.toString() ?? 'Alert',
      message: map['message']?.toString() ?? '',
      recommendation: map['recommendation']?.toString() ?? '',
      isResolved: map['is_resolved'] == true || map['is_resolved'] == 1,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
