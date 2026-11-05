class BuyerFilterModel {
  final String category;
  final String? state;
  final double? minPrice;
  final double? maxPrice;
  final String? timeline;
  final String? qualityGrade;
  final bool onlyOrganic;
  final bool onlyVerified;
  final String searchQuery;
  final String sortBy;

  const BuyerFilterModel({
    this.category = 'All',
    this.state,
    this.minPrice,
    this.maxPrice,
    this.timeline,
    this.qualityGrade,
    this.onlyOrganic = false,
    this.onlyVerified = false,
    this.searchQuery = '',
    this.sortBy = 'newest',
  });

  bool get hasActiveFilters =>
      category != 'All' ||
      (state != null && state != 'All') ||
      minPrice != null ||
      maxPrice != null ||
      (timeline != null && timeline != 'All') ||
      (qualityGrade != null && qualityGrade != 'All') ||
      onlyOrganic ||
      onlyVerified ||
      searchQuery.isNotEmpty;

  int get activeFilterCount {
    int count = 0;
    if (category != 'All') count++;
    if (state != null && state != 'All') count++;
    if (minPrice != null || maxPrice != null) count++;
    if (timeline != null && timeline != 'All') count++;
    if (qualityGrade != null && qualityGrade != 'All') count++;
    if (onlyOrganic) count++;
    if (onlyVerified) count++;
    return count;
  }

  BuyerFilterModel copyWith({
    String? category,
    String? state,
    double? minPrice,
    double? maxPrice,
    String? timeline,
    String? qualityGrade,
    bool? onlyOrganic,
    bool? onlyVerified,
    String? searchQuery,
    String? sortBy,
  }) {
    return BuyerFilterModel(
      category: category ?? this.category,
      state: state ?? this.state,
      minPrice: minPrice ?? this.minPrice,
      maxPrice: maxPrice ?? this.maxPrice,
      timeline: timeline ?? this.timeline,
      qualityGrade: qualityGrade ?? this.qualityGrade,
      onlyOrganic: onlyOrganic ?? this.onlyOrganic,
      onlyVerified: onlyVerified ?? this.onlyVerified,
      searchQuery: searchQuery ?? this.searchQuery,
      sortBy: sortBy ?? this.sortBy,
    );
  }
}
