import 'dart:developer' as dev;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../services/supabase_service.dart';
import '../models/crop_monitoring_model.dart';

class CropMonitoringService {
  SupabaseClient? get _client {
    try {
      return SupabaseService.instance.client;
    } catch (_) {
      return null;
    }
  }

  // Sample Monitored Fields for Immediate Realistic Experience
  List<MonitoredCropModel> get _sampleCrops => [
        MonitoredCropModel(
          id: 'crop-plot-001',
          farmerId: 'farmer-local-sample',
          fieldName: 'North Tubewell Field (उत्तरी खेत)',
          cropName: 'Wheat (गेहूं)',
          variety: 'PBW-725 High Yield',
          areaAcres: 4.5,
          sowingDate: DateTime.now().subtract(const Duration(days: 72)),
          expectedHarvestDate: DateTime.now().add(const Duration(days: 68)),
          currentStage: 'Flowering / Heading',
          stageProgress: 0.52,
          healthStatus: 'excellent',
          healthScore: 92,
          soilMoisturePercent: 68.5,
          nitrogenLevel: 'optimal',
          ndviScore: 0.81,
          pestRisk: 'low',
          nextAction: 'Light irrigation scheduled in 3 days. Monitor for yellow rust.',
          location: 'Samrala Road, Ludhiana, Punjab',
          state: 'Punjab',
          district: 'Ludhiana',
          cropImageUrl:
              'https://images.unsplash.com/photo-1500382017468-9049fed747ef?w=800',
          notes: 'DSR technique applied. Soil organic carbon 0.65%.',
          isActive: true,
          createdAt: DateTime.now().subtract(const Duration(days: 72)),
          updatedAt: DateTime.now().subtract(const Duration(hours: 4)),
        ),
        MonitoredCropModel(
          id: 'crop-plot-002',
          farmerId: 'farmer-local-sample',
          fieldName: 'Canal Road East Plot (नहर वाला रकबा)',
          cropName: 'Mustard (सरसों)',
          variety: 'Pusa Bold / RH-749',
          areaAcres: 3.0,
          sowingDate: DateTime.now().subtract(const Duration(days: 58)),
          expectedHarvestDate: DateTime.now().add(const Duration(days: 52)),
          currentStage: 'Pod Formation',
          stageProgress: 0.53,
          healthStatus: 'good',
          healthScore: 84,
          soilMoisturePercent: 54.0,
          nitrogenLevel: 'optimal',
          ndviScore: 0.74,
          pestRisk: 'medium',
          nextAction: 'Check for aphid infestation on terminal shoots.',
          location: 'Alwar, Rajasthan',
          state: 'Rajasthan',
          district: 'Alwar',
          cropImageUrl:
              'https://images.unsplash.com/photo-1500937386664-56d1dfef3854?w=800',
          notes: 'Single deep irrigation completed after first hoeing.',
          isActive: true,
          createdAt: DateTime.now().subtract(const Duration(days: 58)),
          updatedAt: DateTime.now().subtract(const Duration(hours: 12)),
        ),
        MonitoredCropModel(
          id: 'crop-plot-003',
          farmerId: 'farmer-local-sample',
          fieldName: 'Polyhouse Zone 1 (पॉलीहाउस 1)',
          cropName: 'Tomato (टमाटर)',
          variety: 'Abhinav Hybrid (Syngenta)',
          areaAcres: 1.2,
          sowingDate: DateTime.now().subtract(const Duration(days: 35)),
          expectedHarvestDate: DateTime.now().add(const Duration(days: 50)),
          currentStage: 'Vegetative Growth',
          stageProgress: 0.41,
          healthStatus: 'warning',
          healthScore: 71,
          soilMoisturePercent: 78.0,
          nitrogenLevel: 'low',
          ndviScore: 0.65,
          pestRisk: 'medium',
          nextAction: 'High moisture detected. Regulate drip valve and spray 19-19-19.',
          location: 'Karnal, Haryana',
          state: 'Haryana',
          district: 'Karnal',
          cropImageUrl:
              'https://images.unsplash.com/photo-1592841200221-a6898f307baa?w=800',
          notes: 'Trellis staking erected. Trichoderma root treatment done.',
          isActive: true,
          createdAt: DateTime.now().subtract(const Duration(days: 35)),
          updatedAt: DateTime.now().subtract(const Duration(hours: 2)),
        ),
      ];

  List<CropActivityLogModel> _sampleLogs(String cropId) => [
        CropActivityLogModel(
          id: 'log-001-$cropId',
          cropId: cropId,
          activityType: 'irrigation',
          title: 'Canal Drip Irrigation Applied',
          description: '3 hours drip cycle ran across the entire 4.5 acres.',
          activityDate: DateTime.now().subtract(const Duration(days: 4)),
          costIncurred: 450.0,
          notes: 'Water pressure 1.8 kg/cm2.',
          createdAt: DateTime.now().subtract(const Duration(days: 4)),
        ),
        CropActivityLogModel(
          id: 'log-002-$cropId',
          activityType: 'fertilizer',
          cropId: cropId,
          title: 'Top-Dress Urea & Zinc Sulphate',
          description: '45 kg Urea + 5 kg Zinc per acre broadcasted before light watering.',
          activityDate: DateTime.now().subtract(const Duration(days: 12)),
          costIncurred: 1850.0,
          notes: 'Purchased from IFFCO cooperative society.',
          createdAt: DateTime.now().subtract(const Duration(days: 12)),
        ),
        CropActivityLogModel(
          id: 'log-003-$cropId',
          activityType: 'inspection',
          cropId: cropId,
          title: 'Field Health & Canopy Inspection',
          description: 'No yellow rust signs observed. Good tiller emergence (6-8 per plant).',
          activityDate: DateTime.now().subtract(const Duration(days: 18)),
          costIncurred: 0.0,
          notes: 'Visual leaf check passed.',
          createdAt: DateTime.now().subtract(const Duration(days: 18)),
        ),
      ];

  List<CropHealthAlertModel> _sampleAlerts(String cropId) => [
        CropHealthAlertModel(
          id: 'alert-001-$cropId',
          cropId: cropId,
          severity: 'warning',
          title: 'Soil Moisture Dropping (54%)',
          message: 'Topsoil moisture in root zone has dropped below the 60% optimal threshold.',
          recommendation: 'Schedule irrigation within the next 48 hours to avoid flowering stress.',
          isResolved: false,
          createdAt: DateTime.now().subtract(const Duration(hours: 8)),
        ),
        CropHealthAlertModel(
          id: 'alert-002-$cropId',
          cropId: cropId,
          severity: 'info',
          title: 'Ideal Sowing Window Passed',
          message: 'Vegetative growth index (NDVI 0.81) indicates robust leaf area index.',
          recommendation: 'Maintain current fertigation schedule.',
          isResolved: true,
          createdAt: DateTime.now().subtract(const Duration(days: 5)),
        ),
      ];

  /// Fetch all active monitored crops for a farmer
  Future<List<MonitoredCropModel>> fetchMonitoredCrops(String farmerId) async {
    final client = _client;
    if (client == null) {
      return _sampleCrops;
    }

    try {
      final response = await client
          .from('monitored_crops')
          .select()
          .eq('is_active', true)
          .order('created_at', ascending: false);

      final list = (response as List<dynamic>)
          .map((item) =>
              MonitoredCropModel.fromMap(item as Map<String, dynamic>))
          .toList();

      if (list.isEmpty) {
        return _sampleCrops;
      }
      return list;
    } catch (e) {
      dev.log('Supabase fetchMonitoredCrops fallback: $e');
      return _sampleCrops;
    }
  }

  /// Create a new monitored crop field
  Future<MonitoredCropModel> insertCrop(MonitoredCropModel crop) async {
    final client = _client;
    if (client == null) return crop;

    try {
      final response = await client
          .from('monitored_crops')
          .insert(crop.toMap())
          .select()
          .single();

      return MonitoredCropModel.fromMap(response);
    } catch (e) {
      dev.log('Supabase insertCrop error: $e');
      return crop;
    }
  }

  /// Update crop status or stage
  Future<bool> updateCrop(MonitoredCropModel crop) async {
    final client = _client;
    if (client == null) return true;

    try {
      await client
          .from('monitored_crops')
          .update(crop.toMap())
          .eq('id', crop.id);
      return true;
    } catch (e) {
      dev.log('Supabase updateCrop error: $e');
      return false;
    }
  }

  /// Delete or deactivate a crop
  Future<bool> deleteCrop(String cropId) async {
    final client = _client;
    if (client == null) return true;

    try {
      await client
          .from('monitored_crops')
          .update({'is_active': false})
          .eq('id', cropId);
      return true;
    } catch (e) {
      dev.log('Supabase deleteCrop error: $e');
      return false;
    }
  }

  /// Fetch activity logs for a crop
  Future<List<CropActivityLogModel>> fetchActivityLogs(String cropId) async {
    final client = _client;
    if (client == null) return _sampleLogs(cropId);

    try {
      final response = await client
          .from('crop_activity_logs')
          .select()
          .eq('crop_id', cropId)
          .order('activity_date', ascending: false);

      final list = (response as List<dynamic>)
          .map((item) =>
              CropActivityLogModel.fromMap(item as Map<String, dynamic>))
          .toList();

      if (list.isEmpty) return _sampleLogs(cropId);
      return list;
    } catch (e) {
      dev.log('Supabase fetchActivityLogs fallback: $e');
      return _sampleLogs(cropId);
    }
  }

  /// Insert activity log
  Future<CropActivityLogModel> insertActivityLog(
      CropActivityLogModel log) async {
    final client = _client;
    if (client == null) return log;

    try {
      final response = await client
          .from('crop_activity_logs')
          .insert(log.toMap())
          .select()
          .single();

      return CropActivityLogModel.fromMap(response);
    } catch (e) {
      dev.log('Supabase insertActivityLog error: $e');
      return log;
    }
  }

  /// Fetch alerts for a crop
  Future<List<CropHealthAlertModel>> fetchAlerts(String cropId) async {
    final client = _client;
    if (client == null) return _sampleAlerts(cropId);

    try {
      final response = await client
          .from('crop_health_alerts')
          .select()
          .eq('crop_id', cropId)
          .order('created_at', ascending: false);

      final list = (response as List<dynamic>)
          .map((item) =>
              CropHealthAlertModel.fromMap(item as Map<String, dynamic>))
          .toList();

      if (list.isEmpty) return _sampleAlerts(cropId);
      return list;
    } catch (e) {
      dev.log('Supabase fetchAlerts fallback: $e');
      return _sampleAlerts(cropId);
    }
  }
}
