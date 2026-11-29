import 'package:flutter/material.dart' hide ThemeMode;
import 'package:flutter/material.dart' as material show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/config/pin_entry_screen.dart';
import 'package:time_chart/core/Mode/mode_bottom_sheet.dart';
import 'package:time_chart/core/Mode/navigation_bar_type.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/core/utils/security_service.dart';
import 'package:time_chart/user_settings/models/settings_model.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';

class _WidgetFakeSettingsProvider extends ChangeNotifier
    implements SettingsProvider {
  final UserSettings _settings = UserSettings(
    id: 'widget-u1',
    userId: 'widget-u1',
  );

  @override
  UserSettings? get settings => _settings;

  @override
  bool get isLoading => false;

  @override
  bool get isInitialized => true;

  @override
  NavigationBarType get navigationBarType => NavigationBarType.personal;

  @override
  ThemeMode get themeMode => _settings.appearance.theme;

  @override
  AppearanceSettings get appearance => _settings.appearance;

  @override
  AiSettings get ai => _settings.ai;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SecurityService().lockSession();
  });

  Widget wrapResponsive({
    required Widget child,
    required Size surfaceSize,
    required double textScale,
    required bool isDark,
    bool disableAnimations = true,
  }) {
    final settings = _WidgetFakeSettingsProvider();
    return ChangeNotifierProvider<SettingsProvider>.value(
      value: settings,
      child: MaterialApp(
        theme: AppTheme.getLightTheme(),
        darkTheme: AppTheme.getDarkTheme(),
        themeMode: isDark ? material.ThemeMode.dark : material.ThemeMode.light,
        home: MediaQuery(
          data: MediaQueryData(
            size: surfaceSize,
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: child,
        ),
      ),
    );
  }

  group('Config & Core Responsive, Accessibility & Theme Widget Tests', () {
    const sizes = <Size>[
      Size(320, 640),
      Size(360, 740),
      Size(412, 915),
      Size(768, 1024),
      Size(640, 360), // Landscape compact height
    ];
    const scales = <double>[1.0, 1.3, 1.6];

    testWidgets(
      'PinEntryScreen & ModeBottomSheet render with zero layout/overflow errors across sizes, text scales, Light & Dark themes',
      (tester) async {
        final errors = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          errors.add(details.exceptionAsString());
        };

        try {
          for (final isDark in [false, true]) {
            for (final size in sizes) {
              for (final scale in scales) {
                await tester.binding.setSurfaceSize(size);
                for (final entry in <(String, Widget)>[
                  (
                    'PinEntryScreen',
                    const PinEntryScreen(
                      title: 'Unlock App',
                      message: 'Enter your 6-digit PIN',
                      isSettingPin: true,
                    ),
                  ),
                  ('ModeBottomSheet', const Scaffold(body: ModeBottomSheet())),
                ]) {
                  final before = errors.length;
                  await tester.pumpWidget(
                    wrapResponsive(
                      child: entry.$2,
                      surfaceSize: size,
                      textScale: scale,
                      isDark: isDark,
                    ),
                  );
                  await tester.pump(const Duration(milliseconds: 50));
                  if (errors.length > before) {
                    errors[before] =
                        '[${entry.$1} ${size.width}x${size.height} s=$scale dark=$isDark] ${errors[before]}';
                  }
                }
              }
            }
          }
          await tester.binding.setSurfaceSize(null);
          expect(
            errors,
            isEmpty,
            reason: 'Widget responsive/theme errors:\n${errors.join('\n')}',
          );
        } finally {
          FlutterError.onError = prevOnError;
        }
      },
    );

    testWidgets(
      'PinEntryScreen completes set+confirm PIN flow and handles mismatch reset safely',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(412, 915));
        var unlocked = false;

        await tester.pumpWidget(
          wrapResponsive(
            surfaceSize: const Size(412, 915),
            textScale: 1.0,
            isDark: false,
            child: PinEntryScreen(
              title: 'Create PIN',
              message: 'Set a 6-digit PIN',
              isSettingPin: true,
              onSuccess: () => unlocked = true,
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Set New PIN'), findsOneWidget);

        // First entry: 123456
        for (final digit in ['1', '2', '3', '4', '5', '6']) {
          await tester.tap(find.text(digit));
          await tester.pump(const Duration(milliseconds: 10));
        }
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text('Confirm PIN'), findsOneWidget);

        // Mismatch confirm: 654321 -> resets to Set New PIN with error
        for (final digit in ['6', '5', '4', '3', '2', '1']) {
          await tester.tap(find.text(digit));
          await tester.pump(const Duration(milliseconds: 10));
        }
        await tester.pump(const Duration(milliseconds: 250));
        expect(unlocked, isFalse);
        expect(find.text('PINs do not match. Try again.'), findsOneWidget);

        // Matching entry + confirm: 246810
        for (final round in [0, 1]) {
          for (final digit in ['2', '4', '6', '8', '1', '0']) {
            await tester.tap(find.text(digit));
            await tester.pump(const Duration(milliseconds: 10));
          }
          await tester.pump(Duration(milliseconds: round == 0 ? 250 : 300));
        }

        expect(unlocked, isTrue);
        expect(await SecurityService().validatePinRaw('246810'), isTrue);
        await tester.binding.setSurfaceSize(null);
      },
    );
  });
}
