import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../translations/agri_services_translations.dart';
import '../translations/agro_mitra_translations.dart';
import '../translations/chat_translations.dart';
import '../translations/common_translations.dart';
import '../translations/crop_buyer_translations.dart';
import '../translations/crop_monitoring_translations.dart';
import '../translations/crop_selling_translations.dart';
import '../translations/home_translations.dart';
import '../translations/knowledge_hub_translations.dart';
import '../translations/mandi_translations.dart';
import '../translations/profile_translations.dart';
import '../translations/social_translations.dart';
import '../translations/weather_translations.dart';

class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('en'));
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static final Map<String, Map<String, String>> _localizedValues = {
    'en': {
      ...CommonTranslations.en,
      ...HomeTranslations.en,
      ...WeatherTranslations.en,
      ...MandiTranslations.en,
      ...CropSellingTranslations.en,
      ...CropBuyerTranslations.en,
      ...AgriServicesTranslations.en,
      ...CropMonitoringTranslations.en,
      ...AgroMitraTranslations.en,
      ...ChatTranslations.en,
      ...SocialTranslations.en,
      ...KnowledgeHubTranslations.en,
      ...ProfileTranslations.en,
    },
    'hi': {
      ...CommonTranslations.hi,
      ...HomeTranslations.hi,
      ...WeatherTranslations.hi,
      ...MandiTranslations.hi,
      ...CropSellingTranslations.hi,
      ...CropBuyerTranslations.hi,
      ...AgriServicesTranslations.hi,
      ...CropMonitoringTranslations.hi,
      ...AgroMitraTranslations.hi,
      ...ChatTranslations.hi,
      ...SocialTranslations.hi,
      ...KnowledgeHubTranslations.hi,
      ...ProfileTranslations.hi,
    },
  };

  /// Translates a key with optional dynamic parameters (e.g. `{temp}: '28'`)
  String translate(String key, [Map<String, String>? params]) {
    final languageCode = locale.languageCode;
    String text = _localizedValues[languageCode]?[key] ??
        _localizedValues['en']?[key] ??
        key;
    if (params != null && params.isNotEmpty) {
      params.forEach((paramKey, paramVal) {
        text = text.replaceAll('{$paramKey}', paramVal);
      });
    }
    return text;
  }

  /// Translates standard weather conditions to localized string
  String translateCondition(String condition) {
    final lower = condition.toLowerCase();
    if (lower.contains('sun')) return translate('condition_sunny');
    if (lower.contains('clear')) return translate('condition_clear');
    if (lower.contains('partly')) return translate('condition_partly_cloudy');
    if (lower.contains('overcast')) return translate('condition_overcast');
    if (lower.contains('cloud')) return translate('condition_cloudy');
    if (lower.contains('thunder')) return translate('condition_thunderstorm');
    if (lower.contains('drizzle')) return translate('condition_drizzle');
    if (lower.contains('rain')) return translate('condition_rainy');
    if (lower.contains('fog') || lower.contains('haze')) return translate('condition_foggy');
    if (lower.contains('wind')) return translate('condition_windy');
    return condition;
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return ['en', 'hi', 'pa', 'mr', 'gu', 'te', 'ta', 'bn', 'es', 'fr']
        .contains(locale.languageCode);
  }

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(AppLocalizations(locale));
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsX on BuildContext {
  AppLocalizations get loc => AppLocalizations.of(this);

  /// Quick translation helper with optional parameters
  String tr(String key, [Map<String, String>? params]) =>
      AppLocalizations.of(this).translate(key, params);

  /// Helper to check if current locale is Hindi
  bool get isHindi =>
      Localizations.localeOf(this).languageCode == 'hi';

  /// Helper to check if current locale is English
  bool get isEnglish =>
      Localizations.localeOf(this).languageCode == 'en';
}
