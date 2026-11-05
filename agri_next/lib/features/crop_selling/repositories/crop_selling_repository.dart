import 'dart:async';
import 'package:uuid/uuid.dart';
import '../../../services/supabase_service.dart';
import '../../../widgets/logger.dart';
import '../models/crop_filter_model.dart';
import '../models/crop_listing_model.dart';

class CropSellingRepository {
  final SupabaseService _supabase = SupabaseService.instance;
  static const String _tableName = 'farmer_listings';

  // In-memory cache & offline fallback listings
  final List<CropListingModel> _localCache = [];

  CropSellingRepository() {
    _initLocalSeedData();
  }

  void _initLocalSeedData() {
    if (_localCache.isNotEmpty) return;
    _localCache.addAll(_defaultSeedListings);
  }

  /// Fetch active listings from Supabase (or fallback to local data)
  Future<List<CropListingModel>> fetchMarketplaceListings({
    CropFilterModel? filters,
  }) async {
    if (_supabase.isInitialized) {
      try {
        var query = _supabase.client
            .from(_tableName)
            .select()
            .eq('status', 'active');

        if (filters != null) {
          if (filters.category != 'All' && filters.category.isNotEmpty) {
            query = query.eq('category', filters.category);
          }
          if (filters.state != null && filters.state != 'All') {
            query = query.eq('location_state', filters.state!);
          }
          if (filters.qualityGrade != null && filters.qualityGrade != 'All') {
            query = query.eq('quality_grade', filters.qualityGrade!);
          }
          if (filters.onlyVerified) {
            query = query.eq('verified', true);
          }
          if (filters.onlyBulkDiscount) {
            query = query.eq('is_bulk_discount', true);
          }
        }

        final response = await query.order('created_at', ascending: false);
        final list = (response as List<dynamic>)
            .map((item) => CropListingModel.fromJson(item as Map<String, dynamic>))
            .toList();

        if (list.isNotEmpty) {
          // Update local cache
          for (final item in list) {
            final idx = _localCache.indexWhere((c) => c.id == item.id);
            if (idx >= 0) {
              _localCache[idx] = item;
            } else {
              _localCache.add(item);
            }
          }
          return _applyClientFilters(list, filters);
        }
      } catch (e) {
        logW('Supabase fetch failed, falling back to local dataset: $e');
      }
    }

    // Offline / Demo Dataset Fallback
    final activeList = _localCache.where((c) => c.isActive).toList();
    return _applyClientFilters(activeList, filters);
  }

  /// Fetch farmer's own listings (both active and sold)
  Future<List<CropListingModel>> fetchFarmerListings(String farmerId) async {
    if (_supabase.isInitialized && farmerId.isNotEmpty) {
      try {
        final response = await _supabase.client
            .from(_tableName)
            .select()
            .eq('farmer_id', farmerId)
            .order('created_at', ascending: false);

        final list = (response as List<dynamic>)
            .map((item) => CropListingModel.fromJson(item as Map<String, dynamic>))
            .toList();

        if (list.isNotEmpty) return list;
      } catch (e) {
        logW('Failed to query user farmer listings from Supabase: $e');
      }
    }

    // Fallback: search in local cache by farmerId or return user-created items
    final userItems = _localCache.where((c) => c.farmerId == farmerId).toList();
    if (userItems.isNotEmpty) return userItems;

    // Return at least some demo listings marked for this session
    return _localCache.take(3).toList();
  }

  /// Create new crop listing
  Future<CropListingModel> createListing(CropListingModel listing) async {
    final generatedId = listing.id.isNotEmpty ? listing.id : const Uuid().v4();
    final newListing = listing.copyWith(id: generatedId);

    if (_supabase.isInitialized) {
      try {
        final insertData = newListing.toInsertMap();
        insertData['id'] = generatedId;

        final response = await _supabase.client
            .from(_tableName)
            .insert(insertData)
            .select()
            .single();

        final created = CropListingModel.fromJson(response);
        _localCache.insert(0, created);
        return created;
      } catch (e) {
        logE('Failed to insert listing into Supabase: $e');
      }
    }

    // Add to local cache for session persistence
    _localCache.insert(0, newListing);
    return newListing;
  }

  /// Update listing status (e.g. 'sold', 'active')
  Future<bool> updateListingStatus(String listingId, String status) async {
    // Update local cache
    final idx = _localCache.indexWhere((c) => c.id == listingId);
    if (idx >= 0) {
      _localCache[idx] = _localCache[idx].copyWith(status: status);
    }

    if (_supabase.isInitialized) {
      try {
        await _supabase.client
            .from(_tableName)
            .update({'status': status, 'updated_at': DateTime.now().toIso8601String()})
            .eq('id', listingId);
        return true;
      } catch (e) {
        logE('Failed to update status in Supabase: $e');
        return false;
      }
    }
    return true;
  }

  /// Delete listing
  Future<bool> deleteListing(String listingId) async {
    _localCache.removeWhere((c) => c.id == listingId);

    if (_supabase.isInitialized) {
      try {
        await _supabase.client.from(_tableName).delete().eq('id', listingId);
        return true;
      } catch (e) {
        logE('Failed to delete listing from Supabase: $e');
        return false;
      }
    }
    return true;
  }

  List<CropListingModel> _applyClientFilters(
    List<CropListingModel> items,
    CropFilterModel? filters,
  ) {
    if (filters == null) return items;

    var result = List<CropListingModel>.from(items);

    if (filters.category != 'All' && filters.category.isNotEmpty) {
      result = result
          .where((item) =>
              item.category.toLowerCase() == filters.category.toLowerCase())
          .toList();
    }

    if (filters.searchQuery.isNotEmpty) {
      final query = filters.searchQuery.toLowerCase();
      result = result
          .where((item) =>
              item.cropName.toLowerCase().contains(query) ||
              item.variety.toLowerCase().contains(query) ||
              item.locationDistrict.toLowerCase().contains(query) ||
              item.locationState.toLowerCase().contains(query) ||
              item.category.toLowerCase().contains(query))
          .toList();
    }

    if (filters.minPrice != null) {
      result = result.where((item) => item.price >= filters.minPrice!).toList();
    }

    if (filters.maxPrice != null) {
      result = result.where((item) => item.price <= filters.maxPrice!).toList();
    }

    if (filters.qualityGrade != null && filters.qualityGrade != 'All') {
      result = result
          .where((item) =>
              item.qualityGrade.toLowerCase() ==
              filters.qualityGrade!.toLowerCase())
          .toList();
    }

    if (filters.state != null && filters.state != 'All') {
      result = result
          .where((item) =>
              item.locationState.toLowerCase() == filters.state!.toLowerCase())
          .toList();
    }

    if (filters.onlyVerified) {
      result = result.where((item) => item.verified).toList();
    }

    if (filters.onlyBulkDiscount) {
      result = result.where((item) => item.isBulkDiscount).toList();
    }

    switch (filters.sortBy) {
      case CropSortOption.newest:
        result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case CropSortOption.priceLowToHigh:
        result.sort((a, b) => a.price.compareTo(b.price));
        break;
      case CropSortOption.priceHighToLow:
        result.sort((a, b) => b.price.compareTo(a.price));
        break;
      case CropSortOption.quantityHighToLow:
        result.sort((a, b) => b.quantity.compareTo(a.quantity));
        break;
    }

    return result;
  }

  // Realistic seed data matching Indian Mandis & Farms
  static final List<CropListingModel> _defaultSeedListings = [
    CropListingModel(
      id: 'crop-seed-01',
      farmerId: 'farmer-demo-01',
      cropName: 'Sharbati Golden Wheat',
      category: 'Grains',
      variety: 'C-306 Sharbati',
      quantity: 120.0,
      qualityGrade: 'Grade A Premium',
      price: 2750.0,
      priceUnit: 'Quintal',
      description:
          '100% Sun-dried, golden heavy grain Sharbati wheat harvested fresh from black soil. Moisture content < 10%. Ready for direct warehouse dispatch.',
      cropImage:
          'https://images.unsplash.com/photo-1574323347407-f5e1ad6d020b?auto=format&fit=crop&w=800&q=80',
      isBulkDiscount: true,
      verified: true,
      status: 'active',
      locationState: 'Madhya Pradesh',
      locationDistrict: 'Sehore',
      createdAt: DateTime.now().subtract(const Duration(hours: 3)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 3)),
      farmerName: 'Rameshwar Patidar',
      farmerPhone: '+91 98260 12345',
    ),
    CropListingModel(
      id: 'crop-seed-02',
      farmerId: 'farmer-demo-02',
      cropName: 'Basmati Rice 1121 Steam',
      category: 'Grains',
      variety: 'Pusa 1121 Extra Long',
      quantity: 250.0,
      qualityGrade: 'Export Quality',
      price: 4100.0,
      priceUnit: 'Quintal',
      description:
          'Average grain length 8.35mm. Aged 12 months for exceptional aroma and non-sticky cooking. Bulk trucks available with lab quality certificate.',
      cropImage:
          'https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=800&q=80',
      isBulkDiscount: true,
      verified: true,
      status: 'active',
      locationState: 'Haryana',
      locationDistrict: 'Karnal',
      createdAt: DateTime.now().subtract(const Duration(hours: 7)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 7)),
      farmerName: 'Gurpreet Singh',
      farmerPhone: '+91 98120 54321',
    ),
    CropListingModel(
      id: 'crop-seed-03',
      farmerId: 'farmer-demo-03',
      cropName: 'Fresh Desi Red Tomatoes',
      category: 'Vegetables',
      variety: 'Abhinav Hybrid Red',
      quantity: 80.0,
      qualityGrade: 'Standard',
      price: 1350.0,
      priceUnit: 'Quintal',
      description:
          'Freshly plucked early morning farm tomatoes. Firm, radiant red skin with extended shelf life of 6-8 days. Graded and packed in clean crates.',
      cropImage:
          'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?auto=format&fit=crop&w=800&q=80',
      isBulkDiscount: false,
      verified: true,
      status: 'active',
      locationState: 'Maharashtra',
      locationDistrict: 'Nashik',
      createdAt: DateTime.now().subtract(const Duration(hours: 12)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 12)),
      farmerName: 'Sachin Shinde',
      farmerPhone: '+91 94231 67890',
    ),
    CropListingModel(
      id: 'crop-seed-04',
      farmerId: 'farmer-demo-04',
      cropName: 'Certified Organic Soybean',
      category: 'Oilseeds',
      variety: 'JS-9560 High Protein',
      quantity: 180.0,
      qualityGrade: 'Organic Certified',
      price: 4450.0,
      priceUnit: 'Quintal',
      description:
          'Oil content > 19.5%, Protein > 40%. Zero chemical pesticides used. Certified by NPOP agency. Ideal for oil mills and tofu processing plants.',
      cropImage:
          'https://images.unsplash.com/photo-1599940824399-b87987ceb72a?auto=format&fit=crop&w=800&q=80',
      isBulkDiscount: true,
      verified: true,
      status: 'active',
      locationState: 'Madhya Pradesh',
      locationDistrict: 'Indore',
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      updatedAt: DateTime.now().subtract(const Duration(days: 1)),
      farmerName: 'Mukesh Choudhary',
      farmerPhone: '+91 98930 98765',
    ),
    CropListingModel(
      id: 'crop-seed-05',
      farmerId: 'farmer-demo-05',
      cropName: 'Bikaneri Bold Mustard',
      category: 'Oilseeds',
      variety: 'Pusa Bold Yellow',
      quantity: 95.0,
      qualityGrade: 'Grade A Premium',
      price: 5300.0,
      priceUnit: 'Quintal',
      description:
          'High pungency, oil recovery 42%+. Cleaned through modern air screen cleaner machine with less than 1% foreign matter.',
      cropImage:
          'https://images.unsplash.com/photo-1508747703725-719777637510?auto=format&fit=crop&w=800&q=80',
      isBulkDiscount: true,
      verified: false,
      status: 'active',
      locationState: 'Rajasthan',
      locationDistrict: 'Bikaner',
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
      updatedAt: DateTime.now().subtract(const Duration(days: 2)),
      farmerName: 'Kailash Meena',
      farmerPhone: '+91 94140 11223',
    ),
    CropListingModel(
      id: 'crop-seed-06',
      farmerId: 'farmer-demo-06',
      cropName: 'Shankar-6 Raw Cotton (Kapas)',
      category: 'Cash Crops',
      variety: 'Shankar-6 Long Staple',
      quantity: 300.0,
      qualityGrade: 'Export Quality',
      price: 7200.0,
      priceUnit: 'Quintal',
      description:
          'Staple length 28-29mm, Micronaire 3.8 to 4.2. Low trash content (< 3%), ginning ready from dry Saurashtra farm belt.',
      cropImage:
          'https://images.unsplash.com/photo-1606041008023-472dfb5e530f?auto=format&fit=crop&w=800&q=80',
      isBulkDiscount: true,
      verified: true,
      status: 'active',
      locationState: 'Gujarat',
      locationDistrict: 'Rajkot',
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
      updatedAt: DateTime.now().subtract(const Duration(days: 2)),
      farmerName: 'Bhavesh Patel',
      farmerPhone: '+91 98790 33445',
    ),
    CropListingModel(
      id: 'crop-seed-07',
      farmerId: 'farmer-demo-07',
      cropName: 'Fresh Jyoti Storage Potatoes',
      category: 'Vegetables',
      variety: 'Kufri Jyoti Large',
      quantity: 400.0,
      qualityGrade: 'Standard',
      price: 1180.0,
      priceUnit: 'Quintal',
      description:
          'Size 45mm+ table and chip quality potatoes. Cold storage maintained at 3-4°C. Free from blight and sugar formation.',
      cropImage:
          'https://images.unsplash.com/photo-1518977676601-b53f82aba655?auto=format&fit=crop&w=800&q=80',
      isBulkDiscount: true,
      verified: false,
      status: 'active',
      locationState: 'Uttar Pradesh',
      locationDistrict: 'Agra',
      createdAt: DateTime.now().subtract(const Duration(days: 3)),
      updatedAt: DateTime.now().subtract(const Duration(days: 3)),
      farmerName: 'Dharmendra Yadav',
      farmerPhone: '+91 97190 77889',
    ),
  ];
}
