import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/category_color_helper.dart';
import '../../../../core/widgets/category_icon_helper.dart';
import '../../../../core/widgets/category_name_helper.dart';
import '../../../../l10n/app_localizations.dart';
import '../../transactions/presentation/edit_transaction_dialog.dart';
import '../../investments/domain/investment_tx_helper.dart';
import '../../investments/presentation/investment_linked_tx_dialog.dart';
import '../../transactions/presentation/quick_add_screen.dart';
import '../domain/spending_calendar_engine.dart';

/// Daily Spending Calendar screen displaying a monthly 7-column heat-map grid,
/// No-Spend Day counter, Fix Cost filter, and per-day transaction drill-down.
///
/// Adapts between single-column vertical layout on mobile (OPPO Find X9) and
/// side-by-side 2-column layout on Windows PC / Tablet.
class SpendingCalendarScreen extends ConsumerStatefulWidget {
  final DateTime? initialMonth;

  const SpendingCalendarScreen({super.key, this.initialMonth});

  @override
  ConsumerState<SpendingCalendarScreen> createState() =>
      _SpendingCalendarScreenState();
}

class _SpendingCalendarScreenState
    extends ConsumerState<SpendingCalendarScreen> {
  late int _year;
  late int _month;
  late int _selectedDay;
  bool _excludeFixCost = false;

  SpendingCalendarMonthData? _monthData;
  Map<String, Category> _categoriesMap = {};
  Map<String, Account> _accountsMap = {};
  bool _isLoading = true;
  String? _loadError;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    final base = widget.initialMonth ?? DateTime.now();
    _year = base.year;
    _month = base.month;
    final now = DateTime.now();
    if (_year == now.year && _month == now.month) {
      _selectedDay = now.day;
    } else {
      _selectedDay = 1;
    }
    _loadData();
  }

  Future<void> _loadData() async {
    final gen = ++_loadGeneration;
    if (_monthData == null) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }

    try {
      final dbAccounts = await ref.read(accountsDaoProvider).getAllAccounts();
      final dbCategories =
          await ref.read(categoriesDaoProvider).getAllCategories();
      final monthData = await SpendingCalendarEngine.loadMonthData(
        transactionsDao: ref.read(transactionsDaoProvider),
        categoriesDao: ref.read(categoriesDaoProvider),
        budgetsDao: ref.read(budgetsDaoProvider),
        year: _year,
        month: _month,
        excludeFixCost: _excludeFixCost,
      );

      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _accountsMap = {for (final a in dbAccounts) a.id: a};
        _categoriesMap = {for (final c in dbCategories) c.id: c};
        _monthData = monthData;
        if (_selectedDay > monthData.daysInMonth) {
          _selectedDay = monthData.daysInMonth;
        }
        _loadError = null;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _loadError = e.toString();
        _isLoading = false;
      });
    }
  }

  void _stepMonth(int delta) {
    final next = DateTime(_year, _month + delta, 1);
    final now = DateTime.now();
    setState(() {
      _year = next.year;
      _month = next.month;
      if (_year == now.year && _month == now.month) {
        _selectedDay = now.day;
      } else {
        _selectedDay = 1;
      }
    });
    _loadData();
  }

  void _jumpToToday() {
    final now = DateTime.now();
    setState(() {
      _year = now.year;
      _month = now.month;
      _selectedDay = now.day;
    });
    _loadData();
  }

  Future<void> _openQuickAddForSelectedDay() async {
    final now = DateTime.now();
    final targetDate = DateTime(
      _year,
      _month,
      _selectedDay,
      now.hour,
      now.minute,
    );

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuickAddScreen(
          initialType: 'expense',
          isModal: true,
          initialDate: targetDate,
          onTransactionSaved: () {
            ref.read(transactionsVersionProvider.notifier).state++;
          },
        ),
      ),
    );
    if (mounted) {
      _loadData();
    }
  }

  Future<void> _openEditTransaction(Transaction tx) async {
    if (InvestmentTxHelper.isInvestmentLinked(tx)) {
      await showInvestmentLinkedTxDialog(
        context,
        tx,
        onReturnedFromPortfolio: () {
          if (mounted) {
            ref.read(transactionsVersionProvider.notifier).state++;
            _loadData();
          }
        },
      );
      return;
    }
    final changed = await EditTransactionDialog.show(context, tx);
    if (changed == true && mounted) {
      ref.read(transactionsVersionProvider.notifier).state++;
      _loadData();
    }
  }

  bool get _isViewingCurrentMonth {
    final now = DateTime.now();
    return _year == now.year && _month == now.month;
  }

  String _formatMonthTitle(bool isThai) {
    final dt = DateTime(_year, _month, 1);
    final monthName = DateFormat.MMMM(isThai ? 'th' : 'en').format(dt);
    return '$monthName $_year'; // Always CE year per project rules
  }

  String _formatSelectedDateHeader(bool isThai) {
    final dt = DateTime(_year, _month, _selectedDay);
    final weekday = DateFormat.E(isThai ? 'th' : 'en').format(dt);
    final monthName = DateFormat.MMM(isThai ? 'th' : 'en').format(dt);
    return '$weekday $_selectedDay $monthName $_year';
  }

  Color _heatCellBackground(
    BuildContext context, {
    required int heatLevel,
    required bool isSelected,
  }) {
    final isDark = VaultTheme.isDark(context);
    final neg = VaultTheme.negative(context);
    switch (heatLevel) {
      case 1:
        return neg.withValues(alpha: isDark ? 0.16 : 0.09);
      case 2:
        return neg.withValues(alpha: isDark ? 0.28 : 0.17);
      case 3:
        return neg.withValues(alpha: isDark ? 0.42 : 0.28);
      case 4:
        return neg.withValues(alpha: isDark ? 0.56 : 0.40);
      default:
        return isSelected
            ? VaultTheme.accent(context).withValues(alpha: isDark ? 0.16 : 0.08)
            : VaultTheme.surface(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(transactionsVersionProvider, (prev, next) {
      if (prev != next && mounted) {
        _loadData();
      }
    });

    final l10n = AppLocalizations.of(context)!;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final border = VaultTheme.border(context);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.surface(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          l10n.spendingCalendarTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (!_isViewingCurrentMonth)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: TextButton(
                key: const Key('spending_calendar_today_btn'),
                onPressed: _jumpToToday,
                child: Text(
                  l10n.spendingCalendarTodayChip,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontWeight: FontWeight.w700,
                    color: VaultTheme.accent(context),
                  ),
                ),
              ),
            ),
          IconButton(
            icon: Icon(
              Icons.add_circle_outline_rounded,
              color: VaultTheme.accent(context),
              size: 22,
            ),
            tooltip: l10n.spendingCalendarAddOnDay,
            onPressed: _openQuickAddForSelectedDay,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 0.75,
            color: border,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading && _monthData == null
            ? Center(
                child: CircularProgressIndicator(
                  color: VaultTheme.accent(context),
                ),
              )
            : _monthData == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 44,
                            color: VaultTheme.negative(context),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _loadError != null && _loadError!.isNotEmpty
                                ? (isThai
                                    ? 'โหลดข้อมูลปฏิทินไม่สำเร็จ'
                                    : 'Failed to load calendar data')
                                : (isThai ? 'ไม่พบข้อมูล' : 'No data available'),
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontWeight: FontWeight.w600,
                              color: VaultTheme.primaryText(context),
                            ),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: _loadData,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: Text(isThai ? 'ลองใหม่' : 'Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 840;
                      final data = _monthData!;

                  if (isWide) {
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 6,
                                child: SingleChildScrollView(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildMonthNavigatorAndFilter(
                                        context,
                                        l10n,
                                        isThai,
                                        data,
                                      ),
                                      const SizedBox(height: 12),
                                      _buildSummaryStrip(context, l10n, data),
                                      const SizedBox(height: 12),
                                      _buildCalendarCard(
                                        context,
                                        l10n,
                                        isThai,
                                        data,
                                        cellHeight: 62,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                flex: 5,
                                child: _buildSelectedDayPanel(
                                  context,
                                  l10n,
                                  isThai,
                                  data,
                                  isWidePanel: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  return RefreshIndicator(
                    color: VaultTheme.accent(context),
                    backgroundColor: VaultTheme.surface(context),
                    onRefresh: _loadData,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
                      children: [
                        _buildMonthNavigatorAndFilter(
                          context,
                          l10n,
                          isThai,
                          data,
                        ),
                        const SizedBox(height: 10),
                        _buildSummaryStrip(context, l10n, data),
                        const SizedBox(height: 12),
                        _buildCalendarCard(
                          context,
                          l10n,
                          isThai,
                          data,
                          cellHeight: 54,
                        ),
                        const SizedBox(height: 14),
                        _buildSelectedDayPanel(
                          context,
                          l10n,
                          isThai,
                          data,
                          isWidePanel: false,
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _buildMonthNavigatorAndFilter(
    BuildContext context,
    AppLocalizations l10n,
    bool isThai,
    SpendingCalendarMonthData data,
  ) {
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              key: const Key('spending_calendar_prev_month'),
              onPressed: () => _stepMonth(-1),
              icon: Icon(
                Icons.chevron_left_rounded,
                color: VaultTheme.primaryText(context),
              ),
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            ),
            Expanded(
              child: Text(
                _formatMonthTitle(isThai),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: VaultTheme.primaryText(context),
                  height: 1.3,
                ),
              ),
            ),
            IconButton(
              key: const Key('spending_calendar_next_month'),
              onPressed: () => _stepMonth(1),
              icon: Icon(
                Icons.chevron_right_rounded,
                color: VaultTheme.primaryText(context),
              ),
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterChip(
              key: const Key('spending_calendar_fix_cost_filter'),
              selected: _excludeFixCost,
              label: Text(
                l10n.spendingCalendarExcludeFixCost,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _excludeFixCost
                      ? accent
                      : VaultTheme.secondaryText(context),
                  height: 1.25,
                ),
              ),
              selectedColor: accent.withValues(alpha: isDark ? 0.22 : 0.12),
              checkmarkColor: accent,
              side: BorderSide(
                color: _excludeFixCost
                    ? accent.withValues(alpha: 0.65)
                    : VaultTheme.border(context),
              ),
              backgroundColor: VaultTheme.surface(context),
              visualDensity: VisualDensity.compact,
              onSelected: (val) {
                setState(() => _excludeFixCost = val);
                _loadData();
              },
            ),
            if (_excludeFixCost && data.excludedFixCostSatang > 0)
              Text(
                l10n.spendingCalendarExcludedNote(
                  Money(data.excludedFixCostSatang).format(symbol: '฿'),
                ),
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 11.5,
                  color: VaultTheme.secondaryText(context),
                  height: 1.3,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildSummaryStrip(
    BuildContext context,
    AppLocalizations l10n,
    SpendingCalendarMonthData data,
  ) {
    final surface = VaultTheme.surface(context);
    final border = VaultTheme.border(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 0.9),
      ),
      child: Row(
        children: [
          _buildMetricItem(
            context: context,
            label: l10n.spendingCalendarTotalExpense,
            value: Money(data.totalExpenseSatang).format(symbol: '฿'),
            valueColor: VaultTheme.negative(context),
          ),
          _buildVerticalDivider(border),
          _buildMetricItem(
            context: context,
            label: l10n.spendingCalendarDailyAvg,
            value: Money(data.averageDailyExpenseSatang).format(symbol: '฿'),
            valueColor: VaultTheme.primaryText(context),
          ),
          _buildVerticalDivider(border),
          _buildMetricItem(
            context: context,
            label: l10n.spendingCalendarNoSpendDays,
            value: l10n.spendingCalendarDaysUnit(data.noSpendDaysCount),
            valueColor: VaultTheme.positive(context),
          ),
        ],
      ),
    );
  }

  Widget _buildVerticalDivider(Color border) {
    return Container(
      width: 1,
      height: 30,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: border,
    );
  }

  Widget _buildMetricItem({
    required BuildContext context,
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: VaultTheme.secondaryText(context),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: VaultTheme.tabular(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarCard(
    BuildContext context,
    AppLocalizations l10n,
    bool isThai,
    SpendingCalendarMonthData data, {
    required double cellHeight,
  }) {
    final surface = VaultTheme.surface(context);
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final now = DateTime.now();

    final weekdayLabels = isThai
        ? const ['อา', 'จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส']
        : const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

    // DateTime.weekday: Mon=1 .. Sun=7 -> leading blank slots when week starts Sunday
    final firstWeekday = DateTime(_year, _month, 1).weekday;
    final leadingBlanks = firstWeekday % 7;
    final totalCells = leadingBlanks + data.daysInMonth;
    final rowCount = (totalCells / 7).ceil();

    return GestureDetector(
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < -250) {
          _stepMonth(1);
        } else if (velocity > 250) {
          _stepMonth(-1);
        }
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: 0.9),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Weekday headers
            Row(
              children: List.generate(7, (idx) {
                final isWeekend = idx == 0 || idx == 6;
                return Expanded(
                  child: Center(
                    child: Text(
                      weekdayLabels[idx],
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: isWeekend
                            ? negative.withValues(alpha: 0.85)
                            : VaultTheme.secondaryText(context),
                        height: 1.3,
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 8),

            // Calendar rows
            for (int r = 0; r < rowCount; r++) ...[
              Row(
                children: List.generate(7, (c) {
                  final cellIndex = r * 7 + c;
                  final dayNum = cellIndex - leadingBlanks + 1;
                  if (dayNum < 1 || dayNum > data.daysInMonth) {
                    return Expanded(child: SizedBox(height: cellHeight));
                  }

                  final dayData = data.dayOf(dayNum)!;
                  final isSelected = dayNum == _selectedDay;
                  final isToday = now.year == _year &&
                      now.month == _month &&
                      now.day == dayNum;
                  final compactSpend = SpendingCalendarEngine.formatCompactSatang(
                    dayData.expenseSatang,
                  );

                  final cellBg = _heatCellBackground(
                    context,
                    heatLevel: dayData.heatLevel,
                    isSelected: isSelected,
                  );

                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(2.2),
                      child: Material(
                        color: cellBg,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          key: Key('calendar_day_$dayNum'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            setState(() => _selectedDay = dayNum);
                          },
                          child: Container(
                            height: cellHeight,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 3,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? accent
                                    : (isToday
                                        ? accent.withValues(alpha: 0.55)
                                        : border.withValues(alpha: 0.55)),
                                width: isSelected ? 2.0 : (isToday ? 1.3 : 0.7),
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '$dayNum',
                                      style: VaultTheme.tabular(
                                        fontSize: 11.5,
                                        fontWeight: (isSelected || isToday)
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: dayData.isFuture
                                            ? VaultTheme.mutedText(context)
                                            : (isToday
                                                ? accent
                                                : VaultTheme.primaryText(
                                                    context,
                                                  )),
                                      ),
                                    ),
                                    if (dayData.incomeSatang > 0)
                                      Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          color: positive,
                                          shape: BoxShape.circle,
                                        ),
                                      )
                                    else if (dayData.isNoSpendDay)
                                      Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          color:
                                              positive.withValues(alpha: 0.55),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                  ],
                                ),
                                if (compactSpend.isNotEmpty)
                                  SizedBox(
                                    width: double.infinity,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.center,
                                      child: Text(
                                        compactSpend,
                                        maxLines: 1,
                                        style: VaultTheme.tabular(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: VaultTheme.primaryText(context),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  const SizedBox(height: 12),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
              if (r < rowCount - 1) const SizedBox(height: 2),
            ],

            const SizedBox(height: 10),
            Divider(height: 1, color: border.withValues(alpha: 0.7)),
            const SizedBox(height: 8),

            // Heat-map legend + Peak day note
            Wrap(
              spacing: 10,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.spendingCalendarHeatLegendLow,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                    const SizedBox(width: 6),
                    for (int lvl = 1; lvl <= 4; lvl++) ...[
                      Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: _heatCellBackground(
                            context,
                            heatLevel: lvl,
                            isSelected: false,
                          ),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: border.withValues(alpha: 0.7),
                            width: 0.6,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 6),
                    Text(
                      l10n.spendingCalendarHeatLegendHigh,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                  ],
                ),
                if (data.highestSpendDay != null && data.highestSpendSatang > 0)
                  Text(
                    l10n.spendingCalendarHighestDay(
                      data.highestSpendDay!,
                      Money(data.highestSpendSatang).format(symbol: '฿'),
                    ),
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: VaultTheme.secondaryText(context),
                      height: 1.3,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedDayPanel(
    BuildContext context,
    AppLocalizations l10n,
    bool isThai,
    SpendingCalendarMonthData data, {
    required bool isWidePanel,
  }) {
    final dayData = data.dayOf(_selectedDay);
    final surface = VaultTheme.surface(context);
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final isDark = VaultTheme.isDark(context);

    final txs = dayData?.transactions ?? const <Transaction>[];

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatSelectedDateHeader(isThai),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: VaultTheme.primaryText(context),
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.spendingCalendarDayItemsCount(txs.length),
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      color: VaultTheme.secondaryText(context),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: accent,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                key: const Key('spending_calendar_add_day_btn'),
                borderRadius: BorderRadius.circular(10),
                onTap: _openQuickAddForSelectedDay,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_rounded,
                        size: 18,
                        color: isDark ? const Color(0xFF161311) : Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        l10n.spendingCalendarAddOnDay,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? const Color(0xFF161311) : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if (dayData != null && dayData.isNoSpendDay)
              _buildDayPill(
                label: l10n.spendingCalendarNoSpendBadge,
                bg: positive.withValues(alpha: isDark ? 0.20 : 0.12),
                fg: positive,
              ),
            if (dayData != null && dayData.expenseSatang > 0)
              _buildDayPill(
                label:
                    '${l10n.txFilterExpense}: ${Money(dayData.expenseSatang).format(symbol: '฿')}',
                bg: negative.withValues(alpha: isDark ? 0.20 : 0.11),
                fg: negative,
              ),
            if (dayData != null && dayData.incomeSatang > 0)
              _buildDayPill(
                label:
                    '${l10n.txFilterIncome}: +${Money(dayData.incomeSatang).format(symbol: '฿')}',
                bg: positive.withValues(alpha: isDark ? 0.20 : 0.12),
                fg: positive,
              ),
          ],
        ),
      ],
    );

    final bodyContent = txs.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  dayData?.isNoSpendDay == true
                      ? Icons.eco_outlined
                      : Icons.event_note_outlined,
                  size: 32,
                  color: dayData?.isNoSpendDay == true
                      ? positive
                      : VaultTheme.mutedText(context),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.spendingCalendarNoTransactions,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13.5,
                    color: VaultTheme.secondaryText(context),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          )
        : ListView.separated(
            shrinkWrap: !isWidePanel,
            physics: isWidePanel
                ? const AlwaysScrollableScrollPhysics()
                : const NeverScrollableScrollPhysics(),
            itemCount: txs.length,
            separatorBuilder: (_, _) => Divider(
              height: 1,
              thickness: 0.6,
              color: border.withValues(alpha: 0.7),
            ),
            itemBuilder: (context, idx) =>
                _buildTransactionRow(context, txs[idx], isThai),
          );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 0.9),
      ),
      child: isWidePanel
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 10),
                Divider(height: 1, color: border),
                const SizedBox(height: 4),
                Expanded(child: bodyContent),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                header,
                const SizedBox(height: 10),
                Divider(height: 1, color: border),
                const SizedBox(height: 4),
                bodyContent,
              ],
            ),
    );
  }

  Widget _buildDayPill({
    required String label,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: VaultTheme.tabular(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildTransactionRow(
    BuildContext context,
    Transaction tx,
    bool isThai,
  ) {
    final isDark = VaultTheme.isDark(context);
    final cat = tx.categoryId != null ? _categoriesMap[tx.categoryId] : null;
    final acc =
        tx.sourceAccountId != null ? _accountsMap[tx.sourceAccountId] : null;
    final catName = cat != null
        ? cat.localizedName(context)
        : (isThai ? 'ไม่ระบุหมวดหมู่' : 'Uncategorized');
    final title = (tx.note != null && tx.note!.trim().isNotEmpty)
        ? tx.note!.trim()
        : catName;
    final timeStr = DateFormat('HH:mm').format(tx.transactionDate.toLocal());
    final subtitleParts = <String>[
      catName,
      if (acc != null) acc.name,
      timeStr,
    ];

    final Color amountColor;
    final String amountPrefix;
    final int displaySatang;
    if (tx.transactionType == 'income') {
      amountColor = VaultTheme.positive(context);
      amountPrefix = '+';
      displaySatang = tx.amountThbSatang;
    } else if (tx.transactionType == 'transfer') {
      amountColor = isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
      amountPrefix = '';
      displaySatang = tx.amountThbSatang;
    } else {
      amountColor = VaultTheme.negative(context);
      amountPrefix = '-';
      displaySatang = tx.amountThbSatang + tx.feeThbSatang;
    }

    final catColor = cat != null
        ? CategoryColorHelper.getColor(
            cat.color,
            categoryName: catName,
            iconName: cat.icon,
          )
        : amountColor;

    return InkWell(
      onTap: () => _openEditTransaction(tx),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: catColor.withValues(alpha: isDark ? 0.22 : 0.13),
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: cat?.icon != null
                  ? CategoryIconHelper.buildIconWidget(
                      cat!.icon!,
                      size: 19,
                      color: catColor,
                    )
                  : Icon(
                      tx.transactionType == 'income'
                          ? Icons.arrow_downward_rounded
                          : (tx.transactionType == 'transfer'
                              ? Icons.swap_horiz_rounded
                              : Icons.receipt_long_outlined),
                      size: 19,
                      color: catColor,
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: VaultTheme.primaryText(context),
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleParts.join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 11.5,
                      color: VaultTheme.secondaryText(context),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$amountPrefix${Money(displaySatang).format(symbol: '฿')}',
              style: VaultTheme.tabular(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: amountColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
