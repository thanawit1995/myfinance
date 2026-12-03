import 'dart:convert';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/services/export_pdf_service.dart';
import 'package:myfinance/core/services/financial_reports_service.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  late AppDatabase db;
  late FinancialReportsService reportsService;
  late String accountId;

  setUp(() async {
    db = AppDatabase.forTesting(inMemoryConnection());
    final accs = await db.accountsDao.getActiveAccounts();
    accountId = accs.first.id;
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

  test('generateAnnualDetailedReport groups 12 months by category (Income, Expense, Investment, Savings) and exports landscape PDF', () async {
    // 1. Income: Salary in Jan & Feb (50,000 THB each) + Dividend in Mar (2,000 THB)
    for (final m in [1, 2]) {
      final dt = DateTime(2026, m, 25);
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-sal-$m',
          transactionType: 'income',
          sourceAccountId: Value(accountId),
          categoryId: const Value('cat-inc-0000-4000-8000-000000000001'),
          amountOriginalSatang: 5000000,
          currencyCode: 'THB',
          amountThbSatang: 5000000,
          transactionDate: dt,
          createdAt: dt,
          updatedAt: dt,
        ),
      );
    }
    await db.transactionsDao.insertTransaction(
      TransactionsCompanion.insert(
        id: 'tx-div-mar',
        transactionType: 'income',
        sourceAccountId: Value(accountId),
        categoryId: const Value('cat-inc-0000-4000-8000-000000000003'),
        tag: const Value('dividend:nvda'),
        amountOriginalSatang: 200000,
        currencyCode: 'THB',
        amountThbSatang: 200000,
        transactionDate: DateTime(2026, 3, 15),
        createdAt: DateTime(2026, 3, 15),
        updatedAt: DateTime(2026, 3, 15),
      ),
    );

    // 2. Expense: Food in Jan (10,000 THB) + Housing in Feb (12,000 THB)
    await db.transactionsDao.insertTransaction(
      TransactionsCompanion.insert(
        id: 'tx-food-jan',
        transactionType: 'expense',
        sourceAccountId: Value(accountId),
        categoryId: const Value('cat-exp-0000-4000-8000-000000000001'),
        amountOriginalSatang: 1000000,
        currencyCode: 'THB',
        amountThbSatang: 1000000,
        transactionDate: DateTime(2026, 1, 10),
        createdAt: DateTime(2026, 1, 10),
        updatedAt: DateTime(2026, 1, 10),
      ),
    );
    await db.transactionsDao.insertTransaction(
      TransactionsCompanion.insert(
        id: 'tx-house-feb',
        transactionType: 'expense',
        sourceAccountId: Value(accountId),
        categoryId: const Value('cat-exp-0000-4000-8000-000000000002'),
        amountOriginalSatang: 1200000,
        currencyCode: 'THB',
        amountThbSatang: 1200000,
        transactionDate: DateTime(2026, 2, 5),
        createdAt: DateTime(2026, 2, 5),
        updatedAt: DateTime(2026, 2, 5),
      ),
    );

    // 3. Investment: Buy NVDA in Jan (20,000 THB) + Sell in Mar (5,000 THB)
    final buyDate = DateTime(2026, 1, 20);
    await db.investmentsDao.createAsset(
      AssetsCompanion.insert(
        id: 'asset-nvda-annual',
        symbol: 'NVDA',
        name: 'NVIDIA',
        assetType: 'foreign_stock',
        currencyCode: 'USD',
        defaultAccountId: accountId,
        createdAt: buyDate,
        updatedAt: buyDate,
      ),
    );
    await db.investmentsDao.recordBuyTrade(
      assetId: 'asset-nvda-annual',
      accountId: accountId,
      tradeDate: buyDate,
      quantity: Decimal.parse('1'),
      priceOriginalSatang: 50000,
      pricePerUnitOriginal: Decimal.parse('500'),
      currencyCode: 'USD',
      fxRate: Decimal.parse('40'),
      feeThbSatang: 0,
    );
    await db.transactionsDao.insertTransaction(
      TransactionsCompanion.insert(
        id: 'tx-inv-sell-mar',
        transactionType: 'income',
        sourceAccountId: Value(accountId),
        categoryId: const Value('cat-inc-0000-4000-8000-000000000099'),
        tag: const Value('investment_sell:asset-nvda-annual'),
        amountOriginalSatang: 500000,
        currencyCode: 'THB',
        amountThbSatang: 500000,
        transactionDate: DateTime(2026, 3, 20),
        createdAt: DateTime(2026, 3, 20),
        updatedAt: DateTime(2026, 3, 20),
      ),
    );

    // 4. Savings: GPF in Jan (3,000 THB) + Insurance in Feb (6,000 THB)
    await db.transactionsDao.insertTransaction(
      TransactionsCompanion.insert(
        id: 'tx-gpf-jan',
        transactionType: 'expense',
        sourceAccountId: Value(accountId),
        categoryId: const Value('cat-exp-0000-4000-8000-000000000014'),
        amountOriginalSatang: 300000,
        currencyCode: 'THB',
        amountThbSatang: 300000,
        transactionDate: DateTime(2026, 1, 28),
        createdAt: DateTime(2026, 1, 28),
        updatedAt: DateTime(2026, 1, 28),
      ),
    );
    await db.transactionsDao.insertTransaction(
      TransactionsCompanion.insert(
        id: 'tx-ins-feb',
        transactionType: 'expense',
        sourceAccountId: Value(accountId),
        categoryId: const Value('cat-exp-0000-4000-8000-000000000015'),
        amountOriginalSatang: 600000,
        currencyCode: 'THB',
        amountThbSatang: 600000,
        transactionDate: DateTime(2026, 2, 28),
        createdAt: DateTime(2026, 2, 28),
        updatedAt: DateTime(2026, 2, 28),
      ),
    );

    final report = await reportsService.generateAnnualDetailedReport(2026);

    // Living income = 50k + 50k + 2k = 102k (must NOT include 5k asset sale!)
    expect(report.totalIncomeSatang, equals(10200000));
    expect(report.monthlyTotalIncomeSatang[0], equals(5000000));
    expect(report.monthlyTotalIncomeSatang[1], equals(5000000));
    expect(report.monthlyTotalIncomeSatang[2], equals(200000));
    expect(report.incomeRows.length, equals(2));

    // Living expense = 10k + 12k = 22k (must NOT include investment or GPF/insurance savings!)
    expect(report.totalExpenseSatang, equals(2200000));
    expect(report.monthlyTotalExpenseSatang[0], equals(1000000));
    expect(report.monthlyTotalExpenseSatang[1], equals(1200000));
    expect(report.expenseRows.length, equals(2));

    // Net Investment = 20k buy - 5k sell = 15k
    expect(report.totalInvestmentSatang, equals(1500000));
    expect(report.monthlyTotalInvestmentSatang[0], equals(2000000));
    expect(report.monthlyTotalInvestmentSatang[2], equals(-500000));
    expect(report.investmentRows.length, equals(2));

    // Savings = 3k GPF + 6k Insurance = 9k
    expect(report.totalSavingsSatang, equals(900000));
    expect(report.monthlyTotalSavingsSatang[0], equals(300000));
    expect(report.monthlyTotalSavingsSatang[1], equals(600000));
    expect(report.savingsRows.length, equals(2));

    // Net cash flow = 102k - 22k - 15k - 9k = 56k
    expect(report.totalNetCashFlowSatang, equals(5600000));

    // Generate landscape PDF bytes (use built-in Helvetica themeOverride to run offline in unit tests)
    final pdfBytes = await ExportPdfService.generateAnnualSummaryLandscapePdfBytes(
      report,
      themeOverride: pw.ThemeData.base(),
    );
    expect(pdfBytes.length, greaterThan(500));
    expect(ascii.decode(pdfBytes.sublist(0, 5)), equals('%PDF-'));
  });
}
