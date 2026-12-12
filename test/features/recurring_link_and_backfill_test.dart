import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' hide isNotNull;
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/features/recurring/domain/recurring_engine.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(inMemoryConnection());
  });

  tearDown(() async {
    await db.close();
  });

  Future<String> createRule({
    required String id,
    required DateTime next,
    String title = 'P4P ค่าตอบแทน',
    String? note,
    int dom = 20,
    String type = 'income',
  }) async {
    final accounts = await db.accountsDao.getActiveAccounts();
    final scb = accounts.firstWhere((a) => a.name == 'SCB');
    await db.recurringTransactionsDao.createRule(
      RecurringRulesCompanion.insert(
        id: id,
        title: title,
        transactionType: type,
        amountSatang: 1000000,
        currencyCode: 'THB',
        frequency: 'monthly',
        dayOfMonth: Value(dom),
        nextRunDate: next,
        autoPost: const Value(true),
        note: Value(note),
        sourceAccountId: scb.id,
        createdAt: next,
        updatedAt: next,
      ),
    );
    return id;
  }

  group('RecurringEngine.occurrenceKeyFor / isTooOldToBackfill', () {
    test('keys per frequency', () {
      final d = DateTime(2026, 11, 8);
      expect(RecurringEngine.occurrenceKeyFor('monthly', d), '2026-11');
      expect(RecurringEngine.occurrenceKeyFor('yearly', d), '2026');
      expect(RecurringEngine.occurrenceKeyFor('weekly', d), '2026-11-08');
      expect(RecurringEngine.occurrenceKeyFor('daily', d), '2026-11-08');
    });

    test('backfill window is 3 days', () {
      final now = DateTime(2026, 12, 10, 23, 0);
      expect(RecurringEngine.isTooOldToBackfill(DateTime(2026, 12, 7), now), isFalse);
      expect(RecurringEngine.isTooOldToBackfill(DateTime(2026, 12, 6), now), isTrue);
      expect(RecurringEngine.isTooOldToBackfill(DateTime(2026, 12, 10), now), isFalse);
    });
  });

  group('Recurring postings are linked to rule + occurrence', () {
    test('auto-posted row stores recurring_rule_id and occurrence_key', () async {
      final today = DateTime(2026, 11, 20);
      await createRule(id: 'r1', next: today);
      expect(await db.recurringTransactionsDao.processDueRules(nowOverride: today), 1);

      final txs = await db.transactionsDao.getAllTransactions();
      final tx = txs.firstWhere((t) => t.recurringRuleId == 'r1');
      expect(tx.occurrenceKey, '2026-11');
    });

    test('received in a later month with changed amount/note does NOT recreate the occurrence', () async {
      final due = DateTime(2026, 11, 20);
      await createRule(id: 'r2', next: due, note: '[accrued] [work_period:prev_month]');
      expect(await db.recurringTransactionsDao.processDueRules(nowOverride: due), 1);

      final tx = (await db.transactionsDao.getAllTransactions()).firstWhere((t) => t.recurringRuleId == 'r2');
      expect(tx.isCleared, isFalse);

      final accounts = await db.accountsDao.getActiveAccounts();
      final scb = accounts.firstWhere((a) => a.name == 'SCB');
      // Receive next month with a different actual amount
      await db.transactionsDao.markIncomeAsReceived(
        tx.id,
        accountId: scb.id,
        receivedDate: DateTime(2026, 12, 2),
        actualAmountSatang: 987654,
      );
      await (db.update(db.transactions)..where((t) => t.id.equals(tx.id))).write(
        const TransactionsCompanion(note: Value('renamed by user')),
      );

      // Simulate stale rule coming back from cloud
      await (db.update(db.recurringRules)..where((r) => r.id.equals('r2'))).write(
        RecurringRulesCompanion(
          nextRunDate: Value(due),
          lastPostedDate: const Value(null),
          updatedAt: Value(due),
        ),
      );

      final posted = await db.recurringTransactionsDao.processDueRules(nowOverride: DateTime(2026, 12, 3));
      expect(posted, 0);

      final pending = (await db.transactionsDao.getAllTransactions())
          .where((t) => t.recurringRuleId == 'r2' && !t.isCleared)
          .toList();
      expect(pending, isEmpty);
      final all = (await db.transactionsDao.getAllTransactions()).where((t) => t.recurringRuleId == 'r2');
      expect(all.length, 1);
    });

    test('a soft-deleted occurrence is not recreated', () async {
      final due = DateTime(2026, 11, 20);
      await createRule(id: 'r3', next: due);
      await db.recurringTransactionsDao.processDueRules(nowOverride: due);
      final tx = (await db.transactionsDao.getAllTransactions()).firstWhere((t) => t.recurringRuleId == 'r3');
      await (db.update(db.transactions)..where((t) => t.id.equals(tx.id))).write(
        TransactionsCompanion(deletedAt: Value(due)),
      );
      await (db.update(db.recurringRules)..where((r) => r.id.equals('r3'))).write(
        RecurringRulesCompanion(nextRunDate: Value(due), updatedAt: Value(due)),
      );
      expect(await db.recurringTransactionsDao.processDueRules(nowOverride: due), 0);
    });
  });

  group('Backfill window', () {
    test('stale nextRunDate months ago does not create old occurrences, only those within 3 days', () async {
      await createRule(id: 'r4', next: DateTime(2026, 8, 8), title: 'AIS', dom: 8, type: 'expense');
      final now = DateTime(2026, 12, 10);
      final posted = await db.recurringTransactionsDao.processDueRules(nowOverride: now);
      expect(posted, 1); // only Dec 8 (2 days old)

      final txs = (await db.transactionsDao.getAllTransactions()).where((t) => t.recurringRuleId == 'r4').toList();
      expect(txs.single.occurrenceKey, '2026-12');

      final rule = await db.recurringTransactionsDao.getRuleById('r4');
      expect(rule!.nextRunDate.isAfter(now), isTrue);
    });

    test('occurrence missed by more than 3 days is skipped and schedule moves forward', () async {
      await createRule(id: 'r5', next: DateTime(2026, 12, 1), title: 'Netflix', dom: 1, type: 'expense');
      final now = DateTime(2026, 12, 10);
      expect(await db.recurringTransactionsDao.processDueRules(nowOverride: now), 0);
      final rule = await db.recurringTransactionsDao.getRuleById('r5');
      expect(rule!.nextRunDate, DateTime(2027, 1, 1));
      expect((await db.transactionsDao.getAllTransactions()).where((t) => t.recurringRuleId == 'r5'), isEmpty);
    });
  });

  group('backfillRecurringLinks', () {
    test('links an unambiguous legacy row without touching updated_at', () async {
      await createRule(id: 'r6', next: DateTime(2027, 1, 20), title: 'Peony rent', dom: 20, type: 'expense');
      final accounts = await db.accountsDao.getActiveAccounts();
      final scb = accounts.firstWhere((a) => a.name == 'SCB');
      final created = DateTime(2026, 11, 20);
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: 'legacy-1',
              transactionType: 'expense',
              amountOriginalSatang: 1000000,
              currencyCode: 'THB',
              amountThbSatang: 1000000,
              sourceAccountId: Value(scb.id),
              transactionDate: DateTime(2026, 11, 20),
              note: const Value('Peony rent'),
              tag: const Value('recurring_auto'),
              createdAt: created,
              updatedAt: created,
            ),
          );

      final linked = await db.recurringTransactionsDao.backfillRecurringLinks();
      expect(linked, 1);
      final tx = await db.transactionsDao.getTransactionById('legacy-1');
      expect(tx!.recurringRuleId, 'r6');
      expect(tx.occurrenceKey, '2026-11');
      expect(tx.updatedAt, created);
    });
  });

  group('Accrued income workPeriod & cross-account deduplication', () {
    test(
      'does NOT duplicate when matching workPeriod (2026-11) is already received manually in another account',
      () async {
        final due = DateTime(2026, 12, 10);
        await createRule(
          id: 'r-acc-1',
          next: due,
          title: 'เงินหมื่นไม่ทำเวช',
          note: '[accrued] [work_period:prev_month]',
          dom: 10,
        );

        final accounts = await db.accountsDao.getActiveAccounts();
        final otherAcc = accounts.firstWhere((a) => a.name != 'SCB');

        // User recorded receipt on 11/12/2026 into a different bank account without rule link
        await db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                id: 'manual-nov-1',
                transactionType: 'income',
                amountOriginalSatang: 1000000,
                currencyCode: 'THB',
                amountThbSatang: 1000000,
                sourceAccountId: Value(otherAcc.id),
                transactionDate: DateTime(2026, 12, 11),
                workPeriod: const Value('2026-11'),
                isCleared: const Value(true),
                note: const Value('เงินหมื่นไม่ทำเวช'),
                tag: const Value('รายได้รอบ พ.ย. 2026'),
                createdAt: DateTime(2026, 12, 11),
                updatedAt: DateTime(2026, 12, 11),
              ),
            );

        final posted = await db.recurringTransactionsDao.processDueRules(
          nowOverride: DateTime(2026, 12, 12),
        );
        expect(posted, 0);

        final allMatching = (await db.transactionsDao.getAllTransactions())
            .where((t) => (t.note ?? '').contains('เงินหมื่นไม่ทำเวช'))
            .toList();
        expect(allMatching.length, 1);
      },
    );

    test(
      'still posts Nov 2026 accrued occurrence when Dec receipt belongs to an older workPeriod (2026-10)',
      () async {
        final due = DateTime(2026, 12, 10);
        await createRule(
          id: 'r-acc-2',
          next: due,
          title: 'เงินส่งเสริมพิเศษ',
          note: '[accrued] [work_period:prev_month]',
          dom: 10,
        );

        final accounts = await db.accountsDao.getActiveAccounts();
        final scb = accounts.firstWhere((a) => a.name == 'SCB');

        // User received Oct 2026 back-pay on 11/12/2026
        await db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                id: 'oct-backpay-1',
                transactionType: 'income',
                amountOriginalSatang: 1000000,
                currencyCode: 'THB',
                amountThbSatang: 1000000,
                sourceAccountId: Value(scb.id),
                transactionDate: DateTime(2026, 12, 11),
                workPeriod: const Value('2026-10'),
                isCleared: const Value(true),
                note: const Value('เงินส่งเสริมพิเศษ'),
                tag: const Value('รายได้รอบ ต.ค. 2026'),
                createdAt: DateTime(2026, 12, 11),
                updatedAt: DateTime(2026, 12, 11),
              ),
            );

        final posted = await db.recurringTransactionsDao.processDueRules(
          nowOverride: DateTime(2026, 12, 12),
        );
        expect(posted, 1);

        final novAccrued = (await db.transactionsDao.getAllTransactions())
            .where((t) => t.recurringRuleId == 'r-acc-2')
            .toList();
        expect(novAccrued.length, 1);
        expect(novAccrued.single.workPeriod, '2026-11');
      },
    );
  });
}
