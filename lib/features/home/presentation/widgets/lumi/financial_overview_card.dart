import 'package:flutter/material.dart';
import '../../../../../core/money/money.dart';
import '../../../../../core/theme/vault_theme.dart';
import '../../../../../l10n/app_localizations.dart';

class FinancialOverviewCard extends StatelessWidget {
  final int netWorthSatang;
  final double momChangePercent;
  final int cashFlowMonthSatang;
  final int totalIncomeSatang;
  final int totalExpenseSatang;
  final int totalCashSatang;
  final int portfolioValueSatang;
  final double portfolioReturnPercent;
  final int creditCardCurrentDebtSatang;
  final String creditCardNextCloseText;
  final int accruedIncomeSatang;
  final int accruedIncomeCount;
  final int insuranceSavingsSatang;
  final VoidCallback onViewMonthlySummary;
  final VoidCallback? onNavigateToMoney;
  final VoidCallback? onNavigateToInvest;
  final VoidCallback? onNavigateToCreditCards;
  final VoidCallback? onNavigateToAccruedIncome;
  final VoidCallback? onNavigateToInsurance;
  final VoidCallback? onOpenNetWorthTrend;

  const FinancialOverviewCard({
    super.key,
    required this.netWorthSatang,
    required this.momChangePercent,
    required this.cashFlowMonthSatang,
    required this.totalIncomeSatang,
    required this.totalExpenseSatang,
    this.totalCashSatang = 0,
    this.portfolioValueSatang = 0,
    this.portfolioReturnPercent = 0.0,
    this.creditCardCurrentDebtSatang = 0,
    this.creditCardNextCloseText = '',
    this.accruedIncomeSatang = 0,
    this.accruedIncomeCount = 0,
    this.insuranceSavingsSatang = 0,
    required this.onViewMonthlySummary,
    this.onNavigateToMoney,
    this.onNavigateToInvest,
    this.onNavigateToCreditCards,
    this.onNavigateToAccruedIncome,
    this.onNavigateToInsurance,
    this.onOpenNetWorthTrend,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isNetWorthPositive = netWorthSatang >= 0;
    final isMoMPositive = momChangePercent >= 0;
    final isPortPositive = portfolioReturnPercent >= 0;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final dividerColor = isDark
        ? VaultTheme.border(context).withValues(alpha: 0.4)
        : const Color(0xFFF3DCE5).withValues(alpha: 0.75);

    final ccSubtitle = creditCardNextCloseText.isNotEmpty
        ? creditCardNextCloseText
        : (creditCardCurrentDebtSatang > 0
            ? (l10n?.creditCardPending ?? 'ยอดรอเรียกเก็บ')
            : (l10n?.creditCardNoDebt ?? 'ไม่มีหนี้ค้างชำระ'));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              const Text('📊', style: TextStyle(fontSize: 13.5)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n?.financialOverview ?? 'ภาพรวมสถานะการเงิน',
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? VaultTheme.primaryText(context) : const Color(0xFF332B32),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Net Worth Hero + MoM% pill (tappable to open Net Worth Trend)
          InkWell(
            key: const Key('lumi_net_worth_trend_btn'),
            onTap: onOpenNetWorthTrend,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Money(netWorthSatang).format(symbol: '฿'),
                        style: VaultTheme.tabular(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: isNetWorthPositive
                              ? (isDark ? VaultTheme.primaryText(context) : const Color(0xFF332B32))
                              : const Color(0xFFE64A63),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: isMoMPositive
                          ? (isDark ? const Color(0xFF1E3A2B) : const Color(0xFFE8F5EE))
                          : (isDark ? const Color(0xFF3F1D24) : const Color(0xFFFFECF0)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isMoMPositive ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
                          color: isMoMPositive ? const Color(0xFF4CAF50) : const Color(0xFFFF6B81),
                          size: 16,
                        ),
                        Text(
                          '${isMoMPositive ? '+' : ''}${momChangePercent.toStringAsFixed(1)}%',
                          style: VaultTheme.tabular(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isMoMPositive ? const Color(0xFF4CAF50) : const Color(0xFFFF6B81),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onOpenNetWorthTrend != null) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.show_chart_rounded,
                      size: 18,
                      color: VaultTheme.accent(context),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 2),
          Text(
            l10n?.netWorthDesc ?? 'ความมั่งคั่งสุทธิ (สินทรัพย์ - หนี้สิน)',
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 11.5,
              color: isDark ? const Color(0xFFA594A1) : const Color(0xFF87767F),
            ),
          ),

          const SizedBox(height: 10),

          // Unified 5 Borderless Flat Rows
          _buildOverviewRow(
            context: context,
            icon: Icons.account_balance_wallet_outlined,
            iconColor: const Color(0xFF42A5F5),
            label: isThai ? 'เงินสด/เงินฝาก' : 'Cash & Bank',
            amountSatang: totalCashSatang,
            onTap: onNavigateToMoney,
          ),
          Divider(height: 1, thickness: 0.55, color: dividerColor),
          _buildOverviewRow(
            context: context,
            icon: Icons.trending_up_rounded,
            iconColor: const Color(0xFFAB47BC),
            label: isThai ? 'พอร์ตลงทุน' : 'Portfolio',
            metaText: '${isPortPositive ? '+' : ''}${portfolioReturnPercent.toStringAsFixed(1)}%',
            metaColor: isPortPositive
                ? (isDark ? const Color(0xFF81C784) : const Color(0xFF2E8B57))
                : const Color(0xFFE64A63),
            amountSatang: portfolioValueSatang,
            onTap: onNavigateToInvest,
          ),
          Divider(height: 1, thickness: 0.55, color: dividerColor),
          _buildOverviewRow(
            context: context,
            icon: Icons.credit_card_rounded,
            iconColor: creditCardCurrentDebtSatang > 0
                ? const Color(0xFF42A5F5)
                : const Color(0xFF66BB6A),
            label: l10n?.creditCardSummary ?? 'บัตรเครดิต',
            metaText: ccSubtitle,
            metaColor: isDark ? const Color(0xFF90CAF9) : const Color(0xFF1E6DB8),
            amountSatang: creditCardCurrentDebtSatang,
            onTap: onNavigateToCreditCards,
          ),
          Divider(height: 1, thickness: 0.55, color: dividerColor),
          _buildOverviewRow(
            context: context,
            icon: Icons.pending_actions_rounded,
            iconColor: const Color(0xFFFF9800),
            label: isThai ? 'เงินค้างรับ' : 'Accrued Income',
            metaText: accruedIncomeCount > 0 ? '($accruedIncomeCount)' : null,
            metaColor: const Color(0xFFFF9800),
            amountSatang: accruedIncomeSatang,
            onTap: onNavigateToAccruedIncome,
          ),
          Divider(height: 1, thickness: 0.55, color: dividerColor),
          _buildOverviewRow(
            context: context,
            icon: Icons.health_and_safety_outlined,
            iconColor: const Color(0xFF26A69A),
            label: isThai ? 'สะสมประกัน' : 'Insurance',
            amountSatang: insuranceSavingsSatang,
            onTap: onNavigateToInsurance,
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewRow({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String label,
    String? metaText,
    Color? metaColor,
    required int amountSatang,
    required VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 16, color: iconColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? VaultTheme.primaryText(context) : const Color(0xFF332B32),
                        ),
                      ),
                    ),
                    if (metaText != null && metaText.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          metaText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VaultTheme.tabular(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: metaColor ?? (isDark ? const Color(0xFFA594A1) : const Color(0xFF87767F)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                Money(amountSatang).format(symbol: '฿'),
                style: VaultTheme.tabular(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? VaultTheme.primaryText(context) : const Color(0xFF332B32),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: isDark ? const Color(0xFF8F7B8D) : const Color(0xFFB5A1AF),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
