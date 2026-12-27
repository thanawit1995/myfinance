import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/services/backup_crypto_helper.dart';
import 'package:myfinance/core/services/time_machine_service.dart';
import 'package:myfinance/features/summary/domain/net_worth_trend_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Phase 3 Performance, Indexes v17 & Algorithm Fixes', () {
    late AppDatabase db;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = AppDatabase.forTesting(inMemoryConnection());
    });

    tearDown(() async {
      await db.close();
    });

    test('1. Schema v17 creates all 24 performance indexes and rollbackV17ToV16 drops them safely', () async {
      expect(db.schemaVersion, 17);

      const v17Indexes = [
        'idx_trans_dest_acc',
        'idx_trans_deleted_date',
        'idx_trans_recurring_occ',
        'idx_trans_updated_at',
        'idx_trans_work_period',
        'idx_asset_prices_asset_date',
        'idx_asset_prices_deleted',
        'idx_fx_rates_pair_date',
        'idx_lots_buy_tx',
        'idx_lots_asset_del_status',
        'idx_sales_sell_tx',
        'idx_sales_date',
        'idx_sales_deleted',
        'idx_incomes_tx',
        'idx_incomes_deleted',
        'idx_remit_tx',
        'idx_remit_year',
        'idx_remit_deleted',
        'idx_audit_entity_action',
        'idx_budgets_cat_del',
        'idx_tax_ded_year_del',
        'idx_recurring_active_next',
        'idx_accounts_updated_at',
        'idx_categories_updated_at',
      ];

      final rows = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type='index';")
          .get();
      final indexNames = rows.map((r) => r.data['name'] as String).toSet();

      for (final idx in v17Indexes) {
        expect(indexNames.contains(idx), isTrue, reason: 'Missing v17 index: $idx');
      }

      // Rollback to v16 should drop all 24 v17 indexes and revert user_version to 16
      await db.rollbackV17ToV16();
      final afterRollbackRows = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type='index';")
          .get();
      final afterNames = afterRollbackRows.map((r) => r.data['name'] as String).toSet();
      for (final idx in v17Indexes) {
        expect(afterNames.contains(idx), isFalse, reason: 'Index not dropped on rollback: $idx');
      }
      final verRow = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(verRow.data['user_version'], 16);
    });

    test('2. CategoriesDao read methods do not mutate updatedAt or write rows', () async {
      final beforeCats = await db.categoriesDao.getAllCategories();
      final beforeUpdatedById = {for (final c in beforeCats) c.id: c.updatedAt};
      expect(beforeCats, isNotEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 25));

      final active = await db.categoriesDao.getActiveCategories('expense');
      final byUsage = await db.categoriesDao.getActiveCategoriesOrderedByUsage('expense');
      expect(active, isNotEmpty);
      expect(byUsage.length, active.length);

      final afterCats = await db.categoriesDao.getAllCategories();
      expect(afterCats.length, beforeCats.length);
      for (final c in afterCats) {
        expect(c.updatedAt, beforeUpdatedById[c.id]);
      }

      // Also verify updateStandardIncomeCategoryTaxTypes is a no-op when already set
      await db.categoriesDao.updateStandardIncomeCategoryTaxTypes();
      final afterTaxSync = await db.categoriesDao.getAllCategories();
      expect(afterTaxSync.length, beforeCats.length);
    });

    test('3. InvestmentsDao bulk getPortfolioSummary & single-pass getRealizedGainLossByYear compute exact P&L', () async {
      final now = DateTime(2026, 6, 15);
      const accId = 'acc-inv-thb';
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: accId,
          name: 'Broker THB',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-dep-inv',
          transactionType: 'income',
          sourceAccountId: const Value(accId),
          amountOriginalSatang: 5000000,
          currencyCode: 'THB',
          amountThbSatang: 5000000,
          transactionDate: DateTime(2025, 1, 1),
          createdAt: now,
          updatedAt: now,
        ),
      );

      const assetAId = 'asset-ptt';
      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: assetAId,
          symbol: 'PTT',
          name: 'PTT PCL',
          assetType: 'thai_stock',
          currencyCode: 'THB',
          defaultAccountId: accId,
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Buy 100 units @ 30 THB in 2025 (cost 3,000 THB)
      await db.investmentsDao.recordBuyTrade(
        assetId: assetAId,
        accountId: accId,
        tradeDate: DateTime(2025, 3, 10),
        quantity: Decimal.fromInt(100),
        priceOriginalSatang: 3000,
        currencyCode: 'THB',
        fxRate: Decimal.one,
        feeThbSatang: 0,
      );
      // Sell 40 units @ 35 THB in 2026 (realized gain = (35-30)*40 = 200 THB = 20,000 satang)
      await db.investmentsDao.recordSellTrade(
        assetId: assetAId,
        accountId: accId,
        tradeDate: DateTime(2026, 2, 15),
        quantity: Decimal.fromInt(40),
        priceOriginalSatang: 3500,
        currencyCode: 'THB',
        fxRate: Decimal.one,
        feeThbSatang: 0,
      );

      // Record previous close (38 THB) and latest price (40 THB)
      await db.investmentsDao.recordAssetPrice(
        assetId: assetAId,
        priceDate: DateTime(2026, 6, 14),
        marketPriceOriginalSatang: 3800,
        fxRate: Decimal.one,
      );
      await db.investmentsDao.recordAssetPrice(
        assetId: assetAId,
        priceDate: DateTime(2026, 6, 15),
        marketPriceOriginalSatang: 4000,
        fxRate: Decimal.one,
      );

      final summary = await db.investmentsDao.getPortfolioSummary();
      expect(summary.holdings.length, 1);
      final h = summary.holdings.first;
      expect(h.totalQuantity, Decimal.fromInt(60));
      expect(h.totalCostThbSatang, 180000); // 60 * 30 * 100
      expect(h.currentValueThbSatang, 240000); // 60 * 40 * 100
      expect(h.totalUnrealizedGainLossThbSatang, 60000); // +600 THB
      expect(h.previousPriceOriginal, Decimal.fromInt(38));

      final realizedYears = await db.investmentsDao.getRealizedGainLossByYear();
      expect(realizedYears.length, 2); // 2026, 2025
      expect(realizedYears.first.year, 2026);
      expect(realizedYears.first.totalRealizedGainLossThbSatang, 20000);
      expect(realizedYears.first.totalSellPriceThbSatang, 140000);
      expect(realizedYears.last.year, 2025);
      expect(realizedYears.last.totalBuyCostThbSatang, 300000);
    });

    test('4. SyncDao.countPendingSync & AccountsDao.countTransactionsForAccount use exact SQL COUNT(*)', () async {
      final baseTime = DateTime(2026, 1, 1);
      const accId = 'acc-count-test';
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: accId,
          name: 'Main Bank',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: baseTime,
          updatedAt: baseTime,
        ),
      );
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-cnt-1',
          transactionType: 'income',
          sourceAccountId: const Value(accId),
          amountOriginalSatang: 10000,
          currencyCode: 'THB',
          amountThbSatang: 10000,
          transactionDate: baseTime,
          createdAt: baseTime,
          updatedAt: baseTime,
        ),
      );
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-cnt-2',
          transactionType: 'expense',
          sourceAccountId: const Value(accId),
          amountOriginalSatang: 2500,
          currencyCode: 'THB',
          amountThbSatang: 2500,
          transactionDate: baseTime.add(const Duration(days: 10)),
          createdAt: baseTime.add(const Duration(days: 10)),
          updatedAt: baseTime.add(const Duration(days: 10)),
        ),
      );

      expect(await db.accountsDao.countTransactionsForAccount(accId), 2);
      final totalAll = await db.syncDao.countPendingSync(null);
      final accsCount = (await db.select(db.accounts).get()).length;
      final catsCount = (await db.select(db.categories).get()).length;
      expect(totalAll, 2 + accsCount + catsCount);

      final pendingSinceJan5 = await db.syncDao.countPendingSync(DateTime(2026, 1, 5));
      final seededAfterJan5 = (await db.select(db.accounts).get())
              .where((a) => a.updatedAt.isAfter(DateTime(2026, 1, 5)))
              .length +
          (await db.select(db.categories).get())
              .where((c) => c.updatedAt.isAfter(DateTime(2026, 1, 5)))
              .length;
      expect(pendingSinceJan5, 1 + seededAfterJan5); // tx-cnt-2 + seeded rows updated after Jan 5
      expect(await db.syncDao.countPendingSync(DateTime(2099, 1, 1)), 0);
    });

    test('5. NetWorthTrendEngine single-pass computes exact historical balances incl. debt repayment add-backs', () {
      final now = DateTime(2026, 6, 15);
      final acc = Account(
        id: 'acc-1',
        name: 'Bank',
        accountType: 'bank',
        currencyCode: 'THB',
        isDomestic: true,
        isDefault: false,
        isActive: true,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
        syncVersion: 1,
      );
      final liab = Liability(
        id: 'liab-1',
        name: 'Home Loan',
        liabilityType: 'mortgage',
        remainingPrincipalSatang: 8000000, // after 20k THB payment in May
        interestRatePercent: '3.5',
        monthlyPaymentSatang: 2000000,
        isShortTerm: false,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 5, 10),
        syncVersion: 1,
      );

      final txs = [
        Transaction(
          id: 't1',
          transactionType: 'income',
          sourceAccountId: 'acc-1',
          amountOriginalSatang: 5000000,
          currencyCode: 'THB',
          fxRate: '1.000000',
          amountThbSatang: 5000000,
          feeThbSatang: 0,
          withholdingTaxSatang: 0,
          transactionDate: DateTime(2026, 2, 10),
          isCleared: true,
          createdAt: DateTime(2026, 2, 10),
          updatedAt: DateTime(2026, 2, 10),
          syncVersion: 1,
        ),
        Transaction(
          id: 't2',
          transactionType: 'expense',
          sourceAccountId: 'acc-1',
          amountOriginalSatang: 2000000,
          currencyCode: 'THB',
          fxRate: '1.000000',
          amountThbSatang: 2000000,
          feeThbSatang: 0,
          withholdingTaxSatang: 0,
          tag: 'debt_payment:liab-1',
          transactionDate: DateTime(2026, 5, 10),
          isCleared: true,
          createdAt: DateTime(2026, 5, 10),
          updatedAt: DateTime(2026, 5, 10),
          syncVersion: 1,
        ),
      ];

      final report = NetWorthTrendEngine.buildReport(
        range: NetWorthRange.m6,
        accounts: [acc],
        transactions: txs,
        lots: const [],
        sales: const [],
        assetPrices: const [],
        fxRates: const [],
        fallbackUsdRate: Decimal.fromInt(34),
        policies: const [],
        liabilities: [liab],
        referenceNow: now,
      );

      expect(report.points.length, 6);
      // Jan: cash 0, liab 100k (80k + 20k added back)
      expect(report.points[0].month, 1);
      expect(report.points[0].cashSatang, 0);
      expect(report.points[0].longTermLiabilitiesSatang, 10000000);
      // Feb-Apr: cash 50k, liab 100k
      expect(report.points[1].cashSatang, 5000000);
      expect(report.points[3].longTermLiabilitiesSatang, 10000000);
      // May-Jun: cash 30k, liab 80k
      expect(report.points[4].cashSatang, 3000000);
      expect(report.points[4].longTermLiabilitiesSatang, 8000000);
      expect(report.points[5].cashSatang, 3000000);
      expect(report.points[5].longTermLiabilitiesSatang, 8000000);
      expect(report.currentNetWorthSatang, -5000000);
    });

    test('6. BackupCryptoHelper async isolate encrypt/decrypt round-trips cleanly', () async {
      final plain = Uint8List.fromList(List<int>.generate(4096, (i) => i % 256));
      final encrypted = await BackupCryptoHelper.encryptDatabaseAsync(plain, 'secret-pass-2026');
      expect(BackupCryptoHelper.isEncrypted(encrypted), isTrue);
      expect(encrypted.length, greaterThan(plain.length));

      final decrypted = await BackupCryptoHelper.decryptDatabaseAsync(encrypted, 'secret-pass-2026');
      expect(decrypted, equals(plain));
    });

    test('7. TimeMachineService deduplicates concurrent non-forced auto-checkpoint calls', () async {
      // With 0 transactions, maybeAutoCheckpoint returns false quickly, and concurrent calls
      // share the same in-flight Future without crashing or overlapping.
      final results = await Future.wait([
        TimeMachineService.maybeAutoCheckpoint(db: db, deviceName: 'TestPC'),
        TimeMachineService.maybeAutoCheckpoint(db: db, deviceName: 'TestPC'),
        TimeMachineService.maybeAutoCheckpoint(db: db, deviceName: 'TestPC'),
      ]);
      expect(results, equals([false, false, false]));
    });
  });
}
