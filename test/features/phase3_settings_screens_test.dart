import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/security/auth_provider.dart';
import 'package:myfinance/core/security/auth_service.dart';
import 'package:myfinance/core/sync/auth_service.dart' show currentUserProvider;
import 'package:myfinance/core/theme/app_theme_style.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/core/widgets/pin_lock_dialog.dart';
import 'package:myfinance/features/categories/presentation/categories_screen.dart';
import 'package:myfinance/features/financial_health/presentation/insurance_form_dialog.dart';
import 'package:myfinance/features/financial_health/presentation/liabilities_insurance_screen.dart';
import 'package:myfinance/features/financial_health/presentation/liability_form_dialog.dart';
import 'package:myfinance/features/insurance/presentation/insurance_policies_screen.dart';
import 'package:myfinance/features/remittance/presentation/foreign_remittance_screen.dart';
import 'package:myfinance/features/settings/presentation/settings_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Future<AppDatabase> createSeededPhase3Db() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime.now();
    final seedDate = DateTime(now.year, 6, 15, 10, 0);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-thb',
            name: 'SCB Saving',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            isDefault: const Value(true),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-usd',
            name: 'Charles Schwab',
            accountType: 'brokerage',
            currencyCode: 'USD',
            isDomestic: false,
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-test-exp',
            nameTh: 'ค่ากาแฟทดสอบ',
            nameEn: 'Test Coffee',
            categoryType: 'expense',
            isSystem: const Value(true),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-test-inc',
            nameTh: 'รายได้เสริมทดสอบ',
            nameEn: 'Test Side Income',
            categoryType: 'income',
            isSystem: const Value(true),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.liabilities).insert(
          LiabilitiesCompanion.insert(
            id: 'debt-home',
            name: 'สินเชื่อบ้าน ธอส.',
            liabilityType: 'mortgage',
            remainingPrincipalSatang: 250000000,
            monthlyPaymentSatang: 1450000,
            interestRatePercent: '3.25',
            isShortTerm: false,
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.insurancePolicies).insert(
          InsurancePoliciesCompanion.insert(
            id: 'pol-health',
            policyName: 'AIA เหมาจ่าย 10 ล้าน',
            insuranceType: 'health',
            sumInsuredSatang: 100000000,
            medicalCoverageSatang: 1000000000,
            annualPremiumSatang: 3500000,
            paymentDueMonth: const Value(7),
            paymentDueDay: const Value(15),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.foreignRemittances).insert(
          ForeignRemittancesCompanion.insert(
            id: 'rem-1',
            remittanceTransactionId: 'tx-rem-1',
            sourceAccountId: 'acc-usd',
            destinationAccountId: const Value('acc-thb'),
            amountOriginalSatang: 100000,
            currencyCode: 'USD',
            fxRate: '34.500000',
            amountThbSatang: 3450000,
            taxYearEarned: Value(now.year - 1),
            taxYearRemitted: Value(now.year),
            incomeSourceType: const Value('dividend'),
            isPrincipal: const Value(false),
            remittanceDate: seedDate,
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    return db;
  }

  Widget buildApp(
    AppDatabase db,
    AuthService authService,
    ThemeData theme,
    Widget home,
  ) {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        authServiceProvider.overrideWithValue(authService),
        currentUserProvider.overrideWithValue(null),
      ],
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
        home: home,
      ),
    );
  }

  group('Phase 3 Settings & Sub-screens across 4 themes & PC/Mobile', () {
    late AuthService authService;

    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      authService = AuthService(secureStorage: const FlutterSecureStorage());
    });

    final matrix = [
      (
        label: 'VAULT Light Mobile (390x844)',
        size: const Size(390, 844),
        theme: VaultTheme.lightTheme,
        style: AppThemeStyle.vault,
        mode: ThemeMode.light,
        isMobile: true,
      ),
      (
        label: 'VAULT Dark PC (1280x900)',
        size: const Size(1280, 900),
        theme: VaultTheme.darkTheme,
        style: AppThemeStyle.vault,
        mode: ThemeMode.dark,
        isMobile: false,
      ),
      (
        label: 'Lumi Light Mobile (390x844)',
        size: const Size(390, 844),
        theme: LumiTheme.lightTheme,
        style: AppThemeStyle.lumi,
        mode: ThemeMode.light,
        isMobile: true,
      ),
      (
        label: 'Lumi Dark PC (1280x900)',
        size: const Size(1280, 900),
        theme: LumiTheme.darkTheme,
        style: AppThemeStyle.lumi,
        mode: ThemeMode.dark,
        isMobile: false,
      ),
    ];

    for (final cfg in matrix) {
      testWidgets(
        'renders Settings, PinLock, Liabilities, Insurance, Categories & Remittance cleanly in ${cfg.label}',
        (tester) async {
          tester.view.physicalSize = cfg.size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final db = await createSeededPhase3Db();
          final currentYear = DateTime.now().year;
          final currentBeYear = currentYear + 543;

          // 1. SettingsScreen
          await tester.pumpWidget(
            buildApp(
              db,
              authService,
              cfg.theme,
              SettingsScreen(
                currentLocale: const Locale('th'),
                onLocaleChanged: (_) {},
                currentThemeMode: cfg.mode,
                onThemeModeChanged: (_) {},
                currentThemeStyle: cfg.style,
                onThemeStyleChanged: (_) {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('การตั้งค่า'), findsOneWidget);
          final versionFinder = find.text('OURS v2.0.0\nOur money, our journey.');
          await tester.scrollUntilVisible(
            versionFinder,
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(versionFinder, findsOneWidget);

          // 2. PinLockDialog
          await tester.pumpWidget(
            buildApp(
              db,
              authService,
              cfg.theme,
              Builder(
                builder: (ctx) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => PinLockDialog.show(ctx),
                    child: const Text('Open PIN Lock'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open PIN Lock'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('กรุณาใส่รหัส PIN 6 หลัก'), findsOneWidget);
          await tester.tap(find.text('ยกเลิก / ย้อนกลับ'));
          await tester.pumpAndSettle();

          // 3. LiabilitiesInsuranceScreen + LiabilityFormDialog + InsuranceFormDialog
          await tester.pumpWidget(
            buildApp(db, authService, cfg.theme, const LiabilitiesInsuranceScreen()),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('สินเชื่อบ้าน ธอส.'), findsOneWidget);

          await tester.tap(find.text('เพิ่มหนี้สิน'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(LiabilityFormDialog), findsOneWidget);
          expect(find.text('เพิ่มรายการหนี้สินใหม่'), findsOneWidget);
          if (cfg.isMobile) {
            expect(find.byType(BottomSheet), findsOneWidget);
          } else {
            expect(find.byType(Dialog), findsOneWidget);
          }
          await tester.tap(find.text('ยกเลิก'));
          await tester.pumpAndSettle();

          await tester.pumpWidget(
            buildApp(
              db,
              authService,
              cfg.theme,
              Builder(
                builder: (ctx) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => InsuranceFormDialog.show(ctx),
                    child: const Text('Open Insurance Form'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open Insurance Form'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('เพิ่มกรมธรรม์ประกันใหม่'), findsOneWidget);
          await tester.tap(find.text('ยกเลิก'));
          await tester.pumpAndSettle();

          // 4. InsurancePoliciesScreen
          await tester.pumpWidget(
            buildApp(db, authService, cfg.theme, const InsurancePoliciesScreen()),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('AIA เหมาจ่าย 10 ล้าน'), findsOneWidget);

          // 5. CategoriesScreen (Expense & Income tabs)
          await tester.pumpWidget(
            buildApp(db, authService, cfg.theme, const CategoriesScreen()),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('หมวดหมู่รายจ่าย'), findsOneWidget);
          expect(find.text('หมวดหมู่รายรับ'), findsOneWidget);

          await tester.tap(find.text('หมวดหมู่รายรับ'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('เงินเดือน'), findsWidgets);

          // 6. ForeignRemittanceScreen + Days dialog
          await tester.pumpWidget(
            buildApp(db, authService, cfg.theme, const ForeignRemittanceScreen()),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            find.textContaining('ปี $currentYear (พ.ศ. $currentBeYear)'),
            findsWidgets,
          );

          await tester.tap(find.text('จำนวนวัน'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('จำนวนวันที่อยู่ในไทย'), findsOneWidget);
          await tester.tap(find.text('ยกเลิก'));
          await tester.pumpAndSettle();

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          await db.close();
        },
      );
    }
  });
}
