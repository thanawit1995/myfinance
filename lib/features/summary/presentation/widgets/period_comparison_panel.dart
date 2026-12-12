import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/summary_report_engine.dart';

class PeriodComparisonPanel extends StatefulWidget {
  final bool isExpanded;
  final VoidCallback onToggleExpanded;
  final ReportGranularity granularity;
  final bool isThai;
  final PeriodReportData currentReport;
  final ComparisonPreset selectedPreset;
  final ValueChanged<ComparisonPreset> onSelectPreset;
  final PeriodComparisonTableData? tableData;
  final bool isLoading;
  final ValueChanged<DateTime>? onSelectPeriod;
  final bool showHeaderBar;
  final bool budgetedOnly;
  final ValueChanged<bool>? onToggleBudgetedOnly;

  const PeriodComparisonPanel({
    super.key,
    required this.isExpanded,
    required this.onToggleExpanded,
    required this.granularity,
    required this.isThai,
    required this.currentReport,
    required this.selectedPreset,
    required this.onSelectPreset,
    required this.tableData,
    required this.isLoading,
    this.onSelectPeriod,
    this.showHeaderBar = true,
    this.budgetedOnly = false,
    this.onToggleBudgetedOnly,
  });

  @override
  State<PeriodComparisonPanel> createState() => _PeriodComparisonPanelState();
}

class _PeriodComparisonPanelState extends State<PeriodComparisonPanel> {
  bool? _compactNumbersOverride;

  String _presetLabel(AppLocalizations l10n, ComparisonPreset preset) {
    switch (preset) {
      case ComparisonPreset.last3:
        return widget.granularity == ReportGranularity.monthly
            ? l10n.summaryPreset3M
            : l10n.summaryPresetYears(3);
      case ComparisonPreset.last6:
        return l10n.summaryPreset6M;
      case ComparisonPreset.last12:
        return l10n.summaryPreset12M;
      case ComparisonPreset.yoy:
        return l10n.summaryPresetYoY;
      case ComparisonPreset.last7:
        return l10n.summaryPresetDays(7);
      case ComparisonPreset.last14:
        return l10n.summaryPresetDays(14);
      case ComparisonPreset.last4:
        return widget.granularity == ReportGranularity.weekly
            ? l10n.summaryPresetWeeks(4)
            : l10n.summaryPresetQuarters(4);
      case ComparisonPreset.last8:
        return widget.granularity == ReportGranularity.weekly
            ? l10n.summaryPresetWeeks(8)
            : l10n.summaryPresetQuarters(8);
      case ComparisonPreset.last5:
        return l10n.summaryPresetYears(5);
      case ComparisonPreset.customCompare:
        return l10n.summaryPresetCustomCompare;
    }
  }

  String _formatAmount(int satang, bool useCompact, {bool showPlus = false}) {
    if (useCompact) {
      return SummaryReportEngine.formatCompactBaht(satang, showSign: showPlus);
    }
    return SummaryReportEngine.formatWholeBaht(satang, showSign: showPlus);
  }

  String _signedDelta(int delta) => delta >= 0 ? '+$delta' : '$delta';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final border = VaultTheme.border(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final accent = VaultTheme.accent(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final isDark = VaultTheme.isDark(context);

    final expDelta = widget.currentReport.expenseDeltaPercent;
    final savDelta = widget.currentReport.savingsDeltaPercent;

    if (!widget.showHeaderBar) {
      return _buildExpandedContent(context, l10n);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Collapsible 1-line Header Bar (44px+ touch target)
        Material(
          color: surfaceSubtle.withValues(alpha: isDark ? 0.65 : 0.75),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: const Key('comparison_panel_toggle'),
            onTap: widget.onToggleExpanded,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: widget.isExpanded
                      ? accent.withValues(alpha: 0.45)
                      : border.withValues(alpha: 0.55),
                  width: 0.65,
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.table_chart_outlined, size: 17, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 2,
                      children: [
                        Text(
                          l10n.summaryCompareTitle,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: primaryText,
                            height: 1.3,
                          ),
                        ),
                        if (expDelta != null || savDelta != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (expDelta != null) ...[
                                Text(
                                  l10n.summaryQuickExpenseDelta(_signedDelta(expDelta)),
                                  style: VaultTheme.tabular(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: expDelta <= 0 ? positive : negative,
                                  ),
                                ),
                                if (savDelta != null)
                                  Text(
                                    ' • ',
                                    style: TextStyle(fontSize: 11, color: secondaryText),
                                  ),
                              ],
                              if (savDelta != null)
                                Text(
                                  l10n.summaryQuickSavingsDelta(_signedDelta(savDelta)),
                                  style: VaultTheme.tabular(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: savDelta >= 0 ? positive : negative,
                                  ),
                                ),
                            ],
                          )
                        else
                          Text(
                            l10n.summaryCompareTapHint,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 11.5,
                              color: secondaryText,
                              height: 1.3,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedRotation(
                    turns: widget.isExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 20,
                      color: secondaryText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Expandable Comparison Table Body
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: widget.isExpanded
              ? _buildExpandedContent(context, l10n)
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildExpandedContent(BuildContext context, AppLocalizations l10n) {
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final isDark = VaultTheme.isDark(context);

    final presets = SummaryReportEngine.presetsForGranularity(widget.granularity);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 600;
        final useCompact = _compactNumbersOverride ?? isNarrow;

        return Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Controls Row: Presets + Compact/Full toggle
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: presets.map((preset) {
                          final isSelected = widget.selectedPreset == preset;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Material(
                              color: isSelected
                                  ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                key: Key('comparison_preset_${preset.name}'),
                                onTap: () => widget.onSelectPreset(preset),
                                borderRadius: BorderRadius.circular(18),
                                child: Container(
                                  height: 30,
                                  padding: const EdgeInsets.symmetric(horizontal: 11),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: isSelected
                                          ? accent.withValues(alpha: 0.7)
                                          : border.withValues(alpha: 0.65),
                                      width: 0.75,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    _presetLabel(l10n, preset),
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 11.5,
                                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                      color: isSelected ? accent : primaryText,
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Compact / Full number format pill
                  Container(
                    height: 30,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: surfaceSubtle,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: border.withValues(alpha: 0.6), width: 0.6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildFormatToggleButton(
                          key: const Key('comparison_format_compact'),
                          label: l10n.summaryFormatCompact,
                          selected: useCompact,
                          accent: accent,
                          primaryText: primaryText,
                          secondaryText: secondaryText,
                          isDark: isDark,
                          onTap: () => setState(() => _compactNumbersOverride = true),
                        ),
                        _buildFormatToggleButton(
                          key: const Key('comparison_format_full'),
                          label: l10n.summaryFormatFull,
                          selected: !useCompact,
                          accent: accent,
                          primaryText: primaryText,
                          secondaryText: secondaryText,
                          isDark: isDark,
                          onTap: () => setState(() => _compactNumbersOverride = false),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (widget.onToggleBudgetedOnly != null) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Material(
                    color: widget.budgetedOnly
                        ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
                        : surfaceSubtle,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      key: const Key('comparison_budgeted_only_toggle'),
                      onTap: () => widget.onToggleBudgetedOnly!(!widget.budgetedOnly),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: widget.budgetedOnly
                                ? accent.withValues(alpha: 0.75)
                                : border.withValues(alpha: 0.65),
                            width: 0.85,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.budgetedOnly
                                  ? Icons.check_circle_rounded
                                  : Icons.filter_alt_outlined,
                              size: 16,
                              color: widget.budgetedOnly ? accent : secondaryText,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                widget.isThai
                                    ? 'เฉพาะหมวดที่ตั้งงบ (ตัด Fix Cost)'
                                    : 'Budgeted categories only (excl. Fix Cost)',
                                maxLines: 2,
                                softWrap: true,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 12,
                                  fontWeight: widget.budgetedOnly ? FontWeight.w700 : FontWeight.w500,
                                  color: widget.budgetedOnly ? accent : primaryText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              if (widget.isLoading && widget.tableData == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (widget.tableData == null || widget.tableData!.rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: Text(
                      l10n.summaryCompareEmpty,
                      style: TextStyle(fontSize: 12.5, color: secondaryText),
                    ),
                  ),
                )
              else ...[
                _buildVerticalBarChart(context, l10n, widget.tableData!),
                const SizedBox(height: 14),
                if (isNarrow)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: useCompact ? 450 : 610,
                      child: _buildTableContent(
                        context,
                        l10n,
                        widget.tableData!,
                        useCompact: useCompact,
                      ),
                    ),
                  )
                else
                  _buildTableContent(
                    context,
                    l10n,
                    widget.tableData!,
                    useCompact: useCompact,
                  ),

                if (widget.tableData!.rows.any((r) => r.isNavigable)) ...[
                  const SizedBox(height: 6),
                  Text(
                    l10n.summaryCompareJumpHint,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 11,
                      color: VaultTheme.mutedText(context),
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildFormatToggleButton({
    required Key key,
    required String label,
    required bool selected,
    required Color accent,
    required Color primaryText,
    required Color secondaryText,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: isDark ? 0.24 : 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? accent : secondaryText,
            height: 1.25,
          ),
        ),
      ),
    );
  }

  Widget _buildVerticalBarChart(
    BuildContext context,
    AppLocalizations l10n,
    PeriodComparisonTableData data,
  ) {
    final border = VaultTheme.border(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final mutedText = VaultTheme.mutedText(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);

    // Chronological order left-to-right
    final chartRows = data.rows.reversed.toList();
    double maxVal = 0;
    for (final r in chartRows) {
      final exp = r.expenseSatang / 100.0;
      if (exp > maxVal) maxVal = exp;
      if (!widget.budgetedOnly) {
        final inc = r.incomeSatang / 100.0;
        if (inc > maxVal) maxVal = inc;
      }
    }
    final maxY = maxVal <= 0 ? 1000.0 : maxVal * 1.18;
    final barWidth = widget.budgetedOnly ? 18.0 : 12.0;
    final perGroupWidth = widget.budgetedOnly ? 50.0 : 62.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border.withValues(alpha: 0.55), width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.budgetedOnly
                      ? (widget.isThai ? 'รายจ่ายเฉพาะหมวดที่ตั้งงบ' : 'Budgeted Expenses Trend')
                      : (widget.isThai ? 'เปรียบเทียบรายรับ - รายจ่าย' : 'Income vs Expense'),
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: VaultTheme.primaryText(context),
                  ),
                ),
              ),
              if (!widget.budgetedOnly) ...[
                _legendDot(positive, l10n.summaryIncome, secondaryText),
                const SizedBox(width: 10),
              ],
              _legendDot(widget.budgetedOnly ? accent : negative, l10n.summaryExpense, secondaryText),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, chartConstraints) {
              final chartWidth = math.max(
                chartConstraints.maxWidth,
                chartRows.length * perGroupWidth + 54.0,
              );
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: chartWidth,
                  height: 210,
                  child: BarChart(
                    BarChartData(
                      alignment: BarChartAlignment.spaceAround,
                      maxY: maxY,
                      minY: 0,
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: math.max(1.0, maxY / 4),
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: border.withValues(alpha: 0.45),
                          strokeWidth: 0.6,
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      barTouchData: BarTouchData(
                        enabled: true,
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipColor: (_) => isDark ? const Color(0xFF2B2430) : const Color(0xFF1F1B24),
                          getTooltipItem: (group, groupIndex, rod, rodIndex) {
                            final r = chartRows[group.x];
                            final label = widget.budgetedOnly
                                ? l10n.summaryExpense
                                : (rodIndex == 0 ? l10n.summaryIncome : l10n.summaryExpense);
                            final satang = (rod.toY * 100).round();
                            return BarTooltipItem(
                              '${r.fullLabel}\n$label: ${SummaryReportEngine.formatWholeBaht(satang)}',
                              const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            );
                          },
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 44,
                            interval: math.max(1.0, maxY / 4),
                            getTitlesWidget: (val, meta) {
                              if (val == meta.max) return const SizedBox.shrink();
                              return Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: Text(
                                  SummaryReportEngine.formatCompactBaht((val * 100).round()).replaceFirst('฿', ''),
                                  textAlign: TextAlign.end,
                                  style: TextStyle(fontSize: 10, color: mutedText),
                                ),
                              );
                            },
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 28,
                            getTitlesWidget: (val, _) {
                              final idx = val.toInt();
                              if (idx < 0 || idx >= chartRows.length) return const SizedBox.shrink();
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  chartRows[idx].shortLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 10,
                                    fontWeight: chartRows[idx].isCurrent ? FontWeight.w700 : FontWeight.w500,
                                    color: chartRows[idx].isCurrent ? accent : secondaryText,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: List.generate(chartRows.length, (i) {
                        final r = chartRows[i];
                        final radius = BorderRadius.vertical(top: Radius.circular(barWidth / 2));
                        return BarChartGroupData(
                          x: i,
                          barsSpace: 4,
                          barRods: widget.budgetedOnly
                              ? [
                                  BarChartRodData(
                                    toY: r.expenseSatang / 100.0,
                                    width: barWidth,
                                    color: accent,
                                    borderRadius: radius,
                                  ),
                                ]
                              : [
                                  BarChartRodData(
                                    toY: r.incomeSatang / 100.0,
                                    width: barWidth,
                                    color: positive,
                                    borderRadius: radius,
                                  ),
                                  BarChartRodData(
                                    toY: r.expenseSatang / 100.0,
                                    width: barWidth,
                                    color: negative,
                                    borderRadius: radius,
                                  ),
                                ],
                        );
                      }),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label, Color textColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textColor),
        ),
      ],
    );
  }

  Widget _buildTableContent(
    BuildContext context,
    AppLocalizations l10n,
    PeriodComparisonTableData data, {
    required bool useCompact,
  }) {
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final mutedText = VaultTheme.mutedText(context);
    final accent = VaultTheme.accent(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final isDark = VaultTheme.isDark(context);

    final headerStyle = TextStyle(
      fontFamily: VaultTheme.fontFamily,
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: mutedText,
      height: 1.3,
    );

    return Column(
      children: [
        // Column Headers
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Expanded(
                flex: 19,
                child: Text(l10n.summaryColPeriod, style: headerStyle),
              ),
              Expanded(
                flex: 18,
                child: Text(l10n.summaryIncome, textAlign: TextAlign.end, style: headerStyle),
              ),
              Expanded(
                flex: 18,
                child: Text(l10n.summaryExpense, textAlign: TextAlign.end, style: headerStyle),
              ),
              Expanded(
                flex: 19,
                child: Text(l10n.summaryNetSavings, textAlign: TextAlign.end, style: headerStyle),
              ),
              Expanded(
                flex: 11,
                child: Text(
                  l10n.summaryColSavingsRate,
                  textAlign: TextAlign.end,
                  style: headerStyle,
                ),
              ),
              Expanded(
                flex: 15,
                child: Text(l10n.summaryInvestment, textAlign: TextAlign.end, style: headerStyle),
              ),
            ],
          ),
        ),
        Divider(height: 1, thickness: 0.75, color: border.withValues(alpha: 0.85)),

        // Period Data Rows
        for (int i = 0; i < data.rows.length; i++) ...[
          _buildDataRow(
            context: context,
            row: data.rows[i],
            useCompact: useCompact,
            accent: accent,
            primaryText: primaryText,
            secondaryText: secondaryText,
            positive: positive,
            negative: negative,
            isDark: isDark,
          ),
          if (i < data.rows.length - 1)
            Divider(height: 1, thickness: 0.45, color: border.withValues(alpha: 0.45)),
        ],

        // Summary Footer (Average & Total)
        Divider(height: 1, thickness: 0.85, color: border.withValues(alpha: 0.9)),
        _buildSummaryRow(
          label: l10n.summaryRowAverage,
          incomeSatang: data.avgIncomeSatang,
          expenseSatang: data.avgExpenseSatang,
          savingsSatang: data.avgSavingsSatang,
          savingsRatePercent: data.avgSavingsRatePercent,
          investSatang: data.avgInvestmentSatang,
          useCompact: useCompact,
          primaryText: primaryText,
          secondaryText: secondaryText,
          positive: positive,
          negative: negative,
          backgroundColor: VaultTheme.surfaceSubtle(context).withValues(alpha: 0.45),
        ),
        Divider(height: 1, thickness: 0.45, color: border.withValues(alpha: 0.55)),
        _buildSummaryRow(
          label: l10n.summaryRowTotal,
          incomeSatang: data.totalIncomeSatang,
          expenseSatang: data.totalExpenseSatang,
          savingsSatang: data.totalSavingsSatang,
          savingsRatePercent: data.avgSavingsRatePercent,
          investSatang: data.totalInvestmentSatang,
          useCompact: useCompact,
          primaryText: primaryText,
          secondaryText: secondaryText,
          positive: positive,
          negative: negative,
          backgroundColor: Colors.transparent,
        ),
      ],
    );
  }

  Widget _buildDataRow({
    required BuildContext context,
    required PeriodComparisonRow row,
    required bool useCompact,
    required Color accent,
    required Color primaryText,
    required Color secondaryText,
    required Color positive,
    required Color negative,
    required bool isDark,
  }) {
    final isSavingsPos = row.savingsSatang >= 0;
    final rowBg = row.isCurrent
        ? accent.withValues(alpha: isDark ? 0.14 : 0.08)
        : Colors.transparent;

    return Material(
      color: rowBg,
      child: InkWell(
        onTap: row.isNavigable && widget.onSelectPeriod != null
            ? () => widget.onSelectPeriod!(row.anchorDate)
            : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              Expanded(
                flex: 19,
                child: Row(
                  children: [
                    if (row.isCurrent) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Expanded(
                      child: Text(
                        useCompact ? row.shortLabel : row.fullLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 12,
                          fontWeight: row.isCurrent ? FontWeight.w700 : FontWeight.w500,
                          color: row.isCurrent ? accent : primaryText,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 18,
                child: Text(
                  _formatAmount(row.incomeSatang, useCompact),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VaultTheme.tabular(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: primaryText,
                  ),
                ),
              ),
              Expanded(
                flex: 18,
                child: Text(
                  _formatAmount(row.expenseSatang, useCompact),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VaultTheme.tabular(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: primaryText,
                  ),
                ),
              ),
              Expanded(
                flex: 19,
                child: Text(
                  _formatAmount(row.savingsSatang, useCompact, showPlus: true),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VaultTheme.tabular(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: row.savingsSatang == 0
                        ? secondaryText
                        : (isSavingsPos ? positive : negative),
                  ),
                ),
              ),
              Expanded(
                flex: 11,
                child: Text(
                  '${row.savingsRatePercent.toStringAsFixed(0)}%',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  style: VaultTheme.tabular(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: row.incomeSatang == 0
                        ? secondaryText
                        : (isSavingsPos ? positive : negative),
                  ),
                ),
              ),
              Expanded(
                flex: 15,
                child: Text(
                  _formatAmount(row.investmentSatang, useCompact),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VaultTheme.tabular(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: secondaryText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryRow({
    required String label,
    required int incomeSatang,
    required int expenseSatang,
    required int savingsSatang,
    required double savingsRatePercent,
    required int investSatang,
    required bool useCompact,
    required Color primaryText,
    required Color secondaryText,
    required Color positive,
    required Color negative,
    required Color backgroundColor,
  }) {
    final isSavingsPos = savingsSatang >= 0;
    return Container(
      color: backgroundColor,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          Expanded(
            flex: 19,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: secondaryText,
                height: 1.3,
              ),
            ),
          ),
          Expanded(
            flex: 18,
            child: Text(
              _formatAmount(incomeSatang, useCompact),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: VaultTheme.tabular(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: primaryText,
              ),
            ),
          ),
          Expanded(
            flex: 18,
            child: Text(
              _formatAmount(expenseSatang, useCompact),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: VaultTheme.tabular(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: primaryText,
              ),
            ),
          ),
          Expanded(
            flex: 19,
            child: Text(
              _formatAmount(savingsSatang, useCompact, showPlus: true),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: VaultTheme.tabular(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: savingsSatang == 0
                    ? secondaryText
                    : (isSavingsPos ? positive : negative),
              ),
            ),
          ),
          Expanded(
            flex: 11,
            child: Text(
              '${savingsRatePercent.toStringAsFixed(0)}%',
              textAlign: TextAlign.end,
              maxLines: 1,
              style: VaultTheme.tabular(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: incomeSatang == 0
                    ? secondaryText
                    : (isSavingsPos ? positive : negative),
              ),
            ),
          ),
          Expanded(
            flex: 15,
            child: Text(
              _formatAmount(investSatang, useCompact),
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: VaultTheme.tabular(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: secondaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
