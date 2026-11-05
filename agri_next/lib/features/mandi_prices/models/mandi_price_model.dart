
enum MandiSortOption {
  priceHighToLow,
  priceLowToHigh,
  highestChange,
  highestArrivals,
  marketAZ,
}

enum CommodityCategory {
  all,
  cereals,
  pulses,
  oilseeds,
  vegetables,
  fruits,
  commercial,
}

class MandiPriceModel {
  final String id;
  final String state;
  final String district;
  final String market;
  final String commodity;
  final String variety;
  final String grade;
  final double minPrice;
  final double maxPrice;
  final double modalPrice;
  final double previousModalPrice;
  final DateTime arrivalDate;
  final double arrivalsTons;
  final double? mspPrice;
  final bool isBookmarked;
  final CommodityCategory category;

  const MandiPriceModel({
    required this.id,
    required this.state,
    required this.district,
    required this.market,
    required this.commodity,
    required this.variety,
    required this.grade,
    required this.minPrice,
    required this.maxPrice,
    required this.modalPrice,
    required this.previousModalPrice,
    required this.arrivalDate,
    required this.arrivalsTons,
    this.mspPrice,
    this.isBookmarked = false,
    this.category = CommodityCategory.cereals,
  });

  double get priceChangePercent {
    if (previousModalPrice <= 0) return 0.0;
    return ((modalPrice - previousModalPrice) / previousModalPrice) * 100;
  }

  bool get isBullish => priceChangePercent > 0;
  bool get isAboveMsp => mspPrice != null ? modalPrice >= mspPrice! : true;

  MandiPriceModel copyWith({
    String? id,
    String? state,
    String? district,
    String? market,
    String? commodity,
    String? variety,
    String? grade,
    double? minPrice,
    double? maxPrice,
    double? modalPrice,
    double? previousModalPrice,
    DateTime? arrivalDate,
    double? arrivalsTons,
    double? mspPrice,
    bool? isBookmarked,
    CommodityCategory? category,
  }) {
    return MandiPriceModel(
      id: id ?? this.id,
      state: state ?? this.state,
      district: district ?? this.district,
      market: market ?? this.market,
      commodity: commodity ?? this.commodity,
      variety: variety ?? this.variety,
      grade: grade ?? this.grade,
      minPrice: minPrice ?? this.minPrice,
      maxPrice: maxPrice ?? this.maxPrice,
      modalPrice: modalPrice ?? this.modalPrice,
      previousModalPrice: previousModalPrice ?? this.previousModalPrice,
      arrivalDate: arrivalDate ?? this.arrivalDate,
      arrivalsTons: arrivalsTons ?? this.arrivalsTons,
      mspPrice: mspPrice ?? this.mspPrice,
      isBookmarked: isBookmarked ?? this.isBookmarked,
      category: category ?? this.category,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'state': state,
      'district': district,
      'market': market,
      'commodity': commodity,
      'variety': variety,
      'grade': grade,
      'min_price': minPrice,
      'max_price': maxPrice,
      'modal_price': modalPrice,
      'previous_modal_price': previousModalPrice,
      'arrival_date': arrivalDate.toIso8601String(),
      'arrivals_tons': arrivalsTons,
      'msp_price': mspPrice,
      'is_bookmarked': isBookmarked ? 1 : 0,
      'category': category.name,
    };
  }

  factory MandiPriceModel.fromMap(Map<String, dynamic> map) {
    return MandiPriceModel(
      id: map['id']?.toString() ?? '',
      state: map['state']?.toString() ?? '',
      district: map['district']?.toString() ?? '',
      market: map['market']?.toString() ?? '',
      commodity: map['commodity']?.toString() ?? '',
      variety: map['variety']?.toString() ?? 'FAQ',
      grade: map['grade']?.toString() ?? 'FAQ',
      minPrice: (map['min_price'] as num?)?.toDouble() ?? 0.0,
      maxPrice: (map['max_price'] as num?)?.toDouble() ?? 0.0,
      modalPrice: (map['modal_price'] as num?)?.toDouble() ?? 0.0,
      previousModalPrice: (map['previous_modal_price'] as num?)?.toDouble() ?? 0.0,
      arrivalDate: map['arrival_date'] != null
          ? DateTime.tryParse(map['arrival_date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      arrivalsTons: (map['arrivals_tons'] as num?)?.toDouble() ?? 10.0,
      mspPrice: (map['msp_price'] as num?)?.toDouble(),
      isBookmarked: map['is_bookmarked'] == 1 || map['is_bookmarked'] == true,
      category: CommodityCategory.values.firstWhere(
        (c) => c.name == map['category'],
        orElse: () => CommodityCategory.cereals,
      ),
    );
  }
}

class MandiFilterModel {
  final String? state;
  final String? district;
  final String? commodity;
  final CommodityCategory category;
  final double? minPrice;
  final double? maxPrice;
  final MandiSortOption sortBy;
  final bool onlyFavorites;

  const MandiFilterModel({
    this.state,
    this.district,
    this.commodity,
    this.category = CommodityCategory.all,
    this.minPrice,
    this.maxPrice,
    this.sortBy = MandiSortOption.highestChange,
    this.onlyFavorites = false,
  });

  bool get hasActiveFilters =>
      state != null ||
      district != null ||
      commodity != null ||
      category != CommodityCategory.all ||
      minPrice != null ||
      maxPrice != null ||
      onlyFavorites;

  MandiFilterModel copyWith({
    String? state,
    String? district,
    String? commodity,
    CommodityCategory? category,
    double? minPrice,
    double? maxPrice,
    MandiSortOption? sortBy,
    bool? onlyFavorites,
  }) {
    return MandiFilterModel(
      state: state ?? this.state,
      district: district ?? this.district,
      commodity: commodity ?? this.commodity,
      category: category ?? this.category,
      minPrice: minPrice ?? this.minPrice,
      maxPrice: maxPrice ?? this.maxPrice,
      sortBy: sortBy ?? this.sortBy,
      onlyFavorites: onlyFavorites ?? this.onlyFavorites,
    );
  }
}
