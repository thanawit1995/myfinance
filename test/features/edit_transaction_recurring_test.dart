import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/database/seed_data.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/recurring/domain/recurring_engine.dart';
import 'package:myfinance/features/transactions/presentation/edit_transaction_dialog.dart';
import 'package:myfinance/l10n/app_localizations.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  group('RecurringEngine.computeFirstNextRunDateForExistingTransaction', () {
    test('monthly clamps month-end dates and moves past referenceNow', () {
      final next = RecurringEngine.computeFirstNextRunDateForExistingTransaction(
        frequency: 'monthly',
        intervalUnits: 1,
        transactionDate: DateTime(2026, 1, 31, 9, 0),
        referenceNow: DateTime(2026, 1, 31, 18, 0),
        dayOfMonth: 31,
      );
      expect(next.year, 2026);
      expect(next.month, 2);
      expect(next.day, 28);
    });

    test('past transaction advances strictly after referenceNow', () {
      final next = RecurringEngine.computeFirstNextRunDateForExistingTransaction(
        frequency: 'monthly',
        intervalUnits: 1,
        transactionDate: DateTime(2025, 3, 15, 10, 0),
        referenceNow: DateTime(2026, 12, 30, 10, 0),
        dayOfMonth: 15,
      );
      expect(next.year, 2027);
      expect(next.month, 1);
      expect(next.day, 15);
    });

    test('weekly with explicit dayOfWeek picks next matching weekday after referenceNow', () {
      // 2026-12-30 is Wednesday (weekday == 3). Selecting Monday (1) -> 2027-01-04
      final next = RecurringEngine.computeFirstNextRunDateForExistingTransaction(
        frequency: 'weekly',
        intervalUnits: 1,
        transactionDate: DateTime(2026, 12, 30, 8, 30),
        referenceNow: DateTime(2026, 12, 30, 12, 0),
        dayOfWeek: 1,
      );
      expect(next.weekday, DateTime.monday);
      expect(next.year, 2027);
      expect(next.month, 1);
      expect(next.day, 4);
    });

    test('daily and yearly advance strictly after both txDate and referenceNow', () {
      final nextDaily = RecurringEngine.computeFirstNextRunDateForExistingTransaction(
        frequency: 'daily',
        intervalUnits: 1,
        transactionDate: DateTime(2026, 12, 28, 8, 0),
        referenceNow: DateTime(2026, 12, 30, 9, 0),
      );
      expect(DateTime(nextDaily.year, nextDaily.month, nextDaily.day), equals(DateTime(2026, 12, 31)));

      final nextYearly = RecurringEngine.computeFirstNextRunDateForExistingTransaction(
        frequency: 'yearly',
        intervalUnits: 1,
        transactionDate: DateTime(2024, 2, 29, 8, 0),
        referenceNow: DateTime(2026, 12, 30, 9, 0),
        dayOfMonth: 29,
      );
      expect(nextYearly.year, 2027);
      expect(nextYearly.month, 2);
      expect(nextYearly.day, 28);
    });
  });

  group('EditTransactionDialog Recurring UI', () {
    Widget wrap(AppDatabase db, Transaction tx) {
      return ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          locale: const Locale('th'),
          theme: VaultTheme.lightTheme,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('th'), Locale('en')],
          home: Scaffold(
            body: EditTransactionDialog(transaction: tx),
          ),
        ),
      );
    }

    testWidgets('enabling recurring creates a rule and links transaction', (tester) async {
      final db = AppDatabase.forTesting(inMemoryConnection());
      await SeedData.insertSeedData(db);
      final now = DateTime.now();

      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-rec-edit-1',
          transactionType: 'expense',
          sourceAccountId: const Value('00000000-0000-4000-8000-000000000001'),
          categoryId: const Value('cat-exp-0000-4000-8000-000000000004'),
          amountOriginalSatang: 69900,
          currencyCode: 'THB',
          amountThbSatang: 69900,
          note: const Value('ค่าอินเทอร์เน็ตบ้าน'),
          transactionDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final tx = (await db.transactionsDao.getTransactionById('tx-rec-edit-1'))!;

      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(db, tx));
      await tester.pumpAndSettle();

      final checkbox = find.byKey(const Key('edit_tx_recurring_checkbox'));
      expect(checkbox, findsOneWidget);
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();

      final saveBtn = find.text('บันทึกการแก้ไข');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final rules = await db.recurringTransactionsDao.getAllRules();
      expect(rules.length, equals(1));
      expect(rules.single.title, equals('ค่าอินเทอร์เน็ตบ้าน'));
      expect(rules.single.amountSatang, equals(69900));
      expect(rules.single.frequency, equals('monthly'));

      final updatedTx = (await db.transactionsDao.getTransactionById('tx-rec-edit-1'))!;
      expect(updatedTx.recurringRuleId, equals(rules.single.id));
      expect(updatedTx.occurrenceKey, equals(RecurringEngine.occurrenceKeyFor('monthly', now)));

      await db.close();
    });

    testWidgets('already-linked transaction shows linked rule card instead of create checkbox', (tester) async {
      final db = AppDatabase.forTesting(inMemoryConnection());
      await SeedData.insertSeedData(db);
      final now = DateTime.now();

      await db.recurringTransactionsDao.createRule(
        RecurringRulesCompanion.insert(
          id: 'rule-existing-1',
          title: 'Netflix รายเดือน',
          transactionType: 'expense',
          sourceAccountId: '00000000-0000-4000-8000-000000000001',
          categoryId: const Value('cat-exp-0000-4000-8000-000000000007'),
          amountSatang: 41900,
          currencyCode: 'THB',
          frequency: 'monthly',
          dayOfMonth: Value(now.day),
          nextRunDate: now.add(const Duration(days: 30)),
          createdAt: now,
          updatedAt: now,
        ),
      );

      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-linked-1',
          transactionType: 'expense',
          sourceAccountId: const Value('00000000-0000-4000-8000-000000000001'),
          categoryId: const Value('cat-exp-0000-4000-8000-000000000007'),
          amountOriginalSatang: 41900,
          currencyCode: 'THB',
          amountThbSatang: 41900,
          note: const Value('Netflix รายเดือน'),
          recurringRuleId: const Value('rule-existing-1'),
          occurrenceKey: Value(RecurringEngine.occurrenceKeyFor('monthly', now)),
          transactionDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final tx = (await db.transactionsDao.getTransactionById('tx-linked-1'))!;

      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(db, tx));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('edit_tx_recurring_linked_card')), findsOneWidget);
      expect(find.byKey(const Key('edit_tx_recurring_checkbox')), findsNothing);
      expect(find.text('แก้ไขกฎ'), findsOneWidget);

      await db.close();
    });
  });
}
