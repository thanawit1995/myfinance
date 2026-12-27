import 'dart:convert';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/services/financial_reports_service.dart';
import 'package:myfinance/core/sync/sync_service.dart';
import 'package:myfinance/features/financial_health/domain/financial_health_calculator.dart';
import 'package:myfinance/features/summary/domain/net_worth_trend_engine.dart';
import 'package:myfinance/features/tax/domain/tax_calculator_engine.dart';

void main() {
  group('Phase 1 Financial, Tax & Data Safety Fixes', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.forTesting(inMemoryConnection());
    });

    tearDown(() async {
      await db.close();
    });

    test('1. Seeded 35% Thai tax bracket starts at 5,000,000.01 THB (500000001 satang) and v16 repair fixes legacy typo', () async {
      final rules = await db.select(db.taxRules).get();
      expect(rules, isNotEmpty);

      final brackets = jsonDecode(rules.first.bracketsJson) as List<dynamic>;
      final topBracket = brackets.last as Map<String, dynamic>;
      expect(topBracket['minSatang'], 500000001);
      expect(topBracket['ratePercent'], '35.0');

      // Simulate legacy broken DB row with 50000001 typo and verify applyV16DataRepairs fixes it
      final brokenJson = rules.first.bracketsJson.replaceAll('500000001', '50000001');
      await (db.update(db.taxRules)..where((r) => r.id.equals(rules.first.id))).write(
        TaxRulesCompanion(bracketsJson: Value(brokenJson)),
      );

      await db.applyV16DataRepairs();

      final repairedRule = await (db.select(db.taxRules)..where((r) => r.id.equals(rules.first.id))).getSingle();
      final repairedBrackets = jsonDecode(repairedRule.bracketsJson) as List<dynamic>;
      expect((repairedBrackets.last as Map<String, dynamic>)['minSatang'], 500000001);
    });

    test('2. TaxCalculatorEngine: dividend tax credit gross-up (§47 bis), Final Tax excludes dividend WHT, and high-bracket prefers Final Tax', () {
      const brackets = [
        TaxBracket(minSatang: 0, maxSatang: 15000000, ratePercent: 0.0),
        TaxBracket(minSatang: 15000001, maxSatang: 30000000, ratePercent: 5.0),
        TaxBracket(minSatang: 30000001, maxSatang: 50000000, ratePercent: 10.0),
        TaxBracket(minSatang: 50000001, maxSatang: 75000000, ratePercent: 15.0),
        TaxBracket(minSatang: 75000001, maxSatang: 100000000, ratePercent: 20.0),
        TaxBracket(minSatang: 100000001, maxSatang: 200000000, ratePercent: 25.0),
        TaxBracket(minSatang: 200000001, maxSatang: 500000000, ratePercent: 30.0),
        TaxBracket(minSatang: 500000001, maxSatang: null, ratePercent: 35.0),
      ];

      // Low-income taxpayer: Salary 200k + Thai Dividend 100k (WHT 10k, Credit 25k)
      final lowIncomeEntries = [
        const IncomeEntry(taxCategory: '40_1', title: 'Salary', grossSatang: 20000000),
        const IncomeEntry(
          taxCategory: '40_4_dividend_th',
          title: 'PTT Div',
          grossSatang: 10000000,
          withholdingTaxSatang: 1000000,
          dividendTaxCreditSatang: 2500000,
        ),
      ];

      final lowOpt = TaxCalculatorEngine.compareDividendStrategy(
        taxYear: 2026,
        brackets: brackets,
        incomes: lowIncomeEntries,
        deductions: const [],
        personalAllowanceSatang: 6000000,
        spouseAllowanceSatang: 6000000,
        childAllowanceSatang: 3000000,
        expenseRate401And402Percent: 50.0,
        expenseMax401And402Satang: 10000000,
        flatExpense406MedicalPercent: 60.0,
        flatExpense408Percent: 60.0,
        deductionLimits: const {},
      );

      // With dividends: Gross = 200k + 100k + 25k (credit gross-up) = 325k
      expect(lowOpt.withDividends.grossIncomeSatang, 32500000);
      // Final tax strategy must NOT include Thai dividend WHT in refundable WHT
      expect(lowOpt.finalTaxDividends.totalWithholdingTaxSatang, 0);
      expect(lowOpt.isFinalTaxBetter, isFalse);

      // High-income taxpayer in 35% bracket: Salary 6,000,000 + Thai Dividend 100k (WHT 10k, Credit 25k)
      // Including dividends adds 125k * 35% - 25k = 43,750 - 25,000 = 18,750 THB extra tax > 10,000 THB Final Tax
      final highIncomeEntries = [
        const IncomeEntry(taxCategory: '40_1', title: 'Salary', grossSatang: 600000000),
        const IncomeEntry(
          taxCategory: '40_4_dividend_th',
          title: 'PTT Div',
          grossSatang: 10000000,
          withholdingTaxSatang: 1000000,
          dividendTaxCreditSatang: 2500000,
        ),
      ];

      final highOpt = TaxCalculatorEngine.compareDividendStrategy(
        taxYear: 2026,
        brackets: brackets,
        incomes: highIncomeEntries,
        deductions: const [],
        personalAllowanceSatang: 6000000,
        spouseAllowanceSatang: 6000000,
        childAllowanceSatang: 3000000,
        expenseRate401And402Percent: 50.0,
        expenseMax401And402Satang: 10000000,
        flatExpense406MedicalPercent: 60.0,
        flatExpense408Percent: 60.0,
        deductionLimits: const {},
      );

      expect(highOpt.isFinalTaxBetter, isTrue);
      expect(highOpt.taxDifferenceSatang, 875000); // 8,750 THB saved by choosing 10% Final Tax
    });

    test('3. Dividend income deducts WHT only once in THB and foreign account balances (plus v16 legacy repair)', () async {
      final now = DateTime(2026, 5, 10);
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-thb',
          name: 'KBANK',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-usd',
          name: 'Dime USD',
          accountType: 'bank',
          currencyCode: 'USD',
          isDomestic: false,
          createdAt: now,
          updatedAt: now,
        ),
      );

      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-ptt',
          symbol: 'PTT',
          name: 'PTT',
          assetType: 'thai_stock',
          currencyCode: 'THB',
          defaultAccountId: 'acc-thb',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-voo',
          symbol: 'VOO',
          name: 'Vanguard S&P 500',
          assetType: 'etf',
          currencyCode: 'USD',
          defaultAccountId: 'acc-usd',
          createdAt: now,
          updatedAt: now,
        ),
      );

      // THB Dividend: 1,000 THB gross, 100 THB WHT -> must credit EXACTLY 900 THB (90,000 satang), NOT 800 THB
      await db.investmentsDao.recordInvestmentIncome(
        assetId: 'asset-ptt',
        accountId: 'acc-thb',
        incomeType: 'dividend',
        incomeDate: now,
        grossAmountOriginalSatang: 100000,
        currencyCode: 'THB',
        fxRate: Decimal.one,
        withholdingTaxThbSatang: 10000,
        dividendTaxCreditSatang: 25000,
        netAmountThbSatang: 90000,
        isForeignIncome: false,
      );

      expect(await db.accountsDao.getAccountBalanceSatang('acc-thb'), 90000);

      // USD Dividend: 100 USD gross @ 35 THB/USD = 3,500 THB; 15% WHT = 525 THB (15 USD) -> must credit 85 USD (8,500 cents)
      await db.investmentsDao.recordInvestmentIncome(
        assetId: 'asset-voo',
        accountId: 'acc-usd',
        incomeType: 'dividend',
        incomeDate: now,
        grossAmountOriginalSatang: 10000,
        currencyCode: 'USD',
        fxRate: Decimal.parse('35.000000'),
        withholdingTaxThbSatang: 52500,
        dividendTaxCreditSatang: 0,
        netAmountThbSatang: 297500,
        isForeignIncome: true,
      );

      expect(await db.accountsDao.getAccountBalanceSatang('acc-usd'), 8500);
    });

    test('4. Stock sell proceeds credit cash balance & NetWorthTrendEngine immediately without DB restart', () async {
      final buyDate = DateTime(2026, 1, 10);
      final sellDate = DateTime(2026, 2, 15);

      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-cash',
          name: 'Main Bank',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: buyDate,
          updatedAt: buyDate,
        ),
      );
      // Initial deposit 10,000 THB
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-init',
          transactionType: 'income',
          sourceAccountId: const Value('acc-cash'),
          amountOriginalSatang: 1000000,
          currencyCode: 'THB',
          amountThbSatang: 1000000,
          transactionDate: buyDate,
          createdAt: buyDate,
          updatedAt: buyDate,
        ),
      );
      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-abc',
          symbol: 'ABC',
          name: 'ABC Corp',
          assetType: 'thai_stock',
          currencyCode: 'THB',
          defaultAccountId: 'acc-cash',
          createdAt: buyDate,
          updatedAt: buyDate,
        ),
      );

      // Buy 100 shares @ 50 THB = 5,000 THB
      await db.investmentsDao.recordBuyTrade(
        assetId: 'asset-abc',
        accountId: 'acc-cash',
        tradeDate: buyDate,
        quantity: Decimal.fromInt(100),
        priceOriginalSatang: 5000,
        currencyCode: 'THB',
        fxRate: Decimal.one,
        feeThbSatang: 0,
      );
      expect(await db.accountsDao.getAccountBalanceSatang('acc-cash'), 500000);

      // Sell 100 shares @ 60 THB = 6,000 THB -> balance must immediately become 5,000 + 6,000 = 11,000 THB
      await db.investmentsDao.recordSellTrade(
        assetId: 'asset-abc',
        accountId: 'acc-cash',
        tradeDate: sellDate,
        quantity: Decimal.fromInt(100),
        priceOriginalSatang: 6000,
        currencyCode: 'THB',
        fxRate: Decimal.one,
        feeThbSatang: 0,
      );
      expect(await db.accountsDao.getAccountBalanceSatang('acc-cash'), 1100000);

      // NetWorthTrendEngine at end of Feb 2026 should also reflect 11,000 THB cash
      final trend = await NetWorthTrendEngine.loadFromDatabase(
        db,
        range: NetWorthRange.m6,
        referenceNow: DateTime(2026, 2, 28),
      );
      expect(trend.points.last.cashSatang, 1100000);
    });

    test('5. cleanupExpiredDeletedTransactions & permanentlyDeleteAsset do not crash with Foreign Keys ON', () async {
      await db.customStatement('PRAGMA foreign_keys = ON;');
      final oldDate = DateTime.now().subtract(const Duration(days: 45));

      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-fk',
          name: 'FK Bank',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: oldDate,
          updatedAt: oldDate,
        ),
      );
      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-fk',
          symbol: 'FKTEST',
          name: 'FK Test Asset',
          assetType: 'thai_stock',
          currencyCode: 'THB',
          defaultAccountId: 'acc-fk',
          createdAt: oldDate,
          updatedAt: oldDate,
        ),
      );

      await db.investmentsDao.recordBuyTrade(
        assetId: 'asset-fk',
        accountId: 'acc-fk',
        tradeDate: oldDate,
        quantity: Decimal.fromInt(10),
        priceOriginalSatang: 1000,
        currencyCode: 'THB',
        fxRate: Decimal.one,
        feeThbSatang: 0,
      );
      await db.investmentsDao.recordInvestmentIncome(
        assetId: 'asset-fk',
        accountId: 'acc-fk',
        incomeType: 'dividend',
        incomeDate: oldDate,
        grossAmountOriginalSatang: 5000,
        currencyCode: 'THB',
        fxRate: Decimal.one,
        withholdingTaxThbSatang: 500,
        dividendTaxCreditSatang: 1250,
        netAmountThbSatang: 4500,
        isForeignIncome: false,
      );

      // Soft-delete all transactions with deletedAt > 30 days ago
      await (db.update(db.transactions)).write(
        TransactionsCompanion(deletedAt: Value(oldDate)),
      );

      // Must NOT throw SqliteException(787): FOREIGN KEY constraint failed
      final purged = await db.transactionsDao.cleanupExpiredDeletedTransactions();
      expect(purged, greaterThanOrEqualTo(2));

      // Permanently deleting the asset must also succeed cleanly
      await db.investmentsDao.permanentlyDeleteAsset('asset-fk');
      final remainingAsset = await db.investmentsDao.getAssetById('asset-fk');
      expect(remainingAsset, isNull);
    });

    test('6. CreditCardDao handles overpayment/refund (negative debt) and Feb month-end cutoff without RangeError or overflow', () async {
      final now = DateTime(2026, 2, 15);
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'cc-test',
          name: 'Test Card',
          accountType: 'credit_card',
          currencyCode: 'THB',
          isDomestic: true,
          closingDay: const Value(31),
          dueDay: const Value(31),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Payment/refund of 500 THB with 0 charges -> totalDebt = -500 THB
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-refund',
          transactionType: 'income',
          destinationAccountId: const Value('cc-test'),
          amountOriginalSatang: 50000,
          currencyCode: 'THB',
          amountThbSatang: 50000,
          transactionDate: DateTime(2026, 2, 10),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Future transaction after asOf should be ignored when asOf is passed
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-future-charge',
          transactionType: 'expense',
          sourceAccountId: const Value('cc-test'),
          amountOriginalSatang: 200000,
          currencyCode: 'THB',
          amountThbSatang: 200000,
          transactionDate: DateTime(2026, 2, 25),
          createdAt: now,
          updatedAt: now,
        ),
      );

      final summary = await db.creditCardDao.getSummary('cc-test', DateTime(2026, 2, 15));
      expect(summary, isNotNull);
      expect(summary!.totalDebtSatang, -50000);
      expect(summary.previousStatementDebtSatang, 0);
      // Cutoff day 31 in Feb 2026 must clamp to Feb 28 (month == 2, day == 28), not overflow to March!
      expect(summary.cycle.cycleEnd.month, 2);
      expect(summary.cycle.cycleEnd.day, 28);
    });

    test('7. FinancialHealthCalculator does not double-count investments in savings rate & seeded thresholds use percentage units', () async {
      // Seeded thresholds match FinancialHealthDao metric codes & percentage units
      final savingsSetting = await db.financialHealthDao.getSettingByMetric('savings_rate');
      final invSetting = await db.financialHealthDao.getSettingByMetric('investment_ratio');
      final dtaSetting = await db.financialHealthDao.getSettingByMetric('debt_to_asset');
      final dtiSetting = await db.financialHealthDao.getSettingByMetric('dti');
      expect(double.parse(savingsSetting!.targetValue), 10.0);
      expect(double.parse(invSetting!.targetValue), 50.0);
      expect(double.parse(dtaSetting!.targetValue), 50.0);
      expect(double.parse(dtiSetting!.targetValue), 40.0);

      // Income 100k, Expense 20k (excludes invest), Invest 80k -> Savings Rate must be 80%, NOT 160%
      const input = FinancialHealthInputData(
        liquidAssetsSatang: 50000000,
        totalAssetsSatang: 100000000,
        totalDebtsSatang: 0,
        shortTermDebtsSatang: 0,
        monthlyDebtPaymentSatang: 0,
        avgMonthlyExpenseSatang: 2000000,
        avgMonthlyIncomeSatang: 10000000,
        currentMonthIncomeSatang: 10000000,
        currentMonthExpenseSatang: 2000000,
        currentMonthInvestmentSatang: 8000000,
        portfolioMarketValueSatang: 60000000,
        sumInsuredSatang: 100000000,
        medicalCoverageSatang: 100000000,
        estimatedMedicalCostSatang: 50000000,
      );
      final summary = FinancialHealthCalculator.calculate(input);
      final savingsMetric = summary.metrics.firstWhere((m) => m.code == 'savings_rate');
      expect(savingsMetric.currentValue, closeTo(80.0, 0.01));
    });

    test('8. Non-USD recordAssetPrice does not overwrite USD FX rate & Personal Balance Sheet excludes life insurance death benefit', () async {
      final now = DateTime(2026, 6, 1);

      // Ensure JPY currency exists
      await db.into(db.currencies).insert(
            CurrenciesCompanion.insert(
              code: 'JPY',
              name: 'Japanese Yen',
              symbol: '¥',
              createdAt: now,
              updatedAt: now,
            ),
            mode: InsertMode.insertOrIgnore,
          );

      // Record USD rate = 35.0
      await db.investmentsDao.recordFxRate(
        baseCurrency: 'USD',
        targetCurrency: 'THB',
        rate: Decimal.parse('35.000000'),
        effectiveDate: now,
      );

      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-jpy',
          name: 'JPY Wallet',
          accountType: 'bank',
          currencyCode: 'JPY',
          isDomestic: false,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-sony',
          symbol: '6758.T',
          name: 'Sony',
          assetType: 'foreign_stock',
          currencyCode: 'JPY',
          defaultAccountId: 'acc-jpy',
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Record JPY asset price with JPY/THB rate = 0.23
      await db.investmentsDao.recordAssetPrice(
        assetId: 'asset-sony',
        priceDate: now,
        marketPriceOriginalSatang: 300000,
        fxRate: Decimal.parse('0.230000'),
      );

      // USD rate MUST still be 35.0 (not overwritten by 0.23!)
      expect(await db.accountsDao.getLatestUsdFxRate(), Decimal.parse('35.000000'));
      // JPY rate MUST be 0.23
      expect(await db.accountsDao.getLatestFxRate('JPY'), Decimal.parse('0.230000'));

      // Deposit 10,000 JPY (1,000,000 satang) -> THB equivalent = 2,300 THB (230,000 satang)
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-jpy-dep',
          transactionType: 'income',
          sourceAccountId: const Value('acc-jpy'),
          amountOriginalSatang: 1000000,
          currencyCode: 'JPY',
          fxRate: const Value('0.230000'),
          amountThbSatang: 230000,
          transactionDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final jpyBreakdown = await db.accountsDao.getAccountBalanceBreakdown('acc-jpy');
      expect(jpyBreakdown.thbEquivalentSatang, 230000);

      // Add a Term Life Insurance policy with 10,000,000 THB death benefit -> must NOT inflate net worth!
      await db.into(db.insurancePolicies).insert(
            InsurancePoliciesCompanion.insert(
              id: 'pol-life-1',
              policyName: 'Life Term 10M',
              insuranceType: 'life',
              sumInsuredSatang: 1000000000, // 10M THB death benefit
              medicalCoverageSatang: 0,
              annualPremiumSatang: 2000000,
              createdAt: now,
              updatedAt: now,
            ),
          );

      final reportsService = FinancialReportsService(
        db: db,
        transactionsDao: db.transactionsDao,
        budgetsDao: db.budgetsDao,
        investmentsDao: db.investmentsDao,
        accountsDao: db.accountsDao,
        liabilitiesDao: db.liabilitiesDao,
        insuranceDao: db.insuranceDao,
        taxDao: db.taxDao,
        remittancesDao: db.remittancesDao,
        financialHealthDao: db.financialHealthDao,
      );

      final bs = await reportsService.generatePersonalBalanceSheet(now);
      expect(bs.personalAssetsSatang, 0);
      expect(bs.liquidAssetsSatang, 230000);
      expect(bs.netWorthSatang, 230000);
    });

    test('9. SyncState.copyWith(clearError: true), clock-skew pull buffer, and stale cloud ID diff', () {
      const errState = SyncState(status: SyncStatus.error, errorMessage: 'Network timeout');
      final stillErr = errState.copyWith(status: SyncStatus.idle);
      expect(stillErr.errorMessage, 'Network timeout');

      final cleared = errState.copyWith(status: SyncStatus.idle, clearError: true);
      expect(cleared.errorMessage, isNull);

      final t = DateTime.utc(2026, 12, 27, 12, 0, 0);
      expect(
        SyncService.computeClockSkewSafePullSince(t),
        DateTime.utc(2026, 12, 27, 11, 59, 0),
      );
      expect(SyncService.computeClockSkewSafePullSince(null), isNull);

      final stale = SyncService.computeStaleCloudIds(
        cloudIds: ['id-1', 'id-2', 'id-3', '__cloud_vault_master_backup__'],
        localKeptIds: {'id-1', 'id-3'},
      );
      expect(stale, ['id-2']);
    });
  });
}
