import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/daos/categories_dao.dart';
import '../../../core/database/daos/investments_dao.dart';
import '../../../core/database/daos/transactions_dao.dart';

enum ReportGranularity {
  daily,
  weekly,
  monthly,
  quarterly,
  yearly,
  all,
  custom,
}

enum ComparisonPreset {
  last3,
  last6,
  last12,
  yoy,
  last7,
  last14,
  last4,
  last8,
  last5,
  customCompare,
}

enum CashFlowSliceType {
  expense,
  investment,
  remainingCash,
}

class CategoryBreakdownItem {
  final String categoryId;
  final String name;
  final String icon;
  final int totalSatang;
  final double percentage;

  const CategoryBreakdownItem({
    required this.categoryId,
    required this.name,
    required this.icon,
    required this.totalSatang,
    required this.percentage,
  });
}

class CashFlowSlice {
  final CashFlowSliceType type;
  final int amountSatang;
  final double percentage;

  const CashFlowSlice({
    required this.type,
    required this.amountSatang,
    required this.percentage,
  });
}

class ClassifiedPeriodTotals {
  final int livingIncomeSatang;
  final int accruedIncomeSatang;
  final int expenseSatang;
  final int investmentSatang;
  final int assetSaleProceedsSatang;
  final int dividendSatang;
  final int interestSatang;
  final Map<String, int> expenseByCat;
  final Map<String, int> incomeByCat;

  const ClassifiedPeriodTotals({
    required this.livingIncomeSatang,
    required this.accruedIncomeSatang,
    required this.expenseSatang,
    required this.investmentSatang,
    required this.assetSaleProceedsSatang,
    required this.dividendSatang,
    required this.interestSatang,
    required this.expenseByCat,
    required this.incomeByCat,
  });

  int get assetYieldSatang => dividendSatang + interestSatang;
  int get savingsSatang => livingIncomeSatang - expenseSatang;
  int get netInvestmentFlowSatang => assetSaleProceedsSatang - investmentSatang;
  int get remainingCashAfterInvestSatang =>
      max(0, livingIncomeSatang - expenseSatang - investmentSatang);

  double get savingsRatePercent => livingIncomeSatang > 0
      ? ((savingsSatang / livingIncomeSatang) * 100.0).clamp(-100.0, 100.0)
      : 0.0;
}

class PeriodReportData {
  final DateTime startDate;
  final DateTime endDate;
  final int incomeSatang; // Living / Operating Income
  final int livingIncomeSatang;
  final int accruedIncomeSatang;
  final int expenseSatang;
  final int investmentSatang;
  final int assetSaleProceedsSatang;
  final int assetYieldSatang;
  final int dividendSatang;
  final int interestSatang;
  final int realizedGainLossSatang;
  final int netInvestmentFlowSatang;
  final int savingsSatang;
  final int remainingCashAfterInvestSatang;
  final double savingsRatePercent;
  final double expenseRatioOfIncomePercent;
  final double investRatioOfIncomePercent;
  final List<CashFlowSlice> cashFlowSlices;
  final int? savingsMoMPercent;
  final int? incomeDeltaPercent;
  final int? expenseDeltaPercent;
  final int? savingsDeltaPercent;
  final Map<int, double> cumulativeExpensesByDay;
  final int daysInMonth;
  final List<CategoryBreakdownItem> expenseCategories;
  final List<CategoryBreakdownItem> incomeCategories;

  const PeriodReportData({
    required this.startDate,
    required this.endDate,
    required this.incomeSatang,
    required this.livingIncomeSatang,
    required this.accruedIncomeSatang,
    required this.expenseSatang,
    this.investmentSatang = 0,
    this.assetSaleProceedsSatang = 0,
    this.assetYieldSatang = 0,
    this.dividendSatang = 0,
    this.interestSatang = 0,
    this.realizedGainLossSatang = 0,
    this.netInvestmentFlowSatang = 0,
    required this.savingsSatang,
    this.remainingCashAfterInvestSatang = 0,
    required this.savingsRatePercent,
    this.expenseRatioOfIncomePercent = 0.0,
    this.investRatioOfIncomePercent = 0.0,
    this.cashFlowSlices = const [],
    required this.savingsMoMPercent,
    this.incomeDeltaPercent,
    this.expenseDeltaPercent,
    this.savingsDeltaPercent,
    required this.cumulativeExpensesByDay,
    required this.daysInMonth,
    required this.expenseCategories,
    required this.incomeCategories,
  });

  factory PeriodReportData.empty(DateTime pageDate) {
    final days = DateTime(pageDate.year, pageDate.month + 1, 0).day;
    return PeriodReportData(
      startDate: pageDate,
      endDate: pageDate,
      incomeSatang: 0,
      livingIncomeSatang: 0,
      accruedIncomeSatang: 0,
      expenseSatang: 0,
      savingsSatang: 0,
      savingsRatePercent: 0.0,
      savingsMoMPercent: null,
      cumulativeExpensesByDay: {1: 0, 8: 0, 15: 0, 22: 0, days: 0},
      daysInMonth: days,
      expenseCategories: const [],
      incomeCategories: const [],
    );
  }
}

class PeriodComparisonRow {
  final DateTime anchorDate;
  final DateTime startDate;
  final DateTime endDate;
  final String shortLabel;
  final String fullLabel;
  final int incomeSatang;
  final int expenseSatang;
  final int investmentSatang;
  final int savingsSatang;
  final double savingsRatePercent;
  final int assetYieldSatang;
  final bool isCurrent;
  final bool isNavigable;
  final int? incomeDeltaPercent;
  final int? expenseDeltaPercent;
  final int? savingsDeltaPercent;

  const PeriodComparisonRow({
    required this.anchorDate,
    required this.startDate,
    required this.endDate,
    required this.shortLabel,
    required this.fullLabel,
    required this.incomeSatang,
    required this.expenseSatang,
    required this.investmentSatang,
    required this.savingsSatang,
    required this.savingsRatePercent,
    required this.assetYieldSatang,
    required this.isCurrent,
    this.isNavigable = true,
    this.incomeDeltaPercent,
    this.expenseDeltaPercent,
    this.savingsDeltaPercent,
  });
}

class PeriodComparisonTableData {
  final ComparisonPreset preset;
  final List<PeriodComparisonRow> rows;
  final int avgIncomeSatang;
  final int avgExpenseSatang;
  final int avgInvestmentSatang;
  final int avgSavingsSatang;
  final double avgSavingsRatePercent;
  final int totalIncomeSatang;
  final int totalExpenseSatang;
  final int totalInvestmentSatang;
  final int totalSavingsSatang;

  const PeriodComparisonTableData({
    required this.preset,
    required this.rows,
    required this.avgIncomeSatang,
    required this.avgExpenseSatang,
    required this.avgInvestmentSatang,
    required this.avgSavingsSatang,
    required this.avgSavingsRatePercent,
    required this.totalIncomeSatang,
    required this.totalExpenseSatang,
    required this.totalInvestmentSatang,
    required this.totalSavingsSatang,
  });
}

class SummaryReportEngine {
  static const String _assetSaleCategoryId = 'cat-inc-0000-4000-8000-000000000099';
  static const String _yieldCategoryId = 'cat-inc-0000-4000-8000-000000000003';
  static const String _investBuyCategoryId = 'cat-exp-0000-4000-8000-000000000099';

  static const List<String> _thaiMonths = [
    'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน',
    'พฤษภาคม', 'มิถุนายน', 'กรกฎาคม', 'สิงหาคม',
    'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม',
  ];

  static const List<String> _thaiShortMonths = [
    'ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.',
    'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.',
    'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.',
  ];

  static ({DateTime start, DateTime end}) computeDateRange(
    ReportGranularity granularity,
    DateTime targetDate, {
    DateTimeRange? customRange,
  }) {
    final d = targetDate;
    switch (granularity) {
      case ReportGranularity.daily:
        final s = DateTime(d.year, d.month, d.day, 0, 0, 0);
        final e = DateTime(d.year, d.month, d.day, 23, 59, 59, 999);
        return (start: s, end: e);

      case ReportGranularity.weekly:
        final weekday = d.weekday;
        final monday = d.subtract(Duration(days: weekday - 1));
        final s = DateTime(monday.year, monday.month, monday.day, 0, 0, 0);
        final sunday = monday.add(const Duration(days: 6));
        final e = DateTime(sunday.year, sunday.month, sunday.day, 23, 59, 59, 999);
        return (start: s, end: e);

      case ReportGranularity.monthly:
        final s = DateTime(d.year, d.month, 1, 0, 0, 0);
        final days = DateTime(d.year, d.month + 1, 0).day;
        final e = DateTime(d.year, d.month, days, 23, 59, 59, 999);
        return (start: s, end: e);

      case ReportGranularity.quarterly:
        final q = ((d.month - 1) ~/ 3) + 1;
        final startMonth = (q - 1) * 3 + 1;
        final endMonth = startMonth + 2;
        final s = DateTime(d.year, startMonth, 1, 0, 0, 0);
        final days = DateTime(d.year, endMonth + 1, 0).day;
        final e = DateTime(d.year, endMonth, days, 23, 59, 59, 999);
        return (start: s, end: e);

      case ReportGranularity.yearly:
        final s = DateTime(d.year, 1, 1, 0, 0, 0);
        final e = DateTime(d.year, 12, 31, 23, 59, 59, 999);
        return (start: s, end: e);

      case ReportGranularity.all:
        final s = DateTime(2020, 1, 1, 0, 0, 0);
        final e = DateTime(2050, 12, 31, 23, 59, 59, 999);
        return (start: s, end: e);

      case ReportGranularity.custom:
        final rawStart = customRange?.start ?? DateTime(d.year, d.month, 1);
        final rawEnd = customRange?.end ?? d;
        final s = DateTime(rawStart.year, rawStart.month, rawStart.day, 0, 0, 0);
        final e = DateTime(rawEnd.year, rawEnd.month, rawEnd.day, 23, 59, 59, 999);
        return (start: s, end: e);
    }
  }

  static DateTime stepDate(ReportGranularity granularity, DateTime baseDate, int offset) {
    switch (granularity) {
      case ReportGranularity.daily:
        return DateTime(baseDate.year, baseDate.month, baseDate.day + offset);
      case ReportGranularity.weekly:
        return DateTime(baseDate.year, baseDate.month, baseDate.day + (offset * 7));
      case ReportGranularity.monthly:
        return DateTime(baseDate.year, baseDate.month + offset, 1);
      case ReportGranularity.quarterly:
        return DateTime(baseDate.year, baseDate.month + (offset * 3), 1);
      case ReportGranularity.yearly:
        return DateTime(baseDate.year + offset, 1, 1);
      case ReportGranularity.all:
      case ReportGranularity.custom:
        return baseDate;
    }
  }

  static List<ComparisonPreset> presetsForGranularity(ReportGranularity granularity) {
    switch (granularity) {
      case ReportGranularity.daily:
        return const [ComparisonPreset.last7, ComparisonPreset.last14];
      case ReportGranularity.weekly:
        return const [ComparisonPreset.last4, ComparisonPreset.last8];
      case ReportGranularity.monthly:
        return const [
          ComparisonPreset.last3,
          ComparisonPreset.last6,
          ComparisonPreset.last12,
          ComparisonPreset.yoy,
        ];
      case ReportGranularity.quarterly:
        return const [ComparisonPreset.last4, ComparisonPreset.last8];
      case ReportGranularity.yearly:
      case ReportGranularity.all:
        return const [ComparisonPreset.last3, ComparisonPreset.last5];
      case ReportGranularity.custom:
        return const [ComparisonPreset.customCompare];
    }
  }

  static ComparisonPreset defaultPresetForGranularity(ReportGranularity granularity) {
    switch (granularity) {
      case ReportGranularity.daily:
        return ComparisonPreset.last7;
      case ReportGranularity.weekly:
        return ComparisonPreset.last4;
      case ReportGranularity.monthly:
        return ComparisonPreset.last6;
      case ReportGranularity.quarterly:
        return ComparisonPreset.last4;
      case ReportGranularity.yearly:
      case ReportGranularity.all:
        return ComparisonPreset.last3;
      case ReportGranularity.custom:
        return ComparisonPreset.customCompare;
    }
  }

  static String formatPeriodTitle(
    ReportGranularity granularity,
    DateTime targetDate, {
    required bool isThai,
    DateTimeRange? customRange,
  }) {
    final d = targetDate;
    switch (granularity) {
      case ReportGranularity.daily:
        final m = isThai ? _thaiShortMonths[d.month - 1] : DateFormat('MMM').format(d);
        return '${d.day} $m ${d.year}';

      case ReportGranularity.weekly:
        final range = computeDateRange(granularity, d);
        final s = range.start;
        final e = range.end;
        final sm = isThai ? _thaiShortMonths[s.month - 1] : DateFormat('MMM').format(s);
        final em = isThai ? _thaiShortMonths[e.month - 1] : DateFormat('MMM').format(e);
        if (s.year == e.year && s.month == e.month) {
          return '${s.day}-${e.day} $em ${e.year}';
        }
        return '${s.day} $sm - ${e.day} $em ${e.year}';

      case ReportGranularity.monthly:
        final m = isThai ? _thaiMonths[d.month - 1] : DateFormat('MMMM').format(d);
        return '$m ${d.year}';

      case ReportGranularity.quarterly:
        final q = ((d.month - 1) ~/ 3) + 1;
        return 'Q$q ${d.year}';

      case ReportGranularity.yearly:
        return isThai ? 'ปี ${d.year}' : 'Year ${d.year}';

      case ReportGranularity.all:
        return isThai ? 'ข้อมูลทั้งหมด (All Time)' : 'All Time History';

      case ReportGranularity.custom:
        final range = computeDateRange(granularity, d, customRange: customRange);
        final s = range.start;
        final e = range.end;
        final sm = isThai ? _thaiShortMonths[s.month - 1] : DateFormat('MMM').format(s);
        final em = isThai ? _thaiShortMonths[e.month - 1] : DateFormat('MMM').format(e);
        return '${s.day} $sm ${s.year} - ${e.day} $em ${e.year}';
    }
  }

  static String formatShortPeriodLabel(
    ReportGranularity granularity,
    DateTime targetDate, {
    required bool isThai,
    DateTimeRange? customRange,
  }) {
    final d = targetDate;
    final yy = (d.year % 100).toString().padLeft(2, '0');
    switch (granularity) {
      case ReportGranularity.daily:
        final m = isThai ? _thaiShortMonths[d.month - 1] : DateFormat('MMM').format(d);
        return '${d.day} $m';

      case ReportGranularity.weekly:
        final range = computeDateRange(granularity, d);
        final s = range.start;
        final e = range.end;
        final sm = isThai ? _thaiShortMonths[s.month - 1] : DateFormat('MMM').format(s);
        final em = isThai ? _thaiShortMonths[e.month - 1] : DateFormat('MMM').format(e);
        return s.month == e.month ? '${s.day}-${e.day} $em' : '${s.day}$sm-${e.day}$em';

      case ReportGranularity.monthly:
        final m = isThai ? _thaiShortMonths[d.month - 1] : DateFormat('MMM').format(d);
        return '$m $yy';

      case ReportGranularity.quarterly:
        final q = ((d.month - 1) ~/ 3) + 1;
        return 'Q$q $yy';

      case ReportGranularity.yearly:
      case ReportGranularity.all:
        return '${d.year}';

      case ReportGranularity.custom:
        final range = computeDateRange(granularity, d, customRange: customRange);
        final s = range.start;
        final e = range.end;
        final sm = isThai ? _thaiShortMonths[s.month - 1] : DateFormat('MMM').format(s);
        final em = isThai ? _thaiShortMonths[e.month - 1] : DateFormat('MMM').format(e);
        return '${s.day}$sm-${e.day}$em';
    }
  }

  static String formatCompactBaht(int satang, {bool showSign = false}) {
    if (satang == 0) return '฿0';
    final isNeg = satang < 0;
    final absSatang = satang.abs();
    final prefix = isNeg ? '-' : (showSign ? '+' : '');

    if (absSatang >= 100000000) {
      // >= 1,000,000 THB
      final tenths = (absSatang * 100) ~/ 100000000;
      final whole = tenths ~/ 100;
      final frac = tenths % 100;
      final formatted = frac == 0
          ? '$whole'
          : (frac % 10 == 0 ? '$whole.${frac ~/ 10}' : '$whole.${frac.toString().padLeft(2, '0')}');
      return '$prefix฿${formatted}M';
    }
    if (absSatang >= 100000) {
      // >= 1,000 THB -> format in k with up to 1 decimal place
      final roundedTenths = (absSatang + 5000) ~/ 10000; // tenths of k
      final whole = roundedTenths ~/ 10;
      final frac = roundedTenths % 10;
      final formatted = frac == 0 ? '$whole' : '$whole.$frac';
      return '$prefix฿${formatted}k';
    }
    final wholeBaht = (absSatang + 50) ~/ 100;
    final numStr = NumberFormat('#,##0').format(wholeBaht);
    return '$prefix฿$numStr';
  }

  static String formatWholeBaht(int satang, {bool showSign = false}) {
    if (satang == 0) return '฿0';
    final isNeg = satang < 0;
    final prefix = isNeg ? '-' : (showSign ? '+' : '');
    final wholeBaht = (satang.abs() + 50) ~/ 100;
    final numStr = NumberFormat('#,##0', 'en_US').format(wholeBaht);
    return '$prefix฿$numStr';
  }

  static int? computeDeltaPercent(int currentSatang, int previousSatang) {
    if (previousSatang == 0) return null;
    return (((currentSatang - previousSatang) / previousSatang.abs()) * 100.0).round();
  }

  static List<CashFlowSlice> computeCashFlowSlices({
    required int livingIncomeSatang,
    required int expenseSatang,
    required int investmentSatang,
  }) {
    final totalOutflow = expenseSatang + investmentSatang;
    final remainingCash = max(0, livingIncomeSatang - totalOutflow);

    if (livingIncomeSatang > 0 && totalOutflow <= livingIncomeSatang) {
      final denom = livingIncomeSatang;
      final slices = <CashFlowSlice>[];
      if (expenseSatang > 0) {
        slices.add(CashFlowSlice(
          type: CashFlowSliceType.expense,
          amountSatang: expenseSatang,
          percentage: (expenseSatang / denom) * 100.0,
        ));
      }
      if (investmentSatang > 0) {
        slices.add(CashFlowSlice(
          type: CashFlowSliceType.investment,
          amountSatang: investmentSatang,
          percentage: (investmentSatang / denom) * 100.0,
        ));
      }
      if (remainingCash > 0) {
        slices.add(CashFlowSlice(
          type: CashFlowSliceType.remainingCash,
          amountSatang: remainingCash,
          percentage: (remainingCash / denom) * 100.0,
        ));
      }
      return slices;
    }

    if (totalOutflow > 0) {
      final slices = <CashFlowSlice>[];
      if (expenseSatang > 0) {
        slices.add(CashFlowSlice(
          type: CashFlowSliceType.expense,
          amountSatang: expenseSatang,
          percentage: (expenseSatang / totalOutflow) * 100.0,
        ));
      }
      if (investmentSatang > 0) {
        slices.add(CashFlowSlice(
          type: CashFlowSliceType.investment,
          amountSatang: investmentSatang,
          percentage: (investmentSatang / totalOutflow) * 100.0,
        ));
      }
      return slices;
    }

    return const [];
  }

  static bool isInvestmentBuy(Transaction t) {
    return t.transactionType == 'invest_buy' ||
        (t.tag != null && t.tag!.startsWith('investment_buy:')) ||
        t.categoryId == _investBuyCategoryId;
  }

  static ClassifiedPeriodTotals classifyTransactions(
    List<Transaction> txs, {
    Set<String>? allowedExpenseCategoryIds,
  }) {
    int livingIncomeSatang = 0;
    int accruedIncomeSatang = 0;
    int expenseSatang = 0;
    int investmentSatang = 0;
    int assetSaleProceedsSatang = 0;
    int dividendSatang = 0;
    int interestSatang = 0;

    final Map<String, int> expenseByCat = {};
    final Map<String, int> incomeByCat = {};

    for (final t in txs) {
      if (t.transactionType == 'income') {
        final isAssetSale =
            (t.tag != null && t.tag!.startsWith('investment_sell:')) ||
                t.categoryId == _assetSaleCategoryId;
        final isYield = t.categoryId == _yieldCategoryId ||
            (t.tag != null &&
                (t.tag!.startsWith('dividend:') || t.tag!.startsWith('interest:')));

        if (isAssetSale) {
          if (t.isCleared) {
            assetSaleProceedsSatang += t.amountThbSatang;
          }
        } else if (isYield) {
          if (t.isCleared) {
            final noteLower = (t.note ?? '').toLowerCase();
            final tagLower = (t.tag ?? '').toLowerCase();
            if (tagLower.startsWith('dividend:') ||
                noteLower.contains('dividend') ||
                noteLower.contains('ปันผล')) {
              dividendSatang += t.amountThbSatang;
            } else {
              interestSatang += t.amountThbSatang;
            }
          }
        } else {
          if (t.isCleared) {
            livingIncomeSatang += t.amountThbSatang;
            final catId = t.categoryId ?? 'uncategorized';
            incomeByCat[catId] = (incomeByCat[catId] ?? 0) + t.amountThbSatang;
          } else {
            accruedIncomeSatang += t.amountThbSatang;
          }
        }
      } else if (t.transactionType == 'expense' || t.transactionType == 'invest_buy') {
        final cost = t.amountThbSatang + t.feeThbSatang;
        if (isInvestmentBuy(t)) {
          investmentSatang += cost;
        } else {
          final catId = t.categoryId ?? 'uncategorized';
          if (allowedExpenseCategoryIds == null || allowedExpenseCategoryIds.contains(catId)) {
            expenseSatang += cost;
            expenseByCat[catId] = (expenseByCat[catId] ?? 0) + cost;
          }
        }
      }
    }

    return ClassifiedPeriodTotals(
      livingIncomeSatang: livingIncomeSatang,
      accruedIncomeSatang: accruedIncomeSatang,
      expenseSatang: expenseSatang,
      investmentSatang: investmentSatang,
      assetSaleProceedsSatang: assetSaleProceedsSatang,
      dividendSatang: dividendSatang,
      interestSatang: interestSatang,
      expenseByCat: expenseByCat,
      incomeByCat: incomeByCat,
    );
  }

  static Future<PeriodReportData> loadPeriodReport({
    required TransactionsDao transactionsDao,
    required CategoriesDao categoriesDao,
    required InvestmentsDao investmentsDao,
    required ReportGranularity granularity,
    required DateTime targetDate,
    required bool isCashBasis,
    required bool isThai,
    required String uncategorizedLabel,
    DateTimeRange? customRange,
  }) async {
    final range = computeDateRange(granularity, targetDate, customRange: customRange);
    final start = range.start;
    final end = range.end;

    final targetWorkPeriod = granularity == ReportGranularity.monthly
        ? '${start.year}-${start.month.toString().padLeft(2, '0')}'
        : null;

    final currentTxsFuture = transactionsDao.getTransactionsForSummary(
      startDate: start,
      endDate: end,
      targetWorkPeriod: targetWorkPeriod,
      isCashBasis: isCashBasis,
    );
    final categoriesFuture = categoriesDao.getAllCategories();
    final realizedFuture = investmentsDao.getRealizedGainLossForPeriod(start, end);

    Future<List<Transaction>>? prevTxsFuture;
    if (granularity != ReportGranularity.all) {
      ({DateTime start, DateTime end}) prevRange;
      String? prevWorkPeriod;
      if (granularity == ReportGranularity.custom) {
        final spanDays = max(1, end.difference(start).inDays + 1);
        final prevEndDay = DateTime(start.year, start.month, start.day - 1);
        final prevStartDay = DateTime(
          prevEndDay.year,
          prevEndDay.month,
          prevEndDay.day - (spanDays - 1),
        );
        prevRange = (
          start: DateTime(prevStartDay.year, prevStartDay.month, prevStartDay.day, 0, 0, 0),
          end: DateTime(prevEndDay.year, prevEndDay.month, prevEndDay.day, 23, 59, 59, 999),
        );
      } else {
        final prevAnchor = stepDate(granularity, targetDate, -1);
        prevRange = computeDateRange(granularity, prevAnchor);
        if (granularity == ReportGranularity.monthly) {
          prevWorkPeriod =
              '${prevRange.start.year}-${prevRange.start.month.toString().padLeft(2, '0')}';
        }
      }
      prevTxsFuture = transactionsDao.getTransactionsForSummary(
        startDate: prevRange.start,
        endDate: prevRange.end,
        targetWorkPeriod: prevWorkPeriod,
        isCashBasis: isCashBasis,
      );
    }

    final currentTxs = await currentTxsFuture;
    final allCats = await categoriesFuture;
    final realizedSummary = await realizedFuture;
    final prevTxs = prevTxsFuture != null ? await prevTxsFuture : null;

    final totals = classifyTransactions(currentTxs);
    final catMap = {for (final c in allCats) c.id: c};

    int? incomeDeltaPercent;
    int? expenseDeltaPercent;
    int? savingsDeltaPercent;
    if (prevTxs != null) {
      final prevTotals = classifyTransactions(prevTxs);
      incomeDeltaPercent =
          computeDeltaPercent(totals.livingIncomeSatang, prevTotals.livingIncomeSatang);
      expenseDeltaPercent = computeDeltaPercent(totals.expenseSatang, prevTotals.expenseSatang);
      savingsDeltaPercent = computeDeltaPercent(totals.savingsSatang, prevTotals.savingsSatang);
    }

    final daysInMonth = DateTime(targetDate.year, targetDate.month + 1, 0).day;
    final Map<int, int> dailyExpenseSatang = {};
    for (final t in currentTxs) {
      if (t.transactionType == 'expense' && !isInvestmentBuy(t)) {
        final day = t.transactionDate.day.clamp(1, daysInMonth);
        dailyExpenseSatang[day] =
            (dailyExpenseSatang[day] ?? 0) + t.amountThbSatang + t.feeThbSatang;
      }
    }
    final Map<int, double> cumulativeExpensesByDay = {};
    int runningSatang = 0;
    for (int day = 1; day <= daysInMonth; day++) {
      runningSatang += dailyExpenseSatang[day] ?? 0;
      cumulativeExpensesByDay[day] = runningSatang / 100.0;
    }

    final expenseCategories = <CategoryBreakdownItem>[];
    totals.expenseByCat.forEach((catId, satang) {
      final cat = catMap[catId];
      final name = cat != null ? (isThai ? cat.nameTh : cat.nameEn) : uncategorizedLabel;
      final icon = cat?.icon ?? 'receipt_long';
      final pct = totals.expenseSatang > 0 ? (satang / totals.expenseSatang) * 100.0 : 0.0;
      expenseCategories.add(CategoryBreakdownItem(
        categoryId: catId,
        name: name,
        icon: icon,
        totalSatang: satang,
        percentage: pct,
      ));
    });
    expenseCategories.sort((a, b) => b.totalSatang.compareTo(a.totalSatang));

    final incomeCategories = <CategoryBreakdownItem>[];
    totals.incomeByCat.forEach((catId, satang) {
      final cat = catMap[catId];
      final name = cat != null ? (isThai ? cat.nameTh : cat.nameEn) : uncategorizedLabel;
      final icon = cat?.icon ?? 'account_balance_wallet';
      final pct =
          totals.livingIncomeSatang > 0 ? (satang / totals.livingIncomeSatang) * 100.0 : 0.0;
      incomeCategories.add(CategoryBreakdownItem(
        categoryId: catId,
        name: name,
        icon: icon,
        totalSatang: satang,
        percentage: pct,
      ));
    });
    incomeCategories.sort((a, b) => b.totalSatang.compareTo(a.totalSatang));

    final cashFlowSlices = computeCashFlowSlices(
      livingIncomeSatang: totals.livingIncomeSatang,
      expenseSatang: totals.expenseSatang,
      investmentSatang: totals.investmentSatang,
    );

    final denom = totals.livingIncomeSatang > 0
        ? totals.livingIncomeSatang
        : (totals.expenseSatang + totals.investmentSatang);
    final expenseRatio = denom > 0 ? (totals.expenseSatang / denom) * 100.0 : 0.0;
    final investRatio = denom > 0 ? (totals.investmentSatang / denom) * 100.0 : 0.0;

    return PeriodReportData(
      startDate: start,
      endDate: end,
      incomeSatang: totals.livingIncomeSatang,
      livingIncomeSatang: totals.livingIncomeSatang,
      accruedIncomeSatang: totals.accruedIncomeSatang,
      expenseSatang: totals.expenseSatang,
      investmentSatang: totals.investmentSatang,
      assetSaleProceedsSatang: totals.assetSaleProceedsSatang,
      assetYieldSatang: totals.assetYieldSatang,
      dividendSatang: totals.dividendSatang,
      interestSatang: totals.interestSatang,
      realizedGainLossSatang: realizedSummary.totalRealizedGainLossThbSatang,
      netInvestmentFlowSatang: totals.netInvestmentFlowSatang,
      savingsSatang: totals.savingsSatang,
      remainingCashAfterInvestSatang: totals.remainingCashAfterInvestSatang,
      savingsRatePercent: totals.savingsRatePercent,
      expenseRatioOfIncomePercent: expenseRatio,
      investRatioOfIncomePercent: investRatio,
      cashFlowSlices: cashFlowSlices,
      savingsMoMPercent: savingsDeltaPercent,
      incomeDeltaPercent: incomeDeltaPercent,
      expenseDeltaPercent: expenseDeltaPercent,
      savingsDeltaPercent: savingsDeltaPercent,
      cumulativeExpensesByDay: cumulativeExpensesByDay,
      daysInMonth: daysInMonth,
      expenseCategories: expenseCategories,
      incomeCategories: incomeCategories,
    );
  }

  static Future<PeriodComparisonTableData> loadComparisonTable({
    required TransactionsDao transactionsDao,
    required ReportGranularity granularity,
    required ComparisonPreset preset,
    required DateTime anchorDate,
    required bool isCashBasis,
    required bool isThai,
    DateTimeRange? customRange,
    String? customPrevLabel,
    String? customYoYLabel,
    Set<String>? allowedExpenseCategoryIds,
  }) async {
    final specs = _buildComparisonSpecs(
      granularity: granularity,
      preset: preset,
      anchorDate: anchorDate,
      isThai: isThai,
      customRange: customRange,
      customPrevLabel: customPrevLabel,
      customYoYLabel: customYoYLabel,
    );

    final futures = specs.map((spec) {
      return transactionsDao.getTransactionsForSummary(
        startDate: spec.startDate,
        endDate: spec.endDate,
        targetWorkPeriod: spec.targetWorkPeriod,
        isCashBasis: isCashBasis,
      );
    }).toList();

    final txLists = await Future.wait(futures);
    final classified = txLists
        .map((txs) => classifyTransactions(
              txs,
              allowedExpenseCategoryIds: allowedExpenseCategoryIds,
            ))
        .toList();

    final rows = <PeriodComparisonRow>[];
    int totalIncome = 0;
    int totalExpense = 0;
    int totalInvest = 0;
    int totalSavings = 0;

    for (int i = 0; i < specs.length; i++) {
      final spec = specs[i];
      final cur = classified[i];
      final prev = (i + 1 < classified.length) ? classified[i + 1] : null;

      totalIncome += cur.livingIncomeSatang;
      totalExpense += cur.expenseSatang;
      totalInvest += cur.investmentSatang;
      totalSavings += cur.savingsSatang;

      rows.add(PeriodComparisonRow(
        anchorDate: spec.anchorDate,
        startDate: spec.startDate,
        endDate: spec.endDate,
        shortLabel: spec.shortLabel,
        fullLabel: spec.fullLabel,
        incomeSatang: cur.livingIncomeSatang,
        expenseSatang: cur.expenseSatang,
        investmentSatang: cur.investmentSatang,
        savingsSatang: cur.savingsSatang,
        savingsRatePercent: cur.savingsRatePercent,
        assetYieldSatang: cur.assetYieldSatang,
        isCurrent: i == 0,
        isNavigable: spec.isNavigable,
        incomeDeltaPercent:
            prev != null ? computeDeltaPercent(cur.livingIncomeSatang, prev.livingIncomeSatang) : null,
        expenseDeltaPercent:
            prev != null ? computeDeltaPercent(cur.expenseSatang, prev.expenseSatang) : null,
        savingsDeltaPercent:
            prev != null ? computeDeltaPercent(cur.savingsSatang, prev.savingsSatang) : null,
      ));
    }

    final count = rows.isNotEmpty ? rows.length : 1;
    final avgIncome = totalIncome ~/ count;
    final avgExpense = totalExpense ~/ count;
    final avgInvest = totalInvest ~/ count;
    final avgSavings = totalSavings ~/ count;
    final avgSavingsRate =
        totalIncome > 0 ? ((totalSavings / totalIncome) * 100.0).clamp(-100.0, 100.0) : 0.0;

    return PeriodComparisonTableData(
      preset: preset,
      rows: rows,
      avgIncomeSatang: avgIncome,
      avgExpenseSatang: avgExpense,
      avgInvestmentSatang: avgInvest,
      avgSavingsSatang: avgSavings,
      avgSavingsRatePercent: avgSavingsRate,
      totalIncomeSatang: totalIncome,
      totalExpenseSatang: totalExpense,
      totalInvestmentSatang: totalInvest,
      totalSavingsSatang: totalSavings,
    );
  }

  static List<_ComparisonPeriodSpec> _buildComparisonSpecs({
    required ReportGranularity granularity,
    required ComparisonPreset preset,
    required DateTime anchorDate,
    required bool isThai,
    DateTimeRange? customRange,
    String? customPrevLabel,
    String? customYoYLabel,
  }) {
    if (granularity == ReportGranularity.custom) {
      final curRange = computeDateRange(ReportGranularity.custom, anchorDate, customRange: customRange);
      final spanDays = max(1, curRange.end.difference(curRange.start).inDays + 1);
      final prevEnd = DateTime(curRange.start.year, curRange.start.month, curRange.start.day - 1, 23, 59, 59, 999);
      final prevStartDay = DateTime(prevEnd.year, prevEnd.month, prevEnd.day - (spanDays - 1));
      final prevStart = DateTime(prevStartDay.year, prevStartDay.month, prevStartDay.day, 0, 0, 0);

      final yoyStart = DateTime(curRange.start.year - 1, curRange.start.month, curRange.start.day, 0, 0, 0);
      final yoyEnd = DateTime(curRange.end.year - 1, curRange.end.month, curRange.end.day, 23, 59, 59, 999);

      return [
        _ComparisonPeriodSpec(
          anchorDate: curRange.start,
          startDate: curRange.start,
          endDate: curRange.end,
          shortLabel: formatShortPeriodLabel(
            ReportGranularity.custom,
            anchorDate,
            isThai: isThai,
            customRange: customRange,
          ),
          fullLabel: formatPeriodTitle(
            ReportGranularity.custom,
            anchorDate,
            isThai: isThai,
            customRange: customRange,
          ),
          isNavigable: false,
        ),
        _ComparisonPeriodSpec(
          anchorDate: prevStart,
          startDate: prevStart,
          endDate: prevEnd,
          shortLabel: customPrevLabel ?? (isThai ? 'ช่วงก่อน' : 'Prev'),
          fullLabel: formatPeriodTitle(
            ReportGranularity.custom,
            prevStart,
            isThai: isThai,
            customRange: DateTimeRange(start: prevStart, end: prevEnd),
          ),
          isNavigable: false,
        ),
        _ComparisonPeriodSpec(
          anchorDate: yoyStart,
          startDate: yoyStart,
          endDate: yoyEnd,
          shortLabel: customYoYLabel ?? (isThai ? 'ปีก่อน' : 'Last Yr'),
          fullLabel: formatPeriodTitle(
            ReportGranularity.custom,
            yoyStart,
            isThai: isThai,
            customRange: DateTimeRange(start: yoyStart, end: yoyEnd),
          ),
          isNavigable: false,
        ),
      ];
    }

    if (granularity == ReportGranularity.monthly && preset == ComparisonPreset.yoy) {
      return List.generate(4, (i) {
        final d = DateTime(anchorDate.year - i, anchorDate.month, 1);
        final r = computeDateRange(ReportGranularity.monthly, d);
        return _ComparisonPeriodSpec(
          anchorDate: d,
          startDate: r.start,
          endDate: r.end,
          shortLabel: formatShortPeriodLabel(ReportGranularity.monthly, d, isThai: isThai),
          fullLabel: formatPeriodTitle(ReportGranularity.monthly, d, isThai: isThai),
          targetWorkPeriod: '${d.year}-${d.month.toString().padLeft(2, '0')}',
          isNavigable: true,
        );
      });
    }

    final effectiveGranularity =
        granularity == ReportGranularity.all ? ReportGranularity.yearly : granularity;
    final effectiveAnchor =
        granularity == ReportGranularity.all ? DateTime(DateTime.now().year, 1, 1) : anchorDate;

    final int count;
    switch (preset) {
      case ComparisonPreset.last3:
        count = 3;
        break;
      case ComparisonPreset.last4:
        count = 4;
        break;
      case ComparisonPreset.last5:
        count = 5;
        break;
      case ComparisonPreset.last6:
        count = 6;
        break;
      case ComparisonPreset.last7:
        count = 7;
        break;
      case ComparisonPreset.last8:
        count = 8;
        break;
      case ComparisonPreset.last12:
        count = 12;
        break;
      case ComparisonPreset.last14:
        count = 14;
        break;
      case ComparisonPreset.yoy:
      case ComparisonPreset.customCompare:
        count = 4;
        break;
    }

    return List.generate(count, (i) {
      final d = stepDate(effectiveGranularity, effectiveAnchor, -i);
      final r = computeDateRange(effectiveGranularity, d);
      final wp = effectiveGranularity == ReportGranularity.monthly
          ? '${d.year}-${d.month.toString().padLeft(2, '0')}'
          : null;
      return _ComparisonPeriodSpec(
        anchorDate: d,
        startDate: r.start,
        endDate: r.end,
        shortLabel: formatShortPeriodLabel(effectiveGranularity, d, isThai: isThai),
        fullLabel: formatPeriodTitle(effectiveGranularity, d, isThai: isThai),
        targetWorkPeriod: wp,
        isNavigable: granularity != ReportGranularity.all,
      );
    });
  }
}

class _ComparisonPeriodSpec {
  final DateTime anchorDate;
  final DateTime startDate;
  final DateTime endDate;
  final String shortLabel;
  final String fullLabel;
  final String? targetWorkPeriod;
  final bool isNavigable;

  const _ComparisonPeriodSpec({
    required this.anchorDate,
    required this.startDate,
    required this.endDate,
    required this.shortLabel,
    required this.fullLabel,
    this.targetWorkPeriod,
    this.isNavigable = true,
  });
}
