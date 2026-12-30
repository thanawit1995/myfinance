import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/daos/accounts_dao.dart';
import 'package:myfinance/core/database/daos/budgets_dao.dart';
import 'package:myfinance/core/database/daos/financial_health_dao.dart';
import 'package:myfinance/core/database/daos/insurance_dao.dart';
import 'package:myfinance/core/database/daos/investments_dao.dart';
import 'package:myfinance/core/database/daos/liabilities_dao.dart';
import 'package:myfinance/core/database/daos/remittances_dao.dart';
import 'package:myfinance/core/database/daos/tax_dao.dart';
import 'package:myfinance/core/database/daos/transactions_dao.dart';
import 'package:myfinance/core/database/seed_data.dart';
import 'package:myfinance/core/services/financial_reports_service.dart';
import 'package:myfinance/features/tax/domain/tax_calculator_engine.dart';
import 'package:myfinance/features/tax/domain/tax_saving_fund_classifier.dart';

void main() {
  group('TaxSavingFundClassifier', () {
    test('auto-detects Thai RMF, SSF, ThaiESG, ThaiESGX mutual funds', () {
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'mutual_fund',
          symbol: 'K-GOLD-RMF',
          name: 'K Gold RMF',
        ),
        TaxSavingFundClassifier.codeRmf,
      );
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'mutual_fund',
          symbol: 'SCBRMS&P500',
          name: 'กองทุนเปิดไทยพาณิชย์ หุ้นยูเอส เพื่อการเลี้ยงชีพ',
        ),
        TaxSavingFundClassifier.codeRmf,
      );
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'mutual_fund',
          symbol: 'K-CHANGE-SSF',
          name: 'K Change SSF',
        ),
        TaxSavingFundClassifier.codeSsf,
      );
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'mutual_fund',
          symbol: 'SCBTM(ThaiESG)',
          name: 'กองทุนเปิดไทยพาณิชย์ ไทยเพื่อความยั่งยืน',
        ),
        TaxSavingFundClassifier.codeThaiEsg,
      );
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'mutual_fund',
          symbol: 'K-ESGX-EQ',
          name: 'กองทุนเปิดเค ไทยเพื่อความยั่งยืนแบบพิเศษ',
        ),
        TaxSavingFundClassifier.codeThaiEsgx,
      );
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'mutual_fund',
          symbol: 'SCBTHAIESGX',
          name: 'SCB ThaiESG Extra',
        ),
        TaxSavingFundClassifier.codeThaiEsgx,
      );
    });

    test('does not misclassify ordinary mutual funds or non-mutual-fund assets', () {
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'mutual_fund',
          symbol: 'K-SET50',
          name: 'กองทุนเปิดเค เซ็ท 50',
        ),
        isNull,
      );
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'mutual_fund',
          symbol: 'SCBS&P500',
          name: 'กองทุนเปิดไทยพาณิชย์ หุ้นยูเอส',
        ),
        isNull,
      );
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'thai_stock',
          symbol: 'SCB',
          name: 'SCB X Public Company Limited',
        ),
        isNull,
      );
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'etf',
          symbol: 'ESGU',
          name: 'iShares ESG Aware MSCI USA ETF',
        ),
        isNull,
      );
    });

    test('explicit extraDetailsJson overrides auto-detection including opt-out', () {
      final manualRmf = TaxSavingFundClassifier.mergeTaxDeductionTypeIntoExtraJson(
        '{"source":"custom"}',
        TaxSavingFundClassifier.codeRmf,
      );
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'mutual_fund',
          symbol: 'MY-FUND',
          name: 'Custom Retirement Fund',
          extraDetailsJson: manualRmf,
        ),
        TaxSavingFundClassifier.codeRmf,
      );

      final optOut = TaxSavingFundClassifier.mergeTaxDeductionTypeIntoExtraJson(
        manualRmf,
        TaxSavingFundClassifier.codeNone,
      );
      expect(
        TaxSavingFundClassifier.classifyAsset(
          assetType: 'mutual_fund',
          symbol: 'K-GOLD-RMF',
          name: 'K Gold RMF',
          extraDetailsJson: optOut,
        ),
        isNull,
      );

      final backToAuto = TaxSavingFundClassifier.mergeTaxDeductionTypeIntoExtraJson(
        optOut,
        null,
      );
      expect(TaxSavingFundClassifier.readExplicitType(backToAuto), isNull);
    });
  });

  group('TaxCalculatorEngine Tax-Saving Fund Caps', () {
    const brackets = [
      TaxBracket(minSatang: 0, maxSatang: 15000000, ratePercent: 0),
      TaxBracket(minSatang: 15000001, maxSatang: 30000000, ratePercent: 5),
      TaxBracket(minSatang: 30000001, maxSatang: 50000000, ratePercent: 10),
      TaxBracket(minSatang: 50000001, maxSatang: 75000000, ratePercent: 15),
      TaxBracket(minSatang: 75000001, maxSatang: 100000000, ratePercent: 20),
      TaxBracket(minSatang: 100000001, maxSatang: 200000000, ratePercent: 25),
      TaxBracket(minSatang: 200000001, maxSatang: 500000000, ratePercent: 30),
      TaxBracket(minSatang: 500000001, maxSatang: null, ratePercent: 35),
    ];

    test('applies combined 500k cap for GPF+RMF+SSF and separate 300k caps for ThaiESG & ThaiESGX', () {
      // Gross 2,000,000 THB = 200,000,000 satang -> 30% = 600,000 THB
      final res = TaxCalculatorEngine.calculateTax(
        taxYear: 2026,
        brackets: brackets,
        incomes: const [
          IncomeEntry(taxCategory: '40_1', title: 'Salary', grossSatang: 200000000),
        ],
        deductions: const [
          DeductionEntry(code: 'gpf', name: 'GPF', group: 'fund', amountSatang: 15000000), // 150k
          DeductionEntry(code: 'rmf', name: 'RMF', group: 'fund', amountSatang: 30000000), // 300k
          DeductionEntry(code: 'ssf', name: 'SSF', group: 'fund', amountSatang: 15000000), // 150k -> combined 600k capped at 500k
          DeductionEntry(code: 'thai_esg', name: 'ThaiESG', group: 'fund', amountSatang: 35000000), // 350k capped at 300k
          DeductionEntry(code: 'thai_esgx', name: 'ThaiESGX', group: 'fund', amountSatang: 32000000), // 320k capped at 300k
        ],
        personalAllowanceSatang: 6000000, // 60k
        spouseAllowanceSatang: 6000000,
        childAllowanceSatang: 3000000,
        expenseRate401And402Percent: 50.0,
        expenseMax401And402Satang: 10000000,
        flatExpense406MedicalPercent: 60.0,
        flatExpense408Percent: 60.0,
        deductionLimits: const {
          'retirementGroupCombinedMaxSatang': 50000000,
          'thaiEsgMaxSatang': 30000000,
          'thaiEsgxMaxSatang': 30000000,
        },
      );

      // Total allowances = 60k + 500k + 300k + 300k = 1,160,000 THB = 116,000,000 satang
      expect(res.totalDeductionsSatang, equals(116000000));
      final steps = res.calculationSteps.join('\n');
      expect(steps, contains('RMF'));
      expect(steps, contains('ThaiESG'));
      expect(steps, contains('ThaiESGX'));
    });
  });

  group('FinancialReportsService Tax-Saving Fund Integration', () {
    test('includes RMF & ThaiESG bought in tax year, excludes prior year, deleted lots & opt-outs', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await SeedData.insertSeedData(db);
      await SeedData.insertTaxRulesSeedData(db);

      final transactionsDao = TransactionsDao(db);
      final accountsDao = AccountsDao(db);
      final budgetsDao = BudgetsDao(db);
      final investmentsDao = InvestmentsDao(db);
      final liabilitiesDao = LiabilitiesDao(db);
      final insuranceDao = InsuranceDao(db);
      final taxDao = TaxDao(db);
      final remittancesDao = RemittancesDao(db);
      final financialHealthDao = FinancialHealthDao(db);

      final service = FinancialReportsService(
        db: db,
        transactionsDao: transactionsDao,
        budgetsDao: budgetsDao,
        investmentsDao: investmentsDao,
        accountsDao: accountsDao,
        liabilitiesDao: liabilitiesDao,
        insuranceDao: insuranceDao,
        taxDao: taxDao,
        remittancesDao: remittancesDao,
        financialHealthDao: financialHealthDao,
      );

      const accId = '00000000-0000-4000-8000-000000000001';
      final now = DateTime(2026, 12, 1);

      // Salary income in 2026: 1,200,000 THB
      await transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-sal-2026',
          transactionType: 'income',
          sourceAccountId: const Value(accId),
          amountOriginalSatang: 120000000,
          currencyCode: 'THB',
          amountThbSatang: 120000000,
          taxCategory: const Value('40_1'),
          transactionDate: DateTime(2026, 6, 25),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // 1. RMF fund asset (auto-detected)
      await investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-rmf',
          symbol: 'K-GOLD-RMF',
          name: 'K Gold RMF',
          assetType: 'mutual_fund',
          currencyCode: 'THB',
          defaultAccountId: accId,
          createdAt: now,
          updatedAt: now,
        ),
      );

      // 2. ThaiESG fund asset (auto-detected)
      await investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-tesg',
          symbol: 'SCBTM-THAIESG',
          name: 'SCB ThaiESG',
          assetType: 'mutual_fund',
          currencyCode: 'THB',
          defaultAccountId: accId,
          createdAt: now,
          updatedAt: now,
        ),
      );

      // 3. Opted-out RMF fund asset
      await investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: 'asset-rmf-optout',
          symbol: 'OPT-RMF',
          name: 'Opted Out RMF',
          assetType: 'mutual_fund',
          currencyCode: 'THB',
          defaultAccountId: accId,
          extraDetailsJson: const Value('{"taxDeductionType":"none"}'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Buy RMF in 2026: 50,000 THB (included)
      await investmentsDao.recordBuyTrade(
        assetId: 'asset-rmf',
        accountId: accId,
        tradeDate: DateTime(2026, 3, 10),
        quantity: Decimal.fromInt(1000),
        priceOriginalSatang: 5000,
        pricePerUnitOriginal: Decimal.fromInt(50),
        currencyCode: 'THB',
        fxRate: Decimal.one,
        feeThbSatang: 0,
      );

      // Buy RMF in 2025: 20,000 THB (must NOT be included in 2026 report)
      await investmentsDao.recordBuyTrade(
        assetId: 'asset-rmf',
        accountId: accId,
        tradeDate: DateTime(2025, 11, 20),
        quantity: Decimal.fromInt(400),
        priceOriginalSatang: 5000,
        pricePerUnitOriginal: Decimal.fromInt(50),
        currencyCode: 'THB',
        fxRate: Decimal.one,
        feeThbSatang: 0,
      );

      // Buy ThaiESG in 2026: 30,000 THB (included)
      await investmentsDao.recordBuyTrade(
        assetId: 'asset-tesg',
        accountId: accId,
        tradeDate: DateTime(2026, 12, 15),
        quantity: Decimal.fromInt(3000),
        priceOriginalSatang: 1000,
        pricePerUnitOriginal: Decimal.fromInt(10),
        currencyCode: 'THB',
        fxRate: Decimal.one,
        feeThbSatang: 0,
      );

      // Buy opted-out RMF in 2026: 10,000 THB (must NOT be included)
      await investmentsDao.recordBuyTrade(
        assetId: 'asset-rmf-optout',
        accountId: accId,
        tradeDate: DateTime(2026, 5, 1),
        quantity: Decimal.fromInt(1000),
        priceOriginalSatang: 1000,
        pricePerUnitOriginal: Decimal.fromInt(10),
        currencyCode: 'THB',
        fxRate: Decimal.one,
        feeThbSatang: 0,
      );

      final report2026 = await service.generateTaxPreparationReport(2026);

      // Verify personal (60k) + RMF (50k) + ThaiESG (30k) = 140,000 THB = 14,000,000 satang
      expect(report2026.totalAllowancesSatang, equals(14000000));
      expect(report2026.taxSavingFundPurchases.length, equals(2));
      expect(
        report2026.deductions.where((d) => d.code == 'rmf').single.amountSatang,
        equals(5000000),
      );
      expect(
        report2026.deductions.where((d) => d.code == 'thai_esg').single.amountSatang,
        equals(3000000),
      );

      // Verify 2025 report only includes the 20,000 THB RMF purchase
      final report2025 = await service.generateTaxPreparationReport(2025);
      expect(report2025.taxSavingFundPurchases.length, equals(1));
      expect(report2025.taxSavingFundPurchases.single.amountThbSatang, equals(2000000));

      // Saving explicit tax_deductions row for 'rmf' prevents double-counting
      await taxDao.saveTaxDeduction(
        TaxDeductionsCompanion.insert(
          id: 'td-rmf-manual',
          taxYear: 2026,
          deductionGroup: 'fund',
          deductionType: 'rmf',
          amountSatang: 5000000,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final reportWithManual = await service.generateTaxPreparationReport(2026);
      expect(
        reportWithManual.deductions.where((d) => d.code == 'rmf').length,
        equals(1),
      );
      expect(reportWithManual.totalAllowancesSatang, equals(14000000));

      await db.close();
    });
  });
}
