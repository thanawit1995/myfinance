import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/services/financial_reports_service.dart';
import 'package:myfinance/features/tax/domain/tax_calculator_engine.dart';

void main() {
  group('Foreign Dividend & Foreign WHT Tax Exclusion Tests', () {
    late AppDatabase db;
    late FinancialReportsService reportsService;

    setUp(() {
      db = AppDatabase.forTesting(inMemoryConnection());
      reportsService = FinancialReportsService(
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
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> seedAccountsAndAssets(DateTime now) async {
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-th-bank',
          name: 'SCB THB',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-th-fcd',
          name: 'SCB FCD USD',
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
          name: 'Dime US Broker',
          accountType: 'offshore',
          currencyCode: 'USD',
          isDomestic: false,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-th',
          symbol: 'PTT',
          name: 'PTT PCL',
          assetType: 'thai_stock',
          currencyCode: 'THB',
          defaultAccountId: 'acc-th-bank',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-us',
          symbol: 'VOO',
          name: 'Vanguard S&P 500 ETF',
          assetType: 'etf',
          currencyCode: 'USD',
          defaultAccountId: 'acc-offshore',
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    test('1. Unremitted offshore foreign dividend & foreign WHT are excluded from Thai tax report', () async {
      final now = DateTime(2026, 6, 15);
      await seedAccountsAndAssets(now);

      // Thai salary: 500,000 THB, WHT 10,000 THB
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-salary',
          transactionType: 'income',
          sourceAccountId: const Value('acc-th-bank'),
          destinationAccountId: const Value('acc-th-bank'),
          taxCategory: const Value('40_1'),
          amountOriginalSatang: 50000000,
          currencyCode: 'THB',
          amountThbSatang: 50000000,
          withholdingTaxSatang: const Value(1000000),
          transactionDate: DateTime(2026, 3, 25),
          note: const Value('เงินเดือน'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Thai stock dividend: 10,000 THB gross, WHT 1,000 THB, credit 2,500 THB
      await db.investmentsDao.recordInvestmentIncome(
        assetId: 'asset-th',
        accountId: 'acc-th-bank',
        incomeType: 'dividend',
        incomeDate: DateTime(2026, 4, 20),
        grossAmountOriginalSatang: 1000000,
        currencyCode: 'THB',
        fxRate: Decimal.one,
        withholdingTaxThbSatang: 100000,
        dividendTaxCreditSatang: 250000,
        netAmountThbSatang: 900000,
        isForeignIncome: false,
        note: 'ปันผล PTT',
      );

      // Offshore US ETF dividend: $100 @ 35 = 3,500 THB gross, US WHT 15% = 525 THB
      await db.investmentsDao.recordInvestmentIncome(
        assetId: 'asset-us',
        accountId: 'acc-offshore',
        incomeType: 'dividend',
        incomeDate: DateTime(2026, 5, 10),
        grossAmountOriginalSatang: 10000,
        currencyCode: 'USD',
        fxRate: Decimal.fromInt(35),
        withholdingTaxThbSatang: 52500,
        dividendTaxCreditSatang: 0,
        netAmountThbSatang: 297500,
        isForeignIncome: true,
        note: 'ปันผล VOO',
      );

      final report = await reportsService.generateTaxPreparationReport(2026);

      // Gross = 500,000 (salary) + 10,000 (TH div) + 2,500 (TH div credit gross-up) = 512,500 THB
      expect(report.totalGrossIncomeSatang, 51250000);
      expect(report.grossByCategorySatang.containsKey('40_4_dividend_foreign'), isFalse);

      // Thai WHT = 10,000 (salary) + 1,000 (TH div) = 11,000 THB (NO US WHT 525 THB!)
      expect(report.totalWithholdingTaxSatang, 1100000);
      expect(report.incomeTransactions.length, 2);
      expect(report.incomeTransactions.any((t) => t.taxCategory == '40_4_dividend_foreign'), isFalse);
    });

    test('2. Foreign dividend deposited into domestic FCD account counts as income but excludes foreign WHT', () async {
      final now = DateTime(2026, 6, 15);
      await seedAccountsAndAssets(now);

      // Foreign dividend received directly into domestic FCD (isDomestic: true): $200 @ 35 = 7,000 THB gross, US WHT 1,050 THB
      await db.investmentsDao.recordInvestmentIncome(
        assetId: 'asset-us',
        accountId: 'acc-th-fcd',
        incomeType: 'dividend',
        incomeDate: DateTime(2026, 5, 15),
        grossAmountOriginalSatang: 20000,
        currencyCode: 'USD',
        fxRate: Decimal.fromInt(35),
        withholdingTaxThbSatang: 105000,
        dividendTaxCreditSatang: 0,
        netAmountThbSatang: 595000,
        isForeignIncome: true,
        note: 'ปันผล VOO เข้า FCD ไทย',
      );

      final report = await reportsService.generateTaxPreparationReport(2026);

      expect(report.grossByCategorySatang['40_4_dividend_foreign'], 700000);
      expect(report.totalGrossIncomeSatang, 700000);
      expect(report.totalWithholdingTaxSatang, 0);
      expect(report.incomeTransactions.single.withholdingTaxSatang, 0);
    });

    test('3. TaxCalculatorEngine excludes foreign WHT for 40_4_dividend_foreign and 40_4_foreign_stock_gain but keeps Thai WHT', () {
      const brackets = [
        TaxBracket(minSatang: 0, maxSatang: 15000000, ratePercent: 0.0),
        TaxBracket(minSatang: 15000001, maxSatang: 30000000, ratePercent: 5.0),
      ];

      final res = TaxCalculatorEngine.calculateTax(
        taxYear: 2026,
        brackets: brackets,
        incomes: const [
          IncomeEntry(taxCategory: '40_1', title: 'Salary', grossSatang: 20000000, withholdingTaxSatang: 500000),
          IncomeEntry(
            taxCategory: '40_4_dividend_th',
            title: 'TH Div',
            grossSatang: 1000000,
            withholdingTaxSatang: 100000,
            dividendTaxCreditSatang: 250000,
          ),
          IncomeEntry(taxCategory: '40_4_crypto', title: 'TH Exchange Crypto', grossSatang: 500000, withholdingTaxSatang: 75000),
          IncomeEntry(taxCategory: '40_4_dividend_foreign', title: 'US Div', grossSatang: 1000000, withholdingTaxSatang: 150000),
          IncomeEntry(taxCategory: '40_4_foreign_stock_gain', title: 'US Gain', grossSatang: 2000000, withholdingTaxSatang: 300000),
        ],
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

      // Only Thai WHT counted: 5,000 (40_1) + 1,000 (40_4_dividend_th) + 750 (40_4_crypto) = 6,750 THB
      expect(res.totalWithholdingTaxSatang, 675000);
    });

    test('4. Remitting offshore dividend gain to Thailand taxes only the remitted taxable amount once', () async {
      final now = DateTime(2026, 6, 15);
      await seedAccountsAndAssets(now);

      // Offshore foreign dividend: 3,500 THB (stays offshore initially)
      await db.investmentsDao.recordInvestmentIncome(
        assetId: 'asset-us',
        accountId: 'acc-offshore',
        incomeType: 'dividend',
        incomeDate: DateTime(2026, 2, 10),
        grossAmountOriginalSatang: 10000,
        currencyCode: 'USD',
        fxRate: Decimal.fromInt(35),
        withholdingTaxThbSatang: 52500,
        dividendTaxCreditSatang: 0,
        netAmountThbSatang: 297500,
        isForeignIncome: true,
        note: 'ปันผล VOO Offshore',
      );

      // Later remit 2,975 THB net back to Thai bank in 2026
      // (insertTransaction automatically creates the linked foreign_remittances row via syncFromTransferTransaction)
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-remit',
          transactionType: 'transfer',
          sourceAccountId: const Value('acc-offshore'),
          destinationAccountId: const Value('acc-th-bank'),
          amountOriginalSatang: 8500,
          currencyCode: 'USD',
          fxRate: const Value('35.000000'),
          amountThbSatang: 297500,
          transactionDate: DateTime(2026, 8, 1),
          createdAt: now,
          updatedAt: now,
        ),
      );
      final autoRem = await db.remittancesDao.getRemittanceByTransactionId('tx-remit');
      expect(autoRem, isNotNull);
      await (db.update(db.foreignRemittances)..where((r) => r.id.equals(autoRem!.id))).write(
        const ForeignRemittancesCompanion(
          taxYearEarned: Value(2026),
          taxYearRemitted: Value(2026),
          incomeSourceType: Value('dividend'),
          isPrincipal: Value(false),
          isTaxable: Value(true),
        ),
      );

      final report = await reportsService.generateTaxPreparationReport(2026);

      // Only the remitted amount (2,975 THB) is taxed — NOT double-counted with the offshore dividend row!
      expect(report.totalGrossIncomeSatang, 297500);
      expect(report.grossByCategorySatang['foreign_taxable'], 297500);
      expect(report.grossByCategorySatang.containsKey('40_4_dividend_foreign'), isFalse);
      expect(report.totalWithholdingTaxSatang, 0);
    });
  });
}
