import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../config/env_config.dart';
import '../../../widgets/logger.dart';
import '../models/mandi_price_model.dart';

class MandiApiService {
  static final MandiApiService _instance = MandiApiService._internal();
  factory MandiApiService() => _instance;
  MandiApiService._internal();

  /// Mock realistic Mandi dataset representing real APMC market rates in India
  List<MandiPriceModel> getMockMandiRecords() {
    final now = DateTime.now();
    return [
      MandiPriceModel(
        id: 'mandi_01',
        state: 'Punjab',
        district: 'Ludhiana',
        market: 'Khanna APMC',
        commodity: 'Wheat (गेहूं)',
        variety: 'PBW 550 / HD 2967',
        grade: 'FAQ',
        minPrice: 2420,
        maxPrice: 2580,
        modalPrice: 2510,
        previousModalPrice: 2440,
        arrivalDate: now,
        arrivalsTons: 142.5,
        mspPrice: 2275,
        category: CommodityCategory.cereals,
      ),
      MandiPriceModel(
        id: 'mandi_02',
        state: 'Haryana',
        district: 'Karnal',
        market: 'Karnal Grain Mandi',
        commodity: 'Basmati Rice (धान बासमती)',
        variety: 'Pusa 1121',
        grade: 'Grade A',
        minPrice: 3950,
        maxPrice: 4300,
        modalPrice: 4180,
        previousModalPrice: 4050,
        arrivalDate: now,
        arrivalsTons: 88.0,
        mspPrice: 2203,
        category: CommodityCategory.cereals,
      ),
      MandiPriceModel(
        id: 'mandi_03',
        state: 'Madhya Pradesh',
        district: 'Indore',
        market: 'Indore APMC',
        commodity: 'Soybean (सोयाबीन)',
        variety: 'Yellow JS-9560',
        grade: 'Standard',
        minPrice: 4450,
        maxPrice: 4820,
        modalPrice: 4690,
        previousModalPrice: 4780,
        arrivalDate: now,
        arrivalsTons: 210.0,
        mspPrice: 4892,
        category: CommodityCategory.oilseeds,
      ),
      MandiPriceModel(
        id: 'mandi_04',
        state: 'Rajasthan',
        district: 'Alwar',
        market: 'Alwar Krishi Mandi',
        commodity: 'Mustard (सरसों)',
        variety: 'Pusa Bold / 42% Oil',
        grade: 'Grade A',
        minPrice: 5400,
        maxPrice: 5850,
        modalPrice: 5720,
        previousModalPrice: 5610,
        arrivalDate: now,
        arrivalsTons: 74.0,
        mspPrice: 5650,
        category: CommodityCategory.oilseeds,
      ),
      MandiPriceModel(
        id: 'mandi_05',
        state: 'Maharashtra',
        district: 'Nashik',
        market: 'Lasalgaon APMC',
        commodity: 'Onion (प्याज)',
        variety: 'Red Summer',
        grade: 'Medium Large',
        minPrice: 1750,
        maxPrice: 2300,
        modalPrice: 2050,
        previousModalPrice: 1880,
        arrivalDate: now,
        arrivalsTons: 360.0,
        mspPrice: null,
        category: CommodityCategory.vegetables,
      ),
      MandiPriceModel(
        id: 'mandi_06',
        state: 'Gujarat',
        district: 'Rajkot',
        market: 'Rajkot Marketing Yard',
        commodity: 'Cotton (कपास)',
        variety: 'Shankar-6 Long Staple',
        grade: 'Grade A',
        minPrice: 6900,
        maxPrice: 7480,
        modalPrice: 7240,
        previousModalPrice: 7350,
        arrivalDate: now,
        arrivalsTons: 115.0,
        mspPrice: 7020,
        category: CommodityCategory.commercial,
      ),
      MandiPriceModel(
        id: 'mandi_07',
        state: 'Uttar Pradesh',
        district: 'Agra',
        market: 'Agra Mandi Samiti',
        commodity: 'Potato (आलू)',
        variety: 'Kufri Bahar',
        grade: 'Table Grade',
        minPrice: 1050,
        maxPrice: 1350,
        modalPrice: 1220,
        previousModalPrice: 1240,
        arrivalDate: now,
        arrivalsTons: 410.0,
        mspPrice: null,
        category: CommodityCategory.vegetables,
      ),
      MandiPriceModel(
        id: 'mandi_08',
        state: 'Karnataka',
        district: 'Kolar',
        market: 'Kolar APMC Market',
        commodity: 'Tomato (टमाटर)',
        variety: 'Hybrid Sahu',
        grade: 'Fresh Table',
        minPrice: 1400,
        maxPrice: 1950,
        modalPrice: 1750,
        previousModalPrice: 1550,
        arrivalDate: now,
        arrivalsTons: 195.0,
        mspPrice: null,
        category: CommodityCategory.vegetables,
      ),
      MandiPriceModel(
        id: 'mandi_09',
        state: 'Madhya Pradesh',
        district: 'Ujjain',
        market: 'Ujjain Grain Yard',
        commodity: 'Gram / Chana (चना)',
        variety: 'Desi Chana',
        grade: 'FAQ',
        minPrice: 5800,
        maxPrice: 6250,
        modalPrice: 6100,
        previousModalPrice: 5950,
        arrivalDate: now,
        arrivalsTons: 62.0,
        mspPrice: 5440,
        category: CommodityCategory.pulses,
      ),
      MandiPriceModel(
        id: 'mandi_10',
        state: 'Himachal Pradesh',
        district: 'Shimla',
        market: 'Dhalli Fruit Mandi',
        commodity: 'Apple (सेब)',
        variety: 'Royal Delicious',
        grade: 'Extra Large Box',
        minPrice: 7500,
        maxPrice: 9200,
        modalPrice: 8400,
        previousModalPrice: 8100,
        arrivalDate: now,
        arrivalsTons: 45.0,
        mspPrice: null,
        category: CommodityCategory.fruits,
      ),
    ];
  }

  Future<List<MandiPriceModel>> fetchLiveMandiRecords() async {
    final apiKey = EnvConfig.mandiApiKey;
    if (apiKey.isEmpty || apiKey.startsWith('YOUR_')) {
      return getMockMandiRecords();
    }

    try {
      final url = Uri.parse(
        'https://api.data.gov.in/resource/9ef84268-d588-465a-a308-a864a43d0070?api-key=$apiKey&format=json&limit=50',
      );
      final res = await http.get(url).timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final records = data['records'] as List<dynamic>?;
        if (records != null && records.isNotEmpty) {
          return records.map((r) {
            final modal = double.tryParse(r['modal_price']?.toString() ?? '0') ?? 0.0;
            final min = double.tryParse(r['min_price']?.toString() ?? '0') ?? (modal * 0.95);
            final max = double.tryParse(r['max_price']?.toString() ?? '0') ?? (modal * 1.05);
            return MandiPriceModel(
              id: '${r['state']}_${r['market']}_${r['commodity']}',
              state: r['state']?.toString() ?? 'All India',
              district: r['district']?.toString() ?? '',
              market: r['market']?.toString() ?? 'APMC Market',
              commodity: r['commodity']?.toString() ?? 'Produce',
              variety: r['variety']?.toString() ?? 'FAQ',
              grade: r['grade']?.toString() ?? 'FAQ',
              minPrice: min,
              maxPrice: max,
              modalPrice: modal,
              previousModalPrice: modal * 0.98,
              arrivalDate: DateTime.now(),
              arrivalsTons: 50.0,
              category: CommodityCategory.cereals,
            );
          }).toList();
        }
      }
    } catch (e) {
      logW('Live Mandi API fallback to local cache: $e');
    }

    return getMockMandiRecords();
  }
}
