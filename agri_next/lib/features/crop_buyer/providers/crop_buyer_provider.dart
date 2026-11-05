import 'package:uuid/uuid.dart';
import '../../../core/providers/base_provider.dart';
import '../../../services/supabase_service.dart';
import '../models/buyer_filter_model.dart';
import '../models/buyer_offer_model.dart';
import '../models/buyer_requirement_model.dart';
import '../repositories/crop_buyer_repository.dart';

class CropBuyerProvider extends BaseProvider {
  final CropBuyerRepository _repository = CropBuyerRepository();

  List<BuyerRequirementModel> _requirements = [];
  List<BuyerRequirementModel> _myRequirements = [];
  BuyerFilterModel _filters = const BuyerFilterModel();
  String? _successMessage;

  // Session ID for testing / demo offline usage
  late final String _sessionBuyerId;

  List<BuyerRequirementModel> get requirements => _requirements;
  List<BuyerRequirementModel> get myRequirements => _myRequirements;
  BuyerFilterModel get filters => _filters;
  String? get successMessage => _successMessage;

  String get currentBuyerId {
    final authId = SupabaseService.instance.currentUserId;
    if (authId != null && authId.isNotEmpty) return authId;
    return _sessionBuyerId;
  }

  // Real-time market analytics
  int get totalOpenCount =>
      _requirements.where((r) => r.isOpen || r.isInNegotiation).length;

  int get urgentDemandsCount =>
      _requirements.where((r) => r.isOpen && r.isUrgent).length;

  double get totalDemandQuantity => _requirements
      .where((r) => r.isOpen || r.isInNegotiation)
      .fold<double>(0.0, (sum, item) => sum + item.quantity);

  double get totalDemandBudget => _requirements
      .where((r) => r.isOpen || r.isInNegotiation)
      .fold<double>(0.0, (sum, item) => sum + item.estimatedBudgetMax);

  int get activeBuyersCount {
    final buyers = _requirements
        .where((r) => r.isOpen || r.isInNegotiation)
        .map((r) => r.buyerName)
        .toSet();
    return buyers.length;
  }

  int get myOpenCount => _myRequirements.where((r) => r.isOpen).length;
  int get myNegotiationCount =>
      _myRequirements.where((r) => r.isInNegotiation).length;

  CropBuyerProvider() {
    _sessionBuyerId = 'buyer-${const Uuid().v4().substring(0, 8)}';
    loadBuyerDemands();
  }

  /// Load live buyer wholesale demands
  Future<void> loadBuyerDemands({bool refresh = false}) async {
    await executeWithLoading<void>(() async {
      _requirements =
          await _repository.fetchBuyerRequirements(filters: _filters);
      await loadMyRequirements(notify: false);
      notifyListeners();
    }, errorMessage: 'Failed to load wholesale crop demands');
  }

  /// Load user's personal posted requirements
  Future<void> loadMyRequirements({bool notify = true}) async {
    try {
      _myRequirements =
          await _repository.fetchBuyerPersonalRequirements(currentBuyerId);
      if (notify) notifyListeners();
    } catch (_) {
      // Handled silently
    }
  }

  /// Update active filters
  void updateFilters(BuyerFilterModel newFilters) {
    _filters = newFilters;
    notifyListeners();
    loadBuyerDemands();
  }

  void setCategory(String category) {
    if (_filters.category == category) return;
    _filters = _filters.copyWith(category: category);
    notifyListeners();
    loadBuyerDemands();
  }

  void setSearchQuery(String query) {
    _filters = _filters.copyWith(searchQuery: query);
    notifyListeners();
    loadBuyerDemands();
  }

  void setSorting(String sortBy) {
    _filters = _filters.copyWith(sortBy: sortBy);
    notifyListeners();
    loadBuyerDemands();
  }

  void resetFilters() {
    _filters = const BuyerFilterModel();
    notifyListeners();
    loadBuyerDemands();
  }

  /// Post a new wholesale demand requirement
  Future<bool> postRequirement({
    required String cropName,
    required String category,
    required String variety,
    required double quantity,
    required double priceMin,
    required double priceMax,
    required String priceUnit,
    required String timeline,
    required String qualityGrade,
    required String deliveryLocation,
    required String deliveryState,
    required String deliveryDistrict,
    String? buyerName,
    String? buyerPhone,
    String? buyerOrganization,
    String? buyerImage,
    required String paymentTerms,
    required bool isOrganicOnly,
    required String description,
    bool verified = false,
  }) async {
    final result = await executeWithLoading<bool>(() async {
      final now = DateTime.now();
      final newRequirement = BuyerRequirementModel(
        id: const Uuid().v4(),
        buyerId: currentBuyerId,
        cropName: cropName.trim(),
        category: category,
        variety: variety.trim(),
        quantity: quantity,
        priceMin: priceMin,
        priceMax: priceMax,
        priceUnit: priceUnit,
        timeline: timeline,
        qualityGrade: qualityGrade,
        deliveryLocation: deliveryLocation.trim(),
        deliveryState: deliveryState.trim(),
        deliveryDistrict: deliveryDistrict.trim(),
        buyerName: buyerName?.trim().isNotEmpty == true
            ? buyerName!.trim()
            : 'Wholesale Trade Buyer',
        buyerPhone: buyerPhone?.trim() ?? '+91 98765 43210',
        buyerOrganization: buyerOrganization?.trim() ?? 'Agri-Business Corp',
        buyerImage: buyerImage,
        paymentTerms: paymentTerms,
        isOrganicOnly: isOrganicOnly,
        description: description.trim(),
        verified: verified,
        status: 'open',
        offersCount: 0,
        createdAt: now,
        updatedAt: now,
      );

      final created = await _repository.createRequirement(newRequirement);

      _requirements.insert(0, created);
      _myRequirements.insert(0, created);
      _successMessage = 'Crop demand posted successfully!';
      notifyListeners();
      return true;
    }, errorMessage: 'Failed to post crop demand');

    return result ?? false;
  }

  /// Submit a farmer quotation / offer against a buyer requirement
  Future<bool> submitOffer({
    required String requirementId,
    required String farmerName,
    required String farmerPhone,
    required String farmerLocation,
    required double offeredPrice,
    required double offeredQuantity,
    String priceUnit = 'Quintal',
    String notes = '',
  }) async {
    final result = await executeWithLoading<bool>(() async {
      final offer = BuyerOfferModel(
        id: const Uuid().v4(),
        requirementId: requirementId,
        farmerId: SupabaseService.instance.currentUserId ?? 'farmer-${const Uuid().v4().substring(0, 6)}',
        farmerName: farmerName.trim(),
        farmerPhone: farmerPhone.trim(),
        farmerLocation: farmerLocation.trim(),
        offeredPrice: offeredPrice,
        offeredQuantity: offeredQuantity,
        priceUnit: priceUnit,
        notes: notes.trim(),
        status: 'pending',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await _repository.submitOffer(offer);

      // Increment local requirement offers count
      final idx = _requirements.indexWhere((r) => r.id == requirementId);
      if (idx >= 0) {
        final current = _requirements[idx];
        _requirements[idx] =
            current.copyWith(offersCount: current.offersCount + 1);
      }

      _successMessage = 'Offer submitted directly to buyer!';
      notifyListeners();
      return true;
    }, errorMessage: 'Failed to submit quotation offer');

    return result ?? false;
  }

  /// Fetch offers for a specific requirement
  Future<List<BuyerOfferModel>> getOffersForRequirement(
      String requirementId) async {
    return _repository.fetchOffersForRequirement(requirementId);
  }

  /// Update requirement status (e.g., fulfilled or in_negotiation)
  Future<bool> updateRequirementStatus(String id, String newStatus) async {
    final success = await _repository.updateRequirementStatus(id, newStatus);
    if (success) {
      final idx = _requirements.indexWhere((r) => r.id == id);
      if (idx >= 0) {
        _requirements[idx] =
            _requirements[idx].copyWith(status: newStatus);
      }
      final myIdx = _myRequirements.indexWhere((r) => r.id == id);
      if (myIdx >= 0) {
        _myRequirements[myIdx] =
            _myRequirements[myIdx].copyWith(status: newStatus);
      }
      notifyListeners();
    }
    return success;
  }

  /// Update offer status (accept, reject, counter)
  Future<bool> updateOfferStatus(String offerId, String newStatus) async {
    final success = await _repository.updateOfferStatus(offerId, newStatus);
    if (success) {
      notifyListeners();
    }
    return success;
  }
}
