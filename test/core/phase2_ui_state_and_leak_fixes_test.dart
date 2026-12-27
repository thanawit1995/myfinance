import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/security/app_lock_resume_policy.dart';
import 'package:myfinance/core/services/backup_restore_service.dart';
import 'package:myfinance/core/services/export_pdf_service.dart';
import 'package:myfinance/core/services/financial_reports_service.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/recent_activity_card.dart';
import 'package:myfinance/features/income_tracker/presentation/accrued_income_screen.dart';
import 'package:myfinance/features/tax/domain/tax_calculator_engine.dart';
import 'package:myfinance/l10n/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  group('Phase 2 UI, State & Resource-Leak Fixes', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(inMemoryConnection());
    });

    tearDown(() async {
      await db.close();
    });

    test('1. BackupRestoreService attaches listener only when enableAutoBackup is true and cleans up on dispose', () {
      final transient = BackupRestoreService(db: db);
      expect(transient.hasAutoBackupListener, isFalse);
      expect(db.transactionsDao.onLedgerModified, isNull);

      final managed = BackupRestoreService(db: db, enableAutoBackup: true);
      expect(managed.hasAutoBackupListener, isTrue);
      expect(db.transactionsDao.onLedgerModified, isNotNull);

      managed.dispose();
      expect(managed.hasAutoBackupListener, isFalse);
      expect(db.transactionsDao.onLedgerModified, isNull);
    });

    test('2. AppLockResumePolicy clears pausedAt after resume check without locking', () {
      var fakeNow = DateTime(2026, 12, 27, 10, 0, 0);
      final policy = AppLockResumePolicy(now: () => fakeNow);

      // Pause for 1 minute (< 15 min timeout) and return
      policy.onPaused();
      fakeNow = fakeNow.add(const Duration(minutes: 1));
      expect(policy.shouldCheckLockOnResume(), isTrue);
      final locked1 = policy.shouldLockForElapsedTimeout(15);
      expect(locked1, isFalse);
      policy.onResumeChecked(locked: locked1);
      expect(policy.pausedAt, isNull);

      // Wait 20 minutes inside app, then leave for 1 second -> must NOT lock prematurely
      fakeNow = fakeNow.add(const Duration(minutes: 20));
      policy.onPaused();
      fakeNow = fakeNow.add(const Duration(seconds: 1));
      expect(policy.shouldLockForElapsedTimeout(15), isFalse);
    });

    test('3. RecurringTransactionsDao.postSingleOccurrence clears manual non-accrued income immediately', () async {
      final now = DateTime(2026, 12, 27);
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-rec',
          name: 'Main Bank',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Non-accrued manual income rule (autoPost = false)
      await db.recurringTransactionsDao.createRule(
        RecurringRulesCompanion.insert(
          id: 'rule-manual-inc',
          title: 'Monthly Allowance',
          transactionType: 'income',
          sourceAccountId: 'acc-rec',
          amountSatang: 500000,
          currencyCode: 'THB',
          frequency: 'monthly',
          nextRunDate: now,
          autoPost: const Value(false),
          createdAt: now,
          updatedAt: now,
        ),
      );

      await db.recurringTransactionsDao.postSingleOccurrence('rule-manual-inc', now);
      expect(await db.accountsDao.getAccountBalanceSatang('acc-rec'), 500000);

      // Accrued manual income rule ([accrued]) must remain uncleared
      await db.recurringTransactionsDao.createRule(
        RecurringRulesCompanion.insert(
          id: 'rule-accrued-inc',
          title: 'Doctor Shift',
          transactionType: 'income',
          sourceAccountId: 'acc-rec',
          amountSatang: 300000,
          currencyCode: 'THB',
          frequency: 'monthly',
          nextRunDate: now,
          autoPost: const Value(false),
          note: const Value('[accrued]'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      await db.recurringTransactionsDao.postSingleOccurrence('rule-accrued-inc', now);
      // Balance must still be 500,000 satang (accrued shift is pending)
      expect(await db.accountsDao.getAccountBalanceSatang('acc-rec'), 500000);
      final accrued = await db.transactionsDao.getAccruedIncomes();
      expect(accrued.length, 1);
      expect(accrued.first.isCleared, isFalse);
    });

    testWidgets('4. AccruedIncomeScreen search keeps focus and does not flash loading spinner while typing', (tester) async {
      final now = DateTime.now();
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-a',
          name: 'SCB',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-a1',
          transactionType: 'income',
          sourceAccountId: const Value('acc-a'),
          amountOriginalSatang: 200000,
          currencyCode: 'THB',
          amountThbSatang: 200000,
          transactionDate: now,
          workPeriod: Value('${now.year}-${now.month.toString().padLeft(2, '0')}'),
          isCleared: const Value(false),
          note: const Value('ค่าเวร OPD'),
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-a2',
          transactionType: 'income',
          sourceAccountId: const Value('acc-a'),
          amountOriginalSatang: 150000,
          currencyCode: 'THB',
          amountThbSatang: 150000,
          transactionDate: now,
          workPeriod: Value('${now.year}-${now.month.toString().padLeft(2, '0')}'),
          isCleared: const Value(false),
          note: const Value('เงินเดือน P4P'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            locale: Locale('th'),
            localizationsDelegates: [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: [Locale('th'), Locale('en')],
            home: AccruedIncomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ค่าเวร OPD'), findsOneWidget);
      expect(find.text('เงินเดือน P4P'), findsOneWidget);

      final searchField = find.byType(TextField);
      await tester.tap(searchField);
      await tester.enterText(searchField, 'OPD');
      await tester.pump();

      // Must NOT flash a CircularProgressIndicator or lose focus while filtering
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.focusNode.hasFocus, isTrue);

      expect(find.text('ค่าเวร OPD'), findsOneWidget);
      expect(find.text('เงินเดือน P4P'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    });

    testWidgets('5. RecentActivityCard calls onTransactionChanged instead of onAddTransaction after edit', (tester) async {
      final now = DateTime.now();
      await db.accountsDao.createAccount(
        AccountsCompanion.insert(
          id: 'acc-r',
          name: 'KBank',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-edit-1',
          transactionType: 'expense',
          sourceAccountId: const Value('acc-r'),
          amountOriginalSatang: 10000,
          currencyCode: 'THB',
          amountThbSatang: 10000,
          transactionDate: now,
          note: const Value('กาแฟเช้า'),
          createdAt: now,
          updatedAt: now,
        ),
      );
      final tx = (await db.transactionsDao.getTransactionById('tx-edit-1'))!;

      int addCalls = 0;
      int changedCalls = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            locale: const Locale('th'),
            theme: LumiTheme.lightTheme,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('th'), Locale('en')],
            home: Scaffold(
              body: RecentActivityCard(
                transactions: [tx],
                onViewAll: () {},
                onAddTransaction: () => addCalls++,
                onTransactionChanged: () => changedCalls++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('กาแฟเช้า'));
      await tester.pumpAndSettle();

      // Save inside EditTransactionDialog
      await tester.tap(find.text('บันทึกการแก้ไข'));
      await tester.pumpAndSettle();

      expect(addCalls, 0);
      expect(changedCalls, 1);
    });

    test('6. ExportPdfService generates valid Thai PDF bytes offline using bundled TTF fonts', () async {
      const dummyCalc = TaxCalculationResult(
        taxYear: 2026,
        grossIncomeSatang: 60000000,
        expenseDeductionSatang: 10000000,
        incomeAfterExpenseSatang: 50000000,
        totalDeductionsSatang: 6000000,
        netTaxableIncomeSatang: 44000000,
        computedTaxSatang: 2150000,
        totalWithholdingTaxSatang: 1000000,
        totalDividendTaxCreditSatang: 0,
        netTaxDueSatang: 1150000,
        isRefund: false,
        bracketRows: [],
        calculationSteps: [],
      );
      const report = TaxPreparationReport(
        taxYear: 2026,
        daysInThailand: 365,
        grossByCategorySatang: {'40_1': 60000000},
        totalGrossIncomeSatang: 60000000,
        totalExpenseDeductionsSatang: 10000000,
        totalAllowancesSatang: 6000000,
        netTaxableIncomeSatang: 44000000,
        computedTaxSatang: 2150000,
        totalWithholdingTaxSatang: 1000000,
        totalDividendTaxCreditSatang: 0,
        netTaxDueSatang: 1150000,
        isRefund: false,
        bracketRows: [],
        calculationSteps: [],
        remittances: [],
        dividendOptimization: DividendOptimizationResult(
          withDividends: dummyCalc,
          finalTaxDividends: dummyCalc,
          isFinalTaxBetter: false,
          taxDifferenceSatang: 0,
        ),
        incomeTransactions: [],
        deductions: [],
        totalRemittanceSatang: 0,
        totalRemittanceTaxableSatang: 0,
        totalRemittancePrincipalSatang: 0,
      );

      final bytes = await ExportPdfService.generateTaxReportPdfBytes(report);
      expect(bytes, isNotEmpty);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });
  });
}
