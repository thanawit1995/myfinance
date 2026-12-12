import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/accounts/presentation/account_detail_screen.dart';
import 'package:myfinance/features/accounts/presentation/credit_card_summary_screen.dart';
import 'package:myfinance/features/import/presentation/import_history_screen.dart';
import 'package:myfinance/features/import/presentation/import_wizard_screen.dart';
import 'package:myfinance/features/income_tracker/presentation/accrued_income_screen.dart';
import 'package:myfinance/features/investments/presentation/asset_form_dialog.dart';
import 'package:myfinance/features/investments/presentation/dividend_income_dialog.dart';
import 'package:myfinance/features/investments/presentation/lot_inspection_screen.dart';
import 'package:myfinance/features/investments/presentation/monthly_valuation_screen.dart';
import 'package:myfinance/features/investments/presentation/portfolio_screen.dart';
import 'package:myfinance/features/reports/presentation/reports_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Future<({AppDatabase db, Account thbAccount, Account ccAccount, Asset asset})>
      createSeededPhase4Db() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime.now();
    final seedDate = DateTime(now.year, now.month, 5, 10, 0);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-thb-p4',
            name: 'SCB Saving P4',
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
            id: 'acc-usd-p4',
            name: 'Dime USD',
            accountType: 'brokerage',
            currencyCode: 'USD',
            isDomestic: false,
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-cc-p4',
            name: 'KBank Platinum',
            accountType: 'credit_card',
            currencyCode: 'THB',
            isDomestic: true,
            creditLimitSatang: const Value(5000000),
            closingDay: const Value(20),
            dueDay: const Value(10),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.assets).insert(
          AssetsCompanion.insert(
            id: 'asset-nvda-p4',
            symbol: 'NVDA',
            name: 'NVIDIA Corporation',
            assetType: 'foreign_stock',
            currencyCode: 'USD',
            defaultAccountId: 'acc-usd-p4',
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-buy-p4',
            transactionType: 'expense',
            sourceAccountId: const Value('acc-usd-p4'),
            amountOriginalSatang: 100000,
            currencyCode: 'USD',
            fxRate: const Value('35.000000'),
            amountThbSatang: 3500000,
            transactionDate: seedDate,
            note: const Value('ซื้อ NVDA'),
            tag: const Value('investment_buy:asset-nvda-p4'),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-sell-p4',
            transactionType: 'income',
            sourceAccountId: const Value('acc-usd-p4'),
            amountOriginalSatang: 50000,
            currencyCode: 'USD',
            fxRate: const Value('35.000000'),
            amountThbSatang: 1750000,
            transactionDate: seedDate,
            note: const Value('ขาย NVDA'),
            tag: const Value('investment_sell:asset-nvda-p4'),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-cc-p4',
            transactionType: 'expense',
            sourceAccountId: const Value('acc-cc-p4'),
            amountOriginalSatang: 250000,
            currencyCode: 'THB',
            amountThbSatang: 250000,
            transactionDate: seedDate,
            note: const Value('ทดสอบรูดบัตร'),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-accrued-p4',
            transactionType: 'income',
            sourceAccountId: const Value(null),
            amountOriginalSatang: 1000000,
            currencyCode: 'THB',
            amountThbSatang: 1000000,
            expectedAmountSatang: const Value(1000000),
            isCleared: const Value(false),
            workPeriod: Value('${now.year}-${now.month.toString().padLeft(2, '0')}'),
            transactionDate: seedDate,
            note: const Value('ค่าเวรทดสอบ P4'),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.investmentLots).insert(
          InvestmentLotsCompanion.insert(
            id: 'lot-p4-1',
            assetId: 'asset-nvda-p4',
            buyTransactionId: 'tx-buy-p4',
            buyDate: seedDate,
            quantity: '10.00000000',
            remainingQuantity: '6.00000000',
            costPerUnitOriginalSatang: 10000,
            fxRate: '35.000000',
            costPerUnitThbSatang: 350000,
            pricePerUnitOriginal: const Value('100.0000'),
            feeThbSatang: 5000,
            totalCostThbSatang: const Value(3505000),
            remainingCostThbSatang: const Value(2103000),
            status: 'partially_closed',
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.investmentSales).insert(
          InvestmentSalesCompanion.insert(
            id: 'sale-p4-1',
            sellTransactionId: 'tx-sell-p4',
            lotId: 'lot-p4-1',
            sellDate: seedDate,
            quantitySold: '4.00000000',
            sellPriceThbSatang: 1750000,
            costThbSatang: 1400000,
            realizedGainLossThbSatang: 350000,
            priceGainLossThbSatang: const Value(350000),
            fxGainLossThbSatang: const Value(0),
            feeThbSatang: 0,
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    await db.into(db.importBatches).insert(
          ImportBatchesCompanion.insert(
            id: 'batch-p4-1',
            fileName: 'notion_expense_oct.csv',
            templateType: const Value('notion_expense'),
            totalImported: 12,
            importedAt: seedDate,
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );

    final thbAcc = await (db.select(db.accounts)..where((a) => a.id.equals('acc-thb-p4'))).getSingle();
    final ccAcc = await (db.select(db.accounts)..where((a) => a.id.equals('acc-cc-p4'))).getSingle();
    final asset = await (db.select(db.assets)..where((a) => a.id.equals('asset-nvda-p4'))).getSingle();

    return (db: db, thbAccount: thbAcc, ccAccount: ccAcc, asset: asset);
  }

  Widget buildApp(AppDatabase db, ThemeData theme, Widget home) {
    return ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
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

  group('Phase 4 Secondary Screens & Dialogs across 4 themes & PC/Mobile', () {
    final matrix = [
      (
        label: 'VAULT Light Mobile (390x844)',
        size: const Size(390, 844),
        theme: VaultTheme.lightTheme,
        isMobile: true,
      ),
      (
        label: 'VAULT Dark PC (1280x900)',
        size: const Size(1280, 900),
        theme: VaultTheme.darkTheme,
        isMobile: false,
      ),
      (
        label: 'Lumi Light Mobile (390x844)',
        size: const Size(390, 844),
        theme: LumiTheme.lightTheme,
        isMobile: true,
      ),
      (
        label: 'Lumi Dark PC (1280x900)',
        size: const Size(1280, 900),
        theme: LumiTheme.darkTheme,
        isMobile: false,
      ),
    ];

    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    for (final cfg in matrix) {
      testWidgets(
        'renders Investments, Reports, Import & Detail screens cleanly in ${cfg.label}',
        (tester) async {
          tester.view.physicalSize = cfg.size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final seeded = await createSeededPhase4Db();
          final db = seeded.db;

          // 1. AssetFormDialog
          await tester.pumpWidget(buildApp(db, cfg.theme, const AssetFormDialog()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('เพิ่มสินทรัพย์ใหม่'), findsOneWidget);

          // 2. DividendIncomeDialog
          await tester.pumpWidget(
            buildApp(db, cfg.theme, DividendIncomeDialog(initialAsset: seeded.asset)),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('บันทึกเงินปันผล/ดอกเบี้ย'), findsOneWidget);

          // 3. LotInspectionScreen + Adaptive Edit Lot Modal
          await tester.pumpWidget(
            buildApp(db, cfg.theme, LotInspectionScreen(asset: seeded.asset)),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Lot #1'), findsOneWidget);

          await tester.tap(find.byTooltip('แก้ไขรายการซื้อ Lot นี้'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('แก้ไขข้อมูล Lot ซื้อ'), findsOneWidget);
          if (cfg.isMobile) {
            expect(find.byType(BottomSheet), findsOneWidget);
          } else {
            expect(find.byType(Dialog), findsOneWidget);
          }
          await tester.tap(find.text('ยกเลิก'));
          await tester.pumpAndSettle();

          // 4. MonthlyValuationScreen
          await tester.pumpWidget(
            buildApp(db, cfg.theme, const MonthlyValuationScreen()),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('NVDA'), findsOneWidget);

          // 5. PortfolioScreen (verify builds cleanly with adaptive portfolio dialog)
          await tester.pumpWidget(buildApp(db, cfg.theme, const PortfolioScreen()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // 6. ReportsScreen
          await tester.pumpWidget(buildApp(db, cfg.theme, const ReportsScreen()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('ระบบรายงานการเงิน (7 Reports)'), findsOneWidget);

          // Switch to Tax preparation report (index 5) and check CE+BE year label
          await tester.ensureVisible(find.text('6. ชุดเตรียมยื่นภาษี'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('6. ชุดเตรียมยื่นภาษี'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final cy = DateTime.now().year;
          expect(find.textContaining('ปีภาษี $cy (พ.ศ. ${cy + 543})'), findsOneWidget);

          // 7. ImportWizardScreen & ImportHistoryScreen
          await tester.pumpWidget(buildApp(db, cfg.theme, const ImportWizardScreen()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('นำเข้าข้อมูล (CSV / Excel)'), findsOneWidget);

          await tester.pumpWidget(buildApp(db, cfg.theme, const ImportHistoryScreen()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('notion_expense_oct.csv'), findsOneWidget);

          // 8. AccountDetailScreen + Edit Account Adaptive Modal
          await tester.pumpWidget(
            buildApp(db, cfg.theme, AccountDetailScreen(account: seeded.thbAccount)),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('SCB Saving P4'), findsOneWidget);

          await tester.tap(find.byTooltip('แก้ไขบัญชี (ชื่อและไอคอน)'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('แก้ไขบัญชี'), findsOneWidget);
          await tester.tap(find.text('ยกเลิก'));
          await tester.pumpAndSettle();

          // 9. CreditCardSummaryScreen
          await tester.pumpWidget(
            buildApp(db, cfg.theme, CreditCardSummaryScreen(account: seeded.ccAccount)),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('KBank Platinum'), findsOneWidget);

          // 10. AccruedIncomeScreen (uses CE year in period title)
          await tester.pumpWidget(buildApp(db, cfg.theme, const AccruedIncomeScreen()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('ค่าเวรทดสอบ P4'), findsOneWidget);
          expect(find.textContaining('พ.ศ.'), findsNothing);

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          await db.close();
        },
      );
    }
  });
}
