import 'dart:async';
import '../../../services/supabase_service.dart';
import '../../../widgets/logger.dart';
import '../models/buyer_filter_model.dart';
import '../models/buyer_offer_model.dart';
import '../models/buyer_requirement_model.dart';

class CropBuyerRepository {
  final SupabaseService _supabase = SupabaseService.instance;
  static const String _requirementsTable = 'buyer_requirements';
  static const String _offersTable = 'buyer_requirement_offers';

  // In-memory cache & offline fallback data
  final List<BuyerRequirementModel> _localRequirementsCache = [];
  final List<BuyerOfferModel> _localOffersCache = [];

  CropBuyerRepository() {
    _initLocalSeedData();
  }

  void _initLocalSeedData() {
    if (_localRequirementsCache.isNotEmpty) return;
    _localRequirementsCache.addAll(_defaultSeedRequirements);
    _localOffersCache.addAll(_defaultSeedOffers);
  }

  /// Fetch active buyer wholesale requirements with optional filters
  Future<List<BuyerRequirementModel>> fetchBuyerRequirements({
    BuyerFilterModel? filters,
  }) async {
    if (_supabase.isInitialized) {
      try {
        var query = _supabase.client
            .from(_requirementsTable)
            .select()
            .or('status.eq.open,status.eq.in_negotiation');

        if (filters != null) {
          if (filters.category != 'All' && filters.category.isNotEmpty) {
            query = query.eq('category', filters.category);
          }
          if (filters.state != null && filters.state != 'All') {
            query = query.eq('delivery_state', filters.state!);
          }
          if (filters.qualityGrade != null && filters.qualityGrade != 'All') {
            query = query.eq('quality_grade', filters.qualityGrade!);
          }
          if (filters.onlyOrganic) {
            query = query.eq('is_organic_only', true);
          }
          if (filters.onlyVerified) {
            query = query.eq('verified', true);
          }
        }

        final response = await query.order('created_at', ascending: false);
        final list = (response as List<dynamic>)
            .map((item) =>
                BuyerRequirementModel.fromJson(item as Map<String, dynamic>))
            .toList();

        if (list.isNotEmpty) {
          // Sync to cache
          for (final item in list) {
            final idx =
                _localRequirementsCache.indexWhere((c) => c.id == item.id);
            if (idx >= 0) {
              _localRequirementsCache[idx] = item;
            } else {
              _localRequirementsCache.add(item);
            }
          }
          return _applyClientFilters(list, filters);
        }
      } catch (e) {
        logW('Supabase fetch buyer requirements failed, using local cache: $e');
      }
    }

    // Offline / Demo Fallback
    final openList = _localRequirementsCache
        .where((r) => r.isOpen || r.isInNegotiation)
        .toList();
    return _applyClientFilters(openList, filters);
  }

  /// Fetch requirements posted by a specific buyer
  Future<List<BuyerRequirementModel>> fetchBuyerPersonalRequirements(
      String buyerId) async {
    if (_supabase.isInitialized && buyerId.isNotEmpty) {
      try {
        final response = await _supabase.client
            .from(_requirementsTable)
            .select()
            .eq('buyer_id', buyerId)
            .order('created_at', ascending: false);

        final list = (response as List<dynamic>)
            .map((item) =>
                BuyerRequirementModel.fromJson(item as Map<String, dynamic>))
            .toList();

        if (list.isNotEmpty) return list;
      } catch (e) {
        logW('Supabase fetch personal buyer requirements failed: $e');
      }
    }

    return _localRequirementsCache
        .where((r) => r.buyerId == buyerId)
        .toList();
  }

  /// Create and post a new buyer requirement
  Future<BuyerRequirementModel> createRequirement(
      BuyerRequirementModel requirement) async {
    if (_supabase.isInitialized) {
      try {
        final insertData = requirement.toJson();
        final response = await _supabase.client
            .from(_requirementsTable)
            .insert(insertData)
            .select()
            .single();

        final created = BuyerRequirementModel.fromJson(response);
        _localRequirementsCache.insert(0, created);
        return created;
      } catch (e) {
        logE('Failed to insert buyer requirement to Supabase: $e');
      }
    }

    // Offline / Local save
    _localRequirementsCache.insert(0, requirement);
    return requirement;
  }

  /// Update requirement status (e.g., mark fulfilled or closed)
  Future<bool> updateRequirementStatus(String id, String newStatus) async {
    final idx = _localRequirementsCache.indexWhere((r) => r.id == id);
    if (idx >= 0) {
      _localRequirementsCache[idx] =
          _localRequirementsCache[idx].copyWith(status: newStatus);
    }

    if (_supabase.isInitialized) {
      try {
        await _supabase.client
            .from(_requirementsTable)
            .update({'status': newStatus, 'updated_at': DateTime.now().toIso8601String()})
            .eq('id', id);
        return true;
      } catch (e) {
        logW('Failed to update requirement status in Supabase: $e');
      }
    }
    return true;
  }

  /// Fetch offers / bids submitted against a requirement
  Future<List<BuyerOfferModel>> fetchOffersForRequirement(
      String requirementId) async {
    if (_supabase.isInitialized) {
      try {
        final response = await _supabase.client
            .from(_offersTable)
            .select()
            .eq('requirement_id', requirementId)
            .order('created_at', ascending: false);

        final list = (response as List<dynamic>)
            .map((item) =>
                BuyerOfferModel.fromJson(item as Map<String, dynamic>))
            .toList();

        if (list.isNotEmpty) return list;
      } catch (e) {
        logW('Failed to fetch requirement offers from Supabase: $e');
      }
    }

    return _localOffersCache
        .where((o) => o.requirementId == requirementId)
        .toList();
  }

  /// Submit a farmer quotation / offer
  Future<BuyerOfferModel> submitOffer(BuyerOfferModel offer) async {
    if (_supabase.isInitialized) {
      try {
        final insertData = offer.toJson();
        final response = await _supabase.client
            .from(_offersTable)
            .insert(insertData)
            .select()
            .single();

        final created = BuyerOfferModel.fromJson(response);
        _localOffersCache.insert(0, created);

        // Update offers count in requirement
        _incrementRequirementOffersCount(offer.requirementId);
        return created;
      } catch (e) {
        logE('Failed to submit offer to Supabase: $e');
      }
    }

    _localOffersCache.insert(0, offer);
    _incrementRequirementOffersCount(offer.requirementId);
    return offer;
  }

  /// Update offer status (accept, reject, counter)
  Future<bool> updateOfferStatus(String offerId, String newStatus) async {
    final idx = _localOffersCache.indexWhere((o) => o.id == offerId);
    if (idx >= 0) {
      _localOffersCache[idx] =
          _localOffersCache[idx].copyWith(status: newStatus);
    }

    if (_supabase.isInitialized) {
      try {
        await _supabase.client
            .from(_offersTable)
            .update({'status': newStatus, 'updated_at': DateTime.now().toIso8601String()})
            .eq('id', offerId);
        return true;
      } catch (e) {
        logW('Failed to update offer status in Supabase: $e');
      }
    }
    return true;
  }

  void _incrementRequirementOffersCount(String requirementId) {
    final idx =
        _localRequirementsCache.indexWhere((r) => r.id == requirementId);
    if (idx >= 0) {
      final cur = _localRequirementsCache[idx];
      _localRequirementsCache[idx] =
          cur.copyWith(offersCount: cur.offersCount + 1);
    }
  }

  List<BuyerRequirementModel> _applyClientFilters(
    List<BuyerRequirementModel> items,
    BuyerFilterModel? filters,
  ) {
    if (filters == null) return items;

    var filtered = items.where((item) {
      // Category
      if (filters.category != 'All' &&
          filters.category.isNotEmpty &&
          item.category != filters.category) {
        return false;
      }

      // State
      if (filters.state != null &&
          filters.state != 'All' &&
          item.deliveryState.isNotEmpty &&
          item.deliveryState != filters.state) {
        return false;
      }

      // Quality Grade
      if (filters.qualityGrade != null &&
          filters.qualityGrade != 'All' &&
          item.qualityGrade != filters.qualityGrade) {
        return false;
      }

      // Organic Only
      if (filters.onlyOrganic && !item.isOrganicOnly) {
        return false;
      }

      // Verified Only
      if (filters.onlyVerified && !item.verified) {
        return false;
      }

      // Price Filter
      if (filters.minPrice != null && item.priceMax < filters.minPrice!) {
        return false;
      }
      if (filters.maxPrice != null && item.priceMin > filters.maxPrice!) {
        return false;
      }

      // Search Query
      if (filters.searchQuery.isNotEmpty) {
        final q = filters.searchQuery.toLowerCase();
        final matchCrop = item.cropName.toLowerCase().contains(q);
        final matchVariety = item.variety.toLowerCase().contains(q);
        final matchLoc = item.deliveryLocation.toLowerCase().contains(q) ||
            item.deliveryState.toLowerCase().contains(q) ||
            item.deliveryDistrict.toLowerCase().contains(q);
        final matchBuyer = item.buyerName.toLowerCase().contains(q) ||
            item.buyerOrganization.toLowerCase().contains(q);
        if (!matchCrop && !matchVariety && !matchLoc && !matchBuyer) {
          return false;
        }
      }

      return true;
    }).toList();

    // Sorting
    switch (filters.sortBy) {
      case 'price_high':
        filtered.sort((a, b) => b.priceMax.compareTo(a.priceMax));
        break;
      case 'price_low':
        filtered.sort((a, b) => a.priceMin.compareTo(b.priceMin));
        break;
      case 'quantity_high':
        filtered.sort((a, b) => b.quantity.compareTo(a.quantity));
        break;
      case 'urgency':
        filtered.sort((a, b) => (b.isUrgent ? 1 : 0).compareTo(a.isUrgent ? 1 : 0));
        break;
      case 'newest':
      default:
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
    }

    return filtered;
  }

  // ------------------------------------------------------------
  // Default Seed Data for Rich Immediate Demo & Offline Resiliency
  // ------------------------------------------------------------
  static final List<BuyerRequirementModel> _defaultSeedRequirements = [
    BuyerRequirementModel(
      id: 'req-001-basmati-export',
      buyerId: 'buyer-punjab-exporters',
      cropName: 'Basmati Rice (धान / 1121 बासमती)',
      category: 'Grains',
      variety: 'Pusa 1121 Extra Long (Max Moisture 12%)',
      quantity: 1500.0,
      priceMin: 3900.0,
      priceMax: 4300.0,
      priceUnit: 'Quintal',
      timeline: 'Immediate (1-3 Days)',
      qualityGrade: 'Export Quality',
      deliveryLocation: 'Amritsar Port Inland Warehouse, Punjab',
      deliveryState: 'Punjab',
      deliveryDistrict: 'Amritsar',
      buyerName: 'Vikramjit Singh',
      buyerPhone: '+91 98140 22891',
      buyerOrganization: 'Golden Grain Agro Exports Ltd',
      buyerImage:
          'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=400&q=80',
      paymentTerms: '20% Advance + 80% on Weighment',
      isOrganicOnly: false,
      description:
          'Urgent procurement of Grade A Extra Long Grain 1121 Basmati paddy for Gulf export consignment. Moisture strictly under 12%, zero discoloration. Immediate RTGS payment on unloading.',
      verified: true,
      status: 'open',
      offersCount: 3,
      createdAt: DateTime.now().subtract(const Duration(hours: 3)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 3)),
    ),
    BuyerRequirementModel(
      id: 'req-002-sharbati-wheat',
      buyerId: 'buyer-mp-roller-mills',
      cropName: 'Sharbati Wheat (शरबती गेहूं)',
      category: 'Grains',
      variety: 'C-306 Golden Amber Grain',
      quantity: 3000.0,
      priceMin: 2850.0,
      priceMax: 3200.0,
      priceUnit: 'Quintal',
      timeline: 'Within 7 Days',
      qualityGrade: 'Grade A Premium',
      deliveryLocation: 'Industrial Area Phase 2, Mandideep, Bhopal',
      deliveryState: 'Madhya Pradesh',
      deliveryDistrict: 'Bhopal',
      buyerName: 'Rajesh Agrawal',
      buyerPhone: '+91 94251 77203',
      buyerOrganization: 'Annapurna Roller Flour Mills Pvt Ltd',
      buyerImage:
          'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?auto=format&fit=crop&w=400&q=80',
      paymentTerms: '100% Immediate on Delivery',
      isOrganicOnly: true,
      description:
          'Looking for high-protein Sharbati Wheat for packaged premium chakki atta. Cleaned, machine-sorted with zero dust or weevils. Farmer clusters with organic certification preferred.',
      verified: true,
      status: 'open',
      offersCount: 5,
      createdAt: DateTime.now().subtract(const Duration(hours: 8)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 8)),
    ),
    BuyerRequirementModel(
      id: 'req-003-mustard-seeds',
      buyerId: 'buyer-rajasthan-solvent',
      cropName: 'Mustard Seeds (काली / पीली सरसों)',
      category: 'Oilseeds',
      variety: 'Pusa Bold High Oil Content (> 42%)',
      quantity: 1000.0,
      priceMin: 5400.0,
      priceMax: 5900.0,
      priceUnit: 'Quintal',
      timeline: 'Within 7 Days',
      qualityGrade: 'Mill / Processing Grade',
      deliveryLocation: 'Alwar Agro Park Yard 4, Rajasthan',
      deliveryState: 'Rajasthan',
      deliveryDistrict: 'Alwar',
      buyerName: 'Mahendra Choudhary',
      buyerPhone: '+91 97843 11984',
      buyerOrganization: 'Marwar Edible Oils & Expellers',
      buyerImage:
          'https://images.unsplash.com/photo-1472099645785-5658abf4ff4e?auto=format&fit=crop&w=400&q=80',
      paymentTerms: 'Mandi Escrow / Digital Transfer',
      isOrganicOnly: false,
      description:
          'Procuring mustard seeds directly from farmers and FPOs. Must have high pungency and oil content verified at our on-site lab. Spot gate passes issued.',
      verified: true,
      status: 'in_negotiation',
      offersCount: 7,
      createdAt: DateTime.now().subtract(const Duration(days: 1, hours: 2)),
      updatedAt: DateTime.now().subtract(const Duration(days: 1, hours: 2)),
    ),
    BuyerRequirementModel(
      id: 'req-004-cotton-bales',
      buyerId: 'buyer-gujarat-textiles',
      cropName: 'Raw Cotton (कपास / रुई Shankar-6)',
      category: 'Cash Crops',
      variety: 'Shankar-6 29mm+ Staple Strength',
      quantity: 800.0,
      priceMin: 7300.0,
      priceMax: 7850.0,
      priceUnit: 'Quintal',
      timeline: 'Immediate (1-3 Days)',
      qualityGrade: 'Grade A Premium',
      deliveryLocation: 'Kadi Cotton Ginning Hub, Mehsana, Gujarat',
      deliveryState: 'Gujarat',
      deliveryDistrict: 'Mehsana',
      buyerName: 'Jayeshbhai Patel',
      buyerPhone: '+91 98250 84732',
      buyerOrganization: 'Somnath Spinning & Ginning Mills',
      buyerImage:
          'https://images.unsplash.com/photo-1519085360753-af0119f7cbe7?auto=format&fit=crop&w=400&q=80',
      paymentTerms: 'Same-Day Cash on Farm-Gate',
      isOrganicOnly: false,
      description:
          'Direct farm gate pickup available for bulk quantities above 50 Quintals. Trash content below 3%, moisture below 8%. Instant weighing and digital cash settlement.',
      verified: true,
      status: 'open',
      offersCount: 2,
      createdAt: DateTime.now().subtract(const Duration(days: 1, hours: 14)),
      updatedAt: DateTime.now().subtract(const Duration(days: 1, hours: 14)),
    ),
    BuyerRequirementModel(
      id: 'req-005-red-onion',
      buyerId: 'buyer-maharashtra-export',
      cropName: 'Red Onion (नासिक लाल प्याज 55mm+)',
      category: 'Vegetables',
      variety: 'Garwa / Bold Size 55mm to 65mm',
      quantity: 600.0,
      priceMin: 2100.0,
      priceMax: 2600.0,
      priceUnit: 'Quintal',
      timeline: 'Immediate (1-3 Days)',
      qualityGrade: 'Export Quality',
      deliveryLocation: 'Lasalgaon Packhouse, Nashik, Maharashtra',
      deliveryState: 'Maharashtra',
      deliveryDistrict: 'Nashik',
      buyerName: 'Nitin Deshmukh',
      buyerPhone: '+91 98902 44318',
      buyerOrganization: 'Sahyadri Fresh Vegetable Exporters',
      buyerImage:
          'https://images.unsplash.com/photo-1560250097-0b93528c311a?auto=format&fit=crop&w=400&q=80',
      paymentTerms: '100% Immediate on Delivery',
      isOrganicOnly: false,
      description:
          'Dry, double-skin red onions required for container loading to Southeast Asia. Rotten/sprouted bulbs rejected. Mesh bags (25kg or 50kg) packing accepted.',
      verified: true,
      status: 'open',
      offersCount: 4,
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
      updatedAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
    BuyerRequirementModel(
      id: 'req-006-soybean-bulk',
      buyerId: 'buyer-indore-feeds',
      cropName: 'Yellow Soybean (सोयाबीन JS-9560)',
      category: 'Oilseeds',
      variety: 'JS-9560 / Machine Cleaned Grade 1',
      quantity: 2000.0,
      priceMin: 4600.0,
      priceMax: 4950.0,
      priceUnit: 'Quintal',
      timeline: 'Within 15 Days',
      qualityGrade: 'Standard Commercial',
      deliveryLocation: 'Sanwer Road Industrial Area, Indore, MP',
      deliveryState: 'Madhya Pradesh',
      deliveryDistrict: 'Indore',
      buyerName: 'Alok Khandelwal',
      buyerPhone: '+91 98260 39821',
      buyerOrganization: 'Malwa Soya Proteins Ltd',
      buyerImage:
          'https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=400&q=80',
      paymentTerms: '20% Advance + 80% on Unloading',
      isOrganicOnly: false,
      description:
          'Continuous supply requirement for solvent extraction and de-oiled cake production. Unloading within 4 hours at plant gates. Bulk tippers welcome.',
      verified: false,
      status: 'open',
      offersCount: 6,
      createdAt: DateTime.now().subtract(const Duration(days: 3)),
      updatedAt: DateTime.now().subtract(const Duration(days: 3)),
    ),
  ];

  static final List<BuyerOfferModel> _defaultSeedOffers = [
    BuyerOfferModel(
      id: 'offer-101',
      requirementId: 'req-001-basmati-export',
      farmerId: 'farmer-karnal-01',
      farmerName: 'Gurpreet Singh Dhillon',
      farmerPhone: '+91 94160 33411',
      farmerLocation: 'Karnal, Haryana',
      offeredPrice: 4150.0,
      offeredQuantity: 500.0,
      priceUnit: 'Quintal',
      notes:
          'We have 500 Quintals ready harvested Pusa 1121 with 11.5% moisture tested. Can deliver via 25-tonne multi-axle trailers directly to Amritsar.',
      status: 'pending',
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
    BuyerOfferModel(
      id: 'offer-102',
      requirementId: 'req-001-basmati-export',
      farmerId: 'farmer-tarn-taran',
      farmerName: 'Balwinder Singh',
      farmerPhone: '+91 98721 88902',
      farmerLocation: 'Tarn Taran, Punjab',
      offeredPrice: 4050.0,
      offeredQuantity: 700.0,
      priceUnit: 'Quintal',
      notes:
          'Nearby delivery. Ready stock in private godown. Moisture 12%. Ready for immediate dispatch.',
      status: 'accepted',
      createdAt: DateTime.now().subtract(const Duration(hours: 1)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 1)),
    ),
    BuyerOfferModel(
      id: 'offer-201',
      requirementId: 'req-002-sharbati-wheat',
      farmerId: 'farmer-sehore-cluster',
      farmerName: 'Rameshwar Patidar (FPO Lead)',
      farmerPhone: '+91 99264 55182',
      farmerLocation: 'Sehore, Madhya Pradesh',
      offeredPrice: 3050.0,
      offeredQuantity: 1200.0,
      priceUnit: 'Quintal',
      notes:
          'Certified organic Sharbati C-306. Grown with zero chemical inputs. Full lab test certificates available.',
      status: 'pending',
      createdAt: DateTime.now().subtract(const Duration(hours: 4)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 4)),
    ),
  ];
}
