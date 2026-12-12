import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/daos/transactions_dao.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/category_color_helper.dart';
import '../../../../l10n/app_localizations.dart';
import '../../transactions/presentation/transaction_list_screen.dart';
import '../domain/summary_report_engine.dart';
import 'widgets/period_comparison_panel.dart';

export '../domain/summary_report_engine.dart' show ReportGranularity;

class MonthlySummaryScreen extends ConsumerStatefulWidget {
  final DateTime? initialMonth;

  const MonthlySummaryScreen({super.key, this.initialMonth});

  @override
  ConsumerState<MonthlySummaryScreen> createState() => _MonthlySummaryScreenState();
}

class _MonthlySummaryScreenState extends ConsumerState<MonthlySummaryScreen> {
  ReportGranularity _granularity = ReportGranularity.monthly;
  late DateTime _cursorDate;
  late DateTime _initialAnchorDate;
  DateTimeRange? _customRange;
  bool _showIncomeCategories = false;
  bool _isCashBasis = false; // เกณฑ์รอบงาน (false) vs เกณฑ์เงินเข้าจริง (true)

  // Period Comparison Modal State (opened from AppBar bar chart button)
  bool _budgetedOnly = false;
  ComparisonPreset _comparisonPreset = ComparisonPreset.last6;
  PeriodComparisonTableData? _comparisonData;
  String? _comparisonLoadedKey;
  bool _isLoadingComparison = false;
  VoidCallback? _modalSetState;

  static const int _basePageIndex = 1000;
  late final PageController _pageController;

  // Cache report futures per page key so UI toggles (e.g. comparison panel / category tab) never flicker
  final Map<String, Future<PeriodReportData>> _reportFutureCache = {};
  final Map<String, PeriodReportData> _lastLoadedReportCache = {};
  int? _lastObservedTxVersion;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _cursorDate = widget.initialMonth ?? DateTime(now.year, now.month, now.day);
    _initialAnchorDate = _cursorDate;
    _pageController = PageController(initialPage: _basePageIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  DateTime _calculateDateForPageIndex(int index) {
    final offset = index - _basePageIndex;
    return SummaryReportEngine.stepDate(_granularity, _initialAnchorDate, offset);
  }

  void _previousPeriod() {
    if (_granularity == ReportGranularity.all || _granularity == ReportGranularity.custom) {
      return;
    }
    if (!_pageController.hasClients) return;
    _pageController.previousPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _nextPeriod() {
    if (_granularity == ReportGranularity.all || _granularity == ReportGranularity.custom) {
      return;
    }
    if (!_pageController.hasClients) return;
    _pageController.nextPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _jumpToDate(DateTime targetDate, {ReportGranularity? newGranularity}) {
    setState(() {
      if (newGranularity != null && newGranularity != _granularity) {
        _granularity = newGranularity;
        _comparisonPreset = SummaryReportEngine.defaultPresetForGranularity(newGranularity);
      }
      _cursorDate = targetDate;
      _initialAnchorDate = targetDate;
      _comparisonLoadedKey = null;
      _comparisonData = null;
    });
    if (_pageController.hasClients) {
      _pageController.jumpToPage(_basePageIndex);
    }
  }

  bool get _isAtCurrentPeriod {
    if (_granularity == ReportGranularity.all || _granularity == ReportGranularity.custom) {
      return true;
    }
    final now = DateTime.now();
    final curRange = SummaryReportEngine.computeDateRange(_granularity, _cursorDate);
    final nowRange = SummaryReportEngine.computeDateRange(_granularity, now);
    return curRange.start == nowRange.start;
  }

  void _invalidateCaches() {
    _reportFutureCache.clear();
    _comparisonLoadedKey = null;
    _comparisonData = null;
  }

  String _reportCacheKey(DateTime pageDate, int txVersion, bool isThai) {
    final customPart = _granularity == ReportGranularity.custom
        ? '${_customRange?.start.millisecondsSinceEpoch}-${_customRange?.end.millisecondsSinceEpoch}'
        : '';
    return '${_granularity.name}|${pageDate.year}-${pageDate.month}-${pageDate.day}|$_isCashBasis|$customPart|$txVersion|$isThai';
  }

  Future<PeriodReportData> _getReportFuture(
    DateTime pageDate,
    int txVersion,
    bool isThai,
    String uncategorizedLabel,
  ) {
    final key = _reportCacheKey(pageDate, txVersion, isThai);
    return _reportFutureCache.putIfAbsent(key, () async {
      final data = await SummaryReportEngine.loadPeriodReport(
        transactionsDao: ref.read(transactionsDaoProvider),
        categoriesDao: ref.read(categoriesDaoProvider),
        investmentsDao: ref.read(investmentsDaoProvider),
        granularity: _granularity,
        targetDate: pageDate,
        isCashBasis: _isCashBasis,
        isThai: isThai,
        uncategorizedLabel: uncategorizedLabel,
        customRange: _customRange,
      );
      _lastLoadedReportCache[key] = data;
      return data;
    });
  }

  String _comparisonCacheKey(bool isThai) {
    final txVersion = ref.read(transactionsVersionProvider);
    final customPart = _granularity == ReportGranularity.custom
        ? '${_customRange?.start.millisecondsSinceEpoch}-${_customRange?.end.millisecondsSinceEpoch}'
        : '';
    return '${_granularity.name}|${_comparisonPreset.name}|${_cursorDate.year}-${_cursorDate.month}-${_cursorDate.day}|$_isCashBasis|$_budgetedOnly|$customPart|$txVersion|$isThai';
  }

  Future<void> _loadComparisonData({bool force = false}) async {
    if (!mounted) return;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final key = _comparisonCacheKey(isThai);
    if (!force && _comparisonLoadedKey == key && _comparisonData != null) {
      return;
    }

    setState(() => _isLoadingComparison = true);
    _modalSetState?.call();
    try {
      Set<String>? allowedCategoryIds;
      if (_budgetedOnly) {
        final budgets = await ref.read(budgetsDaoProvider).getActiveBudgets();
        final expenseCats = await ref.read(categoriesDaoProvider).getActiveCategories('expense');
        final excludedIds = {
          for (final c in expenseCats)
            if (c.excludeFromBudget) c.id,
        };
        allowedCategoryIds = {
          for (final b in budgets)
            if (b.limitSatang > 0 && !excludedIds.contains(b.categoryId)) b.categoryId,
        };
      }

      final result = await SummaryReportEngine.loadComparisonTable(
        transactionsDao: ref.read(transactionsDaoProvider),
        granularity: _granularity,
        preset: _comparisonPreset,
        anchorDate: _cursorDate,
        isCashBasis: _isCashBasis,
        isThai: isThai,
        customRange: _customRange,
        allowedExpenseCategoryIds: allowedCategoryIds,
      );
      if (!mounted) return;
      if (_comparisonCacheKey(isThai) == key) {
        setState(() {
          _comparisonData = result;
          _comparisonLoadedKey = key;
          _isLoadingComparison = false;
        });
        _modalSetState?.call();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingComparison = false);
        _modalSetState?.call();
      }
    }
  }

  Future<void> _openComparisonModal() async {
    final l10n = AppLocalizations.of(context)!;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final txVersion = ref.read(transactionsVersionProvider);
    final currentReport =
        _lastLoadedReportCache[_reportCacheKey(_cursorDate, txVersion, isThai)] ??
            PeriodReportData.empty(_cursorDate);

    _loadComparisonData(force: _comparisonData == null);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final maxHeight = MediaQuery.of(sheetCtx).size.height * 0.88;
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            _modalSetState = () {
              if (modalCtx.mounted) {
                setModalState(() {});
              }
            };
            final isDark = VaultTheme.isDark(modalCtx);
            final accent = VaultTheme.accent(modalCtx);
            final surface = VaultTheme.surface(modalCtx);
            final border = VaultTheme.border(modalCtx);
            final primaryText = VaultTheme.primaryText(modalCtx);

            return SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 860, maxHeight: maxHeight),
                  child: Container(
                    margin: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: border.withValues(alpha: isDark ? 0.7 : 0.85),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 10, 10, 8),
                          child: Column(
                            children: [
                              Container(
                                width: 38,
                                height: 4,
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: border,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              Row(
                                children: [
                                  Icon(Icons.bar_chart_rounded, color: accent, size: 22),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      l10n.summaryCompareTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w700,
                                        color: primaryText,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () => Navigator.of(sheetCtx).pop(),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 1, color: border.withValues(alpha: 0.7)),
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                            child: PeriodComparisonPanel(
                              isExpanded: true,
                              showHeaderBar: false,
                              onToggleExpanded: () => Navigator.of(sheetCtx).pop(),
                              granularity: _granularity,
                              isThai: isThai,
                              currentReport: currentReport,
                              selectedPreset: _comparisonPreset,
                              onSelectPreset: (preset) {
                                _onSelectPreset(preset);
                                setModalState(() {});
                              },
                              budgetedOnly: _budgetedOnly,
                              onToggleBudgetedOnly: (val) {
                                setState(() {
                                  _budgetedOnly = val;
                                  _comparisonLoadedKey = null;
                                });
                                setModalState(() {});
                                _loadComparisonData(force: true);
                              },
                              tableData: _comparisonData,
                              isLoading: _isLoadingComparison,
                              onSelectPeriod: (date) {
                                Navigator.of(sheetCtx).pop();
                                if (_granularity == ReportGranularity.all) {
                                  _jumpToDate(date, newGranularity: ReportGranularity.yearly);
                                } else {
                                  _jumpToDate(date);
                                }
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    _modalSetState = null;
  }

  void _onSelectPreset(ComparisonPreset preset) {
    setState(() {
      _comparisonPreset = preset;
      _comparisonLoadedKey = null;
    });
    _loadComparisonData(force: true);
  }

  void _onChangeGranularity(ReportGranularity next, {DateTimeRange? customRange}) {
    setState(() {
      _granularity = next;
      if (customRange != null) {
        _customRange = customRange;
      }
      _initialAnchorDate = _cursorDate;
      _comparisonPreset = SummaryReportEngine.defaultPresetForGranularity(next);
      _comparisonLoadedKey = null;
      _comparisonData = null;
    });
    if (_pageController.hasClients) {
      _pageController.jumpToPage(_basePageIndex);
    }
  }

  @override
  Widget build(BuildContext context) {
    final txVersion = ref.watch(transactionsVersionProvider);
    if (_lastObservedTxVersion != null && _lastObservedTxVersion != txVersion) {
      _invalidateCaches();
    }
    _lastObservedTxVersion = txVersion;

    final l10n = AppLocalizations.of(context)!;
    final isLumi = VaultTheme.isLumi(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final border = VaultTheme.border(context);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.background(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          isLumi ? '${l10n.summaryTitle} 🌸' : l10n.summaryHeaderVault,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            letterSpacing: isLumi ? 0.3 : 1.8,
            color: VaultTheme.primaryText(context),
            height: 1.3,
          ),
        ),
        actions: [
          IconButton(
            key: const Key('summary_appbar_compare_btn'),
            icon: Icon(
              Icons.bar_chart_rounded,
              size: 22,
              color: VaultTheme.primaryText(context),
            ),
            tooltip: l10n.summaryToggleComparison,
            onPressed: _openComparisonModal,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 21),
            tooltip: l10n.summaryRefresh,
            onPressed: () {
              setState(() {
                _invalidateCaches();
              });
            },
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            // Compact Top Control Header (borderless, maxWidth 1040)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: _buildCompactHeader(context, l10n, isThai),
              ),
            ),
            Divider(height: 1, thickness: 0.6, color: border.withValues(alpha: 0.7)),

            // Finger-Following Interactive PageView
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                physics: _granularity == ReportGranularity.all ||
                        _granularity == ReportGranularity.custom
                    ? const NeverScrollableScrollPhysics()
                    : const PageScrollPhysics(),
                onPageChanged: (index) {
                  final newDate = _calculateDateForPageIndex(index);
                  setState(() {
                    _cursorDate = newDate;
                    _comparisonLoadedKey = null;
                    _comparisonData = null;
                  });
                },
                itemBuilder: (context, index) {
                  final pageDate = _calculateDateForPageIndex(index);
                  final cacheKey = _reportCacheKey(pageDate, txVersion, isThai);
                  final future = _getReportFuture(
                    pageDate,
                    txVersion,
                    isThai,
                    l10n.summaryUncategorized,
                  );

                  return FutureBuilder<PeriodReportData>(
                    future: future,
                    initialData: _lastLoadedReportCache[cacheKey],
                    builder: (context, snapshot) {
                      final data = snapshot.data ?? PeriodReportData.empty(pageDate);
                      return _buildScrollablePageContent(
                        context: context,
                        l10n: l10n,
                        data: data,
                        isLumi: isLumi,
                        isThai: isThai,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactHeader(BuildContext context, AppLocalizations l10n, bool isThai) {
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final isNavDisabled =
        _granularity == ReportGranularity.all || _granularity == ReportGranularity.custom;
    final periodTitle = SummaryReportEngine.formatPeriodTitle(
      _granularity,
      _cursorDate,
      isThai: isThai,
      customRange: _customRange,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;

        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Row 1: Period Navigation + (Current Chip) + (Optional inline Basis Toggle on Wide)
              Row(
                children: [
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.chevron_left_rounded, size: 24),
                      color: isNavDisabled
                          ? secondaryText.withValues(alpha: 0.3)
                          : primaryText,
                      onPressed: isNavDisabled ? null : _previousPeriod,
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _granularity == ReportGranularity.custom
                          ? () => _pickCustomRange()
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                periodTitle,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: primaryText,
                                  height: 1.3,
                                ),
                              ),
                            ),
                            if (_granularity == ReportGranularity.custom) ...[
                              const SizedBox(width: 6),
                              Icon(Icons.edit_calendar_outlined, size: 15, color: accent),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!_isAtCurrentPeriod) ...[
                    Material(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: () {
                          final now = DateTime.now();
                          _jumpToDate(DateTime(now.year, now.month, now.day));
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                          child: Text(
                            l10n.summaryJumpCurrent,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: accent,
                              height: 1.25,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                  ],
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.chevron_right_rounded, size: 24),
                      color: isNavDisabled
                          ? secondaryText.withValues(alpha: 0.3)
                          : primaryText,
                      onPressed: isNavDisabled ? null : _nextPeriod,
                    ),
                  ),
                  if (isWide && _granularity == ReportGranularity.monthly) ...[
                    const SizedBox(width: 8),
                    _buildCompactBasisToggle(context, l10n),
                  ],
                ],
              ),
              const SizedBox(height: 6),

              // Row 2: Compact Granularity Pills
              _buildGranularityPills(context, l10n),

              // Row 3 (narrow screens in monthly mode): Compact Basis Toggle
              if (!isWide && _granularity == ReportGranularity.monthly) ...[
                const SizedBox(height: 8),
                _buildCompactBasisToggle(context, l10n, fullWidth: true),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickCustomRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2050),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: DateTime(_cursorDate.year, _cursorDate.month, 1),
            end: DateTime.now(),
          ),
    );
    if (picked != null) {
      _onChangeGranularity(ReportGranularity.custom, customRange: picked);
    }
  }

  Widget _buildGranularityPills(BuildContext context, AppLocalizations l10n) {
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final primaryText = VaultTheme.primaryText(context);
    final isDark = VaultTheme.isDark(context);

    final items = [
      (ReportGranularity.daily, l10n.summaryGranularityDay),
      (ReportGranularity.weekly, l10n.summaryGranularityWeek),
      (ReportGranularity.monthly, l10n.summaryGranularityMonth),
      (ReportGranularity.quarterly, l10n.summaryGranularityQuarter),
      (ReportGranularity.yearly, l10n.summaryGranularityYear),
      (ReportGranularity.all, l10n.summaryGranularityAll),
      (ReportGranularity.custom, l10n.summaryGranularityCustom),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: items.map((item) {
          final isSelected = _granularity == item.$1;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Material(
              color: isSelected
                  ? accent
                  : VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.65 : 0.8),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: () {
                  if (item.$1 == ReportGranularity.custom) {
                    _pickCustomRange();
                  } else if (!isSelected) {
                    _onChangeGranularity(item.$1);
                  }
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected ? accent : border.withValues(alpha: 0.65),
                      width: 0.65,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    item.$2,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected
                          ? (isDark ? const Color(0xFF111315) : Colors.white)
                          : primaryText,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCompactBasisToggle(
    BuildContext context,
    AppLocalizations l10n, {
    bool fullWidth = false,
  }) {
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final border = VaultTheme.border(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);

    Widget buildTab({
      required bool selected,
      required IconData icon,
      required String label,
      required VoidCallback onTap,
    }) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: isDark ? 0.22 : 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 13.5,
                color: selected ? accent : secondaryText,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? accent : secondaryText,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: surfaceSubtle.withValues(alpha: isDark ? 0.65 : 0.8),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: border.withValues(alpha: 0.6), width: 0.6),
      ),
      child: Row(
        mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (fullWidth)
            Expanded(
              child: buildTab(
                selected: !_isCashBasis,
                icon: Icons.work_history_outlined,
                label: l10n.summaryWorkPeriod,
                onTap: () {
                  if (_isCashBasis) {
                    setState(() {
                      _isCashBasis = false;
                      _comparisonLoadedKey = null;
                      _comparisonData = null;
                    });
                  }
                },
              ),
            )
          else
            buildTab(
              selected: !_isCashBasis,
              icon: Icons.work_history_outlined,
              label: l10n.summaryWorkPeriod,
              onTap: () {
                if (_isCashBasis) {
                  setState(() {
                    _isCashBasis = false;
                    _comparisonLoadedKey = null;
                    _comparisonData = null;
                  });
                }
              },
            ),
          const SizedBox(width: 2),
          if (fullWidth)
            Expanded(
              child: buildTab(
                selected: _isCashBasis,
                icon: Icons.account_balance_wallet_outlined,
                label: l10n.summaryCashBasis,
                onTap: () {
                  if (!_isCashBasis) {
                    setState(() {
                      _isCashBasis = true;
                      _comparisonLoadedKey = null;
                      _comparisonData = null;
                    });
                  }
                },
              ),
            )
          else
            buildTab(
              selected: _isCashBasis,
              icon: Icons.account_balance_wallet_outlined,
              label: l10n.summaryCashBasis,
              onTap: () {
                if (!_isCashBasis) {
                  setState(() {
                    _isCashBasis = true;
                    _comparisonLoadedKey = null;
                    _comparisonData = null;
                  });
                }
              },
            ),
        ],
      ),
    );
  }

  Widget _buildScrollablePageContent({
    required BuildContext context,
    required AppLocalizations l10n,
    required PeriodReportData data,
    required bool isLumi,
    required bool isThai,
  }) {
    final border = VaultTheme.border(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktopTwoCol = constraints.maxWidth >= 960;

        return ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Hero Cash Flow Summary + Minimal Frameless Donut Chart
                    _buildHeroCashFlowSection(context, l10n, data, isLumi, isThai),
                    const SizedBox(height: 14),
                    Divider(height: 1, thickness: 0.6, color: border.withValues(alpha: 0.65)),
                    const SizedBox(height: 14),

                    if (isDesktopTwoCol)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_granularity == ReportGranularity.monthly) ...[
                                  _buildExpenseTrendSection(context, l10n, data, isLumi),
                                  const SizedBox(height: 16),
                                  Divider(
                                    height: 1,
                                    thickness: 0.6,
                                    color: border.withValues(alpha: 0.65),
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                _buildInvestmentActivitiesSection(context, l10n, data),
                              ],
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 6,
                            child: _buildCategoryBreakdownSection(context, l10n, data, isThai),
                          ),
                        ],
                      )
                    else ...[
                      // 3. Investment Activities & Yields (borderless, collapses to 1 line when ฿0)
                      _buildInvestmentActivitiesSection(context, l10n, data),
                      const SizedBox(height: 14),
                      Divider(height: 1, thickness: 0.6, color: border.withValues(alpha: 0.65)),
                      const SizedBox(height: 14),

                      // 4. Cumulative Expense Trend (monthly only, frameless)
                      if (_granularity == ReportGranularity.monthly) ...[
                        _buildExpenseTrendSection(context, l10n, data, isLumi),
                        const SizedBox(height: 14),
                        Divider(height: 1, thickness: 0.6, color: border.withValues(alpha: 0.65)),
                        const SizedBox(height: 14),
                      ],

                      // 5. Category Breakdown (flat borderless list)
                      _buildCategoryBreakdownSection(context, l10n, data, isThai),
                    ],
                    const SizedBox(height: 36),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeroCashFlowSection(
    BuildContext context,
    AppLocalizations l10n,
    PeriodReportData data,
    bool isLumi,
    bool isThai,
  ) {
    final surface = VaultTheme.surface(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final isDark = VaultTheme.isDark(context);

    final investColor = isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5);
    final savingsColor = isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);
    final isSavingsPositive = data.savingsSatang >= 0;

    final rateStr = data.savingsRatePercent.abs().toStringAsFixed(1);
    final badgeText = isSavingsPositive
        ? l10n.summarySavingsRate(rateStr)
        : l10n.summaryDeficitRate(rateStr);

    final periodTitle = SummaryReportEngine.formatPeriodTitle(
      _granularity,
      data.startDate,
      isThai: isThai,
      customRange: _customRange,
    );

    final momDelta = data.savingsDeltaPercent;
    final momText = momDelta != null
        ? '${momDelta >= 0 ? "↑" : "↓"} ${momDelta.abs()}% ${l10n.summaryVsPrevious}'
        : null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(VaultTheme.cardRadius(context)),
        border: Border.all(color: border.withValues(alpha: 0.75), width: 0.75),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row: Title + Savings Rate Pill
          Row(
            children: [
              Icon(Icons.pie_chart_outline_rounded, size: 18, color: VaultTheme.accent(context)),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  l10n.summaryFinancialOverview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: primaryText,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (isSavingsPositive ? positive : negative)
                      .withValues(alpha: isDark ? 0.18 : 0.11),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  badgeText,
                  style: VaultTheme.tabular(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isSavingsPositive ? positive : negative,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Donut Chart + 4 Hairline Metric Rows (Responsive)
          LayoutBuilder(
            builder: (context, constraints) {
              final isVeryNarrow = constraints.maxWidth < 330;
              final donutSize = constraints.maxWidth >= 600 ? 124.0 : 108.0;

              final donutWidget = _buildCashFlowDonut(
                context: context,
                l10n: l10n,
                data: data,
                size: donutSize,
                expenseColor: negative,
                investColor: investColor,
                savingsColor: savingsColor,
                border: border,
                primaryText: primaryText,
                secondaryText: secondaryText,
              );

              final metricsColumn = _buildHeroMetricsList(
                context: context,
                l10n: l10n,
                data: data,
                periodTitle: periodTitle,
                positive: positive,
                negative: negative,
                investColor: investColor,
                savingsColor: savingsColor,
                primaryText: primaryText,
                secondaryText: secondaryText,
                border: border,
                momText: momText,
              );

              if (isVeryNarrow) {
                return Column(
                  children: [
                    Center(child: donutWidget),
                    const SizedBox(height: 12),
                    metricsColumn,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  donutWidget,
                  SizedBox(width: constraints.maxWidth >= 600 ? 22 : 14),
                  Expanded(child: metricsColumn),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCashFlowDonut({
    required BuildContext context,
    required AppLocalizations l10n,
    required PeriodReportData data,
    required double size,
    required Color expenseColor,
    required Color investColor,
    required Color savingsColor,
    required Color border,
    required Color primaryText,
    required Color secondaryText,
  }) {
    final slices = data.cashFlowSlices;
    final hasSlices = slices.isNotEmpty;
    final isSavingsPos = data.savingsSatang >= 0;

    final sections = hasSlices
        ? slices.map((slice) {
            final Color color;
            switch (slice.type) {
              case CashFlowSliceType.expense:
                color = expenseColor;
                break;
              case CashFlowSliceType.investment:
                color = investColor;
                break;
              case CashFlowSliceType.remainingCash:
                color = savingsColor;
                break;
            }
            return PieChartSectionData(
              color: color,
              value: slice.amountSatang.toDouble(),
              showTitle: false,
              radius: size >= 120 ? 15 : 13,
            );
          }).toList()
        : [
            PieChartSectionData(
              color: border.withValues(alpha: 0.45),
              value: 1,
              showTitle: false,
              radius: size >= 120 ? 15 : 13,
            ),
          ];

    final centerPct = data.livingIncomeSatang > 0
        ? '${data.savingsRatePercent.abs().toStringAsFixed(0)}%'
        : '0%';
    final centerSub = isSavingsPos ? l10n.summarySavingsShort : l10n.summaryDeficitShort;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sections: sections,
              centerSpaceRadius: size * 0.33,
              sectionsSpace: hasSlices && slices.length > 1 ? 2.5 : 0,
              startDegreeOffset: -90,
            ),
          ),
          SizedBox(
            width: size * 0.6,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  centerPct,
                  maxLines: 1,
                  style: VaultTheme.tabular(
                    fontSize: size >= 120 ? 17 : 15,
                    fontWeight: FontWeight.w800,
                    color: data.livingIncomeSatang == 0
                        ? secondaryText
                        : (isSavingsPos ? savingsColor : expenseColor),
                  ),
                ),
                Text(
                  centerSub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: secondaryText,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroMetricsList({
    required BuildContext context,
    required AppLocalizations l10n,
    required PeriodReportData data,
    required String periodTitle,
    required Color positive,
    required Color negative,
    required Color investColor,
    required Color savingsColor,
    required Color primaryText,
    required Color secondaryText,
    required Color border,
    required String? momText,
  }) {
    final isSavingsPos = data.savingsSatang >= 0;
    final hasRemainingDiff =
        data.investmentSatang > 0 && data.remainingCashAfterInvestSatang != data.savingsSatang;

    final remainingPct = data.livingIncomeSatang > 0
        ? (data.remainingCashAfterInvestSatang / data.livingIncomeSatang) * 100.0
        : 0.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. Income (tappable)
        _buildHeroMetricRow(
          context: context,
          dotColor: positive,
          label: l10n.summaryIncome,
          subLabel: data.accruedIncomeSatang > 0
              ? l10n.summaryAccruedBadge(
                  Money(data.accruedIncomeSatang).format(symbol: '฿'),
                )
              : null,
          subLabelColor: VaultTheme.accent(context),
          percentText: null,
          amountSatang: data.incomeSatang,
          amountColor: positive,
          onTap: () {
            final targetWorkPeriod = _granularity == ReportGranularity.monthly
                ? '${data.startDate.year}-${data.startDate.month.toString().padLeft(2, '0')}'
                : null;
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => TransactionListScreen(
                  initialTransactionType: 'income',
                  initialDateRange: _isCashBasis
                      ? DateTimeRange(start: data.startDate, end: data.endDate)
                      : null,
                  initialWorkPeriod: !_isCashBasis ? targetWorkPeriod : null,
                  title: !_isCashBasis && targetWorkPeriod != null
                      ? '${l10n.summaryIncome} (${TransactionsDao.formatPeriodToTag(targetWorkPeriod)})'
                      : '${l10n.summaryIncome} ($periodTitle)',
                ),
              ),
            );
          },
        ),
        Divider(height: 1, thickness: 0.5, color: border.withValues(alpha: 0.5)),

        // 2. Expense (tappable) with %
        _buildHeroMetricRow(
          context: context,
          dotColor: negative,
          label: l10n.summaryExpense,
          percentText: '${data.expenseRatioOfIncomePercent.toStringAsFixed(0)}%',
          amountSatang: data.expenseSatang,
          amountColor: negative,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => TransactionListScreen(
                  initialTransactionType: 'expense',
                  initialDateRange: DateTimeRange(start: data.startDate, end: data.endDate),
                  title: '${l10n.summaryExpense} ($periodTitle)',
                ),
              ),
            );
          },
        ),
        Divider(height: 1, thickness: 0.5, color: border.withValues(alpha: 0.5)),

        // 3. Investment with %
        _buildHeroMetricRow(
          context: context,
          dotColor: investColor,
          label: l10n.summaryInvestment,
          percentText: '${data.investRatioOfIncomePercent.toStringAsFixed(0)}%',
          amountSatang: data.investmentSatang,
          amountColor: investColor,
        ),
        Divider(height: 1, thickness: 0.5, color: border.withValues(alpha: 0.5)),

        // 4. Net Savings with % (+ remaining cash / MoM note)
        _buildHeroMetricRow(
          context: context,
          dotColor: isSavingsPos ? savingsColor : negative,
          label: l10n.summaryNetSavings,
          subLabel: hasRemainingDiff
              ? '${l10n.summaryRemainingCash} ${Money(data.remainingCashAfterInvestSatang).format(symbol: "฿")} (${remainingPct.toStringAsFixed(0)}%)'
              : momText,
          subLabelColor: hasRemainingDiff
              ? secondaryText
              : (data.savingsDeltaPercent != null && data.savingsDeltaPercent! >= 0
                  ? positive
                  : negative),
          percentText: '${data.savingsRatePercent.toStringAsFixed(0)}%',
          amountSatang: data.savingsSatang,
          amountColor: isSavingsPos ? savingsColor : negative,
        ),
      ],
    );
  }

  Widget _buildHeroMetricRow({
    required BuildContext context,
    required Color dotColor,
    required String label,
    String? subLabel,
    Color? subLabelColor,
    required String? percentText,
    required int amountSatang,
    required Color amountColor,
    VoidCallback? onTap,
  }) {
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final mutedText = VaultTheme.mutedText(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: primaryText,
                        height: 1.3,
                      ),
                    ),
                  ),
                  if (percentText != null) ...[
                    Text(
                      percentText,
                      style: VaultTheme.tabular(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: secondaryText,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    flex: 0,
                    child: Text(
                      Money(amountSatang).format(symbol: '฿'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VaultTheme.tabular(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: amountColor,
                      ),
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 15, color: mutedText),
                  ] else
                    const SizedBox(width: 17),
                ],
              ),
              if (subLabel != null && subLabel.isNotEmpty) ...[
                const SizedBox(height: 1),
                Padding(
                  padding: const EdgeInsets.only(left: 15, right: 17),
                  child: Text(
                    subLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: subLabelColor ?? secondaryText,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInvestmentActivitiesSection(
    BuildContext context,
    AppLocalizations l10n,
    PeriodReportData data,
  ) {
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final isDark = VaultTheme.isDark(context);
    final investColor = isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5);
    final sellColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);

    final isAllZero = data.investmentSatang == 0 &&
        data.assetSaleProceedsSatang == 0 &&
        data.assetYieldSatang == 0 &&
        data.realizedGainLossSatang == 0;

    if (isAllZero) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          children: [
            Icon(Icons.show_chart_rounded, size: 17, color: investColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.summaryInvestmentEmpty,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 12.5,
                  color: secondaryText,
                  height: 1.3,
                ),
              ),
            ),
            Text(
              '฿0.00',
              style: VaultTheme.tabular(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: secondaryText,
              ),
            ),
          ],
        ),
      );
    }

    final totalPortfolioGainSatang = data.assetYieldSatang + data.realizedGainLossSatang;
    final isTotalGainPositive = totalPortfolioGainSatang >= 0;
    final isRealizedPositive = data.realizedGainLossSatang >= 0;
    final isNetFlowPositive = data.netInvestmentFlowSatang >= 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.show_chart_rounded, size: 18, color: investColor),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  l10n.summaryInvestmentSection,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: primaryText,
                    height: 1.3,
                  ),
                ),
              ),
              if (totalPortfolioGainSatang != 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: (isTotalGainPositive ? positive : negative)
                        .withValues(alpha: isDark ? 0.18 : 0.11),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${isTotalGainPositive ? "+" : ""}${Money(totalPortfolioGainSatang).format(symbol: "฿")}',
                    style: VaultTheme.tabular(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isTotalGainPositive ? positive : negative,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // Yield & Realized Gain (2-column hairline strip, no boxes)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.summaryDividendsInterest,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11.5,
                        color: secondaryText,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      Money(data.assetYieldSatang).format(symbol: '฿'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VaultTheme.tabular(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: data.assetYieldSatang > 0 ? positive : primaryText,
                      ),
                    ),
                    if (data.dividendSatang > 0 || data.interestSatang > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${l10n.summaryDividendShort} ฿${Money(data.dividendSatang).format(symbol: "")} • ${l10n.summaryInterestShort} ฿${Money(data.interestSatang).format(symbol: "")}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: VaultTheme.mutedText(context),
                          height: 1.25,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                width: 0.75,
                height: 38,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                color: border.withValues(alpha: 0.6),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.summaryRealizedGain,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11.5,
                        color: secondaryText,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      data.realizedGainLossSatang != 0
                          ? '${isRealizedPositive ? "+" : ""}${Money(data.realizedGainLossSatang).format(symbol: "฿")}'
                          : '฿0.00',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VaultTheme.tabular(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: data.realizedGainLossSatang != 0
                            ? (isRealizedPositive ? positive : negative)
                            : primaryText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.summaryRealizedTaxNote,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: VaultTheme.mutedText(context),
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, thickness: 0.5, color: border.withValues(alpha: 0.5)),
          const SizedBox(height: 10),

          // Capital Flow (3-column compact strip)
          Row(
            children: [
              _buildMovementItem(
                label: l10n.summaryCapitalBuy,
                amountSatang: data.investmentSatang,
                prefix: '-',
                color: investColor,
                secondaryText: secondaryText,
              ),
              _buildMovementItem(
                label: l10n.summaryCapitalSell,
                amountSatang: data.assetSaleProceedsSatang,
                prefix: '+',
                color: sellColor,
                secondaryText: secondaryText,
              ),
              _buildMovementItem(
                label: l10n.summaryCapitalNet,
                amountSatang: data.netInvestmentFlowSatang.abs(),
                prefix: isNetFlowPositive ? '+' : '-',
                color: data.netInvestmentFlowSatang != 0
                    ? (isNetFlowPositive ? positive : secondaryText)
                    : primaryText,
                secondaryText: secondaryText,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMovementItem({
    required String label,
    required int amountSatang,
    required String prefix,
    required Color color,
    required Color secondaryText,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 11,
              color: secondaryText,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            amountSatang > 0 ? '$prefix${Money(amountSatang).format(symbol: "฿")}' : '฿0.00',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: VaultTheme.tabular(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpenseTrendSection(
    BuildContext context,
    AppLocalizations l10n,
    PeriodReportData data,
    bool isLumi,
  ) {
    final spots = <FlSpot>[];
    double maxVal = 1000.0;

    final sortedDays = data.cumulativeExpensesByDay.keys.toList()..sort();
    for (final day in sortedDays) {
      final amount = data.cumulativeExpensesByDay[day] ?? 0.0;
      spots.add(FlSpot(day.toDouble(), amount));
      if (amount > maxVal) maxVal = amount;
    }

    final roundedMax = ((maxVal * 1.2) / 1000).ceil() * 1000.0;
    final themeColor = VaultTheme.accent(context);
    final checkpoints = {1, 8, 15, 22, data.daysInMonth};

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.trending_up_rounded, size: 17, color: themeColor),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        l10n.summarySpendingTrend,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: VaultTheme.primaryText(context),
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '฿${NumberFormat("#,##0").format(data.expenseSatang / 100.0)}',
                style: VaultTheme.tabular(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: themeColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 130,
            child: LineChart(
              LineChartData(
                minX: 1,
                maxX: data.daysInMonth.toDouble(),
                minY: 0,
                maxY: roundedMax > 0 ? roundedMax : 1000.0,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (val) => FlLine(
                    color: VaultTheme.border(context).withValues(alpha: 0.45),
                    strokeWidth: 0.65,
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 40,
                      getTitlesWidget: (val, meta) {
                        if (val == 0) return const SizedBox.shrink();
                        final k = (val / 1000).round();
                        return Text(
                          '${k}k',
                          style: TextStyle(
                            fontSize: 10,
                            color: VaultTheme.secondaryText(context),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 1,
                      getTitlesWidget: (val, meta) {
                        final day = val.toInt();
                        if (checkpoints.contains(day)) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '$day',
                              style: TextStyle(
                                fontSize: 10,
                                color: VaultTheme.secondaryText(context),
                              ),
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    preventCurveOverShooting: true,
                    color: themeColor,
                    barWidth: 2.5,
                    dotData: FlDotData(
                      show: true,
                      checkToShowDot: (spot, barData) => checkpoints.contains(spot.x.toInt()),
                      getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                        radius: 2.8,
                        color: themeColor,
                        strokeWidth: 1.2,
                        strokeColor: VaultTheme.surface(context),
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      color: themeColor.withValues(alpha: 0.1),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBreakdownSection(
    BuildContext context,
    AppLocalizations l10n,
    PeriodReportData data,
    bool isThai,
  ) {
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final isDark = VaultTheme.isDark(context);

    final list = _showIncomeCategories ? data.incomeCategories : data.expenseCategories;
    final periodTitle = SummaryReportEngine.formatPeriodTitle(
      _granularity,
      data.startDate,
      isThai: isThai,
      customRange: _customRange,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _showIncomeCategories
                      ? l10n.summaryIncomeByCategory
                      : l10n.summaryExpenseByCategory,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: primaryText,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Compact Category Mode Pill Toggle
              Container(
                height: 30,
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  color: surfaceSubtle,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border.withValues(alpha: 0.65), width: 0.6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildCategoryTabPill(
                      label: l10n.summaryExpense,
                      selected: !_showIncomeCategories,
                      activeColor: negative,
                      secondaryText: secondaryText,
                      isDark: isDark,
                      onTap: () => setState(() => _showIncomeCategories = false),
                    ),
                    _buildCategoryTabPill(
                      label: l10n.summaryIncome,
                      selected: _showIncomeCategories,
                      activeColor: positive,
                      secondaryText: secondaryText,
                      isDark: isDark,
                      onTap: () => setState(() => _showIncomeCategories = true),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: KeyedSubtree(
              key: ValueKey<bool>(_showIncomeCategories),
              child: Column(
                children: [
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text(
                          l10n.summaryNoTransactions,
                          style: TextStyle(fontSize: 12.5, color: secondaryText, height: 1.3),
                        ),
                      ),
                    )
                  else
                    for (int i = 0; i < list.length; i++) ...[
                      _buildCategoryRow(
                        context: context,
                        item: list[i],
                        data: data,
                        color: _showIncomeCategories ? positive : negative,
                        periodTitle: periodTitle,
                        primaryText: primaryText,
                        secondaryText: secondaryText,
                        border: border,
                      ),
                      if (i < list.length - 1)
                        Divider(height: 1, thickness: 0.45, color: border.withValues(alpha: 0.4)),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryTabPill({
    required String label,
    required bool selected,
    required Color activeColor,
    required Color secondaryText,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: isDark ? 0.22 : 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? activeColor : secondaryText,
            height: 1.25,
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryRow({
    required BuildContext context,
    required CategoryBreakdownItem item,
    required PeriodReportData data,
    required Color color,
    required String periodTitle,
    required Color primaryText,
    required Color secondaryText,
    required Color border,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          final targetWorkPeriod = _granularity == ReportGranularity.monthly
              ? '${data.startDate.year}-${data.startDate.month.toString().padLeft(2, '0')}'
              : null;
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => TransactionListScreen(
                initialTransactionType: _showIncomeCategories ? 'income' : 'expense',
                initialCategoryId: item.categoryId,
                initialDateRange: (_isCashBasis || !_showIncomeCategories)
                    ? DateTimeRange(start: data.startDate, end: data.endDate)
                    : null,
                initialWorkPeriod: (!_isCashBasis && _showIncomeCategories)
                    ? targetWorkPeriod
                    : null,
                title: (!_isCashBasis && _showIncomeCategories && targetWorkPeriod != null)
                    ? '${item.name} (${TransactionsDao.formatPeriodToTag(targetWorkPeriod)})'
                    : '${item.name} ($periodTitle)',
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Column(
            children: [
              Row(
                children: [
                  CategoryColorHelper.buildCategorySquircleBadge(
                    context,
                    icon: item.icon,
                    color: color,
                    size: 30,
                    iconSize: 16,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: primaryText,
                        height: 1.3,
                      ),
                    ),
                  ),
                  Text(
                    '${item.percentage.toStringAsFixed(1)}%',
                    style: VaultTheme.tabular(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: secondaryText,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    Money(item.totalSatang).format(symbol: '฿'),
                    style: VaultTheme.tabular(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: primaryText,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: VaultTheme.mutedText(context),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (item.percentage / 100.0).clamp(0.0, 1.0),
                  backgroundColor: border.withValues(alpha: 0.35),
                  color: color,
                  minHeight: 4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
