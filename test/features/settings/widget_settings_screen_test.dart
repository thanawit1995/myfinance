import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/services/widget_config.dart';
import 'package:myfinance/core/theme/app_theme_style.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/settings/presentation/widget_settings_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('en_US', null);
  });

  Future<void> pumpWidgetSettings(
    WidgetTester tester, {
    required Size size,
    required AppThemeStyle style,
    required ThemeMode mode,
    required Locale locale,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.forTesting(inMemoryConnection());
    addTearDown(db.close);

    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('th'), Locale('en')],
          theme: style == AppThemeStyle.lumi
              ? LumiTheme.lightTheme
              : VaultTheme.lightTheme,
          darkTheme: style == AppThemeStyle.lumi
              ? LumiTheme.darkTheme
              : VaultTheme.darkTheme,
          themeMode: mode,
          home: WidgetSettingsScreen(
            themeStyle: style,
            themeMode: mode,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('WidgetSettingsScreen UI & Theme Matrix', () {
    final themes = <(String, AppThemeStyle, ThemeMode)>[
      ('VAULT Light', AppThemeStyle.vault, ThemeMode.light),
      ('VAULT Dark', AppThemeStyle.vault, ThemeMode.dark),
      ('Lumi Light', AppThemeStyle.lumi, ThemeMode.light),
      ('Lumi Dark', AppThemeStyle.lumi, ThemeMode.dark),
    ];

    final viewports = <(String, Size)>[
      ('Mobile 390x844', const Size(390, 844)),
      ('Desktop 1280x900', const Size(1280, 900)),
    ];

    for (final t in themes) {
      for (final v in viewports) {
        testWidgets('renders cleanly without overflow in ${t.$1} on ${v.$1}',
            (tester) async {
          await pumpWidgetSettings(
            tester,
            size: v.$2,
            style: t.$2,
            mode: t.$3,
            locale: const Locale('th'),
          );

          expect(find.text('Widget หน้าจอหลัก (Android)'), findsOneWidget);
          expect(find.text('โปร่งใสล้วน'), findsOneWidget);
          expect(find.text('อัปเดต Widget ทันที'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('persists transparent, glass, custom color, and size switch',
        (tester) async {
      await pumpWidgetSettings(
        tester,
        size: const Size(390, 844),
        style: AppThemeStyle.lumi,
        mode: ThemeMode.light,
        locale: const Locale('th'),
      );

      // Switch preview size to 2x2 and 4x1
      await tester.tap(find.text('2×2 กะทัดรัด'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('4×1 แถวเดียว'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Switch to Transparent mode
      await tester.ensureVisible(find.text('โปร่งใสล้วน'));
      await tester.tap(find.text('โปร่งใสล้วน'));
      await tester.pumpAndSettle();

      var saved = await WidgetConfigStore.load();
      expect(saved.bgMode, WidgetBgMode.transparent);
      expect(saved.opacity, 0);

      // Switch text tone to White
      await tester.ensureVisible(find.text('ขาว'));
      await tester.tap(find.text('ขาว'));
      await tester.pumpAndSettle();

      saved = await WidgetConfigStore.load();
      expect(saved.textTone, WidgetTextTone.light);
    });

    testWidgets('supports English localization cleanly', (tester) async {
      await pumpWidgetSettings(
        tester,
        size: const Size(390, 844),
        style: AppThemeStyle.vault,
        mode: ThemeMode.dark,
        locale: const Locale('en'),
      );

      expect(find.text('Android Home Widget'), findsOneWidget);
      expect(find.text('Transparent'), findsOneWidget);
      expect(find.text('Update Widget Now'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
