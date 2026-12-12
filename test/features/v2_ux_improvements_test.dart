import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/security/auth_provider.dart';
import 'package:myfinance/core/security/auth_service.dart' as sec_auth;
import 'package:myfinance/core/sync/auth_service.dart' as cloud_auth;
import 'package:myfinance/core/theme/app_theme_style.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/core/widgets/app_dropdown.dart';
import 'package:myfinance/core/widgets/main_shell.dart';
import 'package:myfinance/features/auth/login_screen.dart';
import 'package:myfinance/features/investments/presentation/portfolio_screen.dart';
import 'package:myfinance/features/settings/presentation/settings_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget wrapMaterial({
    required ThemeData theme,
    required Widget child,
    List<Override> overrides = const [],
  }) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: theme,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('th'), Locale('en')],
        locale: const Locale('th'),
        home: child,
      ),
    );
  }

  group('v2.0 UX & Feature Improvements', () {
    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('AppDropdownFormField & AppDropdownButton pop out, render rounded menu, and select nullable/non-null items', (tester) async {
      String? selectedFormVal = 'b';
      int selectedYear = 2026;

      for (final theme in [VaultTheme.lightTheme, LumiTheme.darkTheme]) {
        await tester.pumpWidget(
          wrapMaterial(
            theme: theme,
            child: StatefulBuilder(
              builder: (ctx, setState) => Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      AppDropdownFormField<String?>(
                        initialValue: selectedFormVal,
                        decoration: const InputDecoration(labelText: 'บัญชี'),
                        items: const [
                          DropdownMenuItem<String?>(value: null, child: Text('ทุกบัญชี')),
                          DropdownMenuItem<String?>(value: 'a', child: Text('กสิกรไทย')),
                          DropdownMenuItem<String?>(value: 'b', child: Text('ไทยพาณิชย์')),
                        ],
                        onChanged: (v) => setState(() => selectedFormVal = v),
                      ),
                      const SizedBox(height: 16),
                      AppDropdownButton<int>(
                        value: selectedYear,
                        items: const [
                          DropdownMenuItem(value: 2025, child: Text('ปี 2025')),
                          DropdownMenuItem(value: 2026, child: Text('ปี 2026')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => selectedYear = v);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap AppDropdownFormField and pick the nullable "ทุกบัญชี" item
        await tester.tap(find.text('ไทยพาณิชย์'));
        await tester.pumpAndSettle();
        expect(find.text('ทุกบัญชี'), findsOneWidget);
        await tester.tap(find.text('ทุกบัญชี'));
        await tester.pumpAndSettle();
        expect(selectedFormVal, isNull);
        expect(find.text('ทุกบัญชี'), findsOneWidget);

        // Tap AppDropdownButton and pick 2025
        await tester.tap(find.text('ปี 2026'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ปี 2025'));
        await tester.pumpAndSettle();
        expect(selectedYear, 2025);

        // Reset for next theme iteration
        selectedFormVal = 'b';
        selectedYear = 2026;
      }
    });

    testWidgets('PortfolioScreen uses sliding pill switch (Key portfolio_mode_switcher) without overflow', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(() async => db.close());

      final now = DateTime(2026, 12, 10, 10, 0);
      await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              id: 'acc-1',
              name: 'Dime',
              accountType: 'bank',
              currencyCode: 'THB',
              isDomestic: true,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.into(db.investmentPortfolios).insert(
            InvestmentPortfoliosCompanion.insert(
              id: 'port-dca',
              name: 'พอร์ต DCA',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.into(db.assets).insert(
            AssetsCompanion.insert(
              id: 'asset-bdms',
              symbol: 'BDMS',
              name: 'BDMS',
              assetType: 'thai_stock',
              currencyCode: 'THB',
              defaultAccountId: 'acc-1',
              portfolioId: const Value('port-dca'),
              createdAt: now,
              updatedAt: now,
            ),
          );

      await tester.pumpWidget(
        wrapMaterial(
          theme: VaultTheme.lightTheme,
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const PortfolioScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.byKey(const Key('portfolio_mode_switcher')), findsOneWidget);
      await tester.tap(find.byKey(const Key('portfolio_mode_portfolio_btn')));
      await tester.pumpAndSettle();
      expect(find.text('พอร์ต DCA'), findsWidgets);

      await tester.tap(find.byKey(const Key('portfolio_mode_category_btn')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('MainShell back navigation after tapping Home shortcut returns to Home instead of exiting', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(() async => db.close());
      final auth = sec_auth.AuthService(secureStorage: const FlutterSecureStorage());

      await tester.pumpWidget(
        wrapMaterial(
          theme: VaultTheme.lightTheme,
          overrides: [
            databaseProvider.overrideWithValue(db),
            authServiceProvider.overrideWithValue(auth),
            cloud_auth.currentUserProvider.overrideWithValue(null),
          ],
          child: MainShell(
            currentLocale: const Locale('th'),
            onLocaleChanged: (_) {},
            currentThemeMode: ThemeMode.light,
            onThemeModeChanged: (_) {},
            currentThemeStyle: AppThemeStyle.vault,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Master Budget card shortcut on Home -> goes to Money (Budget sub-tab)
      await tester.tap(find.text('MASTER BUDGET'));
      await tester.pumpAndSettle();
      expect(find.text('งบประมาณรายเดือน'), findsOneWidget);

      // Trigger system back / swipe back -> should return to Home, NOT show exit snackbar
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('MASTER BUDGET'), findsOneWidget);
      expect(find.text('ปัดหรือกดย้อนกลับอีกครั้งเพื่อออกจากแอป'), findsNothing);
    });

    testWidgets('LoginScreen shows "เข้าสู่ระบบสำเร็จ" with email when Google user is signed in', (tester) async {
      const mockUser = User(
        id: 'user-123',
        appMetadata: {},
        userMetadata: {},
        aud: 'authenticated',
        createdAt: '2026-12-12T00:00:00Z',
        email: 'ours.user@gmail.com',
      );

      await tester.pumpWidget(
        wrapMaterial(
          theme: LumiTheme.lightTheme,
          overrides: [
            cloud_auth.currentUserProvider.overrideWithValue(mockUser),
          ],
          child: const LoginScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login_success_card')), findsOneWidget);
      expect(find.text('เข้าสู่ระบบสำเร็จ'), findsOneWidget);
      expect(find.text('ours.user@gmail.com'), findsOneWidget);
      expect(find.text('กลับไปใช้งานแอป'), findsOneWidget);
    });

    testWidgets('SettingsScreen no longer displays Lumi custom mascot or card background section', (tester) async {
      final db = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(() async => db.close());
      final auth = sec_auth.AuthService(secureStorage: const FlutterSecureStorage());

      await tester.pumpWidget(
        wrapMaterial(
          theme: LumiTheme.lightTheme,
          overrides: [
            databaseProvider.overrideWithValue(db),
            authServiceProvider.overrideWithValue(auth),
            cloud_auth.currentUserProvider.overrideWithValue(null),
          ],
          child: SettingsScreen(
            currentLocale: const Locale('th'),
            onLocaleChanged: (_) {},
            currentThemeMode: ThemeMode.light,
            onThemeModeChanged: (_) {},
            currentThemeStyle: AppThemeStyle.lumi,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ปรับแต่งธีม LUMI (รูปภาพ)'), findsNothing);
      expect(find.text('รูปมาสคอตใหญ่ (งบประมาณ)'), findsNothing);
      expect(find.text('พื้นหลังการ์ดงบประมาณ'), findsNothing);
    });
  });
}
