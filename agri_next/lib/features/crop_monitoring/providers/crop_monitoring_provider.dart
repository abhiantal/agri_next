import 'package:uuid/uuid.dart';
import '../../../core/providers/base_provider.dart';
import '../../../services/supabase_service.dart';
import '../models/crop_monitoring_model.dart';
import '../repositories/crop_monitoring_repository.dart';

class CropMonitoringProvider extends BaseProvider {
  final CropMonitoringRepository _repo = CropMonitoringRepository();

  List<MonitoredCropModel> _crops = [];
  MonitoredCropModel? _selectedCrop;
  List<CropActivityLogModel> _activityLogs = [];
  List<CropHealthAlertModel> _alerts = [];

  String _filterStatus = 'all';
  String _searchQuery = '';
  String? _successMessage;

  List<MonitoredCropModel> get crops => _filteredCrops;
  List<MonitoredCropModel> get allCrops => _crops;
  MonitoredCropModel? get selectedCrop => _selectedCrop;
  List<CropActivityLogModel> get activityLogs => _activityLogs;
  List<CropHealthAlertModel> get alerts => _alerts;
  String get filterStatus => _filterStatus;
  String get searchQuery => _searchQuery;
  String? get successMessage => _successMessage;

  String get currentFarmerId {
    final authId = SupabaseService.instance.currentUserId;
    if (authId != null && authId.isNotEmpty) return authId;
    return 'farmer-session-local';
  }

  // Analytics Metrics
  double get totalAcresMonitored =>
      _crops.fold<double>(0.0, (sum, c) => sum + c.areaAcres);

  int get healthyCropsCount => _crops.where((c) => c.isHealthy).length;

  int get attentionRequiredCount =>
      _crops.where((c) => c.needsAttention).length;

  int get averageHealthScore {
    if (_crops.isEmpty) return 0;
    final total = _crops.fold<int>(0, (sum, c) => sum + c.healthScore);
    return (total / _crops.length).round();
  }

  List<MonitoredCropModel> get _filteredCrops {
    var list = List<MonitoredCropModel>.from(_crops);

    if (_filterStatus != 'all') {
      if (_filterStatus == 'healthy') {
        list = list.where((c) => c.isHealthy).toList();
      } else if (_filterStatus == 'attention') {
        list = list.where((c) => c.needsAttention).toList();
      } else {
        list = list
            .where((c) => c.healthStatus.toLowerCase() == _filterStatus)
            .toList();
      }
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((c) {
        return c.cropName.toLowerCase().contains(q) ||
            c.fieldName.toLowerCase().contains(q) ||
            c.variety.toLowerCase().contains(q) ||
            c.district.toLowerCase().contains(q);
      }).toList();
    }

    return list;
  }

  CropMonitoringProvider() {
    loadCrops();
  }

  Future<void> loadCrops({bool refresh = false}) async {
    await executeWithLoading<void>(() async {
      _crops = await _repo.getMonitoredCrops(currentFarmerId);
      if (_selectedCrop != null) {
        final updated =
            _crops.where((c) => c.id == _selectedCrop!.id).firstOrNull;
        if (updated != null) {
          _selectedCrop = updated;
        }
      } else if (_crops.isNotEmpty) {
        _selectedCrop = _crops.first;
      }

      if (_selectedCrop != null) {
        await loadCropDetails(_selectedCrop!.id, notify: false);
      }
      notifyListeners();
    }, errorMessage: 'Failed to load crop monitoring records');
  }

  Future<void> selectCrop(MonitoredCropModel crop) async {
    _selectedCrop = crop;
    notifyListeners();
    await loadCropDetails(crop.id);
  }

  Future<void> loadCropDetails(String cropId, {bool notify = true}) async {
    try {
      final logsFuture = _repo.getActivityLogs(cropId);
      final alertsFuture = _repo.getAlerts(cropId);
      final results = await Future.wait([logsFuture, alertsFuture]);

      _activityLogs = results[0] as List<CropActivityLogModel>;
      _alerts = results[1] as List<CropHealthAlertModel>;
      if (notify) notifyListeners();
    } catch (_) {
      // Silently fall back
    }
  }

  /// Add a new monitored plot/field
  Future<bool> addCrop({
    required String fieldName,
    required String cropName,
    required String variety,
    required double areaAcres,
    required DateTime sowingDate,
    required DateTime expectedHarvestDate,
    required String currentStage,
    double stageProgress = 0.15,
    required String state,
    required String district,
    String? location,
    String? cropImageUrl,
    String notes = '',
  }) async {
    final result = await executeWithLoading<bool>(() async {
      final now = DateTime.now();
      final newCrop = MonitoredCropModel(
        id: const Uuid().v4(),
        farmerId: currentFarmerId,
        fieldName: fieldName.trim(),
        cropName: cropName.trim(),
        variety: variety.trim(),
        areaAcres: areaAcres,
        sowingDate: sowingDate,
        expectedHarvestDate: expectedHarvestDate,
        currentStage: currentStage,
        stageProgress: stageProgress,
        healthStatus: 'excellent',
        healthScore: 90,
        soilMoisturePercent: 65.0,
        nitrogenLevel: 'optimal',
        ndviScore: 0.78,
        pestRisk: 'low',
        nextAction: 'First growth stage recorded. Continue optimal hydration.',
        location: location?.trim() ?? '$district, $state',
        state: state.trim(),
        district: district.trim(),
        cropImageUrl: cropImageUrl,
        notes: notes.trim(),
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );

      final created = await _repo.addCrop(newCrop);
      _crops.insert(0, created);
      _selectedCrop = created;
      _successMessage = 'Crop field added to monitoring system!';
      notifyListeners();
      return true;
    }, errorMessage: 'Failed to add crop field');

    return result ?? false;
  }

  /// Update crop growth stage
  Future<bool> updateCropStage({
    required String cropId,
    required String newStage,
    required double newProgress,
  }) async {
    final idx = _crops.indexWhere((c) => c.id == cropId);
    if (idx < 0) return false;

    final updated = _crops[idx].copyWith(
      currentStage: newStage,
      stageProgress: newProgress,
    );

    final success = await _repo.updateCrop(updated);
    if (success) {
      _crops[idx] = updated;
      if (_selectedCrop?.id == cropId) {
        _selectedCrop = updated;
      }
      notifyListeners();
    }
    return success;
  }

  /// Log farming activity
  Future<bool> logActivity({
    required String cropId,
    required String activityType,
    required String title,
    required String description,
    required DateTime activityDate,
    double costIncurred = 0.0,
    String notes = '',
  }) async {
    final log = CropActivityLogModel(
      id: const Uuid().v4(),
      cropId: cropId,
      activityType: activityType,
      title: title.trim(),
      description: description.trim(),
      activityDate: activityDate,
      costIncurred: costIncurred,
      notes: notes.trim(),
      createdAt: DateTime.now(),
    );

    final created = await _repo.logActivity(log);
    _activityLogs.insert(0, created);
    _successMessage = 'Activity logged successfully!';
    notifyListeners();
    return true;
  }

  /// Delete monitored crop
  Future<bool> deleteCrop(String cropId) async {
    final success = await _repo.deleteCrop(cropId);
    if (success) {
      _crops.removeWhere((c) => c.id == cropId);
      if (_selectedCrop?.id == cropId) {
        _selectedCrop = _crops.isNotEmpty ? _crops.first : null;
      }
      notifyListeners();
    }
    return success;
  }

  void filterByStatus(String status) {
    _filterStatus = status;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }
}
