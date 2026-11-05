import 'dart:async';
import '../../../services/supabase_service.dart';
import '../../../widgets/logger.dart';
import '../models/agri_service_model.dart';
import '../models/service_booking_model.dart';
import '../models/service_filter_model.dart';

class AgriServicesRepository {
  final SupabaseService _supabase = SupabaseService.instance;
  static const String _servicesTable = 'services';
  static const String _bookingsTable = 'service_bookings';

  // In-memory cache & offline fallback data
  final List<AgriServiceModel> _localServicesCache = [];
  final List<ServiceBookingModel> _localBookingsCache = [];

  AgriServicesRepository() {
    _initLocalSeedData();
  }

  void _initLocalSeedData() {
    if (_localServicesCache.isNotEmpty) return;
    _localServicesCache.addAll(_defaultSeedServices);
    _localBookingsCache.addAll(_defaultSeedBookings);
  }

  /// Fetch active services from Supabase or fallback to cache
  Future<List<AgriServiceModel>> fetchServices({
    ServiceFilterModel? filters,
  }) async {
    if (_supabase.isInitialized) {
      try {
        var query = _supabase.client
            .from(_servicesTable)
            .select()
            .or('status.eq.active,status.eq.busy');

        if (filters != null) {
          if (filters.category != 'All' && filters.category.isNotEmpty) {
            query = query.eq('category', filters.category);
          }
          if (filters.state != null && filters.state != 'All') {
            query = query.eq('state', filters.state!);
          }
          if (filters.onlyVerified) {
            query = query.eq('verified', true);
          }
        }

        final response = await query.order('created_at', ascending: false);
        final list = (response as List<dynamic>)
            .map((item) =>
                AgriServiceModel.fromJson(item as Map<String, dynamic>))
            .toList();

        if (list.isNotEmpty) {
          for (final item in list) {
            final idx =
                _localServicesCache.indexWhere((c) => c.id == item.id);
            if (idx >= 0) {
              _localServicesCache[idx] = item;
            } else {
              _localServicesCache.add(item);
            }
          }
          return _applyClientFilters(list, filters);
        }
      } catch (e) {
        logW('Supabase fetch services failed, using local cache: $e');
      }
    }

    // Offline / Demo Fallback
    final activeList =
        _localServicesCache.where((s) => s.isActive || s.isBusy).toList();
    return _applyClientFilters(activeList, filters);
  }

  /// Fetch personal services listed by a specific provider
  Future<List<AgriServiceModel>> fetchProviderServices(
      String providerId) async {
    if (_supabase.isInitialized && providerId.isNotEmpty) {
      try {
        final response = await _supabase.client
            .from(_servicesTable)
            .select()
            .eq('provider_id', providerId)
            .order('created_at', ascending: false);

        final list = (response as List<dynamic>)
            .map((item) =>
                AgriServiceModel.fromJson(item as Map<String, dynamic>))
            .toList();

        if (list.isNotEmpty) return list;
      } catch (e) {
        logW('Supabase fetch personal services failed: $e');
      }
    }

    return _localServicesCache
        .where((s) => s.providerId == providerId)
        .toList();
  }

  /// Create and list a new service / machinery rental
  Future<AgriServiceModel> createService(AgriServiceModel service) async {
    if (_supabase.isInitialized) {
      try {
        final insertData = service.toJson();
        final response = await _supabase.client
            .from(_servicesTable)
            .insert(insertData)
            .select()
            .single();

        final created = AgriServiceModel.fromJson(response);
        _localServicesCache.insert(0, created);
        return created;
      } catch (e) {
        logE('Failed to insert service to Supabase: $e');
      }
    }

    _localServicesCache.insert(0, service);
    return service;
  }

  /// Update service status (active, busy, maintenance, paused)
  Future<bool> updateServiceStatus(String id, String newStatus) async {
    final idx = _localServicesCache.indexWhere((s) => s.id == id);
    if (idx >= 0) {
      _localServicesCache[idx] =
          _localServicesCache[idx].copyWith(status: newStatus);
    }

    if (_supabase.isInitialized) {
      try {
        await _supabase.client
            .from(_servicesTable)
            .update({'status': newStatus, 'updated_at': DateTime.now().toIso8601String()})
            .eq('id', id);
        return true;
      } catch (e) {
        logW('Failed to update service status in Supabase: $e');
      }
    }
    return true;
  }

  /// Fetch bookings / reservations for a service
  Future<List<ServiceBookingModel>> fetchBookingsForService(
      String serviceId) async {
    if (_supabase.isInitialized) {
      try {
        final response = await _supabase.client
            .from(_bookingsTable)
            .select()
            .eq('service_id', serviceId)
            .order('created_at', ascending: false);

        final list = (response as List<dynamic>)
            .map((item) =>
                ServiceBookingModel.fromJson(item as Map<String, dynamic>))
            .toList();

        if (list.isNotEmpty) return list;
      } catch (e) {
        logW('Failed to fetch service bookings from Supabase: $e');
      }
    }

    return _localBookingsCache
        .where((b) => b.serviceId == serviceId)
        .toList();
  }

  /// Fetch bookings made by current farmer
  Future<List<ServiceBookingModel>> fetchFarmerBookings(
      String farmerId) async {
    if (_supabase.isInitialized && farmerId.isNotEmpty) {
      try {
        final response = await _supabase.client
            .from(_bookingsTable)
            .select()
            .eq('farmer_id', farmerId)
            .order('created_at', ascending: false);

        final list = (response as List<dynamic>)
            .map((item) =>
                ServiceBookingModel.fromJson(item as Map<String, dynamic>))
            .toList();

        if (list.isNotEmpty) return list;
      } catch (e) {
        logW('Failed to fetch farmer bookings from Supabase: $e');
      }
    }

    return _localBookingsCache
        .where((b) => b.farmerId == farmerId)
        .toList();
  }

  /// Create a new booking
  Future<ServiceBookingModel> createBooking(
      ServiceBookingModel booking) async {
    if (_supabase.isInitialized) {
      try {
        final insertData = booking.toJson();
        final response = await _supabase.client
            .from(_bookingsTable)
            .insert(insertData)
            .select()
            .single();

        final created = ServiceBookingModel.fromJson(response);
        _localBookingsCache.insert(0, created);
        _incrementServiceBookingsCount(booking.serviceId);
        return created;
      } catch (e) {
        logE('Failed to insert service booking to Supabase: $e');
      }
    }

    _localBookingsCache.insert(0, booking);
    _incrementServiceBookingsCount(booking.serviceId);
    return booking;
  }

  /// Update booking status (confirmed, completed, cancelled)
  Future<bool> updateBookingStatus(String bookingId, String newStatus) async {
    final idx = _localBookingsCache.indexWhere((b) => b.id == bookingId);
    if (idx >= 0) {
      _localBookingsCache[idx] =
          _localBookingsCache[idx].copyWith(status: newStatus);
    }

    if (_supabase.isInitialized) {
      try {
        await _supabase.client
            .from(_bookingsTable)
            .update({'status': newStatus, 'updated_at': DateTime.now().toIso8601String()})
            .eq('id', bookingId);
        return true;
      } catch (e) {
        logW('Failed to update booking status in Supabase: $e');
      }
    }
    return true;
  }

  void _incrementServiceBookingsCount(String serviceId) {
    final idx = _localServicesCache.indexWhere((s) => s.id == serviceId);
    if (idx >= 0) {
      final cur = _localServicesCache[idx];
      _localServicesCache[idx] =
          cur.copyWith(bookingsCount: cur.bookingsCount + 1);
    }
  }

  List<AgriServiceModel> _applyClientFilters(
    List<AgriServiceModel> items,
    ServiceFilterModel? filters,
  ) {
    if (filters == null) return items;

    var filtered = items.where((item) {
      if (filters.category != 'All' &&
          filters.category.isNotEmpty &&
          item.category != filters.category) {
        return false;
      }

      if (filters.state != null &&
          filters.state != 'All' &&
          item.state.isNotEmpty &&
          item.state != filters.state) {
        return false;
      }

      if (filters.onlyVerified && !item.verified) {
        return false;
      }

      if (filters.onlyImmediate &&
          !item.availability.toLowerCase().contains('immediate')) {
        return false;
      }

      if (filters.searchQuery.isNotEmpty) {
        final q = filters.searchQuery.toLowerCase();
        final matchTitle = item.title.toLowerCase().contains(q);
        final matchModel = item.equipmentModel.toLowerCase().contains(q);
        final matchProvider = item.providerName.toLowerCase().contains(q);
        final matchLoc = item.displayLocation.toLowerCase().contains(q);
        if (!matchTitle && !matchModel && !matchProvider && !matchLoc) {
          return false;
        }
      }

      return true;
    }).toList();

    // Sorting
    switch (filters.sortBy) {
      case 'rating':
        filtered.sort((a, b) => b.rating.compareTo(a.rating));
        break;
      case 'price_low':
        filtered.sort((a, b) => a.priceRate.compareTo(b.priceRate));
        break;
      case 'price_high':
        filtered.sort((a, b) => b.priceRate.compareTo(a.priceRate));
        break;
      case 'newest':
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case 'popular':
      default:
        filtered.sort((a, b) => b.bookingsCount.compareTo(a.bookingsCount));
        break;
    }

    return filtered;
  }

  // ------------------------------------------------------------
  // Default Seed Dataset for Immediate Offline / Demo Delight
  // ------------------------------------------------------------
  static final List<AgriServiceModel> _defaultSeedServices = [
    AgriServiceModel(
      id: 'srv-001-drone-spray',
      providerId: 'provider-garuda-amritsar',
      title: 'Precision Drone Pesticide & Nano-Urea Spray',
      description:
          'High precision aerial spraying using DJI Agras T40 with dual atomized centrifugal nozzles. Covers 35-40 acres per day with uniform leaf canopy penetration. Battery van generator on site.',
      category: 'Drone Spraying',
      equipmentModel: 'DJI Agras T40 40-Liter Tank',
      priceRate: 450.0,
      priceRange: '₹450 / Acre',
      priceUnit: 'Per Acre',
      availability: 'Immediate (Same Day)',
      region: 'Amritsar & Tarn Taran Belts',
      state: 'Punjab',
      district: 'Amritsar',
      providerName: 'Harpreet Singh (Garuda Certified Pilot)',
      providerPhone: '+91 98724 61204',
      providerImage:
          'https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=400&q=80',
      serviceImages: [
        'https://images.unsplash.com/photo-1508614589041-895b88991e3e?auto=format&fit=crop&w=800&q=80'
      ],
      negotiable: true,
      verified: true,
      rating: 4.9,
      reviewsCount: 38,
      bookingsCount: 64,
      specialTags: ['DGCA Licensed Pilot', 'Night Spraying Capable', 'Nano Urea Specialist'],
      status: 'active',
      createdAt: DateTime.now().subtract(const Duration(hours: 4)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 4)),
    ),
    AgriServiceModel(
      id: 'srv-002-tractor-rotavator',
      providerId: 'provider-kisan-machinery-ludhiana',
      title: '55HP 4WD Tractor + 42-Blade Rotavator & Laser Leveler',
      description:
          'Complete land preparation package. Heavy duty 4WD tractor with reverse PTO rotavator for fine seedbed preparation and stubble incorporation. Includes high accuracy RTK laser leveler.',
      category: 'Tractor & Tillage',
      equipmentModel: 'John Deere 5310 4WD + Shaktiman 7-Foot Rotavator',
      priceRate: 900.0,
      priceRange: '₹900 / Hour',
      priceUnit: 'Per Hour',
      availability: 'Immediate (Same Day)',
      region: 'Ludhiana & Jagraon',
      state: 'Punjab',
      district: 'Ludhiana',
      providerName: 'Gurman Preet Dhillon',
      providerPhone: '+91 98150 99421',
      providerImage:
          'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=400&q=80',
      serviceImages: [
        'https://images.unsplash.com/photo-1592982537447-7440770cbfc9?auto=format&fit=crop&w=800&q=80'
      ],
      negotiable: false,
      verified: true,
      rating: 4.8,
      reviewsCount: 46,
      bookingsCount: 82,
      specialTags: ['Laser Leveler', 'Fuel & Driver Included', '24x7 Availability'],
      status: 'active',
      createdAt: DateTime.now().subtract(const Duration(hours: 12)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 12)),
    ),
    AgriServiceModel(
      id: 'srv-003-combine-harvester',
      providerId: 'provider-claas-karnal',
      title: 'Rubber Track Combine Harvester + SMS Straw Chopper',
      description:
          'Rubber crawler track harvester suitable for muddy and standing water fields. Minimal grain loss with automatic grain tank unloading into trolleys. Super SMS straw management installed.',
      category: 'Combine Harvester',
      equipmentModel: 'CLAAS Crop Tiger 30 Terra Trac',
      priceRate: 1850.0,
      priceRange: '₹1,850 / Acre',
      priceUnit: 'Per Acre',
      availability: 'Advance Booking (2-3 Days)',
      region: 'Karnal, Kurukshetra & Panipat',
      state: 'Haryana',
      district: 'Karnal',
      providerName: 'Chaudhary Satbir Malik',
      providerPhone: '+91 94162 44781',
      providerImage:
          'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?auto=format&fit=crop&w=400&q=80',
      serviceImages: [
        'https://images.unsplash.com/photo-1530507629858-e4977d30e9e0?auto=format&fit=crop&w=800&q=80'
      ],
      negotiable: true,
      verified: true,
      rating: 4.9,
      reviewsCount: 52,
      bookingsCount: 95,
      specialTags: ['Super SMS Equipped', 'Minimal Grain Loss', 'Paddy & Wheat Ready'],
      status: 'active',
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      updatedAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    AgriServiceModel(
      id: 'srv-004-soil-testing',
      providerId: 'provider-agri-lab-indore',
      title: 'Digital 16-Parameter Soil Nutrient & Health Testing',
      description:
          'Complete laboratory chemical and biological analysis: N, P, K, Organic Carbon, Zinc, Iron, Copper, Manganese, Boron, Sulfur, pH, and Electrical Conductivity. Includes customized crop fertilizer schedule.',
      category: 'Soil Testing & Lab',
      equipmentModel: 'Pusa STFR Digital Soil Test Kit & Spectrophotometer',
      priceRate: 600.0,
      priceRange: '₹600 / Sample',
      priceUnit: 'Per Sample',
      availability: 'Within 24 Hours',
      region: 'Indore, Ujjain & Dewas',
      state: 'Madhya Pradesh',
      district: 'Indore',
      providerName: 'Dr. Vivek Shrivastava (M.Sc Agriculture)',
      providerPhone: '+91 98263 11842',
      providerImage:
          'https://images.unsplash.com/photo-1472099645785-5658abf4ff4e?auto=format&fit=crop&w=400&q=80',
      serviceImages: [],
      negotiable: false,
      verified: true,
      rating: 4.7,
      reviewsCount: 29,
      bookingsCount: 48,
      specialTags: ['Doorstep Sample Collection', 'Mobile App Report', 'Govt Recognized'],
      status: 'active',
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
      updatedAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
    AgriServiceModel(
      id: 'srv-005-solar-irrigation',
      providerId: 'provider-solar-pumps-jaipur',
      title: '5HP & 7.5HP Solar DC Pump Installation & AMC Maintenance',
      description:
          'Complete solar pump setup, structure mounting, variable frequency drive calibration, automatic cut-off sensors, and drip line pressure balancing. 5-year on-site service warranty.',
      category: 'Solar & Irrigation',
      equipmentModel: 'Tata / Shakti 5HP Solar Submersible Hybrid',
      priceRate: 2400.0,
      priceRange: '₹2,400 / Job',
      priceUnit: 'Fixed Contract',
      availability: 'Within 24 Hours',
      region: 'Jaipur, Sikar & Alwar',
      state: 'Rajasthan',
      district: 'Jaipur',
      providerName: 'Mukesh Sharma Solar Tech',
      providerPhone: '+91 98290 77319',
      providerImage:
          'https://images.unsplash.com/photo-1519085360753-af0119f7cbe7?auto=format&fit=crop&w=400&q=80',
      serviceImages: [],
      negotiable: true,
      verified: true,
      rating: 4.8,
      reviewsCount: 22,
      bookingsCount: 35,
      specialTags: ['KUSUM Subsidy Guidance', 'Lightning Protection', 'Drip Sync'],
      status: 'active',
      createdAt: DateTime.now().subtract(const Duration(days: 3)),
      updatedAt: DateTime.now().subtract(const Duration(days: 3)),
    ),
  ];

  static final List<ServiceBookingModel> _defaultSeedBookings = [
    ServiceBookingModel(
      id: 'book-001',
      serviceId: 'srv-001-drone-spray',
      farmerId: 'farmer-local-karnal',
      farmerName: 'Baldev Singh Gill',
      farmerPhone: '+91 94160 88291',
      farmerLocation: 'Taraori, Karnal',
      bookingDate: DateTime.now().add(const Duration(days: 1)),
      areaOrHours: 12.0,
      unit: 'Acres',
      estimatedCost: 5400.0,
      notes: 'Need early morning spray for Basmati paddy leaf blight before 10 AM.',
      status: 'confirmed',
      serviceTitle: 'Precision Drone Pesticide & Nano-Urea Spray',
      serviceCategory: 'Drone Spraying',
      createdAt: DateTime.now().subtract(const Duration(hours: 3)),
      updatedAt: DateTime.now().subtract(const Duration(hours: 3)),
    ),
  ];
}
