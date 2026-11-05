import 'package:shared_preferences/shared_preferences.dart';
import '../models/mandi_price_model.dart';
import '../services/mandi_api_service.dart';

class MandiPriceRepository {
  static final MandiPriceRepository _instance = MandiPriceRepository._internal();
  factory MandiPriceRepository() => _instance;
  MandiPriceRepository._internal();

  final MandiApiService _api = MandiApiService();
  static const String _bookmarksKey = 'agri_next_bookmarked_mandis';

  List<MandiPriceModel> _cachedPrices = [];
  Set<String> _bookmarkedIds = {};
  bool _initialized = false;

  Future<void> _initBookmarks() async {
    if (_initialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_bookmarksKey) ?? [];
      _bookmarkedIds = list.toSet();
      _initialized = true;
    } catch (_) {}
  }

  Future<List<MandiPriceModel>> getMandiPrices({bool forceRefresh = false}) async {
    await _initBookmarks();
    if (_cachedPrices.isNotEmpty && !forceRefresh) {
      return _applyBookmarks(_cachedPrices);
    }

    final raw = await _api.fetchLiveMandiRecords();
    _cachedPrices = raw;
    return _applyBookmarks(_cachedPrices);
  }

  List<MandiPriceModel> _applyBookmarks(List<MandiPriceModel> list) {
    return list.map((item) {
      return item.copyWith(isBookmarked: _bookmarkedIds.contains(item.id));
    }).toList();
  }

  Future<bool> toggleBookmark(String mandiId) async {
    await _initBookmarks();
    if (_bookmarkedIds.contains(mandiId)) {
      _bookmarkedIds.remove(mandiId);
    } else {
      _bookmarkedIds.add(mandiId);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_bookmarksKey, _bookmarkedIds.toList());
    } catch (_) {}

    return _bookmarkedIds.contains(mandiId);
  }

  Set<String> get bookmarkedIds => _bookmarkedIds;
}
