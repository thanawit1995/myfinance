import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/services/notification_config.dart';
import 'package:myfinance/core/sync/auth_service.dart'
    show AuthService, authServiceProvider, currentUserProvider;
import 'package:myfinance/core/theme/app_theme_style.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/core/widgets/app_dropdown.dart';
import 'package:myfinance/features/settings/presentation/notification_settings_screen.dart';
import 'package:myfinance/features/settings/presentation/settings_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService implements AuthService {
  @override
  bool get isLoggedIn => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Future<AppDatabase> createSeededDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime.now();
    final nearestDueDay = now.add(const Duration(days: 1)).day;

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'cc-1',
            name: 'SCB CardX',
            accountType: 'credit_card',
            currencyCode: 'THB',
            isDomestic: true,
            dueDay: Value(nearestDueDay),
            closingDay: const Value(5),
            createdAt: now,
            updatedAt: now,
          ),
        );

    return db;
  }

  Widget buildApp({
    required AppDatabase db,
    required AppThemeStyle style,
    required ThemeMode mode,
  }) {
    final lightTheme =
        style == AppThemeStyle.lumi ? LumiTheme.lightTheme : VaultTheme.lightTheme;
    final darkTheme =
        style == AppThemeStyle.lumi ? LumiTheme.darkTheme : VaultTheme.darkTheme;

    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        authServiceProvider.overrideWithValue(_FakeAuthService()),
        currentUserProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        key: ValueKey('${style.name}_${mode.name}'),
        locale: const Locale('th'),
        supportedLocales: const [Locale('th'), Locale('en')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: lightTheme,
        darkTheme: darkTheme,
        themeMode: mode,
        home: const NotificationSettingsScreen(),
      ),
    );
  }

  group('NotificationSettingsScreen widget tests', () {
    testWidgets('renders cleanly across all 4 color states and mobile/desktop layouts',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      final combos = [
        (AppThemeStyle.vault, ThemeMode.light),
        (AppThemeStyle.vault, ThemeMode.dark),
        (AppThemeStyle.lumi, ThemeMode.light),
        (AppThemeStyle.lumi, ThemeMode.dark),
      ];
      final sizes = [
        const Size(390, 844),
        const Size(1280, 900),
      ];

      for (final size in sizes) {
        for (final (style, mode) in combos) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(buildApp(db: db, style: style, mode: mode));
          await tester.pumpAndSettle();

          expect(find.text('การแจ้งเตือน'), findsOneWidget);
          expect(find.byKey(const Key('notif_master_switch')), findsOneWidget);
          expect(find.byKey(const Key('notif_test_btn')), findsNothing);
          expect(find.text('ทดสอบ'), findsNothing);
          expect(find.byType(AppDropdownButton<int>), findsNWidgets(3));
          expect(find.byType(PopupMenuButton<int>), findsNothing);
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('persists master and category toggles and updates upcoming schedule',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildApp(db: db, style: AppThemeStyle.lumi, mode: ThemeMode.light),
      );
      await tester.pumpAndSettle();

      // Scroll down to Upcoming Schedule -> should show SCB CardX and daily reminder
      await tester.scrollUntilVisible(
        find.textContaining('SCB CardX'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('SCB CardX'), findsWidgets);

      // Scroll back up to CC switch and toggle off
      await tester.scrollUntilVisible(
        find.byKey(const Key('notif_cc_switch')),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('notif_cc_switch')));
      await tester.pumpAndSettle();

      final cfgAfterCcOff = await NotificationConfig.load();
      expect(cfgAfterCcOff.creditCardEnabled, isFalse);
      expect(find.textContaining('SCB CardX'), findsNothing);

      // Scroll back up to master switch and toggle off -> hides category cards
      await tester.scrollUntilVisible(
        find.byKey(const Key('notif_master_switch')),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('notif_master_switch')));
      await tester.pumpAndSettle();

      final cfgAfterMasterOff = await NotificationConfig.load();
      expect(cfgAfterMasterOff.enabled, isFalse);
      expect(find.byKey(const Key('notif_test_btn')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('changes lead days via AppDropdownButton and persists config',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildApp(db: db, style: AppThemeStyle.vault, mode: ThemeMode.light),
      );
      await tester.pumpAndSettle();

      // Open credit card lead-days AppDropdownButton (first dropdown)
      await tester.tap(find.byType(AppDropdownButton<int>).first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('เตือนล่วงหน้า 7 วัน').last);
      await tester.pumpAndSettle();

      final cfg = await NotificationConfig.load();
      expect(cfg.creditCardDaysBefore, equals(7));
      expect(tester.takeException(), isNull);
    });

    testWidgets('caps upcoming schedule preview to 3 items and expands cleanly',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      final now = DateTime.now();
      for (int i = 2; i <= 4; i++) {
        await db.into(db.accounts).insert(
              AccountsCompanion.insert(
                id: 'cc-$i',
                name: 'Card $i',
                accountType: 'credit_card',
                currencyCode: 'THB',
                isDomestic: true,
                dueDay: Value(20 + i),
                closingDay: const Value(5),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
      addTearDown(db.close);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildApp(db: db, style: AppThemeStyle.vault, mode: ThemeMode.dark),
      );
      await tester.pumpAndSettle();

      final toggleBtn = find.byKey(const Key('notif_toggle_all_upcoming'));
      await tester.scrollUntilVisible(
        toggleBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('ดูทั้งหมด ('), findsOneWidget);

      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      expect(find.text('ย่อรายการ'), findsOneWidget);

      await tester.ensureVisible(toggleBtn);
      await tester.pumpAndSettle();
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('ดูทั้งหมด ('), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('SettingsScreen Android-only menu visibility', () {
    testWidgets('hides Widget and Notifications tiles on non-Android platforms',
        variant: TargetPlatformVariant.only(TargetPlatform.windows),
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            authServiceProvider.overrideWithValue(_FakeAuthService()),
            currentUserProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            locale: const Locale('th'),
            supportedLocales: const [Locale('th'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: VaultTheme.lightTheme,
            home: SettingsScreen(
              currentLocale: const Locale('th'),
              onLocaleChanged: (_) {},
              currentThemeMode: ThemeMode.light,
              onThemeModeChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settings_widget_tile')), findsNothing);
      expect(find.byKey(const Key('settings_notifications_tile')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows Widget and Notifications tiles on Android APK',
        variant: TargetPlatformVariant.only(TargetPlatform.android),
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            authServiceProvider.overrideWithValue(_FakeAuthService()),
            currentUserProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            locale: const Locale('th'),
            supportedLocales: const [Locale('th'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: VaultTheme.lightTheme,
            home: SettingsScreen(
              currentLocale: const Locale('th'),
              onLocaleChanged: (_) {},
              currentThemeMode: ThemeMode.light,
              onThemeModeChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settings_widget_tile')), findsOneWidget);
      expect(
        find.byKey(const Key('settings_notifications_tile')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
