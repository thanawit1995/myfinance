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

void main() {
  group('Multi-Word Symbol Parsing & Missing Asset Recovery', () {
    test('parseBuyNote and parseSellQuantityFromNote handle multi-word Thai fund symbols', () {
      final buy = InvestmentsDao.parseBuyNote('ซื้อ KKP INRMF 3473.5288 หน่วย @ 17.2735 THB');
      expect(buy, isNotNull);
      expect(buy!.symbol, 'KKP INRMF');
      expect(buy.qty, Decimal.parse('3473.5288'));
      expect(buy.unitPrice, Decimal.parse('17.2735'));
      expect(buy.currency, 'THB');

      final buySingle = InvestmentsDao.parseBuyNote('ซื้อ BDMS 1000 หน่วย @ 19.3 THB');
      expect(buySingle, isNotNull);
      expect(buySingle!.symbol, 'BDMS');
      expect(buySingle.qty, Decimal.parse('1000'));
      expect(buySingle.unitPrice, Decimal.parse('19.3'));

      expect(
        InvestmentsDao.parseSellQuantityFromNote('ขาย KKP INRMF 100.5 หน่วย @ 18.00 THB'),
        Decimal.parse('100.5'),
      );
      expect(
        InvestmentsDao.parseSellQuantityFromNote('Sell KKP INRMF 50.25 units @ 18.00 THB'),
        Decimal.parse('50.25'),
      );
    });

    test('reconstructs missing KKP INRMF asset, lot, trade history, and RMF tax deduction', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await SeedData.insertSeedData(db);
      await SeedData.insertTaxRulesSeedData(db);

      const accId = '00000000-0000-4000-8000-000000000001';
      const missingAssetId = 'asset-kkp-inrmf-missing';
      final tradeDate = DateTime(2026, 12, 28, 0, 30);

      // Simulate synced transaction where assetId was sanitized to null and both asset & lot are missing
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: 'tx-kkp-inrmf-buy',
              transactionType: 'expense',
              assetId: const Value(null),
              sourceAccountId: const Value(accId),
              amountOriginalSatang: 6000000,
              currencyCode: 'THB',
              fxRate: const Value('1.000000'),
              amountThbSatang: 6000000,
              feeThbSatang: const Value(0),
              transactionDate: tradeDate,
              note: const Value('ซื้อ KKP INRMF 3473.5288 หน่วย @ 17.2735 THB'),
              tag: const Value('investment_buy:$missingAssetId'),
              createdAt: tradeDate,
              updatedAt: tradeDate,
            ),
          );

      // Before repair: trade history falls back to 1 unit and null asset
      final beforeTrades = await db.investmentsDao.getInvestmentTrades();
      expect(beforeTrades.single.asset, isNull);
      expect(beforeTrades.single.quantity, Decimal.one);

      // Trigger self-healing
      final repaired = await db.investmentsDao.repairOrphanedBuyLotsFromTransactions();
      expect(repaired, greaterThanOrEqualTo(2));

      // Verify recovered asset
      final asset = await db.investmentsDao.getAssetById(missingAssetId);
      expect(asset, isNotNull);
      expect(asset!.symbol, 'KKP INRMF');
      expect(asset.assetType, 'mutual_fund');
      expect(asset.currencyCode, 'THB');
      expect(asset.deletedAt, isNull);

      // Verify transaction assetId FK restored
      final updatedTx = await db.transactionsDao.getTransactionById('tx-kkp-inrmf-buy');
      expect(updatedTx!.assetId, missingAssetId);

      // Verify portfolio summary shows exact units and exact ฿60,000 cost
      final summary = await db.investmentsDao.getPortfolioSummary();
      final holding = summary.holdings.firstWhere((h) => h.asset.id == missingAssetId);
      expect(holding.totalQuantity, Decimal.parse('3473.5288'));
      expect(holding.totalCostThbSatang, 6000000);

      // Verify trade history shows KKP INRMF instead of ASSET
      final afterTrades = await db.investmentsDao.getInvestmentTrades();
      expect(afterTrades.single.asset?.symbol, 'KKP INRMF');
      expect(afterTrades.single.quantity, Decimal.parse('3473.5288'));

      // Verify 2026 tax report automatically deducts KKP INRMF as RMF
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-salary-2026',
          transactionType: 'income',
          sourceAccountId: const Value(accId),
          amountOriginalSatang: 100000000,
          currencyCode: 'THB',
          amountThbSatang: 100000000,
          taxCategory: const Value('40_1'),
          transactionDate: DateTime(2026, 6, 25),
          createdAt: DateTime(2026, 6, 25),
          updatedAt: DateTime(2026, 6, 25),
        ),
      );
      final reports = FinancialReportsService(
        db: db,
        transactionsDao: TransactionsDao(db),
        budgetsDao: BudgetsDao(db),
        investmentsDao: InvestmentsDao(db),
        accountsDao: AccountsDao(db),
        liabilitiesDao: LiabilitiesDao(db),
        insuranceDao: InsuranceDao(db),
        taxDao: TaxDao(db),
        remittancesDao: RemittancesDao(db),
        financialHealthDao: FinancialHealthDao(db),
      );
      final taxReport = await reports.generateTaxPreparationReport(2026);
      expect(
        taxReport.deductions.where((d) => d.code == 'rmf').single.amountSatang,
        6000000,
      );
      expect(taxReport.taxSavingFundPurchases.single.symbol, 'KKP INRMF');

      await db.close();
    });

    test('restores soft-deleted asset and soft-deleted lot when buy transaction is still active', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await SeedData.insertSeedData(db);

      const accId = '00000000-0000-4000-8000-000000000001';
      const assetId = 'asset-soft-del-rmf';
      final now = DateTime(2026, 12, 28, 10, 0);

      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: assetId,
          symbol: 'KKP INRMF',
          name: 'KKP Income RMF',
          assetType: 'mutual_fund',
          currencyCode: 'THB',
          defaultAccountId: accId,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final lotId = await db.investmentsDao.recordBuyTrade(
        assetId: assetId,
        accountId: accId,
        tradeDate: now,
        quantity: Decimal.parse('3473.5288'),
        priceOriginalSatang: 1727,
        pricePerUnitOriginal: Decimal.parse('17.2735'),
        currencyCode: 'THB',
        fxRate: Decimal.one,
        feeThbSatang: 0,
      );

      // Soft-delete both asset and lot while keeping transaction active
      await (db.update(db.investmentLots)..where((l) => l.id.equals(lotId))).write(
        InvestmentLotsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await (db.update(db.assets)..where((a) => a.id.equals(assetId))).write(
        AssetsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );

      final repaired = await db.investmentsDao.repairOrphanedBuyLotsFromTransactions();
      expect(repaired, 2);

      final restoredAsset = await db.investmentsDao.getAssetById(assetId);
      expect(restoredAsset, isNotNull);
      expect(restoredAsset!.deletedAt, isNull);

      final summary = await db.investmentsDao.getPortfolioSummary();
      final holding = summary.holdings.firstWhere((h) => h.asset.id == assetId);
      expect(holding.totalQuantity, Decimal.parse('3473.5288'));

      await db.close();
    });
  });
}
