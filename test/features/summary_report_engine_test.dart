import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/features/summary/domain/summary_report_engine.dart';

void main() {
  late AppDatabase db;
  late String defaultAccountId;

  setUp(() async {
    db = AppDatabase.forTesting(inMemoryConnection());
    final accs = await db.accountsDao.getActiveAccounts();
    defaultAccountId = accs.first.id;
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> insertTx({
    required String id,
    required String type,
    required int satang,
    required DateTime date,
    String? categoryId,
    String? tag,
    String? note,
    String? workPeriod,
    bool isCleared = true,
    int feeSatang = 0,
  }) async {
    await db.transactionsDao.insertTransaction(
      TransactionsCompanion.insert(
        id: id,
        transactionType: type,
        sourceAccountId: Value(defaultAccountId),
        categoryId: Value(categoryId),
        tag: Value(tag),
        note: Value(note),
        workPeriod: Value(workPeriod),
        isCleared: Value(isCleared),
        amountOriginalSatang: satang,
        currencyCode: 'THB',
        amountThbSatang: satang,
        feeThbSatang: Value(feeSatang),
        transactionDate: date,
        createdAt: date,
        updatedAt: date,
      ),
    );
  }

  group('SummaryReportEngine - Pure Helpers', () {
    test('computeCashFlowSlices computes 100% breakdown when surplus covers investment', () {
      final slices = SummaryReportEngine.computeCashFlowSlices(
        livingIncomeSatang: 10000000, // 100,000 THB
        expenseSatang: 4000000, // 40,000 THB (40%)
        investmentSatang: 2500000, // 25,000 THB (25%)
      );

      expect(slices.length, equals(3));
      expect(slices[0].type, equals(CashFlowSliceType.expense));
      expect(slices[0].percentage, closeTo(40.0, 0.01));
      expect(slices[1].type, equals(CashFlowSliceType.investment));
      expect(slices[1].percentage, closeTo(25.0, 0.01));
      expect(slices[2].type, equals(CashFlowSliceType.remainingCash));
      expect(slices[2].amountSatang, equals(3500000));
      expect(slices[2].percentage, closeTo(35.0, 0.01));
    });

    test('computeCashFlowSlices handles overspend (outflow > income) cleanly without negative slices', () {
      final slices = SummaryReportEngine.computeCashFlowSlices(
        livingIncomeSatang: 5000000, // 50,000 THB
        expenseSatang: 6000000, // 60,000 THB
        investmentSatang: 2000000, // 20,000 THB
      );

      expect(slices.length, equals(2));
      expect(slices[0].type, equals(CashFlowSliceType.expense));
      expect(slices[0].percentage, closeTo(75.0, 0.01));
      expect(slices[1].type, equals(CashFlowSliceType.investment));
      expect(slices[1].percentage, closeTo(25.0, 0.01));
    });

    test('computeCashFlowSlices returns empty list when all zero', () {
      final slices = SummaryReportEngine.computeCashFlowSlices(
        livingIncomeSatang: 0,
        expenseSatang: 0,
        investmentSatang: 0,
      );
      expect(slices, isEmpty);
    });

    test('formatCompactBaht formats zero, small, thousands, millions, and negatives accurately', () {
      expect(SummaryReportEngine.formatCompactBaht(0), equals('฿0'));
      expect(SummaryReportEngine.formatCompactBaht(85000), equals('฿850'));
      expect(SummaryReportEngine.formatCompactBaht(7650000), equals('฿76.5k'));
      expect(SummaryReportEngine.formatCompactBaht(5000000), equals('฿50k'));
      expect(SummaryReportEngine.formatCompactBaht(125000000), equals('฿1.25M'));
      expect(SummaryReportEngine.formatCompactBaht(-420000), equals('-฿4.2k'));
      expect(SummaryReportEngine.formatCompactBaht(3250000, showSign: true), equals('+฿32.5k'));
    });

    test('computeDeltaPercent handles zero baseline and signed changes', () {
      expect(SummaryReportEngine.computeDeltaPercent(1000, 0), isNull);
      expect(SummaryReportEngine.computeDeltaPercent(1200, 1000), equals(20));
      expect(SummaryReportEngine.computeDeltaPercent(750, 1000), equals(-25));
    });
  });

  group('SummaryReportEngine - Period Report & Comparison Queries', () {
    test('loadPeriodReport uses targetDate for MoM comparison and respects workPeriod vs cashBasis', () async {
      // Oct 2026: Salary 60k, Expense 20k -> Savings 40k
      await insertTx(
        id: 'oct-inc',
        type: 'income',
        satang: 6000000,
        date: DateTime(2026, 10, 25),
        categoryId: 'cat-inc-0000-4000-8000-000000000001',
      );
      await insertTx(
        id: 'oct-exp',
        type: 'expense',
        satang: 2000000,
        date: DateTime(2026, 10, 15),
        categoryId: 'cat-exp-0000-4000-8000-000000000001',
      );

      // Nov 2026: Salary 80k, P4P workPeriod=2026-11 paid in Dec (20k), Expense 30k, Invest 10k, Dividend 2k
      await insertTx(
        id: 'nov-inc',
        type: 'income',
        satang: 8000000,
        date: DateTime(2026, 11, 25),
        categoryId: 'cat-inc-0000-4000-8000-000000000001',
      );
      await insertTx(
        id: 'nov-p4p-paid-dec',
        type: 'income',
        satang: 2000000,
        date: DateTime(2026, 12, 5),
        workPeriod: '2026-11',
        categoryId: 'cat-inc-0000-4000-8000-000000000001',
      );
      await insertTx(
        id: 'nov-exp',
        type: 'expense',
        satang: 3000000,
        date: DateTime(2026, 11, 10),
        categoryId: 'cat-exp-0000-4000-8000-000000000001',
      );
      await insertTx(
        id: 'nov-inv',
        type: 'invest_buy',
        satang: 1000000,
        date: DateTime(2026, 11, 12),
        tag: 'investment_buy:asset-1',
      );
      await insertTx(
        id: 'nov-div',
        type: 'income',
        satang: 200000,
        date: DateTime(2026, 11, 20),
        categoryId: 'cat-inc-0000-4000-8000-000000000003',
        tag: 'dividend:asset-1',
      );

      // Work Period mode for Nov 2026 -> livingIncome = 100k, expense = 30k, savings = 70k
      // Oct 2026 savings = 40k -> MoM savings = +75%
      final workReport = await SummaryReportEngine.loadPeriodReport(
        transactionsDao: db.transactionsDao,
        categoriesDao: db.categoriesDao,
        investmentsDao: db.investmentsDao,
        granularity: ReportGranularity.monthly,
        targetDate: DateTime(2026, 11, 1),
        isCashBasis: false,
        isThai: true,
        uncategorizedLabel: 'ไม่ระบุหมวดหมู่',
      );

      expect(workReport.livingIncomeSatang, equals(10000000));
      expect(workReport.expenseSatang, equals(3000000));
      expect(workReport.investmentSatang, equals(1000000));
      expect(workReport.assetYieldSatang, equals(200000));
      expect(workReport.savingsSatang, equals(7000000));
      expect(workReport.remainingCashAfterInvestSatang, equals(6000000));
      expect(workReport.savingsDeltaPercent, equals(75));
      expect(workReport.expenseDeltaPercent, equals(50)); // 30k vs 20k
      expect(workReport.daysInMonth, equals(30));

      // Cash Basis mode for Nov 2026 -> livingIncome = 80k (Dec P4P excluded), savings = 50k
      // Oct 2026 savings = 40k -> MoM savings = +25%
      final cashReport = await SummaryReportEngine.loadPeriodReport(
        transactionsDao: db.transactionsDao,
        categoriesDao: db.categoriesDao,
        investmentsDao: db.investmentsDao,
        granularity: ReportGranularity.monthly,
        targetDate: DateTime(2026, 11, 1),
        isCashBasis: true,
        isThai: true,
        uncategorizedLabel: 'ไม่ระบุหมวดหมู่',
      );

      expect(cashReport.livingIncomeSatang, equals(8000000));
      expect(cashReport.savingsSatang, equals(5000000));
      expect(cashReport.savingsDeltaPercent, equals(25));
    });

    test('loadComparisonTable builds 3-month, YoY, and custom comparisons with exact Avg and Total satang', () async {
      // Seed Sep, Oct, Nov 2026 and Nov 2025
      await insertTx(
        id: 'nov25-inc',
        type: 'income',
        satang: 5000000,
        date: DateTime(2025, 11, 20),
      );
      await insertTx(
        id: 'sep26-inc',
        type: 'income',
        satang: 6000000,
        date: DateTime(2026, 9, 20),
      );
      await insertTx(
        id: 'sep26-exp',
        type: 'expense',
        satang: 3000000,
        date: DateTime(2026, 9, 22),
      );
      await insertTx(
        id: 'oct26-inc',
        type: 'income',
        satang: 9000000,
        date: DateTime(2026, 10, 20),
      );
      await insertTx(
        id: 'oct26-exp',
        type: 'expense',
        satang: 3000000,
        date: DateTime(2026, 10, 22),
      );
      await insertTx(
        id: 'nov26-inc',
        type: 'income',
        satang: 9000000,
        date: DateTime(2026, 11, 20),
      );
      await insertTx(
        id: 'nov26-exp',
        type: 'expense',
        satang: 6000000,
        date: DateTime(2026, 11, 22),
      );

      final table3M = await SummaryReportEngine.loadComparisonTable(
        transactionsDao: db.transactionsDao,
        granularity: ReportGranularity.monthly,
        preset: ComparisonPreset.last3,
        anchorDate: DateTime(2026, 11, 1),
        isCashBasis: true,
        isThai: true,
      );

      expect(table3M.rows.length, equals(3));
      expect(table3M.rows[0].isCurrent, isTrue);
      expect(table3M.rows[0].incomeSatang, equals(9000000)); // Nov
      expect(table3M.rows[1].incomeSatang, equals(9000000)); // Oct
      expect(table3M.rows[2].incomeSatang, equals(6000000)); // Sep

      expect(table3M.totalIncomeSatang, equals(24000000));
      expect(table3M.totalExpenseSatang, equals(12000000));
      expect(table3M.totalSavingsSatang, equals(12000000));
      expect(table3M.avgIncomeSatang, equals(8000000));
      expect(table3M.avgExpenseSatang, equals(4000000));
      expect(table3M.avgSavingsSatang, equals(4000000));
      expect(table3M.avgSavingsRatePercent, closeTo(50.0, 0.01));

      // YoY preset checks same month across years
      final tableYoY = await SummaryReportEngine.loadComparisonTable(
        transactionsDao: db.transactionsDao,
        granularity: ReportGranularity.monthly,
        preset: ComparisonPreset.yoy,
        anchorDate: DateTime(2026, 11, 1),
        isCashBasis: true,
        isThai: true,
      );
      expect(tableYoY.rows.length, equals(4));
      expect(tableYoY.rows[0].incomeSatang, equals(9000000)); // Nov 2026
      expect(tableYoY.rows[1].incomeSatang, equals(5000000)); // Nov 2025

      // Custom range comparison
      final tableCustom = await SummaryReportEngine.loadComparisonTable(
        transactionsDao: db.transactionsDao,
        granularity: ReportGranularity.custom,
        preset: ComparisonPreset.customCompare,
        anchorDate: DateTime(2026, 11, 1),
        isCashBasis: true,
        isThai: false,
        customRange: DateTimeRange(
          start: DateTime(2026, 11, 1),
          end: DateTime(2026, 11, 30),
        ),
      );
      expect(tableCustom.rows.length, equals(3));
      expect(tableCustom.rows.every((r) => !r.isNavigable), isTrue);
    });
  });
}
