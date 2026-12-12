import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/features/summary/domain/summary_report_engine.dart';

void main() {
  group('SummaryReportEngine Budgeted-Only Comparison Filter', () {
    test(
      'filters expense totals accurately in integer satang when allowedExpenseCategoryIds is provided',
      () async {
        final db = AppDatabase.forTesting(inMemoryConnection());
        addTearDown(() async => await db.close());

        final accs = await db.accountsDao.getActiveAccounts();
        final accId = accs.first.id;

        const foodBudgetedCat = 'cat-exp-0000-4000-8000-000000000001';
        const fixCostRentCat = 'cat-exp-0000-4000-8000-000000000002';
        const incCat = 'cat-inc-0000-4000-8000-000000000001';

        Future<void> addTx(
          String id,
          String type,
          int satang,
          DateTime date,
          String catId,
        ) async {
          await db.transactionsDao.insertTransaction(
            TransactionsCompanion.insert(
              id: id,
              transactionType: type,
              sourceAccountId: Value(accId),
              categoryId: Value(catId),
              amountOriginalSatang: satang,
              currencyCode: 'THB',
              amountThbSatang: satang,
              transactionDate: date,
              createdAt: date,
              updatedAt: date,
            ),
          );
        }

        // Oct 2026: Income 50,000 THB; Food (budgeted) 3,500.25 THB; Rent (fix cost) 12,000 THB
        await addTx('t1', 'income', 5000000, DateTime(2026, 10, 1), incCat);
        await addTx(
          't2',
          'expense',
          350025,
          DateTime(2026, 10, 5),
          foodBudgetedCat,
        );
        await addTx(
          't3',
          'expense',
          1200000,
          DateTime(2026, 10, 6),
          fixCostRentCat,
        );

        // Nov 2026: Income 50,000 THB; Food (budgeted) 4,200.50 THB; Rent (fix cost) 12,000 THB
        await addTx('t4', 'income', 5000000, DateTime(2026, 11, 1), incCat);
        await addTx(
          't5',
          'expense',
          420050,
          DateTime(2026, 11, 5),
          foodBudgetedCat,
        );
        await addTx(
          't6',
          'expense',
          1200000,
          DateTime(2026, 11, 6),
          fixCostRentCat,
        );

        final allData = await SummaryReportEngine.loadComparisonTable(
          transactionsDao: db.transactionsDao,
          granularity: ReportGranularity.monthly,
          preset: ComparisonPreset.last3,
          anchorDate: DateTime(2026, 11, 1),
          isCashBasis: true,
          isThai: true,
        );

        // last3 returns [Nov, Oct, Sep] or chronological [Sep, Oct, Nov] — check sum
        expect(allData.totalExpenseSatang, equals(350025 + 1200000 + 420050 + 1200000));

        final budgetedData = await SummaryReportEngine.loadComparisonTable(
          transactionsDao: db.transactionsDao,
          granularity: ReportGranularity.monthly,
          preset: ComparisonPreset.last3,
          anchorDate: DateTime(2026, 11, 1),
          isCashBasis: true,
          isThai: true,
          allowedExpenseCategoryIds: {foodBudgetedCat},
        );

        expect(budgetedData.totalExpenseSatang, equals(350025 + 420050));

        final novRow = budgetedData.rows.firstWhere((r) => r.startDate.month == 11);
        final octRow = budgetedData.rows.firstWhere((r) => r.startDate.month == 10);
        expect(novRow.expenseSatang, equals(420050));
        expect(octRow.expenseSatang, equals(350025));

        // Empty allowed set yields zero expenses across all periods
        final emptyData = await SummaryReportEngine.loadComparisonTable(
          transactionsDao: db.transactionsDao,
          granularity: ReportGranularity.monthly,
          preset: ComparisonPreset.last3,
          anchorDate: DateTime(2026, 11, 1),
          isCashBasis: true,
          isThai: true,
          allowedExpenseCategoryIds: <String>{},
        );
        expect(emptyData.totalExpenseSatang, equals(0));
      },
    );
  });
}
