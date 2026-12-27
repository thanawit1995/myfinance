import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/accounts_table.dart';
import '../tables/transactions_table.dart';

part 'accounts_dao.g.dart';

@DriftAccessor(tables: [Accounts, Transactions])
class AccountsDao extends DatabaseAccessor<AppDatabase> with _$AccountsDaoMixin {
  AccountsDao(super.db);

  Stream<List<Account>> watchActiveAccounts() {
    return (select(accounts)
          ..where((a) => a.isActive.equals(true) & a.deletedAt.isNull())
          ..orderBy([
            (a) => OrderingTerm(expression: a.isDefault, mode: OrderingMode.desc),
            (a) => OrderingTerm(expression: a.createdAt),
          ]))
        .watch();
  }

  Future<List<Account>> getActiveAccounts() {
    return (select(accounts)
          ..where((a) => a.isActive.equals(true) & a.deletedAt.isNull())
          ..orderBy([
            (a) => OrderingTerm(expression: a.isDefault, mode: OrderingMode.desc),
            (a) => OrderingTerm(expression: a.createdAt),
          ]))
        .get();
  }

  Future<List<Account>> getAllAccounts() {
    return (select(accounts)
          ..where((a) => a.deletedAt.isNull())
          ..orderBy([
            (a) => OrderingTerm(expression: a.isDefault, mode: OrderingMode.desc),
            (a) => OrderingTerm(expression: a.createdAt),
          ]))
        .get();
  }

  Future<void> setDefaultAccount(String accountId) async {
    final now = DateTime.now();
    await transaction(() async {
      // 1. Reset all accounts isDefault to false
      await update(accounts).write(
        AccountsCompanion(
          isDefault: const Value(false),
          updatedAt: Value(now),
        ),
      );
      // 2. Set the target account isDefault to true
      await (update(accounts)..where((a) => a.id.equals(accountId))).write(
        AccountsCompanion(
          isDefault: const Value(true),
          updatedAt: Value(now),
        ),
      );
    });
  }

  Future<Account?> getAccountById(String id) {
    return (select(accounts)..where((a) => a.id.equals(id))).getSingleOrNull();
  }

  Future<int> createAccount(AccountsCompanion account) {
    return into(accounts).insert(account);
  }

  Future<bool> updateAccount(AccountsCompanion account) {
    return update(accounts).replace(account);
  }

  Future<int> deactivateAccount(String id) {
    return (update(accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(
        isActive: const Value(false),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> activateAccount(String id) {
    return (update(accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(
        isActive: const Value(true),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> updateAccountName(String id, String newName, {String? icon}) {
    return (update(accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(
        name: Value(newName),
        icon: icon != null ? Value(icon) : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> updateCreditCardDetails({
    required String id,
    String? name,
    String? icon,
    int? closingDay,
    int? dueDay,
    int? creditLimitSatang,
  }) {
    return (update(accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(
        name: name != null ? Value(name) : const Value.absent(),
        icon: icon != null ? Value(icon) : const Value.absent(),
        closingDay: Value(closingDay),
        dueDay: Value(dueDay),
        creditLimitSatang: Value(creditLimitSatang),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Cleans up any legacy insurance savings account if previously created.
  Future<void> removeLegacyInsuranceSavingsAccount() async {
    const accId = '00000000-0000-4000-8000-000000000007';
    final legacyAccs = await (select(accounts)
          ..where((a) =>
              a.id.equals(accId) |
              a.name.equals('ประกันออมทรัพย์ (เมืองไทยประกันชีวิต)')))
        .get();

    for (final acc in legacyAccs) {
      final defaultPolicy = await attachedDatabase.insuranceDao.getOrCreateDefaultSavingsPolicy();
      final legacyTxs = await (select(transactions)
            ..where((t) => t.destinationAccountId.equals(acc.id)))
          .get();

      for (final tx in legacyTxs) {
        final tagsList = (tx.tag ?? '').split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
        if (!tagsList.any((t) => t.startsWith('policy:'))) {
          tagsList.add('policy:${defaultPolicy.id}');
        }
        if (!tagsList.contains('deduction:life_insurance')) {
          tagsList.add('deduction:life_insurance');
        }

        await (update(transactions)..where((t) => t.id.equals(tx.id))).write(
          TransactionsCompanion(
            transactionType: const Value('expense'),
            destinationAccountId: const Value(null),
            categoryId: const Value('cat-exp-0000-4000-8000-000000000015'),
            tag: Value(tagsList.join(',')),
          ),
        );
      }

      await (delete(accounts)..where((a) => a.id.equals(acc.id))).go();
    }
  }

  /// Soft deletes an account and cascades soft-delete to all related transactions.
  /// Transactions are marked with tag 'account_deleted:{accountId}' so they can be restored accurately.
  Future<bool> softDeleteAccount(String accountId) async {
    final account = await getAccountById(accountId);
    if (account == null) return false;

    final now = DateTime.now();

    // 1. Soft-delete the account
    final accUpdated = await (update(accounts)..where((a) => a.id.equals(accountId))).write(
      AccountsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );

    if (accUpdated == 0) return false;

    // 2. Cascade soft-delete active transactions belonging to this account
    final relatedTxList = await (select(transactions)
          ..where((t) =>
              t.deletedAt.isNull() &
              (t.sourceAccountId.equals(accountId) | t.destinationAccountId.equals(accountId))))
        .get();

    for (final tx in relatedTxList) {
      await (update(transactions)..where((t) => t.id.equals(tx.id))).write(
        TransactionsCompanion(
          tag: Value('account_deleted:$accountId'),
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
    }

    return true;
  }

  /// Restores a soft-deleted account and its cascaded transactions.
  Future<bool> restoreAccount(String accountId) async {
    final now = DateTime.now();

    final accRestored = await (update(accounts)..where((a) => a.id.equals(accountId))).write(
      AccountsCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(now),
      ),
    );

    if (accRestored == 0) return false;

    // Restore transactions that were cascaded deleted with this account
    final cascadedTxList = await (select(transactions)
          ..where((t) =>
              t.tag.equals('account_deleted:$accountId') &
              (t.sourceAccountId.equals(accountId) | t.destinationAccountId.equals(accountId))))
        .get();

    for (final tx in cascadedTxList) {
      await (update(transactions)..where((t) => t.id.equals(tx.id))).write(
        TransactionsCompanion(
          tag: const Value(null),
          deletedAt: const Value(null),
          updatedAt: Value(now),
        ),
      );
    }

    return true;
  }

  /// Returns all soft-deleted accounts currently in the trash bin.
  Future<List<Account>> getDeletedAccounts() {
    return (select(accounts)
          ..where((a) => a.deletedAt.isNotNull())
          ..orderBy([(a) => OrderingTerm.desc(a.deletedAt)]))
        .get();
  }

  /// Count how many transactions were deleted along with this account.
  Future<int> countTransactionsForAccount(String accountId) async {
    final countExp = transactions.id.count();
    final query = selectOnly(transactions)
      ..addColumns([countExp])
      ..where(transactions.sourceAccountId.equals(accountId) |
          transactions.destinationAccountId.equals(accountId));
    return await query.map((row) => row.read(countExp) ?? 0).getSingle();
  }

  /// Permanently deletes an account and its transactions (Hard Delete),
  /// safely cleaning up child FK rows first.
  Future<void> permanentlyDeleteAccount(String accountId) async {
    await transaction(() async {
      final txs = await (select(transactions)
            ..where((t) =>
                t.sourceAccountId.equals(accountId) | t.destinationAccountId.equals(accountId)))
          .get();
      final txIds = txs.map((t) => t.id).toList();

      if (txIds.isNotEmpty) {
        await (delete(attachedDatabase.investmentSales)
              ..where((s) => s.sellTransactionId.isIn(txIds)))
            .go();
        final lots = await (select(attachedDatabase.investmentLots)
              ..where((l) => l.buyTransactionId.isIn(txIds)))
            .get();
        final lotIds = lots.map((l) => l.id).toList();
        if (lotIds.isNotEmpty) {
          await (delete(attachedDatabase.investmentSales)..where((s) => s.lotId.isIn(lotIds))).go();
        }
        await (delete(attachedDatabase.investmentLots)
              ..where((l) => l.buyTransactionId.isIn(txIds)))
            .go();
        await (delete(attachedDatabase.investmentIncomes)
              ..where((i) => i.transactionId.isIn(txIds)))
            .go();
        await (delete(attachedDatabase.creditCardInstallments)
              ..where((c) => c.transactionId.isIn(txIds)))
            .go();
        await (delete(attachedDatabase.foreignRemittances)
              ..where((r) => r.remittanceTransactionId.isIn(txIds)))
            .go();
        await (delete(transactions)..where((t) => t.id.isIn(txIds))).go();
      }

      await (delete(attachedDatabase.creditCardInstallments)
            ..where((c) => c.accountId.equals(accountId)))
          .go();
      await (delete(attachedDatabase.foreignRemittances)
            ..where((r) =>
                r.sourceAccountId.equals(accountId) | r.destinationAccountId.equals(accountId)))
          .go();
      await (delete(attachedDatabase.balanceSnapshots)
            ..where((s) => s.accountId.equals(accountId)))
          .go();
      await (delete(attachedDatabase.recurringRules)
            ..where((r) =>
                r.sourceAccountId.equals(accountId) | r.destinationAccountId.equals(accountId)))
          .go();
      await (update(attachedDatabase.liabilities)
            ..where((l) => l.linkedAccountId.equals(accountId)))
          .write(const LiabilitiesCompanion(linkedAccountId: Value(null)));
      await (delete(accounts)..where((a) => a.id.equals(accountId))).go();
    });
  }

  /// Cleans up any accounts that have been in the trash for more than 30 days.
  Future<int> cleanupExpiredDeletedAccounts() async {
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final expired = await (select(accounts)..where((a) => a.deletedAt.isSmallerOrEqualValue(cutoff))).get();

    for (final acc in expired) {
      await permanentlyDeleteAccount(acc.id);
    }

    return expired.length;
  }

  /// Fetches the latest [baseCurrency] to THB exchange rate from fx_rates table.
  Future<Decimal> getLatestFxRate(String baseCurrency) async {
    if (baseCurrency == 'THB') return Decimal.one;
    final rateRow = await (attachedDatabase.select(attachedDatabase.fxRates)
          ..where((f) =>
              f.baseCurrency.equals(baseCurrency) &
              f.targetCurrency.equals('THB') &
              f.deletedAt.isNull())
          ..orderBy([(f) => OrderingTerm.desc(f.effectiveDate), (f) => OrderingTerm.desc(f.createdAt)])
          ..limit(1))
        .getSingleOrNull();

    if (rateRow != null) {
      final parsed = Decimal.tryParse(rateRow.rate);
      if (parsed != null && parsed > Decimal.zero) {
        return parsed;
      }
    }
    if (baseCurrency == 'USD') return Decimal.parse('35.000000');
    return Decimal.one;
  }

  /// Fetches the latest USD to THB exchange rate from fx_rates table.
  Future<Decimal> getLatestUsdFxRate() => getLatestFxRate('USD');

  static int _withholdingTaxInAccountCurrency(Transaction t, {required bool isForeign}) {
    if (t.withholdingTaxSatang <= 0) return 0;
    if (!isForeign) return t.withholdingTaxSatang;
    final fx = Decimal.tryParse(t.fxRate);
    if (fx == null || fx <= Decimal.zero) return 0;
    return (Decimal.fromInt(t.withholdingTaxSatang) / fx)
        .toDecimal(scaleOnInfinitePrecision: 10)
        .round()
        .toBigInt()
        .toInt();
  }

  /// Calculates the real-time balance of an account in its native integer satang/cents directly from the ledger.
  Future<int> getAccountBalanceSatang(String accountId) async {
    final account = await getAccountById(accountId);
    if (account == null) return 0;

    if (account.accountType == 'credit_card') {
      final summary = await attachedDatabase.creditCardDao.getSummary(accountId);
      final debtSatang = summary?.totalDebtSatang ?? 0;
      return -debtSatang; // Credit card balance is negative of total outstanding debt
    }

    final transList = await (select(transactions)
          ..where((t) =>
              t.deletedAt.isNull() &
              (t.sourceAccountId.equals(accountId) | t.destinationAccountId.equals(accountId))))
        .get();

    final isForeign = account.currencyCode != 'THB';
    int balance = 0;

    // Deposit / Cash / Asset account logic
    for (final t in transList) {
      final amount = isForeign ? t.amountOriginalSatang : t.amountThbSatang;
      final fee = isForeign ? 0 : t.feeThbSatang;

      if (t.sourceAccountId == accountId) {
        if (t.transactionType == 'income') {
          // Only cleared income transactions are included in real-time cash balance
          if (t.isCleared) {
            final wht = _withholdingTaxInAccountCurrency(t, isForeign: isForeign);
            balance += (amount - wht);
          }
        } else if (t.transactionType == 'expense') {
          balance -= (amount + fee);
        } else if (t.transactionType == 'transfer') {
          balance -= (amount + fee);
        } else if (t.transactionType == 'invest_buy') {
          balance -= (amount + fee);
        }
      }

      if (t.destinationAccountId == accountId) {
        if (t.transactionType == 'transfer') {
          balance += amount;
        } else if (t.transactionType == 'invest_sell') {
          balance += amount;
        } else if (t.transactionType == 'income' &&
            (t.sourceAccountId == null || t.sourceAccountId!.isEmpty) &&
            t.isCleared) {
          // Handle legacy or sell-proceed income rows that only set destinationAccountId
          final wht = _withholdingTaxInAccountCurrency(t, isForeign: isForeign);
          balance += (amount - wht);
        }
      }
    }

    return balance;
  }

  /// Returns native balance, equivalent THB satang, and the FX rate used.
  Future<({int nativeBalanceSatang, int thbEquivalentSatang, Decimal fxRate})> getAccountBalanceBreakdown(String accountId) async {
    final account = await getAccountById(accountId);
    if (account == null) {
      return (nativeBalanceSatang: 0, thbEquivalentSatang: 0, fxRate: Decimal.one);
    }

    final nativeBalance = await getAccountBalanceSatang(accountId);

    if (account.currencyCode == 'THB') {
      return (nativeBalanceSatang: nativeBalance, thbEquivalentSatang: nativeBalance, fxRate: Decimal.one);
    }

    final fxRate = await getLatestFxRate(account.currencyCode);
    final thbEquivalent = (Decimal.fromInt(nativeBalance) * fxRate).round().toBigInt().toInt();

    return (nativeBalanceSatang: nativeBalance, thbEquivalentSatang: thbEquivalent, fxRate: fxRate);
  }

  /// Returns total liquid cash balance across all active bank, cash, savings, and fcd accounts (excluding portfolio and credit card debt).
  Future<int> getTotalCashSatang() async {
    final active = await getActiveAccounts();
    int totalThb = 0;
    for (final acc in active) {
      if (acc.accountType == 'credit_card') continue;
      final breakdown = await getAccountBalanceBreakdown(acc.id);
      totalThb += breakdown.thbEquivalentSatang;
    }
    return totalThb;
  }

  /// Returns total net worth in THB satang across all active accounts,
  /// investments, and insurance savings, minus credit card debt and unlinked
  /// long-term liabilities — matching [NetWorthTrendEngine].
  /// If [portfolioValueSatang] is null, it automatically computes current
  /// portfolio value via [investmentsDao.getPortfolioSummary()].
  Future<int> getTotalNetWorthSatang({int? portfolioValueSatang}) async {
    final active = await getActiveAccounts();
    int totalCash = 0;
    int creditCardDebt = 0;

    for (final acc in active) {
      final breakdown = await getAccountBalanceBreakdown(acc.id);
      if (acc.accountType == 'credit_card') {
        if (breakdown.thbEquivalentSatang < 0) {
          creditCardDebt += breakdown.thbEquivalentSatang.abs();
        }
      } else {
        totalCash += breakdown.thbEquivalentSatang;
      }
    }

    int portVal = portfolioValueSatang ?? 0;
    if (portfolioValueSatang == null) {
      try {
        final portSummary = await attachedDatabase.investmentsDao.getPortfolioSummary();
        portVal = portSummary.totalValueThbSatang;
      } catch (_) {}
    }

    int insuranceSavings = 0;
    try {
      insuranceSavings = await attachedDatabase.insuranceDao.getTotalInsuranceSavingsSatang();
    } catch (_) {}

    int longTermLiabilities = 0;
    try {
      final liabilities = await attachedDatabase.liabilitiesDao.getActiveLiabilities();
      for (final liab in liabilities) {
        if (liab.linkedAccountId == null &&
            liab.liabilityType != 'credit_card' &&
            liab.remainingPrincipalSatang > 0) {
          longTermLiabilities += liab.remainingPrincipalSatang;
        }
      }
    } catch (_) {}

    return totalCash + portVal + insuranceSavings - creditCardDebt - longTermLiabilities;
  }
}
