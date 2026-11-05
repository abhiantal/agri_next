class ServiceFilterModel {
  final String category;
  final String? state;
  final bool onlyVerified;
  final bool onlyImmediate;
  final String searchQuery;
  final String sortBy;

  const ServiceFilterModel({
    this.category = 'All',
    this.state,
    this.onlyVerified = false,
    this.onlyImmediate = false,
    this.searchQuery = '',
    this.sortBy = 'popular',
  });

  bool get hasActiveFilters =>
      category != 'All' ||
      (state != null && state != 'All') ||
      onlyVerified ||
      onlyImmediate ||
      searchQuery.isNotEmpty;

  int get activeFilterCount {
    int count = 0;
    if (category != 'All') count++;
    if (state != null && state != 'All') count++;
    if (onlyVerified) count++;
    if (onlyImmediate) count++;
    return count;
  }

  ServiceFilterModel copyWith({
    String? category,
    String? state,
    bool? onlyVerified,
    bool? onlyImmediate,
    String? searchQuery,
    String? sortBy,
  }) {
    return ServiceFilterModel(
      category: category ?? this.category,
      state: state ?? this.state,
      onlyVerified: onlyVerified ?? this.onlyVerified,
      onlyImmediate: onlyImmediate ?? this.onlyImmediate,
      searchQuery: searchQuery ?? this.searchQuery,
      sortBy: sortBy ?? this.sortBy,
    );
  }
}
