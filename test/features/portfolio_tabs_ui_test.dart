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
import 'package:myfinance/features/investments/presentation/portfolio_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Future<AppDatabase> createSeededPortfolioDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final d2025Buy = DateTime(2025, 11, 10, 10, 0);
    final d2025Sell = DateTime(2025, 12, 18, 14, 30);
    final d2026Buy = DateTime(2026, 5, 12, 9, 30);
    final d2026Sell = DateTime(2026, 11, 20, 15, 0);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-dime',
            name: 'Dime! Save',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            createdAt: d2025Buy,
            updatedAt: d2026Sell,
          ),
        );

    await db.into(db.assets).insert(
          AssetsCompanion.insert(
            id: 'asset-bdms',
            symbol: 'BDMS',
            name: 'Bangkok Dusit Medical Services',
            assetType: 'thai_stock',
            currencyCode: 'THB',
            defaultAccountId: 'acc-dime',
            createdAt: d2025Buy,
            updatedAt: d2026Sell,
          ),
        );

    await db.into(db.assets).insert(
          AssetsCompanion.insert(
            id: 'asset-jepq',
            symbol: 'JEPQ',
            name: 'JPMorgan Nasdaq Equity Premium Income ETF',
            assetType: 'etf',
            currencyCode: 'USD',
            defaultAccountId: 'acc-dime',
            createdAt: d2025Buy,
            updatedAt: d2026Sell,
          ),
        );

    // 2025 BDMS Buy & Partial Sell
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-buy-bdms-2025',
            transactionType: 'expense',
            amountOriginalSatang: 250000,
            currencyCode: 'THB',
            amountThbSatang: 250000,
            sourceAccountId: const Value('acc-dime'),
            assetId: const Value('asset-bdms'),
            tag: const Value('investment_buy:asset-bdms'),
            transactionDate: d2025Buy,
            createdAt: d2025Buy,
            updatedAt: d2025Buy,
          ),
        );

    await db.into(db.investmentLots).insert(
          InvestmentLotsCompanion.insert(
            id: 'lot-bdms-2025',
            assetId: 'asset-bdms',
            buyTransactionId: 'tx-buy-bdms-2025',
            buyDate: d2025Buy,
            quantity: '100.00000000',
            remainingQuantity: '20.00000000',
            costPerUnitOriginalSatang: 2500,
            fxRate: '1.000000',
            costPerUnitThbSatang: 2500,
            pricePerUnitOriginal: const Value('25.00'),
            pricePerUnitThb: const Value('25.00'),
            feeThbSatang: 500,
            totalCostThbSatang: const Value(250000),
            remainingCostThbSatang: const Value(50000),
            status: 'partial',
            createdAt: d2025Buy,
            updatedAt: d2026Sell,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-sell-bdms-2025',
            transactionType: 'income',
            amountOriginalSatang: 112000,
            currencyCode: 'THB',
            amountThbSatang: 112000,
            destinationAccountId: const Value('acc-dime'),
            assetId: const Value('asset-bdms'),
            tag: const Value('investment_sell:asset-bdms'),
            feeThbSatang: const Value(300),
            transactionDate: d2025Sell,
            createdAt: d2025Sell,
            updatedAt: d2025Sell,
          ),
        );

    await db.into(db.investmentSales).insert(
          InvestmentSalesCompanion.insert(
            id: 'sale-bdms-2025',
            sellTransactionId: 'tx-sell-bdms-2025',
            lotId: 'lot-bdms-2025',
            sellDate: d2025Sell,
            quantitySold: '40.00000000',
            sellPriceThbSatang: 112000,
            costThbSatang: 100000,
            realizedGainLossThbSatang: 11700,
            priceGainLossThbSatang: const Value(12000),
            fxGainLossThbSatang: const Value(0),
            feeThbSatang: 300,
            createdAt: d2025Sell,
            updatedAt: d2025Sell,
          ),
        );

    // 2026 BDMS Sell
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-sell-bdms-2026',
            transactionType: 'income',
            amountOriginalSatang: 116000,
            currencyCode: 'THB',
            amountThbSatang: 116000,
            destinationAccountId: const Value('acc-dime'),
            assetId: const Value('asset-bdms'),
            tag: const Value('investment_sell:asset-bdms'),
            feeThbSatang: const Value(400),
            transactionDate: d2026Sell,
            createdAt: d2026Sell,
            updatedAt: d2026Sell,
          ),
        );

    await db.into(db.investmentSales).insert(
          InvestmentSalesCompanion.insert(
            id: 'sale-bdms-2026',
            sellTransactionId: 'tx-sell-bdms-2026',
            lotId: 'lot-bdms-2025',
            sellDate: d2026Sell,
            quantitySold: '40.00000000',
            sellPriceThbSatang: 116000,
            costThbSatang: 100000,
            realizedGainLossThbSatang: 15600,
            priceGainLossThbSatang: const Value(16000),
            fxGainLossThbSatang: const Value(0),
            feeThbSatang: 400,
            createdAt: d2026Sell,
            updatedAt: d2026Sell,
          ),
        );

    // 2026 JEPQ USD Buy
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-buy-jepq-2026',
            transactionType: 'expense',
            amountOriginalSatang: 55000,
            currencyCode: 'USD',
            fxRate: const Value('34.500000'),
            amountThbSatang: 1897500,
            sourceAccountId: const Value('acc-dime'),
            assetId: const Value('asset-jepq'),
            tag: const Value('investment_buy:asset-jepq'),
            transactionDate: d2026Buy,
            createdAt: d2026Buy,
            updatedAt: d2026Buy,
          ),
        );

    await db.into(db.investmentLots).insert(
          InvestmentLotsCompanion.insert(
            id: 'lot-jepq-2026',
            assetId: 'asset-jepq',
            buyTransactionId: 'tx-buy-jepq-2026',
            buyDate: d2026Buy,
            quantity: '10.00000000',
            remainingQuantity: '10.00000000',
            costPerUnitOriginalSatang: 5500,
            fxRate: '34.500000',
            costPerUnitThbSatang: 189750,
            pricePerUnitOriginal: const Value('55.00'),
            pricePerUnitThb: const Value('1897.50'),
            feeThbSatang: 0,
            totalCostThbSatang: const Value(1897500),
            remainingCostThbSatang: const Value(1897500),
            status: 'open',
            createdAt: d2026Buy,
            updatedAt: d2026Buy,
          ),
        );

    await db.into(db.assetPrices).insert(
          AssetPricesCompanion.insert(
            id: 'price-bdms',
            assetId: 'asset-bdms',
            priceDate: d2026Sell,
            marketPriceOriginalSatang: 2900,
            fxRate: '1.000000',
            marketPriceThbSatang: 2900,
            createdAt: d2026Sell,
            updatedAt: d2026Sell,
          ),
        );

    await db.into(db.assetPrices).insert(
          AssetPricesCompanion.insert(
            id: 'price-jepq',
            assetId: 'asset-jepq',
            priceDate: d2026Sell,
            marketPriceOriginalSatang: 5600,
            fxRate: '34.500000',
            marketPriceThbSatang: 193200,
            createdAt: d2026Sell,
            updatedAt: d2026Sell,
          ),
        );

    return db;
  }

  Widget buildPortfolioTestApp(AppDatabase db, ThemeData theme) {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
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
        home: const PortfolioScreen(),
      ),
    );
  }

  Future<void> verifyAllThreePortfolioTabs(WidgetTester tester) async {
    // Tab 1: Holdings
    expect(tester.takeException(), isNull);
    expect(find.text('BDMS'), findsOneWidget);

    // Tab 2: Realized P&L
    await tester.ensureVisible(find.text('กำไรที่รับรู้แล้ว'));
    await tester.tap(find.text('กำไรที่รับรู้แล้ว'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('กำไร/ขาดทุนรับรู้สะสม'), findsOneWidget);
    expect(find.text('ทุกปี'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);
    expect(find.text('ปีภาษี ค.ศ. 2026 (พ.ศ. 2569)'), findsOneWidget);

    // Filter by year 2026 and expand BDMS row
    await tester.ensureVisible(find.text('2026'));
    await tester.tap(find.text('2026'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('BDMS').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('ดู Lot FIFO'), findsOneWidget);

    // Tab 3: Trade History
    await tester.ensureVisible(find.text('ประวัติการซื้อ-ขาย'));
    await tester.tap(find.text('ประวัติการซื้อ-ขาย'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('ตามเวลา'), findsOneWidget);
    expect(find.text('ตามสินทรัพย์'), findsOneWidget);
    expect(find.text('JEPQ'), findsOneWidget);

    // Switch to Group By Asset
    await tester.ensureVisible(find.text('ตามสินทรัพย์'));
    await tester.tap(find.text('ตามสินทรัพย์'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('BDMS'), findsWidgets);

    // Filter by Sell, then back to All
    final sellPill = find.text('ขาย (2)');
    await tester.ensureVisible(sellPill);
    await tester.tap(sellPill);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final allPill = find.text('ทั้งหมด (4)');
    await tester.ensureVisible(allPill);
    await tester.tap(allPill);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Open search and filter JEPQ, then clear
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'JEPQ');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('JEPQ'), findsWidgets);

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pumpAndSettle();

    // Tap a trade row inside expanded group to open bottom action sheet cleanly
    await tester.ensureVisible(find.text('ตามเวลา'));
    await tester.tap(find.text('ตามเวลา'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BDMS').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('ลบรายการนี้'), findsOneWidget);

    // Dismiss sheet before cleanup
    Navigator.of(tester.element(find.text('ลบรายการนี้'))).pop();
    await tester.pumpAndSettle();
  }

  group('PortfolioScreen Compact TabBar, Realized P&L & Trade History UI Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    final matrix = [
      (label: 'VAULT Light Mobile (390x844)', size: const Size(390, 844), theme: VaultTheme.lightTheme),
      (label: 'VAULT Dark PC (1280x900)', size: const Size(1280, 900), theme: VaultTheme.darkTheme),
      (label: 'Lumi Light Mobile (390x844)', size: const Size(390, 844), theme: LumiTheme.lightTheme),
      (label: 'Lumi Dark PC (1280x900)', size: const Size(1280, 900), theme: LumiTheme.darkTheme),
    ];

    for (final cfg in matrix) {
      testWidgets('renders all 3 portfolio tabs cleanly without overflow in ${cfg.label}', (tester) async {
        tester.view.physicalSize = cfg.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededPortfolioDb();
        await tester.pumpWidget(buildPortfolioTestApp(db, cfg.theme));
        await tester.pumpAndSettle();

        await verifyAllThreePortfolioTabs(tester);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await db.close();
      });
    }
  });
}
