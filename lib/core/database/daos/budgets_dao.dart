import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../app_database.dart';
import '../tables/budgets_table.dart';
import '../tables/categories_table.dart';
import '../tables/transactions_table.dart';

part 'budgets_dao.g.dart';

class CategoryBudgetStatus {
  final String budgetId;
  final String categoryId;
  final String categoryNameTh;
  final String categoryNameEn;
  final String? color;
  final String? icon;
  final int limitSatang;
  final int spentSatang;
  final int remainingSatang;
  final double percentUsed;

  const CategoryBudgetStatus({
    required this.budgetId,
    required this.categoryId,
    required this.categoryNameTh,
    required this.categoryNameEn,
    this.color,
    this.icon,
    required this.limitSatang,
    required this.spentSatang,
    required this.remainingSatang,
    required this.percentUsed,
  });

  bool get isWarning => percentUsed >= 0.8 && percentUsed < 1.0;
  bool get isExceeded => percentUsed >= 1.0;
}

class UnbudgetedCategorySpend {
  final String? categoryId;
  final String categoryNameTh;
  final String categoryNameEn;
  final String? color;
  final String? icon;
  final int spentSatang;
  final int transactionCount;

  const UnbudgetedCategorySpend({
    required this.categoryId,
    required this.categoryNameTh,
    required this.categoryNameEn,
    this.color,
    this.icon,
    required this.spentSatang,
    required this.transactionCount,
  });
}

class ExcludedCategorySpend {
  final String? categoryId;
  final String categoryNameTh;
  final String categoryNameEn;
  final String? color;
  final String? icon;
  final int spentSatang;
  final int transactionCount;
  final bool isSpecialProject;

  const ExcludedCategorySpend({
    required this.categoryId,
    required this.categoryNameTh,
    required this.categoryNameEn,
    this.color,
    this.icon,
    required this.spentSatang,
    required this.transactionCount,
    this.isSpecialProject = false,
  });
}

class MonthlyBudgetOverview {
  final int totalBudgetLimitSatang;
  final int totalCountedSpentSatang;
  final int totalExcludedSpentSatang;
  final int totalCategoryExcludedSpentSatang;
  final int totalProjectExcludedSpentSatang;
  final int remainingBudgetSatang;
  final List<CategoryBudgetStatus> budgetedCategories;
  final List<UnbudgetedCategorySpend> unbudgetedCategories;
  final List<ExcludedCategorySpend> excludedCategories;
  final int excludedCategoryCount;
  final Map<int, int> dailyCountedExpenses;

  const MonthlyBudgetOverview({
    required this.totalBudgetLimitSatang,
    required this.totalCountedSpentSatang,
    required this.totalExcludedSpentSatang,
    required this.totalCategoryExcludedSpentSatang,
    required this.totalProjectExcludedSpentSatang,
    required this.remainingBudgetSatang,
    required this.budgetedCategories,
    required this.unbudgetedCategories,
    required this.excludedCategories,
    required this.excludedCategoryCount,
    required this.dailyCountedExpenses,
  });
}

@DriftAccessor(tables: [Budgets, Categories, Transactions])
class BudgetsDao extends DatabaseAccessor<AppDatabase> with _$BudgetsDaoMixin {
  BudgetsDao(super.db);

  static const _uuid = Uuid();

  static bool isInvestmentBuyTransaction(Transaction t) {
    return (t.tag != null && t.tag!.startsWith('investment_buy:')) ||
        (t.categoryId == 'cat-exp-0000-4000-8000-000000000099');
  }

  static bool isProjectTransaction(Transaction t) {
    return t.tag != null && t.tag!.contains('project:');
  }

  Stream<List<Budget>> watchBudgets() {
    return (select(budgets)..where((b) => b.isActive.equals(true) & b.deletedAt.isNull())).watch();
  }

  Future<List<Budget>> getActiveBudgets() {
    return (select(budgets)..where((b) => b.isActive.equals(true) & b.deletedAt.isNull())).get();
  }

  Future<int> setBudget({required String categoryId, required int limitSatang}) async {
    final now = DateTime.now();
    final existing = await (select(budgets)
          ..where((b) => b.categoryId.equals(categoryId) & b.deletedAt.isNull()))
        .getSingleOrNull();

    if (existing != null) {
      return (update(budgets)..where((b) => b.id.equals(existing.id))).write(
        BudgetsCompanion(
          limitSatang: Value(limitSatang),
          isActive: const Value(true),
          updatedAt: Value(now),
        ),
      );
    } else {
      return into(budgets).insert(
        BudgetsCompanion.insert(
          id: _uuid.v4(),
          categoryId: categoryId,
          limitSatang: limitSatang,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
  }

  Future<int> deleteBudget(String id) {
    return (update(budgets)..where((b) => b.id.equals(id))).write(
      BudgetsCompanion(
        isActive: const Value(false),
        deletedAt: Value(DateTime.now()),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Calculates monthly spending vs budget per category (strictly non-rollover).
  Future<List<CategoryBudgetStatus>> getBudgetStatusForMonth(int year, int month) async {
    final activeBudgets = await (select(budgets)
          ..where((b) => b.isActive.equals(true) & b.deletedAt.isNull()))
        .get();

    final allCats = await select(categories).get();
    final catLookup = {for (final c in allCats) c.id: c};

    final start = DateTime(year, month, 1);
    final end = DateTime(month == 12 ? year + 1 : year, month == 12 ? 1 : month + 1, 1);

    final result = <CategoryBudgetStatus>[];

    for (final b in activeBudgets) {
      final trans = await (select(transactions)
            ..where((t) =>
                t.deletedAt.isNull() &
                t.transactionType.equals('expense') &
                t.categoryId.equals(b.categoryId) &
                t.transactionDate.isBiggerOrEqualValue(start) &
                t.transactionDate.isSmallerThanValue(end)))
          .get();

      int spent = 0;
      for (final t in trans) {
        spent += (t.amountThbSatang + t.feeThbSatang);
      }

      final remaining = b.limitSatang - spent;
      final percent = b.limitSatang > 0 ? (spent / b.limitSatang) : 0.0;
      final cat = catLookup[b.categoryId];

      result.add(CategoryBudgetStatus(
        budgetId: b.id,
        categoryId: b.categoryId,
        categoryNameTh: cat?.nameTh ?? '',
        categoryNameEn: cat?.nameEn ?? '',
        color: cat?.color,
        icon: cat?.icon,
        limitSatang: b.limitSatang,
        spentSatang: spent,
        remainingSatang: remaining,
        percentUsed: percent,
      ));
    }

    return result;
  }

  /// Unified monthly budget overview honoring category exclusion (Fix Cost)
  /// and special project exclusion, while counting unbudgeted variable expenses.
  Future<MonthlyBudgetOverview> getMonthlyBudgetOverview(
    int year,
    int month, {
    int? upToDay,
    bool excludeProjectTransactions = true,
  }) async {
    final activeBudgets = await (select(budgets)
          ..where((b) => b.isActive.equals(true) & b.deletedAt.isNull()))
        .get();

    final allCats = await select(categories).get();
    final catLookup = {for (final c in allCats) c.id: c};

    final excludedCategoryCount = allCats
        .where((c) =>
            c.deletedAt == null &&
            c.isActive &&
            c.categoryType == 'expense' &&
            c.excludeFromBudget)
        .length;

    // Only keep active budgets whose category is NOT excluded from budget
    final includedBudgets = activeBudgets.where((b) {
      final cat = catLookup[b.categoryId];
      return cat == null || !cat.excludeFromBudget;
    }).toList();
    final budgetedCategoryIds = {for (final b in includedBudgets) b.categoryId};

    final start = DateTime(year, month, 1);
    final end = DateTime(month == 12 ? year + 1 : year, month == 12 ? 1 : month + 1, 1);

    final monthExpenses = await (select(transactions)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.transactionType.equals('expense') &
              t.transactionDate.isBiggerOrEqualValue(start) &
              t.transactionDate.isSmallerThanValue(end)))
        .get();

    final daysInMonth = DateTime(year, month + 1, 0).day;
    final maxDay = (upToDay ?? daysInMonth).clamp(1, daysInMonth);
    final Map<int, int> dailyCountedExpenses = {
      for (int d = 1; d <= maxDay; d++) d: 0,
    };

    final Map<String, int> budgetedSpentByCat = {};
    final Map<String, int> unbudgetedSpentByKey = {};
    final Map<String, int> unbudgetedCountByKey = {};
    final Map<String, int> excludedSpentByCat = {};
    final Map<String, int> excludedCountByCat = {};

    int totalCountedSpentSatang = 0;
    int totalCategoryExcludedSpentSatang = 0;
    int totalProjectExcludedSpentSatang = 0;
    int projectExcludedCount = 0;

    for (final t in monthExpenses) {
      if (isInvestmentBuyTransaction(t)) continue;

      final amount = t.amountThbSatang + t.feeThbSatang;

      if (excludeProjectTransactions && isProjectTransaction(t)) {
        totalProjectExcludedSpentSatang += amount;
        projectExcludedCount += 1;
        continue;
      }

      final cat = t.categoryId != null ? catLookup[t.categoryId] : null;
      if (cat != null && cat.excludeFromBudget) {
        totalCategoryExcludedSpentSatang += amount;
        excludedSpentByCat[cat.id] = (excludedSpentByCat[cat.id] ?? 0) + amount;
        excludedCountByCat[cat.id] = (excludedCountByCat[cat.id] ?? 0) + 1;
        continue;
      }

      // Counted variable expense
      totalCountedSpentSatang += amount;
      final d = t.transactionDate.day;
      if (d >= 1 && d <= maxDay) {
        dailyCountedExpenses[d] = (dailyCountedExpenses[d] ?? 0) + amount;
      }

      final catId = t.categoryId;
      if (catId != null && budgetedCategoryIds.contains(catId)) {
        budgetedSpentByCat[catId] = (budgetedSpentByCat[catId] ?? 0) + amount;
      } else {
        final key = catId ?? 'uncategorized';
        unbudgetedSpentByKey[key] = (unbudgetedSpentByKey[key] ?? 0) + amount;
        unbudgetedCountByKey[key] = (unbudgetedCountByKey[key] ?? 0) + 1;
      }
    }

    int totalBudgetLimitSatang = 0;
    final budgetedCategories = <CategoryBudgetStatus>[];
    for (final b in includedBudgets) {
      totalBudgetLimitSatang += b.limitSatang;
      final spent = budgetedSpentByCat[b.categoryId] ?? 0;
      final remaining = b.limitSatang - spent;
      final percent = b.limitSatang > 0 ? (spent / b.limitSatang) : 0.0;
      final cat = catLookup[b.categoryId];

      budgetedCategories.add(CategoryBudgetStatus(
        budgetId: b.id,
        categoryId: b.categoryId,
        categoryNameTh: cat?.nameTh ?? '',
        categoryNameEn: cat?.nameEn ?? '',
        color: cat?.color,
        icon: cat?.icon,
        limitSatang: b.limitSatang,
        spentSatang: spent,
        remainingSatang: remaining,
        percentUsed: percent,
      ));
    }

    final unbudgetedCategories = <UnbudgetedCategorySpend>[];
    for (final entry in unbudgetedSpentByKey.entries) {
      final isUncategorized = entry.key == 'uncategorized';
      final cat = isUncategorized ? null : catLookup[entry.key];
      unbudgetedCategories.add(UnbudgetedCategorySpend(
        categoryId: isUncategorized ? null : entry.key,
        categoryNameTh: isUncategorized ? 'ไม่ระบุหมวดหมู่' : (cat?.nameTh ?? 'หมวดหมู่อื่นๆ'),
        categoryNameEn: isUncategorized ? 'Uncategorized' : (cat?.nameEn ?? 'Other'),
        color: cat?.color,
        icon: cat?.icon,
        spentSatang: entry.value,
        transactionCount: unbudgetedCountByKey[entry.key] ?? 0,
      ));
    }
    unbudgetedCategories.sort((a, b) => b.spentSatang.compareTo(a.spentSatang));

    final excludedCategories = <ExcludedCategorySpend>[];
    for (final entry in excludedSpentByCat.entries) {
      final cat = catLookup[entry.key];
      excludedCategories.add(ExcludedCategorySpend(
        categoryId: entry.key,
        categoryNameTh: cat?.nameTh ?? '',
        categoryNameEn: cat?.nameEn ?? '',
        color: cat?.color,
        icon: cat?.icon,
        spentSatang: entry.value,
        transactionCount: excludedCountByCat[entry.key] ?? 0,
        isSpecialProject: false,
      ));
    }
    excludedCategories.sort((a, b) => b.spentSatang.compareTo(a.spentSatang));
    if (totalProjectExcludedSpentSatang > 0) {
      excludedCategories.add(ExcludedCategorySpend(
        categoryId: null,
        categoryNameTh: 'โครงการพิเศษ',
        categoryNameEn: 'Special Projects',
        color: '0xFFF59E0B',
        icon: 'folder_special',
        spentSatang: totalProjectExcludedSpentSatang,
        transactionCount: projectExcludedCount,
        isSpecialProject: true,
      ));
    }

    final totalExcludedSpentSatang =
        totalCategoryExcludedSpentSatang + totalProjectExcludedSpentSatang;
    final remainingBudgetSatang = totalBudgetLimitSatang - totalCountedSpentSatang;

    return MonthlyBudgetOverview(
      totalBudgetLimitSatang: totalBudgetLimitSatang,
      totalCountedSpentSatang: totalCountedSpentSatang,
      totalExcludedSpentSatang: totalExcludedSpentSatang,
      totalCategoryExcludedSpentSatang: totalCategoryExcludedSpentSatang,
      totalProjectExcludedSpentSatang: totalProjectExcludedSpentSatang,
      remainingBudgetSatang: remainingBudgetSatang,
      budgetedCategories: budgetedCategories,
      unbudgetedCategories: unbudgetedCategories,
      excludedCategories: excludedCategories,
      excludedCategoryCount: excludedCategoryCount,
      dailyCountedExpenses: dailyCountedExpenses,
    );
  }
}
