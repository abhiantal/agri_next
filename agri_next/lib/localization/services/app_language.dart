import 'package:flutter/material.dart';

enum AppLanguageType {
  english,
  hindi,
  punjabi,
  marathi,
  gujarati,
  telugu,
  tamil,
  bengali,
  spanish,
  french,
}

class AppLanguage {
  final AppLanguageType type;
  final String code;
  final String name;
  final String nativeName;
  final String regionTag;
  final String flagEmoji;
  final bool isAvailable;

  const AppLanguage({
    required this.type,
    required this.code,
    required this.name,
    required this.nativeName,
    required this.regionTag,
    required this.flagEmoji,
    this.isAvailable = true,
  });

  Locale get locale => Locale(code);

  static const List<AppLanguage> supportedLanguages = [
    AppLanguage(
      type: AppLanguageType.english,
      code: 'en',
      name: 'English',
      nativeName: 'English',
      regionTag: 'International (Default)',
      flagEmoji: '🌐',
      isAvailable: true,
    ),
    AppLanguage(
      type: AppLanguageType.hindi,
      code: 'hi',
      name: 'Hindi',
      nativeName: 'हिन्दी',
      regionTag: 'भारत (National)',
      flagEmoji: '🇮🇳',
      isAvailable: true,
    ),
    AppLanguage(
      type: AppLanguageType.punjabi,
      code: 'pa',
      name: 'Punjabi',
      nativeName: 'ਪੰਜਾਬੀ',
      regionTag: 'ਪੰਜਾਬ (Agri Hub)',
      flagEmoji: '🌾',
      isAvailable: false,
    ),
    AppLanguage(
      type: AppLanguageType.marathi,
      code: 'mr',
      name: 'Marathi',
      nativeName: 'मराठी',
      regionTag: 'महाराष्ट्र (Western)',
      flagEmoji: '🚜',
      isAvailable: false,
    ),
    AppLanguage(
      type: AppLanguageType.gujarati,
      code: 'gu',
      name: 'Gujarati',
      nativeName: 'ગુજરાતી',
      regionTag: 'ગુજરાત (Western)',
      flagEmoji: '🌱',
      isAvailable: false,
    ),
    AppLanguage(
      type: AppLanguageType.telugu,
      code: 'te',
      name: 'Telugu',
      nativeName: 'తెలుగు',
      regionTag: 'ఆంధ్ర & తెలంగాణ (Southern)',
      flagEmoji: '🌾',
      isAvailable: false,
    ),
    AppLanguage(
      type: AppLanguageType.tamil,
      code: 'ta',
      name: 'Tamil',
      nativeName: 'தமிழ்',
      regionTag: 'தமிழ்நாடு (Southern)',
      flagEmoji: '🌴',
      isAvailable: false,
    ),
    AppLanguage(
      type: AppLanguageType.bengali,
      code: 'bn',
      name: 'Bengali',
      nativeName: 'বাংলা',
      regionTag: 'পশ্চিমবঙ্গ (Eastern)',
      flagEmoji: '🌾',
      isAvailable: false,
    ),
    AppLanguage(
      type: AppLanguageType.spanish,
      code: 'es',
      name: 'Spanish',
      nativeName: 'Español',
      regionTag: 'International',
      flagEmoji: '🇪🇸',
      isAvailable: false,
    ),
    AppLanguage(
      type: AppLanguageType.french,
      code: 'fr',
      name: 'French',
      nativeName: 'Français',
      regionTag: 'International',
      flagEmoji: '🇫🇷',
      isAvailable: false,
    ),
  ];

  static List<AppLanguage> get activeLanguages =>
      supportedLanguages.where((l) => l.isAvailable).toList();

  static AppLanguage fromCode(String code) {
    return supportedLanguages.firstWhere(
      (lang) => lang.code == code,
      orElse: () => supportedLanguages.first,
    );
  }
}
