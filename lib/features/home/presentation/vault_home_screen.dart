import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/budget_progress_bar.dart';
import '../../../../core/widgets/category_color_helper.dart';
import '../../../../core/database/daos/investments_dao.dart';
import '../../../../core/widgets/vault_add_sheet.dart';
import '../../summary/presentation/monthly_summary_screen.dart';
import '../../summary/presentation/net_worth_trend_screen.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../core/database/daos/budgets_dao.dart';
import '../../../../core/database/daos/credit_card_dao.dart';
import '../../../../core/database/daos/insurance_dao.dart';
import '../../../../core/database/daos/projects_dao.dart';
import '../../insurance/presentation/insurance_policies_screen.dart';
import '../../income_tracker/presentation/accrued_income_screen.dart';
import '../../transactions/presentation/quick_add_screen.dart';
import '../../transactions/presentation/edit_transaction_dialog.dart';
import '../../investments/domain/investment_tx_helper.dart';
import '../../investments/presentation/investment_linked_tx_dialog.dart';
import '../../auth/sync_status_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drift/drift.dart' hide Column;
import '../../budget/data/special_project_mode_provider.dart';
import '../../budget/presentation/budget_screen.dart';
import 'widgets/lumi/lumi_desktop_layout.dart';
import 'widgets/lumi/lumi_mascot_avatar.dart';
import 'widgets/recurring_notifications_sheet.dart';
import 'widgets/special_project_hero_card.dart';
import '../../budget/presentation/widgets/expense_trend_projection_chart.dart';

class VaultHomeScreen extends ConsumerStatefulWidget {
  final VoidCallback onNavigateToMoney;
  final VoidCallback onNavigateToInvest;
  final VoidCallback onNavigateToBudget;
  final VoidCallback onNavigateToCreditCards;
  final VoidCallback? onNavigateToPlan;
  final VoidCallback onOpenSettings;

  const VaultHomeScreen({
    super.key,
    required this.onNavigateToMoney,
    required this.onNavigateToInvest,
    required this.onNavigateToBudget,
    required this.onNavigateToCreditCards,
    this.onNavigateToPlan,
    required this.onOpenSettings,
  });

  @override
  ConsumerState<VaultHomeScreen> createState() => _VaultHomeScreenState();
}

class _VaultHomeScreenState extends ConsumerState<VaultHomeScreen> {
  _VaultHomeData? _cachedData;
  Object? _loadError;
  Locale? _lastLocale;
  int _loadGeneration = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context);
    if (_lastLocale != locale) {
      _lastLocale = locale;
      _reloadData();
    }
  }

  Future<void> _reloadData() async {
    final gen = ++_loadGeneration;
    try {
      final fresh = await _loadHomeData(ref, DateTime.now(), context);
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _cachedData = fresh;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted || gen != _loadGeneration) return;
      if (_cachedData == null) {
        setState(() {
          _loadError = e;
        });
      }
    }
  }

  void _navigateToSpecialProjectsTab() {
    ref.read(budgetRequestedTabProvider.notifier).state = 1;
    widget.onNavigateToBudget();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(transactionsVersionProvider, (prev, next) {
      if (prev != next && mounted) {
        _reloadData();
      }
    });
    ref.listen(specialProjectModeProvider, (prev, next) {
      if (prev != next && mounted) {
        _reloadData();
      }
    });
    final now = DateTime.now();

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: VaultTheme.accent(context),
          backgroundColor: VaultTheme.surface(context),
          onRefresh: _reloadData,
          child: Builder(
            builder: (context) {
              if (_cachedData == null && _loadError == null) {
                return Center(
                  child: CircularProgressIndicator(color: VaultTheme.accent(context)),
                );
              }

              if (_cachedData == null && _loadError != null) {
                return Center(
                  child: Text(
                    'เกิดข้อผิดพลาดในการโหลดข้อมูล: $_loadError',
                    style: TextStyle(color: VaultTheme.negative(context)),
                  ),
                );
              }

              final data = _cachedData!;
              final isLumi = VaultTheme.isLumi(context);

              if (isLumi) {
                final bundle = LumiHomeDataBundle(
                  netWorthSatang: data.netWorthSatang,
                  momChangePercent: data.momChangePercent,
                  cashFlowMonthSatang: data.cashFlowMonthSatang,
                  totalIncomeSatang: data.totalLivingIncomeMonthSatang,
                  totalExpenseSatang: data.totalLivingExpenseMonthSatang,
                  countedBudgetExpenseSatang: data.countedBudgetExpenseSatang,
                  excludedExpenseSatang: data.excludedExpenseMonthSatang,
                  activeSpecialProjectName: data.activeSpecialProjectName,
                  activeSpecialProjectStatus: data.activeSpecialProjectStatus,
                  remainingBudgetSatang: data.remainingBudgetSatang,
                  totalBudgetSatang: data.totalBudgetMonthSatang,
                  portfolioValueSatang: data.portfolioValueSatang,
                  portfolioReturnPercent: data.portfolioReturnPercent,
                  creditCardCurrentDebtSatang: data.creditCardCurrentDebtSatang,
                  creditCardNextCloseText: data.creditCardNextCloseText,
                  recentTransactions: data.recentTransactions,
                  attentionMessage: data.attentionMessage,
                  attentionIsWarning: data.attentionIsWarning,
                  totalCashSatang: data.totalCashSatang,
                  accruedIncomeSatang: data.accruedIncomeSatang,
                  accruedIncomeCount: data.accruedIncomeCount,
                  insuranceSavingsSatang: data.insuranceSavingsSatang,
                  upcomingDuePolicies: data.upcomingDuePolicies,
                  dailyExpenses: data.dailyExpenses,
                  currentDay: now.day,
                  daysInMonth: DateTime(now.year, now.month + 1, 0).day,
                  categoriesMap: data.categoriesMap,
                );

                return LumiDesktopLayout(
                  data: bundle,
                  headerWidget: _buildHeader(context, ref, now, data),
                  onNavigateToBudget: widget.onNavigateToBudget,
                  onNavigateToMoney: widget.onNavigateToMoney,
                  onNavigateToInvest: widget.onNavigateToInvest,
                  onNavigateToCreditCards: widget.onNavigateToCreditCards,
                  onNavigateToPlan: widget.onNavigateToPlan ?? widget.onNavigateToBudget,
                  onViewMonthlySummary: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const MonthlySummaryScreen()),
                    );
                  },
                  onAddTransaction: () {
                    VaultAddSheet.show(
                      context,
                      onNavigateToTransactions: widget.onNavigateToMoney,
                    );
                  },
                  onTransactionChanged: () {
                    if (mounted) {
                      ref.read(transactionsVersionProvider.notifier).state++;
                    }
                  },
                  onNavigateToAccruedIncome: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AccruedIncomeScreen()),
                    );
                  },
                  onNavigateToInsurance: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const InsurancePoliciesScreen()),
                    );
                  },
                  onOpenNetWorthTrend: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const NetWorthTrendScreen()),
                    );
                  },
                  onNavigateToSpecialProjects: _navigateToSpecialProjectsTab,
                  onTurnOffSpecialProjectMode: () async {
                    await ref.read(specialProjectModeProvider.notifier).disable();
                    await _reloadData();
                  },
                  onPayInsurancePremium: (policy) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => QuickAddScreen(
                          initialType: 'expense',
                          initialCategoryId: 'cat-exp-0000-4000-8000-000000000015',
                          initialPolicyId: policy.id,
                          initialAmountSatang: policy.annualPremiumSatang,
                          initialNote: 'ชำระเบี้ย ${policy.policyName}',
                          isModal: true,
                        ),
                      ),
                    );
                  },
                );
              }

              // VAULT Mode: Quiet Luxury single-column dashboard
              return ListView(
                key: const PageStorageKey('vault_home_scroll'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                children: [
                  // 1. Header: OURS + เดือนปัจจุบัน + ไอคอนค้นหาและตั้งค่า
                  _buildHeader(context, ref, now, data),
                  const SizedBox(height: 14),

                  // 2. Master Budget — Hero card เดียวของหน้า
                  _buildMasterBudgetCard(context, data, now),
                  if (data.activeSpecialProjectStatus != null) ...[
                    const SizedBox(height: 12),
                    SpecialProjectHeroCard(
                      status: data.activeSpecialProjectStatus!,
                      onTap: _navigateToSpecialProjectsTab,
                    ),
                  ],
                  const SizedBox(height: 18),
                  ExpenseTrendProjectionCard(
                    dailyExpenses: data.dailyExpenses,
                    currentDay: now.day,
                    daysInMonth: DateTime(now.year, now.month + 1, 0).day,
                    totalExpenseSatang: data.countedBudgetExpenseSatang,
                    totalBudgetSatang: data.totalBudgetMonthSatang,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const MonthlySummaryScreen()),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2.5 Insurance Due Alert Banner (แจ้งเตือนล่วงหน้า 1 เดือน)
                  if (data.upcomingDuePolicies.isNotEmpty) ...[
                    _buildInsuranceDueAlert(context, data),
                    const SizedBox(height: 12),
                  ],

                  // 3. Today / Attention — แสดงเฉพาะสิ่งที่ต้องตัดสินใจหรือควรรู้
                  _buildAttentionCard(context, data),
                  const SizedBox(height: 10),
                  Divider(height: 1, thickness: 0.55, color: VaultTheme.border(context).withValues(alpha: 0.55)),
                  const SizedBox(height: 10),

                  // 4. Financial Position — ภาพรวมสถานะการเงิน (รวมพอร์ตและบัตรเครดิตแบบไร้เส้นขอบ)
                  _buildFinancialPosition(context, data),
                  const SizedBox(height: 10),
                  Divider(height: 1, thickness: 0.55, color: VaultTheme.border(context).withValues(alpha: 0.55)),
                  const SizedBox(height: 10),

                  // 5. Recent Activity — แสดง 3 รายการล่าสุดเท่านั้น
                  _buildRecentActivity(context, ref, data),
                  const SizedBox(height: 80), // เว้นพื้นที่สำหรับปุ่มลอย FAB
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // --- 1. Quiet Luxury Header ---
  Widget _buildHeader(BuildContext context, WidgetRef ref, DateTime now, _VaultHomeData data) {
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final monthName = isThai
        ? _getThaiMonth(now.month)
        : DateFormat('MMMM').format(now);
    final yearStr = now.year.toString();
    final isLumi = VaultTheme.isLumi(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (isLumi)
          Expanded(
            child: Row(
              children: [
                // Avatar badge
                const LumiMascotAvatar(size: 52),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        now.hour < 12
                            ? (l10n?.morningGreeting ?? 'Good morning ☀️')
                            : (now.hour < 18
                                ? (l10n?.afternoonGreeting ?? 'Good afternoon 🌤️')
                                : (l10n?.eveningGreeting ?? 'Good evening 🌙')),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'OURS • Lumi • $monthName $yearStr',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 12,
                          color: VaultTheme.secondaryText(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: VaultTheme.accent(context).withValues(alpha: 0.35), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/app_logo.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'OURS',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2.0,
                              color: VaultTheme.primaryText(context),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: VaultTheme.accent(context).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'VAULT',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                                color: VaultTheme.accent(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$monthName $yearStr',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 12,
                          letterSpacing: 0.3,
                          color: VaultTheme.secondaryText(context),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(width: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SyncStatusWidget(),
            const SizedBox(width: 4),
            _buildNotificationBell(context, ref, data.unreadRecurringCount),
          ],
        ),
      ],
    );
  }

  Widget _buildNotificationBell(BuildContext context, WidgetRef ref, int unreadCount) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          icon: const Icon(Icons.notifications_outlined, size: 24),
          tooltip: 'การแจ้งเตือนรายการประจำ',
          onPressed: () => RecurringNotificationsSheet.show(context),
        ),
        if (unreadCount > 0)
          Positioned(
            right: 6,
            top: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.redAccent,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: VaultTheme.surface(context), width: 1.5),
              ),
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              child: Text(
                unreadCount > 9 ? '9+' : unreadCount.toString(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  height: 1,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }

  // --- 2. Master Budget Hero Card ---
  Widget _buildMasterBudgetCard(BuildContext context, _VaultHomeData data, DateTime now) {
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final remainingSatang = data.remainingBudgetSatang;
    final totalBudgetSatang = data.totalBudgetMonthSatang;
    final totalExpenseSatang = data.countedBudgetExpenseSatang;
    final excludedSatang = data.excludedExpenseMonthSatang;
    final hasBudget = totalBudgetSatang > 0;

    final percentRemaining = hasBudget
        ? ((remainingSatang / totalBudgetSatang) * 100).clamp(0, 100).toInt()
        : 100;

    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final daysRemaining = (daysInMonth - now.day).clamp(0, daysInMonth);

    final isOverBudget = hasBudget && (remainingSatang < 0 || totalExpenseSatang > totalBudgetSatang);
    final isWarning = hasBudget && !isOverBudget && percentRemaining <= 20;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final String lumiMascotAsset;
    if (isOverBudget) {
      lumiMascotAsset = isDark
          ? 'assets/images/lumi_mascot_shock_dark.png'
          : 'assets/images/lumi_mascot_shock.png';
    } else if (isWarning) {
      lumiMascotAsset = isDark
          ? 'assets/images/lumi_mascot_warning_dark.png'
          : 'assets/images/lumi_mascot_warning.png';
    } else {
      lumiMascotAsset = isDark
          ? 'assets/images/lumi_mascot_smile_dark.png'
          : 'assets/images/lumi_mascot_smile.png';
    }

    final isLumi = VaultTheme.isLumi(context);
    final ext = VaultTheme.extension(context);
    final cardRadius = isLumi ? 24.0 : 16.0;

    return InkWell(
      onTap: widget.onNavigateToBudget,
      borderRadius: BorderRadius.circular(cardRadius),
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: isLumi ? ext?.masterBudgetGradient : null,
          color: isLumi ? null : VaultTheme.surface(context),
          borderRadius: BorderRadius.circular(cardRadius),
          boxShadow: isLumi
              ? [
                  BoxShadow(
                    color: const Color(0xFFFF5C9D).withValues(alpha: 0.1),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    isLumi
                        ? (l10n?.availableToSpendLumi ?? 'เงินที่ใช้ได้ในเดือนนี้ 🌸')
                        : (l10n?.masterBudget ?? 'MASTER BUDGET'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: isLumi ? 13 : 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: isLumi ? 0.3 : 1.2,
                      color: isLumi ? const Color(0xFF8A3052) : VaultTheme.secondaryText(context),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  l10n?.daysRemainingInCycle(daysRemaining) ?? '$daysRemaining วันที่เหลือในรอบเดือน',
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 12,
                    color: isLumi ? const Color(0xFF8A3052) : VaultTheme.mutedText(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (!hasBudget) ...[
              // Friendly state when budget has not been set yet
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n?.noBudgetSet ?? 'ยังไม่ได้ตั้งงบประมาณเดือนนี้',
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: isLumi ? const Color(0xFF2B2338) : VaultTheme.primaryText(context),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${l10n?.usedSoFar ?? 'ใช้ไปแล้ว'}: ${Money(totalExpenseSatang).format(symbol: '฿')}',
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13,
                            color: isLumi ? const Color(0xFF8A5C6F) : VaultTheme.secondaryText(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: widget.onNavigateToBudget,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isLumi ? const Color(0xFFFF5C9D) : VaultTheme.accent(context),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      l10n?.setBudgetAction ?? '+ ตั้งงบประมาณ',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ] else if (isLumi) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          alignment: Alignment.centerLeft,
                          fit: BoxFit.scaleDown,
                          child: Text(
                            Money(remainingSatang).format(symbol: '฿'),
                            style: VaultTheme.tabular(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF2B2338),
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n?.fromBudget(Money(totalBudgetSatang).format(symbol: '฿')) ??
                              'จากงบ ${Money(totalBudgetSatang).format(symbol: '฿')}',
                          style: const TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF8A5C6F),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset(
                      lumiMascotAsset,
                      width: 156,
                      height: 168,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              BudgetProgressBar(
                spentSatang: totalExpenseSatang,
                limitSatang: totalBudgetSatang,
                height: isDark ? 12.0 : 11.0,
                opaqueBadge: true,
              ),
            ] else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Money(remainingSatang).format(symbol: '฿'),
                        style: VaultTheme.tabular(
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          color: isOverBudget
                              ? VaultTheme.negative(context)
                              : VaultTheme.primaryText(context),
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isOverBudget
                        ? (l10n?.budgetOverByLabel ?? (isThai ? 'เกินงบ' : 'Over by'))
                        : (l10n?.availableToSpendVault ?? 'เหลือให้ใช้ได้'),
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 14,
                      color: isOverBudget
                          ? VaultTheme.negative(context)
                          : VaultTheme.secondaryText(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                l10n?.ofTotalMonthlyBudget(percentRemaining) ?? 'เหลือ $percentRemaining% ของงบประมาณรวมทั้งเดือน',
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 13,
                  color: VaultTheme.secondaryText(context),
                ),
              ),
              const SizedBox(height: 16),
              BudgetProgressBar(
                spentSatang: totalExpenseSatang,
                limitSatang: totalBudgetSatang,
                height: 10.0,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${l10n?.usedSoFar ?? 'ใช้ไปแล้ว'} ${Money(totalExpenseSatang).format(symbol: '฿')}',
                    style: VaultTheme.tabular(
                      fontSize: 12,
                      color: VaultTheme.mutedText(context),
                    ),
                  ),
                  Text(
                    '${l10n?.fromTotalBudget ?? 'งบทั้งหมด'} ${Money(totalBudgetSatang).format(symbol: '฿')}',
                    style: VaultTheme.tabular(
                      fontSize: 12,
                      color: VaultTheme.mutedText(context),
                    ),
                  ),
                ],
              ),
            ],
            if (excludedSatang > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding: isLumi
                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 5)
                    : EdgeInsets.zero,
                decoration: isLumi
                    ? BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1F1623).withValues(alpha: 0.92)
                            : Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.14)
                              : const Color(0xFFE6C8D4),
                          width: 0.75,
                        ),
                      )
                    : null,
                child: Row(
                  mainAxisSize: isLumi ? MainAxisSize.min : MainAxisSize.max,
                  children: [
                    Icon(
                      Icons.filter_alt_off_outlined,
                      size: 13,
                      color: isLumi
                          ? (isDark ? const Color(0xFFF3E6EF) : const Color(0xFF5B3B49))
                          : VaultTheme.secondaryText(context),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        l10n?.budgetExcludedSummary(Money(excludedSatang).format(symbol: '฿')) ??
                            (isThai
                                ? 'ไม่รวมรายการคงที่/โครงการ ${Money(excludedSatang).format(symbol: '฿')}'
                                : 'Excl. fixed/projects ${Money(excludedSatang).format(symbol: '฿')}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 11.5,
                          fontWeight: isLumi ? FontWeight.w600 : FontWeight.w500,
                          color: isLumi
                              ? (isDark ? const Color(0xFFF3E6EF) : const Color(0xFF5B3B49))
                              : VaultTheme.secondaryText(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // --- 2.5 Insurance Due Alert Banner ---
  Widget _buildInsuranceDueAlert(BuildContext context, _VaultHomeData data) {
    final policyProg = data.upcomingDuePolicies.first;
    final policy = policyProg.policy;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final daysUntilDue = policyProg.daysUntilDue ?? 0;
    final isOverdue = daysUntilDue < 0;
    final daysText = isThai
        ? (isOverdue
            ? 'เลยกำหนดชำระ ${daysUntilDue.abs()} วัน'
            : (daysUntilDue == 0
                ? 'ครบกำหนดชำระวันนี้'
                : 'ครบกำหนดชำระในอีก $daysUntilDue วัน'))
        : (isOverdue
            ? 'Overdue by ${daysUntilDue.abs()}d'
            : (daysUntilDue == 0 ? 'Due today' : 'Due in ${daysUntilDue}d'));

    final color = isDark
        ? (isOverdue ? Colors.redAccent.shade100 : Colors.orange.shade300)
        : (isOverdue ? Colors.red.shade700 : Colors.orange.shade800);
    final btnBg = isDark
        ? (isOverdue ? Colors.redAccent.shade200 : Colors.orange.shade400)
        : (isOverdue ? Colors.red.shade700 : Colors.orange.shade800);
    final btnFg = isDark ? const Color(0xFF1A1614) : Colors.white;
    final bgColor = isOverdue
        ? Colors.red.withValues(alpha: isDark ? 0.14 : 0.08)
        : Colors.orange.withValues(alpha: isDark ? 0.14 : 0.08);
    final borderColor = isOverdue
        ? Colors.red.withValues(alpha: isDark ? 0.4 : 0.3)
        : Colors.orange.withValues(alpha: isDark ? 0.4 : 0.3);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.notification_important_rounded, color: color, size: 22),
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
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  policy.policyName,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: VaultTheme.primaryText(context),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${isThai ? 'เบี้ย' : 'Premium'}: ${Money(policy.annualPremiumSatang).format(symbol: '฿')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 12,
                    color: VaultTheme.secondaryText(context),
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
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => QuickAddScreen(
                    initialType: 'expense',
                    initialCategoryId: 'cat-exp-0000-4000-8000-000000000015',
                    initialPolicyId: policy.id,
                    initialAmountSatang: policy.annualPremiumSatang,
                    initialNote: 'ชำระเบี้ย ${policy.policyName}',
                    isModal: true,
                  ),
                ),
              );
            },
            child: Text(isThai ? 'ชำระเบี้ย' : 'Pay', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // --- 3. Today / Attention Box ---
  Widget _buildAttentionCard(BuildContext context, _VaultHomeData data) {
    final isLumi = VaultTheme.isLumi(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isLumi ? const Color(0xFFFFF7EF) : VaultTheme.surface(context),
        borderRadius: BorderRadius.circular(isLumi ? 14 : 12),
      ),
      child: Row(
        children: [
          if (isLumi)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: LumiMascotAvatar(size: 38),
            )
          else ...[
            Text(
              data.attentionIsWarning ? '⚠️' : '💡',
              style: const TextStyle(fontSize: 18),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(
              isLumi
                  ? (data.attentionIsWarning
                      ? data.attentionMessage
                      : (isThai
                          ? 'Lumi Tips: การเงินดีเริ่มต้นจากวันละนิด • ${data.attentionMessage}'
                          : 'Lumi Insight: Small steps to financial freedom • ${data.attentionMessage}'))
                  : data.attentionMessage,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 13,
                height: 1.35,
                color: VaultTheme.primaryText(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- 4. Financial Position (Unified 5 Borderless Flat Rows) ---
  Widget _buildFinancialPosition(BuildContext context, _VaultHomeData data) {
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final netWorthMoney = Money(data.netWorthSatang);
    final momChangePercent = data.momChangePercent;
    final isMomPositive = momChangePercent >= 0;
    final portReturnPercent = data.portfolioReturnPercent;
    final isPortPositive = portReturnPercent >= 0;
    final isLumi = VaultTheme.isLumi(context);
    final dividerColor = VaultTheme.border(context).withValues(alpha: 0.45);
    final ccSubtitle = data.creditCardNextCloseText.isNotEmpty
        ? data.creditCardNextCloseText
        : (data.creditCardCurrentDebtSatang > 0
            ? (l10n?.creditCardPending ?? 'ยอดรอเรียกเก็บ')
            : (l10n?.creditCardNoDebt ?? 'ไม่มีหนี้ค้างชำระ'));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  isLumi
                      ? (l10n?.financialOverview ?? 'ภาพรวมการเงิน')
                      : 'FINANCIAL POSITION',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: isLumi ? 14 : 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: isLumi ? 0.2 : 1.2,
                    color: isLumi ? VaultTheme.primaryText(context) : VaultTheme.secondaryText(context),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isMomPositive ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                    size: 13,
                    color: isMomPositive ? VaultTheme.positive(context) : VaultTheme.negative(context),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    '${isMomPositive ? '+' : ''}${momChangePercent.toStringAsFixed(1)}% ${isThai ? 'vs เดือนก่อน' : 'vs last month'}',
                    style: VaultTheme.tabular(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isMomPositive ? VaultTheme.positive(context) : VaultTheme.negative(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          InkWell(
            key: const Key('vault_net_worth_trend_btn'),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NetWorthTrendScreen()),
              );
            },
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    l10n?.netWorth ?? 'สินทรัพย์สุทธิ',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12.5,
                      color: VaultTheme.secondaryText(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        netWorthMoney.format(symbol: '฿'),
                        style: VaultTheme.tabular(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.show_chart_rounded,
                    size: 18,
                    color: VaultTheme.accent(context),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          _buildVaultOverviewRow(
            context: context,
            icon: Icons.account_balance_wallet_outlined,
            iconColor: Colors.blueAccent.shade200,
            label: isThai ? 'เงินสด/เงินฝาก' : 'Cash & Bank',
            amountSatang: data.totalCashSatang,
            onTap: widget.onNavigateToMoney,
          ),
          Divider(height: 1, thickness: 0.55, color: dividerColor),
          _buildVaultOverviewRow(
            context: context,
            icon: Icons.trending_up_rounded,
            iconColor: Colors.purpleAccent.shade100,
            label: l10n?.portfolio ?? (isThai ? 'พอร์ตลงทุน' : 'Portfolio'),
            metaText: '${isPortPositive ? '+' : ''}${portReturnPercent.toStringAsFixed(1)}%',
            metaColor: isPortPositive ? VaultTheme.positive(context) : VaultTheme.negative(context),
            amountSatang: data.portfolioValueSatang,
            onTap: widget.onNavigateToInvest,
          ),
          Divider(height: 1, thickness: 0.55, color: dividerColor),
          _buildVaultOverviewRow(
            context: context,
            icon: Icons.credit_card_rounded,
            iconColor: data.creditCardCurrentDebtSatang > 0 ? Colors.lightBlueAccent : VaultTheme.positive(context),
            label: l10n?.creditCardSummary ?? (isThai ? 'บัตรเครดิต' : 'Credit Card'),
            metaText: ccSubtitle,
            metaColor: VaultTheme.secondaryText(context),
            amountSatang: data.creditCardCurrentDebtSatang,
            onTap: widget.onNavigateToCreditCards,
          ),
          Divider(height: 1, thickness: 0.55, color: dividerColor),
          _buildVaultOverviewRow(
            context: context,
            icon: Icons.pending_actions_rounded,
            iconColor: Colors.amber.shade700,
            label: isThai ? 'เงินค้างรับ' : 'Accrued',
            metaText: data.accruedIncomeCount > 0 ? '(${data.accruedIncomeCount})' : null,
            metaColor: Colors.amber.shade700,
            amountSatang: data.accruedIncomeSatang,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AccruedIncomeScreen()),
              );
            },
          ),
          Divider(height: 1, thickness: 0.55, color: dividerColor),
          _buildVaultOverviewRow(
            context: context,
            icon: Icons.health_and_safety_outlined,
            iconColor: Colors.teal,
            label: isThai ? 'สะสมประกัน' : 'Insurance',
            amountSatang: data.insuranceSavingsSatang,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const InsurancePoliciesScreen()),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildVaultOverviewRow({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String label,
    String? metaText,
    Color? metaColor,
    required int amountSatang,
    required VoidCallback onTap,
  }) {
    final isDark = VaultTheme.isDark(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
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
                          color: VaultTheme.primaryText(context),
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
                            color: metaColor ?? VaultTheme.secondaryText(context),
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
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: VaultTheme.primaryText(context),
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, size: 16, color: VaultTheme.mutedText(context)),
            ],
          ),
        ),
      ),
    );
  }

  // --- 5. Recent Activity (3 รายการล่าสุด) ---
  Widget _buildRecentActivity(BuildContext context, WidgetRef ref, _VaultHomeData data) {
    final l10n = AppLocalizations.of(context);
    final isLumi = VaultTheme.isLumi(context);
    final locale = Localizations.localeOf(context).languageCode;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isLumi ? (l10n?.recentActivity ?? 'รายการล่าสุด') : 'RECENT ACTIVITY',
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: isLumi ? 14 : 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: isLumi ? 0.2 : 1.2,
                  color: isLumi ? VaultTheme.primaryText(context) : VaultTheme.secondaryText(context),
                ),
              ),
              TextButton(
                onPressed: widget.onNavigateToMoney,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  foregroundColor: isLumi ? const Color(0xFFFF5C9D) : VaultTheme.accent(context),
                ),
                child: Text(
                  '${l10n?.viewAll ?? 'ดูทั้งหมด'} →',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (data.recentTransactions.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              alignment: Alignment.center,
              child: Text(
                l10n?.noTransactionsThisMonth ?? 'ยังไม่มีรายการธุรกรรม',
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 13,
                  color: VaultTheme.mutedText(context),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: data.recentTransactions.length,
              separatorBuilder: (_, index) => Divider(
                color: VaultTheme.border(context).withValues(alpha: 0.45),
                height: 8,
                thickness: 0.55,
              ),
              itemBuilder: (context, idx) {
                final tx = data.recentTransactions[idx];
                final isIncome = tx.transactionType == 'income';
                final isExpense = tx.transactionType == 'expense';
                final isTransfer = tx.transactionType == 'transfer';

                final sign = isIncome ? '+' : (isExpense ? '−' : '');
                final amountColor = isIncome
                    ? VaultTheme.positive(context)
                    : (isExpense ? VaultTheme.negative(context) : VaultTheme.accent(context));

                final currency = tx.currencyCode;
                final symbol = currency == 'USD' ? '\$' : (currency == 'THB' ? '฿' : '$currency ');
                final amountSatang = currency == 'USD' ? tx.amountOriginalSatang : tx.amountThbSatang;
                final formattedAmount = Money(amountSatang).format(includeSymbol: false);

                final dateStr = DateFormat('d MMM • HH:mm', locale).format(tx.transactionDate.toLocal());
                final title = tx.note?.isNotEmpty == true
                    ? tx.note!
                    : (isTransfer
                        ? (l10n?.transfer ?? 'โอนเงิน')
                        : (isIncome ? (l10n?.income ?? 'รายรับ') : (l10n?.expense ?? 'รายจ่าย')));

                final cat = data.categoriesMap[tx.categoryId];
                final Color catColor;
                final String catIcon;

                if (isIncome) {
                  catColor = cat != null
                      ? CategoryColorHelper.getColor(cat.color, categoryName: cat.nameTh, iconName: cat.icon)
                      : const Color(0xFF10AC84);
                  catIcon = cat?.icon ?? 'payments';
                } else if (isTransfer) {
                  catColor = const Color(0xFF54A0FF);
                  catIcon = 'swap_horiz';
                } else {
                  catColor = CategoryColorHelper.getColor(cat?.color, categoryName: cat?.nameTh, iconName: cat?.icon);
                  catIcon = cat?.icon ?? 'shopping_bag';
                }

                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    if (InvestmentTxHelper.isInvestmentLinked(tx)) {
                      await showInvestmentLinkedTxDialog(
                        context,
                        tx,
                        onReturnedFromPortfolio: () {
                          if (context.mounted) {
                            ref.read(transactionsVersionProvider.notifier).state++;
                          }
                        },
                      );
                      return;
                    }
                    final changed = await EditTransactionDialog.show(context, tx);
                    if (changed == true && context.mounted) {
                      ref.read(transactionsVersionProvider.notifier).state++;
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
                    child: Row(
                      children: [
                        CategoryColorHelper.buildCategorySquircleBadge(
                          context,
                          icon: catIcon,
                          color: catColor,
                          size: 36,
                          iconSize: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: VaultTheme.primaryText(context),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                dateStr,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 11.5,
                                  color: VaultTheme.mutedText(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$sign$symbol$formattedAmount',
                          style: VaultTheme.tabular(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: amountColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // --- Data Loader ---
  Future<_VaultHomeData> _loadHomeData(WidgetRef ref, DateTime now, BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final db = ref.read(databaseProvider);
    final txDao = ref.read(transactionsDaoProvider);
    final accDao = ref.read(accountsDaoProvider);
    final bgDao = ref.read(budgetsDaoProvider);
    final ccDao = ref.read(creditCardDaoProvider);
    final invDao = ref.read(investmentsDaoProvider);
    final healthDao = ref.read(financialHealthDaoProvider);

    final insDao = ref.read(insuranceDaoProvider);
    final startOfMonth = DateTime(now.year, now.month, 1);
    final endOfMonth = DateTime(now.month == 12 ? now.year + 1 : now.year, now.month == 12 ? 1 : now.month + 1, 1);

    // Parallelize independent top-level reads
    PortfolioSummary? portSummary;
    final independentResults = await Future.wait<dynamic>([
      invDao.getPortfolioSummary().catchError((_) => const PortfolioSummary(
            totalValueThbSatang: 0,
            totalCostThbSatang: 0,
            totalUnrealizedPriceGainLossThbSatang: 0,
            totalUnrealizedFxGainLossThbSatang: 0,
            totalUnrealizedGainLossThbSatang: 0,
            holdings: [],
            uninvestedAssets: [],
          )),
      accDao.getTotalCashSatang(),
      accDao.getActiveAccounts(),
      txDao.searchTransactions(startDate: startOfMonth, endDate: endOfMonth),
      bgDao.getMonthlyBudgetOverview(now.year, now.month, upToDay: now.day),
      txDao.getRecentTransactions(limit: 3),
      insDao.getUpcomingDuePolicies(daysThreshold: 30),
      insDao.getTotalInsuranceSavingsSatang(),
      txDao.getAccruedIncomes(),
    ]);

    portSummary = independentResults[0] as PortfolioSummary?;
    final portValue = portSummary?.totalValueThbSatang ?? 0;
    final portCost = portSummary?.totalCostThbSatang ?? 0;
    final portReturnPercent = portCost > 0
        ? ((portValue - portCost) / portCost * 100.0)
        : 0.0;

    final totalCash = independentResults[1] as int;
    final activeAccounts = independentResults[2] as List<Account>;
    final monthTx = independentResults[3] as List<Transaction>;
    final budgetOverview = independentResults[4] as MonthlyBudgetOverview;
    final recent = independentResults[5] as List<Transaction>;
    final upcomingPolicies = independentResults[6] as List<PolicyProgress>;
    final insSavings = independentResults[7] as int;
    final accruedList = independentResults[8] as List<Transaction>;

    // Net worth (Cash + Portfolio with unrealized profit/loss)
    final netWorth = await accDao.getTotalNetWorthSatang(portfolioValueSatang: portValue);

    int totalIncome = 0;
    int totalLivingIncome = 0;
    int totalExpense = 0;
    int totalLivingExpense = 0;
    for (final t in monthTx) {
      if (t.transactionType == 'income') {
        if (!t.isCleared) continue;
        totalIncome += t.amountThbSatang;
        final isInvSell = (t.tag != null && t.tag!.startsWith('investment_sell:')) ||
            (t.categoryId == 'cat-inc-0000-4000-8000-000000000099');
        final isYield = (t.categoryId == 'cat-inc-0000-4000-8000-000000000003') ||
            (t.tag != null && (t.tag!.startsWith('dividend:') || t.tag!.startsWith('interest:')));
        if (!isInvSell && !isYield) {
          totalLivingIncome += t.amountThbSatang;
        }
      } else if (t.transactionType == 'expense') {
        final expAmount = t.amountThbSatang + t.feeThbSatang;
        totalExpense += expAmount;
        final isInvBuy = (t.tag != null && t.tag!.startsWith('investment_buy:')) ||
            (t.categoryId == 'cat-exp-0000-4000-8000-000000000099');
        if (!isInvBuy) {
          totalLivingExpense += expAmount;
        }
      }
    }
    final cashFlow = totalIncome - totalExpense;

    final totalBudget = budgetOverview.totalBudgetLimitSatang;
    final countedBudgetExpense = budgetOverview.totalCountedSpentSatang;
    final excludedExpenseMonth = budgetOverview.totalExcludedSpentSatang;
    final remainingBudget = budgetOverview.remainingBudgetSatang;

    // Special Project Mode active check (persistent across restarts)
    String? activeSpecialProjectName;
    ProjectStatus? activeSpecialProjectStatus;
    try {
      final projectsDao = ref.read(projectsDaoProvider);
      final activeProjects = await projectsDao.getActiveProjects();
      final spNotifier = ref.read(specialProjectModeProvider.notifier);
      await spNotifier.validateAgainstActiveProjects(activeProjects);
      final spState = ref.read(specialProjectModeProvider);
      if (spState.isEnabled && spState.activeProjectId != null) {
        activeSpecialProjectStatus =
            await projectsDao.getProjectStatus(spState.activeProjectId!);
        activeSpecialProjectName = activeSpecialProjectStatus?.project.name;
      }
    } catch (_) {}

    // 5. Credit Cards (Parallel fetch across all cards; surface closest/most urgent cutoff)
    int ccDebt = 0;
    String ccNextClose = isThai ? 'ไม่มีหนี้ค้างชำระ' : 'No balance due';
    bool ccHasWarning = false;
    int? closestDaysToClose;
    final ccAccounts = activeAccounts.where((a) => a.accountType == 'credit_card').toList();
    final ccSummaries = ccAccounts.isEmpty
        ? const <CreditCardSummary?>[]
        : await Future.wait(ccAccounts.map((a) => ccDao.getSummary(a.id, now)));
    for (final summary in ccSummaries) {
      if (summary != null) {
        ccDebt += summary.totalDebtSatang;
        final daysToClose = summary.cycle.daysRemaining;
        final isUrgent = daysToClose <= 7 && daysToClose >= 0;
        final shouldReplace = closestDaysToClose == null ||
            (isUrgent && !ccHasWarning) ||
            (isUrgent == ccHasWarning && daysToClose < closestDaysToClose);
        if (shouldReplace) {
          closestDaysToClose = daysToClose;
          if (isUrgent) {
            ccNextClose = isThai
                ? 'ตัดรอบในอีก $daysToClose วัน'
                : 'Due in $daysToClose days';
            ccHasWarning = true;
          } else {
            ccNextClose = isThai
                ? 'ตัดรอบวันที่ ${summary.cycle.statementDay}'
                : 'Closes on day ${summary.cycle.statementDay}';
          }
        }
      }
    }

    // 7. Dynamic Attention Insight
    final savingsPct = totalLivingIncome > 0 ? ((totalLivingIncome - totalLivingExpense) / totalLivingIncome * 100).clamp(0, 100).toInt() : 0;
    String attentionMsg = l10n?.savingsRateStatus(savingsPct) ?? 'อัตราการออมเดือนนี้อยู่ที่ $savingsPct%';
    bool attentionWarn = false;

    if (ccHasWarning && ccDebt > 0) {
      attentionMsg = l10n?.creditCardDueWarning(Money(ccDebt).format(symbol: '฿')) ??
          'บัตรเครดิตจะตัดรอบในอีกไม่กี่วัน ยอดรอตัด ${Money(ccDebt).format(symbol: '฿')}';
      attentionWarn = true;
    } else if (totalBudget > 0 && remainingBudget < (totalBudget * 0.2)) {
      attentionMsg = l10n?.budgetLowWarning ?? 'งบประมาณเดือนนี้เหลือต่ำกว่า 20% แล้ว โปรดระมัดระวังการใช้จ่าย';
      attentionWarn = true;
    } else {
      try {
        final forecast = await healthDao.getRunRateForecast();
        if (forecast.recommendedDailySpendSatang > 0) {
          attentionMsg = l10n?.dailySpendRecommendation(Money(forecast.recommendedDailySpendSatang).format(symbol: '฿')) ??
              'ใช้เงินได้เฉลี่ยวันละ ${Money(forecast.recommendedDailySpendSatang).format(symbol: '฿')} จนถึงสิ้นเดือน';
        }
      } catch (_) {}
    }

    // MoM change
    final priorNetWorth = netWorth - cashFlow;
    final momPercent = priorNetWorth > 0
        ? (cashFlow / priorNetWorth * 100.0)
        : 0.0;

    // 9. Accrued Income (รายรับค้างตกเบิก)
    int totalAccruedSatang = 0;
    for (final a in accruedList) {
      totalAccruedSatang += a.amountThbSatang;
    }

    // 10. Recurring transactions & rules due today / overdue
    int unreadRecurring = 0;
    List<RecurringRule> dueRecurringRules = [];
    try {
      final recurringDao = ref.read(recurringTransactionsDaoProvider);
      final activeRules = await recurringDao.getActiveRules();
      final todayDate = DateTime(now.year, now.month, now.day);

      // Check rules that are due today or overdue and not auto-posted yet
      dueRecurringRules = activeRules.where((r) {
        final nextDateOnly = DateTime(r.nextRunDate.year, r.nextRunDate.month, r.nextRunDate.day);
        return !nextDateOnly.isAfter(todayDate);
      }).toList();

      final prefs = await SharedPreferences.getInstance();
      final dismissedIds = prefs.getStringList('dismissed_recurring_notification_ids')?.toSet() ?? <String>{};

      final recentRecurring = await (db.select(db.transactions)
            ..where((t) =>
                (t.tag.contains('recurring_auto') |
                 t.tag.contains('recurring_manual_confirmed') |
                 t.tag.contains('recurring_early_posted')) &
                t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
            ..limit(30))
          .get();

      final unacknowledgedPosted = recentRecurring
          .where((t) => !dismissedIds.contains(t.id) && !(t.tag?.contains('recurring_ack') ?? false))
          .toList();
      unreadRecurring = unacknowledgedPosted.length + dueRecurringRules.length;
    } catch (_) {}

    // Priority Attention Insight for recurring rules due today
    if (!attentionWarn && dueRecurringRules.isNotEmpty) {
      final firstRule = dueRecurringRules.first;
      if (dueRecurringRules.length == 1) {
        attentionMsg = isThai
            ? 'มีรายการประจำถึงกำหนดวันนี้: ${firstRule.title} (${Money(firstRule.amountSatang).format(symbol: '฿')})'
            : 'Recurring transaction due today: ${firstRule.title} (${Money(firstRule.amountSatang).format(symbol: '฿')})';
      } else {
        attentionMsg = isThai
            ? 'มีรายการประจำถึงกำหนดวันนี้ ${dueRecurringRules.length} รายการ (เช่น ${firstRule.title})'
            : '${dueRecurringRules.length} recurring items due today (e.g. ${firstRule.title})';
      }
      attentionWarn = true;
    }

    // 11. Categories map for vibrant category badges
    final allCategories = await ref.read(categoriesDaoProvider).getAllCategories();
    final categoriesMap = {for (final c in allCategories) c.id: c};

    return _VaultHomeData(
      netWorthSatang: netWorth,
      totalCashSatang: totalCash,
      insuranceSavingsSatang: insSavings,
      momChangePercent: momPercent,
      cashFlowMonthSatang: cashFlow,
      totalIncomeMonthSatang: totalIncome,
      totalLivingIncomeMonthSatang: totalLivingIncome,
      totalBudgetMonthSatang: totalBudget,
      totalExpenseMonthSatang: totalExpense,
      totalLivingExpenseMonthSatang: totalLivingExpense,
      countedBudgetExpenseSatang: countedBudgetExpense,
      excludedExpenseMonthSatang: excludedExpenseMonth,
      activeSpecialProjectName: activeSpecialProjectName,
      activeSpecialProjectStatus: activeSpecialProjectStatus,
      remainingBudgetSatang: remainingBudget,
      portfolioValueSatang: portValue,
      portfolioReturnPercent: portReturnPercent,
      creditCardCurrentDebtSatang: ccDebt,
      creditCardNextCloseText: ccNextClose,
      recentTransactions: recent,
      attentionMessage: attentionMsg,
      attentionIsWarning: attentionWarn,
      upcomingDuePolicies: upcomingPolicies,
      accruedIncomeSatang: totalAccruedSatang,
      accruedIncomeCount: accruedList.length,
      unreadRecurringCount: unreadRecurring,
      dailyExpenses: budgetOverview.dailyCountedExpenses,
      categoriesMap: categoriesMap,
    );
  }

  String _getThaiMonth(int month) {
    const names = [
      'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน',
      'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม'
    ];
    return names[(month - 1).clamp(0, 11)];
  }
}

class _VaultHomeData {
  final int netWorthSatang;
  final int totalCashSatang;
  final int insuranceSavingsSatang;
  final double momChangePercent;
  final int cashFlowMonthSatang;
  final int totalIncomeMonthSatang;
  final int totalLivingIncomeMonthSatang;
  final int totalBudgetMonthSatang;
  final int totalExpenseMonthSatang;
  final int totalLivingExpenseMonthSatang;
  final int countedBudgetExpenseSatang;
  final int excludedExpenseMonthSatang;
  final String? activeSpecialProjectName;
  final ProjectStatus? activeSpecialProjectStatus;
  final int remainingBudgetSatang;
  final int portfolioValueSatang;
  final double portfolioReturnPercent;
  final int creditCardCurrentDebtSatang;
  final String creditCardNextCloseText;
  final List<Transaction> recentTransactions;
  final String attentionMessage;
  final bool attentionIsWarning;
  final List<PolicyProgress> upcomingDuePolicies;
  final int accruedIncomeSatang;
  final int accruedIncomeCount;
  final int unreadRecurringCount;
  final Map<int, int> dailyExpenses;
  final Map<String, Category> categoriesMap;

  const _VaultHomeData({
    required this.netWorthSatang,
    required this.totalCashSatang,
    required this.insuranceSavingsSatang,
    required this.momChangePercent,
    required this.cashFlowMonthSatang,
    required this.totalIncomeMonthSatang,
    required this.totalLivingIncomeMonthSatang,
    required this.totalBudgetMonthSatang,
    required this.totalExpenseMonthSatang,
    required this.totalLivingExpenseMonthSatang,
    this.countedBudgetExpenseSatang = 0,
    this.excludedExpenseMonthSatang = 0,
    this.activeSpecialProjectName,
    this.activeSpecialProjectStatus,
    required this.remainingBudgetSatang,
    required this.portfolioValueSatang,
    required this.portfolioReturnPercent,
    required this.creditCardCurrentDebtSatang,
    required this.creditCardNextCloseText,
    required this.recentTransactions,
    required this.attentionMessage,
    required this.attentionIsWarning,
    required this.upcomingDuePolicies,
    required this.accruedIncomeSatang,
    required this.accruedIncomeCount,
    required this.unreadRecurringCount,
    required this.dailyExpenses,
    this.categoriesMap = const {},
  });
}
