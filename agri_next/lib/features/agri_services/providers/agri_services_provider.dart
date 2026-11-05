import 'package:uuid/uuid.dart';
import '../../../core/providers/base_provider.dart';
import '../../../services/supabase_service.dart';
import '../models/agri_service_model.dart';
import '../models/service_booking_model.dart';
import '../models/service_filter_model.dart';
import '../repositories/agri_services_repository.dart';

class AgriServicesProvider extends BaseProvider {
  final AgriServicesRepository _repository = AgriServicesRepository();

  List<AgriServiceModel> _services = [];
  List<AgriServiceModel> _myServices = [];
  List<ServiceBookingModel> _myBookings = [];
  ServiceFilterModel _filters = const ServiceFilterModel();
  String? _successMessage;

  late final String _sessionUserId;

  List<AgriServiceModel> get services => _services;
  List<AgriServiceModel> get myServices => _myServices;
  List<ServiceBookingModel> get myBookings => _myBookings;
  ServiceFilterModel get filters => _filters;
  String? get successMessage => _successMessage;

  String get currentUserId {
    final authId = SupabaseService.instance.currentUserId;
    if (authId != null && authId.isNotEmpty) return authId;
    return _sessionUserId;
  }

  // Analytics Metrics
  int get totalActiveCount => _services.where((s) => s.isActive).length;

  int get verifiedProvidersCount =>
      _services.where((s) => s.verified).length;

  int get totalBookingsCompleted => _services.fold<int>(
      0, (sum, s) => sum + s.bookingsCount);

  AgriServicesProvider() {
    _sessionUserId = 'provider-${const Uuid().v4().substring(0, 8)}';
    loadServices();
  }

  /// Load directory services
  Future<void> loadServices({bool refresh = false}) async {
    await executeWithLoading<void>(() async {
      _services = await _repository.fetchServices(filters: _filters);
      await loadMyServices(notify: false);
      await loadMyBookings(notify: false);
      notifyListeners();
    }, errorMessage: 'Failed to load agricultural services');
  }

  /// Load user's personal listed services
  Future<void> loadMyServices({bool notify = true}) async {
    try {
      _myServices = await _repository.fetchProviderServices(currentUserId);
      if (notify) notifyListeners();
    } catch (_) {
      // Handled silently
    }
  }

  /// Load bookings requested by or assigned to current user
  Future<void> loadMyBookings({bool notify = true}) async {
    try {
      _myBookings = await _repository.fetchFarmerBookings(currentUserId);
      if (notify) notifyListeners();
    } catch (_) {
      // Handled silently
    }
  }

  /// Filter operations
  void updateFilters(ServiceFilterModel newFilters) {
    _filters = newFilters;
    notifyListeners();
    loadServices();
  }

  void setCategory(String category) {
    if (_filters.category == category) return;
    _filters = _filters.copyWith(category: category);
    notifyListeners();
    loadServices();
  }

  void setSearchQuery(String query) {
    _filters = _filters.copyWith(searchQuery: query);
    notifyListeners();
    loadServices();
  }

  void resetFilters() {
    _filters = const ServiceFilterModel();
    notifyListeners();
    loadServices();
  }

  /// List a new farm service / equipment
  Future<bool> createService({
    required String title,
    required String description,
    required String category,
    required String equipmentModel,
    required double priceRate,
    required String priceRange,
    required String priceUnit,
    required String availability,
    required String region,
    required String state,
    required String district,
    String? providerName,
    String? providerPhone,
    String? providerImage,
    List<String> serviceImages = const [],
    required bool negotiable,
    bool verified = true,
    List<String> specialTags = const [],
  }) async {
    final result = await executeWithLoading<bool>(() async {
      final now = DateTime.now();
      final newService = AgriServiceModel(
        id: const Uuid().v4(),
        providerId: currentUserId,
        title: title.trim(),
        description: description.trim(),
        category: category,
        equipmentModel: equipmentModel.trim(),
        priceRate: priceRate,
        priceRange: priceRange.trim().isNotEmpty
            ? priceRange.trim()
            : '₹${priceRate.toStringAsFixed(0)} / $priceUnit',
        priceUnit: priceUnit,
        availability: availability,
        region: region.trim(),
        state: state.trim(),
        district: district.trim(),
        providerName: providerName?.trim().isNotEmpty == true
            ? providerName!.trim()
            : 'Certified Agri Service Partner',
        providerPhone: providerPhone?.trim() ?? '+91 98765 43210',
        providerImage: providerImage,
        serviceImages: serviceImages,
        negotiable: negotiable,
        verified: verified,
        rating: 4.9,
        reviewsCount: 1,
        bookingsCount: 0,
        specialTags: specialTags,
        status: 'active',
        createdAt: now,
        updatedAt: now,
      );

      final created = await _repository.createService(newService);

      _services.insert(0, created);
      _myServices.insert(0, created);
      _successMessage = 'Service equipment listed successfully!';
      notifyListeners();
      return true;
    }, errorMessage: 'Failed to list agricultural service');

    return result ?? false;
  }

  /// Book a service / request machinery
  Future<bool> bookService({
    required String serviceId,
    required String farmerName,
    required String farmerPhone,
    required String farmerLocation,
    required DateTime bookingDate,
    required double areaOrHours,
    String unit = 'Acres',
    required double estimatedCost,
    String notes = '',
    String? serviceTitle,
    String? serviceCategory,
  }) async {
    final result = await executeWithLoading<bool>(() async {
      final booking = ServiceBookingModel(
        id: const Uuid().v4(),
        serviceId: serviceId,
        farmerId: currentUserId,
        farmerName: farmerName.trim(),
        farmerPhone: farmerPhone.trim(),
        farmerLocation: farmerLocation.trim(),
        bookingDate: bookingDate,
        areaOrHours: areaOrHours,
        unit: unit,
        estimatedCost: estimatedCost,
        notes: notes.trim(),
        status: 'pending',
        serviceTitle: serviceTitle,
        serviceCategory: serviceCategory,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final created = await _repository.createBooking(booking);
      _myBookings.insert(0, created);

      // Increment service bookings count
      final idx = _services.indexWhere((s) => s.id == serviceId);
      if (idx >= 0) {
        final cur = _services[idx];
        _services[idx] =
            cur.copyWith(bookingsCount: cur.bookingsCount + 1);
      }

      _successMessage = 'Service reservation requested successfully!';
      notifyListeners();
      return true;
    }, errorMessage: 'Failed to book service');

    return result ?? false;
  }

  /// Update booking status (confirmed, completed, cancelled)
  Future<bool> updateBookingStatus(String bookingId, String newStatus) async {
    final success = await _repository.updateBookingStatus(bookingId, newStatus);
    if (success) {
      final idx = _myBookings.indexWhere((b) => b.id == bookingId);
      if (idx >= 0) {
        _myBookings[idx] =
            _myBookings[idx].copyWith(status: newStatus);
        notifyListeners();
      }
    }
    return success;
  }

  /// Update service status (active, busy, maintenance, paused)
  Future<bool> updateServiceStatus(String serviceId, String newStatus) async {
    final success = await _repository.updateServiceStatus(serviceId, newStatus);
    if (success) {
      final idx = _services.indexWhere((s) => s.id == serviceId);
      if (idx >= 0) {
        _services[idx] =
            _services[idx].copyWith(status: newStatus);
      }
      final myIdx = _myServices.indexWhere((s) => s.id == serviceId);
      if (myIdx >= 0) {
        _myServices[myIdx] =
            _myServices[myIdx].copyWith(status: newStatus);
      }
      notifyListeners();
    }
    return success;
  }
}
