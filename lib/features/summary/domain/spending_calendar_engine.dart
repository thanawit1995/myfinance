import '../../../core/database/app_database.dart';
import '../../../core/database/daos/budgets_dao.dart';
import '../../../core/database/daos/categories_dao.dart';
import '../../../core/database/daos/transactions_dao.dart';

/// Aggregated daily spending/income breakdown for a single calendar cell.
class SpendingCalendarDay {
  final DateTime date;
  final int expenseSatang;
  final int incomeSatang;
  final int transferSatang;
  final List<Transaction> transactions;
  final int heatLevel; // 0 = none, 1 = light, 2 = moderate, 3 = high, 4 = heavy
  final bool isNoSpendDay;
  final bool isFuture;

  const SpendingCalendarDay({
    required this.date,
    required this.expenseSatang,
    required this.incomeSatang,
    required this.transferSatang,
    required this.transactions,
    required this.heatLevel,
    required this.isNoSpendDay,
    required this.isFuture,
  });

  int get txCount => transactions.length;
}

/// Complete calendar dataset for a given month, computed dynamically from ledger
/// rows (no per-month tables) using integer satang arithmetic.
class SpendingCalendarMonthData {
  final int year;
  final int month;
  final int daysInMonth;
  final Map<int, SpendingCalendarDay> days;
  final int totalExpenseSatang;
  final int totalIncomeSatang;
  final int totalTransferSatang;
  final int noSpendDaysCount;
  final int elapsedDaysCount;
  final int averageDailyExpenseSatang;
  final int dailyBaselineSatang;
  final int? highestSpendDay;
  final int highestSpendSatang;
  final int excludedFixCostSatang;

  const SpendingCalendarMonthData({
    required this.year,
    required this.month,
    required this.daysInMonth,
    required this.days,
    required this.totalExpenseSatang,
    required this.totalIncomeSatang,
    required this.totalTransferSatang,
    required this.noSpendDaysCount,
    required this.elapsedDaysCount,
    required this.averageDailyExpenseSatang,
    required this.dailyBaselineSatang,
    required this.highestSpendDay,
    required this.highestSpendSatang,
    required this.excludedFixCostSatang,
  });

  SpendingCalendarDay? dayOf(int day) => days[day];
}

/// Domain engine for Spending Calendar daily aggregation, Fix Cost filtering,
/// No-Spend Day counting, and 4-level heat-map intensity classification.
class SpendingCalendarEngine {
  SpendingCalendarEngine._();

  /// Loads and aggregates a month directly from SQLite via DAOs.
  static Future<SpendingCalendarMonthData> loadMonthData({
    required TransactionsDao transactionsDao,
    required CategoriesDao categoriesDao,
    required BudgetsDao budgetsDao,
    required int year,
    required int month,
    bool excludeFixCost = false,
    DateTime? referenceNow,
  }) async {
    final startOfMonth = DateTime(year, month, 1);
    final startOfNextMonth = DateTime(year, month + 1, 1);

    final results = await Future.wait([
      transactionsDao.searchTransactions(
        startDate: startOfMonth,
        endDate: startOfNextMonth,
        excludeInvestments: false,
      ),
      categoriesDao.getAllCategories(),
      budgetsDao.getActiveBudgets(),
    ]);

    final txs = results[0] as List<Transaction>;
    final categories = results[1] as List<Category>;
    final budgets = results[2] as List<Budget>;

    final categoriesById = {for (final c in categories) c.id: c};

    int monthlyBudgetLimitSatang = 0;
    for (final b in budgets) {
      final cat = categoriesById[b.categoryId];
      if (cat == null || cat.deletedAt != null) continue;
      if (cat.excludeFromBudget) continue;
      monthlyBudgetLimitSatang += b.limitSatang;
    }

    return buildMonthData(
      year: year,
      month: month,
      transactions: txs,
      categoriesById: categoriesById,
      monthlyBudgetLimitSatang: monthlyBudgetLimitSatang,
      excludeFixCost: excludeFixCost,
      referenceNow: referenceNow,
    );
  }

  /// Pure deterministic aggregation of transactions for `(year, month)`.
  static SpendingCalendarMonthData buildMonthData({
    required int year,
    required int month,
    required List<Transaction> transactions,
    required Map<String, Category> categoriesById,
    int monthlyBudgetLimitSatang = 0,
    bool excludeFixCost = false,
    DateTime? referenceNow,
  }) {
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final now = referenceNow ?? DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);

    final dayExpenses = List<int>.filled(daysInMonth + 1, 0);
    final dayIncomes = List<int>.filled(daysInMonth + 1, 0);
    final dayTransfers = List<int>.filled(daysInMonth + 1, 0);
    final dayTxs = List<List<Transaction>>.generate(
      daysInMonth + 1,
      (_) => <Transaction>[],
    );

    int totalExpense = 0;
    int totalIncome = 0;
    int totalTransfer = 0;
    int excludedFixCostSatang = 0;

    for (final tx in transactions) {
      if (tx.deletedAt != null) continue;
      final localDate = tx.transactionDate.toLocal();
      if (localDate.year != year || localDate.month != month) continue;
      final day = localDate.day;
      if (day < 1 || day > daysInMonth) continue;

      if (tx.transactionType == 'expense') {
        if (BudgetsDao.isInvestmentBuyTransaction(tx)) continue;
        final cost = tx.amountThbSatang + tx.feeThbSatang;
        final cat = tx.categoryId != null ? categoriesById[tx.categoryId] : null;
        final isExcluded = (cat?.excludeFromBudget ?? false) ||
            BudgetsDao.isProjectTransaction(tx);

        if (excludeFixCost && isExcluded) {
          excludedFixCostSatang += cost;
          continue;
        }
        dayExpenses[day] += cost;
        totalExpense += cost;
        dayTxs[day].add(tx);
      } else if (tx.transactionType == 'income') {
        if (!tx.isCleared) continue;
        dayIncomes[day] += tx.amountThbSatang;
        totalIncome += tx.amountThbSatang;
        dayTxs[day].add(tx);
      } else if (tx.transactionType == 'transfer') {
        dayTransfers[day] += tx.amountThbSatang;
        totalTransfer += tx.amountThbSatang;
        dayTxs[day].add(tx);
      }
    }

    // Determine daily heat-map baseline (in integer satang)
    final int dailyBaselineSatang;
    if (monthlyBudgetLimitSatang > 0) {
      dailyBaselineSatang = monthlyBudgetLimitSatang ~/ daysInMonth;
    } else {
      int spendDayCount = 0;
      for (int d = 1; d <= daysInMonth; d++) {
        if (dayExpenses[d] > 0) spendDayCount++;
      }
      if (spendDayCount > 0) {
        dailyBaselineSatang = totalExpense ~/ spendDayCount;
      } else {
        dailyBaselineSatang = 50000; // ฿500 fallback
      }
    }

    final daysMap = <int, SpendingCalendarDay>{};
    int noSpendDays = 0;
    int elapsedDays = 0;
    int? highestDay;
    int highestSpend = 0;

    for (int d = 1; d <= daysInMonth; d++) {
      final date = DateTime(year, month, d);
      final isFuture = date.isAfter(todayDate);
      if (!isFuture) {
        elapsedDays++;
      }
      final exp = dayExpenses[d];
      final isNoSpend = !isFuture && exp == 0;
      if (isNoSpend) {
        noSpendDays++;
      }
      if (exp > highestSpend) {
        highestSpend = exp;
        highestDay = d;
      }

      // Sort each day's transactions newest first
      final sortedTxs = List<Transaction>.from(dayTxs[d])
        ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));

      daysMap[d] = SpendingCalendarDay(
        date: date,
        expenseSatang: exp,
        incomeSatang: dayIncomes[d],
        transferSatang: dayTransfers[d],
        transactions: sortedTxs,
        heatLevel: computeHeatLevel(
          expenseSatang: exp,
          dailyBaselineSatang: dailyBaselineSatang,
        ),
        isNoSpendDay: isNoSpend,
        isFuture: isFuture,
      );
    }

    final avgDaily = elapsedDays > 0 ? totalExpense ~/ elapsedDays : 0;

    return SpendingCalendarMonthData(
      year: year,
      month: month,
      daysInMonth: daysInMonth,
      days: daysMap,
      totalExpenseSatang: totalExpense,
      totalIncomeSatang: totalIncome,
      totalTransferSatang: totalTransfer,
      noSpendDaysCount: noSpendDays,
      elapsedDaysCount: elapsedDays,
      averageDailyExpenseSatang: avgDaily,
      dailyBaselineSatang: dailyBaselineSatang,
      highestSpendDay: highestDay,
      highestSpendSatang: highestSpend,
      excludedFixCostSatang: excludedFixCostSatang,
    );
  }

  /// Classifies a day's spending into 0..4 heat levels relative to [dailyBaselineSatang]:
  /// - 0: 0 satang
  /// - 1: <= 50% of baseline (light)
  /// - 2: <= 100% of baseline (moderate)
  /// - 3: <= 175% of baseline (high)
  /// - 4: > 175% of baseline (heavy)
  static int computeHeatLevel({
    required int expenseSatang,
    required int dailyBaselineSatang,
  }) {
    if (expenseSatang <= 0) return 0;
    final baseline = dailyBaselineSatang > 0 ? dailyBaselineSatang : 50000;
    // Compare using integer math only (expense * 100 vs baseline * pct)
    final lhs = expenseSatang * 100;
    if (lhs <= baseline * 50) return 1;
    if (lhs <= baseline * 100) return 2;
    if (lhs <= baseline * 175) return 3;
    return 4;
  }

  /// Formats integer satang into a compact label that fits cleanly inside
  /// a narrow 7-column mobile calendar cell without overflow.
  static String formatCompactSatang(int satang) {
    if (satang <= 0) return '';
    // Round to nearest baht for compact cell labels >= 100฿
    final bahtRounded = (satang + 50) ~/ 100;
    if (bahtRounded < 1000) {
      if (satang < 10000 && satang % 100 != 0) {
        final whole = satang ~/ 100;
        final tenths = ((satang % 100) + 5) ~/ 10;
        if (tenths == 10) return '${whole + 1}';
        if (tenths > 0) return '$whole.$tenths';
      }
      return '$bahtRounded';
    }
    if (bahtRounded < 100000) {
      // 1,000 .. 99,999 -> e.g. 1.2k, 15k
      final tenthsK = (bahtRounded + 50) ~/ 100; // in units of 0.1k
      final kWhole = tenthsK ~/ 10;
      final kDec = tenthsK % 10;
      if (kWhole >= 10 || kDec == 0) {
        return '${kWhole}k';
      }
      return '$kWhole.${kDec}k';
    }
    if (bahtRounded < 1000000) {
      final kWhole = (bahtRounded + 500) ~/ 1000;
      return '${kWhole}k';
    }
    // >= 1,000,000 -> 1.2M
    final tenthsM = (bahtRounded + 50000) ~/ 100000;
    final mWhole = tenthsM ~/ 10;
    final mDec = tenthsM % 10;
    return kDecFormat(mWhole, mDec, 'M');
  }

  static String kDecFormat(int whole, int dec, String suffix) {
    if (whole >= 10 || dec == 0) return '$whole$suffix';
    return '$whole.$dec$suffix';
  }
}
