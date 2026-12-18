import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/sync/cloud_vault_snapshot_helper.dart';
import 'package:myfinance/core/sync/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Phase 2 Full Auto-Sync rules', () {
    test('syncedTableNames covers all 21 SQLite user tables including new modules', () {
      const expectedTables = {
        'accounts',
        'categories',
        'investment_portfolios',
        'assets',
        'fx_rates',
        'asset_prices',
        'insurance_policies',
        'liabilities',
        'budgets',
        'recurring_rules',
        'projects',
        'credit_card_installments',
        'transactions',
        'investment_lots',
        'investment_sales',
        'investment_incomes',
        'tax_deductions',
        'foreign_remittances',
        'tax_residency_records',
        'financial_health_settings',
        'balance_snapshots',
      };

      expect(SyncService.syncedTableNames.length, 21);
      expect(SyncService.syncedTableNames, expectedTables);
    });

    test('shouldAutoForcePullOnCloudReset detects resets from another device only once', () {
      final t1 = DateTime.utc(2026, 12, 4, 8, 0, 0);
      final t2 = DateTime.utc(2026, 12, 4, 9, 0, 0);

      // No cloud force push -> false
      expect(
        SyncService.shouldAutoForcePullOnCloudReset(
          cloudForcePushAt: null,
          localAppliedForcePushAt: null,
          cloudDeviceId: 'dev-a',
          localDeviceId: 'dev-b',
        ),
        isFalse,
      );

      // Same device that triggered force push -> false
      expect(
        SyncService.shouldAutoForcePullOnCloudReset(
          cloudForcePushAt: t1,
          localAppliedForcePushAt: null,
          cloudDeviceId: 'dev-a',
          localDeviceId: 'dev-a',
        ),
        isFalse,
      );

      // Another device triggered force push and this device hasn't applied it yet -> true
      expect(
        SyncService.shouldAutoForcePullOnCloudReset(
          cloudForcePushAt: t1,
          localAppliedForcePushAt: null,
          cloudDeviceId: 'dev-a',
          localDeviceId: 'dev-b',
        ),
        isTrue,
      );

      // Already applied t1 -> false
      expect(
        SyncService.shouldAutoForcePullOnCloudReset(
          cloudForcePushAt: t1,
          localAppliedForcePushAt: t1,
          cloudDeviceId: 'dev-a',
          localDeviceId: 'dev-b',
        ),
        isFalse,
      );

      // Newer force push t2 after t1 -> true
      expect(
        SyncService.shouldAutoForcePullOnCloudReset(
          cloudForcePushAt: t2,
          localAppliedForcePushAt: t1,
          cloudDeviceId: 'dev-a',
          localDeviceId: 'dev-b',
        ),
        isTrue,
      );
    });

    test('forcePushResetTables wipes transactions safely and does not pre-wipe recurring_rules before upsert', () {
      expect(SyncService.forcePushResetTables, contains('transactions'));
      expect(SyncService.forcePushResetTables, isNot(contains('recurring_rules')));
    });

    test('buildRecurringRuleUpsertCandidates & parseRecurringRuleFromCloud preserve schedule across both v2 and v1 Supabase schemas', () {
      final now = DateTime(2026, 12, 4, 18, 0);
      final cowayRule = RecurringRule(
        id: 'rule-coway',
        title: 'Coway - ตัดบัตรเครดิต',
        transactionType: 'expense',
        sourceAccountId: 'acc-cc',
        destinationAccountId: null,
        categoryId: 'cat-1',
        amountSatang: 49000,
        currencyCode: 'THB',
        frequency: 'monthly',
        dayOfMonth: 5,
        nextRunDate: DateTime(2026, 12, 5, 9, 0),
        endDate: null,
        isActive: true,
        intervalUnits: 1,
        autoPost: true,
        lastPostedDate: DateTime(2026, 11, 5, 9, 0),
        note: 'Auto debit',
        createdAt: DateTime(2026, 10, 5),
        updatedAt: DateTime(2026, 11, 5, 9, 0),
        deletedAt: null,
      );
      final p4pRule = RecurringRule(
        id: 'rule-p4p',
        title: 'เงินส่งเสริมพิเศษ',
        transactionType: 'income',
        sourceAccountId: 'acc-ktb',
        destinationAccountId: 'acc-dest',
        categoryId: 'cat-2',
        amountSatang: 500000,
        currencyCode: 'USD',
        frequency: 'monthly',
        dayOfMonth: 10,
        nextRunDate: DateTime(2026, 12, 10, 9, 0),
        endDate: DateTime(2027, 12, 10),
        isActive: true,
        intervalUnits: 2,
        autoPost: false,
        lastPostedDate: DateTime(2026, 11, 10, 9, 0),
        note: '[work_period:prev_month]',
        createdAt: DateTime(2026, 10, 10),
        updatedAt: DateTime(2026, 11, 10, 9, 0),
        deletedAt: null,
      );

      final candidates = SyncService.buildRecurringRuleUpsertCandidates(
        [cowayRule, p4pRule],
        'user-1',
      );
      expect(candidates.length, 4);

      // Candidate 0 matches standard v2 supabase_schema.sql
      final standardV2 = candidates[0];
      expect(standardV2.first.containsKey('name'), isFalse);
      expect(standardV2.first.containsKey('account_id'), isFalse);
      expect(standardV2.first['title'], 'Coway - ตัดบัตรเครดิต');
      expect(standardV2.first['source_account_id'], 'acc-cc');
      expect(standardV2.first['day_of_month'], 5);

      // Candidate 1 matches original v1 live Supabase schema (name, account_id, next_due_date)
      final originalV1 = candidates[1];
      expect(originalV1.first.keys.toSet(), {
        'id',
        'user_id',
        'name',
        'account_id',
        'category_id',
        'transaction_type',
        'amount_satang',
        'frequency',
        'next_due_date',
        'note',
        'is_active',
        'sync_version',
        'created_at',
        'updated_at',
        'deleted_at',
      });
      expect(originalV1[0]['name'], 'Coway - ตัดบัตรเครดิต');
      expect(originalV1[0]['account_id'], 'acc-cc');
      expect(originalV1[0]['next_due_date'], '2026-12-05');
      expect(originalV1[1]['next_due_date'], '2026-12-10');

      // Round-trip v2 schema parse preserves exact nextRunDate & dayOfMonth
      final parsedV2Coway = SyncService.parseRecurringRuleFromCloud(
        standardV2[0],
        nowOverride: now,
      );
      expect(parsedV2Coway.nextRunDate.value.year, 2026);
      expect(parsedV2Coway.nextRunDate.value.month, 12);
      expect(parsedV2Coway.nextRunDate.value.day, 5);
      expect(parsedV2Coway.dayOfMonth.value, 5);
      expect(parsedV2Coway.lastPostedDate.value?.day, 5);
      expect(parsedV2Coway.autoPost.value, isTrue);

      // Round-trip v1 schema parse restores ALL fields losslessly & strips [sync_*] metadata from note
      final parsedV1Coway = SyncService.parseRecurringRuleFromCloud(
        originalV1[0],
        nowOverride: now,
      );
      expect(parsedV1Coway.title.value, 'Coway - ตัดบัตรเครดิต');
      expect(parsedV1Coway.sourceAccountId.value, 'acc-cc');
      expect(parsedV1Coway.nextRunDate.value.year, 2026);
      expect(parsedV1Coway.nextRunDate.value.month, 12);
      expect(parsedV1Coway.nextRunDate.value.day, 5);
      expect(parsedV1Coway.dayOfMonth.value, 5);
      expect(parsedV1Coway.autoPost.value, isTrue);
      expect(parsedV1Coway.lastPostedDate.value?.day, 5);
      expect(parsedV1Coway.note.value, 'Auto debit [dom:5]');
      expect(parsedV1Coway.note.value, isNot(contains('[sync_')));

      final parsedV1P4p = SyncService.parseRecurringRuleFromCloud(
        originalV1[1],
        nowOverride: now,
      );
      expect(parsedV1P4p.title.value, 'เงินส่งเสริมพิเศษ');
      expect(parsedV1P4p.sourceAccountId.value, 'acc-ktb');
      expect(parsedV1P4p.destinationAccountId.value, 'acc-dest');
      expect(parsedV1P4p.currencyCode.value, 'USD');
      expect(parsedV1P4p.intervalUnits.value, 2);
      expect(parsedV1P4p.autoPost.value, isFalse);
      expect(parsedV1P4p.endDate.value?.year, 2027);
      expect(parsedV1P4p.nextRunDate.value.year, 2026);
      expect(parsedV1P4p.nextRunDate.value.month, 12);
      expect(parsedV1P4p.nextRunDate.value.day, 10);
      expect(parsedV1P4p.dayOfMonth.value, 10);
      expect(parsedV1P4p.note.value, '[work_period:prev_month] [dom:10]');
      expect(parsedV1P4p.note.value, isNot(contains('[sync_')));
    });

    test('isMissingCloudTableError identifies PostgREST PGRST205 & Postgres 42P01 reliably', () {
      expect(
        SyncService.isMissingCloudTableError(
          'PostgrestException(message: Could not find the table \'public.investment_lots\' in the schema cache, code: PGRST205)',
        ),
        isTrue,
      );
      expect(
        SyncService.isMissingCloudTableError(
          'relation "public.investment_sales" does not exist (42P01)',
        ),
        isTrue,
      );
      expect(
        SyncService.isMissingCloudTableError('SocketException: Failed host lookup'),
        isFalse,
      );
      expect(
        SyncService.isMissingCloudTableError('new row violates row-level security policy'),
        isFalse,
      );
    });

    test('selectForcePushTransactions keeps active transactions and soft-deleted transactions referenced by holdings', () {
      final t = DateTime(2026, 12, 1, 10, 0);
      Transaction makeTx(String id, {DateTime? deletedAt}) => Transaction(
            id: id,
            transactionType: 'expense',
            sourceAccountId: 'acc-1',
            destinationAccountId: null,
            categoryId: null,
            assetId: 'asset-1',
            importBatchId: null,
            amountOriginalSatang: 10000,
            currencyCode: 'THB',
            fxRate: '1.000000',
            amountThbSatang: 10000,
            feeThbSatang: 0,
            tag: null,
            taxCategory: null,
            withholdingTaxSatang: 0,
            transactionDate: t,
            workPeriod: null,
            expectedAmountSatang: null,
            note: null,
            isCleared: true,
            syncVersion: 1,
            createdAt: t,
            updatedAt: t,
            deletedAt: deletedAt,
          );

      final allTx = [
        makeTx('tx-active'),
        makeTx('tx-deleted-referenced-lot', deletedAt: t),
        makeTx('tx-deleted-orphan', deletedAt: t),
      ];

      final selected = SyncService.selectForcePushTransactions(
        allTx,
        {'tx-deleted-referenced-lot'},
      );
      expect(selected.map((tx) => tx.id).toList(), ['tx-active', 'tx-deleted-referenced-lot']);
    });

    test(
      'Master Snapshot selective restore recovers missing investment_lots, investment_sales, and asset_prices without overwriting existing tables',
      () async {
        final now = DateTime(2026, 12, 4, 19, 0);
        SharedPreferences.setMockInitialValues({});

        final sourceDb = AppDatabase.forTesting(inMemoryConnection());

        await sourceDb.into(sourceDb.accounts).insert(
              AccountsCompanion.insert(
                id: 'acc-port-1',
                name: 'Dime! Save',
                accountType: 'bank',
                currencyCode: 'THB',
                isDomestic: true,
                createdAt: now,
                updatedAt: now,
              ),
            );
        await sourceDb.into(sourceDb.assets).insert(
              AssetsCompanion.insert(
                id: 'asset-bdms',
                symbol: 'BDMS',
                name: 'Bangkok Dusit Medical Services',
                assetType: 'thai_stock',
                currencyCode: 'THB',
                defaultAccountId: 'acc-port-1',
                createdAt: now,
                updatedAt: now,
              ),
            );
        await sourceDb.into(sourceDb.transactions).insert(
              TransactionsCompanion.insert(
                id: 'tx-buy-1',
                transactionType: 'expense',
                amountOriginalSatang: 250000,
                currencyCode: 'THB',
                amountThbSatang: 250000,
                sourceAccountId: const Value('acc-port-1'),
                assetId: const Value('asset-bdms'),
                transactionDate: now,
                createdAt: now,
                updatedAt: now,
              ),
            );
        await sourceDb.into(sourceDb.transactions).insert(
              TransactionsCompanion.insert(
                id: 'tx-sell-1',
                transactionType: 'income',
                amountOriginalSatang: 60000,
                currencyCode: 'THB',
                amountThbSatang: 60000,
                sourceAccountId: const Value('acc-port-1'),
                assetId: const Value('asset-bdms'),
                transactionDate: now,
                createdAt: now,
                updatedAt: now,
              ),
            );
        await sourceDb.into(sourceDb.investmentLots).insert(
              InvestmentLotsCompanion.insert(
                id: 'lot-1',
                assetId: 'asset-bdms',
                buyTransactionId: 'tx-buy-1',
                buyDate: now,
                quantity: '100.00000000',
                remainingQuantity: '80.00000000',
                costPerUnitOriginalSatang: 2500,
                fxRate: '1.000000',
                costPerUnitThbSatang: 2500,
                pricePerUnitOriginal: const Value('25.0000'),
                pricePerUnitThb: const Value('25.0000'),
                feeThbSatang: 0,
                totalCostThbSatang: const Value(250000),
                remainingCostThbSatang: const Value(200000),
                status: 'partially_closed',
                createdAt: now,
                updatedAt: now,
              ),
            );
        await sourceDb.into(sourceDb.investmentSales).insert(
              InvestmentSalesCompanion.insert(
                id: 'sale-1',
                sellTransactionId: 'tx-sell-1',
                lotId: 'lot-1',
                sellDate: now,
                quantitySold: '20.00000000',
                sellPriceThbSatang: 60000,
                costThbSatang: 50000,
                realizedGainLossThbSatang: 10000,
                priceGainLossThbSatang: const Value(10000),
                fxGainLossThbSatang: const Value(0),
                feeThbSatang: 0,
                createdAt: now,
                updatedAt: now,
              ),
            );
        await sourceDb.into(sourceDb.assetPrices).insert(
              AssetPricesCompanion.insert(
                id: 'price-1',
                assetId: 'asset-bdms',
                priceDate: now,
                marketPriceOriginalSatang: 3000,
                fxRate: '1.000000',
                marketPriceThbSatang: 3000,
                createdAt: now,
                updatedAt: now,
              ),
            );

        final pack = await CloudVaultSnapshotHelper.packDatabaseToCompressedBase64(sourceDb);
        await sourceDb.close();

        // Simulate PC after Force Pull where v1 cloud tables exist (accounts, assets, transactions)
        // while Phase 2 tables were missing on Supabase.
        SharedPreferences.setMockInitialValues({});
        final targetDb = AppDatabase.forTesting(inMemoryConnection());
        addTearDown(() async => targetDb.close());

        await targetDb.into(targetDb.accounts).insert(
              AccountsCompanion.insert(
                id: 'acc-port-1',
                name: 'Dime! Save (Cloud Latest)',
                accountType: 'bank',
                currencyCode: 'THB',
                isDomestic: true,
                createdAt: now,
                updatedAt: now,
              ),
            );
        await targetDb.into(targetDb.assets).insert(
              AssetsCompanion.insert(
                id: 'asset-bdms',
                symbol: 'BDMS',
                name: 'Bangkok Dusit Medical Services',
                assetType: 'thai_stock',
                currencyCode: 'THB',
                defaultAccountId: 'acc-port-1',
                createdAt: now,
                updatedAt: now,
              ),
            );
        await targetDb.into(targetDb.transactions).insert(
              TransactionsCompanion.insert(
                id: 'tx-buy-1',
                transactionType: 'expense',
                amountOriginalSatang: 250000,
                currencyCode: 'THB',
                amountThbSatang: 250000,
                sourceAccountId: const Value('acc-port-1'),
                assetId: const Value('asset-bdms'),
                transactionDate: now,
                createdAt: now,
                updatedAt: now,
              ),
            );
        await targetDb.into(targetDb.transactions).insert(
              TransactionsCompanion.insert(
                id: 'tx-sell-1',
                transactionType: 'income',
                amountOriginalSatang: 60000,
                currencyCode: 'THB',
                amountThbSatang: 60000,
                sourceAccountId: const Value('acc-port-1'),
                assetId: const Value('asset-bdms'),
                transactionDate: now,
                createdAt: now,
                updatedAt: now,
              ),
            );

        final restoredCount = await CloudVaultSnapshotHelper.unpackSelectedTablesFromCompressedBase64(
          pack.base64Payload,
          targetDb,
          {'investment_lots', 'investment_sales', 'asset_prices'},
        );

        expect(restoredCount, 3); // 1 lot + 1 sale + 1 price
        final targetLots = await targetDb.select(targetDb.investmentLots).get();
        expect(targetLots.length, 1);
        expect(targetLots.first.assetId, 'asset-bdms');
        expect(targetLots.first.remainingQuantity, '80.00000000');
        expect(targetLots.first.remainingCostThbSatang, 200000);

        final targetSales = await targetDb.select(targetDb.investmentSales).get();
        expect(targetSales.length, 1);
        expect(targetSales.first.realizedGainLossThbSatang, 10000);

        final targetPrices = await targetDb.select(targetDb.assetPrices).get();
        expect(targetPrices.length, 1);
        expect(targetPrices.first.marketPriceThbSatang, 3000);

        // Existing accounts pulled directly from Supabase should stay untouched
        final targetAcc = await (targetDb.select(targetDb.accounts)..where((a) => a.id.equals('acc-port-1'))).getSingle();
        expect(targetAcc.name, 'Dime! Save (Cloud Latest)');
      },
    );

    test('shouldNotifyUiAfterSync notifies UI after auto force pull even when numeric delta counts are zero', () {
      expect(
        SyncService.shouldNotifyUiAfterSync(
          pulledRows: 0,
          repairedRows: 0,
          dedupedRows: 0,
          postedRecurring: 0,
          didAutoForcePull: true,
        ),
        isTrue,
      );
      expect(
        SyncService.shouldNotifyUiAfterSync(
          pulledRows: 0,
          repairedRows: 0,
          dedupedRows: 0,
          postedRecurring: 0,
          didAutoForcePull: false,
        ),
        isFalse,
      );
    });

    test('shouldForceFullPullInvestmentRecords triggers when either buy or sell transactions lack child rows', () {
      expect(
        SyncService.shouldForceFullPullInvestmentRecords(
          hasOrphanedBuyTxs: false,
          hasOrphanedSellTxs: false,
        ),
        isFalse,
      );
      expect(
        SyncService.shouldForceFullPullInvestmentRecords(
          hasOrphanedBuyTxs: true,
          hasOrphanedSellTxs: false,
        ),
        isTrue,
      );
      expect(
        SyncService.shouldForceFullPullInvestmentRecords(
          hasOrphanedBuyTxs: false,
          hasOrphanedSellTxs: true,
        ),
        isTrue,
      );
    });

    test('shouldPreserveLocalActiveSaleOverCloudSoftDelete blocks cloud delete when parent sell tx is active without replacement', () {
      expect(
        SyncService.shouldPreserveLocalActiveSaleOverCloudSoftDelete(
          localSaleActive: true,
          cloudSaleDeleted: true,
          parentSellTxActive: true,
          cloudHasAnotherActiveSaleForTx: false,
        ),
        isTrue,
      );
      expect(
        SyncService.shouldPreserveLocalActiveSaleOverCloudSoftDelete(
          localSaleActive: true,
          cloudSaleDeleted: true,
          parentSellTxActive: true,
          cloudHasAnotherActiveSaleForTx: true,
        ),
        isFalse,
      );
      expect(
        SyncService.shouldPreserveLocalActiveSaleOverCloudSoftDelete(
          localSaleActive: true,
          cloudSaleDeleted: true,
          parentSellTxActive: false,
          cloudHasAnotherActiveSaleForTx: false,
        ),
        isFalse,
      );
    });

    test('selectMissingCloudSalesToPush picks missing or soft-deleted October sales on iPad without duplicating active cloud sales', () {
      final oct = DateTime(2026, 10, 20, 0, 0);
      InvestmentSale makeSale(String id, String txId, String lotId) => InvestmentSale(
            id: id,
            sellTransactionId: txId,
            lotId: lotId,
            sellDate: oct,
            quantitySold: '1322.2609',
            sellPriceThbSatang: 1454355,
            costThbSatang: 1000000,
            realizedGainLossThbSatang: 454355,
            priceGainLossThbSatang: 454355,
            fxGainLossThbSatang: 0,
            sellFxRate: '1.000000',
            buyFxRate: '1.000000',
            feeThbSatang: 0,
            createdAt: oct,
            updatedAt: oct,
            deletedAt: null,
          );

      final saleMissingOnCloud = makeSale('sale-katech', 'tx-katech', 'lot-katech');
      final saleDeletedOnCloud = makeSale('sale-kset50', 'tx-kset50', 'lot-kset50');
      final saleAlreadyActiveOnCloud = makeSale('sale-scbfp', 'tx-scbfp', 'lot-scbfp');
      final saleReplacedOnCloud = makeSale('sale-replaced', 'tx-replaced', 'lot-replaced');

      final result = SyncService.selectMissingCloudSalesToPush(
        activeLocalSales: [
          saleMissingOnCloud,
          saleDeletedOnCloud,
          saleAlreadyActiveOnCloud,
          saleReplacedOnCloud,
        ],
        activeSellTxIds: {'tx-katech', 'tx-kset50', 'tx-scbfp', 'tx-replaced'},
        cloudSaleIsDeletedById: {
          'sale-kset50': true,
          'sale-scbfp': false,
          'sale-replaced': true,
        },
        cloudActiveSellTxIds: {'tx-scbfp', 'tx-replaced'},
        alreadyQueuedIds: const {},
      );

      expect(
        result.toPush.map((s) => s.id).toList(),
        ['sale-katech', 'sale-kset50'],
      );
      expect(result.bumpUpdatedIds, {'sale-kset50'});
    });

    test(
        'computeTransactionReconciliationPlan pushes missing local active rows, pulls missing cloud active rows, and respects deletes/timestamps',
        () {
      final tOld = DateTime.utc(2026, 8, 7, 9, 0, 0);
      final tBase = DateTime.utc(2026, 12, 18, 10, 0, 0);

      final localManifest = <String, TransactionManifestEntry>{
        // Active local row missing from cloud -> push
        'tx-local-only-active': TransactionManifestEntry(updatedAt: tOld),
        // Soft-deleted local row missing from cloud -> do not push
        'tx-local-only-deleted': TransactionManifestEntry(
          updatedAt: tOld,
          deletedAt: tOld,
        ),
        // Newer local edit (>2s) -> push
        'tx-local-newer': TransactionManifestEntry(
          updatedAt: tBase.add(const Duration(seconds: 5)),
        ),
        // Newer cloud edit (>2s) -> pull
        'tx-cloud-newer': TransactionManifestEntry(updatedAt: tBase),
        // Within 2s tolerance -> skip
        'tx-within-tolerance': TransactionManifestEntry(updatedAt: tBase),
        // Intentionally soft-deleted newer on cloud -> pull
        'tx-cloud-newer-deleted': TransactionManifestEntry(updatedAt: tBase),
        // Tie within 2s tolerance where local is deleted and cloud is active -> pull
        'tx-tie-local-deleted-cloud-active': TransactionManifestEntry(
          updatedAt: tBase,
          deletedAt: tBase,
        ),
      };

      final cloudManifest = <String, TransactionManifestEntry>{
        // Active cloud row missing locally -> pull
        'tx-cloud-only-active': TransactionManifestEntry(updatedAt: tOld),
        // Soft-deleted cloud row missing locally -> do not pull
        'tx-cloud-only-deleted': TransactionManifestEntry(
          updatedAt: tOld,
          deletedAt: tOld,
        ),
        'tx-local-newer': TransactionManifestEntry(updatedAt: tBase),
        'tx-cloud-newer': TransactionManifestEntry(
          updatedAt: tBase.add(const Duration(seconds: 5)),
        ),
        'tx-within-tolerance': TransactionManifestEntry(
          updatedAt: tBase.add(const Duration(seconds: 1)),
        ),
        'tx-cloud-newer-deleted': TransactionManifestEntry(
          updatedAt: tBase.add(const Duration(seconds: 5)),
          deletedAt: tBase.add(const Duration(seconds: 5)),
        ),
        'tx-tie-local-deleted-cloud-active': TransactionManifestEntry(
          updatedAt: tBase.add(const Duration(seconds: 1)),
        ),
      };

      final plan = SyncService.computeTransactionReconciliationPlan(
        localManifest: localManifest,
        cloudManifest: cloudManifest,
      );

      expect(
        plan.idsToPush,
        unorderedEquals(['tx-local-only-active', 'tx-local-newer']),
      );
      expect(
        plan.idsToPull,
        unorderedEquals([
          'tx-cloud-only-active',
          'tx-cloud-newer',
          'tx-cloud-newer-deleted',
          'tx-tie-local-deleted-cloud-active',
        ]),
      );
    });

    test(
        'sanitizeTransactionForeignKeys nullifies dangling FKs, defaults unknown currency_code to THB, and keeps valid rows intact',
        () {
      final validRow = <String, dynamic>{
        'id': 'tx-valid',
        'source_account_id': 'acc-1',
        'destination_account_id': 'acc-2',
        'category_id': 'cat-1',
        'asset_id': 'asset-1',
        'import_batch_id': 'batch-1',
        'currency_code': 'USD',
        'amount_thb': 330000,
      };

      final sanitizedValid = SyncService.sanitizeTransactionForeignKeys(
        validRow,
        validAccountIds: {'acc-1', 'acc-2'},
        validCategoryIds: {'cat-1'},
        validAssetIds: {'asset-1'},
        validBatchIds: {'batch-1'},
        validCurrencies: {'THB', 'USD'},
      );
      expect(sanitizedValid, validRow);

      final danglingRow = <String, dynamic>{
        'id': 'tx-dangling',
        'source_account_id': 'acc-missing',
        'destination_account_id': 'acc-missing-2',
        'category_id': 'cat-missing',
        'asset_id': 'asset-missing',
        'import_batch_id': 'batch-missing',
        'currency_code': 'XYZ',
        'amount_thb': 330000,
      };

      final sanitizedDangling = SyncService.sanitizeTransactionForeignKeys(
        danglingRow,
        validAccountIds: {'acc-1'},
        validCategoryIds: {'cat-1'},
        validAssetIds: {'asset-1'},
        validBatchIds: {'batch-1'},
        validCurrencies: {'THB', 'USD'},
      );

      expect(sanitizedDangling['source_account_id'], isNull);
      expect(sanitizedDangling['destination_account_id'], isNull);
      expect(sanitizedDangling['category_id'], isNull);
      expect(sanitizedDangling['asset_id'], isNull);
      expect(sanitizedDangling['import_batch_id'], isNull);
      expect(sanitizedDangling['currency_code'], 'THB');
      expect(sanitizedDangling['amount_thb'], 330000);

      final nullCurrencyRow = <String, dynamic>{
        'id': 'tx-null-curr',
        'currency_code': null,
      };
      final sanitizedNullCurrency = SyncService.sanitizeTransactionForeignKeys(
        nullCurrencyRow,
        validAccountIds: const {},
        validCategoryIds: const {},
        validAssetIds: const {},
        validBatchIds: const {},
        validCurrencies: {'THB'},
      );
      expect(sanitizedNullCurrency['currency_code'], 'THB');
    });
  });
}
