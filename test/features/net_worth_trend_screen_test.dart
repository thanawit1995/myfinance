import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/sync/auth_service.dart'
    show AuthService, authServiceProvider, currentUserProvider;
import 'package:myfinance/core/theme/app_theme_style.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/summary/presentation/net_worth_trend_screen.dart';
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
    final twoMonthsAgo = DateTime(now.year, now.month - 2, 15);
    final oneMonthAgo = DateTime(now.year, now.month - 1, 15);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-bank',
            name: 'SCB',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            createdAt: twoMonthsAgo,
            updatedAt: twoMonthsAgo,
          ),
        );

    await db.into(db.insurancePolicies).insert(
          InsurancePoliciesCompanion.insert(
            id: 'pol-sav',
            policyName: 'Savings 15/20',
            insuranceType: 'savings',
            sumInsuredSatang: 10000000,
            medicalCoverageSatang: 0,
            annualPremiumSatang: 4500000,
            createdAt: twoMonthsAgo,
            updatedAt: twoMonthsAgo,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-nw-1',
            transactionType: 'income',
            sourceAccountId: const Value('acc-bank'),
            amountOriginalSatang: 5000000,
            currencyCode: 'THB',
            amountThbSatang: 5000000,
            transactionDate: twoMonthsAgo,
            note: const Value('Salary'),
            createdAt: twoMonthsAgo,
            updatedAt: twoMonthsAgo,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-nw-2',
            transactionType: 'expense',
            sourceAccountId: const Value('acc-bank'),
            amountOriginalSatang: 1000000,
            currencyCode: 'THB',
            amountThbSatang: 1000000,
            tag: const Value('policy:pol-sav'),
            transactionDate: oneMonthAgo,
            note: const Value('Insurance Savings'),
            createdAt: oneMonthAgo,
            updatedAt: oneMonthAgo,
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
        home: const NetWorthTrendScreen(),
      ),
    );
  }

  group('NetWorthTrendScreen widget tests', () {
    testWidgets('renders cleanly across all 4 color modes and mobile/desktop sizes',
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
        const Size(390, 844), // OPPO Find X9 mobile
        const Size(1280, 900), // Windows PC
      ];

      for (final size in sizes) {
        for (final (style, mode) in combos) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(buildApp(db: db, style: style, mode: mode));
          await tester.pumpAndSettle();

          expect(find.text('กราฟความมั่งคั่งสุทธิ'), findsOneWidget);
          expect(find.text('฿50,000.00'), findsWidgets);
          expect(find.byType(FilterChip), findsNothing);
          final assetsChip = find.byKey(const Key('net_worth_show_assets_chip'));
          final liabChip = find.byKey(const Key('net_worth_show_liabilities_chip'));
          final insChip = find.byKey(const Key('net_worth_include_insurance_chip'));
          expect(assetsChip, findsOneWidget);
          expect(liabChip, findsOneWidget);
          expect(insChip, findsOneWidget);
          // All 3 toggle pills must stay aligned on a single horizontal row
          final assetsY = tester.getCenter(assetsChip).dy;
          expect(tester.getCenter(liabChip).dy, closeTo(assetsY, 1.0));
          expect(tester.getCenter(insChip).dy, closeTo(assetsY, 1.0));
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('switches ranges and toggles insurance savings & series chips',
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

      // With insurance savings included: ฿40,000 cash + ฿10,000 insurance = ฿50,000.00
      expect(find.text('฿50,000.00'), findsWidgets);

      // Toggle off insurance savings -> Net Worth drops to ฿40,000.00
      await tester.tap(find.byKey(const Key('net_worth_include_insurance_chip')));
      await tester.pumpAndSettle();
      expect(find.text('฿40,000.00'), findsWidgets);

      // Switch range 6M -> 1Y -> All
      await tester.tap(find.byKey(const Key('net_worth_range_y1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('net_worth_range_all')));
      await tester.pumpAndSettle();

      // Toggle Assets and Liabilities chips
      await tester.tap(find.byKey(const Key('net_worth_show_assets_chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('net_worth_show_liabilities_chip')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
