import '../models/crop_monitoring_model.dart';
import '../services/crop_monitoring_service.dart';

class CropMonitoringRepository {
  final CropMonitoringService _service = CropMonitoringService();

  Future<List<MonitoredCropModel>> getMonitoredCrops(String farmerId) async {
    return _service.fetchMonitoredCrops(farmerId);
  }

  Future<MonitoredCropModel> addCrop(MonitoredCropModel crop) async {
    return _service.insertCrop(crop);
  }

  Future<bool> updateCrop(MonitoredCropModel crop) async {
    return _service.updateCrop(crop);
  }

  Future<bool> deleteCrop(String cropId) async {
    return _service.deleteCrop(cropId);
  }

  Future<List<CropActivityLogModel>> getActivityLogs(String cropId) async {
    return _service.fetchActivityLogs(cropId);
  }

  Future<CropActivityLogModel> logActivity(CropActivityLogModel log) async {
    return _service.insertActivityLog(log);
  }

  Future<List<CropHealthAlertModel>> getAlerts(String cropId) async {
    return _service.fetchAlerts(cropId);
  }
}
