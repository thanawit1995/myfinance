import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../l10n/app_localizations.dart';
import '../domain/net_worth_trend_engine.dart';

/// Interactive historical Net Worth Trend screen reconstructing end-of-month
/// cash, investments, insurance savings, credit card debt, and liabilities
/// directly from the database ledger.
class NetWorthTrendScreen extends ConsumerStatefulWidget {
  final NetWorthRange initialRange;

  const NetWorthTrendScreen({
    super.key,
    this.initialRange = NetWorthRange.m6,
  });

  @override
  ConsumerState<NetWorthTrendScreen> createState() =>
      _NetWorthTrendScreenState();
}

class _NetWorthTrendScreenState extends ConsumerState<NetWorthTrendScreen> {
  late NetWorthRange _range;
  bool _includeInsurance = true;
  bool _showAssetsLine = true;
  bool _showLiabilitiesLine = true;
  bool _isLandscape = false;

  NetWorthTrendReport? _report;
  bool _isLoading = true;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _range = widget.initialRange;
    _loadData();
  }

  @override
  void dispose() {
    if (_isLandscape) {
      _applyOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  Future<void> _applyOrientations(List<DeviceOrientation> orientations) async {
    try {
      await SystemChrome.setPreferredOrientations(orientations);
    } catch (_) {
      // Safe no-op on platforms/tests that ignore orientation overrides.
    }
  }

  Future<void> _toggleLandscape() async {
    final next = !_isLandscape;
    setState(() => _isLandscape = next);
    if (next) {
      await _applyOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await _applyOrientations(DeviceOrientation.values);
    }
  }

  Future<void> _loadData() async {
    final gen = ++_loadGeneration;
    if (_report == null) {
      setState(() => _isLoading = true);
    }

    try {
      final db = ref.read(databaseProvider);
      final report = await NetWorthTrendEngine.loadFromDatabase(
        db,
        range: _range,
        includeInsuranceSavings: _includeInsurance,
      );
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _report = report;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || gen != _loadGeneration) return;
      setState(() => _isLoading = false);
    }
  }

  String _formatMonthShort(NetWorthMonthPoint point, bool isThai) {
    final dt = DateTime(point.year, point.month, 1);
    final m = DateFormat.MMM(isThai ? 'th' : 'en').format(dt);
    final yy = (point.year % 100).toString().padLeft(2, '0');
    return '$m $yy';
  }

  String _formatMonthFull(NetWorthMonthPoint point, bool isThai) {
    final dt = DateTime(point.year, point.month, 1);
    final m = DateFormat.MMMM(isThai ? 'th' : 'en').format(dt);
    return '$m ${point.year}';
  }

  String _formatSignedMoney(int satang) {
    if (satang > 0) return '+${Money(satang).format(symbol: '฿')}';
    if (satang < 0) return '-${Money(satang.abs()).format(symbol: '฿')}';
    return Money(0).format(symbol: '฿');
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
    final isNarrowMobile = !kIsWeb && MediaQuery.of(context).size.width < 840;

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.surface(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          l10n.netWorthTrendTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (isNarrowMobile || _isLandscape)
            IconButton(
              key: const Key('net_worth_landscape_btn'),
              icon: Icon(
                _isLandscape
                    ? Icons.screen_lock_portrait_rounded
                    : Icons.screen_rotation_rounded,
                size: 20,
                color: _isLandscape
                    ? VaultTheme.accent(context)
                    : VaultTheme.primaryText(context),
              ),
              tooltip: l10n.netWorthTrendLandscapeTooltip,
              onPressed: _toggleLandscape,
            ),
          IconButton(
            icon: Icon(
              Icons.refresh_rounded,
              size: 21,
              color: VaultTheme.primaryText(context),
            ),
            tooltip: l10n.summaryRefresh,
            onPressed: _loadData,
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
        child: _isLoading && _report == null
            ? Center(
                child: CircularProgressIndicator(
                  color: VaultTheme.accent(context),
                ),
              )
            : _report == null || _report!.points.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        l10n.netWorthTrendEmpty,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 14,
                          color: VaultTheme.secondaryText(context),
                        ),
                      ),
                    ),
                  )
                : RefreshIndicator(
                    color: VaultTheme.accent(context),
                    backgroundColor: VaultTheme.surface(context),
                    onRefresh: _loadData,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
                          children: [
                            _buildHeroSummarySection(context, l10n, _report!),
                            const SizedBox(height: 12),
                            _buildControlsBar(context, l10n),
                            const SizedBox(height: 14),
                            _buildChartSection(context, l10n, isThai, _report!),
                            const SizedBox(height: 16),
                            Divider(
                              height: 1,
                              thickness: 0.6,
                              color: border.withValues(alpha: 0.65),
                            ),
                            const SizedBox(height: 10),
                            _buildLatestBreakdownSection(
                              context,
                              l10n,
                              _report!.points.last,
                            ),
                            const SizedBox(height: 10),
                            Divider(
                              height: 1,
                              thickness: 0.6,
                              color: border.withValues(alpha: 0.65),
                            ),
                            const SizedBox(height: 14),
                            _buildMonthlyTableSection(
                              context,
                              l10n,
                              isThai,
                              _report!,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
      ),
    );
  }

  Widget _buildHeroSummarySection(
    BuildContext context,
    AppLocalizations l10n,
    NetWorthTrendReport report,
  ) {
    final border = VaultTheme.border(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final isDark = VaultTheme.isDark(context);

    final isMomPos = report.momDeltaSatang >= 0;
    final momColor = isMomPos ? positive : negative;
    final isYtdPos = report.ytdDeltaSatang >= 0;
    final isAvgPos = report.averageMonthlyChangeSatang >= 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.netWorthTrendSeriesNet,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: VaultTheme.secondaryText(context),
                    height: 1.3,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: momColor.withValues(alpha: isDark ? 0.20 : 0.11),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isMomPos
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      size: 13,
                      color: momColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${_formatSignedMoney(report.momDeltaSatang)} (${isMomPos ? '+' : ''}${report.momDeltaPercent.toStringAsFixed(1)}%)',
                      style: VaultTheme.tabular(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: momColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              Money(report.currentNetWorthSatang).format(symbol: '฿'),
              style: VaultTheme.tabular(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: report.currentNetWorthSatang >= 0
                    ? VaultTheme.primaryText(context)
                    : negative,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Divider(height: 1, thickness: 0.6, color: border.withValues(alpha: 0.6)),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildStatTile(
                context: context,
                label: l10n.netWorthTrendYtdChange,
                value: _formatSignedMoney(report.ytdDeltaSatang),
                valueColor: isYtdPos ? positive : negative,
              ),
              _buildVerticalDivider(border),
              _buildStatTile(
                context: context,
                label: l10n.netWorthTrendAllTimeHigh,
                value: Money(report.allTimeHighSatang).format(symbol: '฿'),
                valueColor: VaultTheme.primaryText(context),
              ),
              _buildVerticalDivider(border),
              _buildStatTile(
                context: context,
                label: l10n.netWorthTrendAvgMonthly,
                value: _formatSignedMoney(report.averageMonthlyChangeSatang),
                valueColor: isAvgPos ? positive : negative,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVerticalDivider(Color border) {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: border,
    );
  }

  Widget _buildStatTile({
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
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlsBar(BuildContext context, AppLocalizations l10n) {
    final accent = VaultTheme.accent(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final isDark = VaultTheme.isDark(context);

    final ranges = [
      (NetWorthRange.m6, l10n.netWorthTrendRange6M, const Key('net_worth_range_m6')),
      (NetWorthRange.y1, l10n.netWorthTrendRange1Y, const Key('net_worth_range_y1')),
      (NetWorthRange.y2, l10n.netWorthTrendRange2Y, const Key('net_worth_range_y2')),
      (NetWorthRange.all, l10n.netWorthTrendRangeAll, const Key('net_worth_range_all')),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Slim borderless range selector strip
        Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            color: surfaceSubtle.withValues(alpha: isDark ? 0.65 : 0.85),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: ranges.map((item) {
              final isSelected = _range == item.$1;
              return Expanded(
                child: Material(
                  color: isSelected
                      ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    key: item.$3,
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      if (_range == item.$1) return;
                      setState(() => _range = item.$1);
                      _loadData();
                    },
                    child: Container(
                      height: 30,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          item.$2,
                          maxLines: 1,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 12,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected
                                ? accent
                                : VaultTheme.secondaryText(context),
                            height: 1.25,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),

        // Compact single-row series + insurance toggle pills
        Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildCompactTogglePill(
                  context: context,
                  pillKey: const Key('net_worth_show_assets_chip'),
                  label: l10n.netWorthTrendSeriesAssets,
                  selected: _showAssetsLine,
                  color: positive,
                  onTap: () =>
                      setState(() => _showAssetsLine = !_showAssetsLine),
                ),
                const SizedBox(width: 6),
                _buildCompactTogglePill(
                  context: context,
                  pillKey: const Key('net_worth_show_liabilities_chip'),
                  label: l10n.netWorthTrendSeriesLiabilities,
                  selected: _showLiabilitiesLine,
                  color: negative,
                  onTap: () => setState(
                      () => _showLiabilitiesLine = !_showLiabilitiesLine),
                ),
                const SizedBox(width: 6),
                _buildCompactTogglePill(
                  context: context,
                  pillKey: const Key('net_worth_include_insurance_chip'),
                  label: l10n.netWorthTrendIncludeInsurance,
                  selected: _includeInsurance,
                  color: accent,
                  onTap: () {
                    setState(() => _includeInsurance = !_includeInsurance);
                    _loadData();
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactTogglePill({
    required BuildContext context,
    required Key pillKey,
    required String label,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = VaultTheme.isDark(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final inactiveColor = VaultTheme.secondaryText(context);

    return Material(
      color: selected
          ? color.withValues(alpha: isDark ? 0.22 : 0.12)
          : surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.75),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: pillKey,
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 12.5,
                color: selected ? color : inactiveColor.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 4),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? color : inactiveColor,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChartSection(
    BuildContext context,
    AppLocalizations l10n,
    bool isThai,
    NetWorthTrendReport report,
  ) {
    final bg = VaultTheme.background(context);
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final isDark = VaultTheme.isDark(context);

    final points = report.points;
    final netSpots = <FlSpot>[];
    final assetSpots = <FlSpot>[];
    final debtSpots = <FlSpot>[];

    double minY = double.infinity;
    double maxY = double.negativeInfinity;

    for (int i = 0; i < points.length; i++) {
      final p = points[i];
      final x = i.toDouble();
      final nw = p.netWorthSatang(includeInsurance: _includeInsurance).toDouble();
      netSpots.add(FlSpot(x, nw));
      minY = math.min(minY, nw);
      maxY = math.max(maxY, nw);

      if (_showAssetsLine) {
        final a =
            p.totalAssetsSatang(includeInsurance: _includeInsurance).toDouble();
        assetSpots.add(FlSpot(x, a));
        minY = math.min(minY, a);
        maxY = math.max(maxY, a);
      }
      if (_showLiabilitiesLine) {
        final d = p.totalLiabilitiesSatang.toDouble();
        debtSpots.add(FlSpot(x, d));
        minY = math.min(minY, d);
        maxY = math.max(maxY, d);
      }
    }

    // Guarantee non-zero Y span so fl_chart never divides by zero on flat/empty series
    if (!minY.isFinite || !maxY.isFinite) {
      minY = 0;
      maxY = 100000;
    } else if ((maxY - minY).abs() < 1000) {
      final center = (minY + maxY) / 2;
      minY = center - 50000;
      maxY = center + 50000;
    } else {
      final span = maxY - minY;
      minY -= span * 0.12;
      maxY += span * 0.14;
    }

    final yInterval = math.max(1.0, (maxY - minY) / 4.0);
    final xStep = points.length <= 4
        ? 1
        : (points.length <= 8
            ? 2
            : (points.length <= 14 ? 3 : (points.length / 5).ceil()));

    final chartHeight = _isLandscape ? 230.0 : 244.0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 8, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Legend row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _buildLegendDot(context, accent, l10n.netWorthTrendSeriesNet),
                if (_showAssetsLine)
                  _buildLegendDot(
                      context, positive, l10n.netWorthTrendSeriesAssets),
                if (_showLiabilitiesLine)
                  _buildLegendDot(
                      context, negative, l10n.netWorthTrendSeriesLiabilities),
              ],
            ),
          ),
          const SizedBox(height: 14),

          SizedBox(
            height: chartHeight,
            child: LineChart(
              duration: Duration.zero,
              LineChartData(
                minX: 0,
                maxX: math.max(1, points.length - 1).toDouble(),
                minY: minY,
                maxY: maxY,
                clipData: const FlClipData.none(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: yInterval,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: border.withValues(alpha: 0.55),
                    strokeWidth: 0.75,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 48,
                      interval: yInterval,
                      getTitlesWidget: (val, meta) {
                        if (val == meta.min || val == meta.max) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 6,
                          child: Text(
                            NetWorthTrendEngine.formatAxisCompact(val.round()),
                            style: VaultTheme.tabular(
                              fontSize: 10,
                              color: VaultTheme.secondaryText(context),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 1,
                      getTitlesWidget: (val, meta) {
                        if ((val - val.round()).abs() > 0.01) {
                          return const SizedBox.shrink();
                        }
                        final idx = val.round();
                        if (idx < 0 || idx >= points.length) {
                          return const SizedBox.shrink();
                        }
                        final showLabel = idx == 0 ||
                            idx == points.length - 1 ||
                            (idx % xStep == 0 && points.length - 1 - idx >= xStep);
                        if (!showLabel) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 8,
                          fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                          child: Text(
                            _formatMonthShort(points[idx], isThai),
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 10,
                              color: VaultTheme.secondaryText(context),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  handleBuiltInTouches: true,
                  touchTooltipData: LineTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => isDark
                        ? const Color(0xFF1F242D)
                        : const Color(0xFF1E293B),
                    getTooltipItems: (touchedSpots) {
                      if (touchedSpots.isEmpty) return [];
                      final idx = touchedSpots.first.x
                          .round()
                          .clamp(0, points.length - 1);
                      final pt = points[idx];
                      final header = _formatMonthFull(pt, isThai);
                      final nwStr = Money(
                        pt.netWorthSatang(includeInsurance: _includeInsurance),
                      ).format(symbol: '฿');
                      final assetsStr = Money(
                        pt.totalAssetsSatang(includeInsurance: _includeInsurance),
                      ).format(symbol: '฿');
                      final debtStr = Money(pt.totalLiabilitiesSatang)
                          .format(symbol: '฿');

                      return touchedSpots.asMap().entries.map((entry) {
                        if (entry.key == 0) {
                          return LineTooltipItem(
                            '$header\n${l10n.netWorthTrendSeriesNet}: $nwStr\n${l10n.netWorthTrendSeriesAssets}: $assetsStr\n${l10n.netWorthTrendSeriesLiabilities}: $debtStr',
                            const TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          );
                        }
                        return null;
                      }).toList();
                    },
                  ),
                ),
                lineBarsData: [
                  if (_showAssetsLine)
                    LineChartBarData(
                      spots: assetSpots,
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: positive.withValues(alpha: 0.8),
                      barWidth: 2.0,
                      dashArray: [5, 4],
                      dotData: const FlDotData(show: false),
                    ),
                  if (_showLiabilitiesLine)
                    LineChartBarData(
                      spots: debtSpots,
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: negative.withValues(alpha: 0.85),
                      barWidth: 2.0,
                      dashArray: [4, 4],
                      dotData: const FlDotData(show: false),
                    ),
                  LineChartBarData(
                    spots: netSpots,
                    isCurved: true,
                    preventCurveOverShooting: true,
                    color: accent,
                    barWidth: 3.0,
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          accent.withValues(alpha: isDark ? 0.24 : 0.16),
                          accent.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                    dotData: FlDotData(
                      show: points.length <= 12,
                      getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                        radius: spot.x == points.length - 1 ? 4.5 : 2.8,
                        color: accent,
                        strokeWidth: 1.5,
                        strokeColor: bg,
                      ),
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

  Widget _buildLegendDot(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: VaultTheme.secondaryText(context),
          ),
        ),
      ],
    );
  }

  Widget _buildLatestBreakdownSection(
    BuildContext context,
    AppLocalizations l10n,
    NetWorthMonthPoint latest,
  ) {
    final border = VaultTheme.border(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final accent = VaultTheme.accent(context);

    final rows = [
      (
        l10n.netWorthTrendBreakdownCash,
        latest.cashSatang,
        Icons.account_balance_wallet_outlined,
        accent,
      ),
      (
        l10n.netWorthTrendBreakdownInvest,
        latest.investmentSatang,
        Icons.candlestick_chart_outlined,
        positive,
      ),
      if (_includeInsurance)
        (
          l10n.netWorthTrendBreakdownInsurance,
          latest.insuranceSavingsSatang,
          Icons.shield_outlined,
          positive,
        ),
      (
        l10n.netWorthTrendBreakdownDebt,
        -latest.totalLiabilitiesSatang,
        Icons.credit_card_outlined,
        negative,
      ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Icon(rows[i].$3, size: 18, color: rows[i].$4),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      rows[i].$1,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: VaultTheme.primaryText(context),
                        height: 1.3,
                      ),
                    ),
                  ),
                  Text(
                    rows[i].$2 < 0
                        ? '-${Money(rows[i].$2.abs()).format(symbol: '฿')}'
                        : Money(rows[i].$2).format(symbol: '฿'),
                    style: VaultTheme.tabular(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: rows[i].$2 < 0
                          ? negative
                          : VaultTheme.primaryText(context),
                    ),
                  ),
                ],
              ),
            ),
            if (i < rows.length - 1)
              Divider(
                height: 1,
                thickness: 0.5,
                color: border.withValues(alpha: 0.45),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildMonthlyTableSection(
    BuildContext context,
    AppLocalizations l10n,
    bool isThai,
    NetWorthTrendReport report,
  ) {
    final border = VaultTheme.border(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final reversed = report.points.reversed.toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.netWorthTrendMonthlyTable,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: VaultTheme.primaryText(context),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 6),
          for (int i = 0; i < reversed.length; i++) ...[
            Builder(
              builder: (context) {
                final pt = reversed[i];
                final prevPt =
                    i + 1 < reversed.length ? reversed[i + 1] : null;
                final nw =
                    pt.netWorthSatang(includeInsurance: _includeInsurance);
                final prevNw = prevPt
                    ?.netWorthSatang(includeInsurance: _includeInsurance);
                final delta = prevNw != null ? nw - prevNw : null;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _formatMonthFull(pt, isThai),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: VaultTheme.primaryText(context),
                                height: 1.3,
                              ),
                            ),
                            Text(
                              '${l10n.netWorthTrendSeriesAssets} ${NetWorthTrendEngine.formatAxisCompact(pt.totalAssetsSatang(includeInsurance: _includeInsurance))} • ${l10n.netWorthTrendSeriesLiabilities} ${NetWorthTrendEngine.formatAxisCompact(pt.totalLiabilitiesSatang)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 11,
                                color: VaultTheme.secondaryText(context),
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            Money(nw).format(symbol: '฿'),
                            style: VaultTheme.tabular(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: nw >= 0
                                  ? VaultTheme.primaryText(context)
                                  : negative,
                            ),
                          ),
                          if (delta != null)
                            Text(
                              _formatSignedMoney(delta),
                              style: VaultTheme.tabular(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: delta >= 0 ? positive : negative,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            if (i < reversed.length - 1)
              Divider(
                height: 1,
                thickness: 0.5,
                color: border.withValues(alpha: 0.45),
              ),
          ],
        ],
      ),
    );
  }
}
