import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/features/summary/domain/net_worth_trend_engine.dart';

void main() {
  Account makeAcc({
    required String id,
    required String name,
    required String accountType,
    String currency = 'THB',
  }) {
    final now = DateTime(2026, 1, 1);
    return Account(
      id: id,
      name: name,
      accountType: accountType,
      currencyCode: currency,
      isDomestic: currency == 'THB',
      closingDay: null,
      dueDay: null,
      creditLimitSatang: null,
      icon: null,
      isDefault: false,
      isActive: true,
      createdAt: now,
      updatedAt: now,
      deletedAt: null,
      syncVersion: 1,
    );
  }

  Transaction makeTx({
    required String id,
    required String type,
    required String? sourceAccountId,
    String? destinationAccountId,
    required int amountOriginalSatang,
    required int amountThbSatang,
    required DateTime date,
    String currency = 'THB',
    String fxRate = '1.000000',
    String? tag,
    bool isCleared = true,
  }) {
    return Transaction(
      id: id,
      transactionType: type,
      sourceAccountId: sourceAccountId,
      destinationAccountId: destinationAccountId,
      categoryId: null,
      assetId: null,
      importBatchId: null,
      amountOriginalSatang: amountOriginalSatang,
      currencyCode: currency,
      fxRate: fxRate,
      amountThbSatang: amountThbSatang,
      feeThbSatang: 0,
      tag: tag,
      taxCategory: null,
      withholdingTaxSatang: 0,
      transactionDate: date,
      workPeriod: null,
      expectedAmountSatang: null,
      note: 'Tx $id',
      isCleared: isCleared,
      recurringRuleId: null,
      occurrenceKey: null,
      createdAt: date,
      updatedAt: date,
      deletedAt: null,
      syncVersion: 1,
    );
  }

  group('NetWorthTrendEngine unit tests', () {
    test('reconstructs multi-month assets, foreign cash, investments, insurance, credit card, and liabilities', () {
      final refNow = DateTime(2026, 12, 18, 12, 0);
      final accounts = [
        makeAcc(id: 'acc-thb', name: 'SCB', accountType: 'bank'),
        makeAcc(id: 'acc-usd', name: 'USD Wallet', accountType: 'fcd', currency: 'USD'),
        makeAcc(id: 'acc-cc', name: 'KTC', accountType: 'credit_card'),
      ];

      final policies = [
        InsurancePolicy(
          id: 'pol-1',
          policyName: 'Savings 15/20',
          insuranceType: 'savings',
          sumInsuredSatang: 10000000,
          medicalCoverageSatang: 0,
          annualPremiumSatang: 4500000,
          dueDate: null,
          totalPeriods: 15,
          paymentDueDay: 5,
          paymentDueMonth: 10,
          note: null,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
          deletedAt: null,
          syncVersion: 1,
        ),
      ];

      // Long-term loan created in Sep 2026: remaining balance is 400,000 satang (฿4,000) as of Dec 18,
      // after a 100,000 satang (฿1,000) repayment in Nov 2026 -> in Sep & Oct principal was 500,000 satang!
      final liabilities = [
        Liability(
          id: 'liab-1',
          name: 'Car Loan',
          liabilityType: 'auto_loan',
          linkedAccountId: null,
          remainingPrincipalSatang: 400000,
          monthlyPaymentSatang: 100000,
          interestRatePercent: '3.5',
          isShortTerm: false,
          note: null,
          createdAt: DateTime(2026, 9, 1),
          updatedAt: DateTime(2026, 11, 15),
          deletedAt: null,
          syncVersion: 1,
        ),
      ];

      final fxRates = [
        FxRate(
          id: 'fx-aug',
          baseCurrency: 'USD',
          targetCurrency: 'THB',
          rate: '34.000000',
          effectiveDate: DateTime(2026, 8, 1),
          note: null,
          createdAt: DateTime(2026, 8, 1),
          updatedAt: DateTime(2026, 8, 1),
          deletedAt: null,
        ),
        FxRate(
          id: 'fx-dec',
          baseCurrency: 'USD',
          targetCurrency: 'THB',
          rate: '35.000000',
          effectiveDate: DateTime(2026, 12, 1),
          note: null,
          createdAt: DateTime(2026, 12, 1),
          updatedAt: DateTime(2026, 12, 1),
          deletedAt: null,
        ),
      ];

      final lots = [
        InvestmentLot(
          id: 'lot-1',
          assetId: 'asset-vti',
          buyTransactionId: 'tx-buy-1',
          buyDate: DateTime(2026, 10, 5),
          quantity: '10.00000000',
          remainingQuantity: '6.00000000',
          costPerUnitOriginalSatang: 100000, // ฿1,000/unit
          fxRate: '1.000000',
          costPerUnitThbSatang: 100000,
          pricePerUnitOriginal: '1000.0000',
          pricePerUnitThb: '1000.0000',
          feeThbSatang: 0,
          totalCostThbSatang: 1000000, // ฿10,000 total for 10 units
          remainingCostThbSatang: 600000,
          status: 'partially_closed',
          createdAt: DateTime(2026, 10, 5),
          updatedAt: DateTime(2026, 11, 10),
          deletedAt: null,
        ),
      ];

      final sales = [
        InvestmentSale(
          id: 'sale-1',
          sellTransactionId: 'tx-sell-1',
          lotId: 'lot-1',
          sellDate: DateTime(2026, 11, 10),
          quantitySold: '4.00000000',
          sellPriceThbSatang: 440000,
          costThbSatang: 400000,
          realizedGainLossThbSatang: 40000,
          priceGainLossThbSatang: 40000,
          fxGainLossThbSatang: 0,
          sellFxRate: '1.000000',
          buyFxRate: '1.000000',
          feeThbSatang: 0,
          createdAt: DateTime(2026, 11, 10),
          updatedAt: DateTime(2026, 11, 10),
          deletedAt: null,
        ),
      ];

      // Market price rises to ฿1,200/unit in Dec 2026
      final prices = [
        AssetPrice(
          id: 'price-dec',
          assetId: 'asset-vti',
          priceDate: DateTime(2026, 12, 10),
          marketPriceOriginalSatang: 120000,
          fxRate: '1.000000',
          marketPriceThbSatang: 120000,
          marketPriceOriginal: '1200.0000',
          marketPriceThb: '1200.0000',
          createdAt: DateTime(2026, 12, 10),
          updatedAt: DateTime(2026, 12, 10),
          deletedAt: null,
        ),
      ];

      final txs = [
        // Jul 2026: Salary ฿50,000 + $100 deposit (fx 34 -> ฿3,400, fallback 35 applies if before Aug)
        makeTx(
          id: 'tx-1',
          type: 'income',
          sourceAccountId: 'acc-thb',
          amountOriginalSatang: 5000000,
          amountThbSatang: 5000000,
          date: DateTime(2026, 7, 25),
        ),
        makeTx(
          id: 'tx-2',
          type: 'income',
          sourceAccountId: 'acc-usd',
          amountOriginalSatang: 10000, // $100
          amountThbSatang: 340000,
          currency: 'USD',
          fxRate: '34.000000',
          date: DateTime(2026, 8, 15),
        ),
        // Sep 2026: Credit card spend ฿2,000
        makeTx(
          id: 'tx-3',
          type: 'expense',
          sourceAccountId: 'acc-cc',
          amountOriginalSatang: 200000,
          amountThbSatang: 200000,
          date: DateTime(2026, 9, 12),
        ),
        // Oct 2026: Buy 10 units @ ฿1,000 = ฿10,000 from SCB + pay insurance savings ฿5,000
        makeTx(
          id: 'tx-buy-1',
          type: 'invest_buy',
          sourceAccountId: 'acc-thb',
          amountOriginalSatang: 1000000,
          amountThbSatang: 1000000,
          date: DateTime(2026, 10, 5),
        ),
        makeTx(
          id: 'tx-ins-1',
          type: 'expense',
          sourceAccountId: 'acc-thb',
          amountOriginalSatang: 500000,
          amountThbSatang: 500000,
          tag: 'policy:pol-1',
          date: DateTime(2026, 10, 10),
        ),
        // Nov 2026: Sell 4 units for ฿4,400 into SCB + repay ฿1,000 of Car Loan
        makeTx(
          id: 'tx-sell-1',
          type: 'invest_sell',
          sourceAccountId: null,
          destinationAccountId: 'acc-thb',
          amountOriginalSatang: 440000,
          amountThbSatang: 440000,
          date: DateTime(2026, 11, 10),
        ),
        makeTx(
          id: 'tx-debt-1',
          type: 'expense',
          sourceAccountId: 'acc-thb',
          amountOriginalSatang: 100000,
          amountThbSatang: 100000,
          tag: 'debt_payment:liab-1',
          date: DateTime(2026, 11, 15),
        ),
      ];

      final reportWithIns = NetWorthTrendEngine.buildReport(
        range: NetWorthRange.m6,
        includeInsuranceSavings: true,
        accounts: accounts,
        transactions: txs,
        lots: lots,
        sales: sales,
        assetPrices: prices,
        fxRates: fxRates,
        fallbackUsdRate: Decimal.parse('35.000000'),
        policies: policies,
        liabilities: liabilities,
        referenceNow: refNow,
      );

      expect(reportWithIns.points.length, 6); // Jul..Dec 2026
      // Jul 2026: THB 50,000 = 5,000,000 satang
      final jul = reportWithIns.points[0];
      expect(jul.month, 7);
      expect(jul.cashSatang, 5000000);
      expect(jul.netWorthSatang(includeInsurance: true), 5000000);

      // Sep 2026: THB 50,000 + USD $100*34 (3,400) = 53,400 cash; CC 2,000 + Car Loan 5,000 (4,000+1,000) = 7,000 debt
      final sep = reportWithIns.points[2];
      expect(sep.month, 9);
      expect(sep.cashSatang, 5340000);
      expect(sep.creditCardDebtSatang, 200000);
      expect(sep.longTermLiabilitiesSatang, 500000);
      expect(sep.netWorthSatang(includeInsurance: true), 4640000);

      // Oct 2026: THB cash = 50,000 - 10,000 - 5,000 = 35,000 + USD 3,400 = 38,400; inv = 10,000 (cost); ins = 5,000
      final oct = reportWithIns.points[3];
      expect(oct.cashSatang, 3840000);
      expect(oct.investmentSatang, 1000000);
      expect(oct.insuranceSavingsSatang, 500000);

      // Dec 2026: THB cash = 35,000 + 4,400 - 1,000 = 38,400 + USD $100*35 (3,500) = 41,900;
      // inv = 6 units * ฿1,200 = ฿7,200 (720,000); ins = 5,000 (500,000); debt = CC 2,000 + Loan 4,000 = 6,000 (600,000)
      final dec = reportWithIns.points[5];
      expect(dec.month, 12);
      expect(dec.cashSatang, 4190000);
      expect(dec.investmentSatang, 720000);
      expect(dec.insuranceSavingsSatang, 500000);
      expect(dec.totalLiabilitiesSatang, 600000);
      expect(dec.netWorthSatang(includeInsurance: true), 4810000);
      expect(dec.netWorthSatang(includeInsurance: false), 4310000);

      // Verify toggling includeInsuranceSavings changes currentNetWorthSatang cleanly
      final reportNoIns = NetWorthTrendEngine.buildReport(
        range: NetWorthRange.m6,
        includeInsuranceSavings: false,
        accounts: accounts,
        transactions: txs,
        lots: lots,
        sales: sales,
        assetPrices: prices,
        fxRates: fxRates,
        fallbackUsdRate: Decimal.parse('35.000000'),
        policies: policies,
        liabilities: liabilities,
        referenceNow: refNow,
      );
      expect(reportNoIns.currentNetWorthSatang, 4310000);
      expect(reportWithIns.currentNetWorthSatang, 4810000);
      expect(reportWithIns.allTimeHighSatang, 5340000); // Aug 2026 peak before Sep debt
    });

    test('formatAxisCompact formats negative, thousands, and millions cleanly', () {
      expect(NetWorthTrendEngine.formatAxisCompact(0), '0');
      expect(NetWorthTrendEngine.formatAxisCompact(45000), '450');
      expect(NetWorthTrendEngine.formatAxisCompact(-5000000), '-50k');
      expect(NetWorthTrendEngine.formatAxisCompact(25000000), '250k');
      expect(NetWorthTrendEngine.formatAxisCompact(125000000), '1.3M');
    });

    test('loadFromDatabase computes Net Worth trend from in-memory SQLite', () async {
      final db = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(db.close);

      final now = DateTime(2026, 12, 18);
      await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              id: 'acc-1',
              name: 'KBANK',
              accountType: 'bank',
              currencyCode: 'THB',
              isDomestic: true,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: 'tx-1',
              transactionType: 'income',
              sourceAccountId: const Value('acc-1'),
              amountOriginalSatang: 1000000,
              currencyCode: 'THB',
              amountThbSatang: 1000000,
              transactionDate: DateTime(2026, 11, 10),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final report = await NetWorthTrendEngine.loadFromDatabase(
        db,
        range: NetWorthRange.m6,
        referenceNow: now,
      );

      expect(report.points.length, 6);
      expect(report.currentNetWorthSatang, 1000000);
      expect(report.points[4].netWorthSatang(includeInsurance: true), 1000000);
      expect(report.points[3].netWorthSatang(includeInsurance: true), 0);
    });
  });
}
