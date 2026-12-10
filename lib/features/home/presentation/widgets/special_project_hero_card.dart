import 'package:flutter/material.dart';
import '../../../../core/database/daos/projects_dao.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/budget_progress_bar.dart';
import '../../../../core/widgets/project_icon_helper.dart';
import '../../../../core/widgets/special_project_flight_overlay.dart';
import '../../../../l10n/app_localizations.dart';

/// Special Project Budget Hero Card shown on the Home screen only while
/// Special Project Mode is active, featuring the sky-blue & white theme and
/// Lumi-style airplane & cumulus illustration positioned cleanly on the right.
class SpecialProjectHeroCard extends StatelessWidget {
  final ProjectStatus status;
  final VoidCallback onTap;

  const SpecialProjectHeroCard({
    super.key,
    required this.status,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final project = status.project;
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isLumi = VaultTheme.isLumi(context);

    final hasBudget = project.targetBudgetSatang > 0;
    final isOverBudget = hasBudget && status.isOverBudget;
    final isWarning = hasBudget && !isOverBudget && status.percentUsed >= 0.8;

    final cardRadius = isLumi ? 22.0 : 18.0;
    final skyAccent = isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0284C7);
    final subtleLabelColor =
        isDark ? const Color(0xFFBBD7F0) : const Color(0xFF3E6586);
    final titleColor = isDark ? Colors.white : const Color(0xFF0C3559);

    final Color amountColor;
    if (isOverBudget) {
      amountColor = isDark ? const Color(0xFFFF7D8D) : const Color(0xFFD32F2F);
    } else if (isWarning) {
      amountColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    } else {
      amountColor = titleColor;
    }

    final daysLeftText = l10n?.budgetProjectDaysLeft(status.daysLeft) ??
        (isThai ? 'เหลือ ${status.daysLeft} วัน' : '${status.daysLeft} days left');

    final metricTitle = hasBudget
        ? (isOverBudget
            ? (isThai ? 'เกินงบโครงการ' : 'Over Project Budget')
            : (isThai ? 'งบโครงการคงเหลือ' : 'Project Budget Left'))
        : (isThai ? 'ใช้จ่ายโครงการสะสม' : 'Project Spent');

    final displaySatang = hasBudget
        ? (isOverBudget ? status.remainingSatang.abs() : status.remainingSatang)
        : status.spentSatang;

    final spentLabel = l10n?.spentLabel ?? (isThai ? 'ใช้ไป' : 'Spent');
    final subMetricText = hasBudget
        ? '$spentLabel ${Money(status.spentSatang).format(symbol: '฿')} / ${Money(project.targetBudgetSatang).format(symbol: '฿')}'
        : '$spentLabel ${Money(status.spentSatang).format(symbol: '฿')}';

    return Semantics(
      key: const Key('home_special_project_hero_card'),
      button: true,
      label: project.name,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(cardRadius),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(cardRadius),
            border: Border.all(
              color: (isDark ? const Color(0xFF38BDF8) : const Color(0xFF7DD3FC))
                  .withValues(alpha: isDark ? 0.36 : 0.72),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.16)
                    : const Color(0xFF0EA5E9).withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [Color(0xFF0D2847), Color(0xFF133963)]
                  : const [Color(0xFFDCF1FF), Color(0xFFF3FAFF)],
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(cardRadius),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Layer 1: White & sky-blue airplane with sculpted cumulus tufts on lower-right
                // sitting cleanly behind the budget progress bar, mirroring Lumi placement.
                Positioned(
                  right: -6,
                  bottom: 2,
                  child: IgnorePointer(
                    child: SpecialProjectHeroAirplaneIllustration(
                      isDark: isDark,
                      width: 146,
                      height: 136,
                    ),
                  ),
                ),

                // Layer 2: Card foreground details
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Header pill + days left
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.11)
                                    : Colors.white.withValues(alpha: 0.88),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: skyAccent.withValues(alpha: isDark ? 0.28 : 0.25),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    ProjectIconHelper.getIcon(project.icon),
                                    size: 14,
                                    color: skyAccent,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      project.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: titleColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            daysLeftText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: subtleLabelColor,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 9),

                      // Metric block padded on the right so it never overlaps the airplane
                      Padding(
                        padding: const EdgeInsets.only(right: 108),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              metricTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: subtleLabelColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              alignment: Alignment.centerLeft,
                              fit: BoxFit.scaleDown,
                              child: Text(
                                isOverBudget
                                    ? '-${Money(displaySatang).format(symbol: '฿')}'
                                    : Money(displaySatang).format(symbol: '฿'),
                                style: VaultTheme.tabular(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                  color: amountColor,
                                  letterSpacing: -0.4,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              subMetricText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: VaultTheme.tabular(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: subtleLabelColor,
                              ),
                            ),
                          ],
                        ),
                      ),

                      if (hasBudget) ...[
                        const SizedBox(height: 10),
                        BudgetProgressBar(
                          spentSatang: status.spentSatang,
                          limitSatang: project.targetBudgetSatang,
                          height: isDark ? 10.0 : 9.0,
                          opaqueBadge: true,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
