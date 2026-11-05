import 'package:uuid/uuid.dart';
import '../../../core/providers/base_provider.dart';
import '../../../services/supabase_service.dart';
import '../models/crop_filter_model.dart';
import '../models/crop_listing_model.dart';
import '../repositories/crop_selling_repository.dart';

class CropSellingProvider extends BaseProvider {
  final CropSellingRepository _repository = CropSellingRepository();

  List<CropListingModel> _listings = [];
  List<CropListingModel> _myListings = [];
  CropFilterModel _filters = const CropFilterModel();
  String? _successMessage;

  // Session Farmer ID (persisted across app session)
  late final String _sessionFarmerId;

  List<CropListingModel> get listings => _listings;
  List<CropListingModel> get myListings => _myListings;
  CropFilterModel get filters => _filters;
  String? get successMessage => _successMessage;

  String get currentFarmerId {
    final authId = SupabaseService.instance.currentUserId;
    if (authId != null && authId.isNotEmpty) return authId;
    return _sessionFarmerId;
  }

  // Statistics
  int get totalActiveCount => _listings.where((l) => l.isActive).length;

  double get totalMarketQuantity => _listings
      .where((l) => l.isActive)
      .fold<double>(0.0, (sum, item) => sum + item.quantity);

  double get totalMarketValuation => _listings
      .where((l) => l.isActive)
      .fold<double>(0.0, (sum, item) => sum + item.totalEstimatedValue);

  int get myActiveCount => _myListings.where((l) => l.isActive).length;
  int get mySoldCount => _myListings.where((l) => l.isSold).length;

  CropSellingProvider() {
    _sessionFarmerId = 'farmer-${const Uuid().v4().substring(0, 8)}';
    loadMarketplace();
  }

  /// Load marketplace listings with current filters
  Future<void> loadMarketplace({bool refresh = false}) async {
    await executeWithLoading<void>(() async {
      _listings = await _repository.fetchMarketplaceListings(filters: _filters);
      await loadMyListings(notify: false);
      notifyListeners();
    }, errorMessage: 'Failed to load crop marketplace');
  }

  /// Load farmer's personal listings
  Future<void> loadMyListings({bool notify = true}) async {
    try {
      _myListings = await _repository.fetchFarmerListings(currentFarmerId);
      if (notify) notifyListeners();
    } catch (_) {
      // Handled silently
    }
  }

  /// Apply filter changes
  void updateFilters(CropFilterModel newFilters) {
    _filters = newFilters;
    notifyListeners();
    loadMarketplace();
  }

  void setCategory(String category) {
    if (_filters.category == category) return;
    _filters = _filters.copyWith(category: category);
    notifyListeners();
    loadMarketplace();
  }

  void setSearchQuery(String query) {
    _filters = _filters.copyWith(searchQuery: query);
    notifyListeners();
    loadMarketplace();
  }

  void resetFilters() {
    _filters = const CropFilterModel();
    notifyListeners();
    loadMarketplace();
  }

  /// Create and post a new crop listing for sale
  Future<bool> createCropListing({
    required String cropName,
    required String category,
    required String variety,
    required double quantity,
    required String qualityGrade,
    required double price,
    required String priceUnit,
    required String description,
    String? cropImage,
    String? cropVideo,
    required bool isBulkDiscount,
    required bool verified,
    required String locationState,
    required String locationDistrict,
    String? farmerName,
    String? farmerPhone,
  }) async {
    final result = await executeWithLoading<bool>(() async {
      final now = DateTime.now();
      final newListing = CropListingModel(
        id: const Uuid().v4(),
        farmerId: currentFarmerId,
        cropName: cropName.trim(),
        category: category,
        variety: variety.trim(),
        quantity: quantity,
        qualityGrade: qualityGrade,
        price: price,
        priceUnit: priceUnit,
        description: description.trim(),
        cropImage: cropImage,
        cropVideo: cropVideo,
        isBulkDiscount: isBulkDiscount,
        verified: verified,
        status: 'active',
        locationState: locationState.trim(),
        locationDistrict: locationDistrict.trim(),
        createdAt: now,
        updatedAt: now,
        farmerName: farmerName ?? 'Registered Farmer',
        farmerPhone: farmerPhone ?? '+91 98765 43210',
      );

      final created = await _repository.createListing(newListing);

      _listings.insert(0, created);
      _myListings.insert(0, created);
      _successMessage = 'Crop listing posted successfully!';
      notifyListeners();
      return true;
    }, errorMessage: 'Failed to post crop listing');

    return result ?? false;
  }

  /// Mark a crop listing as sold
  Future<bool> markListingAsSold(String listingId) async {
    final success = await _repository.updateListingStatus(listingId, 'sold');
    if (success) {
      _listings.removeWhere((item) => item.id == listingId);
      final myIdx = _myListings.indexWhere((item) => item.id == listingId);
      if (myIdx >= 0) {
        _myListings[myIdx] = _myListings[myIdx].copyWith(status: 'sold');
      }
      _successMessage = 'Listing marked as sold!';
      notifyListeners();
    }
    return success;
  }

  /// Delete a crop listing
  Future<bool> deleteCropListing(String listingId) async {
    final success = await _repository.deleteListing(listingId);
    if (success) {
      _listings.removeWhere((item) => item.id == listingId);
      _myListings.removeWhere((item) => item.id == listingId);
      _successMessage = 'Listing removed successfully.';
      notifyListeners();
    }
    return success;
  }

  void clearMessages() {
    _successMessage = null;
    clearError();
  }
}
