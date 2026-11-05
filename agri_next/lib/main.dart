import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'app_initializer.dart';
import 'core/providers/app_setup.dart';
import 'core/routes/app_routes.dart';
import 'core/theme/app_theme.dart';
import 'localization/services/app_language.dart';
import 'localization/services/app_localizations.dart';
import 'localization/providers/language_provider.dart';

void main() async {
  await AppInitializer.initialize();
  runApp(
    AppSetup.buildRoot(
      child: const AgriNextApp(),
    ),
  );
}

class AgriNextApp extends StatelessWidget {
  const AgriNextApp({super.key});

  @override
  Widget build(BuildContext context) {
    final languageProvider = context.watch<LanguageProvider>();

    return MaterialApp.router(
      title: 'AgriNext',
      debugShowCheckedModeBanner: false,
      routerConfig: AppRoutes.router,
      locale: languageProvider.currentLocale,
      supportedLocales:
          AppLanguage.supportedLanguages.map((lang) => lang.locale).toList(),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.getLightTheme(),
      darkTheme: AppTheme.getDarkTheme(),
      themeMode: ThemeMode.system,
    );
  }
}