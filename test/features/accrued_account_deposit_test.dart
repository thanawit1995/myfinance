import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' hide isNotNull;
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(inMemoryConnection());
  });

  tearDown(() async {
    await db.close();
  });

  group('TransactionsDao - Accrued Income Account Deposit Timing Tests', () {
    test('Uncleared income does not enter account balance or account transactions until received', () async {
      final now = DateTime.now();

      // 1. Create a Bank Account (Initial balance: 0 THB)
      const accId = 'acc-kbank-test';
      await db.into(db.accounts).insert(
        AccountsCompanion.insert(
          id: accId,
          name: 'KBank',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final initialBalance = await db.accountsDao.getAccountBalanceSatang(accId);
      expect(initialBalance, equals(0));

      // 2. Create Uncleared Income: 10,000 THB (sourceAccountId: null or accId, isCleared: false)
      const txId = 'tx-salary-accrued';
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: txId,
          transactionType: 'income',
          amountOriginalSatang: 1000000, // 10,000 THB
          currencyCode: 'THB',
          amountThbSatang: 1000000,
          feeThbSatang: const Value(0),
          note: const Value('เงินหมื่นไม่ทำเวช ก.ย. 69'),
          transactionDate: DateTime(2026, 10, 10),
          workPeriod: const Value('2026-09'),
          isCleared: const Value(false),
          sourceAccountId: const Value(null),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Account balance must strictly remain 0
      final balanceBeforeReceive = await db.accountsDao.getAccountBalanceSatang(accId);
      expect(balanceBeforeReceive, equals(0));

      // Account transaction query must NOT return uncleared income
      final accTxsBefore = await db.transactionsDao.searchTransactions(accountId: accId);
      expect(accTxsBefore.any((t) => t.id == txId), isFalse);

      // 3. User clicks "รับเงิน" (Mark as Received) into KBank on 2026-10-25
      final receivedDate = DateTime(2026, 10, 25);
      final success = await db.transactionsDao.markIncomeAsReceived(
        txId,
        accountId: accId,
        receivedDate: receivedDate,
        actualAmountSatang: 1000000,
      );
      expect(success, isTrue);

      // 4. NOW the money must enter the account balance!
      final balanceAfterReceive = await db.accountsDao.getAccountBalanceSatang(accId);
      expect(balanceAfterReceive, equals(1000000)); // Exactly 10,000 THB in satang

      // The transaction must now appear in the account's ledger
      final accTxsAfter = await db.transactionsDao.searchTransactions(accountId: accId);
      expect(accTxsAfter.any((t) => t.id == txId), isTrue);

      final updatedTx = await db.transactionsDao.getTransactionById(txId);
      expect(updatedTx!.isCleared, isTrue);
      expect(updatedTx.sourceAccountId, equals(accId));
      expect(updatedTx.transactionDate.year, equals(2026));
      expect(updatedTx.transactionDate.month, equals(10));
      expect(updatedTx.transactionDate.day, equals(25));
    });

    test('markIncomeAsReceived saves withholdingTaxSatang, credits net balance, and audits it', () async {
      final now = DateTime.now();
      const accId = 'acc-scb-wht';
      await db.into(db.accounts).insert(
        AccountsCompanion.insert(
          id: accId,
          name: 'SCB',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );

      const txId = 'tx-p4p-wht';
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: txId,
          transactionType: 'income',
          amountOriginalSatang: 1000000, // 10,000 THB
          currencyCode: 'THB',
          amountThbSatang: 1000000,
          feeThbSatang: const Value(0),
          note: const Value('ค่าตอบแทน P4P ตกเบิก'),
          transactionDate: DateTime(2026, 11, 1),
          workPeriod: const Value('2026-10'),
          isCleared: const Value(false),
          sourceAccountId: const Value(null),
          createdAt: now,
          updatedAt: now,
        ),
      );

      final ok = await db.transactionsDao.markIncomeAsReceived(
        txId,
        accountId: accId,
        receivedDate: DateTime(2026, 12, 5),
        actualAmountSatang: 1000000,
        withholdingTaxSatang: 50000, // 5% = 500.00 THB
      );
      expect(ok, isTrue);

      final updated = await db.transactionsDao.getTransactionById(txId);
      expect(updated!.isCleared, isTrue);
      expect(updated.withholdingTaxSatang, equals(50000));

      // Account balance must be gross - WHT = 9,500.00 THB
      final balance = await db.accountsDao.getAccountBalanceSatang(accId);
      expect(balance, equals(950000));

      final audits = await (db.select(db.auditLogs)
            ..where((a) => a.entityId.equals(txId) & a.action.equals('UPDATE')))
          .get();
      expect(audits, isNotEmpty);
      expect(audits.last.afterDataJson, contains('"withholding_tax_satang":50000'));
    });

    test('markIncomeAsReceived preserves existing withholdingTaxSatang when omitted', () async {
      final now = DateTime.now();
      const accId = 'acc-bbl-wht';
      await db.into(db.accounts).insert(
        AccountsCompanion.insert(
          id: accId,
          name: 'BBL',
          accountType: 'bank',
          currencyCode: 'THB',
          isDomestic: true,
          createdAt: now,
          updatedAt: now,
        ),
      );

      const txId = 'tx-existing-wht';
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: txId,
          transactionType: 'income',
          amountOriginalSatang: 2000000, // 20,000 THB
          currencyCode: 'THB',
          amountThbSatang: 2000000,
          withholdingTaxSatang: const Value(140000), // 7% = 1,400 THB
          transactionDate: DateTime(2026, 11, 10),
          workPeriod: const Value('2026-11'),
          isCleared: const Value(false),
          sourceAccountId: const Value(null),
          createdAt: now,
          updatedAt: now,
        ),
      );

      await db.transactionsDao.markIncomeAsReceived(
        txId,
        accountId: accId,
        receivedDate: DateTime(2026, 12, 1),
        actualAmountSatang: 2000000,
      );

      final updated = await db.transactionsDao.getTransactionById(txId);
      expect(updated!.withholdingTaxSatang, equals(140000));
      expect(await db.accountsDao.getAccountBalanceSatang(accId), equals(1860000));
    });
  });
}
