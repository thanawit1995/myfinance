import 'package:flutter/material.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../domain/models/health_metric_result.dart';

class MetricDetailSheet extends StatelessWidget {
  final HealthMetricResult metric;
  final bool isBottomSheet;

  const MetricDetailSheet({
    super.key,
    required this.metric,
    this.isBottomSheet = true,
  });

  static Future<void> show(BuildContext context, HealthMetricResult metric) {
    return showAdaptiveFormModal<void>(
      context: context,
      builder: (_, isBottomSheet) => MetricDetailSheet(
        metric: metric,
        isBottomSheet: isBottomSheet,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final statusColor = _getStatusColor(context, metric.status, isDark);

    return AdaptiveFormModalShell(
      isBottomSheet: isBottomSheet,
      title: metric.title,
      subtitle: '${isThai ? "ตัวชี้วัดที่" : "Metric #"} ${metric.metricIndex} · ${metric.code.toUpperCase()}',
      leadingIcon: _getStatusIcon(metric.status),
      accentColor: statusColor,
      maxDialogWidth: 540,
      titleTrailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: isDark ? 0.22 : 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: statusColor.withValues(alpha: 0.4), width: 0.8),
        ),
        child: Text(
          _getStatusLabel(metric.status, isThai),
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: statusColor,
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (metric.subtitle.isNotEmpty) ...[
            Text(
              metric.subtitle,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12.5,
                color: secondaryText,
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Score, Current, Target Summary Strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(
              color: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.55 : 0.60),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border.withValues(alpha: 0.55), width: 0.7),
            ),
            child: Row(
              children: [
                _buildStatColumn(
                  context,
                  label: isThai ? 'คะแนนที่ได้' : 'Score',
                  value: '${metric.score} / ${metric.maxScore}',
                  valueColor: statusColor,
                ),
                Container(height: 30, width: 0.8, color: border.withValues(alpha: 0.7)),
                _buildStatColumn(
                  context,
                  label: isThai ? 'ค่าปัจจุบัน' : 'Current',
                  value: metric.formattedValue,
                  valueColor: primaryText,
                ),
                Container(height: 30, width: 0.8, color: border.withValues(alpha: 0.7)),
                _buildStatColumn(
                  context,
                  label: isThai ? 'เกณฑ์เป้าหมาย' : 'Target',
                  value: metric.targetThreshold,
                  valueColor: accent,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Calculation Formula
          Text(
            isThai ? 'สูตรการคำนวณ' : 'Calculation Formula',
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: primaryText,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.40 : 0.45),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border.withValues(alpha: 0.65), width: 0.8),
            ),
            child: Text(
              metric.formulaDescription,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12.5,
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Source of Numbers
          Text(
            isThai ? 'ที่มาของตัวเลข (Source of Numbers)' : 'Source of Numbers (Breakdown)',
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: primaryText,
            ),
          ),
          const SizedBox(height: 6),
          if (metric.breakdownItems.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                isThai ? 'ไม่มีตัวเลขแยกย่อย' : 'No breakdown data',
                style: TextStyle(fontSize: 12.5, color: secondaryText),
              ),
            )
          else
            ...metric.breakdownItems.asMap().entries.map((entry) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildBreakdownRow(context, entry.value),
                  if (entry.key < metric.breakdownItems.length - 1)
                    Divider(height: 1, thickness: 0.6, color: border.withValues(alpha: 0.5)),
                ],
              );
            }),
          const SizedBox(height: 16),

          // Recommendation
          Text(
            isThai ? 'คำแนะนำและการปรับปรุง' : 'Recommendation & Next Steps',
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: primaryText,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: isDark ? 0.14 : 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: statusColor.withValues(alpha: 0.35), width: 0.8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_outline_rounded, color: statusColor, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    metric.recommendation,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 13,
                      color: primaryText,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      footer: SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            backgroundColor: accent,
            foregroundColor: isDark && !VaultTheme.isLumi(context) ? Colors.black : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            isThai ? 'ปิดหน้าต่างนี้' : 'Close',
            style: const TextStyle(fontFamily: VaultTheme.fontFamily, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  Widget _buildStatColumn(
    BuildContext context, {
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

  Widget _buildBreakdownRow(BuildContext context, MetricBreakdownItem item) {
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 12.5,
                    color: primaryText,
                  ),
                ),
                if (item.note != null && item.note!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.note!,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 11,
                      color: secondaryText,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            item.formattedValue,
            style: VaultTheme.tabular(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: primaryText,
            ),
          ),
        ],
      ),
    );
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
        return Icons.check_circle_outline_rounded;
      case HealthStatus.warning:
        return Icons.warning_amber_rounded;
      case HealthStatus.fail:
        return Icons.error_outline_rounded;
    }
  }

  String _getStatusLabel(HealthStatus status, bool isThai) {
    switch (status) {
      case HealthStatus.pass:
        return isThai ? 'ผ่านเกณฑ์ดี' : 'Pass';
      case HealthStatus.warning:
        return isThai ? 'เฝ้าระวัง' : 'Warning';
      case HealthStatus.fail:
        return isThai ? 'ต้องปรับปรุง' : 'Action Needed';
    }
  }
}
