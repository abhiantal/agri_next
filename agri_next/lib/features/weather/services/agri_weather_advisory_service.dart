import '../models/weather_model.dart';

class AgriWeatherAdvisoryService {
  static final AgriWeatherAdvisoryService _instance =
      AgriWeatherAdvisoryService._internal();
  factory AgriWeatherAdvisoryService() => _instance;
  AgriWeatherAdvisoryService._internal();

  AgriWeatherAdvisoryModel generateAdvisory(CurrentWeatherModel weather) {
    // 1. Spray Advice
    String sprayText;
    SpraySafetyStatus sprayStatus;
    if (weather.precipitationChance >= 40) {
      sprayText = 'असुरक्षित (Unsafe): बारिश की 40%+ संभावना है। छिड़काव किया गया रसायन धुलने का जोखिम है।';
      sprayStatus = SpraySafetyStatus.unsafe;
    } else if (weather.windSpeedKmh >= 14.0) {
      sprayText = 'सावधानी (Caution): हवा की गति  km/h है। केवल हवा की दिशा में शांत सुबह में स्प्रे करें।';
      sprayStatus = SpraySafetyStatus.caution;
    } else {
      sprayText = 'अनुकूल (Safe): शांत मौसम और कम बारिश का अनुमान। कीटनाशक व पर्णीय पोषण (Foliar) छिड़काव के लिए आदर्श।';
      sprayStatus = SpraySafetyStatus.safe;
    }

    // 2. Irrigation Advice
    String irrigationText;
    bool irrigationNeeded;
    if (weather.precipitationChance >= 50) {
      irrigationText = 'सिंचाई स्थगित करें: आगामी 24-48 घंटों में वर्षा संभावित है। पानी व बिजली की बचत करें।';
      irrigationNeeded = false;
    } else if (weather.temp >= 33.0 && weather.humidity < 45) {
      irrigationText = 'हल्की सिंचाई आवश्यक: उच्च तापमान और कम नमी के कारण मिट्टी से वाष्पीकरण अधिक है। शाम को पानी दें।';
      irrigationNeeded = true;
    } else {
      irrigationText = 'सामान्य सिंचाई: फसल की अवस्था के अनुसार नमी बनाए रखें। जलभराव न होने दें।';
      irrigationNeeded = true;
    }

    // 3. Pest / Disease Risk
    String diseaseText;
    if (weather.humidity >= 75 && weather.temp >= 24 && weather.temp <= 30) {
      diseaseText = 'उच्च फफूंद जोखिम: अधिक नमी और गर्म तापमान से झुलसा (Blight) व पाउडरी मिल्ड्यू फैलने की अनुकूल परिस्थिति है। नियमित निगरानी करें।';
    } else if (weather.temp >= 32 && weather.humidity < 50) {
      diseaseText = 'रस चूसक कीट चेतावनी: शुष्क व गर्म मौसम में थ्रिप्स, माइट्स और सफेद मक्खी का प्रकोप बढ़ सकता है।';
    } else {
      diseaseText = 'कीट-रोग स्थिति सामान्य: खेत में उचित जल निकासी व स्वच्छता बनाए रखें।';
    }

    // 4. Heatwave / Frost Alert
    String alertText;
    if (weather.maxTemp >= 38.0) {
      alertText = 'लू (Heatwave) चेतावनी: फसल को गर्मी के आघात से बचाने के लिए पुआल की मल्चिंग (Mulching) करें।';
    } else if (weather.minTemp <= 6.0) {
      alertText = 'पाला (Frost) चेतावनी: पाले से बचाव हेतु खेत की मेड़ों पर धुआं करें अथवा शाम को हल्की सिंचाई करें।';
    } else {
      alertText = 'तापमान अनुकूल: सामान्य मौसमी गतिविधियां जारी रखें।';
    }

    return AgriWeatherAdvisoryModel(
      sprayAdvice: sprayText,
      sprayStatus: sprayStatus,
      irrigationAdvice: irrigationText,
      irrigationRecommended: irrigationNeeded,
      pestDiseaseRisk: diseaseText,
      heatwaveFrostAlert: alertText,
    );
  }
}
