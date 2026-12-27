import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/theme/app_theme_style.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/investments/domain/portfolio_rebalance_export_service.dart';
import 'package:myfinance/features/investments/presentation/portfolio_export_sheet.dart';
import 'package:myfinance/l10n/app_localizations.dart';

void main() {
  group('Portfolio Rebalance Export Service & UI Tests', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(inMemoryConnection());
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> seedPortfolioAndCash(DateTime now) async {
      // Sub-portfolio
      await db.into(db.investmentPortfolios).insert(
            InvestmentPortfoliosCompanion.insert(
              id: 'port-retire',
              name: 'Retirement',
              isDefault: const Value(true),
              createdAt: now,
              updatedAt: now,
            ),
          );

      // Accounts (THB bank, FCD, Offshore, Credit Card)
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-thb',
          name: 'SecretBank 123-456-7890',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-fcd',
          name: 'SecretFCD 987-654-3210',
          accountType: 'fcd',
          currencyCode: 'USD',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-offshore',
          name: 'SecretBroker 555-000-1111',
          accountType: 'offshore',
          currencyCode: 'USD',
          isDomestic: false,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-cc',
          name: 'CreditCard 4111-1111',
          accountType: 'credit_card',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Cash balances: THB 10,000, FCD $100 @ 35 = 3,500, Offshore $200 @ 35 = 7,000, CC debt -5,000 (excluded)
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-thb',
          transactionType: 'income',
          sourceAccountId: const Value('acc-thb'),
          destinationAccountId: const Value('acc-thb'),
          amountOriginalSatang: 1000000,
          currencyCode: 'THB',
          amountThbSatang: 1000000,
          transactionDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-fcd',
          transactionType: 'income',
          sourceAccountId: const Value('acc-fcd'),
          destinationAccountId: const Value('acc-fcd'),
          amountOriginalSatang: 10000,
          currencyCode: 'USD',
          fxRate: const Value('35.000000'),
          amountThbSatang: 350000,
          transactionDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-off',
          transactionType: 'income',
          sourceAccountId: const Value('acc-offshore'),
          destinationAccountId: const Value('acc-offshore'),
          amountOriginalSatang: 20000,
          currencyCode: 'USD',
          fxRate: const Value('35.000000'),
          amountThbSatang: 700000,
          transactionDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-cc',
          transactionType: 'expense',
          sourceAccountId: const Value('acc-cc'),
          amountOriginalSatang: 500000,
          currencyCode: 'THB',
          amountThbSatang: 500000,
          transactionDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.investmentsDao.recordFxRate(
        baseCurrency: 'USD',
        targetCurrency: 'THB',
        rate: Decimal.fromInt(35),
        effectiveDate: now,
      );

      // Asset 1: VOO (ETF, USD, assigned to Retirement, stale price 20 days ago)
      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-voo',
          symbol: 'VOO',
          name: 'Vanguard S&P 500 ETF',
          assetType: 'etf',
          currencyCode: 'USD',
          defaultAccountId: 'acc-offshore',
          portfolioId: const Value('port-retire'),
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.investmentsDao.recordBuyTrade(
        assetId: 'asset-voo',
        accountId: 'acc-offshore',
        tradeDate: now.subtract(const Duration(days: 30)),
        quantity: Decimal.fromInt(1),
        priceOriginalSatang: 10000, // $100
        currencyCode: 'USD',
        fxRate: Decimal.fromInt(35),
        feeThbSatang: 0,
      );
      await db.investmentsDao.recordAssetPrice(
        assetId: 'asset-voo',
        priceDate: now.subtract(const Duration(days: 20)),
        marketPriceOriginalSatang: 12000, // $120 * 35 = 4,200 THB
        fxRate: Decimal.fromInt(35),
        syncFxRate: false,
      );

      // Asset 2: PTT (Thai stock, THB, unassigned, fresh price today)
      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-ptt',
          symbol: 'PTT',
          name: 'PTT PCL',
          assetType: 'thai_stock',
          currencyCode: 'THB',
          defaultAccountId: 'acc-thb',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.investmentsDao.recordBuyTrade(
        assetId: 'asset-ptt',
        accountId: 'acc-thb',
        tradeDate: now.subtract(const Duration(days: 5)),
        quantity: Decimal.fromInt(100),
        priceOriginalSatang: 3000, // 3,000 THB
        currencyCode: 'THB',
        fxRate: Decimal.one,
        feeThbSatang: 0,
      );
      await db.investmentsDao.recordAssetPrice(
        assetId: 'asset-ptt',
        priceDate: now,
        marketPriceOriginalSatang: 3500, // 3,500 THB
        fxRate: Decimal.one,
        syncFxRate: false,
      );
    }

    test('1. loadFromDatabase aggregates holdings + 3 Cash buckets accurately and excludes credit cards', () async {
      final now = DateTime(2026, 12, 27);
      await seedPortfolioAndCash(now);

      final snap = await PortfolioRebalanceExportService.loadFromDatabase(
        investmentsDao: db.investmentsDao,
        accountsDao: db.accountsDao,
        includeCash: true,
        isThai: true,
        nowOverride: now,
      );

      expect(snap.assetCount, 2);
      expect(snap.cashBuckets.length, 3);
      expect(snap.cashBuckets.map((b) => b.code).toSet(), {'CASH-THB', 'CASH-FCD', 'CASH-OFFSHORE'});
      // VOO ($200 - $100 buy = $100 remaining * 35 = 3,500), FCD ($100 * 35 = 3,500), THB (10,000 - 3,000 buy = 7,000)
      expect(snap.cashValueThbSatang, 700000 + 350000 + 350000);
      expect(snap.investedValueThbSatang, 420000 + 350000);
      expect(snap.totalValueThbSatang, snap.investedValueThbSatang + snap.cashValueThbSatang);
      expect(snap.stalePriceAssetCount, 1); // VOO price is 20 days old

      final weightSum = snap.items.fold<double>(0, (sum, i) => sum + i.weightPercent);
      expect(weightSum, closeTo(100.0, 0.01));

      // includeCash: false omits cash buckets
      final noCash = await PortfolioRebalanceExportService.loadFromDatabase(
        investmentsDao: db.investmentsDao,
        accountsDao: db.accountsDao,
        portfolioFilterId: 'port-retire',
        includeCash: false,
        isThai: true,
        nowOverride: now,
      );
      expect(noCash.assetCount, 1);
      expect(noCash.items.single.symbol, 'VOO');
      expect(noCash.cashBuckets, isEmpty);
      expect(noCash.cashValueThbSatang, 0);
    });

    test('2. buildRebalanceExcelBytes creates 3 valid sheets with NO leading "=" in FormulaCellValue', () async {
      final now = DateTime(2026, 12, 27);
      await seedPortfolioAndCash(now);

      final snap = await PortfolioRebalanceExportService.loadFromDatabase(
        investmentsDao: db.investmentsDao,
        accountsDao: db.accountsDao,
        includeCash: true,
        isThai: false,
        nowOverride: now,
      );

      final bytes = PortfolioRebalanceExportService.buildRebalanceExcelBytes(snap, isThai: false);
      expect(bytes, isNotEmpty);

      final decoded = Excel.decodeBytes(bytes);
      expect(decoded.tables.keys.toSet(), {
        'Rebalance Planner',
        'Allocation Summary',
        'Holdings Detail',
      });

      final s1 = decoded.tables['Rebalance Planner']!;
      int formulaCount = 0;
      for (final row in s1.rows) {
        for (final cell in row) {
          final v = cell?.value;
          if (v is FormulaCellValue) {
            formulaCount++;
            expect(v.formula.startsWith('='), isFalse, reason: 'Formula must not start with "=": ${v.formula}');
          }
        }
      }
      expect(formulaCount, greaterThan(20));

      // Projected total formula at B5
      final b5 = s1.cell(CellIndex.indexByString('B5')).value;
      expect(b5, isA<FormulaCellValue>());
      expect((b5 as FormulaCellValue).formula, 'B3+B4');

      // Ensure account numbers/names do not leak into any sheet
      for (final sheet in decoded.tables.values) {
        for (final row in sheet.rows) {
          for (final cell in row) {
            final text = cell?.value?.toString() ?? '';
            expect(text.contains('123-456-7890'), isFalse);
            expect(text.contains('987-654-3210'), isFalse);
            expect(text.contains('555-000-1111'), isFalse);
          }
        }
      }
    });

    test('3. buildAiPromptMarkdown includes allocations, cash rows, P&L breakdown, and hides account numbers', () async {
      final now = DateTime(2026, 12, 27);
      await seedPortfolioAndCash(now);

      final snap = await PortfolioRebalanceExportService.loadFromDatabase(
        investmentsDao: db.investmentsDao,
        accountsDao: db.accountsDao,
        includeCash: true,
        isThai: true,
        nowOverride: now,
      );

      final md = PortfolioRebalanceExportService.buildAiPromptMarkdown(snap, isThai: true);
      expect(md, contains('CASH-THB'));
      expect(md, contains('CASH-FCD'));
      expect(md, contains('CASH-OFFSHORE'));
      expect(md, contains('VOO'));
      expect(md, contains('PTT'));
      expect(md, contains('Price P&L'));
      expect(md, contains('FX P&L'));
      expect(md, isNot(contains('SecretBank')));
      expect(md, isNot(contains('123-456-7890')));
      expect(md, isNot(contains('987-654-3210')));
      expect(md, isNot(contains('555-000-1111')));
    });

    for (final config in [
      (label: 'VAULT Dark 360px', style: AppThemeStyle.vault, mode: ThemeMode.dark, size: const Size(360, 800)),
      (label: 'Lumi Light 360px', style: AppThemeStyle.lumi, mode: ThemeMode.light, size: const Size(360, 800)),
      (label: 'VAULT Light 1024px', style: AppThemeStyle.vault, mode: ThemeMode.light, size: const Size(1024, 800)),
    ]) {
      testWidgets('4. PortfolioExportSheet renders cleanly (${config.label}) and copies Markdown', (tester) async {
        final now = DateTime(2026, 12, 27);
        String? copiedText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final snap = PortfolioRebalanceExportService.buildSnapshot(
          holdings: const [],
          portfolioNameById: const {},
          cashBuckets: [
            PortfolioExportCashBucket(
              code: 'CASH-THB',
              nameTh: 'เงินสด / บัญชีธนาคารไทย',
              nameEn: 'Domestic Cash / THB Bank',
              currencyCode: 'THB',
              nativeBalanceSatang: 5000000,
              fxRate: Decimal.one,
              thbValueSatang: 5000000,
              accountCount: 1,
            ),
          ],
          scopeLabel: 'ทั้งพอร์ตรวม',
          includeCash: true,
          isThai: true,
          generatedAt: now,
        );

        tester.view.physicalSize = config.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              locale: const Locale('th'),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: const [Locale('th'), Locale('en')],
              theme: config.style == AppThemeStyle.lumi ? LumiTheme.lightTheme : VaultTheme.lightTheme,
              darkTheme: config.style == AppThemeStyle.lumi ? LumiTheme.darkTheme : VaultTheme.darkTheme,
              themeMode: config.mode,
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: PortfolioExportSheet(
                    activePortfolioFilterId: 'port-1',
                    activePortfolioFilterName: 'พอร์ตหลัก',
                    initialSnapshotOverride: snap,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('คัดลอกสรุปส่งให้ AI (Markdown)'));
        await tester.pumpAndSettle();
        expect(copiedText, isNotNull);
        expect(copiedText, contains('CASH-THB'));
      });
    }
  });
}
