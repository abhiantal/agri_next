import 'package:flutter/foundation.dart';
import '../models/mandi_price_model.dart';
import '../repositories/mandi_price_repository.dart';

class MandiPriceProvider extends ChangeNotifier {
  final MandiPriceRepository _repo = MandiPriceRepository();

  List<MandiPriceModel> _allPrices = [];
  bool _isLoading = false;
  String? _errorMessage;
  String _searchQuery = '';
  MandiFilterModel _filter = const MandiFilterModel();

  List<MandiPriceModel> get allPrices => _allPrices;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get searchQuery => _searchQuery;
  MandiFilterModel get filter => _filter;

  List<MandiPriceModel> get filteredPrices {
    var list = List<MandiPriceModel>.from(_allPrices);

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((item) {
        return item.commodity.toLowerCase().contains(q) ||
            item.market.toLowerCase().contains(q) ||
            item.district.toLowerCase().contains(q) ||
            item.state.toLowerCase().contains(q);
      }).toList();
    }

    if (_filter.category != CommodityCategory.all) {
      list = list.where((item) => item.category == _filter.category).toList();
    }

    if (_filter.state != null && _filter.state!.isNotEmpty) {
      list = list.where((item) => item.state == _filter.state).toList();
    }

    if (_filter.district != null && _filter.district!.isNotEmpty) {
      list = list.where((item) => item.district == _filter.district).toList();
    }

    if (_filter.onlyFavorites) {
      list = list.where((item) => item.isBookmarked).toList();
    }

    switch (_filter.sortBy) {
      case MandiSortOption.priceHighToLow:
        list.sort((a, b) => b.modalPrice.compareTo(a.modalPrice));
        break;
      case MandiSortOption.priceLowToHigh:
        list.sort((a, b) => a.modalPrice.compareTo(b.modalPrice));
        break;
      case MandiSortOption.highestChange:
        list.sort((a, b) => b.priceChangePercent.compareTo(a.priceChangePercent));
        break;
      case MandiSortOption.highestArrivals:
        list.sort((a, b) => b.arrivalsTons.compareTo(a.arrivalsTons));
        break;
      case MandiSortOption.marketAZ:
        list.sort((a, b) => a.market.compareTo(b.market));
        break;
    }

    return list;
  }

  List<MandiPriceModel> get topGainers {
    final copy = List<MandiPriceModel>.from(_allPrices)
      ..sort((a, b) => b.priceChangePercent.compareTo(a.priceChangePercent));
    return copy.take(5).toList();
  }

  List<MandiPriceModel> get topLosers {
    final copy = List<MandiPriceModel>.from(_allPrices)
      ..sort((a, b) => a.priceChangePercent.compareTo(b.priceChangePercent));
    return copy.take(5).toList();
  }

  List<String> get availableStates {
    return _allPrices.map((e) => e.state).toSet().toList()..sort();
  }

  List<String> getDistrictsForState(String state) {
    return _allPrices
        .where((e) => e.state == state)
        .map((e) => e.district)
        .toSet()
        .toList()
      ..sort();
  }

  Future<void> loadPrices({bool refresh = false}) async {
    if (_isLoading) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _allPrices = await _repo.getMandiPrices(forceRefresh: refresh);
    } catch (e) {
      _errorMessage = 'भाव लोड करने में त्रुटि: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setCategory(CommodityCategory cat) {
    _filter = _filter.copyWith(category: cat);
    notifyListeners();
  }

  void setSortOption(MandiSortOption sort) {
    _filter = _filter.copyWith(sortBy: sort);
    notifyListeners();
  }

  void applyFilter(MandiFilterModel newFilter) {
    _filter = newFilter;
    notifyListeners();
  }

  void resetFilter() {
    _filter = const MandiFilterModel();
    _searchQuery = '';
    notifyListeners();
  }

  Future<void> toggleBookmark(String mandiId) async {
    final isBookmarked = await _repo.toggleBookmark(mandiId);
    final index = _allPrices.indexWhere((p) => p.id == mandiId);
    if (index != -1) {
      _allPrices[index] = _allPrices[index].copyWith(isBookmarked: isBookmarked);
      notifyListeners();
    }
  }
}
