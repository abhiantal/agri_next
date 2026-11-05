import '../models/mandi_price_model.dart';

enum MarketSignal {
  strongHold,
  moderateHold,
  favorableSell,
  strongSell,
  neutral,
}

class MandiTrendAnalyticsService {
  static final MandiTrendAnalyticsService _instance =
      MandiTrendAnalyticsService._internal();
  factory MandiTrendAnalyticsService() => _instance;
  MandiTrendAnalyticsService._internal();

  MarketSignal getSellingSignal(MandiPriceModel model) {
    final change = model.priceChangePercent;
    final isAboveMsp = model.isAboveMsp;

    if (change > 4.0 && isAboveMsp) {
      return MarketSignal.favorableSell;
    } else if (change > 7.0) {
      return MarketSignal.strongSell;
    } else if (change < -3.0 && !isAboveMsp) {
      return MarketSignal.strongHold;
    } else if (change < 0.0) {
      return MarketSignal.moderateHold;
    }
    return MarketSignal.neutral;
  }

  String getSignalAdvice(MarketSignal signal) {
    switch (signal) {
      case MarketSignal.strongSell:
        return 'मजबूत बिक्री संकेत: भाव अपने उच्च स्तर पर हैं। उपलब्ध उपज का 60-70% तुरंत बेचकर अधिकतम लाभ कमाएं।';
      case MarketSignal.favorableSell:
        return 'बिक्री के अनुकूल: मंडी में मांग अच्छी है और भाव MSP से ऊपर हैं। श्रेणी अनुसार छंटाई करके बेचें।';
      case MarketSignal.strongHold:
        return 'रोके रखें (Hold): भाव में अत्यधिक गिरावट है। उपज को सुरक्षित गोदाम में रखें, 2-3 सप्ताह में सुधार संभावित है।';
      case MarketSignal.moderateHold:
        return 'धीमी चाल: बाजार स्थिर हो रहा है। यदि तत्काल नकदी की जरूरत न हो तो अगले सप्ताह तक प्रतीक्षा करें।';
      case MarketSignal.neutral:
        return 'संतुलित बाजार: दैनिक मांग और आपूर्ति सामान्य है। नियमित आधार पर चरणबद्ध तरीके से बेच सकते हैं।';
    }
  }

  List<double> generate7DayTrend(MandiPriceModel model) {
    final base = model.modalPrice;
    final diff = model.modalPrice - model.previousModalPrice;
    return [
      base - (diff * 2.2),
      base - (diff * 1.8),
      base - (diff * 1.3),
      base - (diff * 0.9),
      base - (diff * 0.5),
      model.previousModalPrice,
      base,
    ];
  }
}
