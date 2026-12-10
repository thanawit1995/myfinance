import 'package:flutter/material.dart';
import '../../../../../core/database/app_database.dart';
import '../../../../../core/database/daos/insurance_dao.dart';
import '../../../../../core/money/money.dart';
import '../../../../../core/theme/vault_theme.dart';
import '../../../../../l10n/app_localizations.dart';
import 'budget_hero_card.dart';
import 'financial_overview_card.dart';
import 'lumi_tip_card.dart';
import 'recent_activity_card.dart';
import '../../../../budget/presentation/widgets/expense_trend_projection_chart.dart';

class LumiHomeDataBundle {
  final int netWorthSatang;
  final double momChangePercent;
  final int cashFlowMonthSatang;
  final int totalIncomeSatang;
  final int totalExpenseSatang;
  final int remainingBudgetSatang;
  final int totalBudgetSatang;
  final int? countedBudgetExpenseSatang;
  final int excludedExpenseSatang;
  final String? activeSpecialProjectName;
  final int portfolioValueSatang;
  final double portfolioReturnPercent;
  final int creditCardCurrentDebtSatang;
  final String creditCardNextCloseText;
  final List<Transaction> recentTransactions;
  final String attentionMessage;
  final bool attentionIsWarning;
  final int totalCashSatang;
  final int accruedIncomeSatang;
  final int accruedIncomeCount;
  final int insuranceSavingsSatang;
  final List<PolicyProgress> upcomingDuePolicies;
  final Map<int, int> dailyExpenses;
  final int currentDay;
  final int daysInMonth;
  final Map<String, Category> categoriesMap;

  const LumiHomeDataBundle({
    required this.netWorthSatang,
    required this.momChangePercent,
    required this.cashFlowMonthSatang,
    required this.totalIncomeSatang,
    required this.totalExpenseSatang,
    required this.remainingBudgetSatang,
    required this.totalBudgetSatang,
    this.countedBudgetExpenseSatang,
    this.excludedExpenseSatang = 0,
    this.activeSpecialProjectName,
    required this.portfolioValueSatang,
    required this.portfolioReturnPercent,
    required this.creditCardCurrentDebtSatang,
    required this.creditCardNextCloseText,
    required this.recentTransactions,
    required this.attentionMessage,
    required this.attentionIsWarning,
    this.totalCashSatang = 0,
    this.accruedIncomeSatang = 0,
    this.accruedIncomeCount = 0,
    this.insuranceSavingsSatang = 0,
    this.upcomingDuePolicies = const [],
    this.dailyExpenses = const {},
    this.currentDay = 1,
    this.daysInMonth = 30,
    this.categoriesMap = const {},
  });
}

class LumiDesktopLayout extends StatelessWidget {
  final LumiHomeDataBundle data;
  final Widget headerWidget;
  final VoidCallback onNavigateToBudget;
  final VoidCallback onNavigateToMoney;
  final VoidCallback onNavigateToInvest;
  final VoidCallback onNavigateToCreditCards;
  final VoidCallback onNavigateToPlan;
  final VoidCallback onViewMonthlySummary;
  final VoidCallback onAddTransaction;
  final VoidCallback? onNavigateToAccruedIncome;
  final VoidCallback? onNavigateToInsurance;
  final VoidCallback? onTurnOffSpecialProjectMode;
  final void Function(InsurancePolicy policy)? onPayInsurancePremium;

  const LumiDesktopLayout({
    super.key,
    required this.data,
    required this.headerWidget,
    required this.onNavigateToBudget,
    required this.onNavigateToMoney,
    required this.onNavigateToInvest,
    required this.onNavigateToCreditCards,
    required this.onNavigateToPlan,
    required this.onViewMonthlySummary,
    required this.onAddTransaction,
    this.onNavigateToAccruedIncome,
    this.onNavigateToInsurance,
    this.onTurnOffSpecialProjectMode,
    this.onPayInsurancePremium,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktopGrid = screenWidth >= 1024;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sectionDivider = Divider(
      height: 1,
      thickness: 0.6,
      color: isDark
          ? VaultTheme.border(context).withValues(alpha: 0.45)
          : const Color(0xFFF3DCE5).withValues(alpha: 0.8),
    );

    final countedExpense = data.countedBudgetExpenseSatang ?? data.totalExpenseSatang;
    final hasSpecialProject =
        data.activeSpecialProjectName != null && data.activeSpecialProjectName!.trim().isNotEmpty;

    final heroWithBubble = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasSpecialProject) ...[
          _buildSpecialProjectModeBanner(context, data.activeSpecialProjectName!),
          const SizedBox(height: 10),
        ],
        BudgetHeroCard(
          remainingSatang: data.remainingBudgetSatang,
          totalBudgetSatang: data.totalBudgetSatang,
          totalExpenseSatang: countedExpense,
          excludedExpenseSatang: data.excludedExpenseSatang,
          onTap: onNavigateToBudget,
        ),
        const SizedBox(height: 2),
        LumiTipCard(
          message: data.attentionMessage,
          isWarning: data.attentionIsWarning,
          onTap: onNavigateToBudget,
        ),
      ],
    );

    final expenseTrendChart = ExpenseTrendProjectionCard(
      dailyExpenses: data.dailyExpenses,
      currentDay: data.currentDay,
      daysInMonth: data.daysInMonth,
      totalExpenseSatang: countedExpense,
      totalBudgetSatang: data.totalBudgetSatang,
      onTap: onViewMonthlySummary,
    );

    final overviewSection = FinancialOverviewCard(
      netWorthSatang: data.netWorthSatang,
      momChangePercent: data.momChangePercent,
      cashFlowMonthSatang: data.cashFlowMonthSatang,
      totalIncomeSatang: data.totalIncomeSatang,
      totalExpenseSatang: data.totalExpenseSatang,
      totalCashSatang: data.totalCashSatang,
      portfolioValueSatang: data.portfolioValueSatang,
      portfolioReturnPercent: data.portfolioReturnPercent,
      creditCardCurrentDebtSatang: data.creditCardCurrentDebtSatang,
      creditCardNextCloseText: data.creditCardNextCloseText,
      accruedIncomeSatang: data.accruedIncomeSatang,
      accruedIncomeCount: data.accruedIncomeCount,
      insuranceSavingsSatang: data.insuranceSavingsSatang,
      onViewMonthlySummary: onViewMonthlySummary,
      onNavigateToMoney: onNavigateToMoney,
      onNavigateToInvest: onNavigateToInvest,
      onNavigateToCreditCards: onNavigateToCreditCards,
      onNavigateToAccruedIncome: onNavigateToAccruedIncome,
      onNavigateToInsurance: onNavigateToInsurance,
    );

    final recentActivitySection = RecentActivityCard(
      transactions: data.recentTransactions,
      categoriesMap: data.categoriesMap,
      onViewAll: onNavigateToMoney,
      onAddTransaction: onAddTransaction,
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1240),
        child: ListView(
          key: const PageStorageKey('lumi_home_scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: isDesktopGrid ? 32 : 16,
            vertical: 12,
          ),
          children: [
            // 1. Personal greeting header
            headerWidget,
            const SizedBox(height: 12),

            // 2. Main content area: 2 columns on desktop, single borderless flow on mobile/tablet
            if (isDesktopGrid)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left Column (55%)
                  Expanded(
                    flex: 55,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        heroWithBubble,
                        if (data.upcomingDuePolicies.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _buildLumiInsuranceDueAlert(context),
                        ],
                        const SizedBox(height: 22),
                        expenseTrendChart,
                      ],
                    ),
                  ),

                  const SizedBox(width: 24),

                  // Right Column (45%)
                  Expanded(
                    flex: 45,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        overviewSection,
                        const SizedBox(height: 12),
                        sectionDivider,
                        const SizedBox(height: 12),
                        recentActivitySection,
                      ],
                    ),
                  ),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heroWithBubble,
                  if (data.upcomingDuePolicies.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildLumiInsuranceDueAlert(context),
                  ],
                  const SizedBox(height: 20),
                  expenseTrendChart,
                  const SizedBox(height: 16),
                  sectionDivider,
                  const SizedBox(height: 14),
                  overviewSection,
                  const SizedBox(height: 10),
                  sectionDivider,
                  const SizedBox(height: 10),
                  recentActivitySection,
                ],
              ),

            const SizedBox(height: 80), // Padding for bottom navigation / FAB
          ],
        ),
      ),
    );
  }

  Widget _buildLumiInsuranceDueAlert(BuildContext context) {
    final policyProg = data.upcomingDuePolicies.first;
    final policy = policyProg.policy;
    final extraCount = data.upcomingDuePolicies.length - 1;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final daysUntilDue = policyProg.daysUntilDue ?? 0;
    final isOverdue = daysUntilDue < 0;

    final String daysText = isThai
        ? (isOverdue
            ? 'เลยกำหนดชำระ ${daysUntilDue.abs()} วัน'
            : (daysUntilDue == 0
                ? 'ครบกำหนดชำระวันนี้'
                : 'ครบกำหนดชำระในอีก $daysUntilDue วัน'))
        : (isOverdue
            ? 'Overdue by ${daysUntilDue.abs()}d'
            : (daysUntilDue == 0 ? 'Due today' : 'Due in ${daysUntilDue}d'));

    final Color bgColor = isDark
        ? (isOverdue ? const Color(0xFF341A21) : const Color(0xFF312416))
        : (isOverdue ? const Color(0xFFFFF0F3) : const Color(0xFFFFF4E6));
    final Color accentText = isDark
        ? (isOverdue ? const Color(0xFFFF8A98) : const Color(0xFFFFB74D))
        : (isOverdue ? const Color(0xFFC62828) : const Color(0xFFB45309));
    final Color borderColor = accentText.withValues(alpha: isDark ? 0.35 : 0.25);
    final Color btnBg = isDark
        ? (isOverdue ? const Color(0xFFFF6B7D) : const Color(0xFFFFA726))
        : (isOverdue ? const Color(0xFFD32F2F) : const Color(0xFFD97706));
    final Color btnFg = isDark ? const Color(0xFF1A1216) : Colors.white;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onNavigateToInsurance,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentText.withValues(alpha: isDark ? 0.2 : 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.notification_important_rounded, color: accentText, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      daysText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accentText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      policy.policyName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? VaultTheme.primaryText(context) : const Color(0xFF332B32),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      extraCount > 0
                          ? '${isThai ? 'เบี้ย' : 'Premium'}: ${Money(policy.annualPremiumSatang).format(symbol: '฿')} • ${isThai ? '+ อีก $extraCount กรมธรรม์' : '+$extraCount more'}'
                          : '${isThai ? 'เบี้ย' : 'Premium'}: ${Money(policy.annualPremiumSatang).format(symbol: '฿')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11.5,
                        color: isDark ? const Color(0xFFC2B2BE) : const Color(0xFF6B5B63),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: btnBg,
                  foregroundColor: btnFg,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () {
                  if (onPayInsurancePremium != null) {
                    onPayInsurancePremium!(policy);
                  } else {
                    onNavigateToInsurance?.call();
                  }
                },
                child: Text(
                  isThai ? 'ชำระเบี้ย' : 'Pay',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSpecialProjectModeBanner(BuildContext context, String projectName) {
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF332615) : const Color(0xFFFFF8E6);
    final borderColor = isDark ? const Color(0xFFF59E0B).withValues(alpha: 0.45) : const Color(0xFFF59E0B).withValues(alpha: 0.55);
    final accentText = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    final primaryText = isDark ? Colors.white : const Color(0xFF451A03);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        children: [
          Icon(Icons.folder_special_rounded, size: 18, color: accentText),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n?.specialProjectModeActiveLabel ??
                      (isThai ? 'กำลังอยู่ในโหมดโครงการพิเศษ' : 'Special Project Mode Active'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: accentText,
                  ),
                ),
                Text(
                  projectName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: primaryText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: accentText,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onTurnOffSpecialProjectMode,
            child: Text(
              l10n?.specialProjectModeOffAction ?? (isThai ? 'ปิดโหมด' : 'Turn Off'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
