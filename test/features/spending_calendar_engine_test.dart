import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/features/summary/domain/spending_calendar_engine.dart';

void main() {
  Transaction makeTx({
    required String id,
    required String type,
    required int amountThbSatang,
    required DateTime date,
    String? categoryId,
    int feeThbSatang = 0,
    String? tag,
    bool isCleared = true,
    DateTime? deletedAt,
  }) {
    return Transaction(
      id: id,
      transactionType: type,
      sourceAccountId: 'acc-1',
      destinationAccountId: type == 'transfer' ? 'acc-2' : null,
      categoryId: categoryId,
      assetId: null,
      importBatchId: null,
      amountOriginalSatang: amountThbSatang,
      currencyCode: 'THB',
      fxRate: '1.000000',
      amountThbSatang: amountThbSatang,
      feeThbSatang: feeThbSatang,
      tag: tag,
      taxCategory: null,
      withholdingTaxSatang: 0,
      transactionDate: date,
      workPeriod: null,
      expectedAmountSatang: null,
      note: 'Item $id',
      isCleared: isCleared,
      recurringRuleId: null,
      occurrenceKey: null,
      createdAt: date,
      updatedAt: date,
      deletedAt: deletedAt,
      syncVersion: 1,
    );
  }

  Category makeCat({
    required String id,
    required String nameTh,
    bool excludeFromBudget = false,
  }) {
    final now = DateTime(2026, 1, 1);
    return Category(
      id: id,
      nameTh: nameTh,
      nameEn: nameTh,
      categoryType: 'expense',
      parentId: null,
      icon: null,
      color: null,
      isSystem: false,
      isActive: true,
      sortOrder: 0,
      excludeFromBudget: excludeFromBudget,
      createdAt: now,
      updatedAt: now,
      deletedAt: null,
      syncVersion: 1,
    );
  }

  group('SpendingCalendarEngine unit tests', () {
    test('aggregates daily spending, income, no-spend days, and excludes future dates', () {
      final cats = {
        'cat-food': makeCat(id: 'cat-food', nameTh: 'อาหาร'),
        'cat-rent': makeCat(id: 'cat-rent', nameTh: 'ค่าเช่า', excludeFromBudget: true),
      };

      final txs = [
        // Day 1: food 350 THB + 5 THB fee
        makeTx(
          id: 'tx-1',
          type: 'expense',
          amountThbSatang: 35000,
          feeThbSatang: 500,
          date: DateTime(2026, 12, 1, 12, 0),
          categoryId: 'cat-food',
        ),
        // Day 2: rent (Fix Cost) 10,000 THB
        makeTx(
          id: 'tx-2',
          type: 'expense',
          amountThbSatang: 1000000,
          date: DateTime(2026, 12, 2, 9, 0),
          categoryId: 'cat-rent',
        ),
        // Day 3: cleared income 50,000 THB + uncleared accrued income (ignored)
        makeTx(
          id: 'tx-3',
          type: 'income',
          amountThbSatang: 5000000,
          date: DateTime(2026, 12, 3, 10, 0),
          isCleared: true,
        ),
        makeTx(
          id: 'tx-4',
          type: 'income',
          amountThbSatang: 1000000,
          date: DateTime(2026, 12, 3, 11, 0),
          isCleared: false,
        ),
        // Day 4: investment buy (ignored from spending)
        makeTx(
          id: 'tx-5',
          type: 'expense',
          amountThbSatang: 200000,
          date: DateTime(2026, 12, 4, 15, 0),
          tag: 'investment_buy:lot-1',
        ),
        // Day 4: special project expense 5,000 THB
        makeTx(
          id: 'tx-6',
          type: 'expense',
          amountThbSatang: 500000,
          date: DateTime(2026, 12, 4, 18, 0),
          categoryId: 'cat-food',
          tag: 'project:japan-trip',
        ),
      ];

      // Reference date is Dec 5, 2026 -> elapsedDays = 5 (days 1..5); days 6..31 are future
      final allData = SpendingCalendarEngine.buildMonthData(
        year: 2026,
        month: 12,
        transactions: txs,
        categoriesById: cats,
        monthlyBudgetLimitSatang: 3100000, // ฿1,000/day baseline
        excludeFixCost: false,
        referenceNow: DateTime(2026, 12, 5, 18, 0),
      );

      expect(allData.daysInMonth, 31);
      expect(allData.elapsedDaysCount, 5);
      expect(allData.totalExpenseSatang, 35500 + 1000000 + 500000);
      expect(allData.totalIncomeSatang, 5000000);
      // Elapsed days 1..5: spent on days 1, 2, 4 -> no-spend days are 3 and 5 (2 days)
      expect(allData.noSpendDaysCount, 2);
      expect(allData.dayOf(3)!.isNoSpendDay, isTrue);
      expect(allData.dayOf(5)!.isNoSpendDay, isTrue);
      expect(allData.dayOf(6)!.isFuture, isTrue);
      expect(allData.dayOf(6)!.isNoSpendDay, isFalse);
      expect(allData.highestSpendDay, 2);
      expect(allData.highestSpendSatang, 1000000);

      // Now exclude Fix Cost & Special Projects
      final filteredData = SpendingCalendarEngine.buildMonthData(
        year: 2026,
        month: 12,
        transactions: txs,
        categoriesById: cats,
        monthlyBudgetLimitSatang: 3100000,
        excludeFixCost: true,
        referenceNow: DateTime(2026, 12, 5, 18, 0),
      );

      expect(filteredData.totalExpenseSatang, 35500);
      expect(filteredData.excludedFixCostSatang, 1500000);
      expect(filteredData.noSpendDaysCount, 4); // Days 2, 3, 4, 5
      expect(filteredData.highestSpendDay, 1);
    });

    test('handles leap year February vs non-leap year accurately', () {
      final leap = SpendingCalendarEngine.buildMonthData(
        year: 2024,
        month: 2,
        transactions: const [],
        categoriesById: const {},
        referenceNow: DateTime(2024, 3, 1),
      );
      final nonLeap = SpendingCalendarEngine.buildMonthData(
        year: 2026,
        month: 2,
        transactions: const [],
        categoriesById: const {},
        referenceNow: DateTime(2026, 3, 1),
      );
      expect(leap.daysInMonth, 29);
      expect(leap.noSpendDaysCount, 29);
      expect(nonLeap.daysInMonth, 28);
      expect(nonLeap.noSpendDaysCount, 28);
    });

    test('computes heat-map levels and compact satang labels accurately', () {
      const baseline = 100000; // ฿1,000
      expect(
        SpendingCalendarEngine.computeHeatLevel(expenseSatang: 0, dailyBaselineSatang: baseline),
        0,
      );
      expect(
        SpendingCalendarEngine.computeHeatLevel(expenseSatang: 45000, dailyBaselineSatang: baseline),
        1,
      );
      expect(
        SpendingCalendarEngine.computeHeatLevel(expenseSatang: 95000, dailyBaselineSatang: baseline),
        2,
      );
      expect(
        SpendingCalendarEngine.computeHeatLevel(expenseSatang: 150000, dailyBaselineSatang: baseline),
        3,
      );
      expect(
        SpendingCalendarEngine.computeHeatLevel(expenseSatang: 250000, dailyBaselineSatang: baseline),
        4,
      );

      expect(SpendingCalendarEngine.formatCompactSatang(0), '');
      expect(SpendingCalendarEngine.formatCompactSatang(4550), '45.5');
      expect(SpendingCalendarEngine.formatCompactSatang(35000), '350');
      expect(SpendingCalendarEngine.formatCompactSatang(125000), '1.3k');
      expect(SpendingCalendarEngine.formatCompactSatang(1500000), '15k');
      expect(SpendingCalendarEngine.formatCompactSatang(12500000), '125k');
      expect(SpendingCalendarEngine.formatCompactSatang(120000000), '1.2M');
    });

    test('loads month data directly from in-memory SQLite DAOs', () async {
      final db = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(db.close);

      final seed = DateTime(2026, 11, 10, 14, 30);
      await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              id: 'acc-1',
              name: 'KBANK',
              accountType: 'bank',
              currencyCode: 'THB',
              isDomestic: true,
              createdAt: seed,
              updatedAt: seed,
            ),
          );
      await db.into(db.categories).insert(
            CategoriesCompanion.insert(
              id: 'cat-1',
              nameTh: 'อาหาร',
              nameEn: 'Food',
              categoryType: 'expense',
              createdAt: seed,
              updatedAt: seed,
            ),
          );
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: 'tx-db-1',
              transactionType: 'expense',
              sourceAccountId: const Value('acc-1'),
              categoryId: const Value('cat-1'),
              amountOriginalSatang: 25000,
              currencyCode: 'THB',
              amountThbSatang: 25000,
              transactionDate: seed,
              note: const Value('Coffee'),
              createdAt: seed,
              updatedAt: seed,
            ),
          );

      final monthData = await SpendingCalendarEngine.loadMonthData(
        transactionsDao: db.transactionsDao,
        categoriesDao: db.categoriesDao,
        budgetsDao: db.budgetsDao,
        year: 2026,
        month: 11,
        referenceNow: DateTime(2026, 11, 15),
      );

      expect(monthData.totalExpenseSatang, 25000);
      expect(monthData.dayOf(10)!.expenseSatang, 25000);
      expect(monthData.dayOf(10)!.txCount, 1);
      expect(monthData.noSpendDaysCount, 14);
    });
  });
}
