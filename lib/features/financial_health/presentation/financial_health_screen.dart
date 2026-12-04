import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../domain/models/health_metric_result.dart';
import '../domain/run_rate_calculator.dart';
import 'health_settings_dialog.dart';
import 'metric_detail_sheet.dart';

class FinancialHealthScreen extends ConsumerStatefulWidget {
  const FinancialHealthScreen({super.key});

  @override
  ConsumerState<FinancialHealthScreen> createState() => _FinancialHealthScreenState();
}

class _FinancialHealthScreenState extends ConsumerState<FinancialHealthScreen> {
  void _refresh() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final dao = ref.watch(financialHealthDaoProvider);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final hairlineColor = border.withValues(alpha: isDark ? 0.45 : 0.65);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.background(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          isThai ? 'สุขภาพการเงินและพยากรณ์เงิน' : 'Financial Health & Forecast',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.tune_rounded, color: accent),
            tooltip: isThai ? 'ตั้งค่าเกณฑ์สุขภาพการเงิน' : 'Health Metric Settings',
            onPressed: () async {
              final updated = await HealthSettingsDialog.show(context);
              if (updated == true) _refresh();
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.7, color: hairlineColor),
        ),
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () async => _refresh(),
          child: FutureBuilder(
            future: Future.wait([
              dao.getFinancialHealthSummary(isThai: isThai),
              dao.getRunRateForecast(),
            ]),
            builder: (context, AsyncSnapshot<List<dynamic>> snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      isThai ? 'เกิดข้อผิดพลาด: ${snapshot.error}' : 'Error: ${snapshot.error}',
                      style: TextStyle(color: secondaryText),
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }

              final summary = snapshot.data![0] as FinancialHealthSummary;
              final forecast = snapshot.data![1] as RunRateForecast;

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
                    children: [
                      // 1. Overall Score Hero Container
                      _buildScoreHeroCard(context, summary),
                      const SizedBox(height: 12),

                      // 2. Run-rate Forecasting Container
                      _buildRunRateCard(context, forecast),
                      const SizedBox(height: 20),

                      // 3. Section Header: 8 Core Financial Metrics
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isThai ? 'ตัวชี้วัด 8 ด้าน (Financial Metrics)' : '8 Financial Health Metrics',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: primaryText,
                              ),
                            ),
                          ),
                          Text(
                            isThai ? 'แตะเพื่อดูสูตร' : 'Tap for details',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Divider(height: 1, thickness: 0.7, color: hairlineColor),

                      // 4. Minimal Flat List of 8 Metrics
                      ...summary.metrics.asMap().entries.map((entry) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildMetricRow(context, entry.value),
                            if (entry.key < summary.metrics.length - 1)
                              Divider(height: 1, indent: 52, thickness: 0.6, color: hairlineColor),
                          ],
                        );
                      }),
                      const SizedBox(height: 18),

                      // 5. Prioritized Recommendations
                      if (summary.prioritizedRecommendations.isNotEmpty)
                        _buildRecommendationsCard(context, summary.prioritizedRecommendations),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildScoreHeroCard(BuildContext context, FinancialHealthSummary summary) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final border = VaultTheme.border(context);
    final score = summary.totalScore;
    final scoreColor = _getGradeColor(context, score, isDark);
    final gradeLabel = _getGradeLabel(score, isThai);

    final liqScore = summary.metrics.where((m) => m.metricIndex == 1 || m.metricIndex == 2).fold(0, (s, m) => s + m.score);
    final debtScore = summary.metrics.where((m) => m.metricIndex == 3 || m.metricIndex == 4).fold(0, (s, m) => s + m.score);
    final savScore = summary.metrics.where((m) => m.metricIndex == 5 || m.metricIndex == 6).fold(0, (s, m) => s + m.score);
    final insScore = summary.metrics.where((m) => m.metricIndex == 7 || m.metricIndex == 8).fold(0, (s, m) => s + m.score);

    final liqColor = isDark ? Colors.lightBlue.shade300 : Colors.blue.shade700;
    final debtColor = isDark ? Colors.deepOrange.shade300 : Colors.deepOrange.shade700;
    final savColor = VaultTheme.positive(context);
    final insColor = isDark ? Colors.purple.shade200 : Colors.purple.shade700;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VaultTheme.surface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border.withValues(alpha: isDark ? 0.55 : 0.75), width: 0.8),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: scoreColor, width: 3.5),
                  color: scoreColor.withValues(alpha: isDark ? 0.16 : 0.08),
                ),
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$score',
                      style: VaultTheme.tabular(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: scoreColor,
                      ),
                    ),
                    Text(
                      '/ 100',
                      style: TextStyle(fontSize: 10, color: secondaryText),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isThai ? 'คะแนนสุขภาพการเงินรวม' : 'Overall Health Score',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        color: secondaryText,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      gradeLabel,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: scoreColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: (score / 100).clamp(0.0, 1.0),
                        minHeight: 7,
                        backgroundColor: VaultTheme.surfaceSubtle(context),
                        valueColor: AlwaysStoppedAnimation<Color>(scoreColor),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, thickness: 0.7, color: border.withValues(alpha: 0.6)),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildPillarTile(context, isThai ? 'สภาพคล่อง' : 'Liquidity', liqScore, 30, liqColor, primaryText),
              Container(height: 28, width: 0.7, color: border.withValues(alpha: 0.6)),
              _buildPillarTile(context, isThai ? 'หนี้สิน' : 'Debt', debtScore, 30, debtColor, primaryText),
              Container(height: 28, width: 0.7, color: border.withValues(alpha: 0.6)),
              _buildPillarTile(context, isThai ? 'ออม/ลงทุน' : 'Savings', savScore, 20, savColor, primaryText),
              Container(height: 28, width: 0.7, color: border.withValues(alpha: 0.6)),
              _buildPillarTile(context, isThai ? 'คุ้มครอง' : 'Insurance', insScore, 20, insColor, primaryText),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPillarTile(
    BuildContext context,
    String label,
    int score,
    int maxScore,
    Color color,
    Color primaryText,
  ) {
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
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$score/$maxScore',
              style: VaultTheme.tabular(fontSize: 13.5, fontWeight: FontWeight.w700, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRunRateCard(BuildContext context, RunRateForecast forecast) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final isOverBudget = forecast.varianceSatang > 0;
    final varianceColor = isOverBudget ? VaultTheme.negative(context) : VaultTheme.positive(context);
    final warnColor = isDark ? Colors.amber.shade300 : Colors.amber.shade800;
    final variancePct = forecast.monthlyBudgetLimitSatang > 0
        ? (forecast.varianceSatang / forecast.monthlyBudgetLimitSatang * 100).abs()
        : 0.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VaultTheme.surface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border.withValues(alpha: isDark ? 0.55 : 0.75), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.20 : 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(Icons.speed_rounded, color: accent, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isThai ? 'พยากรณ์การใช้เงิน (Run-rate Forecast)' : 'Spending Forecast (Run-rate)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: primaryText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isThai ? 'คาดการณ์สิ้นเดือนนี้' : 'Projected End of Month',
                      style: TextStyle(fontSize: 11.5, color: secondaryText),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Money(forecast.projectedMonthEndSatang).format(symbol: '฿'),
                        style: VaultTheme.tabular(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: isOverBudget ? VaultTheme.negative(context) : primaryText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    isThai ? 'เพดานงบประมาณ' : 'Monthly Budget',
                    style: TextStyle(fontSize: 11.5, color: secondaryText),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    Money(forecast.monthlyBudgetLimitSatang).format(symbol: '฿'),
                    style: VaultTheme.tabular(fontSize: 15.5, fontWeight: FontWeight.w700, color: primaryText),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: forecast.monthlyBudgetLimitSatang > 0
                  ? (forecast.projectedMonthEndSatang / forecast.monthlyBudgetLimitSatang).clamp(0.0, 1.0)
                  : 0.0,
              minHeight: 7,
              backgroundColor: VaultTheme.surfaceSubtle(context),
              valueColor: AlwaysStoppedAnimation<Color>(
                isOverBudget
                    ? VaultTheme.negative(context)
                    : (forecast.varianceSatang == 0 ? VaultTheme.positive(context) : warnColor),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            runSpacing: 4,
            children: [
              Text(
                '${isThai ? "ใช้ไปแล้ว" : "Spent"}: ${Money(forecast.accumulatedExpenseSatang).format(symbol: '฿')}',
                style: VaultTheme.tabular(fontSize: 12, color: secondaryText),
              ),
              Text(
                '${isThai ? "ส่วนต่างงบ" : "Variance"}: ${isOverBudget ? "+" : ""}${Money(forecast.varianceSatang).format(symbol: '฿')} (${variancePct.toStringAsFixed(1)}%)',
                style: VaultTheme.tabular(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: varianceColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, thickness: 0.7, color: border.withValues(alpha: 0.6)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isThai ? 'วงเงินที่ควรใช้ต่อวัน (เพื่อให้ไม่เกินงบ)' : 'Target Daily Spend (To Stay On Budget)',
                      style: TextStyle(fontSize: 11.5, color: secondaryText),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${Money(forecast.recommendedDailySpendSatang).format(symbol: '฿')} / ${isThai ? "วัน" : "day"}',
                      style: VaultTheme.tabular(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: forecast.recommendedDailySpendSatang <= 0
                            ? VaultTheme.negative(context)
                            : VaultTheme.positive(context),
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
                    isThai ? 'เหลืออีก' : 'Remaining',
                    style: TextStyle(fontSize: 11.5, color: secondaryText),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${forecast.remainingDaysInMonth} ${isThai ? "วัน" : "days"}',
                    style: VaultTheme.tabular(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: primaryText,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricRow(BuildContext context, HealthMetricResult m) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final statusColor = _getStatusColor(context, m.status, isDark);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => MetricDetailSheet.show(context, m),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: statusColor.withValues(alpha: isDark ? 0.20 : 0.12),
                ),
                child: Icon(_getStatusIcon(m.status), color: statusColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            m.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: primaryText,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${m.score}/${m.maxScore}',
                          style: VaultTheme.tabular(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${isThai ? "ปัจจุบัน" : "Current"}: ${m.formattedValue} · ${isThai ? "เป้า" : "Target"}: ${m.targetThreshold}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VaultTheme.tabular(
                        fontSize: 11.5,
                        color: secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 18, color: secondaryText),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecommendationsCard(BuildContext context, List<String> recs) {
    final isDark = VaultTheme.isDark(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final warnColor = isDark ? Colors.amber.shade300 : Colors.amber.shade900;
    final primaryText = VaultTheme.primaryText(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: warnColor.withValues(alpha: isDark ? 0.13 : 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: warnColor.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tips_and_updates_outlined, color: warnColor, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isThai ? 'ข้อแนะนำเพื่อสุขภาพการเงินที่ดีขึ้น' : 'Financial Health Recommendations',
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: warnColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...recs.map(
            (r) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: TextStyle(fontWeight: FontWeight.bold, color: warnColor)),
                  Expanded(
                    child: Text(
                      r,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        color: primaryText,
                        height: 1.35,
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

  Color _getGradeColor(BuildContext context, int score, bool isDark) {
    if (score >= 80) return VaultTheme.positive(context);
    if (score >= 60) return isDark ? Colors.lightBlue.shade300 : Colors.blue.shade700;
    if (score >= 40) return isDark ? Colors.amber.shade300 : Colors.amber.shade800;
    return VaultTheme.negative(context);
  }

  String _getGradeLabel(int score, [bool isThai = true]) {
    if (score >= 80) return isThai ? 'ยอดเยี่ยม (สุขภาพการเงินแข็งแกร่ง)' : 'Excellent (Strong)';
    if (score >= 60) return isThai ? 'ดี (มีความมั่นคง)' : 'Good (Stable)';
    if (score >= 40) return isThai ? 'ปานกลาง (มีจุดที่ควรเฝ้าระวัง)' : 'Moderate (Watchlist)';
    return isThai ? 'ควรปรับปรุง (มีความเสี่ยงทางการเงิน)' : 'Needs Improvement (High Risk)';
  }

  Color _getStatusColor(BuildContext context, HealthStatus status, bool isDark) {
    switch (status) {
      case HealthStatus.pass:
        return VaultTheme.positive(context);
      case HealthStatus.warning:
        return isDark ? Colors.amber.shade300 : Colors.amber.shade800;
      case HealthStatus.fail:
        return VaultTheme.negative(context);
    }
  }

  IconData _getStatusIcon(HealthStatus status) {
    switch (status) {
      case HealthStatus.pass:
        return Icons.check_circle_rounded;
      case HealthStatus.warning:
        return Icons.warning_amber_rounded;
      case HealthStatus.fail:
        return Icons.error_outline_rounded;
    }
  }
}
