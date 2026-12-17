import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';

class ExpenseTrendProjectionCard extends StatelessWidget {
  final Map<int, int> dailyExpenses; // day (1..currentDay) -> satang
  final int currentDay;
  final int daysInMonth;
  final int totalExpenseSatang;
  final int totalBudgetSatang;
  final VoidCallback? onTap;

  const ExpenseTrendProjectionCard({
    super.key,
    required this.dailyExpenses,
    required this.currentDay,
    required this.daysInMonth,
    required this.totalExpenseSatang,
    required this.totalBudgetSatang,
    this.onTap,
  });

  static const List<double> _niceYSteps = [
    100,
    200,
    250,
    500,
    1000,
    2000,
    2500,
    5000,
    10000,
    20000,
    25000,
    50000,
    100000,
    200000,
    500000,
    1000000,
    2000000,
    5000000,
  ];

  /// Computes a clean upper Y bound and grid/label interval so small charts
  /// (such as ฿0.00) never produce duplicate rounded labels like `1k, 1k, 1k`.
  static ({double maxY, double interval}) computeYAxis(double rawMaxY) {
    if (rawMaxY <= 1000.0) {
      return (maxY: 1000.0, interval: 500.0);
    }
    for (final step in _niceYSteps) {
      if (rawMaxY / step <= 4) {
        final alignedMax = (rawMaxY / step).ceil() * step;
        return (maxY: alignedMax.toDouble(), interval: step);
      }
    }
    final fallbackStep = (rawMaxY / 4).ceilToDouble();
    final alignedMax = (rawMaxY / fallbackStep).ceil() * fallbackStep;
    return (maxY: alignedMax.toDouble(), interval: fallbackStep);
  }

  /// Formats a Y-axis value compactly without trailing `.0`.
  static String formatYAxisLabel(double val) {
    if (val >= 1000000) {
      final m = val / 1000000;
      return '${m == m.roundToDouble() ? m.toInt().toString() : m.toStringAsFixed(1)}M';
    }
    if (val >= 1000) {
      final k = val / 1000;
      return '${k == k.roundToDouble() ? k.toInt().toString() : k.toStringAsFixed(1)}k';
    }
    return '${val.round()}';
  }

  @override
  Widget build(BuildContext context) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isLumi = VaultTheme.isLumi(context);
    final isDark = VaultTheme.isDark(context);

    // 1. Calculate actual cumulative expenses up to currentDay
    final List<FlSpot> actualSpots = [];
    int runningSumSatang = 0;
    for (int day = 1; day <= currentDay; day++) {
      final dayAmount = dailyExpenses[day] ?? 0;
      runningSumSatang += dayAmount;
      actualSpots.add(FlSpot(day.toDouble(), runningSumSatang / 100.0));
    }

    // Edge case: if day 1 hasn't recorded yet, ensure starting at day 1
    if (actualSpots.isEmpty) {
      actualSpots.add(const FlSpot(1, 0));
    }

    // 2. Projected cumulative expenses from currentDay to daysInMonth
    final List<FlSpot> projectedSpots = [];
    final int safeCurrentDay = currentDay > 0 ? currentDay : 1;
    final int dailyAverageSatang = (runningSumSatang / safeCurrentDay).round();
    final int remainingDays = (daysInMonth - currentDay).clamp(0, 31);
    final int projectedEndSatang = runningSumSatang + (dailyAverageSatang * remainingDays);

    if (currentDay < daysInMonth) {
      // Connects from the last actual spot to future days
      projectedSpots.add(FlSpot(currentDay.toDouble(), runningSumSatang / 100.0));
      for (int day = currentDay + 1; day <= daysInMonth; day++) {
        final projectedSatang = runningSumSatang + (dailyAverageSatang * (day - currentDay));
        projectedSpots.add(FlSpot(day.toDouble(), projectedSatang / 100.0));
      }
    }

    // 3. Determine status vs budget
    final bool hasBudget = totalBudgetSatang > 0;
    final bool isOverBudgetProjected = hasBudget && (projectedEndSatang > totalBudgetSatang);
    final int diffSatang = (projectedEndSatang - totalBudgetSatang).abs();

    // Max Y calculation to give comfortable headroom for lines and labels
    double rawMaxY = 1000.0;
    if (hasBudget) {
      rawMaxY = (totalBudgetSatang / 100.0);
    }
    if (projectedEndSatang / 100.0 > rawMaxY) {
      rawMaxY = projectedEndSatang / 100.0;
    }
    if (runningSumSatang / 100.0 > rawMaxY) {
      rawMaxY = runningSumSatang / 100.0;
    }
    // Add 18% headroom when data exceeds baseline 1000
    if (rawMaxY > 1000.0) {
      rawMaxY = rawMaxY * 1.18;
    } else if (hasBudget || runningSumSatang > 0 || projectedEndSatang > 0) {
      rawMaxY = rawMaxY <= 0 ? 1000.0 : (rawMaxY * 1.18);
    }
    final yAxis = computeYAxis(rawMaxY);

    // Color definitions
    final actualColor = isLumi
        ? (isDark ? const Color(0xFFFF7EAE) : const Color(0xFFFF4081))
        : VaultTheme.accent(context);

    final projectedColor = isOverBudgetProjected
        ? const Color(0xFFFF5252) // Warning red if predicted to bust budget
        : (isLumi
            ? (isDark ? const Color(0xFF81D4FA) : const Color(0xFF0288D1))
            : const Color(0xFFFFB74D)); // Orange / amber / cyan

    final budgetLineColor = isDark
        ? Colors.white.withValues(alpha: 0.35)
        : Colors.black.withValues(alpha: 0.28);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row: Title & Projected Badge (tappable to view monthly report)
          GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  Icons.trending_up_rounded,
                  size: 18,
                  color: actualColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isThai ? 'แนวโน้มรายจ่าย' : 'Expense Trend',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: VaultTheme.primaryText(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: isDark
                        ? const Color(0xFF9E8FA0)
                        : const Color(0xFFB5A1AF),
                  ),
                if (hasBudget)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isOverBudgetProjected
                          ? (isDark ? const Color(0xFF3E1C22) : const Color(0xFFFFEBEE))
                          : (isDark ? const Color(0xFF1B3326) : const Color(0xFFE8F5E9)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isOverBudgetProjected
                              ? Icons.warning_amber_rounded
                              : Icons.check_circle_outline_rounded,
                          size: 13,
                          color: isOverBudgetProjected
                              ? const Color(0xFFFF5252)
                              : const Color(0xFF4CAF50),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isOverBudgetProjected
                              ? (isThai ? 'เสี่ยงเกินงบ' : 'Risk Over')
                              : (isThai ? 'ตามเป้าหมาย' : 'On Track'),
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: isOverBudgetProjected
                                ? const Color(0xFFFF5252)
                                : const Color(0xFF4CAF50),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Key Metrics: Actual so far (burn rate) vs Projected End of Month
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: actualColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            isThai ? 'ใช้จริงถึงวันที่ $currentDay' : 'Actual to Day $currentDay',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 11,
                              color: VaultTheme.secondaryText(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Money(runningSumSatang).format(symbol: '฿'),
                        style: VaultTheme.tabular(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${isThai ? 'เฉลี่ยวันละ' : 'Avg/day'} ${Money(dailyAverageSatang).format(symbol: '฿')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 10,
                        color: VaultTheme.mutedText(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 3,
                          decoration: BoxDecoration(
                            color: projectedColor,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            isThai ? 'คาดการณ์สิ้นเดือน' : 'Projected End',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 11,
                              color: VaultTheme.secondaryText(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Money(projectedEndSatang).format(symbol: '฿'),
                        style: VaultTheme.tabular(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: projectedColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      hasBudget
                          ? (isOverBudgetProjected
                              ? '${isThai ? 'เกินงบ' : 'Over'} +${Money(diffSatang).format(symbol: '฿')}'
                              : '${isThai ? 'เหลืองบ' : 'Under'} ${Money(diffSatang).format(symbol: '฿')}')
                          : (isThai ? 'ไม่มีเพดานงบ' : 'No budget set'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isOverBudgetProjected
                            ? const Color(0xFFFF5252)
                            : (hasBudget ? const Color(0xFF4CAF50) : VaultTheme.mutedText(context)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // The Line Chart
          SizedBox(
            height: 158,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: LineChart(
                LineChartData(
                  minX: 1,
                  maxX: daysInMonth.toDouble(),
                  minY: 0,
                  maxY: yAxis.maxY,
                  clipData: const FlClipData.none(),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: yAxis.interval,
                    getDrawingHorizontalLine: (val) => FlLine(
                      color: VaultTheme.border(context).withValues(alpha: 0.4),
                      strokeWidth: 0.7,
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 42,
                        interval: yAxis.interval,
                        getTitlesWidget: (val, meta) {
                          if (val <= 0) return const SizedBox.shrink();
                          return SideTitleWidget(
                            meta: meta,
                            space: 6,
                            child: Text(
                              formatYAxisLabel(val),
                              style: TextStyle(
                                fontSize: 9.5,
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
                          final day = val.round();
                          if (day == 1 || day == 10 || day == 20 || day == daysInMonth) {
                            return SideTitleWidget(
                              meta: meta,
                              space: 8,
                              fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                              child: Text(
                                '$day',
                                style: TextStyle(
                                  fontSize: 9.5,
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
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    if (hasBudget)
                      HorizontalLine(
                        y: totalBudgetSatang / 100.0,
                        color: budgetLineColor,
                        strokeWidth: 1.2,
                        dashArray: [4, 4],
                        label: HorizontalLineLabel(
                          show: true,
                          alignment: Alignment.topRight,
                          padding: const EdgeInsets.only(right: 6, bottom: 2),
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: VaultTheme.secondaryText(context),
                          ),
                          labelResolver: (line) => isThai
                              ? 'งบ ${Money(totalBudgetSatang).format(symbol: '฿')}'
                              : 'Budget ${Money(totalBudgetSatang).format(symbol: '฿')}',
                        ),
                      ),
                  ],
                ),
                lineBarsData: [
                  // Actual expense line (Solid)
                  LineChartBarData(
                    spots: actualSpots,
                    isCurved: false,
                    color: actualColor,
                    barWidth: 2.8,
                    dotData: FlDotData(
                      show: true,
                      checkToShowDot: (spot, barData) {
                        // Only show dot at day 1 and currentDay to avoid visual clutter
                        return spot.x == 1 || spot.x == currentDay;
                      },
                      getDotPainter: (spot, percent, barData, index) {
                        return FlDotCirclePainter(
                          radius: 3.5,
                          color: actualColor,
                          strokeWidth: 1.5,
                          strokeColor: Colors.white,
                        );
                      },
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      color: actualColor.withValues(alpha: 0.12),
                    ),
                  ),

                  // Projected expense line (Dashed)
                  if (projectedSpots.isNotEmpty)
                    LineChartBarData(
                      spots: projectedSpots,
                      isCurved: false,
                      color: projectedColor,
                      barWidth: 2.2,
                      dashArray: [6, 4],
                      dotData: FlDotData(
                        show: true,
                        checkToShowDot: (spot, barData) => spot.x == daysInMonth,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 3.5,
                            color: projectedColor,
                            strokeWidth: 1.5,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        color: projectedColor.withValues(alpha: 0.05),
                      ),
                    ),
                ],
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    tooltipMargin: 10,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((barSpot) {
                        final isActual = barSpot.barIndex == 0;
                        final day = barSpot.x.toInt();
                        final amountSatang = (barSpot.y * 100).round();
                        return LineTooltipItem(
                          '${isThai ? "วันที่" : "Day"} $day: ${Money(amountSatang).format(symbol: "฿")}\n(${isActual ? (isThai ? "ใช้จริง" : "Actual") : (isThai ? "คาดการณ์" : "Projected")})',
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }
}
