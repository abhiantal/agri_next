enum CropSortOption {
  newest,
  priceLowToHigh,
  priceHighToLow,
  quantityHighToLow,
}

extension CropSortOptionExtension on CropSortOption {
  String get label {
    switch (this) {
      case CropSortOption.newest:
        return 'Newest First';
      case CropSortOption.priceLowToHigh:
        return 'Price: Low to High';
      case CropSortOption.priceHighToLow:
        return 'Price: High to Low';
      case CropSortOption.quantityHighToLow:
        return 'Quantity: High to Low';
    }
  }
}

class CropFilterModel {
  final String category;
  final String searchQuery;
  final double? minPrice;
  final double? maxPrice;
  final String? qualityGrade;
  final String? state;
  final bool onlyVerified;
  final bool onlyBulkDiscount;
  final CropSortOption sortBy;

  const CropFilterModel({
    this.category = 'All',
    this.searchQuery = '',
    this.minPrice,
    this.maxPrice,
    this.qualityGrade,
    this.state,
    this.onlyVerified = false,
    this.onlyBulkDiscount = false,
    this.sortBy = CropSortOption.newest,
  });

  bool get hasActiveFilters =>
      category != 'All' ||
      searchQuery.isNotEmpty ||
      minPrice != null ||
      maxPrice != null ||
      (qualityGrade != null && qualityGrade != 'All') ||
      (state != null && state != 'All') ||
      onlyVerified ||
      onlyBulkDiscount;

  CropFilterModel copyWith({
    String? category,
    String? searchQuery,
    double? minPrice,
    double? maxPrice,
    String? qualityGrade,
    String? state,
    bool? onlyVerified,
    bool? onlyBulkDiscount,
    CropSortOption? sortBy,
  }) {
    return CropFilterModel(
      category: category ?? this.category,
      searchQuery: searchQuery ?? this.searchQuery,
      minPrice: minPrice ?? this.minPrice,
      maxPrice: maxPrice ?? this.maxPrice,
      qualityGrade: qualityGrade ?? this.qualityGrade,
      state: state ?? this.state,
      onlyVerified: onlyVerified ?? this.onlyVerified,
      onlyBulkDiscount: onlyBulkDiscount ?? this.onlyBulkDiscount,
      sortBy: sortBy ?? this.sortBy,
    );
  }

  static const List<String> categories = [
    'All',
    'Grains',
    'Vegetables',
    'Fruits',
    'Pulses',
    'Oilseeds',
    'Cash Crops',
    'Spices',
  ];

  static const List<String> qualityGrades = [
    'All',
    'Grade A Premium',
    'Standard',
    'Export Quality',
    'Organic Certified',
  ];

  static const List<String> indianStates = [
    'All',
    'Punjab',
    'Haryana',
    'Uttar Pradesh',
    'Madhya Pradesh',
    'Maharashtra',
    'Gujarat',
    'Rajasthan',
    'Bihar',
    'Karnataka',
    'Andhra Pradesh',
    'West Bengal',
    'Tamil Nadu',
  ];
}
