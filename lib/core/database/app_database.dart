import 'dart:convert';
import 'package:drift/drift.dart';
import 'tables/all_tables.dart';
import 'daos/accounts_dao.dart';
import 'daos/credit_card_dao.dart';
import 'daos/categories_dao.dart';
import 'daos/transactions_dao.dart';
import 'daos/budgets_dao.dart';
import 'daos/investments_dao.dart';
import 'daos/liabilities_dao.dart';
import 'daos/insurance_dao.dart';
import 'daos/recurring_transactions_dao.dart';
import 'daos/financial_health_dao.dart';
import 'daos/projects_dao.dart';
import 'daos/tax_dao.dart';
import 'daos/remittances_dao.dart';
import 'daos/import_batches_dao.dart';
import 'daos/sync_dao.dart';
import 'connection/connection.dart' as impl;
import 'seed_data.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Currencies,
    FxRates,
    Accounts,
    Categories,
    Assets,
    Transactions,
    AuditLogs,
    CreditCardInstallments,
    InvestmentLots,
    InvestmentSales,
    AssetPrices,
    Budgets,
    RecurringRules,
    TaxDeductions,
    ForeignRemittances,
    FinancialHealthSettings,
    BalanceSnapshots,
    InvestmentIncomes,
    Liabilities,
    InsurancePolicies,
    Projects,
    TaxRules,
    TaxResidencyRecords,
    ImportBatches,
    ConflictLogs,
    InvestmentPortfolios,
  ],
  daos: [
    AccountsDao,
    CreditCardDao,
    CategoriesDao,
    TransactionsDao,
    BudgetsDao,
    InvestmentsDao,
    LiabilitiesDao,
    InsuranceDao,
    RecurringTransactionsDao,
    FinancialHealthDao,
    ProjectsDao,
    TaxDao,
    RemittancesDao,
    ImportBatchesDao,
    SyncDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? e]) : super(e ?? impl.openConnection());

  AppDatabase.forTesting(super.connection);

  @override
  int get schemaVersion => 17;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (Migrator m) async {
        final existingTables = await customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE '_drift_%';",
        ).get();
        if (existingTables.isNotEmpty) {
          // Tables already exist in this database file (e.g. from restored backup, CSV import, or master snapshot with user_version = 0).
          // Do NOT run m.createAll() as it throws 'SqliteException(1): index idx_trans_date already exists'.
          for (final entity in allSchemaEntities) {
            if (entity is TableInfo) {
              final exists = existingTables.any((t) => t.data['name'] == entity.actualTableName);
              if (!exists) {
                await m.createTable(entity);
              }
            }
          }
          await _ensureAllColumnsExist(m);
          await _ensureAllIndexesExist();
          await applyV16DataRepairs();
          await customStatement('PRAGMA user_version = $schemaVersion;');
          return;
        }
        await m.createAll();
        await _ensureAllIndexesExist();
        await SeedData.insertSeedData(this);
        await SeedData.insertTaxRulesSeedData(this);
      },
      onUpgrade: (Migrator m, int from, int to) async {
        if (from < 2) {
          await _safeAddColumn(m, transactions, transactions.feeThbSatang);
          await _safeAddColumn(m, transactions, transactions.tag);
        }
        if (from < 3) {
          await _safeAddColumn(m, assets, assets.market);
          await _safeAddColumn(m, assets, assets.note);
          await _safeAddColumn(m, assets, assets.extraDetailsJson);
          await _safeAddColumn(m, investmentLots, investmentLots.totalCostThbSatang);
          await _safeAddColumn(m, investmentLots, investmentLots.remainingCostThbSatang);
          await _safeAddColumn(m, investmentSales, investmentSales.priceGainLossThbSatang);
          await _safeAddColumn(m, investmentSales, investmentSales.fxGainLossThbSatang);
          await _safeAddColumn(m, investmentSales, investmentSales.sellFxRate);
          await _safeAddColumn(m, investmentSales, investmentSales.buyFxRate);
          await _safeCreateTable(m, investmentIncomes);
        }
        if (from < 4) {
          await _safeCreateTable(m, liabilities);
          await _safeCreateTable(m, insurancePolicies);
          await _safeAddColumn(m, recurringRules, recurringRules.intervalUnits);
          await _safeAddColumn(m, recurringRules, recurringRules.autoPost);
          await _safeAddColumn(m, recurringRules, recurringRules.lastPostedDate);
          await _safeAddColumn(m, recurringRules, recurringRules.note);
          await _safeAddColumn(m, financialHealthSettings, financialHealthSettings.warningValue);
        }
        if (from < 5) {
          await _safeCreateTable(m, projects);
        }
        if (from < 6) {
          await _safeCreateTable(m, taxRules);
          await _safeCreateTable(m, taxResidencyRecords);
          await _safeAddColumn(m, transactions, transactions.taxCategory);
          await _safeAddColumn(m, transactions, transactions.withholdingTaxSatang);
          await _safeAddColumn(m, foreignRemittances, foreignRemittances.destinationAccountId);
          await _safeAddColumn(m, foreignRemittances, foreignRemittances.incomeSourceType);
          await _safeAddColumn(m, foreignRemittances, foreignRemittances.isPrincipal);
          await _safeAddColumn(m, foreignRemittances, foreignRemittances.taxYearRemitted);
          await _safeAddColumn(m, foreignRemittances, foreignRemittances.taxableReason);
          try {
            await SeedData.insertTaxRulesSeedData(this);
          } catch (_) {}
        }
        if (from < 7) {
          await _safeCreateTable(m, importBatches);
          await _safeCreateTable(m, conflictLogs);
          await _safeAddColumn(m, transactions, transactions.importBatchId);
          await _safeAddColumn(m, transactions, transactions.syncVersion);
          await _safeAddColumn(m, accounts, accounts.syncVersion);
          await _safeAddColumn(m, categories, categories.syncVersion);
        }
        if (from < 8) {
          await _safeAddColumn(m, transactions, transactions.workPeriod);
          await _safeAddColumn(m, transactions, transactions.expectedAmountSatang);
        }
        if (from < 9) {
          await _safeAddColumn(m, investmentLots, investmentLots.pricePerUnitOriginal);
          await _safeAddColumn(m, investmentLots, investmentLots.pricePerUnitThb);
          await _safeAddColumn(m, assetPrices, assetPrices.marketPriceOriginal);
          await _safeAddColumn(m, assetPrices, assetPrices.marketPriceThb);
        }
        if (from < 10) {
          await _safeAddColumn(m, categories, categories.sortOrder);
        }
        if (from < 11) {
          await _safeAddColumn(m, accounts, accounts.icon);
          await _safeAddColumn(m, assets, assets.icon);
        }
        if (from < 12) {
          await _safeCreateTable(m, investmentPortfolios);
          await _safeAddColumn(m, assets, assets.portfolioId);
        }
        if (from < 13) {
          await _safeAddColumn(m, accounts, accounts.isDefault);
        }
        if (from < 14) {
          await _safeAddColumn(m, categories, categories.excludeFromBudget);
        }
        if (from < 15) {
          await _safeAddColumn(m, transactions, transactions.recurringRuleId);
          await _safeAddColumn(m, transactions, transactions.occurrenceKey);
        }
        if (from < 16) {
          await applyV16DataRepairs();
          await _ensureAllIndexesExist();
        }
        if (from < 17) {
          await _ensureAllIndexesExist();
        }
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON;');
        await categoriesDao.ensureEssentialTaxCategories();
        await customStatement(
          "UPDATE transactions SET is_cleared = 1, work_period = NULL, expected_amount_satang = NULL WHERE transaction_type != 'income' AND is_cleared = 0;",
        );
        await customStatement(
          "UPDATE transactions SET source_account_id = destination_account_id WHERE (source_account_id IS NULL OR source_account_id = '') AND destination_account_id IS NOT NULL;",
        );
        await customStatement(
          "UPDATE transactions SET destination_account_id = source_account_id WHERE (destination_account_id IS NULL OR destination_account_id = '') AND transaction_type = 'income' AND source_account_id IS NOT NULL;",
        );
        await insuranceDao.patchLegacyInsuranceTransactions();
        await investmentsDao.repairOrphanedBuyLotsFromTransactions();
        await transactionsDao.cleanupExpiredDeletedTransactions();
      },
    );
  }

  Future<void> _safeAddColumn(Migrator m, dynamic table, GeneratedColumn col) async {
    try {
      await m.addColumn(table, col);
    } catch (_) {}
  }

  Future<void> _safeCreateTable(Migrator m, TableInfo table) async {
    try {
      await m.createTable(table);
    } catch (_) {}
  }

  Future<void> _ensureAllColumnsExist(Migrator m) async {
    await _safeAddColumn(m, transactions, transactions.feeThbSatang);
    await _safeAddColumn(m, transactions, transactions.tag);
    await _safeAddColumn(m, assets, assets.market);
    await _safeAddColumn(m, assets, assets.note);
    await _safeAddColumn(m, assets, assets.extraDetailsJson);
    await _safeAddColumn(m, investmentLots, investmentLots.totalCostThbSatang);
    await _safeAddColumn(m, investmentLots, investmentLots.remainingCostThbSatang);
    await _safeAddColumn(m, investmentSales, investmentSales.priceGainLossThbSatang);
    await _safeAddColumn(m, investmentSales, investmentSales.fxGainLossThbSatang);
    await _safeAddColumn(m, investmentSales, investmentSales.sellFxRate);
    await _safeAddColumn(m, investmentSales, investmentSales.buyFxRate);
    await _safeAddColumn(m, recurringRules, recurringRules.intervalUnits);
    await _safeAddColumn(m, recurringRules, recurringRules.autoPost);
    await _safeAddColumn(m, recurringRules, recurringRules.lastPostedDate);
    await _safeAddColumn(m, recurringRules, recurringRules.note);
    await _safeAddColumn(m, financialHealthSettings, financialHealthSettings.warningValue);
    await _safeAddColumn(m, transactions, transactions.taxCategory);
    await _safeAddColumn(m, transactions, transactions.withholdingTaxSatang);
    await _safeAddColumn(m, foreignRemittances, foreignRemittances.destinationAccountId);
    await _safeAddColumn(m, foreignRemittances, foreignRemittances.incomeSourceType);
    await _safeAddColumn(m, foreignRemittances, foreignRemittances.isPrincipal);
    await _safeAddColumn(m, foreignRemittances, foreignRemittances.taxYearRemitted);
    await _safeAddColumn(m, foreignRemittances, foreignRemittances.taxableReason);
    await _safeAddColumn(m, transactions, transactions.importBatchId);
    await _safeAddColumn(m, transactions, transactions.syncVersion);
    await _safeAddColumn(m, accounts, accounts.syncVersion);
    await _safeAddColumn(m, categories, categories.syncVersion);
    await _safeAddColumn(m, transactions, transactions.workPeriod);
    await _safeAddColumn(m, transactions, transactions.expectedAmountSatang);
    await _safeAddColumn(m, investmentLots, investmentLots.pricePerUnitOriginal);
    await _safeAddColumn(m, investmentLots, investmentLots.pricePerUnitThb);
    await _safeAddColumn(m, assetPrices, assetPrices.marketPriceOriginal);
    await _safeAddColumn(m, assetPrices, assetPrices.marketPriceThb);
    await _safeAddColumn(m, categories, categories.sortOrder);
    await _safeAddColumn(m, accounts, accounts.icon);
    await _safeAddColumn(m, accounts, accounts.isDefault);
    await _safeAddColumn(m, assets, assets.icon);
    await _safeAddColumn(m, assets, assets.portfolioId);
    await _safeAddColumn(m, categories, categories.excludeFromBudget);
    await _safeAddColumn(m, transactions, transactions.recurringRuleId);
    await _safeAddColumn(m, transactions, transactions.occurrenceKey);
  }

  Future<void> _ensureAllIndexesExist() async {
    const indexSqls = [
      // Existing v1..v16 indexes
      'CREATE INDEX IF NOT EXISTS idx_trans_date ON transactions (transaction_date);',
      'CREATE INDEX IF NOT EXISTS idx_trans_source_acc ON transactions (source_account_id);',
      'CREATE INDEX IF NOT EXISTS idx_trans_category ON transactions (category_id);',
      'CREATE INDEX IF NOT EXISTS idx_trans_asset ON transactions (asset_id);',
      'CREATE INDEX IF NOT EXISTS idx_trans_deleted_at ON transactions (deleted_at);',
      'CREATE INDEX IF NOT EXISTS idx_trans_import_batch ON transactions (import_batch_id);',
      'CREATE INDEX IF NOT EXISTS idx_lots_asset ON investment_lots (asset_id);',
      'CREATE INDEX IF NOT EXISTS idx_sales_lot ON investment_sales (lot_id);',
      'CREATE INDEX IF NOT EXISTS idx_snapshots_acc_date ON balance_snapshots (account_id, snapshot_date);',
      'CREATE INDEX IF NOT EXISTS idx_incomes_asset ON investment_incomes (asset_id);',
      // v17 performance indexes
      'CREATE INDEX IF NOT EXISTS idx_trans_dest_acc ON transactions (destination_account_id);',
      'CREATE INDEX IF NOT EXISTS idx_trans_deleted_date ON transactions (deleted_at, transaction_date);',
      'CREATE INDEX IF NOT EXISTS idx_trans_recurring_occ ON transactions (recurring_rule_id, occurrence_key);',
      'CREATE INDEX IF NOT EXISTS idx_trans_updated_at ON transactions (updated_at);',
      'CREATE INDEX IF NOT EXISTS idx_trans_work_period ON transactions (work_period);',
      'CREATE INDEX IF NOT EXISTS idx_asset_prices_asset_date ON asset_prices (asset_id, price_date);',
      'CREATE INDEX IF NOT EXISTS idx_asset_prices_deleted ON asset_prices (deleted_at);',
      'CREATE INDEX IF NOT EXISTS idx_fx_rates_pair_date ON fx_rates (base_currency, target_currency, effective_date);',
      'CREATE INDEX IF NOT EXISTS idx_lots_buy_tx ON investment_lots (buy_transaction_id);',
      'CREATE INDEX IF NOT EXISTS idx_lots_asset_del_status ON investment_lots (asset_id, deleted_at, status);',
      'CREATE INDEX IF NOT EXISTS idx_sales_sell_tx ON investment_sales (sell_transaction_id);',
      'CREATE INDEX IF NOT EXISTS idx_sales_date ON investment_sales (sell_date);',
      'CREATE INDEX IF NOT EXISTS idx_sales_deleted ON investment_sales (deleted_at);',
      'CREATE INDEX IF NOT EXISTS idx_incomes_tx ON investment_incomes (transaction_id);',
      'CREATE INDEX IF NOT EXISTS idx_incomes_deleted ON investment_incomes (deleted_at);',
      'CREATE INDEX IF NOT EXISTS idx_remit_tx ON foreign_remittances (remittance_transaction_id);',
      'CREATE INDEX IF NOT EXISTS idx_remit_year ON foreign_remittances (tax_year_remitted);',
      'CREATE INDEX IF NOT EXISTS idx_remit_deleted ON foreign_remittances (deleted_at);',
      'CREATE INDEX IF NOT EXISTS idx_audit_entity_action ON audit_logs (entity_table, action);',
      'CREATE INDEX IF NOT EXISTS idx_budgets_cat_del ON budgets (category_id, deleted_at);',
      'CREATE INDEX IF NOT EXISTS idx_tax_ded_year_del ON tax_deductions (tax_year, deleted_at);',
      'CREATE INDEX IF NOT EXISTS idx_recurring_active_next ON recurring_rules (is_active, next_run_date);',
      'CREATE INDEX IF NOT EXISTS idx_accounts_updated_at ON accounts (updated_at);',
      'CREATE INDEX IF NOT EXISTS idx_categories_updated_at ON categories (updated_at);',
    ];
    for (final sql in indexSqls) {
      try {
        await customStatement(sql);
      } catch (_) {}
    }
  }

  /// Idempotent data-integrity repairs for Schema v16:
  /// 1. Fixes the seeded 35% Thai tax bracket typo (50,000,001 -> 500,000,001 satang).
  /// 2. Repairs legacy investment_income transactions that stored NET instead of GROSS
  ///    in amount_thb_satang (which caused double WHT deduction in cash balances).
  /// 3. Aligns legacy seeded financial_health_settings metric codes and percentage units.
  Future<void> applyV16DataRepairs() async {
    final now = DateTime.now();

    // 1. Repair 35% tax bracket typo in tax_rules
    try {
      final rules = await select(taxRules).get();
      for (final rule in rules) {
        try {
          final decoded = jsonDecode(rule.bracketsJson);
          if (decoded is! List) continue;
          bool changed = false;
          final updatedList = <dynamic>[];
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final minSatang = (item['minSatang'] as num?)?.toInt();
              final maxSatang = item['maxSatang'];
              final rate = double.tryParse(item['ratePercent']?.toString() ?? '');
              if (minSatang == 50000001 && maxSatang == null && rate == 35.0) {
                updatedList.add({
                  ...item,
                  'minSatang': 500000001,
                });
                changed = true;
                continue;
              }
            }
            updatedList.add(item);
          }
          if (changed) {
            await (update(taxRules)..where((r) => r.id.equals(rule.id))).write(
              TaxRulesCompanion(
                bracketsJson: Value(jsonEncode(updatedList)),
                updatedAt: Value(now),
              ),
            );
          }
        } catch (_) {}
      }
    } catch (_) {}

    // 2. Repair legacy dividend/interest transactions storing NET instead of GROSS
    try {
      final incomes = await (select(investmentIncomes)
            ..where((i) => i.withholdingTaxThbSatang.isBiggerThanValue(0)))
          .get();
      for (final inc in incomes) {
        if (inc.grossAmountThbSatang == inc.netAmountThbSatang) continue;
        final tx = await (select(transactions)..where((t) => t.id.equals(inc.transactionId)))
            .getSingleOrNull();
        if (tx != null && tx.amountThbSatang == inc.netAmountThbSatang) {
          await (update(transactions)..where((t) => t.id.equals(tx.id))).write(
            TransactionsCompanion(
              amountThbSatang: Value(inc.grossAmountThbSatang),
              feeThbSatang: const Value(0),
              updatedAt: Value(now),
            ),
          );
        }
      }
    } catch (_) {}

    // 3. Repair legacy seeded financial_health_settings metric codes & 100x wrong percentage units
    try {
      final existingSettings = await select(financialHealthSettings).get();
      final existingCodes = existingSettings.map((s) => s.metricCode).toSet();

      const legacyRenameMap = {
        'liquidity': 'basic_liquidity',
        'debt_burden': 'debt_to_asset',
        'debt_service': 'dti',
      };
      const legacyUnitFixMap = {
        'savings_rate': ('0.1', '10.0'),
        'investment_ratio': ('0.5', '50.0'),
        'debt_to_asset': ('0.5', '50.0'),
        'dti': ('0.4', '40.0'),
      };

      for (final s in existingSettings) {
        String nextCode = s.metricCode;
        String nextTarget = s.targetValue;
        bool changed = false;

        final renamed = legacyRenameMap[nextCode];
        if (renamed != null && !existingCodes.contains(renamed)) {
          existingCodes.add(renamed);
          nextCode = renamed;
          changed = true;
        }

        final unitFix = legacyUnitFixMap[nextCode];
        if (unitFix != null && nextTarget.trim() == unitFix.$1) {
          nextTarget = unitFix.$2;
          changed = true;
        }

        if (changed) {
          await (update(financialHealthSettings)..where((f) => f.id.equals(s.id))).write(
            FinancialHealthSettingsCompanion(
              metricCode: Value(nextCode),
              targetValue: Value(nextTarget),
              updatedAt: Value(now),
            ),
          );
        }
      }
    } catch (_) {}
  }

  /// Rollback companion for Schema v16 -> v15 (reverts user_version; preserves data safely).
  Future<void> rollbackV16ToV15() async {
    await customStatement('DROP INDEX IF EXISTS idx_snapshots_acc_date;');
    await customStatement('PRAGMA user_version = 15;');
  }

  /// Rollback companion for Schema v17 -> v16 (drops v17 performance indexes; preserves all data).
  Future<void> rollbackV17ToV16() async {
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
    for (final idx in v17Indexes) {
      await customStatement('DROP INDEX IF EXISTS $idx;');
    }
    await customStatement('PRAGMA user_version = 16;');
  }
}

