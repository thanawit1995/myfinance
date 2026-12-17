import 'package:intl/intl.dart';
import '../database/app_database.dart';
import '../database/daos/budgets_dao.dart';
import '../database/daos/projects_dao.dart';

/// Budget status used to tint widget indicators and accents.
enum WidgetBudgetHealth {
  normal,
  warning,
  over,
}

/// Compact transaction line shown on the 4x2 widget.
class WidgetRecentItem {
  final String title;
  final String amountText;
  final int amountSatang;

  const WidgetRecentItem({
    required this.title,
    required this.amountText,
    required this.amountSatang,
  });
}

/// Immutable display snapshot pushed to all 3 Android Home Screen widgets.
class WidgetSnapshot {
  final int todaySpentSatang;
  final int spentSatang;
  final int budgetSatang;
  final int remainingSatang;
  final int percentUsed;
  final WidgetBudgetHealth health;
  final bool isSpecialProject;
  final bool isThai;

  final String headerBadgeText;
  final String compactMonthText;
  final String statusPillText;
  final String todayLabel;
  final String todayAmountText;
  final String spentBudgetLabel;
  final String spentBudgetText;
  final String remainingSubtleText;
  final String recentSectionTitle;
  final List<WidgetRecentItem> recentItems;

  const WidgetSnapshot({
    required this.todaySpentSatang,
    required this.spentSatang,
    required this.budgetSatang,
    required this.remainingSatang,
    required this.percentUsed,
    required this.health,
    required this.isSpecialProject,
    required this.isThai,
    required this.headerBadgeText,
    required this.compactMonthText,
    required this.statusPillText,
    required this.todayLabel,
    required this.todayAmountText,
    required this.spentBudgetLabel,
    required this.spentBudgetText,
    required this.remainingSubtleText,
    required this.recentSectionTitle,
    required this.recentItems,
  });
}

/// Builds a [WidgetSnapshot] using integer satang arithmetic only.
class WidgetSnapshotBuilder {
  static const List<String> _thaiShortMonths = [
    'ม.ค.',
    'ก.พ.',
    'มี.ค.',
    'เม.ย.',
    'พ.ค.',
    'มิ.ย.',
    'ก.ค.',
    'ส.ค.',
    'ก.ย.',
    'ต.ค.',
    'พ.ย.',
    'ธ.ค.',
  ];

  static const List<String> _enShortMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static final RegExp _internalTagPattern =
      RegExp(r'\[(?:accrued|work_period:[^\]]+)\]', caseSensitive: false);

  /// Formats integer satang into compact Baht text (omits `.00` when whole).
  static String formatCompactBaht(int satang) {
    final isNeg = satang < 0;
    final absSatang = satang.abs();
    final bahtPart = absSatang ~/ 100;
    final satangPart = absSatang % 100;
    final intFormatted = NumberFormat('#,##0', 'en_US').format(bahtPart);
    final prefix = isNeg ? '-฿' : '฿';
    if (satangPart == 0) {
      return '$prefix$intFormatted';
    }
    return '$prefix$intFormatted.${satangPart.toString().padLeft(2, '0')}';
  }

  static WidgetSnapshot build({
    required DateTime now,
    required MonthlyBudgetOverview budgetOverview,
    required List<Transaction> recentExpenseTransactions,
    required Map<String, Category> categoriesById,
    ProjectStatus? activeSpecialProject,
    required bool isThai,
  }) {
    final isProj = activeSpecialProject != null;
    final shortMonth = isThai
        ? _thaiShortMonths[(now.month - 1).clamp(0, 11)]
        : _enShortMonths[(now.month - 1).clamp(0, 11)];

    final int todaySpentSatang;
    final int spentSatang;
    final int budgetSatang;
    final int remainingSatang;
    final String headerBadgeText;
    final String compactMonthText;
    final String todayLabel;

    if (isProj) {
      final project = activeSpecialProject.project;
      todaySpentSatang = _sumTodayProjectExpensesSatang(
        activeSpecialProject.transactions,
        now,
      );
      spentSatang = activeSpecialProject.spentSatang;
      budgetSatang = project.targetBudgetSatang;
      remainingSatang = activeSpecialProject.remainingSatang;
      headerBadgeText = isThai
          ? '✈ ${project.name} • เหลือ ${activeSpecialProject.daysLeft} วัน'
          : '✈ ${project.name} • ${activeSpecialProject.daysLeft}d left';
      compactMonthText = '✈ ${project.name}';
      todayLabel = isThai ? 'วันนี้ในทริป' : 'Trip today';
    } else {
      todaySpentSatang = budgetOverview.dailyCountedExpenses[now.day] ?? 0;
      spentSatang = budgetOverview.totalCountedSpentSatang;
      budgetSatang = budgetOverview.totalBudgetLimitSatang;
      remainingSatang = budgetOverview.remainingBudgetSatang;
      headerBadgeText =
          isThai ? 'งบเดือน $shortMonth ${now.year}' : 'Budget $shortMonth ${now.year}';
      compactMonthText = '$shortMonth ${now.year}';
      todayLabel = isThai ? 'วันนี้ใช้ไป' : 'Spent today';
    }

    final int percentUsed;
    final WidgetBudgetHealth health;
    final String statusPillText;
    final String spentBudgetText;
    final String remainingSubtleText;

    if (budgetSatang <= 0) {
      percentUsed = 0;
      health = WidgetBudgetHealth.normal;
      statusPillText = isThai ? 'ไม่ได้ตั้งงบ' : 'No budget';
      spentBudgetText = formatCompactBaht(spentSatang);
      remainingSubtleText = isThai ? 'ยังไม่ได้ตั้งงบ' : 'No budget set';
    } else {
      percentUsed = ((spentSatang * 100) ~/ budgetSatang).clamp(0, 100);
      final isOver = remainingSatang < 0 || spentSatang > budgetSatang;
      final isWarning = !isOver && percentUsed >= 80;
      health = isOver
          ? WidgetBudgetHealth.over
          : (isWarning ? WidgetBudgetHealth.warning : WidgetBudgetHealth.normal);
      final pctLeft = (100 - percentUsed).clamp(0, 100);

      if (isOver) {
        statusPillText = isThai ? 'เกินงบ!' : 'Over!';
        remainingSubtleText = isThai
            ? 'เกินงบ ${formatCompactBaht(remainingSatang.abs())}'
            : 'Over ${formatCompactBaht(remainingSatang.abs())}';
      } else if (isWarning) {
        statusPillText = isThai ? 'ใกล้หมด $pctLeft%' : 'Low $pctLeft%';
        remainingSubtleText = isThai
            ? 'คงเหลือ ${formatCompactBaht(remainingSatang)}'
            : 'Left ${formatCompactBaht(remainingSatang)}';
      } else {
        statusPillText = isThai ? 'เหลือ $pctLeft%' : '$pctLeft% left';
        remainingSubtleText = isThai
            ? 'คงเหลือ ${formatCompactBaht(remainingSatang)}'
            : 'Left ${formatCompactBaht(remainingSatang)}';
      }

      spentBudgetText =
          '${formatCompactBaht(spentSatang)} / ${formatCompactBaht(budgetSatang)}';
    }

    final recentSource =
        isProj ? activeSpecialProject.transactions : recentExpenseTransactions;
    final recentItems = _extractRecentItems(
      source: recentSource,
      categoriesById: categoriesById,
      isThai: isThai,
    );

    return WidgetSnapshot(
      todaySpentSatang: todaySpentSatang,
      spentSatang: spentSatang,
      budgetSatang: budgetSatang,
      remainingSatang: remainingSatang,
      percentUsed: percentUsed,
      health: health,
      isSpecialProject: isProj,
      isThai: isThai,
      headerBadgeText: headerBadgeText,
      compactMonthText: compactMonthText,
      statusPillText: statusPillText,
      todayLabel: todayLabel,
      todayAmountText: formatCompactBaht(todaySpentSatang),
      spentBudgetLabel: isThai ? 'ใช้ไป / งบประมาณ' : 'Spent / Budget',
      spentBudgetText: spentBudgetText,
      remainingSubtleText: remainingSubtleText,
      recentSectionTitle: isThai ? 'รายการล่าสุด' : 'Recent',
      recentItems: recentItems,
    );
  }

  static int _sumTodayProjectExpensesSatang(
    List<Transaction> projectTransactions,
    DateTime now,
  ) {
    var total = 0;
    for (final t in projectTransactions) {
      if (t.deletedAt != null || t.transactionType != 'expense') continue;
      if (t.transactionDate.year == now.year &&
          t.transactionDate.month == now.month &&
          t.transactionDate.day == now.day) {
        total += t.amountThbSatang + t.feeThbSatang;
      }
    }
    return total;
  }

  static List<WidgetRecentItem> _extractRecentItems({
    required List<Transaction> source,
    required Map<String, Category> categoriesById,
    required bool isThai,
  }) {
    final expenses = source.where((t) {
      if (t.deletedAt != null) return false;
      if (t.transactionType != 'expense') return false;
      if (BudgetsDao.isInvestmentBuyTransaction(t)) return false;
      return true;
    }).toList();

    expenses.sort((a, b) {
      final dateCmp = b.transactionDate.compareTo(a.transactionDate);
      if (dateCmp != 0) return dateCmp;
      return b.createdAt.compareTo(a.createdAt);
    });

    final items = <WidgetRecentItem>[];
    for (final tx in expenses.take(2)) {
      final totalSatang = tx.amountThbSatang + tx.feeThbSatang;
      final title = _resolveTransactionTitle(
        tx: tx,
        categoriesById: categoriesById,
        isThai: isThai,
      );
      items.add(
        WidgetRecentItem(
          title: title,
          amountText: formatCompactBaht(totalSatang),
          amountSatang: totalSatang,
        ),
      );
    }
    return items;
  }

  static String _resolveTransactionTitle({
    required Transaction tx,
    required Map<String, Category> categoriesById,
    required bool isThai,
  }) {
    final rawNote = (tx.note ?? '').replaceAll(_internalTagPattern, '').trim();
    if (rawNote.isNotEmpty) {
      return rawNote;
    }
    final cat = tx.categoryId != null ? categoriesById[tx.categoryId!] : null;
    if (cat != null) {
      final primary = isThai ? cat.nameTh : cat.nameEn;
      final secondary = isThai ? cat.nameEn : cat.nameTh;
      if (primary.trim().isNotEmpty) return primary.trim();
      if (secondary.trim().isNotEmpty) return secondary.trim();
    }
    return isThai ? 'รายจ่าย' : 'Expense';
  }
}
